# Spring Haven 小家生活与晨光绘本接力

最新试玩版为 `SpringHaven-PhotoMoment-win64.zip`，对应源码为 `SpringHaven-PhotoMoment-source.zip`。按 J 打开小家手账，点页顶书签切换。`HomeJournal.gd` 与主菜单共用 `BookTurn.gdshader`，手账单独设置封皮和装订线位置。按 F8 检查实际上屏的对白来源。

角色档案入口：主菜单的「工坊与实验室 → 角色工坊 → 编辑形象与性格」。数据与素材仅在本机角色目录中；角色内部 ID 不变。旧的显式 `--home-rigs` 参数仍优先用于诊断。角色工坊测试在全新的临时用户目录运行 `ResidentStudioCheck.gd -- --isolated-studio-check --test-rig=绝对路径/ling.glb`，再以相同隔离目录运行 `-- --isolated-studio-check --reload`；临时根目录需包含 `SpringHaven-Handoff-`。不要传个人用户目录。双人看照片用 `HomePhotoMomentCheck.gd`；带真实渲染加 `-- --observe` 从空相册验证无人操作时会自行拍摄、坐下分享并离开。工坊文字、人物图像、相册不能写入公共测试日志或打包。

`HomePhotoMoment.gd` 从本旅程的相册挑选照片，在沙发两侧动态生成临时站点，收起手机时释放。独立测试档可运行 `--fixed-fps 30 --script res://scripts/diagnostics/HomePhotoMomentCheck.gd` 检查搬家与中断，再加 `-- --observe` 用图形渲染器从空相册观察完整的自主过程。

手机按 `O` 打开。`HomePhone.gd` 负责排队、手持物、独立视口与旅程相册，`HomeMobile.gd` 负责桌面、相机和翻页。正式相册在手记文件同目录的 `<旅程>.json.photos/ling` 和 `nai` 下，照片不会发给对话模型。临时相册每人仅保留最近 24 张。无画面时不生成照片。请在独立用户目录中运行 `--fixed-fps 30 --script res://scripts/diagnostics/HomePhoneCheck.gd` 验证取景与存档，`--headless` 只覆盖不需要画面的项目。

小家默认显示布偶。本机人形测试在启动命令末尾加 `-- --home-rigs=绝对目录`，目录内放 `ling.glb` 和 `nai.glb`，缺少模型或必要骨骼会按角色退回布偶。仅使用可信的自带贴图 GLB。当前只验证过两套使用日文骨名和 D 变形腿链的 MMD 转换模型，头身比例和原有蒙皮各自保留。不要将私人模型放进发布包。用 `--headless --fixed-fps 30 --script res://scripts/diagnostics/HomeMotionCheck.gd` 做两次轮班和移桌检查，可在末尾加相同人形参数。另用 `HomeTracesCheck.gd -- --seed=1721 --days=7` 回归餐桌两侧相向拥堵。

早餐会接住之前的闲聊。两人说完后，`HomeMemory.notice_taste` 才登记偏好，`favors` 最多保留六条。接下来五天里，每顿早餐最多推一只小碟。小碟抵达对方手边才记为送出，折书角后的和好早餐优先。手账 K 页显示最近的一次。`HomeTracesCheck.gd` 的默认种子会跑完从闲聊到留焦边的过程。

小家闲聊支持 17 个片段。新增片段请同步更新 `HomePhrases.gd` 和 `home_exchange.py` 的 ASIDES，保持编号、说话人、场景和短语一致。`HomeDialogue.heard` 等两句实际说完，连回应里的熟悉细节也可以记住。`asides` 保存最近八个片段的编号、起始日和重提日，兼容旧 `aside`。重提时只传编号与间隔天数，原先听的人在 2 至 5 天后先开口，每天最多重提一次。`voices` 存最近 16 条去掉称呼和语气词等细微差异后的文本摘要值。用 `HomeDialogueCheck.gd` 检查换人、重载、中断、去重和跨旅程隔离。

`HomeHabits.gd` 存储兴趣、计划和最近一次临时帮忙，只有实际完成的事才可作为下一次普通闲聊的话题。日程和视线由本地模拟处理。独立目录运行 `--headless --fixed-fps 30 --script res://scripts/diagnostics/HomeHabitsCheck.gd` 检查门墙遮挡、兴趣、跨日计划、手账切页和滚动。

在独立用户目录运行 `--headless --fixed-fps 30 --script res://scripts/diagnostics/HomeTracesCheck.gd -- --seed=824`，检查收杯中断、存档、跨天续读和四天旁观。可加 `--days=7` 延长观察。家务簿的 `cups_at`、`novel_page` 和 `marked_page` 均为可选字段，缺省值为 0。小奈独自读书不会推进玩家共读页码。

