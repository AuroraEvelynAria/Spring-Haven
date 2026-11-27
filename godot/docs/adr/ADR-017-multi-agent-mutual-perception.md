# ADR-017: 双 AI 同场——让小玲与小奈在 3D 世界里互相看见

* 状态: **已落地**(第一阶段:视觉与感知;2026-11-18)
* 动机来源: 3D 探索场景长期只有小玲一个 AI 本体,小奈只活在 2D 对话里——「她俩住两个房间」的错觉

## 背景与问题

3D 探索场景(`ExplorationWorld.tscn`)只有 `LingAgent3D` 一个 AI 本体;小奈的全部存在都在 2D 对话里(GameWorld 的 `ROLE_DATA` 双角色按钮、`target_role_id`、`audience_roles = ["ling", "nai"]`)。切到探索模式,房间里就只剩一个人。这不是模型能力问题,而是三件具体的技术事实叠在一起:

1. **她的眼睛在结构上看不见任何人。** `PerceptionRay3D.collision_mask` 曾是 `1`,而角色本体的 `collision_layer` 是 `2` —— 眼部射线只与静态场景求交,任何角色本体都不在它的查询集合里;`scan()` 返回的 `observations` 里不可能出现第二个角色。
2. **场景动作空间只属于小玲。** `SceneActionContract.ACTOR_ROLE_ID` 是 `"ling"`,`actor_role_id` 不严格等于 `"ling"` 的上下文会被直接拒绝(见该文件第 63–64 / 92 行)。「再塞一个 AI 主体」不是这次的前提,也不该是。
3. **感知协议里没有「另一个人」这个形状。** `spring_heaven.perception.v1` 的 `observations` 只描述**物件**(`Perceivable3D` 的语义快照),没有「谁在看我、我是否正对着她、她现在在做什么」这类**相互关系**。

所以「双 AI 同场」真正的缺口是:**场景里缺一层「谁看得见谁」的事实**,而不是缺第二个模型。

## 方案对比

| | A. 2D 投影伪同场(对话里说「她在你旁边」) | B. **在场感知层 + 第二个本体**(推荐) | C. 截图 + 视觉模型 |
|---|---|---|---|
| 同场的物理基础 | 无(只是文案) | 两个真实 3D 本体、真实碰撞体、真实视线判定 | 有画面,但要模型自己解读 |
| 成本 | 零 | 一层节点 + 场景循环十余行 | 每帧/每次截图推理,离线不可用 |
| 与「无视觉」定位 | 不冲突 | 不冲突(只输出语义词) | **冲突**(等于给模型装眼睛) |
| 可测试性 | 只能断言文案 | 纯夹具断言(距离 / 朝向 / 遮挡 / 互视) | 断言依赖像素与模型输出,不可复现 |
| 风险 | 退化成旁白,玩家一眼看穿 | 需要协议纪律(禁止坐标 / 截图) | 违背数值卫生与离线驻留前提 |

**决策:B**。A 不可证伪;C 与「DeepSeek-V4-Flash 无视觉、`vision_available` 恒为 false」的协议声明正面冲突。

## 决策

### D1 新增「在场感知」层 `AgentPresence3D`,与 `PerceptionRay3D` 分工

两者输出**同一协议、同一 `observations` 形状**,只是回答不同的问题:

| | `PerceptionRay3D`(既有) | `AgentPresence3D`(新增) |
|---|---|---|
| 回答 | 我**正前方窄视野**里有什么物件 | **另一个人**在不在我看得见的地方、她是不是也看着我、她现在在做什么 |
| 几何 | 单条射线(可按 `transparent` 续探,最多 `max_hits` 次) | 观察者眼睛 ↔ 目标眼睛连线做遮挡判定 |
| 视野 | 正前方窄锥 | 全向 360°(方位词八分扇区,每扇区 45°) |
| 距离上限 | 8.0 m(默认) | 12.0 m(默认) |
| 关注对象 | `Perceivable3D`(沙发 / 茶几 / 角色…) | 注册过的 AI 本体(目前 = 小玲 / 小奈) |

