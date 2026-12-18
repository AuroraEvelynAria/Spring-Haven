# Spring Haven 室内房间 MVP 交接记录

更新日期：2026-12-18

## 双人小家 · 2026-12-18

从主菜单点「回到双人小家」直接进入。也可以打开「工坊与实验室 → 室内工坊」，点「双人小家」。也可以从工程根目录运行 `.\运行游戏.cmd --scene res://scenes/SharedHome/SharedHome.tscn`。从工坊进入会保留原单间未保存的布置。新家的户型固定，初次在傍晚开场，回来时会接续游戏时钟和已完成的共同经历。

小玲在餐厨沏茶，小奈在窗边读书。等她们往客厅走时按 Tab，再按 F 坐到茶几边。她们会给你留一杯。之后她们各自安排家务、休息和阅读，隔一会儿再相约去窗边或餐桌。夜里有人经过，房间就会亮灯，人离开几秒后熄灯。

### 离开小家之后

手记跟着当前旅程走。再次进门时，游戏会按上次保存至今经过的整分钟推进时钟。离开一晚，游戏里也过一晚，进屋后恢复原来的加速时钟。一次最多补算七天，系统时间倒退不会倒拨游戏时钟。关掉游戏无需常驻进程，也不会发起对话请求。

- 两人会按约定看晨光、轮班做早饭、给你留一份、收好餐具。离开前帮过的忙会保留，单纯旁观不会增加你的默契。
- 留意书房窗边。她们会陆续挂起旧风铃、添一张写着「回家」的纸条，还可能折一架风车。
- 回来时她们会挑一件事讲给你听。遇到睡觉、早餐或正在忙的活动会稍后再讲。按 N 重读最近一次有新故事的离家时光，最多 24 件。短暂进出没有新故事时保留上次的留言。
- 没有有效旅程时会提示手记无法保存。旧版手记第一次打开时没有计时起点，离开后才开始计时。

### 家务、冰箱和她们自己的习惯

- U 打开家务簿，查看衣服、食材、书签和最近八次活动。家务中按 G 协助，第一人称要走到她身边。只有双方做完后才会写成共同完成。预约泡茶、共读等活动时会先停下家务。
- 小玲洗衣服，小奈从洗衣机边抱去卧室窗边晾。晾满 135 个游戏分钟后，小玲可以收回来叠好。她们还会清理餐桌边的面包屑、在库存低时补充食材。离开期间也沿用已完成的步骤和晾晒时刻。
- 俯视时点击冰箱、点顶栏「冰箱」或按 I 开门。第一人称走近冰箱正面按 I。冰箱近景会暂停生活，关门后恢复此前的镜头和暂停状态。小玲正在补货时等她先放好。
- 每顿早餐用掉 3 颗鸡蛋和 3 片吐司，重新载入同一天的早餐不会重复扣除。按 R 各添 3 件，每种最多 9 件。按 E 每天可以吃一片果酱吐司，单独扣除库存，餐桌上盖好的那份依然留给你。连续快进错过采买又缺货时，她们会拆开备用包。当前仅鸡蛋和吐司记录数量，果酱、饮料和果蔬是陈设。
- 小奈会在小圆几旁读书，把摊开的书留在那里。小玲晚些时候会去夹上红叶书签。如果你把圆几收起来，或桌边没有落脚处，她们会改用客厅茶几。

### 布置一楼

按 Z 进入布置模式。餐桌椅、沙发、两把扶手椅、小圆凳、边柜、两盆绿植和两盏落地灯都标了圆点。拖动圆点或家具本身，方向键每次微调 10 厘米。选中沙发、扶手椅或边柜后，按 R 旋转 90 度。落地灯的光源跟着灯座移动，只能留在原房间。餐桌、藤椅、吊灯、盘子和站位在餐厨内成组调整。

- 收纳柜里有六件额外的家具，点卡片取出，点击色卡换色。十三件可收纳的家具都可以恢复原色或改用五种配色。使用「收进柜子」或 Delete 收纳，再取出时优先摆回上次的位置。没有货币消耗，餐桌椅和两盏落地灯保留在屋内。
- 按 U 撤销上一步。拖动中右键或 Esc 放回原处。未拖动时 Esc 放弃本次修改。恢复初始布置会退回当前 M 预设和其他家具的原位，也可以撤销。
- 按 Enter 保存。若看到红叉，说明她们走不到标记位置，试着给通道多留些空间。保存后会重建她们的路线。
- 早餐、餐桌活动或共同任务进行中暂时不能搬家具。预览布置时小家暂停，退出时恢复原来的暂停状态和视角。

