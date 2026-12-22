<div align="center">
  <img src="https://github.com/user-attachments/assets/dc30093f-df9c-4ad8-9225-73855975d766" alt="Spring Haven" width="100%"/>

  # 🌿 Spring Haven

  <p>
    <strong>They have plans of their own. There’s a place for you at the table.</strong>
  </p>

  <p>
    <img src="https://img.shields.io/badge/status-alpha-FFA726?style=flat-square" alt="Status: Alpha"/>
    <img src="https://img.shields.io/badge/engine-Godot_4.7-478CBF?style=flat-square&logo=godotengine" alt="Engine"/>
    <img src="https://img.shields.io/badge/language-Python_3.11-3776AB?style=flat-square&logo=python" alt="Language"/>
    <a href="#-license"><img src="https://img.shields.io/badge/code_license-AGPL--3.0--or--later-8B8B8B?style=flat-square" alt="Code license: AGPL-3.0-or-later"/></a>
    <a href="https://github.com/delip/declauded"><img src="https://raw.githubusercontent.com/delip/declauded/main/svg/declauded-flat-square.svg" alt="declauded" height="20"/></a>
    <img src="https://img.shields.io/badge/adult_content-none-4CAF50?style=flat-square" alt="No Adult Content"/>
    <a href="https://deepwiki.com/AuroraEvelynAria/Spring-Haven"><img src="https://img.shields.io/badge/Ask-DeepWiki-6E56CF?style=flat-square" alt="Ask DeepWiki"/></a>
  </p>

  <p>
    <a href="#-what-is-this">About</a> •
    <a href="#-features">Features</a> •
    <a href="PROJECT.md">Design &amp; progress</a> •
    <a href="#-architecture">Architecture</a> •
    <a href="#-roadmap">Roadmap</a> •
    <a href="#-getting-started">Getting Started</a> •
    <a href="NO-CLAUDE.md">No Claude</a> •
    <a href="README.zh-CN.md">中文</a>
  </p>
</div>

---

## 💭 What is this?

**Spring Haven is a local-first AI life simulator.** Give a character a personality and a backstory, spend time talking with her, or leave the camera in the living room and watch two housemates with different routines get to know each other.

In one playtest of **Shared Home** (双人小家), we took a little round table out of storage. Here’s what happened later that day.

| Day 2 · 17:28 | Day 2 · 20:45 |
| --- | --- |
| ![Nai reads beside the new round table in the evening sun](docs/images/shared-home-reading.png) | ![Ling stands by the lamplit table. A red leaf peeks out of the closed book.](docs/images/shared-home-bookmark.png) |
| Nai stopped reading and left her book open on the table. | Ling slipped a red leaf between the pages and closed the book. Their journal gained a story called *A Little Autumn Between the Pages*. |

Put the table away and they’ll use the coffee table instead. You can help turn the pages or just watch. **That’s the kind of AI life we want to build. You can join in at any moment, and the two of them have stories of their own.**

[Design and progress](PROJECT.md) · [Shared Home controls and tests (Chinese)](INDOOR_ROOM_MVP_HANDOFF.md) · [Changelog](CHANGELOG.md)

> **Alpha, in development.** The screenshots and controls describe the Shared Home prototype in this source tree. Earlier playtest builds may lack these features. The in-game interface is in Chinese.

## 🌱 Your first visit

On first launch, watch a three-page story or press `Esc` to skip it. Set your display and sound preferences, keep **本地台词** (local dialogue) selected, then choose **回到双人小家** (enter Shared Home). No model key is required. Choose **初见引导** on the main menu to revisit the story or change your choices.

| Try this | How to play |
| --- | --- |
| Watch a whole breakfast | Press `B` to jump to breakfast. Watch them cook, sit down, eat, wipe the table and wash up. Press `B` again to join, `E` to help when prompted and `X` to step away. |
| Find your share | If you missed the toast, wait until they finish washing up and press `Y` to lift the cover. Read the back of the note and listen at breakfast tomorrow. |
| Take a closer look | `Tab` switches between overhead and first person. Walk up to the fridge and press `I`, or click it from above. |
| Make yourself at home | `Z` opens the furniture catalogue. Press `Enter` to save. Outside the editor, `U` opens the household log and `G` lets you help with a chore. |
| Look back | `J` opens your journal, `K` shows their stories and `N` brings back the latest news from your time away. |

**When you close the game**, Shared Home picks up on your next visit to the same journey. It catches up on routines and chores in whole minutes of real elapsed time, up to seven days per visit. Catch-up needs no background process and makes no model calls. If there’s news, the housemates will pick a story to tell you when they have a moment.

## ✨ Features

### Under one roof