接口:`register_agent` / `unregister_agent` / `has_agent` / `registered_roles` / `observe(observer_role_id, max_distance)` / `describe_pair(a, b)` / `sees(a, b)` / `mutual_gaze(a, b)`。

`observe()` 返回 `{protocol, role_id, observed_at_unix, observations[], mutual_gaze_with[]}`(观察按距离升序);每条观察含 `entity_id` / `kind="agent"` / `name` / `description` / `distance_m`(0.1 m 量化)/ `bearing` / `facing` / `activity` / `in_sight` / `mutual_gaze`。

### D2 协议不变,语义纪律不变

仍走 `spring_heaven.perception.v1`,只输出**语义**:

* **距离**:`distance_m`(量化到 0.1 m);
* **方位词**:`正前方 / 右前方 / 右手边 / 右后方 / 正后方 / 左后方 / 左手边 / 左前方`(`BEARING_WORDS`,以**观察者自己的视觉朝向**为基准);
* **朝向词**:`toward_me` / `sideways` / `away_from_me`(阈值 `FACING_TOWARD_DOT = 0.55`);
* **动作词**:`站着没动 / 正往别处走 / 正跟着谁`(`ACTIVITY_WORDS`,来源 `get_action_state()`)。

**禁止**:坐标、朝向向量、速度、`NodePath`、截图。描述句由词表拼装,例:`小奈在正前方约 1.7 米处,正看着你,站着没动。`;被挡住时:`小奈在正后方约 3.2 米外,视线被挡住了,看不见。`

朝向判定优先取本体自报的**视觉**前向(`get_visual_forward()` 读 `VisualPivot`,那才是真正的「脸」),没有该接口时退回节点自身 `-basis.z`。

### D3 眼部射线 mask `1 → 3`

角色本体在 `collision_layer = 2`(`LingAgent3D.tscn`);`PerceptionRay3D.collision_mask` 由 `1` 改为 `3`,射线同时看得见静态场景(layer 1)与角色本体(layer 2)。这是「她真的能看见另一个角色」的**物理前提**,不是表现层开关。

### D4 控制器把同场感知并进感知快照,按 `entity_id` 去重

`ExplorationAIController.build_perception_state()` 先取眼部射线快照(校验 `protocol` 与 `role_id == "ling"`),再叠加 `_build_co_presence_state()`;`_merge_co_presence_state()` 的规则是:

* **同场感知优先**(它多带朝向与互视),射线里同 `entity_id` 的条目丢弃,射线独有的物件观察保留——同一实体不会在上下文里出现两遍;
* 追加两个顶层字段:`other_agents`(同场角色清单)与 `mutual_gaze_with`(也在看我的角色标识清单)。

`_get_presence()` 先看导出的 `presence_path`,留空时向父场景要 `get_agent_presence()`;射线缺失或校验失败时仍能只靠同场感知产出快照。

### D5 小奈作为第二个 `LingAgent3D` 实例入场

`ExplorationWorld.tscn` 新增 `NaiAgent3D`(同场景实例,不复制脚本):`role_id = "nai"`、`display_name = "小奈"`、`visual_tint = Color(0.78, 0.86, 1, 1)`(冷色,同模本体肉眼可分辨);出生点 `NAI_SPAWN = (0.42, 0.05, 1.95)`,与小玲出生点 `(-1.1, 0.05, 2.6)` 平面相距约 1.7 m。

`LingAgent3D` 为此补齐四个接口:`look_toward()`(只转 `VisualPivot`,不动导航 / 探针 / 碰撞体)、`get_visual_forward()`(脸的水平前向)、`get_display_name()`、`get_gaze_state()`;并新增 `_bind_perception_ray_role()`,把射线 `observer_role_id` 绑成自己的 `role_id`,免得小奈继承小玲的观察者身份。小奈同时挂 `Perceivable3D`(`entity_id = nai`,动词 `observe`),玩家准星与小玲的眼部射线都看得见她。

### D6 场景循环:0.3 s 判定、看见就转向、四目相对开口

`ExplorationWorld._process()` → `_update_agent_awareness(delta)`:

* 每 `AWARENESS_INTERVAL_SECONDS = 0.3` 秒取一次 `describe_pair("ling", "nai")`;
* `a_sees_b` / `b_sees_a` 任一为真,就让**看见的一方**转向对方(`look_toward`,注视保持 `GAZE_HOLD_SECONDS = 1.2` s,每 0.3 s 刷新;注视期间常规朝向逻辑让位,hold 结束后恢复);
* `mutual_gaze`(双方都看得见且都朝对方)按**非互视 → 互视**的上升沿触发本地台词:三组轮换 + `MUTUAL_GAZE_COOLDOWN_SECONDS = 24` s 冷却,零 LLM 延迟;
* 距离 < 2.0 m 写旁白 `在场:她们就在彼此旁边,对上了视线。`,否则写 `在场:她们隔着 %.1f 米对上了视线。`。

### D7 不引入截图与视觉模型

`build_scene_state()` 里的 `vision_available` **仍为 false**,感知快照里也没有任何图像字段(`MutualPerceptionCheck` 的禁止字段断言覆盖之)。同场感知的全部产出都是可以安全塞进 LLM 上下文的短句。

## 明确不做(边界)

* **小奈没有独立的 `ExplorationAIController`。** 她的对话仍走 GameWorld 的双角色通道(`ROLE_DATA` / `target_role_id` / `audience_roles`);探索场景里仍只有一个控制器、一个 `CHAT_ROLE_ID = "ling"`。
* **`SceneActionContract` 未改动。** `actor_role_id` 仍只允许 `"ling"`,场景动作空间仍只属于小玲:小奈**在场**,但不**发号施令**。
* **玩家没有被纳入在场感知。** `register_agent` 只注册 `ling` 与 `nai`;玩家仍是 `player_state` 里的一条场景事实,不是「同场者」。
* 不做角色间的自主对话生成、不做双角色导航调度——留待后续阶段。

## 落地位置

| 内容 | 位置 |
|---|---|
| 在场感知层 | `godot/scenes/Exploration/Perception/AgentPresence3D.gd`(新) |
| 感知合并 | `godot/scenes/Exploration/ExplorationAIController.gd`(`build_perception_state` / `_build_co_presence_state` / `_merge_co_presence_state` / `_get_presence`) |
| 场景循环与注册 | `godot/scenes/Exploration/ExplorationWorld.gd`(`NAI_SPAWN` / `_setup_agent_presence` / `_update_agent_awareness` / `_announce_mutual_gaze`) |
| 第二个本体 | `godot/scenes/Exploration/ExplorationWorld.tscn`(`NaiAgent3D`) |
| 角色表现接口 | `godot/scenes/Exploration/Characters/LingAgent3D.gd`(`visual_tint` / `look_toward` / `get_visual_forward` / `get_display_name` / `get_gaze_state`) |
| 眼睛 | `godot/scenes/Exploration/Characters/LingAgent3D.tscn`(`PerceptionRay3D.collision_mask`:1 → 3) |
| 验收夹具 | `godot/scripts/diagnostics/MutualPerceptionCheck.gd`(新,36 条断言) |
| CI | `.github/workflows/ci.yml`(`godot` job 的 `Logic diagnostics` 步骤新增一行) |

## 验收判据(可证伪)

`MutualPerceptionCheck` 是纯夹具(`SceneTree` 脚本,不加载场景、不依赖自动加载单例),**36 条断言**覆盖:

| 分组 | 断言内容 |
|---|---|
| 协议 / 禁止字段 | `protocol == spring_heaven.perception.v1`;`role_id == "ling"`;递归扫描 `position` / `world_position` / `coordinates` / `velocity` / `speed` / `transform` / `node_path` / `screenshot` / `image` 均不出现 |
| 注册 | 空角色标识、空本体注册失败;`registered_roles() == ["ling", "nai"]` |
| 面对面互视 | 一条观察;`entity_id = nai`、`kind = agent`、无 `display_name` 时回落到角色标识;`in_sight`、`facing = toward_me`、`mutual_gaze`、`bearing = front`、`activity = idle`、距离 2.0 ± 0.2、描述非空;`mutual_gaze_with` 含 `nai` |
| 单方面注视 | 背对时仍 `in_sight`,但不判 `mutual_gaze`、朝向词非 `toward_me`;`describe_pair` 双向可见、非互视、距离正确 |
| 墙体遮挡 | 中间加墙后 `in_sight = false`、描述含「看不见」、非互视;`sees()` 与 `mutual_gaze()` 同样为假;移墙后视线恢复 |
| 距离上限 | `observe("ling", 0.5)` 返回空观察 |
| 未注册 / 自配对 | 未注册角色不可见、`describe_pair` 无结论;自己与自己不配对 |

