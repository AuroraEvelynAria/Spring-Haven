from __future__ import annotations

import hashlib
import json
import logging
import math
import re
import sqlite3
import threading
import time
import unicodedata
import uuid
from pathlib import Path
from typing import Any, Iterable

# ADR-016:节拍触发词前缀的唯一定义在 beats.py(写入/求值/清理共用,不许各写
# 一份;beats.py 零内部依赖,这里反向引用不会成环)。
from .beats import BEAT_TERM_PREFIX


HEARTLOOM_NAME = "Heartloom Memory"
HEARTLOOM_DISPLAY_NAME = "心织记忆"
SCHEMA_VERSION = 11
# 离线投递 TTL:7 世界天(#23 迁移后按 world_time 计算,不再使用现实时间)。
LIFE_OUTBOX_TTL_WORLD_DAYS = 7.0
# 三态生命周期阈值(ADR-001 D5,后端常量,不开放 UI 配置;Phase 3 启用)。
DORMANT_AFTER_WORLD_DAYS = 14.0
ARCHIVE_CONFIDENCE_THRESHOLD = 0.15
# ADR-012:PAD 心境基线动力学。delta 单轮限幅、EWMA 融合率、稳态衰减速率
# (每世界日向 mood_home 收敛 10%,连续化,无翻日定时器)。
MOOD_DELTA_LIMIT = 0.3
MOOD_EWMA_ALPHA = 0.12
MOOD_DECAY_PER_WORLD_DAY = 0.9
MOOD_WRITE_MIN_WORLD_DELTA = 0.05
# 纯语义入池门槛(ADR-001):查询词面与记忆零交集时,余弦 ≥ 0.55 的同义改写
# 仍应参评;实测 BGE-M3 中文改写对 ≈0.61-0.65,无关中段 ≈0.49-0.50,取中值。
SEMANTIC_ONLY_ADMISSION = 0.775  # 即 cosine ≥ 0.55(semantic = (cos+1)/2)
# ADR-014(艾宾浩斯正式化):intrinsic 是记忆的稳定度系数——有效半衰期 =
# half_life × intrinsic(1.0 = 标称半衰期,越高衰减越慢)。每次成功召回/复发
# 乘以 WAKE_GROWTH_FACTOR(间隔重复的稳定度增长),封顶 WAKE_REWARD_CAP。
WAKE_GROWTH_FACTOR = 1.5
# 同一用户动作原文在该窗口内重复出现时,强化既有记忆而不是再插一条逐字副本
# (#22 复读根因:逐字副本被唤醒奖励越推越强,召回被模板刷屏)
USER_TURN_REINFORCEMENT_WINDOW_WORLD_DAYS = 2.0
WAKE_REWARD_CAP = 4.0
# #15 中文语义矛盾词对:冲突检测用(前=正面,后=负面列表)
CONTRADICTION_PAIRS = [
    ("喜欢", ["不喜欢", "讨厌", "反感", "厌恶", "不再喜欢"]),
    ("爱", ["不爱", "讨厌", "恨"]),
    ("想", ["不想", "别想", "不愿"]),
    ("要", ["不要", "别要"]),
    ("是", ["不是", "并非"]),
    ("可以", ["不可以", "不行", "不能"]),
    ("会", ["不会"]),
    ("在", ["不在"]),
]
SHARED_SCOPE = "*"

# 自主回合的客户端脚手架特征串。写入路径与存量清理工具共用同一份,否则会出现
# 「清理工具刚删掉,历史回放又把它种回去」的循环。真实主人几乎不可能原样说出这两句。
AUTONOMOUS_SCAFFOLD_SIGNATURES: tuple[str, ...] = (
    "后台生活主动联系",
    "请以你自己的人格",
)
# 强指纹:只有客户端主动消息脚手架会整句用到它。不可逆操作(删除事件)只认这一条;
# 弱指纹单独命中时只报告,因为主人自己也可能打出"请以你自己的人格"这种句子。
AUTONOMOUS_SCAFFOLD_STRONG_SIGNATURE = "后台生活主动联系"

MEMORY_KINDS = {
    "episodic",
    "semantic",
    "relationship",
    "preference",
    "identity",
    "routine",
    "worldbook",
}

# ADR-009:实体类型
ENTITY_KINDS = {"person", "object", "place", "event", "concept"}
SOURCE_ID_PATTERN = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_.:-]{0,191}$")
TAG_PATTERN = re.compile(r"^[a-z0-9][a-z0-9_-]{0,63}$")
ASCII_TERM_PATTERN = re.compile(r"[a-z0-9][a-z0-9_-]{1,63}")
HAN_SEQUENCE_PATTERN = re.compile(r"[\u3400-\u4dbf\u4e00-\u9fff]{2,}")

_STOP_TERMS = {
    "一个",
    "一些",
    "不是",
    "什么",
    "他们",
    "你们",
    "我们",
    "她们",
    "这个",
    "那个",
    "可以",
    "就是",
    "因为",
    "所以",
    "然后",
    "但是",
    "还是",
    "已经",
    "现在",
    "今天",
    "知道",
    "觉得",
    "一下",
}

_GRAPH_STOP_TERMS = _STOP_TERMS | {
    "主人",
    "小玲",
    "小奈",
    "角色",
    "记忆",
    "曾说",
    "回应",
    "一次",
    "对话",
    "自己",
}


class MemoryStoreError(RuntimeError):
    """Raised when the local Heartloom database cannot complete an operation."""