### 昨天的事会留到今天

- 小玲前一天做完早饭又留了灯、主动送茶或多留了果酱，小奈会把闹钟拨早，自己去煎蛋。两次轮班至少隔三天。约好看晨光、冰箱纸条的约定和没说开的心事会优先处理。下厨的人坐在水槽旁边，负责洗碗，另一人擦桌。
- 你没吃吐司时，她们会留一个带盖的盘子和便签。等她们洗完碗，点画面下方的按钮或按 Y 就能收到。当天重进和搬桌都会保留，过午夜收走。只旁观不增加默契，取走留饭也不会重复计算一顿早餐。
- 两人熟悉后，有时会为折过的书角闹别扭。她们先各自安静一会儿，隔天小玲把大草莓给小奈。早餐对话完成后，书桌上会留下两张书签。K 打开的故事簿保留最近 32 段小事。
- 主菜单「看看窗景」可展开原有 3D 门厅。设置页左侧切换分类，右侧切换小节。「体验 → 窗口与声音」支持试听八种早餐音效、调节独立音量。首次启动默认使用春日配色，已有配色沿用本地设置。
- 小家右上角菜单收纳早餐、灯光、桌椅、视线和对话模式。右下角可邀约、读手记、布置或进屋。点击时钟可换时段，悬停头像可看房间和心情。主菜单直达时退出会回主菜单，从工坊进入时退出会回工坊。

**早餐、餐桌和视线**

通常小玲起床后会自己去灶台煎蛋，把托盘端到桌上。小奈到餐厨，看见桌上的食物才会提到果酱。两个人落座后会聊天、吃吐司。吃完小玲把盘子带到水槽，小奈留在旁边擦桌子。整顿饭都不需要玩家输入。如果约好了看晨光，会先履约再回来吃早饭。

- 按 B 跳到下次早餐，会结束当前未完成的闲聊。早餐进行中按 B 加入，按 E 打蛋、放果汁、尝吐司、收杯或擦碗。按 X 离开后她们会继续。第一人称加入会自动切到餐厨机位，退出时恢复走动。按 Tab 可以在俯视和第一人称间切换。J 只记玩家实际参与的步骤，每次早餐最多增进一次与两人的默契。
- 按 M 在「餐厨中央」「靠近客厅」「靠近窗边」三种摆法间切换。系统会把移动后的桌椅、灯具、桌上物件和活动站位一起更新，重新烘焙室内导航网格。有人挡路、正在吃饭或合作时会等到安全再移动。继续按 M 可以改选或取消。只有完成移动后的摆法会保存到当前旅程。
- 两人共享一层的四个房间和家具位置。更换 M 预设会替换自定义餐桌位置，其他家具保持不动。暂时不能改墙、增建楼层或拆开餐椅。小家与单间工坊的布局各自保存。
- V 显示每个人此刻看见的同伴、玩家和餐桌。视线从布偶头部向前，正前方两侧各约 60 度，最远 7.5 米。物理射线判断指定目标的可见性，俯视隐藏的墙仍能遮挡。睡着不观察。时间表、住户共享的家具位置和事先约定的活动无需亲眼看见才能执行。
- 早餐音效可独立替换。见 [八个音效文件名、格式和路径](godot/assets/shared_home/audio/README.md)。工程音频目录为 `res://assets/shared_home/audio/`，本地覆盖目录为 `user://SpringHaven/audio/`。

**坐下来旁观**

进入小家后可以把手离开键盘。俯视镜头默认在两人相聚时拉近，分开时退回全景。小玲知道小奈平时读书的时间，会把唱片调轻。过一晚，留意冰箱门上有没有多出一张纸条。

小玲约在 22:36 准备睡觉，06:18 起床。小奈常读到 23:39，通常 07:36 起床。路上和手头的事会让她们稍晚入睡。小玲先睡时给小奈留盏灯，早起会给两个人做早餐。如果她们约好一起看晨光，小奈会在次日 06:33 起身。俯视下两人都入睡后，时钟加快到七倍。进入第一人称会恢复正常速度。

