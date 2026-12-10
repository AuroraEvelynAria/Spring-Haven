# 许可证迁移 / License migration

Spring Haven 的第一方软件在采用本许可声明的版本中使用 **GNU Affero General Public License v3.0 or later（`AGPL-3.0-or-later`）**。完整原文见 [LICENSE](LICENSE)，版权声明见 [NOTICE](NOTICE)。

The first-party software in Spring Haven versions that adopt this notice is licensed under **`AGPL-3.0-or-later`**. See [LICENSE](LICENSE) for the full text and [NOTICE](NOTICE) for the copyright notice.

## 适用范围 / Scope

| 内容 / Material | 许可 / License |
| --- | --- |
| 项目有权授权的 Companion Core（含 Heartloom）：`companion-core/src/`、`migrations/`、`tests/`、`tools/`，以及运行和构建所需的第一方配置与示例 / First-party Core software, migrations, tests, tooling, and the project-owned runtime and build configuration and examples | `AGPL-3.0-or-later`。独立角色文案、提示词和剧情内容不因放在 `companion-core/config/` 就视为程序 / Standalone personas, prompts, and narrative content in `companion-core/config/` are not software merely by location. |
| 项目有权授权的 Godot 程序：`godot/scripts/`、`scenes/`、`shaders/`、`tools/`，以及第一方主题、场景配置、发行守卫和仓库根目录的构建／启动工具 / First-party Godot code, themes, scene and project configuration, release guard, and repository build and launch tools | `AGPL-3.0-or-later`。许可不延伸到这些文件所引用的独立素材 / This does not relicense independent assets referenced by these files. |
| 独立文档与其他原先以 MIT 授权、未迁移的第一方材料 / Standalone documentation and other first-party material originally offered under MIT and not migrated | 继续适用 [MIT](LICENSE-MIT)，另有明确许可的除外。本次没有把独立文档改为 CC BY 4.0 / MIT unless separately marked; this migration does not switch standalone docs to CC BY 4.0. |
| 已按 CC BY-NC 4.0 授权的项目自有独立美术、音频和模型 / Project-owned standalone art, audio, and models already offered under CC BY-NC 4.0 | 保持 [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/)，未改为 CC BY 或 CC0 / Unchanged; not relicensed as CC BY or CC0. |
| 第三方代码、素材、模型、外部服务、用户内容和权利未确认的材料 / Third-party components, services, user content, and materials with unverified rights | 不由本次迁移授权；保留相应的权利与原始条款。见 [第三方清单](THIRD-PARTY-NOTICES.md) / Not granted rights by this change; see the [third-party inventory](THIRD-PARTY-NOTICES.md). |

仅在项目有权授权的范围内适用上述许可；文件明示的第三方许可与版权声明保留。对独立素材的条款不是对 AGPL 代码的额外限制。若素材的权利未核实，不能把仓库中的路径或引用当作使用许可。/ These grants extend only to rights the project can license. Explicit third-party terms and notices remain in place. Terms for independent assets are not additional restrictions on AGPL-covered code; a path or reference is not proof of permission.

## 历史版本 / Historical versions

迁移前的主线快照是 `efe1832c9b6b4f4c537f6bfbe8431f5a5c925546`；已打标签的 `v0.6.0`（`76a9f31`）也包含原 MIT 文本。可在这些 Git 引用中查看原 `LICENSE`，或查看本树保留的 [LICENSE-MIT](LICENSE-MIT)。已经按 MIT 发布的代码仍可按其原授权使用，无需接受新条款才能继续行使旧授权。第三方材料的条款不因版本迁移而改变。

The pre-migration mainline snapshot is `efe1832c9b6b4f4c537f6bfbe8431f5a5c925546`; the existing tag `v0.6.0` (`76a9f31`) also contains the original MIT text. See `LICENSE` at those Git refs or the preserved [LICENSE-MIT](LICENSE-MIT) here. Previously granted MIT permissions remain available for the copies to which they applied. This change does not alter third-party terms or rewrite old releases.

## 商业使用和源码义务 / Commercial use and source obligations

- **商业使用可以。** 分发受 AGPL 覆盖的软件时，即使未修改，也要遵守相应的分发条款；分发二进制时，应以许可证第 6 条允许的方式提供对应源码。若分发受 AGPL 覆盖的修改版，还要遵守适用的修改版条款。单独的非商业素材不能据此商用。 / **Commercial use is allowed.** When you distribute covered software, modified or not, comply with the applicable conveyance terms, including a permitted method of providing Corresponding Source for binaries under section 6. Separate noncommercial assets do not gain commercial-use permission.
- **网络交互。** 如果你修改了程序，且你的版本支持远程网络交互，第 13 条要求向所有通过网络与该版本交互的用户显著提供从网络服务器免费获取该版本对应源码的机会。这不是向上游交 PR 的义务，也不意味着仅用 HTTP 接口互操作就自动把独立程序纳入 AGPL。 / **Remote interaction.** If you modify the program and your version supports remote network interaction, section 13 requires a prominent offer to all users who interact with it remotely to receive its Corresponding Source from a network server at no charge. No upstream pull request is required. Merely communicating over HTTP does not, by itself, establish that separate software is covered.

## 对外二进制发布前 / Before a public binary release

- 从已确认权属的干净、固定源码快照构建，记录确切提交；不得加入开发机存档、密钥、私有素材或本地知识库，也不要使用 `-IncludeLocalKnowledge`。 / Build from a clean, rights-reviewed source snapshot, record the exact commit, and do not include private data, API keys, local-only assets, or developer knowledge (`-IncludeLocalKnowledge`).
- 现有 [Windows 打包脚本](tools/Build-Playable.ps1) 生成 Godot 二进制、PCK 和 Companion Core EXE，但未自动备齐许可文件或对应源码。发布时随包附上适用的 `LICENSE`、`NOTICE` 和完整第三方通知，并按 AGPL 提供与实际二进制一致的对应源码（包括所需构建脚本）。把源码获取方式写入发行页或 [试玩说明](PLAYTEST_README.txt)，不能只链接到持续变化的 `main`。 / The current packager does not automatically stage all required notices or Corresponding Source. Ship the applicable license, notices, and complete third-party terms, and provide the Corresponding Source for the actual build as required by the AGPL, including relevant build scripts. Document access in the release or playtest notes; a moving `main` link is not enough.
- 核对实际压缩包、PCK、Godot 导出模板、冻结的 Python 依赖和随包原生组件；处理 [第三方清单](THIRD-PARTY-NOTICES.md) 的待核查项。Git 忽略不是 Godot 导出排除规则。 / Inspect the actual archive, PCK, engine template, frozen Python dependencies, and bundled native components; resolve the items in the [third-party inventory](THIRD-PARTY-NOTICES.md). A Git ignore rule is not an export exclusion.