class HeartloomStore:
    """Durable, local-only memory and shared conversation storage.

    The database intentionally uses only Python's sqlite3 module. WAL mode,
    bounded transactions and indexed trigger terms make it suitable for a
    long-running local process without any external bot framework dependency.
    """

    def __init__(self, path: str | Path, role_ids: Iterable[str]):
        raw_path = str(path)
        self.path = raw_path if raw_path == ":memory:" else str(Path(path).resolve())
        self.role_ids = tuple(dict.fromkeys(str(item) for item in role_ids))
        if not self.role_ids:
            raise MemoryStoreError("Heartloom requires at least one role")
        if self.path != ":memory:":
            Path(self.path).parent.mkdir(parents=True, exist_ok=True)
        self._lock = threading.RLock()
        self._connection = sqlite3.connect(
            self.path,
            timeout=5.0,
            check_same_thread=False,
        )
        self._connection.row_factory = sqlite3.Row
        try:
            self._configure()
            self._migrate()
        except BaseException:
            # 初始化失败必须释放句柄，否则 Windows 上存档文件保持锁定。
            self._connection.close()
            raise

    def close(self) -> None:
        with self._lock:
            self._connection.close()

    def integrity_check(self) -> str:
        with self._lock:
            rows = self._connection.execute("PRAGMA quick_check").fetchall()
        messages = [str(row[0]) for row in rows]
        return "ok" if messages == ["ok"] else "; ".join(messages)[:1_000]

    def checkpoint(self) -> dict[str, int]:
        if self.path == ":memory:":
            return {"busy": 0, "log_frames": 0, "checkpointed_frames": 0}
        with self._lock:
            row = self._connection.execute("PRAGMA wal_checkpoint(PASSIVE)").fetchone()
        return {
            "busy": int(row[0]),
            "log_frames": int(row[1]),
            "checkpointed_frames": int(row[2]),
        }

    def backup_to(self, destination: str | Path) -> None:
        target_path = Path(destination).resolve()
        target_path.parent.mkdir(parents=True, exist_ok=True)
        target = sqlite3.connect(target_path, timeout=10.0)
        try:
            if self.path == ":memory:":
                with self._lock:
                    self._connection.backup(target)
            else:
                # 独立源连接执行备份：不持有主连接锁，事件循环上的查询不会被备份阻塞。
                source = sqlite3.connect(self.path, timeout=10.0)
                try:
                    source.backup(target)
                finally:
                    source.close()
            result = str(target.execute("PRAGMA quick_check").fetchone()[0])
            if result != "ok":
                raise MemoryStoreError(f"Heartloom backup integrity check failed: {result}")
        finally:
            target.close()

    def _read_schema_version(self) -> int | None:
        try:
            row = self._connection.execute(
                "SELECT value FROM heartloom_meta WHERE key = 'schema_version'"
            ).fetchone()
        except sqlite3.OperationalError:
            return None  # 全新库:meta 表尚未创建
        if row is None:
            return None
        try:
            return int(str(row[0]))
        except (TypeError, ValueError):
            return 0

    def _existing_journey_ids(self) -> list[str]:
        rows = self._connection.execute(
            """
            SELECT save_id FROM memory_entries
            UNION SELECT save_id FROM life_outbox
            UNION SELECT save_id FROM life_events
            """
        ).fetchall()
        return [str(row["save_id"]) for row in rows]

    def _journey_anchor_real(self, save_id: str) -> int:
        """旅程世界时钟锚点 = 该旅程最早一条记忆/生活事件的真实时刻。"""
        row = self._connection.execute(
            "SELECT MIN(created_at) AS first_at FROM memory_entries WHERE save_id = ?",
            (save_id,),
        ).fetchone()
        if row is not None and row["first_at"] is not None:
            return int(row["first_at"])
        row = self._connection.execute(
            "SELECT MIN(occurred_at_unix) AS first_at FROM life_events WHERE save_id = ?",
            (save_id,),
        ).fetchone()
        if row is not None and row["first_at"] is not None:
            return int(row["first_at"])
        return int(time.time())

    def _journey_clock(self, save_id: str) -> tuple[int, float, float]:
        with self._lock:
            row = self._connection.execute(
                "SELECT anchor_real, world_value, rate FROM journey_clock WHERE save_id = ?",
                (save_id,),
            ).fetchone()
            if row is not None:
                return int(row["anchor_real"]), float(row["world_value"]), float(row["rate"])
            anchor = self._journey_anchor_real(save_id)
            with self._connection:
                self._connection.execute(
                    "INSERT OR IGNORE INTO journey_clock(save_id, anchor_real, world_value, rate) "
                    "VALUES (?, ?, 0.0, 1.0)",
                    (save_id, anchor),
                )
            return anchor, 0.0, 1.0

    def world_now(self, save_id: str) -> float:
        """旅程当前世界时间(REAL,单位 = 世界天)。唯一读取现实时钟的位置。"""
        return self.world_from_real(save_id, time.time())

    def world_from_real(self, save_id: str, real_ts: float) -> float:
        anchor, world_value, rate = self._journey_clock(save_id)
        return world_value + (float(real_ts) - anchor) / 86400.0 * rate

    def set_journey_rate(self, save_id: str, rate: float) -> None:
        """Phase 2+(离线推演倍率)入口:重锚定时钟并换挡,保证时间连续。"""
        if rate <= 0:
            raise MemoryStoreError("world clock rate must be positive")
        with self._lock, self._connection:
            self._connection.execute(
                """
                INSERT INTO journey_clock(save_id, anchor_real, world_value, rate)
                VALUES (?, ?, ?, ?)
                ON CONFLICT(save_id) DO UPDATE SET
                    anchor_real = excluded.anchor_real,
                    world_value = excluded.world_value,
                    rate = excluded.rate
                """,
                (save_id, int(time.time()), self.world_now(save_id), float(rate)),
            )

    def _configure(self) -> None:
        with self._lock:
            self._connection.execute("PRAGMA foreign_keys = ON")
            self._connection.execute("PRAGMA busy_timeout = 5000")
            self._connection.execute("PRAGMA synchronous = NORMAL")
            if self.path != ":memory:":
                self._connection.execute("PRAGMA journal_mode = WAL")

    def _migrate(self) -> None:
        schema = """
        CREATE TABLE IF NOT EXISTS heartloom_meta (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS conversation_events (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            save_id TEXT NOT NULL,
            message_id TEXT NOT NULL,
            request_id TEXT NOT NULL DEFAULT '',
            sender TEXT NOT NULL CHECK(sender IN ('user', 'ai')),
            role_id TEXT NOT NULL DEFAULT '',
            text TEXT NOT NULL,
            event_type TEXT NOT NULL DEFAULT 'chat',
            audience_json TEXT NOT NULL DEFAULT '[]',
            created_at INTEGER NOT NULL,
            recorded_at INTEGER NOT NULL,
            UNIQUE(save_id, message_id)
        );
        CREATE INDEX IF NOT EXISTS idx_events_save_time
            ON conversation_events(save_id, created_at DESC, id DESC);
        CREATE INDEX IF NOT EXISTS idx_events_save_role
            ON conversation_events(save_id, role_id, created_at DESC);

        CREATE TABLE IF NOT EXISTS memory_entries (
            memory_id TEXT PRIMARY KEY,
            save_id TEXT NOT NULL,
            scope_role_id TEXT NOT NULL DEFAULT '*',
            kind TEXT NOT NULL,
            title TEXT NOT NULL DEFAULT '',
            content TEXT NOT NULL,
            trigger_terms_json TEXT NOT NULL DEFAULT '[]',
            always_active INTEGER NOT NULL DEFAULT 0,
            priority INTEGER NOT NULL DEFAULT 0,
            importance REAL NOT NULL DEFAULT 0.5,
            confidence REAL NOT NULL DEFAULT 1.0,
            valence REAL NOT NULL DEFAULT 0.0,
            half_life_days REAL NOT NULL DEFAULT 90.0,
            influence_json TEXT NOT NULL DEFAULT '{}',
            source TEXT NOT NULL DEFAULT 'manual',
            source_event_id TEXT NOT NULL DEFAULT '',
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            last_recalled_at INTEGER NOT NULL DEFAULT 0,
            recall_count INTEGER NOT NULL DEFAULT 0,
            enabled INTEGER NOT NULL DEFAULT 1,
            intrinsic REAL NOT NULL DEFAULT 1.0
        );
        CREATE INDEX IF NOT EXISTS idx_memory_scope
            ON memory_entries(save_id, scope_role_id, enabled, importance DESC);
        CREATE INDEX IF NOT EXISTS idx_memory_updated
            ON memory_entries(save_id, updated_at DESC);
        CREATE UNIQUE INDEX IF NOT EXISTS idx_memory_source_unique
            ON memory_entries(save_id, source, source_event_id, scope_role_id)
            WHERE source_event_id != '';

        CREATE TABLE IF NOT EXISTS memory_terms (
            memory_id TEXT NOT NULL REFERENCES memory_entries(memory_id) ON DELETE CASCADE,
            term TEXT NOT NULL,
            weight REAL NOT NULL DEFAULT 1.0,
            PRIMARY KEY(memory_id, term)
        );
        CREATE INDEX IF NOT EXISTS idx_memory_terms_term
            ON memory_terms(term, memory_id);

        CREATE TABLE IF NOT EXISTS replay_cache (
            save_id TEXT NOT NULL,
            request_id TEXT NOT NULL,
            role_id TEXT NOT NULL,
            response_json TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            PRIMARY KEY(save_id, request_id)
        );
        CREATE INDEX IF NOT EXISTS idx_replay_created
            ON replay_cache(created_at);

        CREATE TABLE IF NOT EXISTS session_state (
            save_id TEXT PRIMARY KEY,
            selected_role_id TEXT NOT NULL DEFAULT '',
            turn_index INTEGER NOT NULL DEFAULT 0,
            last_message_id TEXT NOT NULL DEFAULT '',
            updated_at INTEGER NOT NULL
        );

        CREATE TABLE IF NOT EXISTS life_state (
            save_id TEXT PRIMARY KEY,
            selected_role_id TEXT NOT NULL DEFAULT '',
            snapshot_json TEXT NOT NULL DEFAULT '{}',
            last_user_activity_at INTEGER NOT NULL DEFAULT 0,
            last_sync_at INTEGER NOT NULL DEFAULT 0,
            next_event_at INTEGER NOT NULL DEFAULT 0,
            last_event_at INTEGER NOT NULL DEFAULT 0,
            last_role_id TEXT NOT NULL DEFAULT '',
            consecutive_failures INTEGER NOT NULL DEFAULT 0,
            updated_at INTEGER NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_life_state_due
            ON life_state(next_event_at, last_sync_at);

        CREATE TABLE IF NOT EXISTS life_outbox (
            delivery_id TEXT PRIMARY KEY,
            save_id TEXT NOT NULL,
            role_id TEXT NOT NULL,
            kind TEXT NOT NULL DEFAULT 'proactive',
            payload_json TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            available_at INTEGER NOT NULL,
            acked_at INTEGER NOT NULL DEFAULT 0,
            world_created_at REAL NOT NULL DEFAULT 0
        );
        CREATE INDEX IF NOT EXISTS idx_life_outbox_pending
            ON life_outbox(save_id, acked_at, available_at, created_at);

        CREATE TABLE IF NOT EXISTS life_events (
            event_id         TEXT NOT NULL,
            save_id          TEXT NOT NULL,
            role_id          TEXT NOT NULL,
            target_role      TEXT NOT NULL DEFAULT '',
            action           TEXT NOT NULL,
            description      TEXT NOT NULL DEFAULT '',
            occurred_at_unix INTEGER NOT NULL,
            world_occurred_at REAL NOT NULL DEFAULT 0,
            stat_changes_json TEXT NOT NULL DEFAULT '{}',
            created_at       INTEGER NOT NULL,
            PRIMARY KEY (event_id, save_id)
        );
        CREATE INDEX IF NOT EXISTS idx_life_events_save_time
            ON life_events(save_id, occurred_at_unix);

        CREATE TABLE IF NOT EXISTS digest_state (
            save_id         TEXT NOT NULL,
            role_id         TEXT NOT NULL,
            day_key         TEXT NOT NULL,   -- "YYYY-MM-DD"
            memory_id       TEXT NOT NULL DEFAULT '',
            created_at      INTEGER NOT NULL,
            PRIMARY KEY (save_id, role_id, day_key)
        );

        CREATE TABLE IF NOT EXISTS milestones (
            save_id          TEXT NOT NULL,
            milestone_id     TEXT NOT NULL,
            unlocked_at      INTEGER NOT NULL,
            source_memory_id TEXT NOT NULL DEFAULT '',
            PRIMARY KEY (save_id, milestone_id)
        );

        CREATE TABLE IF NOT EXISTS journey_clock (
            save_id     TEXT PRIMARY KEY,
            anchor_real INTEGER NOT NULL,
            world_value REAL NOT NULL DEFAULT 0.0,
            rate        REAL NOT NULL DEFAULT 1.0
        );

        CREATE TABLE IF NOT EXISTS memory_links (
            link_id          TEXT PRIMARY KEY,
            save_id          TEXT NOT NULL,
            src_memory_id    TEXT NOT NULL,
            dst_memory_id    TEXT NOT NULL,
            link_type        TEXT NOT NULL
                             CHECK(link_type IN ('causal','association','spread','milestone','conflict')),
            link_strength    REAL NOT NULL DEFAULT 0.5,
            reason           TEXT NOT NULL DEFAULT '',
            world_created_at REAL NOT NULL,
            UNIQUE(src_memory_id, dst_memory_id, link_type)
        );
        CREATE INDEX IF NOT EXISTS idx_links_src
            ON memory_links(save_id, src_memory_id, link_strength DESC);
        CREATE INDEX IF NOT EXISTS idx_links_dst
            ON memory_links(save_id, dst_memory_id);
        CREATE INDEX IF NOT EXISTS idx_links_type
            ON memory_links(save_id, link_type);

        CREATE TABLE IF NOT EXISTS role_milestones (
            milestone_id      TEXT PRIMARY KEY,
            save_id           TEXT NOT NULL,
            role_id           TEXT NOT NULL,
            rule_id           TEXT NOT NULL,
            title             TEXT NOT NULL DEFAULT '',
            description       TEXT NOT NULL DEFAULT '',
            icon              TEXT NOT NULL DEFAULT '',
            source_memory_id  TEXT NOT NULL DEFAULT '',
            unlocked_world_at REAL NOT NULL,
            created_at        INTEGER NOT NULL,
            UNIQUE(save_id, role_id, rule_id)
        );
        CREATE INDEX IF NOT EXISTS idx_role_ms_save
            ON role_milestones(save_id, role_id, unlocked_world_at DESC);

        -- ADR-009(schema v8):实体-主张层。纯新增表,旧库由 executescript
        -- 直接建表,无数据回填;当前事实 = claims.world_to IS NULL。
        CREATE TABLE IF NOT EXISTS entities (
            entity_id    TEXT PRIMARY KEY,
            save_id      TEXT NOT NULL,
            kind         TEXT NOT NULL DEFAULT 'concept',
            name         TEXT NOT NULL,
            name_norm    TEXT NOT NULL,
            aliases_json TEXT NOT NULL DEFAULT '[]',
            world_created_at REAL NOT NULL DEFAULT 0,
            world_updated_at REAL NOT NULL DEFAULT 0,
            UNIQUE (save_id, name_norm)
        );
        CREATE INDEX IF NOT EXISTS idx_entities_save_norm
            ON entities(save_id, name_norm);

        CREATE TABLE IF NOT EXISTS claims (
            claim_id    TEXT PRIMARY KEY,
            save_id     TEXT NOT NULL,
            subject_entity_id TEXT NOT NULL,
            predicate   TEXT NOT NULL,
            object_entity_id  TEXT,
            object_text TEXT NOT NULL DEFAULT '',
            source_memory_id  TEXT NOT NULL DEFAULT '',
            confidence  REAL NOT NULL DEFAULT 0.8,
            world_from  REAL NOT NULL DEFAULT 0,
            world_to    REAL,
            superseded_by_claim_id TEXT,
            created_at  INTEGER NOT NULL,
            updated_at  INTEGER NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_claims_subject
            ON claims(save_id, subject_entity_id, predicate);
        CREATE INDEX IF NOT EXISTS idx_claims_current
            ON claims(save_id, subject_entity_id) WHERE world_to IS NULL;
        CREATE INDEX IF NOT EXISTS idx_claims_source
            ON claims(save_id, source_memory_id);

        CREATE TABLE IF NOT EXISTS state_events (
            event_id     TEXT PRIMARY KEY,
            save_id      TEXT NOT NULL,
            role_id      TEXT NOT NULL,
            kind         TEXT NOT NULL,
            delta_json   TEXT NOT NULL DEFAULT '{}',
            world_time   REAL NOT NULL,
            real_unix    INTEGER NOT NULL,
            note         TEXT NOT NULL DEFAULT ''
        );
        CREATE INDEX IF NOT EXISTS idx_state_events_save_world
            ON state_events(save_id, role_id, world_time);

        CREATE TABLE IF NOT EXISTS mood_baseline (
            save_id          TEXT NOT NULL,
            role_id          TEXT NOT NULL,
            pleasure         REAL NOT NULL DEFAULT 0,
            arousal          REAL NOT NULL DEFAULT 0,
            dominance        REAL NOT NULL DEFAULT 0,
            world_updated_at REAL NOT NULL DEFAULT 0,
            updated_at       INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (save_id, role_id)
        );

        -- ADR-016(schema v11):故事脊椎运行时状态。剧本内容在 JSON 文件里
        -- (beats_path),库里只存按存档的推进状态与历史;spine_json 冻结装载
        -- 时的节拍序号快照,便于追溯"当时她按什么顺序经历"。
        CREATE TABLE IF NOT EXISTS plot_state (
            save_id            TEXT NOT NULL,
            plot_id            TEXT NOT NULL,
            spine_json         TEXT NOT NULL DEFAULT '[]',
            current_beat_id    TEXT NOT NULL DEFAULT '',
            entered_world_day  REAL NOT NULL DEFAULT 0,
            started_world_day  REAL NOT NULL DEFAULT 0,
            history_json       TEXT NOT NULL DEFAULT '[]',
            updated_at         INTEGER NOT NULL,
            PRIMARY KEY (save_id, plot_id)
        );

        -- ADR-016 修订1:导演注入账本。谁、何时、对哪条脊椎动了什么、她感知到
        -- 什么(observation 必填是 service 层的校验,库里只留事实)。可审计、
        -- 可回滚的依据;注入的事件本身走 life_events(event_id 前缀 director-)。
        CREATE TABLE IF NOT EXISTS director_ledger (
            entry_id     TEXT PRIMARY KEY,
            save_id      TEXT NOT NULL,
            plot_id      TEXT NOT NULL,
            beat_id      TEXT NOT NULL DEFAULT '',
            action       TEXT NOT NULL,
            observation  TEXT NOT NULL DEFAULT '',
            payload_json TEXT NOT NULL DEFAULT '{}',
            world_day    REAL NOT NULL DEFAULT 0,
            created_at   INTEGER NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_director_ledger_save
            ON director_ledger(save_id, created_at DESC);
        """
        # ADR-001 Phase 1:升级到 v6 前强制备份(文件库;可重复执行,已是 v6 不重复备份)
        stored_version = self._read_schema_version()
        if stored_version is not None and stored_version < 6 and self.path != ":memory:":
            self.backup_to(str(self.path) + ".pre-v6.backup")
        # v7(#23 收尾):digest/weekly 切世界时间,升级前同样强制备份
        if stored_version is not None and stored_version < 7 and self.path != ":memory:":
            self.backup_to(str(self.path) + ".pre-v7.backup")
        # v8(ADR-009):实体-主张层,纯新增表零回填,备份惯例照旧
        if stored_version is not None and stored_version < 8 and self.path != ":memory:":
            self.backup_to(str(self.path) + ".pre-v8.backup")
        # v9(ADR-012):PAD 心境基线,纯新增表零回填,备份惯例照旧
        if stored_version is not None and stored_version < 9 and self.path != ":memory:":
            self.backup_to(str(self.path) + ".pre-v9.backup")
        # v10(ADR-014):艾宾浩斯正式化,存量 intrinsic 按倒数重映射,升级前备份
        if stored_version is not None and stored_version < 10 and self.path != ":memory:":
            self.backup_to(str(self.path) + ".pre-v10.backup")
        # v11(ADR-016):节拍状态,纯新增表零回填,备份惯例照旧
        if stored_version is not None and stored_version < 11 and self.path != ":memory:":
            self.backup_to(str(self.path) + ".pre-v11.backup")
        with self._lock, self._connection:
            self._connection.executescript(schema)
            stored_version = self._read_schema_version()
            if stored_version is not None and stored_version > SCHEMA_VERSION:
                raise MemoryStoreError(
                    f"Heartloom database schema version {stored_version} is newer "
                    f"than this build supports ({SCHEMA_VERSION}); upgrade the app to open this save"
                )
            # 老库迁移：为已存在的 life_events 表补充 target_role 列（幂等）
            columns = {
                str(row["name"])
                for row in self._connection.execute(
                    "PRAGMA table_info(life_events)"
                ).fetchall()
            }
            if "target_role" not in columns:
                self._connection.execute(
                    "ALTER TABLE life_events ADD COLUMN target_role TEXT NOT NULL DEFAULT ''"
                )
            # ===== v6(ADR-001):world_time 列守卫(幂等) =====
            memory_columns = {
                str(row["name"])
                for row in self._connection.execute(
                    "PRAGMA table_info(memory_entries)"
                ).fetchall()
            }
            for ddl in (
                "ALTER TABLE memory_entries ADD COLUMN world_created_at REAL NOT NULL DEFAULT 0",
                "ALTER TABLE memory_entries ADD COLUMN world_updated_at REAL NOT NULL DEFAULT 0",
                "ALTER TABLE memory_entries ADD COLUMN last_recalled_world REAL NOT NULL DEFAULT 0",
                "ALTER TABLE memory_entries ADD COLUMN lifecycle TEXT NOT NULL DEFAULT 'active'",
                "ALTER TABLE memory_entries ADD COLUMN lifecycle_changed_world REAL NOT NULL DEFAULT 0",
                "ALTER TABLE memory_entries ADD COLUMN is_second_hand INTEGER NOT NULL DEFAULT 0",
                "ALTER TABLE memory_entries ADD COLUMN embedding_json TEXT",
                "ALTER TABLE memory_entries ADD COLUMN embedding_model TEXT NOT NULL DEFAULT ''",
                "ALTER TABLE memory_entries ADD COLUMN intrinsic REAL NOT NULL DEFAULT 0.5",
            ):
                column_name = ddl.split("ADD COLUMN ", 1)[1].split(" ", 1)[0]
                if column_name not in memory_columns:
                    self._connection.execute(ddl)
            outbox_columns = {
                str(row["name"])
                for row in self._connection.execute(
                    "PRAGMA table_info(life_outbox)"
                ).fetchall()
            }
            if "world_created_at" not in outbox_columns:
                self._connection.execute(
                    "ALTER TABLE life_outbox ADD COLUMN world_created_at REAL NOT NULL DEFAULT 0"
                )
            # ===== v7(#23 收尾):life_events 世界日列 + 旧数据回填(幂等) =====
            life_columns = {
                str(row["name"])
                for row in self._connection.execute(
                    "PRAGMA table_info(life_events)"
                ).fetchall()
            }
            if "world_occurred_at" not in life_columns:
                self._connection.execute(
                    "ALTER TABLE life_events ADD COLUMN world_occurred_at REAL NOT NULL DEFAULT 0"
                )
            # 索引在守卫 ALTER 之后建(旧库先补列;新库 CREATE TABLE 已含该列)
            self._connection.execute(
                "CREATE INDEX IF NOT EXISTS idx_life_events_save_world "
                "ON life_events(save_id, world_occurred_at)"
            )
            if stored_version is not None and stored_version < 7:
                # 既有 life_events 按当前时钟线性映射到世界日(rate 变更史导致
                # 的偏差与 v6 记忆回填同口径,属已接受近似)。
                event_saves = [
                    str(row["save_id"])
                    for row in self._connection.execute(
                        "SELECT DISTINCT save_id FROM life_events"
                    ).fetchall()
                ]
                for event_save in event_saves:
                    anchor, world_value, rate = self._journey_clock(event_save)
                    self._connection.execute(
                        """
                        UPDATE life_events
                        SET world_occurred_at = MAX(0.0, ? + (occurred_at_unix - ?) / 86400.0 * ?)
                        WHERE save_id = ?
                        """,
                        (world_value, anchor, rate, event_save),
                    )
                # 既有 digest_state 的现实日期键映射为世界日键(幂等映射回填,
                # ADR-001:否则升级后同一天可能被二次 digest)。
                for row in self._connection.execute(
                    "SELECT save_id, role_id, day_key, memory_id, created_at FROM digest_state"
                ).fetchall():
                    old_key = str(row["day_key"])
                    parts = old_key.split("-")
                    if len(parts) != 3:
                        continue
                    year, month, day = int(parts[0]), int(parts[1]), int(parts[2])
                    try:
                        noon = int(time.mktime((year, month, day, 12, 0, 0, -1, -1, -1)))
                    except (OverflowError, ValueError):
                        continue
                    world_day = int(self.world_from_real(str(row["save_id"]), noon))
                    self._connection.execute(
                        """
                        INSERT INTO digest_state(save_id, role_id, day_key, memory_id, created_at)
                        VALUES (?, ?, ?, ?, ?)
                        ON CONFLICT(save_id, role_id, day_key) DO NOTHING
                        """,
                        (
                            str(row["save_id"]),
                            str(row["role_id"]),
                            f"w{world_day:04d}",
                            str(row["memory_id"]),
                            int(row["created_at"]),
                        ),
                    )
            # 既有旅程的时钟锚点初始化(新旅程在首次 world_now 时惰性创建)
            if stored_version is None or stored_version < 6:
                # 二手传闻标记:传播链记忆(heard_from_*)回填(ADR-001 D5)
                self._connection.execute(
                    "UPDATE memory_entries SET is_second_hand = 1 "
                    "WHERE source LIKE 'heard_from_%' AND is_second_hand = 0"
                )
                for save_id in self._existing_journey_ids():
                    anchor = self._journey_anchor_real(save_id)
                    self._connection.execute(
                        "INSERT OR IGNORE INTO journey_clock(save_id, anchor_real, world_value, rate) "
                        "VALUES (?, ?, 0.0, 1.0)",
                        (save_id, anchor),
                    )
                # world 列回填:经各旅程时钟换算,确定性幂等(仅升级时执行一次)
                for save_id in self._existing_journey_ids():
                    anchor, world_value, rate = self._journey_clock(save_id)
                    memory_rows = self._connection.execute(
                        "SELECT memory_id, created_at, updated_at, last_recalled_at "
                        "FROM memory_entries WHERE save_id = ?",
                        (save_id,),
                    ).fetchall()
                    self._connection.executemany(
                        """
                        UPDATE memory_entries
                        SET world_created_at = ?, world_updated_at = ?, last_recalled_world = ?
                        WHERE memory_id = ?
                        """,
                        [
                            (
                                world_value + (int(row["created_at"]) - anchor) / 86400.0 * rate,
                                world_value + (int(row["updated_at"]) - anchor) / 86400.0 * rate,
                                (
                                    world_value + (int(row["last_recalled_at"]) - anchor) / 86400.0 * rate
                                    if int(row["last_recalled_at"]) > 0
                                    else 0.0
                                ),
                                str(row["memory_id"]),
                            )
                            for row in memory_rows
                        ],
                    )
                    outbox_rows = self._connection.execute(
                        "SELECT delivery_id, created_at FROM life_outbox WHERE save_id = ?",
                        (save_id,),
                    ).fetchall()
                    self._connection.executemany(
                        "UPDATE life_outbox SET world_created_at = ? WHERE delivery_id = ?",
                        [
                            (
                                world_value + (int(row["created_at"]) - anchor) / 86400.0 * rate,
                                str(row["delivery_id"]),
                            )
                            for row in outbox_rows
                        ],
                    )
            # ===== v10(ADR-014):艾宾浩斯正式化,存量 intrinsic 倒数重映射 =====
            # 旧实现 effective_half_life = half_life / intrinsic 把"越常回忆
            # 越慢忘"的护盾写反成了"越快忘";新语义 S = half_life × intrinsic。
            # 迁移瞬间保持每条记忆的有效半衰期不变:intrinsic' = 1/intrinsic,
            # clamp [1.0, 4.0](旧值域 [0.5,1.0] 映射到 [1.0,2.0],完全等价;
            # 罕见的 <0.25 值封顶 4.0,与新的稳定度上限一致)。
            if stored_version is not None and stored_version < 10:
                self._connection.execute(
                    """
                    UPDATE memory_entries
                    SET intrinsic = MIN(?, MAX(1.0, 1.0 / MAX(0.05, intrinsic)))
                    """,
                    (WAKE_REWARD_CAP,),
                )
            self._set_meta("schema_version", str(SCHEMA_VERSION))
            self._set_meta("engine", "heartloom")
            self._set_meta("display_name", HEARTLOOM_DISPLAY_NAME)

    def record_event(
        self,
        *,
        save_id: str,
        message_id: str,
        sender: str,
        text: str,
        role_id: str = "",
        request_id: str = "",
        event_type: str = "chat",
        audience_roles: Iterable[str] = (),
        created_at: int | None = None,
    ) -> None:
        normalized_text = _clean_text(text, 8_000)
        if not normalized_text or sender not in {"user", "ai"}:
            return
        normalized_message_id = _safe_source_id(message_id, normalized_text)
        normalized_role = role_id if role_id in self.role_ids else ""
        normalized_audience = [
            item for item in dict.fromkeys(map(str, audience_roles)) if item in self.role_ids
        ]
        if not normalized_audience:
            normalized_audience = list(self.role_ids)
        timestamp = max(1, int(created_at or time.time()))
        now = int(time.time())
        with self._lock, self._connection:
            self._connection.execute(
                """
                INSERT INTO conversation_events (
                    save_id, message_id, request_id, sender, role_id, text,
                    event_type, audience_json, created_at, recorded_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(save_id, message_id) DO UPDATE SET
                    request_id = excluded.request_id,
                    sender = excluded.sender,
                    role_id = excluded.role_id,
                    text = excluded.text,
                    event_type = excluded.event_type,
                    audience_json = excluded.audience_json,
                    created_at = excluded.created_at
                """,
                (
                    save_id,
                    normalized_message_id,
                    _clean_text(request_id, 192),
                    sender,
                    normalized_role,
                    normalized_text,
                    event_type if event_type in {"chat", "action"} else "chat",
                    _json(normalized_audience),
                    timestamp,
                    now,
                ),
            )

    def recent_events(
        self,
        save_id: str,
        role_id: str,
        limit: int = 24,
        exclude_message_id: str = "",
    ) -> list[dict[str, Any]]:
        requested = max(1, min(128, int(limit)))
        with self._lock:
            rows = self._connection.execute(
                """
                SELECT message_id, sender, role_id, text, event_type,
                       audience_json, created_at
                FROM conversation_events
                WHERE save_id = ? AND message_id != ?
                ORDER BY created_at DESC, id DESC
                LIMIT ?
                """,
                (save_id, exclude_message_id, requested * 4),
            ).fetchall()
        result: list[dict[str, Any]] = []
        for row in rows:
            audience = _json_list(row["audience_json"])
            if audience and role_id not in audience:
                continue
            event = {
                "id": row["message_id"],
                "sender": row["sender"],
                "text": row["text"],
                "event_type": row["event_type"],
                "created_at": int(row["created_at"]),
                "audience_roles": audience,
            }
            if row["sender"] == "ai" and row["role_id"] in self.role_ids:
                event["role_id"] = row["role_id"]
            result.append(event)
            if len(result) >= requested:
                break
        result.reverse()
        return result

    def put_memory(self, raw: dict[str, Any], *, source: str = "manual") -> dict[str, Any]:
        save_id = _clean_text(raw.get("save_id", ""), 64)
        if not save_id:
            raise MemoryStoreError("save_id is required")
        scope = str(raw.get("scope_role_id", SHARED_SCOPE)).strip()
        if scope != SHARED_SCOPE and scope not in self.role_ids:
            raise MemoryStoreError("scope_role_id is invalid")
        kind = str(raw.get("kind", "worldbook" if source == "manual" else "episodic"))
        if kind not in MEMORY_KINDS:
            raise MemoryStoreError("memory kind is invalid")
        content = _clean_text(raw.get("content", ""), 8_000)
        if not content:
            raise MemoryStoreError("memory content is required")
        title = _clean_text(raw.get("title", ""), 120)
        source_event_id = _clean_text(raw.get("source_event_id", ""), 192)
        memory_id = _clean_text(raw.get("memory_id", ""), 80)
        if source_event_id:
            with self._lock:
                source_row = self._connection.execute(
                    """
                    SELECT memory_id FROM memory_entries
                    WHERE save_id = ? AND source = ? AND source_event_id = ?
                      AND scope_role_id = ?
                    """,
                    (save_id, source, source_event_id, scope),
                ).fetchone()
            if source_row:
                memory_id = str(source_row["memory_id"])
        if not memory_id:
            if source_event_id:
                memory_id = _deterministic_memory_id(save_id, source, source_event_id, scope)
            else:
                memory_id = uuid.uuid4().hex
        if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_-]{15,79}", memory_id):
            raise MemoryStoreError("memory_id is invalid")

        triggers = _clean_terms(raw.get("trigger_terms", []), content)
        influence = _clean_influence(raw.get("influence", {}), source == "manual")
        always_active = bool(raw.get("always_active", False))
        priority = _bounded_int(raw.get("priority", 0), -10, 10, "priority")
        importance = _bounded_float(raw.get("importance", 0.65), 0.0, 1.0, "importance")
        confidence = _bounded_float(raw.get("confidence", 1.0), 0.0, 1.0, "confidence")
        valence = _bounded_float(raw.get("valence", 0.0), -1.0, 1.0, "valence")
        intrinsic = _bounded_float(raw.get("intrinsic", 1.0), 0.0, 4.0, "intrinsic")
        default_half_life = 0.0 if source == "manual" else 120.0
        half_life = _bounded_float(
            raw.get("half_life_days", default_half_life), 0.0, 36_500.0, "half_life_days"
        )
        enabled = bool(raw.get("enabled", True))
        now = int(time.time())
        world_now_value = self.world_now(save_id)
        is_second_hand = 1 if source.startswith("heard_from_") else 0

        with self._lock, self._connection:
            existing = self._connection.execute(
                "SELECT created_at FROM memory_entries WHERE memory_id = ?",
                (memory_id,),
            ).fetchone()
            created_at = int(existing["created_at"]) if existing else now
            write = self._connection.execute(
                """
                INSERT INTO memory_entries (
                    memory_id, save_id, scope_role_id, kind, title, content,
                    trigger_terms_json, always_active, priority, importance,
                    confidence, valence, half_life_days, influence_json, source,
                    source_event_id, created_at, updated_at, enabled,
                    world_created_at, world_updated_at, is_second_hand, intrinsic
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(memory_id) DO UPDATE SET
                    scope_role_id = excluded.scope_role_id,
                    kind = excluded.kind,
                    title = excluded.title,
                    content = excluded.content,
                    embedding_json = CASE WHEN memory_entries.content = excluded.content
                                          THEN memory_entries.embedding_json END,
                    embedding_model = CASE WHEN memory_entries.content = excluded.content
                                           THEN memory_entries.embedding_model ELSE '' END,
                    trigger_terms_json = excluded.trigger_terms_json,
                    always_active = excluded.always_active,
                    priority = excluded.priority,
                    importance = excluded.importance,
                    confidence = excluded.confidence,
                    valence = excluded.valence,
                    half_life_days = excluded.half_life_days,
                    influence_json = excluded.influence_json,
                    updated_at = excluded.updated_at,
                    enabled = excluded.enabled,
                    world_updated_at = excluded.world_updated_at,
                    intrinsic = MAX(memory_entries.intrinsic, excluded.intrinsic)
                WHERE memory_entries.save_id = excluded.save_id
                """,
                (
                    memory_id,
                    save_id,
                    scope,
                    kind,
                    title,
                    content,
                    _json(triggers),
                    int(always_active),
                    priority,
                    importance,
                    confidence,
                    valence,
                    half_life,
                    _json(influence),
                    source,
                    source_event_id,
                    created_at,
                    now,
                    int(enabled),
                    world_now_value,
                    world_now_value,
                    is_second_hand,
                    intrinsic,
                ),
            )
            if write.rowcount != 1:
                raise MemoryStoreError("memory_id does not belong to this save")
            self._connection.execute("DELETE FROM memory_terms WHERE memory_id = ?", (memory_id,))
            explicit = set(triggers)
            weighted_terms = _extract_terms(content)
            for term in explicit:
                weighted_terms[term] = max(3.0, weighted_terms.get(term, 0.0))
            self._connection.executemany(
                "INSERT INTO memory_terms(memory_id, term, weight) VALUES (?, ?, ?)",
                [(memory_id, term, weight) for term, weight in weighted_terms.items()],
            )
            self._set_meta("last_write_at", str(now))
            if existing is None:
                # ADR-001 D4:新记忆入库即增量建边(更新不重建;候选集有界,
                # 与写入同事务执行,离线批量下逐条成本有界)
                self.build_links_for_memory(memory_id)
                self._detect_conflicts(memory_id, save_id)
        return self.get_memory(save_id, memory_id) or {}

    def remember_user_turn(
        self,
        *,
        save_id: str,
        source_event_id: str,
        text: str,
    ) -> dict[str, Any]:
        kind = _classify_memory(text)
        # 组合后整体过一遍 _clean_text:其 NFKC 归一化会改写全角标点,
        # 查找键必须与 put_memory 实际存储的内容逐字节一致
        content = _clean_text(f"主人曾说：{_clean_text(text, 4_000)}", 8_000)
        importance = _estimate_importance(text)
        with self._lock, self._connection:
            row = self._connection.execute(
                """
                SELECT memory_id, importance, world_created_at, intrinsic
                FROM memory_entries
                WHERE save_id = ? AND scope_role_id = ? AND source = 'conversation_user'
                  AND content = ? AND enabled = 1
                ORDER BY created_at DESC
                LIMIT 1
                """,
                (save_id, SHARED_SCOPE, content),
            ).fetchone()
            world_now_value = self.world_now(save_id)
            if (
                row is not None
                and world_now_value - float(row["world_created_at"])
                <= USER_TURN_REINFORCEMENT_WINDOW_WORLD_DAYS
            ):
                # 短期内同一动作原文重复:强化既有记忆而非插入逐字副本。
                # 复发是保留价值信号,intrinsic 与唤醒奖励同为乘法稳定度增长。
                self._connection.execute(
                    """
                    UPDATE memory_entries
                    SET updated_at = ?, world_updated_at = ?, confidence = 1.0,
                        importance = MAX(importance, ?),
                        intrinsic = MIN(?, intrinsic * ?)
                    WHERE memory_id = ?
                    """,
                    (
                        int(time.time()),
                        world_now_value,
                        importance,
                        WAKE_REWARD_CAP,
                        WAKE_GROWTH_FACTOR,
                        str(row["memory_id"]),
                    ),
                )
                return self.get_memory(save_id, str(row["memory_id"])) or {}
        return self.put_memory(
            {
                "save_id": save_id,
                "scope_role_id": SHARED_SCOPE,
                "kind": kind,
                "title": _automatic_title(kind),
                "content": content,
                "source_event_id": source_event_id,
                "importance": importance,
                "confidence": 1.0,
                "half_life_days": _automatic_half_life(kind),
            },
            source="conversation_user",
        )

    def _apply_client_stat_deltas(
        self,
        save_id: str,
        snapshot: dict[str, Any],
        decay_state: dict[str, Any],
    ) -> None:
        """#22 协议调和:把客户端自上次同步以来的互动增量并入权威衰减状态。

        互动结算在客户端(Phase 1 范围),而后端按 world_time 持有六项生理
        属性的权威值;不同步这些增量,客户端的喂食/喂水等效果会在下一次
        同步时被权威数值回滚。增量应用后记录 state_events 供审计。
        """
        raw_deltas = snapshot.get("stat_deltas")
        if not isinstance(raw_deltas, dict) or not raw_deltas:
            return
        if not decay_state:
            return
        now = int(time.time())
        for role_id, role_deltas_variant in raw_deltas.items():
            role_key = str(role_id)
            if not isinstance(role_deltas_variant, dict):
                continue
            role_state = decay_state.get(role_key)
            if not isinstance(role_state, dict):
                continue
            stats_variant = role_state.get("stats")
            stats = dict(stats_variant) if isinstance(stats_variant, dict) else {}
            if not stats:
                continue
            applied: dict[str, float] = {}
            for stat, delta_variant in role_deltas_variant.items():
                stat_key = str(stat)
                if stat_key not in stats:
                    continue
                try:
                    delta = float(delta_variant)
                except (TypeError, ValueError):
                    continue
                new_value = max(0.0, min(100.0, float(stats[stat_key]) + delta))
                rounded = round(new_value - float(stats[stat_key]), 2)
                if abs(rounded) < 0.01:
                    continue
                stats[stat_key] = round(new_value, 2)
                applied[stat_key] = rounded
            if not applied:
                continue
            decay_state[role_key]["stats"] = stats
            self._connection.execute(
                """
                INSERT INTO state_events (
                    event_id, save_id, role_id, kind, delta_json, world_time, real_unix, note
                ) VALUES (?, ?, ?, 'interaction_delta', ?, ?, ?, ?)
                """,
                (
                    "ste-" + uuid.uuid4().hex,
                    save_id,
                    role_key,
                    _json(applied),
                    self.world_now(save_id),
                    now,
                    "client interaction reconciliation",
                ),
            )

    def consolidate_duplicate_user_memories(self, save_id: str = "") -> dict[str, int]:
        """合并逐字重复的 conversation_user 记忆(存量清理,幂等)。

        save_id 为空时处理全部旅程。同一旅程内 content 完全相同的对话用户记忆
        只保留 created_at 最早的一条;召回计数取和,置信度/重要度/intrinsic 取
        最大。被合并条目的词条与链接一并删除(链接均为自动增量构建,保留条已
        有自己的邻接)。
        """
        merged = 0
        groups = 0
        with self._lock, self._connection:
            if save_id:
                save_ids = [save_id]
            else:
                save_ids = [
                    str(row["save_id"])
                    for row in self._connection.execute(
                        "SELECT DISTINCT save_id FROM memory_entries WHERE source = 'conversation_user'"
                    )
                ]
            for one_save in save_ids:
                saved_merged, saved_groups = self._consolidate_user_memories_in_save(one_save)
                merged += saved_merged
                groups += saved_groups
        return {"merged": merged, "groups": groups}

    def _consolidate_user_memories_in_save(self, save_id: str) -> tuple[int, int]:
        merged = 0
        groups = 0
        with self._lock, self._connection:
            group_rows = self._connection.execute(
                """
                SELECT content, COUNT(*) AS n
                FROM memory_entries
                WHERE save_id = ? AND source = 'conversation_user' AND enabled = 1
                GROUP BY content
                HAVING n > 1
                """,
                (save_id,),
            ).fetchall()
            for group in group_rows:
                groups += 1
                rows = self._connection.execute(
                    """
                    SELECT memory_id, recall_count, confidence, importance, intrinsic,
                           world_updated_at
                    FROM memory_entries
                    WHERE save_id = ? AND source = 'conversation_user' AND content = ?
                      AND enabled = 1
                    ORDER BY created_at ASC
                    """,
                    (save_id, str(group["content"])),
                ).fetchall()
                keeper_id = str(rows[0]["memory_id"])
                duplicates = [str(row["memory_id"]) for row in rows[1:]]
                if not duplicates:
                    continue
                self._connection.execute(
                    """
                    UPDATE memory_entries
                    SET recall_count = recall_count + ?,
                        confidence = MAX(confidence, ?),
                        importance = MAX(importance, ?),
                        intrinsic = MAX(intrinsic, ?),
                        world_updated_at = MAX(world_updated_at, ?)
                    WHERE memory_id = ?
                    """,
                    (
                        sum(int(row["recall_count"]) for row in rows[1:]),
                        max(float(row["confidence"]) for row in rows[1:]),
                        max(float(row["importance"]) for row in rows[1:]),
                        max(float(row["intrinsic"]) for row in rows[1:]),
                        max(float(row["world_updated_at"]) for row in rows[1:]),
                        keeper_id,
                    ),
                )
                placeholders = ",".join("?" for _ in duplicates)
                self._connection.execute(
                    f"DELETE FROM memory_terms WHERE memory_id IN ({placeholders})",
                    duplicates,
                )
                self._connection.execute(
                    f"DELETE FROM memory_links WHERE src_memory_id IN ({placeholders}) "
                    f"OR dst_memory_id IN ({placeholders})",
                    (*duplicates, *duplicates),
                )
                self._connection.execute(
                    f"DELETE FROM memory_entries WHERE memory_id IN ({placeholders})",
                    duplicates,
                )
                merged += len(duplicates)
        return merged, groups


    def remember_exchange(
        self,
        *,
        save_id: str,
        role_id: str,
        source_event_id: str,
        role_name: str,
        user_text: str,
        reply_text: str,
    ) -> dict[str, Any]:
        combined = (
            f"主人说：{_clean_text(user_text, 2_500)}\n"
            f"{_clean_text(role_name, 80)}回应：{_clean_text(reply_text, 3_500)}"
        )
        return self.put_memory(
            {
                "save_id": save_id,
                "scope_role_id": role_id,
                "kind": "episodic",
                "title": f"与主人的一次对话",
                "content": combined,
                "source_event_id": source_event_id,
                "importance": min(1.0, _estimate_importance(user_text) + 0.08),
                "confidence": 1.0,
                "half_life_days": 120.0,
            },
            source="conversation_exchange",
        )

    def recall_pool(
        self,
        *,
        save_id: str,
        role_id: str,
        query: str,
        limit: int = 24,
        query_vector: list[float] | None = None,
        embedding_model: str = "",
    ) -> list[dict[str, Any]]:
        """混合召回完整候选池(ADR-011 D1):打分/排序/去重,零副作用。

        返回整池(不截断到 limit);不唤醒 dormant、不记访问、不发唤醒奖励
        ——定稿副作用一律由 commit_recall_access 承担。recall() 与服务层
        rerank 前置池共同复用本方法。
        """
        if role_id not in self.role_ids:
            raise MemoryStoreError("role_id is invalid")
        requested = max(1, min(24, int(limit)))
        query_terms = set(_extract_terms(query))
        params: list[Any] = [save_id, SHARED_SCOPE, role_id]
        term_clause = ""
        dormant_clause = ""
        if query_terms:
            placeholders = ",".join("?" for _ in query_terms)
            term_subquery = f"SELECT memory_id FROM memory_terms WHERE term IN ({placeholders})"
            term_clause = f" OR memory_id IN ({term_subquery})"
            # 精确关键词命中可唤醒 dormant 记忆(ADR-001 D5);archived 不可自动激活
            dormant_clause = f" OR (lifecycle = 'dormant' AND memory_id IN ({term_subquery}))"
            params.extend(sorted(query_terms))
            params.extend(sorted(query_terms))
        params.append(max(100, requested * 30))
        sql = f"""
            SELECT * FROM memory_entries
            WHERE save_id = ?
              AND scope_role_id IN (?, ?)
              AND enabled = 1
              AND (
                    (lifecycle = 'active' AND (always_active = 1{term_clause}))
                    {dormant_clause}
              )
            ORDER BY always_active DESC, priority DESC, importance DESC, updated_at DESC
            LIMIT ?
        """
        with self._lock:
            rows = self._connection.execute(sql, params).fetchall()
            # 语义救援扫描(ADR-001;实弹 q6 两轮实证):词法候选池过薄且查询
            # 向量可用时,对池外带向量的活跃记忆补一次余弦扫描——改写式提问
            # (「下雨」vs「雨天」)零词法交集,SQL 阶段即被过滤,打分阶段的
            # 语义入池门槛根本轮不到执行。只在薄池时触发,扫描上限 200 条。
            if (
                query_vector is not None
                and embedding_model
                and len(rows) < max(requested, 8)
            ):
                pool_ids = [str(row["memory_id"]) for row in rows]
                exclude_clause = ""
                rescue_params: list[Any] = [save_id, SHARED_SCOPE, role_id, embedding_model]
                if pool_ids:
                    exclude_clause = (
                        f" AND memory_id NOT IN ({','.join('?' for _ in pool_ids)})"
                    )
                    rescue_params.extend(pool_ids)
                rescue = self._connection.execute(
                    f"""
                    SELECT * FROM memory_entries
                    WHERE save_id = ? AND scope_role_id IN (?, ?) AND enabled = 1
                      AND lifecycle = 'active' AND embedding_json IS NOT NULL
                      AND embedding_json != '' AND embedding_model = ?
                      {exclude_clause}
                    ORDER BY world_updated_at DESC LIMIT 200
                    """,
                    rescue_params,
                ).fetchall()
                if rescue:
                    rows = list(rows) + list(rescue)
            term_weights: dict[str, dict[str, float]] = {}
            if rows:
                memory_ids = [str(row["memory_id"]) for row in rows]
                placeholders = ",".join("?" for _ in memory_ids)
                for item in self._connection.execute(
                    f"SELECT memory_id, term, weight FROM memory_terms WHERE memory_id IN ({placeholders})",
                    memory_ids,
                ).fetchall():
                    term_weights.setdefault(str(item["memory_id"]), {})[str(item["term"])] = float(
                        item["weight"]
                    )

        world_now_value = self.world_now(save_id)
        # 池内局部 IDF(ADR-001 D2):候选池内出现越频繁的词,词法贡献越低
        # ——「主人」这类全库高频词不再靠刷屏词抬分,稀有词(具体事物名)
        # 获得更高话语权。只在候选池(≤400)上统计,免维护全库词频表。
        term_df: dict[str, int] = {}
        for weights in term_weights.values():
            for term in weights:
                term_df[term] = term_df.get(term, 0) + 1
        pool_size = max(1, len(term_weights))

        def _term_idf(term: str) -> float:
            return math.log(1.0 + pool_size / (1.0 + term_df.get(term, 0)))
        # graph_boost(ADR-001 D1):候选记忆与 always_active 常驻记忆之间的
        # 一级静态边最大强度;只读预存边,不实时计算,无邻接则为 0。
        graph_boost: dict[str, float] = {}
        candidate_ids = [str(row["memory_id"]) for row in rows]
        if candidate_ids:
            placeholders = ",".join("?" for _ in candidate_ids)
            for item in self._connection.execute(
                f"""
                SELECT l.src_memory_id AS side_a, l.dst_memory_id AS side_b, l.link_strength
                FROM memory_links AS l
                JOIN memory_entries AS pinned
                  ON (pinned.memory_id = l.src_memory_id OR pinned.memory_id = l.dst_memory_id)
                 AND pinned.always_active = 1 AND pinned.lifecycle = 'active'
                WHERE l.src_memory_id IN ({placeholders})
                   OR l.dst_memory_id IN ({placeholders})
                """,
                (*candidate_ids, *candidate_ids),
            ).fetchall():
                strength = float(item["link_strength"])
                for side in (item["side_a"], item["side_b"]):
                    side = str(side)
                    if side in candidate_ids:
                        graph_boost[side] = max(graph_boost.get(side, 0.0), strength)

        scored: list[tuple[float, sqlite3.Row]] = []
        decays: dict[str, float] = {}
        normalized_query = _normalize_text(query)
        for row in rows:
            terms = term_weights.get(str(row["memory_id"]), {})
            intersection = query_terms.intersection(terms)
            lexical = sum(min(3.0, terms[item]) * _term_idf(item) for item in intersection)
            lexical /= max(1.0, min(8.0, float(len(query_terms))))
            triggers = _json_list(row["trigger_terms_json"])
            trigger_hit = any(_normalize_text(item) in normalized_query for item in triggers if item)
            # 触发词不再平面削平到 1.0:策展触发词已带 3.0 权重,与普通 gram
            # 一同经 IDF 加权后归一排序。旧 max(·,1.0) 会把「主人」类高频触发
            # 与稀有触发拉成同分,词法通道失去区分度(ADR-001 D2)。
            lexical = min(1.0, lexical)  # 归一化到 0-1,保证各通道量纲一致(ADR-001 D1)
            # 衰减/recency 全部基于 world_time(世界天),不再读取现实时间(#23)
            # 双参数衰减(ADR-014):有效半衰期 = half_life × intrinsic,
            # intrinsic 越高衰减越慢(旧实现的除法把护盾方向写反,已修正)
            age_days = max(0.0, world_now_value - float(row["world_updated_at"]))
            half_life = float(row["half_life_days"])
            entry_intrinsic = max(0.05, float(row["intrinsic"]))
            if half_life <= 0.0:
                decay = 1.0
            else:
                effective_half_life = half_life * entry_intrinsic
                decay = math.pow(0.5, age_days / effective_half_life)
            decays[str(row["memory_id"])] = decay
            importance = float(row["importance"]) * decay
            recency = math.pow(0.5, age_days / 30.0)
            priority = (int(row["priority"]) + 10) / 20.0
            # 语义通道(ADR-001 D1):query_vector 缺失时该路权重并回其余通道
            semantic = 0.0
            if query_vector is not None and row["embedding_json"] and str(row["embedding_model"]) == embedding_model:
                try:
                    vector = [float(item) for item in json.loads(row["embedding_json"])]
                except (TypeError, ValueError, json.JSONDecodeError):
                    vector = []
                cosine = self._memory_cosine(query_vector, vector)
                if cosine is not None:
                    semantic = max(0.0, min(1.0, (cosine + 1.0) / 2.0))
            if query_vector is not None:
                score = 0.40 * semantic + 0.25 * lexical + 0.20 * importance + 0.10 * recency + 0.05 * priority
            else:
                score = (0.25 * lexical + 0.20 * importance + 0.10 * recency + 0.05 * priority) / 0.60
            score = min(1.0, score) + 0.05 * graph_boost.get(str(row["memory_id"]), 0.0)
            # 里程碑保底分只在记忆本身与查询有词法关联时生效:always_active
            # 仍永驻候选池、永不休眠(「永远记得」),但不再无条件霸占每次
            # 召回的头部槽位,把位置让给当下相关的内容(ADR-001 D1)。
            if bool(row["always_active"]) and lexical > 0.0:
                score = max(score, 0.82 + priority * 0.12)
            if bool(row["always_active"]) or lexical > 0.0 or (
                # 语义兜底入池:零词法交集的同义改写(「下雨」vs「下起大雨」)
                # 曾被词法门槛起掉,导致改写式提问召回为空(实弹 livetest1 q6)
                query_vector is not None and semantic >= SEMANTIC_ONLY_ADMISSION
            ):
                # 分级(ADR-001 D1 二次修订,2026-09-28):零词法相关的
                # always_active 里程碑只保「在池」,排序时整体让位于一切
                # 真正相关的记忆——冻结评测实证它们曾以 0.44-0.47 的
                # 无关分挤掉 top-5 里的真实匹配(q001/q002/q003 各差 3 名)。
                # 相关记忆不足 top-N 时它们仍自然补位,「永远记得」不破。
                tier = 1 if (bool(row["always_active"]) and lexical <= 0.0) else 0
                scored.append((score, row, tier))
        scored.sort(key=lambda item: (item[2], -item[0], -int(item[1]["updated_at"])))
        scored = [(score, row) for score, row, _tier in scored]
        # 小家的同一事件可以发生多次。逐日历史仍保留，召回时每种相同正文
        # 只取排序最高的一条。不同来源、手写记忆和角色交换记录互不挤占。
        seen_contents: set[tuple[str, str]] = set()
        deduped: list[tuple[float, sqlite3.Row]] = []
        for score, row in scored:
            if row["source"] in ("conversation_user", "shared_home"):
                content_key = (str(row["source"]), str(row["content"]))
                if content_key in seen_contents:
                    continue
                seen_contents.add(content_key)
            deduped.append((score, row))
        # ADR-014:recall_decay = R(t) 可提取性(0.5^(age/有效半衰期)),
        # 供记忆网络展示衰减曲线;不影响既有排序通道
        result: list[dict[str, Any]] = []
        for score, row in deduped:
            item = self._memory_row(row, score=score)
            item["recall_decay"] = round(
                decays.get(str(row["memory_id"]), 1.0), 4
            )
            result.append(item)
        return result

    def recall(
        self,
        *,
        save_id: str,
        role_id: str,
        query: str,
        limit: int = 8,
        record_access: bool = True,
        query_vector: list[float] | None = None,
        embedding_model: str = "",
    ) -> list[dict[str, Any]]:
        """混合召回 limit 条(ADR-011 拆分后的兼容入口)。

        候选池 → 截断 limit → 定稿副作用,与拆分前行为逐位一致。
        """
        requested = max(1, min(24, int(limit)))
        pool = self.recall_pool(
            save_id=save_id,
            role_id=role_id,
            query=query,
            limit=requested,
            query_vector=query_vector,
            embedding_model=embedding_model,
        )
        selected = pool[:requested]
        self.commit_recall_access(
            save_id=save_id,
            role_id=role_id,
            memory_ids=[str(item["memory_id"]) for item in selected],
            record_access=record_access,
        )
        return selected

    def commit_recall_access(
        self,
        *,
        save_id: str,
        role_id: str,
        memory_ids: list[str],
        record_access: bool = True,
    ) -> None:
        """召回定稿副作用(ADR-011 D1):dormant 命中唤醒(ADR-001 D5)+
        访问记录与唤醒奖励(封顶 WAKE_REWARD_CAP)。空入选仍写 last_recall_* 哨兵。"""
        ids = [str(item) for item in dict.fromkeys(memory_ids) if item]
        world_now_value = self.world_now(save_id)
        placeholders = ",".join("?" for _ in ids) if ids else ""
        with self._lock, self._connection:
            if ids:
                dormant_hits = [
                    str(row["memory_id"])
                    for row in self._connection.execute(
                        f"""
                        SELECT memory_id FROM memory_entries
                        WHERE save_id = ? AND memory_id IN ({placeholders})
                          AND lifecycle = 'dormant'
                        """,
                        (save_id, *ids),
                    ).fetchall()
                ]
                if dormant_hits:
                    self._connection.executemany(
                        "UPDATE memory_entries SET lifecycle = 'active', lifecycle_changed_world = ? WHERE memory_id = ?",
                        [(world_now_value, mid) for mid in dormant_hits],
                    )
            if record_access:
                now = int(time.time())  # 现实时间仅作日志;模拟维度写 last_recalled_world
                if ids:
                    self._connection.execute(
                        f"""
                        UPDATE memory_entries
                        SET last_recalled_at = ?, last_recalled_world = ?, recall_count = recall_count + 1,
                            intrinsic = MIN(?, intrinsic * ?)
                        WHERE save_id = ? AND memory_id IN ({placeholders})
                        """,
                        (now, world_now_value, WAKE_REWARD_CAP, WAKE_GROWTH_FACTOR, save_id, *ids),
                    )
                self._set_meta("last_recall_at", str(now))
                self._set_meta("last_recall_count", str(len(ids)))
                self._set_meta("last_recall_role", role_id)
                self._set_meta("last_recall_save", save_id)

    # ===== ADR-001 Phase 3:记忆网络与混合召回 =====

    def apply_lifecycle_transitions(self, save_id: str | None = None) -> dict[str, int]:
        """三态生命周期规则(常量阈值,ADR-001 D5):dormant/archived 自动迁移。"""
        stats = {"dormant": 0, "archived": 0}
        with self._lock, self._connection:
            saves = [save_id] if save_id else self._existing_journey_ids()
            for sid in saves:
                world_now_value = self.world_now(sid)
                rows = self._connection.execute(
                    """
                    SELECT memory_id, confidence, half_life_days, world_created_at,
                           world_updated_at, last_recalled_world
                    FROM memory_entries
                    WHERE save_id = ? AND lifecycle = 'active'
                      AND enabled = 1 AND always_active = 0
                    """,
                    (sid,),
                ).fetchall()
                dormant_ids: list[str] = []
                archived_ids: list[str] = []
                for row in rows:
                    # last_recalled_world=0 为"从未召回"哨兵,不得视为旅程原点的接触
                    last_touch = float(row["world_updated_at"])
                    recalled_world = float(row["last_recalled_world"])
                    if recalled_world > 0.0:
                        last_touch = max(last_touch, recalled_world)
                    if world_now_value - last_touch >= DORMANT_AFTER_WORLD_DAYS:
                        dormant_ids.append(str(row["memory_id"]))
                        continue
                    half_life = float(row["half_life_days"])
                    if half_life <= 0.0:
                        continue
                    age = max(0.0, world_now_value - float(row["world_created_at"]))
                    decayed = float(row["confidence"]) * math.pow(0.5, age / half_life)
                    if decayed < ARCHIVE_CONFIDENCE_THRESHOLD:
                        archived_ids.append(str(row["memory_id"]))
                for target, ids in (("dormant", dormant_ids), ("archived", archived_ids)):
                    if ids:
                        self._connection.executemany(
                            "UPDATE memory_entries SET lifecycle = ?, lifecycle_changed_world = ? "
                            "WHERE memory_id = ?",
                            [(target, world_now_value, mid) for mid in ids],
                        )
                        stats[target] += len(ids)
        return stats

    def set_memory_lifecycle(self, memory_id: str, lifecycle: str) -> None:
        """手动归档/恢复(archived 只能由此恢复,召回命中无法激活)。"""
        if lifecycle not in {"active", "dormant", "archived"}:
            raise MemoryStoreError("lifecycle is invalid")
        with self._lock, self._connection:
            row = self._connection.execute(
                "SELECT save_id FROM memory_entries WHERE memory_id = ?", (memory_id,)
            ).fetchone()
            if row is None:
                raise MemoryStoreError("memory_id is invalid")
            self._connection.execute(
                "UPDATE memory_entries SET lifecycle = ?, lifecycle_changed_world = ? WHERE memory_id = ?",
                (lifecycle, self.world_now(str(row["save_id"])), memory_id),
            )

    def update_memory_embedding(
        self, memory_id: str, vector: list[float], model: str, *,
        expected_content: str | None = None, save_id: str | None = None,
    ) -> bool:
        """Discard a delayed embedding if the entry changed while the provider ran."""
        with self._lock, self._connection:
            write = self._connection.execute(
                """UPDATE memory_entries SET embedding_json = ?, embedding_model = ?
                   WHERE memory_id = ? AND (? IS NULL OR save_id = ?)
                     AND (? IS NULL OR content = ?)""",
                (_json([round(float(item), 6) for item in vector]), _clean_text(model, 80),
                 memory_id, save_id, save_id, expected_content, expected_content),
            )
            return write.rowcount == 1

    def memories_without_embedding(
        self, save_id: str, limit: int = 16, model: str | None = None
    ) -> list[dict[str, Any]]:
        """待回填向量清单。

        传入 model 时把向量模型不匹配的存量一并纳入:换 embedding 模型后
        旧向量与查询向量不可比(cosine 被静默跳过),必须整批重嵌才能让
        语义通道自愈,否则不匹配存量会永远留在语义召回之外。
        """
        stale_clause = ""
        params: list[Any] = [save_id]
        if model:
            stale_clause = " OR embedding_model IS NULL OR embedding_model != ?"
            params.append(str(model))
        with self._lock:
            rows = self._connection.execute(
                f"""
                SELECT memory_id, content, embedding_model FROM memory_entries
                WHERE save_id = ? AND enabled = 1
                  AND lifecycle = 'active'
                  AND (embedding_json IS NULL{stale_clause})
                ORDER BY importance DESC, world_updated_at DESC
                LIMIT ?
                """,
                [*params, max(1, min(64, int(limit)))],
            ).fetchall()
        return [
            {
                "memory_id": str(row["memory_id"]),
                "content": str(row["content"]),
                "embedding_model": row["embedding_model"],
            }
            for row in rows
        ]

    @staticmethod
    def _memory_cosine(a: list[float], b: list[float]) -> float | None:
        if not a or not b or len(a) != len(b):
            return None
        dot = sum(x * y for x, y in zip(a, b))
        norm_a = math.sqrt(sum(x * x for x in a))
        norm_b = math.sqrt(sum(x * x for x in b))
        if norm_a <= 0.0 or norm_b <= 0.0:
            return None
        return dot / (norm_a * norm_b)

    def _detect_conflicts(self, memory_id: str, save_id: str) -> None:
        """检测新记忆与既有记忆之间的语义矛盾,创建 conflict 类型边。"""
        with self._lock, self._connection:
            new_row = self._connection.execute(
                "SELECT content FROM memory_entries WHERE memory_id = ?",
                (memory_id,),
            ).fetchone()
            if new_row is None:
                return
            new_content = str(new_row["content"]).lower()
            new_terms = {
                str(item["term"])
                for item in self._connection.execute(
                    "SELECT term FROM memory_terms WHERE memory_id = ?", (memory_id,)
                ).fetchall()
            }
            if not new_terms:
                return
            placeholders = ",".join("?" for _ in new_terms)
            candidate_rows = self._connection.execute(
                f"""
                SELECT DISTINCT m.memory_id, m.content
                FROM memory_entries AS m
                JOIN memory_terms AS t ON t.memory_id = m.memory_id
                WHERE m.save_id = ? AND m.memory_id != ?
                  AND m.lifecycle = 'active' AND t.term IN ({placeholders})
                """,
                (save_id, memory_id, *sorted(new_terms)),
            ).fetchall()
            world_value = self.world_now(save_id)
            for candidate in candidate_rows:
                candidate_id = str(candidate["memory_id"])
                candidate_content = str(candidate["content"]).lower()
                for positive, negatives in CONTRADICTION_PAIRS:
                    new_has_pos = positive in new_content
                    new_has_neg = any(neg in new_content for neg in negatives)
                    old_has_pos = positive in candidate_content
                    old_has_neg = any(neg in candidate_content for neg in negatives)
                    if (new_has_pos and old_has_neg) or (new_has_neg and old_has_pos):
                        link_id = "lnk-cf-" + hashlib.sha256(
                            f"{memory_id}|{candidate_id}".encode("utf-8")
                        ).hexdigest()[:40]
                        self._connection.execute(
                            """
                            INSERT OR IGNORE INTO memory_links (
                                link_id, save_id, src_memory_id, dst_memory_id,
                                link_type, link_strength, reason, world_created_at
                            ) VALUES (?, ?, ?, ?, 'conflict', 0.9, ?, ?)
                            """,
                            (
                                link_id, save_id, memory_id, candidate_id,
                                f"矛盾:{positive} vs {'/'.join(negatives[:2])}",
                                world_value,
                            ),
                        )
                        break

    def build_links_for_memory(self, memory_id: str, max_links: int = 4) -> list[dict[str, Any]]:
        """增量建边(ADR-001 D4):候选集有界,单条新记忆最多 max_links 条边。"""
        built: list[dict[str, Any]] = []
        with self._lock, self._connection:
            new_row = self._connection.execute(
                """
                SELECT memory_id, save_id, kind, title, content, trigger_terms_json,
                       source, source_event_id, world_created_at, embedding_json, embedding_model
                FROM memory_entries WHERE memory_id = ?
                """,
                (memory_id,),
            ).fetchone()
            if new_row is None:
                return []
            save_id = str(new_row["save_id"])
            world_now_value = self.world_now(save_id)
            new_embedding_vector: list[float] | None = None
            if new_row["embedding_json"]:
                try:
                    new_embedding_vector = json.loads(new_row["embedding_json"])
                except (TypeError, ValueError):
                    new_embedding_vector = None
            candidate_ids: list[str] = []
            for row in self._connection.execute(
                """
                SELECT memory_id FROM memory_entries
                WHERE save_id = ? AND memory_id != ? AND lifecycle = 'active'
                ORDER BY world_updated_at DESC LIMIT 50
                """,
                (save_id, memory_id),
            ):
                candidate_ids.append(str(row["memory_id"]))
            new_terms = {
                str(item["term"])
                for item in self._connection.execute(
                    "SELECT term FROM memory_terms WHERE memory_id = ?", (memory_id,)
                ).fetchall()
            }
            if new_terms:
                placeholders = ",".join("?" for _ in new_terms)
                for row in self._connection.execute(
                    f"SELECT memory_id FROM memory_terms WHERE term IN ({placeholders}) "
                    "AND memory_id != ? LIMIT 20",
                    (*sorted(new_terms), memory_id),
                ):
                    if str(row["memory_id"]) not in candidate_ids:
                        candidate_ids.append(str(row["memory_id"]))
            if str(new_row["source_event_id"] or ""):
                for row in self._connection.execute(
                    "SELECT memory_id FROM memory_entries WHERE save_id = ? AND source_event_id = ? "
                    "AND memory_id != ? LIMIT 10",
                    (save_id, str(new_row["source_event_id"]), memory_id),
                ):
                    if str(row["memory_id"]) not in candidate_ids:
                        candidate_ids.append(str(row["memory_id"]))
            if not candidate_ids:
                return []
            placeholders = ",".join("?" for _ in candidate_ids)
            candidate_rows = self._connection.execute(
                f"SELECT memory_id, content FROM memory_entries WHERE memory_id IN ({placeholders})",
                tuple(candidate_ids),
            ).fetchall()
            candidate_embeddings: dict[str, list[float]] = {}
            for row in candidate_rows:
                if row["memory_id"] == memory_id:
                    continue
                own = self._connection.execute(
                    "SELECT embedding_json, embedding_model FROM memory_entries WHERE memory_id = ?",
                    (row["memory_id"],),
                ).fetchone()
                if own is not None and own["embedding_json"]:
                    try:
                        candidate_embeddings[str(row["memory_id"])] = json.loads(own["embedding_json"])
                    except (TypeError, ValueError):
                        continue
            new_terms_by_memory: dict[str, set[str]] = {}
            for item in self._connection.execute(
                f"SELECT memory_id, term FROM memory_terms WHERE memory_id IN ({placeholders})",
                tuple(candidate_ids),
            ).fetchall():
                new_terms_by_memory.setdefault(str(item["memory_id"]), set()).add(str(item["term"]))

            scored: list[tuple[float, str, str, str]] = []
            for candidate_id in candidate_ids:
                if candidate_id == memory_id:
                    continue
                shared = new_terms & new_terms_by_memory.get(candidate_id, set())
                score = min(0.6, 0.2 * len(shared))
                reason = f"共享词条:{'、'.join(sorted(shared)[:3])}" if shared else ""
                candidate_vector = candidate_embeddings.get(candidate_id)
                if candidate_vector and new_embedding_vector is not None and len(candidate_vector) == len(new_embedding_vector):
                    cosine = self._memory_cosine(new_embedding_vector, candidate_vector)
                    if cosine is not None and cosine > 0.5:
                        score = max(score, min(0.9, (cosine + 1.0) / 2.0))
                        reason = (reason + f" 语义相似 {cosine:.2f}").strip()
                if str(new_row["source_event_id"] or "") and self._connection.execute(
                    "SELECT 1 FROM memory_entries WHERE memory_id = ? AND source_event_id = ?",
                    (candidate_id, str(new_row["source_event_id"])),
                ).fetchone():
                    score = max(score, 0.85)
                    reason = "来自同一次经历"
                if score <= 0.0:
                    continue
                scored.append(
                    (
                        min(1.0, score),
                        candidate_id,
                        (
                            "milestone"
                            if str(new_row["source"]) == "milestone"
                            else "spread"
                            if str(new_row["source"]).startswith("heard_from_")
                            else "association"
                        ),
                        reason,
                    )
                )
            scored.sort(key=lambda item: item[0], reverse=True)
            for score, candidate_id, link_type, reason in scored[: max(1, min(5, int(max_links)))]:
                link_id = "lnk-" + hashlib.sha256(
                    f"{save_id}|{memory_id}|{candidate_id}|{link_type}".encode("utf-8")
                ).hexdigest()[:40]
                cursor = self._connection.execute(
                    """
                    INSERT OR IGNORE INTO memory_links (
                        link_id, save_id, src_memory_id, dst_memory_id,
                        link_type, link_strength, reason, world_created_at
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    (
                        link_id,
                        save_id,
                        memory_id,
                        candidate_id,
                        link_type,
                        round(score, 4),
                        _clean_text(reason, 120),
                        world_now_value,
                    ),
                )
                if cursor.rowcount:
                    built.append({"candidate_id": candidate_id, "link_type": link_type, "strength": score, "reason": reason})
        return built

    def backfill_memory_links(self, save_id: str | None = None, limit: int = 25) -> int:
        """为没有出边的存量 Active 记忆补建增量边(v6 升级后由调度器分批消化)。"""
        built = 0
        with self._lock:
            scope_clause = "" if not save_id else "AND save_id = ?"
            params: list[Any] = []
            if save_id:
                params.append(save_id)
            params.append(max(1, min(100, int(limit))))
            rows = self._connection.execute(
                f"""
                SELECT memory_id FROM memory_entries
                WHERE lifecycle = 'active' AND enabled = 1 {scope_clause}
                  AND NOT EXISTS (
                      SELECT 1 FROM memory_links WHERE src_memory_id = memory_entries.memory_id
                  )
                ORDER BY world_updated_at DESC
                LIMIT ?
                """,
                params,
            ).fetchall()
        for row in rows:
            built += len(self.build_links_for_memory(str(row["memory_id"])))
        return built

    def graph_page(
        self,
        *,
        save_id: str,
        role_id: str = "",
        query: str = "",
        limit: int = 120,
        offset: int = 0,
        as_of_world: float | None = None,
        include_entities: bool = False,
    ) -> dict[str, Any]:
        """分页节点 + 集合内部边(默认仅 Active,上限 300)。

        ADR-010:as_of_world(世界天)给定时光标回溯——只渲染该时刻之前
        创建的节点与之前建立的 memory_links 边;同时返回 world_range
        (全库最早/最晚世界日,不受 as_of 影响)供客户端滑杆取值。
        ADR-015:include_entities=True 时追加实体节点(细环)与 claim 边
        (实体↔实体,谓词标签)+ claim_source 边(记忆→实体,两图缝合);
        claim 的 world_to 随载荷下发,由客户端调光表达「过去相信过」。
        """
        node_limit = max(1, min(300, int(limit)))
        offset = max(0, int(offset))
        normalized_role = str(role_id or "").strip()
        role_clause = ""
        params: list[Any] = [save_id]
        if normalized_role == "*":
            role_clause = "AND scope_role_id = '*'"
        elif normalized_role:
            role_clause = "AND (scope_role_id = ? OR scope_role_id = '*')"
            params.append(normalized_role)
        query_clause = ""
        asof_clause = ""
        normalized_query = str(query).replace("\x00", " ").strip()
        if normalized_query:
            escaped = normalized_query.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
            query_clause = "AND (title LIKE ? ESCAPE '\\' OR content LIKE ? ESCAPE '\\')"
            params.extend([f"%{escaped}%", f"%{escaped}%"])
        as_of_value: float | None = None
        if as_of_world is not None:
            as_of_value = float(as_of_world)
            if not math.isfinite(as_of_value) or as_of_value < 0.0:
                raise MemoryStoreError("graph as_of_world must be a non-negative number")
            asof_clause = "AND world_created_at <= ?"
            params.append(as_of_value)
        params.extend([node_limit + 1, offset])
        with self._lock:
            rows = self._connection.execute(
                f"""
                SELECT memory_id, kind, title, content, trigger_terms_json,
                       scope_role_id, lifecycle, is_second_hand, importance,
                       world_created_at, world_updated_at, source, recall_count,
                       half_life_days, intrinsic
                FROM memory_entries
                WHERE save_id = ? AND lifecycle = 'active' AND enabled = 1 {role_clause} {query_clause} {asof_clause}
                ORDER BY world_updated_at DESC, memory_id
                LIMIT ? OFFSET ?
                """,
                params,
            ).fetchall()
            world_bounds = self._connection.execute(
                """
                SELECT MIN(world_created_at) AS earliest, MAX(world_updated_at) AS latest
                FROM memory_entries WHERE save_id = ? AND enabled = 1
                """,
                (save_id,),
            ).fetchone()
            truncated = len(rows) > node_limit
            nodes = rows[:node_limit]
            node_ids = [str(row["memory_id"]) for row in nodes]
            edges: list[dict[str, Any]] = []
            if node_ids:
                placeholders = ",".join("?" for _ in node_ids)
                edge_asof = ""
                edge_params: list[Any] = [save_id, *node_ids, *node_ids]
                if as_of_value is not None:
                    edge_asof = "AND world_created_at <= ?"
                    edge_params.append(as_of_value)
                for row in self._connection.execute(
                    f"""
                    SELECT link_id, src_memory_id, dst_memory_id, link_type,
                           link_strength, reason, world_created_at
                    FROM memory_links
                    WHERE save_id = ?
                      AND src_memory_id IN ({placeholders})
                      AND dst_memory_id IN ({placeholders})
                      {edge_asof}
                    ORDER BY link_strength DESC
                    """,
                    edge_params,
                ).fetchall():
                    edges.append(
                        {
                            "link_id": str(row["link_id"]),
                            "src": str(row["src_memory_id"]),
                            "dst": str(row["dst_memory_id"]),
                            "link_type": str(row["link_type"]),
                            "link_strength": float(row["link_strength"]),
                            "reason": str(row["reason"]),
                            # ADR-010(修订):边自带诞生时刻,客户端时间调光用
                            "world_created_at": float(row["world_created_at"]),
                        }
                    )
        importance_bucket = lambda value: "high" if value >= 0.8 else "normal" if value >= 0.5 else "low"
        node_payload = [
            {
                "memory_id": str(row["memory_id"]),
                "kind": str(row["kind"]),
                "title": str(row["title"])[:80],
                "summary": str(row["content"])[:120],
                "content": str(row["content"])[:500],
                "keywords": _json_list(row["trigger_terms_json"])[:12],
                "scope_role_id": str(row["scope_role_id"]),
                "lifecycle": str(row["lifecycle"]),
                "is_second_hand": bool(row["is_second_hand"]),
                # ADR-013 D4:来源家族供画布绘制织结节月相 glyph
                "source": str(row["source"]),
                "importance_bucket": importance_bucket(float(row["importance"])),
                "world_created_at": float(row["world_created_at"]),
                "world_updated_at": float(row["world_updated_at"]),
                # 图谱三件套:节点大小用真实重要度;客户端绘制所选记忆的
                # 艾宾浩斯 R(t) 曲线需要半衰期与稳定度(ADR-014)
                "importance": round(float(row["importance"]), 4),
                "recall_count": int(row["recall_count"]),
                "half_life_days": float(row["half_life_days"]),
                "intrinsic": float(row["intrinsic"]),
            }
            for row in nodes
        ]
        memory_page_count = len(nodes)
        entity_node_count = 0
        # ADR-015:实体星座——实体和主张没有直接 role_id，必须以出处记忆的
        # scope 反查可见性。角色视图不展示无出处的 Claim，避免来源不明事实
        # 误泄露给任一角色；无角色的全局图保持原有完整审计行为。
        if include_entities:
            for item in node_payload:
                item["node_id"] = item["memory_id"]
                item["node_type"] = "memory"
            entity_asof = ""
            entity_visibility = ""
            entity_params: list[Any] = [save_id]
            claim_visibility = ""
            claim_visibility_params: list[Any] = []
            source_scope = ""
            source_scope_params: list[Any] = []
            # 实体可见性也必须过时间边界:只看"有没有可见来源",不看时间的话,
            # 某个实体可能因为一条 as_of 之后才成立的主张而对过去视角可见,
            # 同时它的 claim_count 又是 0 —— 名字被越权露出且自相矛盾。
            claim_asof = ""
            claim_asof_params: list[Any] = []
            if as_of_value is not None:
                claim_asof = (
                    "AND visibility_claim.world_from <= ? "
                    "AND (visibility_claim.world_to IS NULL "
                    "OR visibility_claim.world_to > ?)"
                )
                claim_asof_params = [as_of_value, as_of_value]
            if normalized_role == "*":
                source_scope = "visibility_memory.scope_role_id = '*'"
            elif normalized_role:
                source_scope = "(visibility_memory.scope_role_id = ? OR visibility_memory.scope_role_id = '*')"
                source_scope_params.append(normalized_role)
            if source_scope:
                entity_visibility = f"""
                    AND EXISTS (
                        SELECT 1
                        FROM claims AS visibility_claim
                        JOIN memory_entries AS visibility_memory
                          ON visibility_memory.memory_id = visibility_claim.source_memory_id
                         AND visibility_memory.save_id = visibility_claim.save_id
                        WHERE visibility_claim.save_id = entities.save_id
                          AND (
                              visibility_claim.subject_entity_id = entities.entity_id
                              OR visibility_claim.object_entity_id = entities.entity_id
                          )
                          AND visibility_memory.lifecycle = 'active'
                          AND visibility_memory.enabled = 1
                          {claim_asof}
                          AND {source_scope}
                    )
                """
                claim_visibility = f"""
                    AND EXISTS (
                        SELECT 1
                        FROM memory_entries AS visibility_memory
                        WHERE visibility_memory.memory_id = claims.source_memory_id
                          AND visibility_memory.save_id = claims.save_id
                          AND visibility_memory.lifecycle = 'active'
                          AND visibility_memory.enabled = 1
                          AND {source_scope}
                    )
                """
                claim_visibility_params = list(source_scope_params)
            if as_of_value is not None:
                entity_asof = "AND world_created_at <= ?"
                entity_params.append(as_of_value)
            entity_params.extend(claim_asof_params)
            entity_params.extend(source_scope_params)
            with self._lock:
                entity_rows = self._connection.execute(
                    f"""
                    SELECT entity_id, name, kind, aliases_json,
                           world_created_at, world_updated_at
                    FROM entities
                    WHERE save_id = ? {entity_asof} {entity_visibility}
                    ORDER BY world_updated_at DESC, name_norm
                    LIMIT 150
                    """,
                    entity_params,
                ).fetchall()
                entity_ids = [str(row["entity_id"]) for row in entity_rows]
                current_counts: dict[str, int] = {}
                claim_rows: list[sqlite3.Row] = []
                if entity_ids:
                    placeholders = ",".join("?" for _ in entity_ids)
                    claim_count_time = "AND world_to IS NULL"
                    claim_count_params: list[Any] = [save_id, *entity_ids]
                    if as_of_value is not None:
                        claim_count_time = (
                            "AND world_from <= ? "
                            "AND (world_to IS NULL OR world_to > ?)"
                        )
                        claim_count_params.extend([as_of_value, as_of_value])
                    claim_count_params.extend(claim_visibility_params)
                    for row in self._connection.execute(
                        f"""
                        SELECT subject_entity_id, COUNT(*) AS n
                        FROM claims
                        WHERE save_id = ?
                          AND subject_entity_id IN ({placeholders})
                          {claim_count_time}
                          {claim_visibility}
                        GROUP BY subject_entity_id
                        """,
                        claim_count_params,
                    ).fetchall():
                        current_counts[str(row["subject_entity_id"])] = int(row["n"])
                    claim_asof = ""
                    claim_params: list[Any] = [save_id, *entity_ids, *entity_ids]
                    if as_of_value is not None:
                        claim_asof = "AND world_from <= ?"
                        claim_params.append(as_of_value)
                    claim_params.extend(claim_visibility_params)
                    claim_rows = self._connection.execute(
                        f"""
                        SELECT claim_id, subject_entity_id, predicate, object_entity_id,
                               object_text, source_memory_id, confidence,
                               world_from, world_to, superseded_by_claim_id
                        FROM claims
                        WHERE save_id = ?
                          AND subject_entity_id IN ({placeholders})
                          AND object_entity_id IN ({placeholders})
                          {claim_asof}
                          {claim_visibility}
                        ORDER BY (world_to IS NULL) DESC, world_from DESC
                        LIMIT 300
                        """,
                        claim_params,
                    ).fetchall()
            entity_nodes = [
                {
                    "node_id": str(row["entity_id"]),
                    "node_type": "entity",
                    "name": str(row["name"])[:80],
                    "kind": str(row["kind"]),
                    "aliases": _json_list(row["aliases_json"])[:8],
                    "claim_count": current_counts.get(str(row["entity_id"]), 0),
                    "world_created_at": float(row["world_created_at"]),
                    "world_updated_at": float(row["world_updated_at"]),
                }
                for row in entity_rows
            ]
            entity_node_count = len(entity_nodes)
            memory_id_set = set(node_ids)
            for row in claim_rows:
                edges.append(
                    {
                        "link_id": str(row["claim_id"]),
                        "src": str(row["subject_entity_id"]),
                        "dst": str(row["object_entity_id"]),
                        "link_type": "claim",
                        "predicate": str(row["predicate"])[:40],
                        "object_text": str(row["object_text"])[:120],
                        "link_strength": float(row["confidence"]),
                        "reason": "",
                        "world_created_at": float(row["world_from"]),
                        # None = 现行主张;数值 = 该时刻被顶替(信念修订可视化)
                        "world_to": (
                            float(row["world_to"])
                            if row["world_to"] is not None
                            else None
                        ),
                    }
                )
                source_memory = str(row["source_memory_id"] or "")
                if source_memory and source_memory in memory_id_set:
                    edges.append(
                        {
                            "link_id": "cs-" + str(row["claim_id"]),
                            "src": source_memory,
                            "dst": str(row["subject_entity_id"]),
                            "link_type": "claim_source",
                            "predicate": str(row["predicate"])[:40],
                            "object_text": "",
                            "link_strength": float(row["confidence"]),
                            "reason": "",
                            "world_created_at": float(row["world_from"]),
                            "world_to": (
                                float(row["world_to"])
                                if row["world_to"] is not None
                                else None
                            ),
                        }
                    )
            node_payload = node_payload + entity_nodes
        return {
            "nodes": node_payload,
            "edges": edges,
            # cursor 是 memory_entries 的 offset；实体是附加层，不能推进它。
            "cursor": str(offset + memory_page_count) if truncated else "",
            "truncated": truncated,
            "memory_node_count": memory_page_count,
            "entity_node_count": entity_node_count,
            "node_count": len(node_payload),
            "as_of_world": round(as_of_value, 4) if as_of_value is not None else None,
            "world_now": round(self.world_now(save_id), 4),
            "world_range": {
                "earliest": round(float(world_bounds["earliest"] or 0.0), 4),
                "latest": round(float(world_bounds["latest"] or 0.0), 4),
            },
        }

    def record_state_event(
        self, *, save_id: str, role_id: str, kind: str, delta_json: dict[str, Any], note: str = ""
    ) -> None:
        """#22 事件日志(仅调试用,不参与运行时重放)。"""
        with self._lock, self._connection:
            self._connection.execute(
                """
                INSERT INTO state_events (
                    event_id, save_id, role_id, kind, delta_json, world_time, real_unix, note
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    "ste-" + uuid.uuid4().hex,
                    save_id,
                    role_id,
                    _clean_text(kind, 24) or "interaction",
                    _json(delta_json),
                    self.world_now(save_id),
                    int(time.time()),
                    _clean_text(note, 200),
                ),
            )

    # ===== ADR-012:PAD 心境基线 =====

    def current_mood(
        self,
        save_id: str,
        role_id: str,
        home: tuple[float, float, float] = (0.0, -0.1, 0.05),
    ) -> dict[str, float]:
        """PAD 心境基线(ADR-012 D2):读取时先按世界日连续衰减向稳态锚点。

        无行 → 稳态锚点本身;Δ<MOOD_WRITE_MIN_WORLD_DAY 不回写(读多写少)。
        """
        clamped_home = tuple(max(-1.0, min(1.0, float(v))) for v in home)
        world_now_value = self.world_now(save_id)
        with self._lock:
            row = self._connection.execute(
                """
                SELECT pleasure, arousal, dominance, world_updated_at
                FROM mood_baseline WHERE save_id = ? AND role_id = ?
                """,
                (save_id, role_id),
            ).fetchone()
        if row is None:
            return {
                "pleasure": clamped_home[0],
                "arousal": clamped_home[1],
                "dominance": clamped_home[2],
            }
        elapsed = max(0.0, world_now_value - float(row["world_updated_at"]))
        factor = math.pow(MOOD_DECAY_PER_WORLD_DAY, elapsed)
        values = {
            "pleasure": clamped_home[0]
            + (float(row["pleasure"]) - clamped_home[0]) * factor,
            "arousal": clamped_home[1]
            + (float(row["arousal"]) - clamped_home[1]) * factor,
            "dominance": clamped_home[2]
            + (float(row["dominance"]) - clamped_home[2]) * factor,
        }
        if elapsed >= MOOD_WRITE_MIN_WORLD_DELTA:
            self._write_mood(save_id, role_id, values, world_now_value)
        return values

    def apply_mood_delta(
        self,
        save_id: str,
        role_id: str,
        delta: dict[str, Any],
        home: tuple[float, float, float] = (0.0, -0.1, 0.05),
    ) -> dict[str, float]:
        """本轮情绪冲击 EWMA 汇入基线(ADR-012 D2);先折叠衰减再融合。

        delta 形如 {"p":..,"a":..,"d":..},逐维 clamp ±MOOD_DELTA_LIMIT;
        审计走 state_events(kind="mood")。
        """
        base = self.current_mood(save_id, role_id, home=home)
        raw = {
            "pleasure": _bounded_mood_component(delta.get("p")),
            "arousal": _bounded_mood_component(delta.get("a")),
            "dominance": _bounded_mood_component(delta.get("d")),
        }
        merged = {
            key: max(
                -1.0,
                min(
                    1.0,
                    base[key] * (1.0 - MOOD_EWMA_ALPHA) + raw[key] * MOOD_EWMA_ALPHA,
                ),
            )
            for key in ("pleasure", "arousal", "dominance")
        }
        self._write_mood(save_id, role_id, merged, self.world_now(save_id))
        try:
            self.record_state_event(
                save_id=save_id,
                role_id=role_id,
                kind="mood",
                delta_json={key: round(value, 4) for key, value in merged.items()},
                note="organizer mood_delta",
            )
        except MemoryStoreError:
            pass  # 审计失败不阻塞心境主路径
        return merged

    def _write_mood(
        self,
        save_id: str,
        role_id: str,
        values: dict[str, float],
        world_now_value: float,
    ) -> None:
        with self._lock, self._connection:
            self._connection.execute(
                """
                INSERT INTO mood_baseline (
                    save_id, role_id, pleasure, arousal, dominance,
                    world_updated_at, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(save_id, role_id) DO UPDATE SET
                    pleasure = excluded.pleasure,
                    arousal = excluded.arousal,
                    dominance = excluded.dominance,
                    world_updated_at = excluded.world_updated_at,
                    updated_at = excluded.updated_at
                """,
                (
                    save_id,
                    role_id,
                    float(values["pleasure"]),
                    float(values["arousal"]),
                    float(values["dominance"]),
                    world_now_value,
                    int(time.time()),
                ),
            )

    # ===== ADR-013:夜织——世界时间驱动的巩固蒸馏(零迁移,骑现有结构) =====

    CONSOLIDATION_EXCLUDED_SOURCES = ("weekly_insight", "season_weave")

    def unconsolidated_world_days(
        self,
        save_id: str,
        *,
        min_memories: int = 3,
        max_days: int = 2,
    ) -> list[dict[str, Any]]:
        """待织世界日列表(ADR-013 D1):该日已关闭 + 当日 ≥min_memories 条
        可织记忆 + 该日尚无织结节。最旧优先,至多 max_days 个(防洪)。"""
        due: list[dict[str, Any]] = []
        world_now_value = self.world_now(save_id)
        with self._lock:
            rows = self._connection.execute(
                """
                SELECT scope_role_id,
                       CAST(world_created_at AS INTEGER) AS world_day,
                       COUNT(*) AS n
                FROM memory_entries
                WHERE save_id = ? AND enabled = 1
                  AND source NOT LIKE 'consolidation%'
                  AND source NOT IN ('weekly_insight', 'season_weave')
                GROUP BY scope_role_id, world_day
                HAVING n >= ?
                ORDER BY world_day
                LIMIT 16
                """,
                (save_id, max(1, int(min_memories))),
            ).fetchall()
            for row in rows:
                world_day = int(row["world_day"])
                if float(world_day) + 1.0 > world_now_value:
                    continue  # 该世界日尚未结束
                scope = str(row["scope_role_id"])
                woven = self.get_memory_by_source_event(
                    save_id=save_id,
                    source=f"consolidation_{scope}",
                    source_event_id=f"nightly-world-d{world_day:04d}",
                    scope_role_id=scope,
                )
                if woven is not None:
                    continue
                due.append({"scope_role_id": scope, "world_day": world_day})
                if len(due) >= max(1, int(max_days)):
                    break
        return due

    def world_day_memories(
        self,
        save_id: str,
        scope_role_id: str,
        world_day: int,
        limit: int = 12,
    ) -> list[dict[str, Any]]:
        """某个世界日某视角下的可织记忆(ADR-013 D1 的 LLM 输入)。"""
        rows = self._connection.execute(
            """
            SELECT memory_id, title, content, kind, importance, valence
            FROM memory_entries
            WHERE save_id = ? AND scope_role_id IN (?, ?) AND enabled = 1
              AND CAST(world_created_at AS INTEGER) = ?
              AND source NOT LIKE 'consolidation%'
              AND source NOT IN ('weekly_insight', 'season_weave')
            ORDER BY importance DESC, updated_at DESC
            LIMIT ?
            """,
            (save_id, scope_role_id, SHARED_SCOPE, int(world_day), max(1, min(24, int(limit)))),
        ).fetchall()
        return [dict(row) for row in rows]

    def add_memory_links(
        self,
        save_id: str,
        src_memory_id: str,
        dst_memory_ids: list[str],
        *,
        link_type: str,
        strength: float,
        reason: str,
    ) -> int:
        """批量有向边(ADR-013):夜织/归档清扫/季织共用。

        同 (src,dst,type) 已有边(如 put_memory 的共享词条边)时升级为本次
        语义(reason 覆盖、强度取大)——织结节边必须以 consolidated 身份可见。
        """
        src = _clean_text(src_memory_id, 80)
        if not src:
            return 0
        link_type_clean = _clean_text(link_type, 16)
        if link_type_clean not in ("causal", "association", "spread", "milestone", "conflict"):
            link_type_clean = "association"
        world_now_value = self.world_now(save_id)
        created = 0
        with self._lock, self._connection:
            for dst in dst_memory_ids:
                dst_clean = _clean_text(dst, 80)
                if not dst_clean or dst_clean == src:
                    continue
                cursor = self._connection.execute(
                    """
                    INSERT INTO memory_links (
                        link_id, save_id, src_memory_id, dst_memory_id,
                        link_type, link_strength, reason, world_created_at
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(src_memory_id, dst_memory_id, link_type) DO UPDATE SET
                        reason = excluded.reason,
                        link_strength = MAX(memory_links.link_strength, excluded.link_strength)
                    """,
                    (
                        "lk-" + uuid.uuid4().hex,
                        save_id,
                        src,
                        dst_clean,
                        link_type_clean,
                        max(0.0, min(1.0, float(strength))),
                        _clean_text(reason, 120),
                        world_now_value,
                    ),
                )
                created += 1
        return created

    def archived_memories_in_world_week(
        self,
        save_id: str,
        week_start_world: float,
        week_end_world: float,
        limit: int = 12,
    ) -> list[dict[str, Any]]:
        """该世界周内被归档的记忆(ADR-013 D2 归档清扫)。"""
        rows = self._connection.execute(
            """
            SELECT memory_id, title, content
            FROM memory_entries
            WHERE save_id = ? AND lifecycle = 'archived'
              AND lifecycle_changed_world >= ? AND lifecycle_changed_world < ?
            ORDER BY lifecycle_changed_world
            LIMIT ?
            """,
            (
                save_id,
                float(week_start_world),
                float(week_end_world),
                max(1, min(24, int(limit))),
            ),
        ).fetchall()
        return [dict(row) for row in rows]

    def memories_by_source_world_range(
        self,
        save_id: str,
        source: str,
        start_world: float,
        end_world: float,
        limit: int = 12,
    ) -> list[dict[str, Any]]:
        """世界日区间内某来源的记忆(ADR-013 D3 季织取当季周织)。"""
        rows = self._connection.execute(
            """
            SELECT memory_id, title, content, world_created_at
            FROM memory_entries
            WHERE save_id = ? AND source = ? AND enabled = 1
              AND world_created_at >= ? AND world_created_at < ?
            ORDER BY world_created_at
            LIMIT ?
            """,
            (
                save_id,
                _clean_text(source, 64),
                float(start_world),
                float(end_world),
                max(1, min(24, int(limit))),
            ),
        ).fetchall()
        return [dict(row) for row in rows]

    def season_weave_done(self, save_id: str, season_index: int) -> bool:
        with self._lock:
            row = self._connection.execute(
                "SELECT value FROM heartloom_meta WHERE key = ?",
                (f"season_weave:{save_id}:s{int(season_index):03d}",),
            ).fetchone()
        return row is not None

    def mark_season_weave(self, save_id: str, season_index: int) -> None:
        self._set_meta(f"season_weave:{save_id}:s{int(season_index):03d}", str(int(time.time())))

    def unlock_role_milestone(
        self,
        *,
        save_id: str,
        role_id: str,
        rule_id: str,
        title: str,
        description: str,
        source_memory_id: str,
        unlocked_world_at: float,
    ) -> str:
        """成就档案解锁(幂等);返回 role_milestones 行 ID。"""
        milestone_id = "ach-" + hashlib.sha256(
            f"{save_id}|{role_id}|{rule_id}".encode("utf-8")
        ).hexdigest()[:40]
        with self._lock, self._connection:
            self._connection.execute(
                """
                INSERT OR IGNORE INTO role_milestones (
                    milestone_id, save_id, role_id, rule_id, title, description,
                    icon, source_memory_id, unlocked_world_at, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, '', ?, ?, ?)
                """,
                (
                    milestone_id,
                    save_id,
                    role_id,
                    rule_id,
                    _clean_text(title, 60),
                    _clean_text(description, 240),
                    source_memory_id,
                    float(unlocked_world_at),
                    int(time.time()),
                ),
            )
        return milestone_id

    def update_role_milestone_copy(self, milestone_id: str, title: str, description: str) -> None:
        with self._lock, self._connection:
            self._connection.execute(
                "UPDATE role_milestones SET title = ?, description = ? WHERE milestone_id = ?",
                (_clean_text(title, 60), _clean_text(description, 240), milestone_id),
            )

    def list_memories(
        self,
        *,
        save_id: str,
        role_id: str = "",
        query: str = "",
        limit: int = 100,
    ) -> list[dict[str, Any]]:
        requested = max(1, min(500, int(limit)))
        clauses = ["save_id = ?"]
        params: list[Any] = [save_id]
        if role_id:
            if role_id not in self.role_ids:
                raise MemoryStoreError("role_id is invalid")
            clauses.append("scope_role_id IN (?, ?)")
            params.extend([SHARED_SCOPE, role_id])
        normalized_query = _clean_text(query, 200)
        if normalized_query:
            clauses.append("(title LIKE ? ESCAPE '\\' OR content LIKE ? ESCAPE '\\')")
            like = "%{}%".format(
                normalized_query.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
            )
            params.extend([like, like])
        params.append(requested)
        with self._lock:
            rows = self._connection.execute(
                f"""
                SELECT * FROM memory_entries
                WHERE {' AND '.join(clauses)}
                ORDER BY priority DESC, importance DESC, updated_at DESC
                LIMIT ?
                """,
                params,
            ).fetchall()
        return [self._memory_row(row) for row in rows]

    def memory_graph(
        self,
        *,
        save_id: str,
        scope: str = "",
        query: str = "",
        limit: int = 120,
    ) -> dict[str, Any]:
        normalized_scope = str(scope).strip()
        if normalized_scope not in {"", SHARED_SCOPE, *self.role_ids}:
            raise MemoryStoreError("memory graph scope is invalid")
        requested = max(1, min(200, int(limit)))
        # Read a bounded superset before exact scope filtering so a busy shared
        # scope cannot hide role-specific nodes.
        entries = self.list_memories(
            save_id=save_id,
            query=query,
            limit=500,
        )
        if normalized_scope:
            entries = [
                item
                for item in entries
                if str(item.get("scope_role_id", "")) == normalized_scope
            ]
        available_count = len(entries)
        entries = entries[:requested]
        memory_ids = [str(item["memory_id"]) for item in entries]
        term_maps: dict[str, dict[str, float]] = {memory_id: {} for memory_id in memory_ids}
        if memory_ids:
            placeholders = ",".join("?" for _ in memory_ids)
            with self._lock:
                rows = self._connection.execute(
                    f"SELECT memory_id, term, weight FROM memory_terms "
                    f"WHERE memory_id IN ({placeholders})",
                    memory_ids,
                ).fetchall()
            for row in rows:
                memory_id = str(row["memory_id"])
                term = str(row["term"])
                if _graph_term_is_useful(term):
                    term_maps.setdefault(memory_id, {})[term] = float(row["weight"])
        document_frequency: dict[str, int] = {}
        for terms in term_maps.values():
            for term in terms:
                document_frequency[term] = document_frequency.get(term, 0) + 1
        maximum_discriminating_frequency = max(3, int(len(entries) * 0.35))
        term_idf = {
            term: math.log(
                (len(entries) + 1.0) / (frequency + 1.0)
            ) + 0.25
            for term, frequency in document_frequency.items()
            if frequency <= maximum_discriminating_frequency
        }
        vector_maps: dict[str, dict[str, float]] = {}
        vector_norms: dict[str, float] = {}
        for memory_id, terms in term_maps.items():
            vector = {
                term: weight * term_idf[term]
                for term, weight in terms.items()
                if term in term_idf and term_idf[term] > 0.0
            }
            vector_maps[memory_id] = vector
            vector_norms[memory_id] = math.sqrt(
                sum(value * value for value in vector.values())
            )

        nodes: list[dict[str, Any]] = []
        by_id: dict[str, dict[str, Any]] = {}
        for entry in entries:
            memory_id = str(entry["memory_id"])
            terms = vector_maps.get(memory_id, {})
            ranked_terms = sorted(
                terms,
                key=lambda term: (terms[term], len(term), term),
                reverse=True,
            )
            title = str(entry.get("title", "")).strip()
            content = str(entry.get("content", "")).strip()
            node = {
                "id": memory_id,
                "memory_id": memory_id,
                "scope_role_id": str(entry.get("scope_role_id", SHARED_SCOPE)),
                "kind": str(entry.get("kind", "episodic")),
                "title": title or _graph_preview(content, 28),
                "content": content,
                "keywords": ranked_terms[:6],
                "trigger_terms": list(entry.get("trigger_terms", []))[:12],
                "importance": round(float(entry.get("importance", 0.5)), 4),
                "confidence": round(float(entry.get("confidence", 1.0)), 4),
                "valence": round(float(entry.get("valence", 0.0)), 4),
                "source": str(entry.get("source", "")),
                "source_event_id": str(entry.get("source_event_id", "")),
                "created_at": int(entry.get("created_at", 0)),
                "updated_at": int(entry.get("updated_at", 0)),
                "last_recalled_at": int(entry.get("last_recalled_at", 0)),
                "recall_count": int(entry.get("recall_count", 0)),
                "always_active": bool(entry.get("always_active", False)),
                "enabled": bool(entry.get("enabled", True)),
                "connection_count": 0,
            }
            nodes.append(node)
            by_id[memory_id] = node

        title_counts: dict[str, int] = {}
        for node in nodes:
            normalized_title = _normalize_text(node["title"])
            title_counts[normalized_title] = title_counts.get(normalized_title, 0) + 1
        for node in nodes:
            title = str(node["title"])
            display_title = title
            if title_counts.get(_normalize_text(title), 0) > 1:
                qualifier = next(
                    (
                        str(term)
                        for term in node.get("keywords", [])
                        if _normalize_text(term) not in _normalize_text(title)
                    ),
                    "",
                )
                if qualifier:
                    display_title = f"{title} · {qualifier}"
            node["display_title"] = _graph_preview(display_title, 42)

        candidates: list[dict[str, Any]] = []
        # 世界间隔换算系数只取一次(#23):时间分段随倍率缩放,循环内不做时钟查询
        world_rate = self._journey_clock(save_id)[2]
        for left_index, left in enumerate(entries):
            left_id = str(left["memory_id"])
            left_terms = vector_maps.get(left_id, {})
            left_triggers = {
                _normalize_text(item)
                for item in left.get("trigger_terms", [])
                if _graph_term_is_useful(_normalize_text(item))
            }
            for right in entries[left_index + 1 :]:
                right_id = str(right["memory_id"])
                right_terms = vector_maps.get(right_id, {})
                weighted_shared_terms = sorted(
                    [
                        (
                            term,
                            left_terms[term] * right_terms[term],
                        )
                        for term in set(left_terms).intersection(right_terms)
                    ],
                    key=lambda item: (item[1], len(item[0]), item[0]),
                    reverse=True,
                )
                shared_terms = [term for term, _weight in weighted_shared_terms]
                denominator = vector_norms.get(left_id, 0.0) * vector_norms.get(right_id, 0.0)
                cosine_similarity = (
                    sum(weight for _term, weight in weighted_shared_terms) / denominator
                    if denominator > 0.0
                    else 0.0
                )
                right_triggers = {
                    _normalize_text(item)
                    for item in right.get("trigger_terms", [])
                    if _graph_term_is_useful(_normalize_text(item))
                }
                shared_triggers = sorted(
                    term
                    for term in left_triggers.intersection(right_triggers)
                    if document_frequency.get(term, 0) <= max(3, int(len(entries) * 0.22))
                )
                left_source = _graph_source_family(str(left.get("source_event_id", "")))
                right_source = _graph_source_family(str(right.get("source_event_id", "")))
                same_event = bool(left_source and left_source == right_source)
                if cosine_similarity < 0.08 and not shared_triggers and not same_event:
                    continue
                strength = min(0.78, cosine_similarity * 0.82)
                reasons: list[str] = []
                if cosine_similarity >= 0.80:
                    reasons.append("内容高度相似")
                if shared_terms:
                    reasons.append("共享主题：" + "、".join(shared_terms[:4]))
                if shared_triggers:
                    strength += 0.10
                    reasons.append("相同触发词：" + "、".join(shared_triggers[:3]))
                if same_event:
                    strength += 0.40
                    reasons.append("来自同一次经历")
                if str(left.get("kind", "")) == str(right.get("kind", "")):
                    strength += 0.015
                if str(left.get("scope_role_id", "")) == str(right.get("scope_role_id", "")):
                    strength += 0.010
                time_gap = abs(
                    int(left.get("created_at", 0)) - int(right.get("created_at", 0))
                ) * world_rate  # 世界间隔随倍率缩放(#23)
                # 时间分段权重：让时间上相关的事件自然浮现
                if time_gap <= 3_600:
                    strength += 0.18
                    reasons.append("一小时内")
                elif time_gap <= 86_400:
                    strength += 0.12
                    reasons.append("同一天")
                elif time_gap <= 7 * 86_400:
                    strength += 0.06
                    reasons.append("一周内")
                # 召回强化：经常一起被想起的记忆关联更强
                left_recall = int(left.get("recall_count", 0))
                right_recall = int(right.get("recall_count", 0))
                if left_recall >= 3 and right_recall >= 3:
                    boost = min(0.10, (math.log1p(left_recall) + math.log1p(right_recall)) * 0.015)
                    strength += boost
                    reasons.append("经常被一起想起")
                candidates.append(
                    {
                        "source": left_id,
                        "target": right_id,
                        "strength": round(min(1.0, strength), 4),
                        "shared_terms": shared_terms[:6],
                        "reasons": reasons[:5],
                        "same_source_event": same_event,
                        "time_gap_seconds": time_gap,
                    }
                )

        # 同源星形去噪：同一源事件的记忆只保留与组内最高 importance 节点的连接，
        # 避免"同一个对话的碎片"互相全连挤占度预算
        same_event_groups: dict[str, list[dict[str, Any]]] = {}
        for edge in candidates:
            if edge["same_source_event"]:
                # 用边两端记忆的 source_event_id 家族分组（不是 memory_id）
                source_family = _graph_source_family(
                    str(by_id.get(str(edge["source"]), {}).get("source_event_id", ""))
                )
                target_family = _graph_source_family(
                    str(by_id.get(str(edge["target"]), {}).get("source_event_id", ""))
                )
                family = source_family or target_family
                if family:
                    same_event_groups.setdefault(family, []).append(edge)
        suppressed_source_edge_ids: set[tuple[str, str]] = set()
        for group in same_event_groups.values():
            if len(group) <= 1:
                continue
            center_candidates: dict[str, float] = {}
            for edge in group:
                center_candidates[str(edge["source"])] = max(
                    center_candidates.get(str(edge["source"]), 0.0),
                    float(by_id.get(str(edge["source"]), {}).get("importance", 0.0)),
                )
                center_candidates[str(edge["target"])] = max(
                    center_candidates.get(str(edge["target"]), 0.0),
                    float(by_id.get(str(edge["target"]), {}).get("importance", 0.0)),
                )
            center = max(center_candidates, key=lambda item: center_candidates[item])
            for edge in group:
                if str(edge["source"]) != center and str(edge["target"]) != center:
                    suppressed_source_edge_ids.add(
                        tuple(sorted((str(edge["source"]), str(edge["target"]))))
                    )
        if suppressed_source_edge_ids:
            candidates = [
                edge
                for edge in candidates
                if tuple(sorted((str(edge["source"]), str(edge["target"]))))
                not in suppressed_source_edge_ids
            ]

        # 同天生活链（骨架优先）：同一天产生的 daily_digest 记忆按时间顺序串联，
        # 先于语义边加入，保证"一天的生活"在图上形成可读的时间线
        daily_by_day: dict[str, list[str]] = {}
        for node in nodes:
            if str(node.get("source", "")) != "daily_digest":
                continue
            day_key = time.strftime(
                "%Y-%m-%d", time.localtime(int(node.get("created_at", 0)))
            )
            daily_by_day.setdefault(day_key, []).append(str(node["id"]))
        chain_edges: list[dict[str, Any]] = []
        for day_key, ids in daily_by_day.items():
            ids.sort(
                key=lambda mid: int(by_id.get(mid, {}).get("created_at", 0))
            )
            for index in range(len(ids) - 1):
                left_id, right_id = ids[index], ids[index + 1]
                chain_edges.append(
                    {
                        "source": left_id,
                        "target": right_id,
                        "strength": 0.50,
                        "shared_terms": [],
                        "reasons": ["同一天的生活"],
                        "same_source_event": False,
                        "time_gap_seconds": abs(
                            int(by_id[left_id].get("created_at", 0))
                            - int(by_id[right_id].get("created_at", 0))
                        ),
                    }
                )

        candidates.sort(
            key=lambda edge: (float(edge["strength"]), len(edge["shared_terms"])),
            reverse=True,
        )
        degrees = {memory_id: 0 for memory_id in memory_ids}
        edges: list[dict[str, Any]] = []
        # 链边先行（骨架）
        for edge in chain_edges:
            source = str(edge["source"])
            target = str(edge["target"])
            if degrees[source] >= 7 or degrees[target] >= 7:
                continue
            edge_key = tuple(sorted((source, target)))
            if any(
                tuple(sorted((str(e["source"]), str(e["target"])))) == edge_key
                for e in edges
            ):
                continue
            edges.append(edge)
            degrees[source] += 1
            degrees[target] += 1
        # 语义边填充
        for edge in candidates:
            source = str(edge["source"])
            target = str(edge["target"])
            if degrees[source] >= 7 or degrees[target] >= 7:
                continue
            edge_key = tuple(sorted((source, target)))
            if any(
                tuple(sorted((str(e["source"]), str(e["target"])))) == edge_key
                for e in edges
            ):
                continue
            edges.append(edge)
            degrees[source] += 1
            degrees[target] += 1
            if len(edges) >= 600:
                break
        for memory_id, degree in degrees.items():
            by_id[memory_id]["connection_count"] = degree

        # 孤立节点搭桥：度=0 的节点连到词法重叠最多的邻居。
        # 仅当存在真实共享词时才搭桥——避免把完全无关的记忆强行连上。
        isolated = [
            str(node["id"])
            for node in nodes
            if degrees.get(str(node["id"]), 0) == 0
        ]
        for mid in isolated:
            if degrees[mid] >= 1:
                continue
            best_neighbor = ""
            best_overlap = 0
            mid_terms = set(term_maps.get(mid, {}))
            mid_time = int(by_id.get(mid, {}).get("created_at", 0))
            for other in memory_ids:
                if other == mid or degrees.get(other, 0) >= 7:
                    continue
                other_terms = set(term_maps.get(other, {}))
                overlap = len(mid_terms.intersection(other_terms))
                if overlap > best_overlap:
                    best_overlap = overlap
                    best_neighbor = other
            if best_neighbor and best_overlap > 0:
                edges.append(
                    {
                        "source": mid,
                        "target": best_neighbor,
                        "strength": 0.38,
                        "shared_terms": [],
                        "reasons": ["共享主题"],
                        "same_source_event": False,
                        "time_gap_seconds": abs(
                            int(by_id.get(best_neighbor, {}).get("created_at", 0)) - mid_time
                        ),
                    }
                )
                degrees[mid] += 1
                degrees[best_neighbor] += 1

        for memory_id, degree in degrees.items():
            by_id[memory_id]["connection_count"] = degree
        connected = sum(1 for degree in degrees.values() if degree > 0)
        return {
            "schema_version": 1,
            "backend": "heartloom",
            "generated_at": int(time.time()),
            "scope": normalized_scope,
            "query": _clean_text(query, 200),
            "nodes": nodes,
            "edges": edges,
            "summary": {
                "node_count": len(nodes),
                "available_node_count": available_count,
                "edge_count": len(edges),
                "connected_node_count": connected,
                "isolated_node_count": len(nodes) - connected,
                "truncated": available_count > requested,
            },
        }

    def get_memory(self, save_id: str, memory_id: str) -> dict[str, Any] | None:
        with self._lock:
            row = self._connection.execute(
                "SELECT * FROM memory_entries WHERE save_id = ? AND memory_id = ?",
                (save_id, memory_id),
            ).fetchone()
        return self._memory_row(row) if row else None

    def get_memory_by_source_event(
        self,
        *,
        save_id: str,
        source: str,
        source_event_id: str,
        scope_role_id: str = SHARED_SCOPE,
        include_disabled: bool = False,
        active_only: bool = False,
    ) -> dict[str, Any] | None:
        """Imports check existence across lifecycles. Dialogue requires active entries."""
        with self._lock:
            row = self._connection.execute(
                """
                SELECT * FROM memory_entries
                WHERE save_id = ? AND source = ? AND source_event_id = ?
                  AND scope_role_id = ? AND (enabled = 1 OR ?)
                  AND (NOT ? OR lifecycle = 'active')
                """,
                (save_id, source, source_event_id, scope_role_id, include_disabled, active_only),
            ).fetchone()
        return self._memory_row(row) if row else None

    def delete_memory(self, save_id: str, memory_id: str) -> bool:
        with self._lock, self._connection:
            cursor = self._connection.execute(
                "DELETE FROM memory_entries WHERE save_id = ? AND memory_id = ?",
                (save_id, memory_id),
            )
            if cursor.rowcount:
                self._set_meta("last_write_at", str(int(time.time())))
            return cursor.rowcount > 0

    def get_cached_response(self, save_id: str, request_id: str) -> dict[str, Any] | None:
        with self._lock:
            row = self._connection.execute(
                "SELECT response_json FROM replay_cache WHERE save_id = ? AND request_id = ?",
                (save_id, request_id),
            ).fetchone()
        if not row:
            return None
        parsed = _json_object(row["response_json"])
        return parsed or None

    def cache_response(
        self, save_id: str, request_id: str, role_id: str, response: dict[str, Any]
    ) -> None:
        with self._lock, self._connection:
            self._connection.execute(
                """
                INSERT INTO replay_cache(save_id, request_id, role_id, response_json, created_at)
                VALUES (?, ?, ?, ?, ?)
                ON CONFLICT(save_id, request_id) DO UPDATE SET
                    role_id = excluded.role_id,
                    response_json = excluded.response_json,
                    created_at = excluded.created_at
                """,
                (save_id, request_id, role_id, _json(response), int(time.time())),
            )

    def update_session(self, save_id: str, selected_role_id: str, message_id: str) -> dict[str, Any]:
        if selected_role_id not in self.role_ids:
            raise MemoryStoreError("selected_role_id is invalid")
        now = int(time.time())
        with self._lock, self._connection:
            self._connection.execute(
                """
                INSERT INTO session_state(save_id, selected_role_id, turn_index, last_message_id, updated_at)
                VALUES (?, ?, 1, ?, ?)
                ON CONFLICT(save_id) DO UPDATE SET
                    selected_role_id = excluded.selected_role_id,
                    turn_index = CASE
                        WHEN session_state.last_message_id = excluded.last_message_id
                        THEN session_state.turn_index
                        ELSE session_state.turn_index + 1
                    END,
                    last_message_id = excluded.last_message_id,
                    updated_at = excluded.updated_at
                """,
                (save_id, selected_role_id, message_id, now),
            )
            row = self._connection.execute(
                "SELECT * FROM session_state WHERE save_id = ?", (save_id,)
            ).fetchone()
        return dict(row) if row else {}

    def reset_session_cache(self, save_id: str) -> None:
        with self._lock, self._connection:
            self._connection.execute("DELETE FROM replay_cache WHERE save_id = ?", (save_id,))
            self._connection.execute("DELETE FROM session_state WHERE save_id = ?", (save_id,))

    def sync_life_state(
        self,
        *,
        save_id: str,
        selected_role_id: str,
        snapshot: dict[str, Any],
        last_user_activity_at: int,
        next_event_at: int,
        now: int | None = None,
    ) -> dict[str, Any]:
        if selected_role_id not in self.role_ids:
            raise MemoryStoreError("selected_role_id is invalid")
        timestamp = max(1, int(now or time.time()))
        snapshot = dict(snapshot)
        with self._lock, self._connection:
            # #22 后端真相源:decay_state 是后端独占的保留键。客户端上传的快照
            # 不携带它;换新快照时必须原样保留,否则权威衰减状态会被回滚。
            previous = self._connection.execute(
                "SELECT snapshot_json FROM life_state WHERE save_id = ?", (save_id,)
            ).fetchone()
            decay_state: dict[str, Any] = {}
            if previous is not None:
                previous_snapshot = _json_object(previous["snapshot_json"])
                candidate = previous_snapshot.get("decay_state")
                if isinstance(candidate, dict):
                    decay_state = dict(candidate)
            if not decay_state:
                # 首次播种:采用客户端当前值,水位锚定当下,不结算迁移缺口。
                roles_snapshot = (
                    snapshot.get("roles")
                    if isinstance(snapshot.get("roles"), dict)
                    else {}
                )
                world_now_value = self.world_now(save_id)
                for role_id, role_snapshot in roles_snapshot.items():
                    role_stats = (
                        role_snapshot.get("stats")
                        if isinstance(role_snapshot, dict)
                        and isinstance(role_snapshot.get("stats"), dict)
                        else {}
                    )
                    if role_stats:
                        decay_state[str(role_id)] = {
                            "stats": dict(role_stats),
                            "decay_world": world_now_value,
                        }
            self._apply_client_stat_deltas(save_id, snapshot, decay_state)
            if decay_state:
                snapshot["decay_state"] = decay_state
        encoded_snapshot = _json(snapshot)
        if len(encoded_snapshot) > 64_000:
            raise MemoryStoreError("life snapshot is too large")
        next_due = max(timestamp + 60, int(next_event_at))
        with self._lock, self._connection:
            self._connection.execute(
                """
                INSERT INTO life_state (
                    save_id, selected_role_id, snapshot_json,
                    last_user_activity_at, last_sync_at, next_event_at, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(save_id) DO UPDATE SET
                    selected_role_id = excluded.selected_role_id,
                    snapshot_json = excluded.snapshot_json,
                    last_user_activity_at = excluded.last_user_activity_at,
                    last_sync_at = excluded.last_sync_at,
                    next_event_at = CASE
                        WHEN life_state.next_event_at <= 0 THEN excluded.next_event_at
                        ELSE life_state.next_event_at
                    END,
                    updated_at = excluded.updated_at
                """,
                (
                    save_id,
                    selected_role_id,
                    encoded_snapshot,
                    max(0, int(last_user_activity_at)),
                    timestamp,
                    next_due,
                    timestamp,
                ),
            )
            row = self._connection.execute(
                "SELECT * FROM life_state WHERE save_id = ?", (save_id,)
            ).fetchone()
        return self._life_state_row(row) if row else {}

    def advance_life_decay(
        self,
        *,
        save_id: str,
        hourly_rates: dict[str, dict[str, float]],
    ) -> dict[str, dict[str, float]]:
        """#22 后端真相源:按 world_time 推进双角色生理衰减(钳位 0-100,记事件日志)。

        权威衰减状态存放在 life_state 快照的保留键 ``decay_state`` 内(客户端永不
        写入,sync 时由后端自行保留);水位按角色独立,重复调用安全。返回
        ``{role_id: {stat: delta}}``,无角色发生实际变化时返回空 dict。
        """
        results: dict[str, dict[str, float]] = {}
        with self._lock, self._connection:
            row = self._connection.execute(
                "SELECT snapshot_json FROM life_state WHERE save_id = ?", (save_id,)
            ).fetchone()
            if row is None:
                return results
            snapshot = _json_object(row["snapshot_json"])
            roles_snapshot = (
                snapshot.get("roles")
                if isinstance(snapshot.get("roles"), dict)
                else {}
            )
            if not roles_snapshot:
                return results
            decay_state = (
                dict(snapshot.get("decay_state"))
                if isinstance(snapshot.get("decay_state"), dict)
                else {}
            )
            scales = (
                snapshot.get("decay_scales")
                if isinstance(snapshot.get("decay_scales"), dict)
                else {}
            )
            life_time_scale = float(scales.get("life_time_scale", 1.0) or 1.0)
            world_now_value = self.world_now(save_id)
            for role_id, role_snapshot in roles_snapshot.items():
                role_key = str(role_id)
                role_state = (
                    dict(decay_state.get(role_key))
                    if isinstance(decay_state.get(role_key), dict)
                    else {}
                )
                stats = (
                    dict(role_state.get("stats"))
                    if isinstance(role_state.get("stats"), dict)
                    else {}
                )
                if not stats:
                    # 首次播种:直接采用客户端快照的当前值,水位锚定在当下,
                    # 避免迁移瞬间把历史缺口一次性结算。
                    seeded = (
                        role_snapshot.get("stats")
                        if isinstance(role_snapshot.get("stats"), dict)
                        else {}
                    )
                    if not seeded:
                        continue
                    stats = dict(seeded)
                rates = hourly_rates.get(role_key, {})
                role_scale = float(
                    (scales.get("role_scales", {}) or {}).get(role_key, 1.0) or 1.0
                )
                last_decay = float(role_state.get("decay_world", world_now_value))
                elapsed_days = max(0.0, world_now_value - last_decay)
                applied: dict[str, float] = {}
                for stat, per_hour in rates.items():
                    if stat not in stats:
                        continue
                    current = float(stats[stat])
                    delta = (
                        float(per_hour)
                        * 24.0
                        * elapsed_days
                        * life_time_scale
                        * role_scale
                    )
                    new_value = max(0.0, min(100.0, current + delta))
                    rounded_delta = round(new_value - current, 2)
                    if abs(rounded_delta) < 0.01:
                        continue
                    stats[stat] = round(new_value, 2)
                    applied[stat] = rounded_delta
                decay_state[role_key] = {
                    "stats": stats,
                    "decay_world": world_now_value,
                }
                if applied:
                    results[role_key] = applied
                    self._connection.execute(
                        """
                        INSERT INTO state_events (
                            event_id, save_id, role_id, kind, delta_json, world_time, real_unix, note
                        ) VALUES (?, ?, ?, 'decay', ?, ?, ?, ?)
                        """,
                        (
                            "ste-" + uuid.uuid4().hex,
                            save_id,
                            role_key,
                            _json(applied),
                            world_now_value,
                            int(time.time()),
                            f"elapsed={elapsed_days:.4f}d",
                        ),
                    )
            snapshot["decay_state"] = decay_state
            self._connection.execute(
                "UPDATE life_state SET snapshot_json = ?, updated_at = ? WHERE save_id = ?",
                (_json(snapshot), int(time.time()), save_id),
            )
        return results

    def due_life_states(self, now: int | None = None, limit: int = 8) -> list[dict[str, Any]]:
        timestamp = max(1, int(now or time.time()))
        requested = max(1, min(32, int(limit)))
        with self._lock, self._connection:
            # 过期未 ack 的投递直接清理：客户端长期不启动时避免饿死离线生成与表膨胀。
            # TTL 按 world_time(世界天)计算(#23),现实时间仅经 journey_clock 换算。
            self._connection.execute(
                """
                DELETE FROM life_outbox
                WHERE acked_at = 0
                  AND world_created_at <= (
                      SELECT jc.world_value + (? - jc.anchor_real) / 86400.0 * jc.rate
                      FROM journey_clock AS jc
                      WHERE jc.save_id = life_outbox.save_id
                  )
                """,
                (timestamp - LIFE_OUTBOX_TTL_WORLD_DAYS * 86400.0,),
            )
            rows = self._connection.execute(
                """
                SELECT state.*
                FROM life_state AS state
                WHERE state.next_event_at > 0
                  AND state.next_event_at <= ?
                  AND NOT EXISTS (
                      SELECT 1 FROM life_outbox AS outbox
                      WHERE outbox.save_id = state.save_id
                        AND outbox.acked_at = 0
                        AND outbox.world_created_at > (
                            SELECT jc.world_value + (? - jc.anchor_real) / 86400.0 * jc.rate
                            FROM journey_clock AS jc
                            WHERE jc.save_id = outbox.save_id
                        )
                  )
                ORDER BY state.next_event_at ASC
                LIMIT ?
                """,
                (timestamp, timestamp - LIFE_OUTBOX_TTL_WORLD_DAYS * 86400.0, requested),
            ).fetchall()
        return [self._life_state_row(row) for row in rows]

    def defer_life_event(
        self,
        save_id: str,
        next_event_at: int,
        *,
        failed: bool = False,
        now: int | None = None,
    ) -> None:
        timestamp = max(1, int(now or time.time()))
        with self._lock, self._connection:
            self._connection.execute(
                """
                UPDATE life_state
                SET next_event_at = ?,
                    consecutive_failures = CASE
                        WHEN ? THEN consecutive_failures + 1 ELSE consecutive_failures
                    END,
                    updated_at = ?
                WHERE save_id = ?
                """,
                (max(timestamp + 60, int(next_event_at)), int(bool(failed)), timestamp, save_id),
            )

    def complete_life_event(
        self,
        save_id: str,
        role_id: str,
        next_event_at: int,
        *,
        now: int | None = None,
    ) -> None:
        if role_id not in self.role_ids:
            raise MemoryStoreError("role_id is invalid")
        timestamp = max(1, int(now or time.time()))
        with self._lock, self._connection:
            self._connection.execute(
                """
                UPDATE life_state
                SET next_event_at = ?, last_event_at = ?, last_role_id = ?,
                    consecutive_failures = 0, updated_at = ?
                WHERE save_id = ?
                """,
                (
                    max(timestamp + 60, int(next_event_at)),
                    timestamp,
                    role_id,
                    timestamp,
                    save_id,
                ),
            )

    def enqueue_life_delivery(
        self,
        *,
        delivery_id: str,
        save_id: str,
        role_id: str,
        kind: str,
        payload: dict[str, Any],
        created_at: int | None = None,
        available_at: int | None = None,
    ) -> dict[str, Any]:
        if role_id not in self.role_ids:
            raise MemoryStoreError("role_id is invalid")
        normalized_id = _safe_source_id(delivery_id, _json(payload))
        timestamp = max(1, int(created_at or time.time()))
        available = max(1, int(available_at or timestamp))
        encoded_payload = _json(payload)
        if len(encoded_payload) > 64_000:
            raise MemoryStoreError("life outbox payload is too large")
        with self._lock, self._connection:
            self._connection.execute(
                """
                INSERT INTO life_outbox (
                    delivery_id, save_id, role_id, kind, payload_json,
                    created_at, available_at, acked_at, world_created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?)
                ON CONFLICT(delivery_id) DO NOTHING
                """,
                (
                    normalized_id,
                    save_id,
                    role_id,
                    _clean_text(kind, 40) or "proactive",
                    encoded_payload,
                    timestamp,
                    available,
                    self.world_now(save_id),
                ),
            )
            row = self._connection.execute(
                "SELECT * FROM life_outbox WHERE delivery_id = ?", (normalized_id,)
            ).fetchone()
        return self._life_outbox_row(row) if row else {}

    def poll_life_outbox(
        self,
        save_id: str,
        *,
        limit: int = 16,
        now: int | None = None,
    ) -> list[dict[str, Any]]:
        timestamp = max(1, int(now or time.time()))
        requested = max(1, min(64, int(limit)))
        with self._lock:
            rows = self._connection.execute(
                """
                SELECT * FROM life_outbox
                WHERE save_id = ? AND acked_at = 0 AND available_at <= ?
                  AND world_created_at > ?
                ORDER BY created_at ASC, delivery_id ASC
                LIMIT ?
                """,
                (save_id, timestamp, self.world_now(save_id) - LIFE_OUTBOX_TTL_WORLD_DAYS, requested),
            ).fetchall()
        return [self._life_outbox_row(row) for row in rows]

    def ack_life_outbox(
        self,
        save_id: str,
        delivery_ids: Iterable[str],
        *,
        now: int | None = None,
    ) -> int:
        normalized_ids = [
            str(item).strip()[:192]
            for item in dict.fromkeys(delivery_ids)
            if str(item).strip()
        ][:64]
        if not normalized_ids:
            return 0
        timestamp = max(1, int(now or time.time()))
        placeholders = ",".join("?" for _ in normalized_ids)
        with self._lock, self._connection:
            cursor = self._connection.execute(
                f"""
                UPDATE life_outbox SET acked_at = ?
                WHERE save_id = ? AND acked_at = 0
                  AND delivery_id IN ({placeholders})
                """,
                [timestamp, save_id, *normalized_ids],
            )
        return max(0, int(cursor.rowcount))

    def record_life_events(
        self,
        *,
        save_id: str,
        events: list[dict[str, Any]],
    ) -> dict[str, Any]:
        """Record Godot-reported life events (daily plan / self-care / personality).

        Idempotent: PRIMARY KEY (event_id, save_id) ignores duplicates, so a
        Godot client replaying the same event after a crash cannot double-record.
        """
        if not isinstance(events, list) or len(events) > 20:
            raise MemoryStoreError("recent_events must be a list with at most 20 items")
        timestamp = max(1, int(time.time()))
        recorded = 0
        with self._lock, self._connection:
            for raw in events:
                if not isinstance(raw, dict):
                    continue
                event_id = _safe_source_id(str(raw.get("event_id", "")), _json(raw))
                role_id = str(raw.get("role_id", "")).strip()
                if role_id not in self.role_ids:
                    continue
                target_role = str(raw.get("target_role", "")).strip()
                if target_role not in self.role_ids:
                    target_role = ""
                action = _clean_text(raw.get("action", ""), 64) or "life_activity"
                description = _clean_text(raw.get("description", ""), 500)
                occurred = max(1, int(raw.get("occurred_at_unix") or timestamp))
                # 钳到 0:补报的早于旅程锚点的事件不该落到负世界日
                # (负日会被日分桶与 12h 时代的旧逻辑永久漏掉)。
                world_occurred = max(0.0, self.world_from_real(save_id, occurred))
                stat_changes = raw.get("stat_changes", {})
                if not isinstance(stat_changes, (dict, list)):
                    stat_changes = {}
                encoded_stats = _json(stat_changes)
                if len(encoded_stats) > 8_000:
                    encoded_stats = "{}"
                cursor = self._connection.execute(
                    """
                    INSERT INTO life_events (
                        event_id, save_id, role_id, target_role, action, description,
                        occurred_at_unix, world_occurred_at, stat_changes_json, created_at
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(event_id, save_id) DO NOTHING
                    """,
                    (
                        event_id,
                        save_id,
                        role_id,
                        target_role,
                        action,
                        description,
                        occurred,
                        world_occurred,
                        encoded_stats,
                        timestamp,
                    ),
                )
                recorded += int(cursor.rowcount or 0)
        return {"recorded": recorded, "total": len(events)}

    def list_life_events(
        self,
        *,
        save_id: str,
        role_id: str = "",
        action: str = "",
        limit: int = 200,
        before_unix: int = 0,
    ) -> list[dict[str, Any]]:
        """Read-only life-event timeline for the Godot review page."""
        requested = max(1, min(500, int(limit)))
        clauses = ["save_id = ?"]
        params: list[Any] = [save_id]
        if role_id:
            if role_id not in self.role_ids:
                raise MemoryStoreError("role_id is invalid")
            clauses.append("role_id = ?")
            params.append(role_id)
        if action:
            clauses.append("action = ?")
            params.append(_clean_text(action, 64))
        if before_unix > 0:
            clauses.append("occurred_at_unix < ?")
            params.append(max(1, int(before_unix)))
        params.append(requested)
        with self._lock:
            rows = self._connection.execute(
                f"""
                SELECT * FROM life_events
                WHERE {' AND '.join(clauses)}
                ORDER BY occurred_at_unix DESC
                LIMIT ?
                """,
                params,
            ).fetchall()
        return [self._life_event_row(row) for row in rows]

    def digest_completed(self, *, save_id: str, role_id: str, day_key: str) -> bool:
        """True if a digest for this save+role+day was already produced."""
        if role_id not in self.role_ids:
            raise MemoryStoreError("role_id is invalid")
        with self._lock:
            row = self._connection.execute(
                "SELECT 1 FROM digest_state WHERE save_id = ? AND role_id = ? AND day_key = ?",
                (save_id, role_id, day_key),
            ).fetchone()
        return row is not None

    def mark_digest_completed(
        self, *, save_id: str, role_id: str, day_key: str, memory_id: str = ""
    ) -> None:
        if role_id not in self.role_ids:
            raise MemoryStoreError("role_id is invalid")
        timestamp = max(1, int(time.time()))
        with self._lock, self._connection:
            self._connection.execute(
                """
                INSERT INTO digest_state(save_id, role_id, day_key, memory_id, created_at)
                VALUES (?, ?, ?, ?, ?)
                ON CONFLICT(save_id, role_id, day_key) DO NOTHING
                """,
                (save_id, role_id, _clean_text(day_key, 10), _clean_text(memory_id, 80), timestamp),
            )

    def digest_day_events(
        self,
        *,
        save_id: str,
        role_id: str,
        world_day: int,
        limit: int = 50,
    ) -> list[dict[str, Any]]:
        """Life events for one role within one world day [world_day, world_day+1).

        #23 收尾:分桶与窗口全部按 world_time(rate≠1 下与现实日历不再恒等)。
        """
        requested = max(1, min(100, int(limit)))
        day_start = float(int(world_day))
        day_end = day_start + 1.0
        with self._lock:
            rows = self._connection.execute(
                """
                SELECT * FROM life_events
                WHERE save_id = ? AND role_id = ?
                  AND world_occurred_at >= ? AND world_occurred_at < ?
                ORDER BY occurred_at_unix ASC
                LIMIT ?
                """,
                (save_id, role_id, day_start, day_end, requested),
            ).fetchall()
        return [self._life_event_row(row) for row in rows]

    def digest_pending_saves(self, now: int | None = None) -> list[dict[str, str]]:
        """Saves with life events whose world day has ended and not yet digested.

        #23 收尾:day_key 为世界日键 `w{day:04d}`(原为现实日期)。「这一天结束」
        的判定 = 最新事件的整数世界日 < 当前整数世界日,倍率天然正确;
        原 12h 现实冷却只是「天还没结束」的代理,已被该判定取代。
        """
        del now  # 兼容旧签名;分桶与冷却全部按世界日,不再读现实时间
        with self._lock:
            saves = [
                str(row["save_id"])
                for row in self._connection.execute(
                    "SELECT DISTINCT save_id FROM life_events ORDER BY save_id"
                ).fetchall()
            ]
            pending: list[dict[str, str]] = []
            for save_id in saves:
                world_now_value = self.world_now(save_id)
                rows = self._connection.execute(
                    """
                    SELECT role_id,
                           CAST(MAX(world_occurred_at) AS INTEGER) AS world_day
                    FROM life_events
                    WHERE save_id = ?
                    GROUP BY role_id, CAST(world_occurred_at AS INTEGER)
                    """,
                    (save_id,),
                ).fetchall()
                for row in rows:
                    world_day = int(row["world_day"])
                    if world_day >= int(world_now_value):
                        continue  # 这一天还没过完
                    day_key = f"w{world_day:04d}"
                    done = self._connection.execute(
                        "SELECT 1 FROM digest_state WHERE save_id = ? AND role_id = ? AND day_key = ?",
                        (save_id, str(row["role_id"]), day_key),
                    ).fetchone()
                    if done is None:
                        pending.append(
                            {
                                "save_id": save_id,
                                "role_id": str(row["role_id"]),
                                "day_key": day_key,
                            }
                        )
        pending.sort(key=lambda item: (item["save_id"], item["role_id"], item["day_key"]))
        return pending[:16]

    def life_save_ids(self) -> list[str]:
        """Distinct save ids that ever synced life state (milestone/weekly scope)."""
        with self._lock:
            rows = self._connection.execute(
                "SELECT DISTINCT save_id FROM life_state ORDER BY save_id"
            ).fetchall()
        return [str(row["save_id"]) for row in rows]

    def journey_save_ids(self) -> list[str]:
        """有任意记忆/生活数据的旅程(夜织/季织枚举,ADR-013)。"""
        return self._existing_journey_ids()

    def memory_count(self, save_id: str) -> int:
        """Total enabled memory entries for a save (milestone counting)."""
        with self._lock:
            row = self._connection.execute(
                "SELECT COUNT(*) FROM memory_entries WHERE save_id = ? AND enabled = 1",
                (save_id,),
            ).fetchone()
        return int(row[0]) if row else 0

    def unlocked_milestones(self, save_id: str) -> dict[str, int]:
        with self._lock:
            rows = self._connection.execute(
                "SELECT milestone_id, unlocked_at FROM milestones WHERE save_id = ?",
                (save_id,),
            ).fetchall()
        return {str(row["milestone_id"]): int(row["unlocked_at"]) for row in rows}

    def mark_milestone(
        self, *, save_id: str, milestone_id: str, source_memory_id: str = ""
    ) -> bool:
        """Record an unlocked milestone; returns False when already present."""
        timestamp = max(1, int(time.time()))
        with self._lock, self._connection:
            cursor = self._connection.execute(
                """
                INSERT INTO milestones(save_id, milestone_id, unlocked_at, source_memory_id)
                VALUES (?, ?, ?, ?)
                ON CONFLICT(save_id, milestone_id) DO NOTHING
                """,
                (save_id, _clean_text(milestone_id, 64), timestamp, _clean_text(source_memory_id, 80)),
            )
            return int(cursor.rowcount or 0) > 0

    def recent_digest_memories(
        self, *, save_id: str, since_world: float, limit: int = 40
    ) -> list[dict[str, Any]]:
        """Daily-digest memories whose world day is >= since_world(weekly insight input)。

        #23 收尾:窗口从现实 created_at 切到 world_created_at(世界天)。
        """
        requested = max(1, min(100, int(limit)))
        with self._lock:
            rows = self._connection.execute(
                """
                SELECT * FROM memory_entries
                WHERE save_id = ? AND source = 'daily_digest' AND world_created_at >= ?
                ORDER BY world_created_at DESC
                LIMIT ?
                """,
                (save_id, float(since_world), requested),
            ).fetchall()
        return [self._memory_row(row) for row in rows]

    def weekly_insight_exists_in_world_week(
        self, *, save_id: str, week_start_world: float
    ) -> bool:
        """当前世界周桶内是否已有周反思记忆(含旧现实周键的存量)。

        #23 收尾的幂等映射不靠改写旧 weekly-* source_event_id:旧键与现实
        ISO 周绑定,而其 world_created_at 已被 v6/v7 映射到世界日;只要
        当前世界周桶里存在任意 weekly_insight 记忆就跳过本周期,旧档升级
        便不会对同一时段重复生成周反思。
        """
        with self._lock:
            row = self._connection.execute(
                """
                SELECT 1 FROM memory_entries
                WHERE save_id = ? AND source = 'weekly_insight' AND enabled = 1
                  AND world_created_at >= ? AND world_created_at < ?
                LIMIT 1
                """,
                (save_id, float(week_start_world), float(week_start_world) + 7.0),
            ).fetchone()
        return row is not None

    # ===== ADR-009:实体-主张层 =====

    @staticmethod
    def _entity_norm(name: str) -> str:
        return re.sub(r"\s+", "", _normalize_text(name))[:80]

    def upsert_entity(
        self,
        *,
        save_id: str,
        name: str,
        kind: str = "concept",
        aliases: list[str] | None = None,
    ) -> str:
        """按 (save_id, name_norm) 幂等 upsert 实体;返回 entity_id(ADR-009 D2)。"""
        clean_name = _clean_text(name, 80)
        norm = self._entity_norm(name)
        if not clean_name or not norm:
            raise MemoryStoreError("entity name is empty")
        if kind not in ENTITY_KINDS:
            kind = "concept"
        merged_aliases: list[str] = []
        for raw in aliases or []:
            alias = _clean_text(str(raw), 80)
            if alias and alias not in merged_aliases:
                merged_aliases.append(alias)
        world_now_value = self.world_now(save_id)
        now = int(time.time())
        with self._lock, self._connection:
            row = self._connection.execute(
                "SELECT entity_id, aliases_json FROM entities WHERE save_id = ? AND name_norm = ?",
                (save_id, norm),
            ).fetchone()
            if row is None:
                entity_id = uuid.uuid4().hex
                self._connection.execute(
                    """
                    INSERT INTO entities (entity_id, save_id, kind, name, name_norm,
                        aliases_json, world_created_at, world_updated_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    (
                        entity_id,
                        save_id,
                        kind,
                        clean_name,
                        norm,
                        _json(merged_aliases),
                        world_now_value,
                        world_now_value,
                    ),
                )
                return entity_id
            entity_id = str(row["entity_id"])
            try:
                existing_aliases = [str(item) for item in json.loads(row["aliases_json"])]
            except (TypeError, ValueError):
                existing_aliases = []
            for alias in merged_aliases:
                if alias not in existing_aliases:
                    existing_aliases.append(alias)
            self._connection.execute(
                "UPDATE entities SET world_updated_at = ?, aliases_json = ? WHERE entity_id = ?",
                (world_now_value, _json(existing_aliases[:16]), entity_id),
            )
            return entity_id

    def recent_entity_names(
        self, save_id: str, role_id: str = "", limit: int = 40
    ) -> list[str]:
        """组织器实体锚定用:该存档最近活跃的实体名(ADR-009 D2)。

        注入 organizer 提示词,让同一人物/事物每轮复用同一名字——
        「林澈/主人」「神经内科/急诊科」各自为政会让修订链接不上。

        必须按角色过滤:这个清单进的是每个角色各自的 organizer 提示词,而
        organizer 的输出又会写成该角色的私有记忆 —— 不过滤时,小奈的私有实体名
        会出现在小玲的提示词里,并可能被写进小玲的私有记忆,正好和隔离目标相反。
        """
        normalized_role = str(role_id or "").strip()
        visibility = ""
        params: list[Any] = [save_id]
        if normalized_role == "*":
            scope_clause = "anchor_memory.scope_role_id = '*'"
        elif normalized_role:
            scope_clause = (
                "(anchor_memory.scope_role_id = ? OR anchor_memory.scope_role_id = '*')"
            )
            params.append(normalized_role)
        else:
            scope_clause = ""
        if scope_clause:
            visibility = f"""
                AND EXISTS (
                    SELECT 1
                    FROM claims AS anchor_claim
                    JOIN memory_entries AS anchor_memory
                      ON anchor_memory.memory_id = anchor_claim.source_memory_id
                     AND anchor_memory.save_id = anchor_claim.save_id
                    WHERE anchor_claim.save_id = entities.save_id
                      AND (
                          anchor_claim.subject_entity_id = entities.entity_id
                          OR anchor_claim.object_entity_id = entities.entity_id
                      )
                      AND anchor_memory.lifecycle = 'active'
                      AND anchor_memory.enabled = 1
                      AND {scope_clause}
                )
            """
        params.append(max(1, min(64, int(limit))))
        with self._lock:
            rows = self._connection.execute(
                f"""
                SELECT name FROM entities
                WHERE save_id = ? {visibility}
                ORDER BY world_updated_at DESC, name_norm LIMIT ?
                """,
                params,
            ).fetchall()
        return [str(row["name"]) for row in rows]

    def _memory_scope_role(self, save_id: str, memory_id: str) -> str:
        """一条记忆的归属 scope;空串 = 没有出处。用于主张修订的 scope 判定。"""
        cleaned = _clean_text(memory_id, 80)
        if not cleaned:
            return ""
        with self._lock:
            row = self._connection.execute(
                """
                SELECT scope_role_id FROM memory_entries
                WHERE save_id = ? AND memory_id = ?
                """,
                (save_id, cleaned),
            ).fetchone()
        return str(row["scope_role_id"]) if row is not None else ""

    def put_claims(
        self,
        *,
        save_id: str,
        claims: list[dict[str, Any]],
        source_memory_id: str = "",
    ) -> dict[str, int]:
        """写入一批主张(ADR-009 D3):同 (subject, predicate) 下

        无当前主张 → 新建;宾语相同 → 强化(confidence 取大);
        宾语不同 → 顶替(旧主张 world_to=现在 + superseded_by 回链,
        新旧来源记忆之间补 conflict 边留审计)。
        """
        stats = {"created": 0, "reinforced": 0, "superseded": 0, "skipped": 0}

        # 修订只在同一 scope 内发生。旧实现只看 (subject, predicate),与来源角色
        # 无关 —— 小奈的私有主张因此能顶掉共享记忆写下的事实,读取端再过一遍
        # 可见性过滤,共享事实就在小玲视图和"仅共享"视图里静默消失,且没有任何
        # 冲突提示。不同 scope 的主张是不同持有者的信念,应当并存而非互相顶替。
        source_scope = self._memory_scope_role(save_id, source_memory_id)

        def _safe_confidence(raw: dict[str, Any]) -> float:
            try:
                return _bounded_float(raw.get("confidence"), 0.0, 1.0, "confidence")
            except MemoryStoreError:
                return 0.8

        for raw in claims[:12]:
            if not isinstance(raw, dict):
                stats["skipped"] += 1
                continue
            subject_name = _clean_text(raw.get("subject", ""), 80)
            predicate = _clean_text(raw.get("predicate", ""), 32)
            object_text = _clean_text(raw.get("object", ""), 200)
            if not subject_name or not predicate or not object_text:
                stats["skipped"] += 1
                continue
            if self._entity_norm(subject_name) == self._entity_norm(object_text):
                stats["skipped"] += 1
                continue
            now = int(time.time())
            world_now_value = self.world_now(save_id)
            superseded_claim_id = ""
            try:
                with self._lock, self._connection:
                    subject_id = self.upsert_entity(
                        save_id=save_id, name=subject_name,
                        kind=str(raw.get("subject_kind", "") or "concept"),
                    )
                    object_id = self.upsert_entity(
                        save_id=save_id, name=object_text,
                        kind=str(raw.get("object_kind", "") or "concept"),
                    )
                    current = self._connection.execute(
                        """
                        SELECT c.claim_id, c.object_entity_id, c.confidence, c.source_memory_id
                        FROM claims AS c
                        LEFT JOIN memory_entries AS m
                          ON m.save_id = c.save_id AND m.memory_id = c.source_memory_id
                        WHERE c.save_id = ? AND c.subject_entity_id = ? AND c.predicate = ?
                          AND c.world_to IS NULL
                          AND COALESCE(m.scope_role_id, '') = ?
                        ORDER BY c.updated_at DESC LIMIT 1
                        """,
                        (save_id, subject_id, predicate, source_scope),
                    ).fetchone()
                    if current is not None and str(current["object_entity_id"]) == object_id:
                        self._connection.execute(
                            """
                            UPDATE claims SET confidence = MAX(confidence, ?), updated_at = ?
                            WHERE claim_id = ?
                            """,
                            (
                                _safe_confidence(raw),
                                now,
                                str(current["claim_id"]),
                            ),
                        )
                        stats["reinforced"] += 1
                        continue
                    # 主键用 uuid:旧实现把秒级时间戳掺进内容哈希,同秒重放同一
                    # 事实会主键碰撞(实弹 23:46 IntegrityError 且日志只有类名);
                    # 幂等由上方 current SELECT 保证,不靠 claim_id 哈希。
                    claim_id = "cl-" + uuid.uuid4().hex
                    self._connection.execute(
                        """
                        INSERT INTO claims (claim_id, save_id, subject_entity_id, predicate,
                            object_entity_id, object_text, source_memory_id, confidence,
                            world_from, created_at, updated_at)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                        """,
                        (
                            claim_id,
                            save_id,
                            subject_id,
                            predicate,
                            object_id,
                            object_text,
                            _clean_text(source_memory_id, 80),
                            _safe_confidence(raw),
                            world_now_value,
                            now,
                            now,
                        ),
                    )
                    if current is not None:
                        self._connection.execute(
                            """
                            UPDATE claims SET world_to = ?, superseded_by_claim_id = ?, updated_at = ?
                            WHERE claim_id = ?
                            """,
                            (world_now_value, claim_id, now, str(current["claim_id"])),
                        )
                        superseded_claim_id = str(current["claim_id"])
                        old_source = str(current["source_memory_id"] or "")
                        if source_memory_id and old_source and source_memory_id != old_source:
                            self._connection.execute(
                                """
                                INSERT INTO memory_links (
                                    link_id, save_id, src_memory_id, dst_memory_id,
                                    link_type, link_strength, reason, world_created_at
                                ) VALUES (?, ?, ?, ?, 'conflict', 0.9, ?, ?)
                                ON CONFLICT(src_memory_id, dst_memory_id, link_type) DO NOTHING
                                """,
                                (
                                    "lk-" + uuid.uuid4().hex,
                                    save_id,
                                    _clean_text(source_memory_id, 80),
                                    _clean_text(old_source, 80),
                                    _clean_text(f"事实更新:{subject_name} {predicate}", 120),
                                    world_now_value,
                                ),
                            )
            except sqlite3.Error as exc:
                # 单条主张落库失败只弃一条、不拖垮整批:整批回滚曾让可写入的
                # 主张也一起蒸发,且类型名日志无法定位根因(ADR-009 尽力而为)。
                stats["skipped"] += 1
                logging.getLogger(__name__).warning(
                    "claim write skipped: %s: %s", type(exc).__name__, exc
                )
                continue
            if superseded_claim_id:
                stats["superseded"] += 1
            else:
                stats["created"] += 1
        return stats

    def current_claims(
        self,
        *,
        save_id: str,
        entity_ids: list[str],
        role_id: str = "",
        limit: int = 12,
    ) -> list[dict[str, Any]]:
        """给定实体的当前有效主张(world_to IS NULL;ADR-009 D4)。

        指定角色时，Claim 必须有一条该角色或共享的 active 来源记忆；没有
        可验证出处的事实只在无角色的全局审计上下文可见。
        """
        ids = [str(item) for item in dict.fromkeys(entity_ids) if item][:32]
        if not ids:
            return []
        placeholders = ",".join("?" * len(ids))
        normalized_role = str(role_id).strip()
        source_visibility = ""
        params: list[Any] = [save_id, *ids]
        if normalized_role == "*":
            source_visibility = """
                AND EXISTS (
                    SELECT 1 FROM memory_entries AS source_memory
                    WHERE source_memory.memory_id = c.source_memory_id
                      AND source_memory.save_id = c.save_id
                      AND source_memory.lifecycle = 'active'
                      AND source_memory.enabled = 1
                      AND source_memory.scope_role_id = '*'
                )
            """
        elif normalized_role:
            source_visibility = """
                AND EXISTS (
                    SELECT 1 FROM memory_entries AS source_memory
                    WHERE source_memory.memory_id = c.source_memory_id
                      AND source_memory.save_id = c.save_id
                      AND source_memory.lifecycle = 'active'
                      AND source_memory.enabled = 1
                      AND (source_memory.scope_role_id = ? OR source_memory.scope_role_id = '*')
                )
            """
            params.append(normalized_role)
        params.append(max(1, min(32, int(limit))))
        with self._lock:
            rows = self._connection.execute(
                f"""
                SELECT c.claim_id, c.predicate, c.object_text, c.confidence,
                       c.world_from, c.source_memory_id, c.subject_entity_id,
                       COALESCE(visibility_memory.scope_role_id, '') AS source_scope,
                       s.name AS subject_name, s.kind AS subject_kind,
                       o.name AS object_name
                FROM claims AS c
                JOIN entities AS s ON s.entity_id = c.subject_entity_id
                LEFT JOIN entities AS o ON o.entity_id = c.object_entity_id
                LEFT JOIN memory_entries AS visibility_memory
                  ON visibility_memory.save_id = c.save_id
                 AND visibility_memory.memory_id = c.source_memory_id
                WHERE c.save_id = ? AND c.subject_entity_id IN ({placeholders})
                  AND c.world_to IS NULL
                  {source_visibility}
                ORDER BY c.confidence DESC, c.updated_at DESC
                LIMIT ?
                """,
                params,
            ).fetchall()
        return self._prefer_local_claims(rows, normalized_role)

    @staticmethod
    def _prefer_local_claims(
        rows: list[sqlite3.Row], role_id: str
    ) -> list[dict[str, Any]]:
        """同一 (主语, 谓词) 在同一读者的视角里只留一条当前主张。

        主张修订现在按来源 scope 隔离,不同 scope 的信念会并存 —— 这本身是对的
        (小玲的信念和小奈的信念是两回事)。但对某一个读者来说,视角里同时出现
        「喜欢工夫茶」和「喜欢手冲咖啡」两条"当前事实",prompt 就自相矛盾了。
        读者自己的主张优先于共享,其余仍按置信度与更新时间排序。
        """
        if not role_id or role_id == "*":
            return [HeartloomStore._claim_row(row) for row in rows]
        picked: dict[tuple[str, str], sqlite3.Row] = {}
        order: list[tuple[str, str]] = []
        for row in rows:
            key = (str(row["subject_entity_id"]), str(row["predicate"]))
            existing = picked.get(key)
            if existing is None:
                picked[key] = row
                order.append(key)
                continue
            if str(existing["source_scope"]) == role_id:
                continue
            if str(row["source_scope"]) == role_id:
                picked[key] = row
        return [HeartloomStore._claim_row(picked[key]) for key in order]

    @staticmethod
    def _claim_row(row: sqlite3.Row) -> dict[str, Any]:
        return {
            "claim_id": str(row["claim_id"]),
            "subject": str(row["subject_name"]),
            "subject_kind": str(row["subject_kind"]),
            "predicate": str(row["predicate"]),
            "object": str(row["object_name"] or row["object_text"] or ""),
            "confidence": float(row["confidence"]),
            "world_from": float(row["world_from"]),
            "source_memory_id": str(row["source_memory_id"] or ""),
        }

    def entities_for_context(
        self,
        *,
        save_id: str,
        query: str,
        memory_ids: list[str],
        role_id: str = "",
    ) -> list[str]:
        """查询子串命中 + 召回记忆挂靠的可见实体 id 并集(ADR-009 D4)。"""
        matched: list[str] = []
        compact_query = re.sub(r"\s+", "", _normalize_text(query))
        normalized_role = str(role_id).strip()
        entity_visibility = ""
        entity_params: list[Any] = [save_id]
        if normalized_role == "*":
            entity_visibility = """
                AND EXISTS (
                    SELECT 1
                    FROM claims AS visibility_claim
                    JOIN memory_entries AS visibility_memory
                      ON visibility_memory.memory_id = visibility_claim.source_memory_id
                     AND visibility_memory.save_id = visibility_claim.save_id
                    WHERE visibility_claim.save_id = entities.save_id
                      AND (
                          visibility_claim.subject_entity_id = entities.entity_id
                          OR visibility_claim.object_entity_id = entities.entity_id
                      )
                      AND visibility_memory.lifecycle = 'active'
                      AND visibility_memory.enabled = 1
                      AND visibility_memory.scope_role_id = '*'
                )
            """
        elif normalized_role:
            entity_visibility = """
                AND EXISTS (
                    SELECT 1
                    FROM claims AS visibility_claim
                    JOIN memory_entries AS visibility_memory
                      ON visibility_memory.memory_id = visibility_claim.source_memory_id
                     AND visibility_memory.save_id = visibility_claim.save_id
                    WHERE visibility_claim.save_id = entities.save_id
                      AND (
                          visibility_claim.subject_entity_id = entities.entity_id
                          OR visibility_claim.object_entity_id = entities.entity_id
                      )
                      AND visibility_memory.lifecycle = 'active'
                      AND visibility_memory.enabled = 1
                      AND (visibility_memory.scope_role_id = ? OR visibility_memory.scope_role_id = '*')
                )
            """
            entity_params.append(normalized_role)
        with self._lock:
            rows = self._connection.execute(
                f"""
                SELECT entity_id, name_norm, aliases_json FROM entities
                WHERE save_id = ? {entity_visibility}
                LIMIT 500
                """,
                entity_params,
            ).fetchall()
        for row in rows:
            names = [str(row["name_norm"])]
            try:
                names.extend(
                    self._entity_norm(item) for item in json.loads(row["aliases_json"])
                )
            except (TypeError, ValueError):
                pass
            if any(name and name in compact_query for name in names):
                matched.append(str(row["entity_id"]))
        source_ids = [str(item) for item in dict.fromkeys(memory_ids) if item][:24]
        if source_ids:
            placeholders = ",".join("?" * len(source_ids))
            source_visibility = ""
            first_source_params: list[Any] = [save_id, *source_ids]
            second_source_params: list[Any] = [save_id, *source_ids]
            if normalized_role == "*":
                source_visibility = """
                    AND EXISTS (
                        SELECT 1 FROM memory_entries AS source_memory
                        WHERE source_memory.memory_id = claims.source_memory_id
                          AND source_memory.save_id = claims.save_id
                          AND source_memory.lifecycle = 'active'
                          AND source_memory.enabled = 1
                          AND source_memory.scope_role_id = '*'
                    )
                """
            elif normalized_role:
                source_visibility = """
                    AND EXISTS (
                        SELECT 1 FROM memory_entries AS source_memory
                        WHERE source_memory.memory_id = claims.source_memory_id
                          AND source_memory.save_id = claims.save_id
                          AND source_memory.lifecycle = 'active'
                          AND source_memory.enabled = 1
                          AND (source_memory.scope_role_id = ? OR source_memory.scope_role_id = '*')
                    )
                """
                first_source_params.append(normalized_role)
                second_source_params.append(normalized_role)
            source_params = first_source_params + second_source_params
            with self._lock:
                linked = self._connection.execute(
                    f"""
                    SELECT DISTINCT subject_entity_id AS eid FROM claims
                    WHERE save_id = ? AND source_memory_id IN ({placeholders})
                    {source_visibility}
                    UNION
                    SELECT DISTINCT object_entity_id AS eid FROM claims
                    WHERE save_id = ? AND object_entity_id IS NOT NULL
                      AND source_memory_id IN ({placeholders})
                    {source_visibility}
                    """,
                    source_params,
                ).fetchall()
            matched.extend(str(row["eid"]) for row in linked)
        return list(dict.fromkeys(matched))[:32]

    @staticmethod
    def _life_event_row(row: sqlite3.Row) -> dict[str, Any]:
        return {
            "event_id": str(row["event_id"]),
            "save_id": str(row["save_id"]),
            "role_id": str(row["role_id"]),
            "target_role": str(row["target_role"]) if "target_role" in row.keys() else "",
            "action": str(row["action"]),
            "description": str(row["description"]),
            "occurred_at_unix": int(row["occurred_at_unix"]),
            # ADR-016:节拍条件的 life_event 窗口按世界日判定,时间线展示也要它
            "world_occurred_at": float(row["world_occurred_at"]),
            "stat_changes": _json_object(row["stat_changes_json"]),
            "created_at": int(row["created_at"]),
        }

    # ===== ADR-016:故事脊椎运行时状态 =====

    def get_plot_state(self, save_id: str, plot_id: str) -> dict[str, Any] | None:
        with self._lock:
            row = self._connection.execute(
                "SELECT * FROM plot_state WHERE save_id = ? AND plot_id = ?",
                (save_id, plot_id),
            ).fetchone()
        if row is None:
            return None
        return {
            "save_id": str(row["save_id"]),
            "plot_id": str(row["plot_id"]),
            "spine": _json_list(row["spine_json"]),
            "current_beat_id": str(row["current_beat_id"]),
            "entered_world_day": float(row["entered_world_day"]),
            "started_world_day": float(row["started_world_day"]),
            "history": _json_object_list(row["history_json"]),
            "updated_at": int(row["updated_at"]),
        }

    def save_plot_state(
        self,
        *,
        save_id: str,
        plot_id: str,
        spine: list[str],
        current_beat_id: str,
        entered_world_day: float,
        started_world_day: float,
        history: list[dict[str, Any]],
    ) -> None:
        """整行 upsert:状态机由 beats.py 纯函数推进,这里只负责落盘。"""
        now = int(time.time())
        with self._lock, self._connection:
            self._connection.execute(
                """
                INSERT INTO plot_state (
                    save_id, plot_id, spine_json, current_beat_id,
                    entered_world_day, started_world_day, history_json, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(save_id, plot_id) DO UPDATE SET
                    spine_json = excluded.spine_json,
                    current_beat_id = excluded.current_beat_id,
                    entered_world_day = excluded.entered_world_day,
                    started_world_day = excluded.started_world_day,
                    history_json = excluded.history_json,
                    updated_at = excluded.updated_at
                """,
                (
                    save_id,
                    plot_id,
                    _json([str(item) for item in spine]),
                    str(current_beat_id),
                    max(0.0, float(entered_world_day)),
                    max(0.0, float(started_world_day)),
                    _json(history),
                    now,
                ),
            )

    def list_plot_states(self, save_id: str) -> list[dict[str, Any]]:
        with self._lock:
            rows = self._connection.execute(
                "SELECT * FROM plot_state WHERE save_id = ? ORDER BY started_world_day",
                (save_id,),
            ).fetchall()
        return [
            {
                "save_id": str(row["save_id"]),
                "plot_id": str(row["plot_id"]),
                "spine": _json_list(row["spine_json"]),
                "current_beat_id": str(row["current_beat_id"]),
                "entered_world_day": float(row["entered_world_day"]),
                "started_world_day": float(row["started_world_day"]),
                "history": _json_object_list(row["history_json"]),
                "updated_at": int(row["updated_at"]),
            }
            for row in rows
        ]

    def life_save_ids(self) -> list[str]:
        """有过生命状态同步的存档(节拍调度只看这些;新存档等首次 sync)。"""
        with self._lock:
            rows = self._connection.execute(
                "SELECT save_id FROM life_state ORDER BY save_id"
            ).fetchall()
        return [str(row["save_id"]) for row in rows]

    def beat_memory_terms(self, save_id: str, role_id: str) -> set[str]:
        """某角色可见的 beat:* 触发词(含共享 scope),供 memory_term 条件判定。

        与求值器共用 BEAT_TERM_PREFIX 口径:条件只认这个前缀,避免全量
        trigger_terms 进内存。
        """
        if role_id not in self.role_ids:
            return set()
        with self._lock:
            rows = self._connection.execute(
                """
                SELECT DISTINCT mt.term FROM memory_terms mt
                JOIN memory_entries me ON me.memory_id = mt.memory_id
                WHERE me.save_id = ? AND me.enabled = 1
                  AND me.scope_role_id IN (?, ?)
                  AND mt.term LIKE ?
                """,
                (save_id, role_id, SHARED_SCOPE, f"{BEAT_TERM_PREFIX}%"),
            ).fetchall()
        return {str(row["term"]) for row in rows}

    def record_director_entry(
        self,
        *,
        save_id: str,
        entry_id: str,
        plot_id: str,
        beat_id: str,
        action: str,
        observation: str,
        payload: dict[str, Any] | None = None,
        world_day: float = 0.0,
    ) -> None:
        """导演注入账本(ADR-016 修订1):幂等 by entry_id,审计与回滚的依据。"""
        now = int(time.time())
        with self._lock, self._connection:
            self._connection.execute(
                """
                INSERT INTO director_ledger (
                    entry_id, save_id, plot_id, beat_id, action,
                    observation, payload_json, world_day, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(entry_id) DO NOTHING
                """,
                (
                    str(entry_id),
                    save_id,
                    plot_id,
                    str(beat_id),
                    str(action),
                    _clean_text(observation, 2000),
                    _json(payload or {}),
                    max(0.0, float(world_day)),
                    now,
                ),
            )

    def list_director_ledger(self, save_id: str, limit: int = 100) -> list[dict[str, Any]]:
        with self._lock:
            rows = self._connection.execute(
                """
                SELECT * FROM director_ledger WHERE save_id = ?
                ORDER BY created_at DESC, rowid DESC LIMIT ?
                """,
                (save_id, max(1, min(500, int(limit)))),
            ).fetchall()
        return [
            {
                "entry_id": str(row["entry_id"]),
                "save_id": str(row["save_id"]),
                "plot_id": str(row["plot_id"]),
                "beat_id": str(row["beat_id"]),
                "action": str(row["action"]),
                "observation": str(row["observation"]),
                "payload": _json_object(row["payload_json"]),
                "world_day": float(row["world_day"]),
                "created_at": int(row["created_at"]),
            }
            for row in rows
        ]


    def life_status(self, save_id: str = "") -> dict[str, Any]:
        params: list[Any] = []
        state_where = ""
        outbox_where = " WHERE acked_at = 0"
        if save_id:
            state_where = " WHERE save_id = ?"
            outbox_where += " AND save_id = ?"
            params.append(save_id)
        with self._lock:
            state_rows = self._connection.execute(
                f"SELECT * FROM life_state{state_where} ORDER BY updated_at DESC",
                params,
            ).fetchall()
            pending = int(
                self._connection.execute(
                    f"SELECT COUNT(*) FROM life_outbox{outbox_where}", params
                ).fetchone()[0]
            )
        return {
            "state_count": len(state_rows),
            "pending_deliveries": pending,
            "states": [self._life_state_row(row) for row in state_rows[:16]],
        }

    def set_organizer_status(
        self,
        *,
        state: str,
        save_id: str,
        role_id: str,
        message: str,
        organized_count: int = 0,
        input_tokens: int = 0,
        output_tokens: int = 0,
        cached_tokens: int = 0,
    ) -> None:
        if state not in {"queued", "processing", "success", "skipped", "error"}:
            raise MemoryStoreError("organizer state is invalid")
        now = int(time.time())
        with self._lock, self._connection:
            self._set_meta("organizer_state", state)
            self._set_meta("organizer_save", save_id)
            self._set_meta("organizer_role", role_id if role_id in self.role_ids else "")
            self._set_meta("organizer_message", _clean_text(message, 300))
            self._set_meta("organizer_count", str(max(0, organized_count)))
            self._set_meta("organizer_input_tokens", str(max(0, input_tokens)))
            self._set_meta("organizer_output_tokens", str(max(0, output_tokens)))
            self._set_meta("organizer_cached_tokens", str(max(0, cached_tokens)))
            self._set_meta("organizer_updated_at", str(now))

    def status(self, save_id: str = "", role_id: str = "") -> dict[str, Any]:
        clauses: list[str] = []
        params: list[Any] = []
        if save_id:
            clauses.append("save_id = ?")
            params.append(save_id)
        if role_id:
            clauses.append("scope_role_id IN (?, ?)")
            params.extend([SHARED_SCOPE, role_id])
        where = " WHERE " + " AND ".join(clauses) if clauses else ""
        with self._lock:
            memory_row = self._connection.execute(
                f"""
                SELECT COUNT(*) AS total,
                       SUM(CASE WHEN enabled = 1 THEN 1 ELSE 0 END) AS enabled,
                       SUM(CASE WHEN source = 'manual' THEN 1 ELSE 0 END) AS worldbook
                FROM memory_entries{where}
                """,
                params,
            ).fetchone()
            event_params = [save_id] if save_id else []
            event_where = " WHERE save_id = ?" if save_id else ""
            event_count = int(
                self._connection.execute(
                    f"SELECT COUNT(*) FROM conversation_events{event_where}", event_params
                ).fetchone()[0]
            )
            meta = {
                row["key"]: row["value"]
                for row in self._connection.execute(
                    """
                    SELECT key, value FROM heartloom_meta
                    WHERE key LIKE 'last_%' OR key LIKE 'organizer_%'
                    """
                ).fetchall()
            }
        last_recall_count = _safe_int(meta.get("last_recall_count", 0))
        last_recall_at = _safe_int(meta.get("last_recall_at", 0))
        recall_matches_scope = (
            (not save_id or meta.get("last_recall_save", "") == save_id)
            and (not role_id or meta.get("last_recall_role", "") == role_id)
        )
        recent_recall = (
            recall_matches_scope
            and last_recall_at > 0
            and int(time.time()) - last_recall_at <= 30
        )
        organizer_matches_scope = (
            (not save_id or meta.get("organizer_save", "") == save_id)
            and (not role_id or meta.get("organizer_role", "") == role_id)
        )
        organizer_state = meta.get("organizer_state", "")
        organizer_at = _safe_int(meta.get("organizer_updated_at", 0))
        organizer_recent = (
            organizer_matches_scope
            and organizer_state in {"queued", "processing", "success", "skipped", "error"}
            and organizer_at > 0
            and int(time.time()) - organizer_at <= 60
        )
        if organizer_recent:
            current_state = organizer_state
            current_message = meta.get("organizer_message", "")
            status_role = meta.get("organizer_role", "")
        elif recent_recall and last_recall_count > 0:
            current_state = "success"
            current_message = f"刚刚为角色唤起 {last_recall_count} 条记忆"
            status_role = meta.get("last_recall_role", "")
        else:
            current_state = "ready"
            current_message = f"{HEARTLOOM_DISPLAY_NAME}已就绪，共 {int(memory_row['total'] or 0)} 条记忆"
            status_role = ""
        total = int(memory_row["total"] or 0)
        enabled = int(memory_row["enabled"] or 0)
        return {
            "state": current_state,
            "message": current_message,
            "backend": "heartloom",
            "name": HEARTLOOM_NAME,
            "display_name": HEARTLOOM_DISPLAY_NAME,
            "memory_count": total,
            "enabled_count": enabled,
            "worldbook_count": int(memory_row["worldbook"] or 0),
            "event_count": event_count,
            "last_recall_count": last_recall_count,
            "last_recall_at": last_recall_at,
            "organizer_count": _safe_int(meta.get("organizer_count", 0)),
            "organizer_updated_at": organizer_at,
            "organizer_usage": {
                "input_tokens": _safe_int(meta.get("organizer_input_tokens", 0)),
                "output_tokens": _safe_int(meta.get("organizer_output_tokens", 0)),
                "cached_tokens": _safe_int(meta.get("organizer_cached_tokens", 0)),
            },
            "role_id": status_role,
            "save_id": save_id,
            "schema_version": SCHEMA_VERSION,
            "database_bytes": _database_size(self.path),
        }

    def _memory_row(self, row: sqlite3.Row, score: float | None = None) -> dict[str, Any]:
        result = {
            "memory_id": row["memory_id"],
            "save_id": row["save_id"],
            "scope_role_id": row["scope_role_id"],
            "kind": row["kind"],
            "title": row["title"],
            "content": row["content"],
            "trigger_terms": _json_list(row["trigger_terms_json"]),
            "always_active": bool(row["always_active"]),
            "priority": int(row["priority"]),
            "importance": float(row["importance"]),
            "confidence": float(row["confidence"]),
            "valence": float(row["valence"]),
            "half_life_days": float(row["half_life_days"]),
            "influence": _json_object(row["influence_json"]),
            "source": row["source"],
            "source_event_id": row["source_event_id"],
            # ADR-005/二手传闻:可见性标记(定向 SELECT 可能不含该列,防御式读取)
            "is_second_hand": (
                bool(row["is_second_hand"])
                if "is_second_hand" in row.keys()
                else False
            ),
            "created_at": int(row["created_at"]),
            "updated_at": int(row["updated_at"]),
            "last_recalled_at": int(row["last_recalled_at"]),
            "recall_count": int(row["recall_count"]),
            "enabled": bool(row["enabled"]),
        }
        if score is not None:
            result["recall_score"] = round(max(0.0, score), 4)
        return result

    @staticmethod
    def _life_state_row(row: sqlite3.Row) -> dict[str, Any]:
        return {
            "save_id": str(row["save_id"]),
            "selected_role_id": str(row["selected_role_id"]),
            "snapshot": _json_object(row["snapshot_json"]),
            "last_user_activity_at": int(row["last_user_activity_at"]),
            "last_sync_at": int(row["last_sync_at"]),
            "next_event_at": int(row["next_event_at"]),
            "last_event_at": int(row["last_event_at"]),
            "last_role_id": str(row["last_role_id"]),
            "consecutive_failures": int(row["consecutive_failures"]),
            "updated_at": int(row["updated_at"]),
        }

    @staticmethod
    def _life_outbox_row(row: sqlite3.Row) -> dict[str, Any]:
        return {
            "delivery_id": str(row["delivery_id"]),
            "save_id": str(row["save_id"]),
            "role_id": str(row["role_id"]),
            "kind": str(row["kind"]),
            "payload": _json_object(row["payload_json"]),
            "created_at": int(row["created_at"]),
            "available_at": int(row["available_at"]),
            "acked_at": int(row["acked_at"]),
        }

    def _set_meta(self, key: str, value: str) -> None:
        self._connection.execute(
            """
            INSERT INTO heartloom_meta(key, value) VALUES (?, ?)
            ON CONFLICT(key) DO UPDATE SET value = excluded.value
            """,
            (key, value),
        )


def _normalize_text(value: Any) -> str:
    return unicodedata.normalize("NFKC", str(value)).lower().replace("\x00", " ").strip()


def _clean_text(value: Any, limit: int) -> str:
    return _normalize_text(value)[:limit] if not isinstance(value, str) else unicodedata.normalize(
        "NFKC", value
    ).replace("\x00", " ").strip()[:limit]


def _bounded_mood_component(value: Any) -> float:
    """ADR-012:organizer mood_delta 单维分量,清洗并 clamp ±MOOD_DELTA_LIMIT。"""
    try:
        parsed = float(value)
    except (TypeError, ValueError):
        return 0.0
    if not math.isfinite(parsed):
        return 0.0
    return max(-MOOD_DELTA_LIMIT, min(MOOD_DELTA_LIMIT, parsed))


def _graph_term_is_useful(value: str) -> bool:
    term = _normalize_text(value)
    return len(term) >= 2 and term not in _GRAPH_STOP_TERMS and not term.isdigit()


def _graph_source_family(value: str) -> str:
    source = _clean_text(value, 192)
    if not source:
        return ""
    source = re.sub(r":\d+:(?:ling|nai)(?::\d+)?$", "", source)
    source = re.sub(r":\d+$", "", source)
    return source


def _graph_preview(value: str, limit: int) -> str:
    compact = " ".join(str(value).split())
    return compact[:limit] + ("…" if len(compact) > limit else "")


def _extract_terms(value: Any) -> dict[str, float]:
    text = _normalize_text(value)
    terms: dict[str, float] = {}
    for match in ASCII_TERM_PATTERN.findall(text):
        terms[match] = max(terms.get(match, 0.0), 1.0)
    for sequence in HAN_SEQUENCE_PATTERN.findall(text):
        bounded = sequence[:80]
        if 2 <= len(bounded) <= 8 and bounded not in _STOP_TERMS:
            terms[bounded] = max(terms.get(bounded, 0.0), 1.4)
        for size, weight in ((2, 1.0), (3, 1.2), (4, 1.35)):
            for index in range(max(0, len(bounded) - size + 1)):
                term = bounded[index : index + size]
                if term not in _STOP_TERMS:
                    terms[term] = max(terms.get(term, 0.0), weight)
                if len(terms) >= 128:
                    return terms
    return terms


def _clean_terms(raw: Any, content: str) -> list[str]:
    values = raw if isinstance(raw, list) else []
    result: list[str] = []
    for value in values[:64]:
        term = _normalize_text(value)[:80]
        if len(term) >= 2 and term not in result:
            result.append(term)
    if not result:
        ranked = sorted(_extract_terms(content).items(), key=lambda item: item[1], reverse=True)
        result = [term for term, _ in ranked[:24]]
    return result


def _clean_influence(raw: Any, allow_directives: bool) -> dict[str, Any]:
    if not isinstance(raw, dict):
        return {}
    result: dict[str, Any] = {}
    if allow_directives:
        dialogue = _clean_text(raw.get("dialogue", ""), 1_000)
        behavior_hint = _clean_text(raw.get("behavior_hint", ""), 600)
        if dialogue:
            result["dialogue"] = dialogue
        if behavior_hint:
            result["behavior_hint"] = behavior_hint
    tags: list[str] = []
    raw_tags = raw.get("behavior_tags", [])
    if isinstance(raw_tags, list):
        for item in raw_tags[:16]:
            tag = _normalize_text(item)
            if TAG_PATTERN.fullmatch(tag) and tag not in tags:
                tags.append(tag)
    if tags:
        result["behavior_tags"] = tags
    return result


def _classify_memory(text: str) -> str:
    normalized = _normalize_text(text)
    categories = (
        ("identity", ("我叫", "我是", "我的名字", "生日", "住在")),
        ("relationship", ("老婆", "爱你", "喜欢你", "关系", "朋友", "家人")),
        ("preference", ("我喜欢", "我讨厌", "最喜欢", "不喜欢", "想吃", "偏好")),
        ("routine", ("每天", "每晚", "每周", "早上", "晚上", "习惯", "通常")),
        ("semantic", ("记住", "别忘", "要知道", "事实", "永远")),
    )
    for kind, markers in categories:
        if any(marker in normalized for marker in markers):
            return kind
    return "episodic"


def _estimate_importance(text: str) -> float:
    normalized = _normalize_text(text)
    score = 0.42
    if len(normalized) >= 80:
        score += 0.08
    if any(
        marker in normalized
        for marker in (
            "记住",
            "别忘",
            "永远",
            "答应",
            "约定",
            "生日",
            "我叫",
            "我是",
            "喜欢",
            "讨厌",
            "老婆",
            "重要",
        )
    ):
        score += 0.28
    if any(marker in normalized for marker in ("爱你", "想你", "对不起", "谢谢你")):
        score += 0.12
    return round(min(1.0, score), 3)


def _automatic_half_life(kind: str) -> float:
    return {
        "identity": 0.0,
        "relationship": 720.0,
        "preference": 365.0,
        "routine": 365.0,
        "semantic": 720.0,
    }.get(kind, 120.0)


def _automatic_title(kind: str) -> str:
    return {
        "identity": "关于主人的身份",
        "relationship": "彼此的关系",
        "preference": "主人的偏好",
        "routine": "主人的日常习惯",
        "semantic": "需要记住的事情",
    }.get(kind, "与主人的一段经历")


def _safe_source_id(value: str, fallback_text: str) -> str:
    normalized = _clean_text(value, 192)
    if SOURCE_ID_PATTERN.fullmatch(normalized):
        return normalized
    digest = hashlib.sha256(fallback_text.encode("utf-8")).hexdigest()[:24]
    return f"event-{digest}"


def _deterministic_memory_id(save_id: str, source: str, source_event_id: str, scope: str) -> str:
    digest = hashlib.sha256(
        f"{save_id}\x1f{source}\x1f{source_event_id}\x1f{scope}".encode("utf-8")
    ).hexdigest()
    return f"hm_{digest[:40]}"


def _bounded_int(value: Any, minimum: int, maximum: int, field: str) -> int:
    try:
        parsed = int(value)
    except (TypeError, ValueError) as exc:
        raise MemoryStoreError(f"{field} must be an integer") from exc
    if not minimum <= parsed <= maximum:
        raise MemoryStoreError(f"{field} is out of range")
    return parsed


def _bounded_float(value: Any, minimum: float, maximum: float, field: str) -> float:
    try:
        parsed = float(value)
    except (TypeError, ValueError) as exc:
        raise MemoryStoreError(f"{field} must be numeric") from exc
    if not math.isfinite(parsed) or not minimum <= parsed <= maximum:
        raise MemoryStoreError(f"{field} is out of range")
    return parsed


def _json(value: Any) -> str:
    return json.dumps(value, ensure_ascii=False, separators=(",", ":"))


def _json_list(value: Any) -> list[str]:
    try:
        parsed = json.loads(str(value))
    except (TypeError, ValueError, json.JSONDecodeError):
        return []
    return [str(item) for item in parsed] if isinstance(parsed, list) else []


def _json_object(value: Any) -> dict[str, Any]:
    try:
        parsed = json.loads(str(value))
    except (TypeError, ValueError, json.JSONDecodeError):
        return {}
    return parsed if isinstance(parsed, dict) else {}


def _json_object_list(value: Any) -> list[dict[str, Any]]:
    try:
        parsed = json.loads(str(value))
    except (TypeError, ValueError, json.JSONDecodeError):
        return []
    return [item for item in parsed if isinstance(item, dict)] if isinstance(parsed, list) else []


def _safe_int(value: Any) -> int:
    try:
        return int(value)
    except (TypeError, ValueError):
        return 0


def _database_size(path: str) -> int:
    if path == ":memory:":
        return 0
    try:
        return Path(path).stat().st_size
    except OSError:
        return 0