两人的默契单独记录。彼此关照会影响她们愿不愿意留在同一间屋子、还会聊起什么、要不要调整次日的作息。窗台的纸船、桌花、冰箱上的纸条和窗边灯串会留在家里。旁观不会给玩家增加默契。连续相处一段时间后，部分日常会再次发生。

| 操作 | 效果 |
| --- | --- |
| B、E、X | 跳到早餐或加入早餐，参与当前一步，离开早餐 |
| Y | 餐后取走当天留给你的早餐，查看便签 |
| N | 翻看上次离家期间的小事 |
| U、G | 翻看家务簿，忙碌时帮她们一把 |
| I | 开关冰箱。打开后 E 吃吐司、R 补货、Esc 或右键关门 |
| Z | 暂停生活，拖放家具。方向键微调，R 旋转，U 撤销，Enter 保存，Esc 取消 |
| M、V | 移动餐桌椅，查看住户视线 |
| C | 切换自动跟拍。手动跟随、缩放或拖动后按 C 恢复 |
| F9 | 隐藏小家界面，时间和镜头照常运行。按 F9、Esc 或点右键恢复 |
| K | 打开「她们的故事」，查看两人的关系，点左侧标题重读最近 32 段对话与小事 |
| 左键点角色或 1、2 | 跟随小玲、小奈 |
| 拖动、滚轮、右键或 0 | 平移、缩放、回到全屋 |
| Tab | 在俯视与第一人称之间切换 |
| Q、1 至 4 | 打开邀约，选择泡茶、共读、叠毯子或浇花。俯视时会跟随同伴，第一人称需要走到她身旁 |
| R、G | 第一人称下就近发起活动、答应她们的主动邀请 |
| E、X | 确认配合或继续翻页、结束活动。选茶时按 1 至 3 选择口味，按 E 沿用上次的选择 |
| J | 打开或收起小家手记，查看两人的默契、书签、口味与最近 12 条经历 |
| WASD、鼠标、E | 走动、环顾、向眼前的人打招呼 |
| F、T | 在客厅茶几旁入座或起身、邀两人喝茶 |
| H、P | 快速切换日间、晚霞、夜晚，或暂停与恢复生活 |
| L 或左侧房间按钮 | 切换对应房间灯光，连续三次回到自动模式 |
| Esc | 依次离座、退出第一人称、取消跟随或缩放、返回入口 |

**可以一起做的事**

1. 按 Q、2 约小奈共读，等她来到书桌旁按 E。每页读完会夹好书签，可以再按 E 连读。全书八页，读完能重读。按 X 收好，下次回来她会记得下一页。
2. 按 Q、3 帮小奈叠毯子，再按 Q、4 陪小玲浇花。等她们就位后按 E 或点下方按钮。毯子叠好后会留在床尾，跨过游戏午夜再次铺开。花会在往后的日子继续开。
3. 按 Q、1 和小玲泡红茶，可选原味、蜂蜜或柠檬。完成后两人会往客厅走。按 Tab 进屋，靠近客厅的圆凳按 F 坐下。小玲会按你选过的口味留茶。小玲的默契达到两点时，她还会给你留饼干。
4. 每种活动每天首次完成增加对应角色一点默契。一起坐下喝茶会同时增进与两人的默契。两点进入「渐有默契」，六点进入「心有灵犀」。她们会结合书签、偏好和今天尚未做过的事主动发出邀请。可以按 G 接受，也可以让她们继续各自的日常。

**实现与边界**

