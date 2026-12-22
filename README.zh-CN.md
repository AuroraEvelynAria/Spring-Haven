<div align="center">
  <img src="https://github.com/user-attachments/assets/dc30093f-df9c-4ad8-9225-73855975d766" alt="春日庭院" width="100%"/>

  # 🌿 春日庭院

  <p>
    <strong>她们有自己的日程，餐桌上也有你的位置。</strong>
  </p>

  <p>
    <img src="https://img.shields.io/badge/状态-Alpha-FFA726?style=flat-square" alt="状态"/>
    <img src="https://img.shields.io/badge/引擎-Godot_4.7-478CBF?style=flat-square&logo=godotengine" alt="引擎"/>
    <img src="https://img.shields.io/badge/语言-Python_3.11-3776AB?style=flat-square&logo=python" alt="语言"/>
    <a href="#-许可证"><img src="https://img.shields.io/badge/code_license-AGPL--3.0--or--later-8B8B8B?style=flat-square" alt="代码许可：AGPL-3.0-or-later"/></a>
    <a href="https://github.com/delip/declauded"><img src="https://raw.githubusercontent.com/delip/declauded/main/svg/declauded-flat-square.svg" alt="declauded" height="20"/></a>
    <img src="https://img.shields.io/badge/无成人内容-是-4CAF50?style=flat-square" alt="无成人内容"/>
    <a href="https://deepwiki.com/AuroraEvelynAria/Spring-Haven"><img src="https://img.shields.io/badge/Ask-DeepWiki-6E56CF?style=flat-square" alt="Ask DeepWiki"/></a>
  </p>

  <p>
    <a href="#-这是什么">关于</a> •
    <a href="#-功能特性">功能</a> •
    <a href="PROJECT.zh-CN.md">构想与进度</a> •
    <a href="#-架构设计">架构</a> •
    <a href="#-路线图">路线图</a> •
    <a href="#-快速开始">快速开始</a> •
    <a href="NO-CLAUDE.md">No Claude 规则</a> •
    <a href="README.md">English</a>
  </p>
</div>

---

## 💭 这是什么？

**春日庭院是一款本地优先的 AI 生活模拟游戏。** 你可以给角色写下性格和来历，陪她们聊天，也可以把镜头留在客厅，看看两个作息不同的人，怎样慢慢熟悉彼此。

在「双人小家」的一次试玩里，我们从收纳柜里取出了一张小圆几。那天，游戏里发生了这样一件事。

| 第 2 天 · 17:28 | 第 2 天 · 20:45 |
| --- | --- |
| ![晚霞照进书房，小奈手里拿着书，身边是新摆的小圆几](docs/images/shared-home-reading.png) | ![夜里落地灯亮起，小玲站在合起的书旁，红叶书签从书页间露出来](docs/images/shared-home-bookmark.png) |
| 小奈在圆几旁读书，走时把书摊在了桌上。 | 小玲替她夹了一片红叶，轻轻合上书。故事簿里多了《书里落了一片秋天》。 |

如果把圆几收起来，她们会改用客厅茶几。你可以帮忙翻页，也可以从头到尾都不插手。**我们想做的 AI 生活，是你随时都能加入，而她们之间也有自己的故事。**

[读项目构想与实现进度](PROJECT.zh-CN.md) · [看小家的操作和测试说明](INDOOR_ROOM_MVP_HANDOFF.md) · [查看更新记录](CHANGELOG.md)

> **开发中的 Alpha**。截图与操作对应这份源码里的双人小家原型。部分功能尚未发布，旧版试玩包可能没有这些入口。

## 🌱 第一次回家

首次启动会翻开三页「初见手记」。按 `Esc` 可以跳过故事。选好显示方式和声音，保留 **本地台词**，点 **回到双人小家** 就能玩，无需模型密钥。下次可以从主菜单的「初见引导」重看或改选项。

| 想试什么 | 在小家里这样做 |
| --- | --- |
| 看她们吃一顿早饭 | 按 `B` 跳到早餐，先看她们做饭、落座、擦桌子、洗碗。想加入时再按 `B`，跟提示按 `E` 帮忙，`X` 离开。 |
| 看看给你留了什么 | 没一起吃吐司时，等她们洗完碗，按 `Y` 揭开桌上的盘盖。翻到纸条背面，第二天再听听她们聊什么。 |
| 走近一点 | `Tab` 切换俯视和第一人称。走到冰箱前按 `I` 开门。俯视时也能直接点冰箱。 |
| 一起过日子 | `Z` 打开家具目录，摆好后按 `Enter` 保存。`U` 在平时打开家务簿，做家务时按 `G` 帮忙。 |
| 翻看今天和昨天 | `J` 看自己的手记，`K` 看她们的故事，`N` 重读上次离开期间发生的小事。 |

**关掉游戏之后**，小家会在下次进入同一旅程时，按现实经过的整分钟补算作息和家务，一次最多七天。补算不需要后台常驻，也不会请求模型。有新故事时，她们会挑一件，等手头的事情忙完再讲给你听。

