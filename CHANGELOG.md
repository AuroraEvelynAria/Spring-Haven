# 变更日志 / Changelog

本项目处于 **Alpha(预发布)** 阶段。`companion-core` 当前版本为 `0.1.0`
(见 `companion-core/pyproject.toml`)。**2026-10-05 起以 git tag 标记版本**:
首个发布 tag `v0.6.0`(= `76a9f31`,与游戏主菜单版本号一致,内容为记忆隔离
P0/P1 + dashboard 正线 + 验收期三处 UI 修复,已通过 258 测试与实机验收)。
此前的条目按开发时间倒序整理自提交历史;另有一组 `backup/<日期时间>/*`
快照 tag 用于灾难恢复(2026-10-05 起随发布推送至 GitHub)。

格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)。

---

## [未发布] / Unreleased

### 双人小家与窗边工坊

- 在绘本主菜单直接进入双人小家，或到室内工坊布置窗边的房间。可在俯视与第一人称之间切换，展开原有的实时窗景。
- 小玲和小奈会在四个房间里各自生活，轮流准备早餐，给缺席的你留一份。昨天的小事会影响今天的作息、对白与桌上的物件。
- 按 K 回看她们的故事，按 J 回看自己的经历，按 B 体验早餐，按 Y 拿留饭。手记按旅程保存，支持原有格式。
- 设置页按目录分栏，增加八种早餐音效的试听和独立音量。详见[操作和诊断说明](INDOOR_ROOM_MVP_HANDOFF.md)。

### 许可

- 第一方软件从 MIT 迁移至 [AGPL-3.0-or-later](LICENSE)，包含 Godot 客户端、Companion Core 与心织记忆。历史 MIT 授权不受影响；独立素材和第三方材料不随代码换证。见[迁移说明](LICENSE-CHANGE.md)与[贡献规则](CONTRIBUTING.md)。

### 新增

- **UITuner 游戏内 UI 调谐器(2026-11-29)** —— 任意界面按 F12 召唤右侧停靠浮层:Control 树
  浏览 + 白名单属性编辑(显隐/透明/最小尺寸/尺寸策略/字号/文字色/tooltip/锚点偏移+拖拽),
  改动即时生效,保存进 `user://SpringHaven/ui_overrides.json`(原子写+.bak 兜底)后随启动
  自动套用;`@` 匿名节点不可调、失效路径一键清理、导出/导入支持;设置→高级→可靠性子页
  可开关(`tuner_enabled`)。`UiTunerCheck` 15 条断言;取证工具统一 `suppress` 隔离。

- **主菜单 v2「回家的门厅」(2026-11-27~29)** —— 左「家的窗」窗卡(GrayboxRoom 暖光静景+
  圆角收边,headless 降级纸卡)+右分组列(主按钮带旅程名/旅程/她们的世界/设置 hairline 分隔);
  动效减法:悬停零几何(底色描边提亮)、待机脉动退役、只留按压果冻——「抽动」双 tween 抢写
  根因移除,`MenuTwitchProbe` 探针实测零跳变;图标全退场改纯文字按钮;微字对比度双主题
  全值化(深色 9.9:1);副标题更新为「絮语 · 陪伴 · 三个人的家」。

- **三 AI 同场:汐汐入场,互感泛化为三对(ADR-017 第二阶段,2026-11-27)** —— 汐汐作为
  第三个 `LingAgent3D` 实例站进 3D 探索场景(深海蓝 visual_tint、电视柜南侧空地出生点),
  互感循环把当前有效本体两两配对(0.3s 一轮、3 对),四目相对的本地台词/上升沿/24s
  冷却按对独立,旁白点名双方;感知层 `AgentPresence3D` 零改动(注册即互见),
  `MutualPerceptionCheck` 36→50 条断言;`SceneActionContract` 仍 ling-only,汐汐与小奈
  同规——在场、不发号施令。

- **视觉通道(ADR-017 修订 1,2026-11-18)** —— 两人四目相对的瞬间,各自主观视角抓一帧
  (眼高 1.45 m / FOV 55° / 320×200)走已有的 `/vision/analyze`(`vision` 独立 provider 档案),
  返回的一句话进 `recent_visual_note` 与聊天日志;视觉后端未配置或 headless 时静默跳过,
  没有视觉模型的用户行为不变。把图像直传 chat 请求仍未做(对话链路无图片入口)。