- `HomeStories.gd` 包含 56 段本地故事与生活片段。触发取决于时段、活动、饥饿、默契、前置故事和冷却时间。对话结束或小事实际发生后才记入故事簿。和好等关键剧情用预写对白，可变的早餐对白只记为早餐小记。
- 小家手记格式升级为第 6 版，兼容第 1 至 5 版。记录当班人、餐桌摆法、早餐日期、阶段及参与步骤。重新进入时会从准备、已上桌或待收拾的阶段开始，吃完不会再吃一次。两位住户的相处记录另存故事编号、日期、分钟、最近发生日及双向关心程度。记录滚出列表后仍可触发后续和恢复纪念物。新增保存时间、离家故事编号、待分享事件、家具姿态与配色、库存和家务进度。
- `HomeCatalog.gd` 管理家具编号、收纳和材质。`HomeHousehold.gd` 是实时和离线共用的日程与食材记录。`HomeChores.gd` 和 `HomeHouseProps.gd` 负责走动、动作与实物。`HomeFridge.gd` 和 `HomePantry.gd` 负责实体冰箱与近景交互。
- 检查命令为 `.\运行游戏.cmd --headless --fixed-fps 30 --script res://scripts/diagnostics/HomeHouseholdCheck.gd`。使用独立临时手记，覆盖收纳及撤销、换色、旧版家具坐标、自动晾晒、冰箱开关与库存、第一人称距离、玩家帮忙以及无人工干预时的离线日程。
- `HomeAway.gd` 按跨过的日程节点结算。`HomeLayout.gd` 管理家具及通路校验，`HomeEditor.gd` 处理俯视拖放。检查命令为 `.\运行游戏.cmd --headless --fixed-fps 30 --script res://scripts/diagnostics/HomeAwayCheck.gd`。
- 早餐与布局检查使用 `.\运行游戏.cmd --headless --fixed-fps 30 --script res://scripts/diagnostics/HomeBreakfastCheck.gd`。使用临时手记和测试音频，覆盖三种布局、原位置可通行、进餐和洗碗、中途加入与离开、跨版本存档和恢复。
- 视线和投影检查使用 `.\运行游戏.cmd --fixed-fps 30 --script res://scripts/diagnostics/HomeLightSightCheck.gd`。实机模式会对比同机位的日光、侧窗、夜灯和关闭阴影的像素差。增加 `--headless` 后仅测试物理视线和灯光逻辑。
- 无人操作检查使用 `.\运行游戏.cmd --headless --fixed-fps 30 --script res://scripts/diagnostics/HomeStoriesCheck.gd`。覆盖旧存档迁移、约定续接、角色独立活动、镜头、夜灯、晨间早餐、故事回看、玩家中途加入和存档隔离。
- `godot/scenes/SharedHome/` 下的 `HomePlan.gd` 生成四个房间、门洞、家具碰撞和活动站位。两种相机共用物理空间，俯视裁掉部分墙顶。位置单位为米。
- `HomeLife.gd` 使用独立的导航地图和项目已有的角色控制器。两人各自选择下一处活动，双人约会时会在目的地互相等待。`HomeLight.gd` 控制太阳、天空和房间灯光。`HomeWalker.gd` 使用项目内的布偶，未改动本地人物模型。
- `HomeMemory.gd` 按当前旅程的存档 ID 分别保存到 `user://SpringHaven/shared_home/<save_id>.json`。完成活动、跨日、切换联网偏好和退出时保存，运行时每 30 秒自动保存。采用临时文件校验与 .bak 备份。手记记录活动编号、细节、日期、口味、书签及默契，只保留最近 12 条活动明细。重新进入时按照时段和已完成的活动恢复生活，不保存每一帧的动画和瞬时位置。
- `HomeTogether.gd` 管理邀约、赴约、等待、配合与收尾。合作时另一位角色仍然自行活动，精力和饥饿程度影响休息、下厨和共同用餐。`HomeJournal.gd` 提供邀约与手记界面。`HomeSounds.gd` 负责翻页、浇水、折毯和记录手记时的音效。
- 「联网优先」通过本机 Companion Core 的 `/home/dialogue` 生成部分早餐与相聚对白。每轮至少间隔 45 秒，每位角色分别请求，服务重试或备用服务接管时次数可能更多。传入人设、活动、时段、心情、关系、相关小家经历和同轮上一句。服务异常时可尝试本机另行配置的 OpenCode Go 备用凭据。按 `F8` 看最近一句来源、请求次数、模型上屏句数和退回本地的原因。可随时切换「本地台词」。
- 小家只保存最近 32 个台词指纹用于去重。连接本机核心时，`/home/memories` 会将故事簿中的取走留饭、红叶书签、晾收衬衫、和好时的草莓书签写入本旅程心织。只传日期与事件编号，已确认的日期随手记保存。本地台词模式不发起新的对白生成，仍可同步本机记忆。
- 记忆检查使用 `.\运行游戏.cmd --headless --fixed-fps 60 --script res://scripts/diagnostics/HomeMemoryCheck.gd`。它使用独立测试文件验证四项合作、中途取消、连续翻页、三人茶歇、重进续读、主动邀约、跨日和备份恢复。
- 在独立测试用户目录内运行 Godot 4.7，参数为 `--headless --fixed-fps 30 --script res://scripts/diagnostics/HomeDialogueCheck.gd`。在 `companion-core` 内用 `.venv` 运行 `python -m unittest discover -s tests -p test_contract.py -k home`。测试使用模拟服务。