主菜单使用本机时间和离线天气，时段预览仅在本次菜单停留期间有效。逻辑见 `CoverClock.gd`、`CoverPicker.gd`、`MorningMotion.gd` 和 `MorningLight.gdshader`。使用独立空白目录运行 `--script res://scripts/diagnostics/CoverClockCheck.gd -- --isolated-cover-check` 可验证时段和天气。

绘本模式下，设置的「体验 → 主题与颜色」可即时切换三种绘本配色。`ui.book_palette` 默认值为 `mist`。`HomeBook.gd` 和初见引导共用 `BookPaper.gdshader`，保留独立绘制的动态窗景和文字控件原色。

设置页与主菜单共用居中的书脊和相同的书本尺寸。用独立空白用户目录运行 `--script res://scripts/diagnostics/MorningMenuCheck.gd -- --isolated-menu-check --book` 可检查书脊对齐与右页横向溢出。

翻页由 `BookTurn.gdshader` 映射旧跨页与屏幕中的新跨页。向左翻时，纸的正面取旧右页，背面取新左页，底下露出新右页。独立空白用户目录下用真实渲染器运行 `--fixed-fps 30 --script res://scripts/diagnostics/BookTurnCheck.gd -- --isolated-book-check`，检查正翻、回翻和不同的书脊位置。

绘本已接入四个界面，`HomeBook.gd` 负责书页与翻页，默认全屏。主菜单与开场检查分别在 `--isolated-menu-check` 和 `--isolated-opening-check` 后追加 `--book` 可测绘本。第一人称使用 `HomeFocus.gd` 解析家具碰撞体上的 `home_target`。运行 `--headless --fixed-fps 30 --script res://scripts/diagnostics/HomeFocusCheck.gd` 测四个房间、家具移动、遮挡和底部操作区。

主菜单和设置已沿用小家的绘本风格。主菜单保留直接回家，旅程档案在「我的旅程」，两个工坊和生活实验室在「工坊与实验室」。设置页保留原分类和草稿确认。用独立空白用户目录运行 `--script res://scripts/diagnostics/MorningMenuCheck.gd -- --isolated-menu-check` 测试翻页、全部主题、分栏和关闭设置。

初见引导、模型向导和旅程档案也已更新。封面动效在 `MorningMotion.gd` 和 `MorningLight.gdshader`，共用的过渡在 `MorningPaper.gd`。换封面时请核对杯口、飞鸟和反光的位置，当前按 1672 × 941 的插画坐标绘制。

此前已完成双人接话、对白去重、来源面板和早餐记忆。图标先保留，单间工坊和已有旅程存档都要兼容。先读 [项目构想](PROJECT.zh-CN.md) 和 [试玩指引](TESTER-GUIDE.zh-CN.md)。

双人小家的代码在 `feat/indoor-room-mvp` 分支。切换分支或接力前先查看 `git status --short --branch`，保留已有改动。源码包不含密钥、个人配置、聊天记录、本机模型或私人存档。

## 上一轮的小家 HUD

小家操作集中在四角，左上时钟切换时段，左下头像跟随，右下进入邀约、手记、布置和步行。其余操作在右上角菜单。按 F9 隐藏全部界面，F9、Esc 或右键恢复。原有按键仍可用。

- [HomeHUD.gd](godot/scenes/SharedHome/HomeHUD.gd) 负责入口、提示和对白，[HomeInk.gd](godot/scenes/SharedHome/HomeInk.gd) 负责样式和头像表情。[9 个小插画](godot/assets/shared_home/hud/) 与角色帽色和昼夜相呼应。不要删除 SVG 的导入元数据。
- [HomeHUDCheck.gd](godot/scripts/diagnostics/HomeHUDCheck.gd) 通过鼠标和键盘模拟验证 28 项交互。Godot 4.7 编译检查 190 个脚本。这轮共 9 组 462 项小家检查通过，使用本机 Godot 加载新导出 PCK 复测 UI 28 项。独立 EXE 仍待冷启动实测。以下对话测试结果来自上一轮。

## 试玩一顿早餐

1. 开个测试旅程，进入双人小家。按 `F8`，再按 `B` 看她们自己做饭、吃饭和收拾。等洗好碗。
2. 分别试三次。按 `Y` 吃留饭，按 `I` 只拿冰箱吐司，或两处都不动。按 `B` 跳到次日。她们会区分空盘子、只少了冰箱里的吐司、留饭没动。和好和重要约定优先。小奈轮值时能先说换她早起，再提昨天的盘子。
3. 等第一次分饼干的故事结束再约茶。本地档里连续五轮会尽量避开刚说过的台词。选用模型后留意最近一句的来源。传输失败、格式错误、重复、冷却和迟到都可能让当轮改说本地台词。F8 的模型上屏计数与服务请求数分开，不能用它推断历史密钥或费用。