## ✨ 功能特性

### 住在同一屋檐下

- 一层四个房间，窗边书房、客厅、餐厨和卧室。晚霞会退去，夜里有人走进房间，灯会亮起来。墙壁会挡住视线。
- 小玲有时会替晚睡的小奈留一盏灯。第二天，可能是小奈先起床煎蛋。她们之间的默契和你与她们的默契分别记录。
- 搬动餐桌时，椅子、吊灯和用餐位置会跟着走。保存前检查通道，保存后重新找路。原来的单间在「工坊与实验室 → 室内工坊」。

### 聊天、角色与心织

- 从主菜单进入 **我的旅程**，可以自由聊天、使用语音，查看心织记忆网络。角色的主动消息、生活状态和日程由本地 Companion Core 管理。
- [心织](godot/docs/HeartloomMemory.md)按世界时间整理对话，区分亲历和转述，支持回忆、修订旧事实和整理长期摘要。配置相应服务后，还可用语义向量和重排序补充本地关键词检索。
- [角色注册表](companion-core/config/roles.example.json)与 Markdown 人设可以编辑。角色工坊支持预览表情和动作，2D 舞台支持分层立绘和可选 Live2D 适配器，需自备扩展和模型。
- 语音输入支持 OpenAI 兼容转写或 Open-LLM-VTuber ASR。语音输出支持 GPT-SoVITS 和 OpenAI 兼容语音服务，另有 [Voicebox 接入说明](godot/docs/VoiceboxIntegration.md)。

## 🏗️ 架构设计

| 哪一部分 | 它负责什么 |
| --- | --- |
| [Godot 4.7 双人小家](godot/scenes/SharedHome/) | 本地规则安排作息、寻路、家务和故事。按旅程单独保存小家手记、家具、库存与关系。 |
| [Companion Core](companion-core/README.md) | Python 本地服务，负责旅程对话、角色日程、语音、知识库和心织。记忆与知识库存入本机 SQLite。 |
| [小家对话](godot/scenes/SharedHome/HomeDialogue.gd) | 默认使用本地台词。开启模型后，早餐、喝茶、窗边和点心时间的部分对话由两人轮流生成，第二人听见第一句再回答。按 `F8` 看最近一句的来源、请求次数和回退原因。 |

**过了几天，她们又看见了那片红叶。** 小玲记得替小奈夹住书页，小奈记得自己回来翻书的那一刻。后来再看见那枚书签，她们可能会聊起叶柄旁的两只小脚印。聊完，小奈又去读书了。连接本机核心后，早餐、家务、个人兴趣和一起翻相册等经历都会按旅程、按角色写进心织。选择本地台词也可以看到这些回忆。

开启模型后，看见风铃也可能想起以前跳针的唱片。每天最多尝试一轮自由联想。先开口的人可以选择沉默，也能从最多 12 条经心织核对的共同经历中挑一条。另一人接着说，两人各选下一件想做的事。按 `K` 查看最近一次联想。

主用或备用服务可能收到人设、心情、活动、关系、眼前物件、相关小家经历和对方刚说的一句。模型轮次至少间隔 45 秒。服务失败时她们可以继续日常活动。小家只保存近期对白的去重指纹和联想的日期与编号。

存档保存在本机。模型可以选本地运行的服务，也可以使用自己配置的远程服务。启用远程对话、语音、视觉或检索时，相应请求内容会发送给所选服务，可能产生费用。Windows 下的模型密钥由 DPAPI 保护，请勿把个人配置、密钥或存档附在反馈里。

## 🎭 内置示例角色

- **小玲（春日铃音）** 习惯用一句轻轻的吐槽表达关心。她会去洗衣服，也会在小奈读到一半的书里放一片红叶。
- **小奈（白濑雪奈）** 说着再读一页，常常就读到了深夜。她会把洗好的衣服抱到窗边晾起来。
- **汐汐** 说话轻，喜欢用海边的事物打比方。她在角色注册表和 3D 探索场景中，双人小家目前由小玲和小奈居住。

## 🗺️ 路线图

| 进度 | 范围 |
| --- | --- |
| 已可体验 | 双人小家、单间工坊、多旅程存档、角色工坊预览、3D 探索、生活实验室、对话与心织。 |
| 正在打磨 | 初次试玩流程、角色美术与素材替换、故障恢复，以及一段能连续体验的日常。 |
| 规划中 | 可视化角色创作、基于 GridMap 的地形编辑、Steam 创意工坊、更多住户与住宅分享。 |
| 远期构想 | 带她们出门逛小镇、在手机上接到她们的实时来电、VR 探访。 |

## 🚀 快速开始

有 Windows 试玩包时，完整解压后双击 `SpringHaven.exe`。从源码运行需要 Windows 10/11、Godot 4.7 标准版和 Python 3.11 或更高版本。在当前源码根目录运行以下 PowerShell 命令。

```powershell
py -3 -m venv companion-core\.venv
.\companion-core\.venv\Scripts\python.exe -m pip install -e .\companion-core
```