## 窗边的傍晚 · 2026-12-18

主菜单打开「工坊与实验室 → 室内工坊」，保留默认的「晚霞」并点击「进入房间」。也可以从项目根目录运行 `.\运行游戏.cmd --scene res://scenes/IndoorRoom/IndoorRoomEditor.tscn` 直接打开工坊。

1. 先留在门口看一会儿。小奈在读书，会翻页、看窗外，靠近时会抬头招呼你。
2. 看向小奈或藤编椅按 E 坐下。E 翻页，F 一起看窗外，再按 F 回到书页。Esc 起身，再按 Esc 回工坊。收回椅子后仍可对着小奈按 E 站着听书。
3. 晚霞保持 35 秒，再用 28 秒过渡到暮色。落地灯约在第 54 秒亮起。手动操作过灯后，本次入夜会保留你的选择。日间和暮色可单独预览，不自动切换。

`IndoorAtmosphere.gd` 处理窗景、纱帘、接触阴影、灯罩和陈设。日间可直接看见 HDRI，晚霞和暮色在窗外叠加程序化远景，仍用 HDRI 提供环境光与反射。原 `dusk` 预设在界面上改名为「暮色」，新增 `sunset` 预设。

`IndoorVisit.gd` 按当前布局选择无碰撞的站位，负责本次步行的阅读、对话和灯光时序。空间过满、没有合适站位时保留普通步行。`WindowReader.gd` 通过骨骼控制捧书与视线，优先使用本机已有的 `local_assets/life_lab/nai_full.glb`，缺少模型时回退为程序生成的布偶。模型继续遵守本地使用限制，不随工程分发。

当前采用预写字幕和定时动作。退出步行后短篇重置，未接入正式生活模拟、持久记忆或对话服务，未修改布局格式。Godot 4.7 的 `IndoorRoomCheck.gd` 已覆盖坐下、翻页、看窗外、入夜、手动关灯、收回和移动藤椅等操作。Compatibility 无头与实机分别通过 203、205 项，Forward+ 分别通过 204、206 项。

以下为 12 月 3 日的 MVP 记录，时段、窗景及步行体验以本节为准。

## 目标

从主菜单进入一间可布置、可步行的卧室兼书房。家具采用独立模型和贴图，日间与黄昏可以切换，步行时可开关落地灯、衣柜和房门。

## 已完成

### 独立家具资产

`godot/assets/indoor_room/` 包含 14 件可布置家具和一件桌面附件。衣柜分为柜体和通用滑门模型，同一滑门实例化两次。尺寸按宽 × 深 × 高排列。

- `sofa.glb`，2.080 × 0.920 × 0.880 m
- `coffee_table.glb`，0.970 × 0.650 × 0.420 m
- `lounge_chair.glb`，0.800 × 0.820 × 0.850 m
- `floor_lamp.glb`，0.460 × 0.460 × 1.550 m
- `sideboard.glb`，1.450 × 0.420 × 0.680 m
- `rattan_chair.glb`，0.650 × 0.670 × 0.840 m
- `round_pouf.glb`，0.520 × 0.520 × 0.400 m
- `round_side_table.glb`，0.500 × 0.500 × 0.520 m
- `writing_desk.glb`，1.270 × 0.580 × 0.760 m
- `open_bookcase.glb`，0.780 × 0.320 × 1.570 m
- `single_bed.glb`，1.020 × 2.060 × 0.900 m
- `nightstand.glb`，0.440 × 0.390 × 0.520 m
- `ceramic_planter.glb`，0.440 × 0.430 × 0.800 m
- `wardrobe_carcass.glb`，1.400 × 0.560 × 2.120 m
- `wardrobe_panel.glb`，0.704 × 0.032 × 1.980 m
- `open_laptop.glb`，0.320 × 0.230 × 0.200 m