## 代码入口

- [HomeDialogue.gd](godot/scenes/SharedHome/HomeDialogue.gd) 在相聚前准备台词，开口时确定本轮对白。至少间隔 45 秒，最多同时一轮。切换本地或离开场景后旧回复失效。[HomePhrases.gd](godot/scenes/SharedHome/HomePhrases.gd) 优先选择最近没说过的句子。v6 手记兼容旧档，存 32 条去标点指纹，不存逐字稿。
- [HomeBreakfast.gd](godot/scenes/SharedHome/HomeBreakfast.gd) 和 [HomeMemory.gd](godot/scenes/SharedHome/HomeMemory.gd) 决定实际分支。故事簿保存事件，可变的早餐对白显示为小记。关键剧情与离家补算继续用本地规则。
- [home_exchange.py](companion-core/src/spring_haven_core/home_exchange.py) 处理两个角色依次说话和心织事件。游戏源码和导出资源共用 Companion Core 的 `/home/dialogue`。旧两字段协议仍兼容，`tools/home_dialogue.py` 只供旧工具使用。主用模型可能先使用核心配置的备用服务。请求异常后可尝试本机独立配置的 OpenCode Go。不要读取、转发或打包真实凭据。
- `/home/memories` 仅收旅程、日期和 [事件编号](companion-core/src/spring_haven_core/home_memories.py)。缺席者不写入。选择本地台词仍会同步到本机核心。手账展示最近 32 条，`stories.pending_days` 每类保留至多 64 个待同步日期。信物尚未同步的初次经历占其中一个位置。每批最多 32 件，按日期发送。旧档从手账和各事件最后发生日补回有据可查的记录。
- `HomeRecollections` 检查现场物件和住户视野。正式旅程在 `/home/recollection` 核对同一日双方仍活跃、启用且正文未改的记忆。`reminisce` 对话只提供当前说话者的预设记忆和已说的上句。`HomeRecollectionsCheck.gd` 测第 40 天、遮挡、换档、中断和后续行动，另加 `-- --observe` 可从新档旁观到第 9 天。`HomeDialogueCheck.gd` 测断线重启补传与写盘失败。Python 回归见 `test_heartloom.py`、`test_memory_dedup.py` 和 `test_contract.py`。
- [HomeDialogueCheck.gd](godot/scripts/diagnostics/HomeDialogueCheck.gd) 用模拟服务，覆盖轮换、读档、迟到、取消、切换旅程、首次确认后不重复导入、三种早餐和 F8。使用独立 APPDATA，在 godot 目录运行 `godot --headless --fixed-fps 30 --script res://scripts/diagnostics/HomeDialogueCheck.gd`。带画面时可换成 `--disable-vsync`，并在命令尾部加 `-- --shots`。
- 在 companion-core 目录用已安装依赖的 Python 运行 `python -m unittest discover -s tests -p test_contract.py -k home`。测试无需外部服务。

## 已验证与下一轮

- 源码检查通过 188 个 Godot 脚本、9 组共 457 项游戏检查和 320 个核心测试。真实渲染下对白检查 44 项通过。五天模拟里有 21 次相聚、28 段小事，寻路失败为零。
- 模型对话开启时，`/home/dialogue` 的 `associate` 事件由 `home_association.py` 处理。游戏传同旅程已同步的候选日期和编号，心织筛选至多 12 件双方有效的原始经历。首人按标识选择并说一句，听者只见选中事件的自己视角和上句。两人各自选择可执行动作或保持原计划，也可沉默。`HomeAssociationCheck.gd` 用模拟服务测试跨主题、换档、非法动作、站位冲突及重载。独立测试档另用 OpenCode Go 实测过风铃引起的唱片回忆。不要将真实密钥、测试档或请求日志放入仓库。
- Windows 试玩包完成组件、隐私、压缩包校验。用已安装的 Godot 加载导出的 PCK，通过对白 44 项、首次引导 23 项。独立 EXE 的冷启动、正式密钥和供应商真实延迟仍待实测。
- 建议接下来先采样多次日常相聚，检查同义复述、迟到比例与手写故事的重复频率。当前只有标点归一化和少量早餐事实规则，无法保证每句模型对白都符合情境。不要仅凭联网开关或模型请求成功判断角色说了什么。