- **双 AI 同场:小玲与小奈互相看见(ADR-017,2026-11-18)** —— 3D 探索场景新增
  **在场感知层** `AgentPresence3D`:与眼部射线 `PerceptionRay3D` 分工(射线答「正前方
  窄视野里有什么物件」,在场感知答「另一个人看不看得见、是不是也看着我、她在做什么」),
  协议仍是 `spring_heaven.perception.v1`,只输出距离 / 方位词 / 朝向词 / 动作词,
  零坐标、零向量、零截图;小奈作为第二个 `LingAgent3D` 实例入场(role_id=nai、
  display_name=小奈、冷色 visual_tint),`PerceptionRay3D.collision_mask` 由 1 改成 3
  之后她才看得见 collision_layer=2 的角色本体;控制器把 `other_agents` 与
  `mutual_gaze_with` 按 entity_id 并入感知快照(同场感知优先,保留射线独有的物件
  观察,同一实体不重复)。场景每 0.3s 判定互视,看见即转向对方(注视 1.2s、每 0.3s
  刷新),四目相对按上升沿触发本地台词(24s 冷却、三组轮换);`MutualPerceptionCheck`
  36 条断言(协议 / 角色绑定 / 面对面互视 / 单方面注视 / 墙体遮挡 / 距离上限 /
  未注册 / 自配对 / 禁止字段)已进 CI;实机 mutual_gaze=true(相距 1.7m,双方 facing
  均为 true)。`SceneActionContract` 与 `vision_available=false` 未改动,动作空间
  仍只属于小玲
- **Live2D 表现后端(Live2DRig 适配器)** —— 按 PresentationArchitecture 预留路径落地的
  第三个表现后端:与 PortraitRig2D 逐方法同调用面(角色/表情/思考/身体状态/说话/
  TTS 口型/文本关键词表情),零静态 gd_cubism 依赖(CI 与无插件机器照常编译),
  GameWorld 按「扩展+本地模型齐备」自动选择、缺失回退程序化立绘;渲染走
  SubViewport 纹理化(部件 z_index=renderOrder 不再穿透面板),全屏面板打开或
  3D 模式时 UPDATE_DISABLED+process 停机挂起;模型/扩展全部住 gitignored
  local_assets,公开仓库与发行包零资产(官方样例模型不可再分发);模型→角色
  映射外置 local_assets/live2d/model_map.json。独立子代理审计 pass 零阻断
- **心织星空化 v1(呼吸与光脉)** —— 图谱从静态关系图变为缓慢明灭的星野:
  记忆节点按身份散列相位 5.2s 一息呼吸,深浅画布双档(深色=水下星点微光;
  浅色白底=水彩晕染,颜色压深一档+峰值 alpha 0.10→0.26+节点微胀大——奶白
  特效在白底会整体隐身的实测教训);悬停/选中时暖金光脉沿连线从该节点流向
  邻居(浅色档用压深金外晕保对比),失效主张与幽灵节点自动避开,画布不可见
  时不推进时钟;特效分支实机验收通过后合入
- **公开文档对齐心织 v8–v10** —— README / PROJECT / ABOUT-ME（均中英）与
  HeartloomMemory.md 补全现状：实体-主张信念修订、混合检索 + 交叉编码器重排、
  双参数衰减与乘法唤醒奖励、夜/周/季巩固阶梯、二手传闻追踪、PAD 心境、
  记忆网络时间游标与实体星座；撤销「周键迁移未完成（issue #23）」的过时说明
- **rerank 短名单宽度 A/B 定案(维持 12)** —— 新工具
  `companion-core/tools/rerank_ab.py`:冻结评测快照上两臂独立副本、判定口径与
  recall_eval 一致的全量 A/B 驱动。实测:短名单 12 = 14/15(0.9333),20 = 13/15
  ——宽窗口修复 q006 但把 q001/q002 挤出 top-5(近重复簇内重排),结论维持 12;
  数据与定案记入 ADR-011 D5 修订注记
- **Godot 无头编译预检脚本** —— `tools/godot_headless_check.ps1`:
  `--headless --editor --quit` 以完整 autoload 上下文扫描全部 .gd(实测 120 个
  零编译错误),把「GDScript 盲改必错」教训固化为可重复的一键检查