统一约定：米制、地面中心原点、X 为宽度、Y 向上、+Z 为正面。每件 GLB 都包含 UV、切线和嵌入式 PNG 贴图。

来源和尺寸记录见 `godot/assets/indoor_room/furniture_sources.json`。本地简约公寓仅用于参考家具分区和动线。卧室采用床头靠实墙、书桌取窗边侧光、衣柜靠东侧实墙、门口留空的布置。交付资产与贴图由项目生成，公寓文件及其素材未纳入项目。

可重复生成脚本：`tools/blender_generate_indoor_room_furnishings.py`

Blender 5.1.2 的生成器支持按 GLB 文件名选择输出。全量重新生成的 16 个 GLB 与工程内文件逐字节一致。当前三件新增资产可用下列命令生成到临时目录。

```powershell
$blender = (Get-Command blender).Source
& $blender --background --factory-startup --disable-autoexec --threads 1 --python-exit-code 1 `
  --python '.\tools\blender_generate_indoor_room_furnishings.py' -- `
  --output-dir (Join-Path $env:TEMP 'spring-haven-furniture-export') `
  --assets wardrobe_carcass wardrobe_panel open_laptop
```

衣柜壳体由 Atta 1.3.2beta 根据 `godot/assets/indoor_room/sources/wardrobe_carcass_atta_spec.json` 构建。复建时用 `atta_model` 读取 Spec，`atta_verify` 检查 1400 × 560 × 2120 mm 的包围盒、封闭性和单连通，成功后用 `atta_deliver` 导出 STL。已验收的壳体 STL 位于 `sources/export/wardrobe_carcass_shell.stl`，SHA-256 和验证结果记在 `sources/wardrobe_carcass_shell_manifest.json`。Blender 读取这一壳体，添加柜体面框、挂杆、衣物和纹理，分别输出柜体、滑门和笔记本 GLB。

### 房间

新增：

- `godot/scenes/IndoorRoom/IndoorRoom.tscn`
- `godot/scenes/IndoorRoom/IndoorRoom.gd`
- `godot/scenes/IndoorRoom/IndoorRoomGeometry.gd`
- `godot/shaders/indoor_soft_surface.gdshader`

房间边界为 X/Z 平面 `Rect2(-2.9, -2.4, 5.8, 4.8)`。房间包含地板、四面墙、天花、四面踢脚线、窗框、玻璃、木质横梁、Hero 电影相机和 Plan 俯视相机。

北窗为深灰窄框双扇窗，门洞设在东墙靠南端，门外是有地板和碰撞边界的浅门廊。房门向内旋转 90°，沿物理帧检查门扇扫掠范围。门被人物或家具挡住时停在最后一个可达角度，移开障碍后可按 E 重试。衣柜前扇在双轨上滑到后扇前方，露出收纳隔层。柜体面框与后扇留 3 mm，两扇之间留 8 mm，衣柜布置占地为 1.40 × 0.66 m。退出步行时两类门复位。

Hero 相机从南侧朝北窗取景，兼顾左侧床区、窗下书桌和右侧衣柜。Plan 相机排除天花和顶梁，并根据预览尺寸自适应房间边界。北墙由窗洞四周的墙体构成，单层玻璃免投射阴影，关闭的北窗保留贯通整面墙的碰撞体。家具可在原房间边界内贴墙摆放。

`IndoorRoomGeometry.gd` 负责房间壳体、碰撞体和无贴图程序化表面材质。

`indoor_soft_surface.gdshader` 是 `shader_type spatial`，写入 ALBEDO、ROUGHNESS 和 METALLIC。墙面和木质结构使用低幅世界坐标微扰，木地板额外生成错缝拼板、接缝和板材色差。

GLB 家具继续使用各自的导入材质和嵌入贴图，没有直接套用当前无纹理 Shader。

### 光照

房间场景包含：

- `WorldEnvironment` 使用 HDRI 全景作为窗景、环境漫反射和镜面反射来源。天空与常色环境补光混合使用。
- 北窗采用单层透明玻璃，粗糙度 `0.22`。墙体碰撞沿用原设置。
- SSAO
- 一盏柔和窗光方向光
- 一盏参与日间和黄昏补光的顶灯
- 一盏挂在 `Furniture/FloorLamp` 下的落地灯 OmniLight3D
- Forward+ 下运行时启用 SDFGI
- 为静态烘焙预留的 VoxelGI 节点

`IndoorRoom.gd` 公开：

- `set_lighting_preset("day" | "dusk", animated)`
- `get_lighting_preset()`
- `get_renderer_name()`
- `is_gi_available()`，报告烘焙的 VoxelGI 数据是否已加载
- `get_gi_summary()`
- `make_camera_current("Hero" | "Plan")`
- `get_furniture()`
- `get_room_bounds()`
- `toggle_floor_lamp(animated)`，返回切换后的灯态
- `is_floor_lamp_enabled()`

日间和黄昏共用同一张全景。`set_lighting_preset()` 在 0.8 秒内过渡天空亮度、窗光、顶灯和环境补光。黄昏的全景亮度从 `0.52` 降至 `0.24`，窗光偏冷，落地灯默认开启。落地灯手动开关使用独立 Tween。俯视编辑通过透明视口露出米色画布，电影和第一人称视角透过北窗显示全景。

HDRI 资产为 Sergej Majboroda 的 Overcast Soil，Radiance HDR，4096 × 2048，25,480,313 字节，MD5 `1fa7fd3340f64ec4c01e53e62e22fe3b`，路径 `godot/assets/indoor_room/overcast_soil_4k.hdr`。 [资产页](https://polyhaven.com/a/overcast_soil) · [官方文件清单](https://api.polyhaven.com/files/overcast_soil) · [CC0 1.0 许可](https://polyhaven.com/license)

项目默认使用 `gl_compatibility`，保留 HDRI 漫反射与镜面反射、窗光和室内灯。Forward+ 提供 SSAO 和落地灯软阴影。有 `VoxelGIData` 时由 VoxelGI 负责间接光，否则启用读取天空光的 SDFGI。家具在 SDFGI 下接收间接光，在 VoxelGI 下使用动态 GI 模式。

### 家具布置编辑器

新增：

- `godot/scenes/IndoorRoom/IndoorRoomEditor.tscn`
- `godot/scenes/IndoorRoom/IndoorRoomEditor.gd`
- `godot/scenes/IndoorRoom/IndoorRoomLayout.gd`
- 复用 `Player3D.tscn` 的步行、鼠标观察和交互射线
- 家具碰撞体下挂载 `Perceivable3D`，落地灯提供 `toggle_light` 动作

编辑器功能：

- 独立 3D SubViewport
- 俯视编辑相机
- 电影视角相机
- 进入房间步行模式，复用当前家具布局
- 玩家出生点会避开当前家具碰撞
- 玩家使用 WASD、鼠标和 Esc
- 玩家射线可识别已放置的家具
- E 键可切换落地灯、衣柜前侧滑门和东墙房门，准星旁显示当前动作
- “收回”将家具移回清单，“取出”进入放置预览。已放置的家具也可直接拖动。
- 取出家具后移动鼠标预览，左键确认放置，右键或 Esc 取消
- 俯视编辑时显示 10 cm 细网格和 50 cm 主网格
- 默认开启 10 cm 网格吸附，可关闭后自由放置
- 清单按座椅、桌几、收纳、卧室和灯具与陈设分组并独立滚动
- 新布局与「恢复默认」摆出单人床、床头柜、写字桌、藤椅、落地灯、陶盆绿植和衣柜。其他七件从清单取出。笔记本作为桌面附件随写字桌平移、旋转和收回。
- 已收回家具隐藏视觉、碰撞和感知目标，不会阻挡步行出生点
- `±15°`、`±90°` 旋转，拿取中旋转只改变待放预览
- 日间/黄昏灯光切换
- 恢复默认布局
- 显式保存和重新加载
- 全屏干净预览，支持按钮和 Esc 返回编辑
- 渲染器名称和 GI 状态显示
- 房间边界检查
- 旋转矩形家具重叠检查
- 边缘接触允许，重叠和越界拒绝
- 主布局缺失或损坏时尝试恢复上一份有效布局，启动时无有效布局则使用默认布置

布局路径为 `user://indoor_room/layout_v1.json`。显式保存写入 v4，记录 14 件家具的位置、角度和 `placed`。v1 的原五件视为已放置，v2 读取同五件的放置状态，v3 读取原 13 件。旧档缺席的家具补为收回。旧布局即使正好挡住新房门也可读入，房门动作会按当前碰撞检查。主文件不可读时尝试同目录的 `layout_v1.json.bak`，备份支持同一组旧版本。保存时先写入临时文件并回读字节，再替换主文件。