**真实场景运行证据(实机)**:`describe_pair("ling", "nai")` 返回 `mutual_gaze = true`,相距 **1.7 m**,`a_facing_b` 与 `b_facing_a` 同时为 true;聊天日志按序写出小玲与小奈的招呼台词,以及 `在场:她们就在彼此旁边,对上了视线。`(< 2 m 分支)。

## 已知问题

* **`ExplorationWorldCheck` 有两条「视觉比例」断言在本次改动前后同样失败**:`玩家视觉比例不是目标 1.65 米档` 与 `小玲回退视觉比例不是目标 1.61 米档`。已用 `git stash` 在改动前代码上复跑确认属历史遗留,与本 ADR 无关;该脚本**不在 CI 里**,不影响门禁。

## 风险与护栏

| 风险 | 护栏 |
|---|---|
| 感知快照变成隐性「上帝视角」(塞坐标进去) | 协议只允许语义字段;夹具逐层扫描禁止字段,新增字段会先撞断言 |
| 两个同模本体在房间里分不清 | `visual_tint` 按角色染色;`display_name` 进描述句 |
| 转向逻辑抢走导航朝向 | `look_toward` 只转 `VisualPivot`,不动导航 / 探针 / 碰撞体;hold 结束后恢复常规朝向 |
| 台词刷屏 | 上升沿触发 + 24 s 冷却 + 三组轮换 |
| 同场感知与眼部射线重复描述同一实体 | 合并时按 `entity_id` 去重,同场感知优先 |

## 修订 1(2026-11-18):视觉通道由「不引入」改为「可配置引入」

原文 D7 写「不引入截图与视觉模型」——前提是对话模型 DeepSeek-V4-Flash 无视觉。该前提已被推翻:对话侧计划接入支持视觉的模型(用户原话:「我给她们都接 DS 1017 就行了」),因此 D7 修订为:

* **新增可选视觉通道**:两人四目相对的上升沿,各自主观视角(眼高 1.45 m、FOV 55°)抓一帧 320×200 → 写盘 `user://SpringHaven/eye_frames/` → 走**已有的** `/vision/analyze`(`provider_settings` 的 `vision` 独立档案,`openai_chat_vision`),把返回的一句话并进感知状态(`recent_visual_note`)与聊天日志。
* **语义层仍是视觉的坐标系**:抓帧参数、抓谁、何时抓、抓到的这句话配哪个角色,全部来自 `AgentPresence3D` 的距离与朝向判定;并且 `is_configured()` 为假时静默跳过,无视觉模型的用户行为完全不变。
* **无渲染窗口自动降级**:headless(CI)直接返回 `无渲染窗口,抓帧不可用`,不阻塞主循环。
* **仍未做(原 D7 保留部分)**:把图像作为附件直传 chat 请求。当前对话链路(`send_chat`)没有图片入口,`service` 的 `attachments` 是回复方向;且 `vision_available` 在 Godot 两处 + 后端两处仍硬绑 false(`SceneActionContract.gd:89/183`、`prompting.py:682`、`scene_actions.py:39`)。真直传是一次独立的协议改动。

## 修订 2(2026-11-27):三 AI 同场——汐汐站进 3D 探索场景

第一阶段落地的是「双 AI 同场」;本修订把第三位同住人汐汐作为**第三个 `LingAgent3D` 场景实例**(同样不复制脚本)放进探索房间,互感从单对泛化为三对。感知层 `AgentPresence3D` 的设计在第一阶段就已是角色无关实现,因此**零改动**:注册即互见。