- **UI v3 设计 token 落地** —— 预览稿官方色板接入主题表:`haru`(明昼·
  奶油木 #F6F1E7/#C96B2E)与 `haru_night`(夜话 #171521/#E8935C)两个新主题,
  设置面板即可切换;base_theme.tres 注明 token 真身位置
  (assets/themes/*.tres 为兜底壳,运行时主题由 ThemeManager 逐 token 重建)
- **二手传闻可见性(heard_from / is_second_hand)** —— 召回结果暴露
  `is_second_hand`;prompt 记忆块对传闻记忆打 `heard_secondhand` 标记
  (角色知道自己只是「听说」,不得当作亲历断言);🕸️ 画布给传闻节点加
  右上角细线菱形;实弹验证传播链:小玲高价值记忆→小奈 `heard_from_ling`
  (is_second_hand=1、spread 边、检索隔离——听者召得到、讲者不越权)
- **心境场景化表达(ADR-012 消费侧)** —— chat 响应新增 `mood` 字段(定性词 +
  三维浮点),客户端转为 `mood_updated` 信号:3D 小玲待机时以呼吸起伏
  (唤醒高→快、恹恹→深慢)与微前倾(愉悦低)表达 PAD,移动时平滑归零不干扰
  导航;GameWorld 舞台心境标签实时替换为定性词(无数据回落静态文案);
  离线单测锁定「响应携带 mood」契约,实弹采集每轮 mood 展示
- **实体星座图(ADR-015)** —— `/heartloom/graph?include_entities=1` 在图谱中
  追加实体节点(细环 + 中心点,按人物/器物/地点/事件/概念五色)与两类边:
  claim 边(实体↔实体,谓词标签悬停显示)与 claim_source 边(记忆→实体,
  缝合两张图);被顶替主张的 `world_to` 随载荷下发,时间游标越过即压暗 ——
  信念修订(「过去相信过」)首次可视化;缺省关闭时响应与旧版逐字段等价;
  实弹验证 14 实体/13 claim 边(含 3 条失效)/6 缝合边
- **艾宾浩斯正式化(ADR-014,schema v10)** —— `intrinsic` 正式定义为稳定度系数
  (有效半衰期 = half_life × intrinsic,1.0 = 标称);每次成功召回/复发改为
  **乘法稳定度增长**(×1.5,封顶 4.0);存量按倒数重映射,迁移瞬间逐条保持
  有效半衰期不变;`recall_pool` 输出新增 `recall_decay`(R(t) 可提取性),供
  记忆网络展示衰减曲线
- **夜织巩固蒸馏(ADR-013,零迁移)** —— 世界日关闭后把当天记忆织成主题级
  语义记忆(≤1 条/日、importance ≤0.65、禁止新增事实、失败不用模板兜底);
  周反思并入「本周淡忘」归档清扫(补 archived_sweep 审计边);每 90 世界日
  季织一条「这一季的我」(identity 常驻);已挂调度器,图谱节点绘制弦月 glyph
- **PAD 心境基线(ADR-012,schema v9)** —— `mood_baseline` 表:organizer 输出
  `mood_delta`(±0.3)经 EWMA(α=0.12)汇入,读取时按世界日向稳态锚点连续
  衰减(0.9^Δ世界天,离线推演同步自愈);只以定性词进 prompt(数字不出域),
  响应载荷带原始 PAD 供场景化表达;审计走 state_events
- **BGE 跨编码器重排(ADR-011)** —— 召回拆为无副作用候选池 + 定稿副作用,
  service 层对短名单前 12 条 rerank(0.55×rerank + 0.45×混合分);失败静默
  回落纯混合序,唤醒奖励只落最终入选集;`memory_rerank_enabled` 开关
- **语义救援扫描** —— 词法候选池过薄(<8)且带查询向量时,对池外带向量的
  记忆补余弦扫描(上限 200):修复「那天下雨发生了什么?」类改写提问在
  SQL 阶段被零词法交集滤空的问题(实弹两轮定位)
- **3D 探索阶段①:玩家交互进记忆** —— Exploration 模式新增按 E 交互系统:
  准星射线对准 Perceivable3D 物件(沙发/茶几/餐桌/绿植/玻璃杯)时提示可用动词,
  交互执行最小动词效果(浇水/喝水改水位)并把动作经 LifeSim 既有 `/life/sync`
  recent_events 通道写入 Heartloom(record_life_events → organizer → 记忆/主张);
  事件幂等粒度 = 角色+动词+自然分钟。感知动词从空壳变为可执行,3D 动作首次接入记忆
- **3D 探索 SLG 交互层** —— 按 E 打开**动作菜单**(鼠标点选,打开期间释放鼠标/
  停用移动,右键取消);**小玲 3D 本体可交互** —— 挂 Perceivable3D,走近 2.4m 或
  准星对准即可按 E 选「交谈(切聊天输入)/摸摸头/一起泡茶」,交互事件同通道进心织
- **心织图谱时间游标(ADR-010)** —— `/heartloom/graph` 接受 `as_of_world`(世界天):
  只渲染该时刻已存在的节点与已建立的边,边 payload 自带 `world_created_at`;
  响应新增 `world_now` / `world_range` 供滑杆取值;Godot 🕸️ 面板时间滑杆为
  **纯客户端调光** —— 始终加载全量图谱,拖动零请求零重排,游标后诞生的节点/
  边降为低亮度半透明幽灵,亮度按帧率无关插值平滑过渡,拨到"现在"全部点亮

### 修复

- **演示模式：两项生理指标从界面隐藏** —— 「内膜容受性」（fertility）与「服药后着床倾向」
  （implantation）不再出现在 dashboard 的身心状态里（原「健康」分区随之整体收起）。**仅挡显示**：
  模拟、数值、后市事件链路全部照旧运行，后端与存档不受影响。清单在
  `GameWorld.HIDDEN_STAT_KEYS`，恢复显示只需把 key 从列表删掉；UI 渲染诊断同步断言
  隐藏清单中的指标不得出现（清单从脚本常量读取，避免两处漂移）
- **五个全屏面板「隔离视图」不透明化(2026-10-06 用户定调)** —— 心织/设置/旅程
  档案/地编/生活回顾的半透明蒙纱(0.55~0.66)改为主题底色实心,主界面元素不再
  透出;蒙纱色随主题切换实时刷新;观测台诊断遮罩断言同步改为必须不透明,
  UI 渲染诊断固定 12 帧采样改 ≤180 帧有界等待(Live2D 首载拖慢帧时序曾误判)
- **记忆隔离 P0/P1 审计修复全部落地 main** —— 三处泄漏一次收口:
  ①自主消息污染:`autonomous` 判定前移到 `record_event` 之前,历史回放
  (`_sync_history`)不再在自主回合落脚手架 user 事件,写入路径与清理工具
  共用同一批指纹,杜绝「清完又种回去」;②实体图跨角色泄漏:claim 必须有
  该角色可见的 source memory(谓词级约束),organizer 实体锚定清单按角色
  过滤,实体可见性加 `as_of` 时间边界;③跨 scope 主张顶替(审计漏掉、
  复核实测发现的更严重漏洞):修订只在同一 scope 内发生,`current_claims`
  读者视角收敛(自己的信念优先于共享),共享事实不再被私有主张静默顶掉。
  回归基线 252 → 258 全绿(全程临时库)
- **dashboard 正线回归 + 心织图谱可读性演进** —— UI 从 scene-first 试验线
  还原回 dashboard(用户定调);图谱在其上继续演进:Obsidian 式有机布局
  (每节点 Top-K 常显边 + 度数十限)、默认视角常显节点标签(碰撞避让 +
  远景 LOD)、点开记忆后邻域高亮锚定 + 空白点击取消、悬停渐显灭 +
  图谱减密、详情卡突出记忆强度与遗忘曲线;pan/hover 残留状态清理;
  设置面板测试连接的禁用带原因,关闭对话框点名未保存区块
- **对外测试入口就绪** —— 新增 TESTER-GUIDE.zh-CN.md(clone→venv→游戏内
  填 key 三步上手)与「运行游戏.cmd」launcher(不进编辑器直接玩);
  clone 默认 `main` 即最新测试版,不再需要 switch 分支
- **评测夹具脱敏(公开仓库安全整改)** —— 旧 recall_eval_set.json 含真实
  存档衍生数据(真实记忆 ID + 真实游玩主题查询 + 存档规模注记),已连同
  全部 git 历史一并抹除(git filter-repo 重写 69 提交;随后把曾用作防回归
  哨兵的真实查询片段从历史中二次替换清除——仅 2 个提交哈希变动、工作树
  逐字节不变)——公开仓库不留给下载者任何真实存档痕迹。评测改为确定性
  合成语料:
  tools/build_synthetic_eval_store.py 生成工坊/家务类中性主题语料与配套
  夹具(CI 棘轮 = 合成语料 14/14 = 1.0,全平台可跑不依赖本地存档);
  真实存档回归锚移至本机 user_data/(recall_eval_set.real.json + 快照,
  gitignored),显式 --db --fixture 成对使用
- **传闻传播 importance 钳制** —— 传播 LLM 会照抄提示词样例里的 importance
  值(实弹 livetest2 实得 0.0),传闻记忆直接沉出听者召回。现按确定性回退的
  同款贬值规则钳制:下限 `max(0.4, 源importance−0.2)`、上限不超过源事件;
  提示词样例值 0.0→0.5 降低照抄诱因;单测锁定三种取值路径
- **瞬时 400 同候选重放 + tuzki 模型目录跟进** —— ①provider failover 对
  「inference request is invalid」伪装过载的 400,先在同一候选重放一次再换道
  (双轮实弹命中同一模式:主档 402 欠费 + 备档单次抖动 = 旧逻辑把一整轮
  对话打死,而同请求秒级重放即 200);新增两条单测锁定「重放成功不切换」
  ②tuzki 中转模型目录已无 `deepseek-flash` 别名(/models 实测),fallback
  按用户指定切换为 `glm-5.3-flash`;官方 `deepseek-flash` 通道仍在,等待充值
- **召回评测基线 7/15 → 11/15(冻结语料)** —— ①评测判定口径修正:从
  「任一角色 top-N 全覆盖」改为「按记忆归属」(每条期望记忆需在其所有者
  角色的 top-N;'*' 共享记忆任一角色即可)——旧口径对跨私有作用域的期望
  结构性不可满足(q008/q012/q015);②always_active 里程碑在零词法相关时
  整体让位排序(ADR-001 D1 二次修订),修复其以 0.44-0.47 无关分挤占
  top-5 槽位(q003)。剩余 4 例为离线词法通道固有差距,待在线 rerank 消化
- **衰减护盾方向反转(ADR-014)** —— 唤醒奖励自 v6 起把「越常回忆越慢忘」
  实现成了 `half_life / intrinsic`(越常回忆越快忘),与设计描述和对外对比
  表相反;修正为 `half_life × intrinsic` 并借 v10 迁移无偿还原存量
  (倒数重映射逐条保持有效半衰期,棘轮 0.4667 零漂移实证)
- **provider 失败分类** —— 402 欠费/429 限流/5xx/DeepSeek 过载伪装的 400
  允许 fallback 接管(实弹中官方 key 402 中断两次),401/403 配置错误保持
  原地暴露;claims 写入逐条隔离 + uuid 主键(修复同秒重放主键碰撞导致的
  整批 IntegrityError),降级日志携带异常消息与载荷
- **图谱画布重复函数** —— `MemoryGraphCanvas.gd` 的 `_ghost_target_for_node`/
  `_ghost_target_for_edge` 各残留一份旧二值版本(ENOSPC 重建遗留),GDScript
  直接解析失败并连锁 MemoryNetworkPanel 报错;删除残留,保留软边渐变实现
- **3D 角色比例尺** —— 方块占位角色是「宽体 Q 版」:玩家肩宽 1.16m/头 0.44m,
  站在 0.46m 餐椅旁像巨人。两个角色按真人比例重建(总高 1.70/1.67m,肩宽
  0.44/0.40,头 0.26/0.30,腿长 0.72/0.80),感知射线降至眼高,相机臂 2.7→2.4
  与 FOV 72→68 微调;行走动画节点名全部保留
- **爱心粒子越界** —— 生命状态变化 spawn 的 ♥/✦ 粒子原先以 `z_index=100`
  挂在世界根节点上,浮在记忆网络等一切遮罩面板之上;改挂到各状态条的
  fx_layer 内(局部坐标,z 归零),叠层交还树序
- **实体-主张层与信念修订(ADR-009,schema v8)** —— `entities` + `claims` 两张新表
  (纯新增零回填,pre-v8 强制备份);organizer 契约扩展 `entities[]`/`claims[]`;
  同 (subject, predicate) 宾语相同则强化、不同则顶替(旧主张 world_to=现在、
  superseded_by 回链,新旧来源记忆间补 conflict 审计边);召回后按查询命中与
  来源记忆挂靠水合当前事实,注入有界 `<heartloom_current_facts>` 块(markers 转义)
- **#23 world_time 收尾(schema v7)** —— digest 分桶/窗口、周反思周键与窗口、
  里程碑扫描范围全部切世界时间;旧档 `life_events` / `digest_state` 幂等映射回填,
  `pre-v7` 强制备份;周反思以「世界周桶内已有 weekly_insight 即跳过」防重复生成
- **召回评测基建** —— `tools/recall_eval.py` + `tests/test_recall_eval.py` 驱动
  `recall_eval_set.json`(此前评测集无任何 runner);冻结语料模式做可复现回归,
  `--no-freeze` 诊断活档老化;冻结基线已记为棘轮下限
- **检索质量修复(冻结基线 2/15 → 7/15)** —— ① always_active 里程碑保底分
  改为仅在词法相关时生效,不再无条件霸占每次召回头部;② 词法通道引入候选池
  局部 IDF,全库高频词贡献被压低;③ 移除触发词命中的平面 1.0 削平,策展词与
  普通 gram 一同经 IDF 归一排序(ADR-001 D1/D2 修订)
- **embedding 换模型自愈** —— `memories_without_embedding` 支持模型指纹匹配,
  换 embedding 模型后不匹配存量自动进入限速重嵌,语义通道不再静默失效
- **Heartloom 记忆系统** —— 带时间戳的召回、记忆网络可视化、离世整理(digest)与里程碑;
  检索走混合召回 + 生命周期管理,并开放 `/heartloom/graph` 查询接口
  (`12e1a4c`、`27395ff`、`15fe581`)
- **本地 RAG 知识库** —— 角色作用域文档、嵌入与重排支持(`e5089d9`)
- **世界时间单时钟** —— `journey_clock` 落地 + schema v6 迁移;记忆衰减 / recency / outbox TTL
  改为按世界天计算(`245600e`)
- **生理衰减引擎** —— 双参数内在衰减与冲突检测(`714a2f3`、`2afb36b`)
- **后端真相源开关** —— `state_truth_source`、逐角色 world-time 水位线、客户端增量上报
  (`5013221`、`6dc8921`)
- **3D 探索原型与双角色 Life Lab**
- **CI** —— GitHub Actions 运行后端测试(Windows,含依赖 DPAPI 的凭据持久化)
  (`16d3cf4`、`8b1fafc`)
- **架构决策记录(ADR)** —— `godot/docs/adr/` 下的 ADR-001(检索与记忆网络)、
  ADR-002(数值卫生)、ADR-003(真相源)、ADR-004(舞台架构),以及 ADR-005~008 设计草案
  (`8f31a9b`、`b53d000`、`5e8bb87`、`6574ed7`)
- **视觉动效** —— `UIBreath` 呼吸动效接入主菜单、花瓣飘落与按钮层级(`07afc38`、`779e39b`)

### 变更

- **GameWorld 舞台化重构** —— 去气泡化、立绘舞台、HUD 仪表化,背景 FX 独立为子层
  (`d00959f`、`5e8bb87`)
- **大文件拆分** —— `SettingsPanel` 六步拆分(4627 → 415 行),并抽出 `ChatPipeline`
  与设置区控制器(`9eb396e`)
- **命名统一** —— `project.godot` 应用名改为 `Spring Haven`;旧 `SPRING_HEAVEN_*`
  环境变量保留为兼容别名(`SPRING_HAVEN_*` 优先)
- **README** —— 头部换用 Spring Haven 横幅(`2a9dc48`、`c57115f`)

### 修复

- **对话复读** —— 记忆去重三层 + 提示词新鲜度策略(`3cb89cc`)
- **记忆链接调度器** —— 关键字参数被位置调用导致的 `TypeError`(`3d2ba5c`)
- **主菜单抖动** —— 呼吸动效改用 `modulate` 亮度而非缩放(`a4c5c71`)
- **缺失的属性动作** —— `LIFE_PERSONALITY_PROFILES` 补齐如厕 / 喝水 / 进食 / 休息(`218f3ed`)
- **reindex 部分失败** —— 跳过失败批次并保持一致文档状态(`fb10ef0`)
- **请求生命周期与 outbox 饥饿**(`8b1fafc`)
- **缺失的 `.uid`** —— 补齐 3 个,避免全新 clone 后工作区出现脏文件(`6574ed7`)

### 移除

- **NSFW 内容生成** —— 应用级永久策略,Godot 客户端与后端一并对齐(`c52f727`)
- **孤儿 `ChatCoreClient.gd.uid`** —— 其配套 `.gd` 在 git 全历史中从未存在,全库零引用(`422a3c5`)

---

## 说明

- 本文件不替代 issues 与 [`godot/docs/adr/`](godot/docs/adr/) 中的决策记录;
  架构决策以 ADR 为准,问题追踪以 issues 为准。
- 版本号策略与首个 tag 将在发布流程确定后补充。