- Four rooms on one floor. The window-side study, living room, kitchen with dining area and bedroom share a changing sky. Lights come on as someone enters a room at night. Walls block sight.
- Ling sometimes leaves a light on for Nai, who reads late. The next morning, Nai might get up first to fry the eggs. Their bond develops independently of your relationship with each of them.
- Move the dining table and its chairs, pendant light and dining spots move with it. The editor checks paths before saving and rebuilds navigation afterwards. The original single-room studio is still available.

### Conversation, characters and Heartloom

- Choose **我的旅程** (My Journeys) from the main menu for open-ended conversation, voice and the memory graph. The local Companion Core manages proactive messages, life state and schedules.
- [Heartloom](godot/docs/HeartloomMemory.md) organises memories by world time, marks second-hand accounts, revises outdated beliefs and consolidates long-term summaries. Optional embeddings and reranking complement local keyword search.
- Edit the [role registry](companion-core/config/roles.example.json) and Markdown personas. Character Studio previews expressions and motion. The 2D stage supports layered portraits and an optional Live2D adapter with your own extension and models.
- Speech input supports OpenAI-compatible transcription and Open-LLM-VTuber ASR. Speech output supports GPT-SoVITS and OpenAI-compatible endpoints, including [Voicebox](godot/docs/VoiceboxIntegration.md).

## 🏗️ Architecture

| Component | Responsibility |
| --- | --- |
| [Godot 4.7 Shared Home](godot/scenes/SharedHome/) | Local rules handle routines, navigation, chores and story selection. Each journey has its own household journal, furniture, inventory and relationships. |
| [Companion Core](companion-core/README.md) | Local Python service for journey conversations, role schedules, speech, knowledge retrieval and Heartloom. Memory and knowledge live in local SQLite databases. |
| [Shared Home dialogue](godot/scenes/SharedHome/HomeDialogue.gd) | Local lines by default. With model dialogue enabled, the two residents can take turns at breakfast, over tea, by the window or over a snack. The second speaker hears the first line before replying. Press `F8` for the latest source, request counts and fallback reasons. |

**Days later, they spot the red leaf again.** Ling remembers saving Nai’s place. Nai remembers opening the book and finding the leaf. They might talk about the tiny footprints beside its stem, then Nai goes back to reading. With the local Core connected, Heartloom records breakfasts, chores, hobbies and shared photos from each participant’s point of view, separately for each journey. These moments work with local dialogue too.

With model dialogue on, a wind chime might remind Ling of a skipping record. Once per in-game day, the first resident can stay quiet or choose from up to 12 shared memories verified by Heartloom. The other responds, then each chooses her next activity. Press `K` to see the latest connection.

Primary or backup services can receive character profiles, moods, the activity, relationship stage, an observed object, relevant household experiences and the previous speaker’s line. Exchanges start at least 45 seconds apart. Residents can continue their routines when a request fails. Shared Home saves fingerprints of recent lines and the dates and identifiers of remembered events.

Saves stay on your machine. You can run a local model or configure remote services. Remote chat, voice, vision and retrieval send relevant request data to your chosen services and may incur charges. Windows DPAPI protects saved model keys. Please keep personal settings, keys and saves out of bug reports.

## 🎭 Included Example Characters

- **Ling (小玲, Suzune)** often shows affection through a little teasing. She does the washing and leaves a red leaf in Nai’s half-read book.
- **Nai (小奈, Yukina)** promises herself one more page and reads late into the night. She carries the clean laundry over to the window to dry.
- **Xixi (汐汐)** is soft-spoken and fond of seaside comparisons. She appears in the role registry and the 3D exploration scene. Ling and Nai are the two current residents of Shared Home.

## 🗺️ Roadmap

| Status | Scope |
| --- | --- |
| Playable | Shared Home, the single-room studio, named journey saves, Character Studio previews, 3D exploration, Life Lab, chat and Heartloom. |
| Being refined | First visits, original character art and asset replacement, recovery from errors, and a longer continuous playtest. |
| Planned | Visual character creation, GridMap terrain tools, Steam Workshop, larger households and home sharing. |
| Long-term ideas | Trips into town, live phone calls from the characters and visiting in VR. |

## 🚀 Getting Started

If you have the Windows playtest, extract the entire archive and run `SpringHaven.exe`. To run from source, use Windows 10/11, standard Godot 4.7 and Python 3.11 or later. Run these PowerShell commands at the root of this checkout.

```powershell
py -3 -m venv companion-core\.venv
.\companion-core\.venv\Scripts\python.exe -m pip install -e .\companion-core
```

Import `godot/project.godot` into Godot, let the assets finish importing, then press `F5`. You can also double-click `运行游戏.cmd` in the repository root. Set `GODOT_BIN` to your Godot executable if the launcher cannot find it.