* **第三本体实例化**:`ExplorationWorld.tscn` 新增 `XixiAgent3D`(镜像 `NaiAgent3D` 块,复用同一 ExtResource):`role_id = "xixi"`、`display_name = "汐汐"`、`visual_tint = Color(0.494, 0.784, 0.910, 1)`(深海蓝 #7EC8E8)。出生点 `XIXI_SPAWN = (2.15, 0.05, 3.7)`:原提案 `(2.6, 0.05, 0.9)` 落在贵妃位 `SofaChaise` 隐形碰撞体(X∈[2.235, 3.085]×Z∈[0.315, 2.115])内部,就近挪到电视柜南侧空地——离小玲/小奈平面约 3.4 m / 2.5 m,胶囊体离最近家具 ≥ 0.15 m。汐汐同时挂 `Perceivable3D`(`entity_id = xixi`,动词 `observe`),摔落恢复与防坠落走小奈同款分支。
* **互感循环按对泛化**:`_update_agent_awareness()` 从写死 `describe_pair("ling", "nai")` 改为把**当前有效本体两两配对**(n=3 → 3 对,每 0.3 s 一轮)逐对判定;看见即 `look_toward` 的方向语义不变。互视的**上升沿、24 s 冷却、台词轮换按对独立**记录(`_pair_gaze` 字典,key = 排序后的 `"a|b"`);`MUTUAL_GAZE_LINES` 改为按对索引的字典,`"ling|nai"` 三组台词原文未动,`"ling|xixi"` 与 `"nai|xixi"` 各新写三组(日常口吻、不破第四面墙、不解释内部机制)。旁白句点名双方:`在场:%s和%s就在彼此旁边,对上了视线。` / `在场:%s和%s隔着 %.1f 米对上了视线。`——三人同场时「她们」指代不明。互视瞬间的视觉抓帧 `_observe_each_other_with_vision()` 同步改为按对调用,`_vision_look_pending` 保证一次只处理一对。
* **感知层零改动,注册即互见**:`_setup_agent_presence()` 改为「小玲有效才建 presence;ling/nai/xixi 各自 `is_instance_valid` 就注册」,不再因某一体缺席而整体不建。`AgentPresence3D.gd` 一行未改;控制器 `build_perception_state()` 的 `other_agents` / `mutual_gaze_with` 自动含 xixi。
* **仍保持的边界**:`SceneActionContract` 仍 ling-only(汐汐与小奈同规:在场、不发号施令、不吃自主导航事件,`_on_life_autonomous_action` 等 ling 专属逻辑未动);玩家仍未纳入在场感知(注册的仍是三个 AI 本体);聊天历史回放白名单(ExplorationWorld 与 ExplorationAIController 各持一份 `ROLE_DISPLAY_NAMES` 小字典)加 xixi→汐汐。
* **验收夹具扩充**:`MutualPerceptionCheck` 从 36 条扩到 50 条断言,新增三角色组:注册后 `registered_roles() == ["ling", "nai", "xixi"]`;`observe("ling")` 同时含小奈与汐汐且按 `distance_m` 升序;`describe_pair("nai", "xixi")` 面对面互视 true、背对非互视;nai-xixi 中间加墙后 `sees` / `mutual_gaze` 为假、移墙恢复;未注册角色对汐汐不可见。仍为 `SceneTree` 纯夹具、零 autoload 依赖,`passed=N` 用实际断言计数变量输出。

## 相关

* [ADR-002 LLM 上下文数值卫生](ADR-002-llm-numeric-hygiene.md) —— 只给词语不给数值,与本文 D2 是同一条纪律
* [ADR-004 GameWorld 舞台架构](ADR-004-gameworld-stage-architecture.md) —— 小奈的对话通道仍在舞台侧
* [ADR-006 离线驻留限流](ADR-006-offline-residency-throttling.md) —— 本地台词零 LLM,与离线自洽
* [ADR-016 故事脊椎与节拍](ADR-016-story-spine-and-beats.md) —— 下一阶段:让「她俩在场」成为节拍的可见后果