正式入口位于主菜单「工坊与实验室」下的「室内工坊」。编辑器顶栏可返回主菜单。布局有未保存的改动时，可以选择继续编辑或放弃后返回。仅切换灯光、相机或全屏预览时，直接返回主菜单。

编辑器公开：

- `get_room()`
- `try_place(id, position_xz, yaw_degrees)`
- `save_layout()`
- `load_layout()`
- `restore_default_layout()`
- 可设置的 `save_path`

## 验证结果

Godot 4.7 已导入三件新 GLB。全项目预检载入 151 个 GDScript，零编译错误。`MainMenuStartupCheck.gd` 输出 `MAIN_MENU_STARTUP_CHECK=PASS`。

| 渲染器 | 无头通过 | 实机窗口通过 |
| --- | ---: | ---: |
| Compatibility | 186 | 188 |
| Forward+ | 187 | 189 |

正式诊断覆盖默认卧室、正常步行和 E 键、门廊地板、关门阻挡、开门通行、人物与家具遮挡门扇、让开后重试、柜门开关和步行退出复位。还覆盖笔记本随写字桌移动和收纳、灯光切换、网格吸附、放置规则、v1–v3 迁移、v4 回读及旧备份回退。无头运行通过诊断发出交互信号，窗口运行向实际输入路径发送 E、W 与 Esc。测试存档在独立用户目录。