用 Godot 导入 `godot/project.godot`，等待资源导入完成后按 `F5`。也可以双击根目录的 `运行游戏.cmd`，找不到引擎时先把 `GODOT_BIN` 指向 Godot 可执行文件。

游戏会尝试启动本地 Companion Core。想自由聊天时，可从「初见引导」的「配置或测试模型」或主菜单「游戏设置」接入兼容服务。更多步骤见[试玩指引](TESTER-GUIDE.zh-CN.md)。

## 🤝 参与贡献

我们欢迎任何形式的贡献！春日庭院目前处于 **Alpha** 阶段，正在快速演进中。

1. 查看 [Issues](https://github.com/AuroraEvelynAria/Spring-Haven/issues) 中带 `good-first-issue` 标签的任务
2. 在 Issue 下留言，或提交新的 Issue 描述你的改动
3. 确保代码通过现有测试
4. 遵循 PEP8（Python）和 GDScript 代码风格规范


> 贡献许可和 DCO 签署方式见 [CONTRIBUTING.md](CONTRIBUTING.md)。涉及架构设计，请先开 Issue 讨论。

---

## ⚠️ 关于成人内容

**春日庭院不包含、也无意设计成人/NSFW 内容。**

这不只是理念——它由应用本身强制保证。成人内容生成功能已在**应用层被彻底移除**：不存在任何设置、按钮或提示词可以重新启用它。运行时对每一次请求都施加全年龄向内容策略，互动动作也被限定为一份固定的保守白名单。

本项目聚焦于：

- 有意义的陪伴与情感连接

- 创造性的角色表达

- 真正“活着”的 AI 角色


所有互动内容均为健康、全年龄向。任何违反此原则的内容将不被支持。

---

## 🛠️ 开发

### 仓库结构

- `godot/`：Godot 4.7 游戏本体、UI、模拟、存档与 3D 场景
- `companion-core/`：本地 HTTP 运行时、心织记忆、RAG 与供应商层
- `tools/Build-Playable.ps1`：可重复的 Windows 试玩打包脚本

### 构建 Windows 试玩包

安装 Godot 4.7 导出模板后运行：

```powershell
.\tools\Build-Playable.ps1 `
  -GodotExecutable "C:\path\to\Godot_v4.7-stable_win64.exe" `
  -InstallBuildDependencies `
  -CreateArchive
```

产物输出到 `build/SpringHavenPlaytest/`——包含 Godot 游戏与独立的 `spring-haven-core.exe`。本地数据库、密钥、导入的知识与无分发许可的占位模型都会被构建的发行守卫拒绝。

### 实现文档

- [项目构想与进度](PROJECT.zh-CN.md) · [双人小家操作与测试](INDOOR_ROOM_MVP_HANDOFF.md) · [更新记录](CHANGELOG.md)
- [DeepWiki](https://deepwiki.com/AuroraEvelynAria/Spring-Haven)——本仓库的 AI 生成百科：可浏览代码文档，或直接用自然语言提问
- [Companion Core](companion-core/README.md) *(English)*——本地运行时、供应商层与内容策略
- [架构](godot/docs/CompanionCoreArchitecture.md)——客户端与运行时如何通信
- [心织](godot/docs/HeartloomMemory.md)——记忆引擎
- [旅程存档](godot/docs/JourneySaves.md)——存档槽行为与恢复边界
- [表现层架构](godot/docs/PresentationArchitecture.md)——一套角色核心贯穿 2D/Live2D/3D
- [Voicebox 集成](godot/docs/VoiceboxIntegration.md) *(English)*——语音服务器配置与桌面端限制

---

## 📄 许可证

本仓库的第一方 Godot 客户端、Companion Core 与心织记忆软件采用 [GNU AGPL v3.0 或更高版本（`AGPL-3.0-or-later`）](LICENSE)，允许商用。分发软件（包括未修改的二进制），或让用户通过网络与修改版交互时，须遵守适用的源码提供义务；不要求向上游提交 PR。

`v0.6.0` 等旧版本已经授予的 [MIT](LICENSE-MIT) 权利保持有效，具体适用范围见[许可证迁移说明](LICENSE-CHANGE.md)。

原以 CC BY-NC 4.0 提供的项目自有独立素材维持原条款。第三方材料保留各自许可，分发素材前请查阅[第三方许可清单](THIRD-PARTY-NOTICES.md)。代码的商用许可不延伸到单独授权的素材。

## No Claude · 仓库规则

**根据[仓库规则](NO-CLAUDE.md)，任何人参与本仓库协作时都不得使用 Anthropic 的模型、智能体或爬虫。** 个人使用 Claude、Claude Code 或通过第三方工具调用 Anthropic 模型参与协作也在禁止范围内。维护者拒收由这些工具生成或协助完成的贡献。详见[智能体指令](AGENTS.md)和[贡献指南](CONTRIBUTING.md)。本规则不向 AGPL 添加许可条件。

---

<div align="center"> <sub>☕ 由 <a href="https://github.com/AuroraEvelynAria">NachoNeko</a> 构建</sub> </div>