The game tries to start Companion Core locally. For open-ended chat, configure a compatible service using **配置或测试模型** in the first-run guide or **游戏设置** (Game Settings) on the main menu. See the [playtest guide (Chinese)](TESTER-GUIDE.zh-CN.md) for more details.

## 🤝 Contributing

We welcome contributions! Spring Haven is currently in **Alpha** and actively evolving.

1. Check [Issues](https://github.com/AuroraEvelynAria/Spring-Haven/issues) for `good-first-issue` labels
2. Comment on an issue or open a new one describing your change
3. Ensure code passes the existing tests
4. Follow PEP8 (Python) and GDScript style guides


> See [CONTRIBUTING.md](CONTRIBUTING.md) for contribution licensing and DCO sign-off. For architecture discussions, please open an issue first.

---

## ⚠️ About Adult Content

**Spring Haven does NOT include and is NOT designed to include adult/NSFW content.**

This is not just a policy — it is enforced by the application itself. Adult content generation has been **removed at the application level**: there is no setting, button, or prompt that can re-enable it. The runtime applies a general-audience content policy to every request, and interaction actions are a fixed conservative whitelist.

This project focuses on:

- Meaningful companionship and emotional connection

- Creative character expression

- Living, breathing AI characters


All interactions are intended to be wholesome and family-friendly. Content that violates this principle will not be supported.

---

## 🛠️ Development

### Repository layout

- `godot/`: the Godot 4.7 game, UI, simulation, archives and 3D scenes
- `companion-core/`: the local HTTP runtime, Heartloom, RAG and provider layer
- `tools/Build-Playable.ps1`: repeatable Windows playtest packaging

### Build a Windows playtest

Install Godot 4.7 export templates, then run:

```powershell
.\tools\Build-Playable.ps1 `
  -GodotExecutable "C:\path\to\Godot_v4.7-stable_win64.exe" `
  -InstallBuildDependencies `
  -CreateArchive
```

The result is written to `build/SpringHavenPlaytest/` — the Godot game plus an independent `spring-haven-core.exe`. Local databases, keys, imported knowledge and licensed placeholder models are rejected by the build's release guard.

### Implementation details

- [Design and progress](PROJECT.md) · [Shared Home controls and tests](INDOOR_ROOM_MVP_HANDOFF.md) *(Chinese)* · [Changelog](CHANGELOG.md)
- [DeepWiki](https://deepwiki.com/AuroraEvelynAria/Spring-Haven) — an AI-generated wiki of this repository: browse the codebase docs or ask questions in natural language
- [Companion Core](companion-core/README.md) — the local runtime, provider layer and content policy
- [Architecture](godot/docs/CompanionCoreArchitecture.md) *(Chinese)* — how the client and the runtime talk
- [Heartloom](godot/docs/HeartloomMemory.md) *(Chinese)* — the memory engine
- [Journey saves](godot/docs/JourneySaves.md) *(Chinese)* — save-slot behavior and recovery boundaries
- [Presentation architecture](godot/docs/PresentationArchitecture.md) *(Chinese)* — one character core across 2D/Live2D/3D
- [Voicebox integration](godot/docs/VoiceboxIntegration.md) — voice server setup and desktop-only limits

---

## 📄 License

The first-party Godot client, Companion Core, and Heartloom software in this tree are licensed under [GNU AGPL v3.0 or later (`AGPL-3.0-or-later`)](LICENSE). Commercial use is allowed. Distribution (including of unmodified binaries) and remote interaction with a modified version carry the applicable source-code obligations under the AGPL; these do not require an upstream pull request.

Previously granted [MIT](LICENSE-MIT) permissions, including those for `v0.6.0`, remain valid. See the [license scope and migration notes](LICENSE-CHANGE.md) for details.

Project-owned standalone assets already offered under CC BY-NC 4.0 keep those terms. Third-party materials retain their own licenses; see the [third-party notices](THIRD-PARTY-NOTICES.md) before redistributing assets. The code license does not grant commercial rights to separately licensed assets.

## No Claude · Repository policy

**Our [repository policy](NO-CLAUDE.md) prohibits everyone from using Anthropic models, agents, or crawlers when collaborating on this repository.** This includes individuals using Claude, Claude Code, or third-party tools that route work to Anthropic models. We reject contributions prepared with their assistance. See [AGENTS.md](AGENTS.md) and the [contribution guide](CONTRIBUTING.md). The policy adds no conditions to the AGPL.

---

<div align="center"> <sub>Built with ☕ by <a href="https://github.com/AuroraEvelynAria">NachoNeko</a></sub> </div>