此前阶段完成了原五件资产的哈希对照，以及扩充八件后两种渲染器的工坊诊断。

### 步行画面连续性

工坊第一人称相机用相邻两次物理更新的位置计算渲染帧间平移。玩家碰撞与交互射线继续使用物理位置，鼠标转头沿用实时输入。视口逐像素匹配显示区域，保留 2× MSAA，TAA 关闭。

Compatibility 实机在 120 FPS 上限下取样 42 帧，直线步行约 0.77 m。镜头重复位置从 21 帧降到 0 帧，最大帧间位移从 3.67 cm 降到 1.83 cm。原地转头约 0.348 rad，家具拖动约 0.28 m，前后读数相同。Forward+ 同一路线的最大帧间位移从约 7.33 cm 降至 5.07 cm，p95 帧间隔约 22 ms。Forward+ 取样后段走到了碰撞边界，停步帧不用于比较重复位置。

## 复现命令

`godot/scripts/diagnostics/IndoorRoomCheck.gd` 继承 `SceneTree`，通过 `--script` 运行。日志输出 `INDOOR_ROOM_RENDERER` 和 `INDOOR_ROOM_CHECK`。

在仓库根目录运行，先把 `$env:GODOT_BIN` 指向本机的 Godot 4.7 可执行文件。诊断命令会在单独的用户目录内启动 Godot，并在结束后恢复 PowerShell 的 `APPDATA`。

```powershell
$godot = $env:GODOT_BIN
$project = (Resolve-Path ./godot).Path
$diagnostic = 'res://scripts/diagnostics/IndoorRoomCheck.gd'
$previousAppData = $env:APPDATA
$env:APPDATA = Join-Path $env:TEMP ('spring-haven-indoor-check-' + [guid]::NewGuid().ToString('N'))
try {
    foreach ($renderer in @('gl_compatibility', 'forward_plus')) {
        & $godot --headless --path $project --rendering-method $renderer --script $diagnostic
        if ($LASTEXITCODE -ne 0) { throw "Headless diagnostic failed for $renderer" }
        & $godot --path $project --rendering-method $renderer --script $diagnostic
        if ($LASTEXITCODE -ne 0) { throw "Windowed diagnostic failed for $renderer" }
    }
} finally {
    $env:APPDATA = $previousAppData
}
```

在 Forward+ 实机窗口中直接打开室内工坊。

```powershell
& $env:GODOT_BIN `
  --path ./godot `
  --rendering-method forward_plus `
  --scene res://scenes/IndoorRoom/IndoorRoomEditor.tscn
```

如需用 Forward+ 编辑场景，把 `--scene` 及其路径替换为 `--editor`。启动参数仅作用于当前进程。

请勿提交 `godot/.godot/`、本机用户存档、凭据或 `godot/local_assets/` 下的素材。
