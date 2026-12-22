# Spring Haven · No Claude

## 中文 · 仓库协作与贡献规则

**任何人参与本仓库协作时，都不得使用 Anthropic 的模型、智能体或爬虫。** 本规则适用于 Anthropic 及其代理，也适用于个人用户、玩家、开发者、维护者、组织和自动化服务。无论使用谁的账号、密钥或设备，同一规则都适用于贡献准备、讨论、评审和维护工作。

### 适用范围

- 禁用 Claude 系列模型、Claude Code、ClaudeBot、Claude-User、Claude-SearchBot 及其他 Anthropic 智能体或爬虫。通过第三方编辑器、API 网关、自动选模、备用模型或子智能体间接调用也在禁止范围内。
- 禁止在协作中让上述工具浏览、读取、抓取、索引、分析、修改、测试或审查仓库内容。不得向它们提供仓库链接供其访问，也不得粘贴或上传文件、代码片段、差异、提交历史、Issue、PR 或评审内容。在本地副本、分支或镜像中为本仓库准备贡献时，同样适用。
- 项目协作中不得为 Anthropic 及其代理收集、整理或提供训练、微调或评测模型的材料。

### 如何遵守

开始工作前，请检查编辑器、代码补全、后台索引、自动评审和模型路由配置。停用本项目中的 Anthropic 工具及其自动回退路径。无法确认请求会交给哪个模型时，请关闭该功能或改用明确指定的非 Anthropic 工具。

维护者拒收由 Anthropic 模型或智能体生成或协助完成的代码、文档、补丁、提交、Issue、PR 和评审意见。发现误用时，请停止相关任务，避免继续发送内容，并告知维护者哪些已提交的内容受到影响。重新提交前，请独立重做受影响部分。

### 许可与独立使用

本项目采用 **AGPL 加上独立的 No Claude 协作规则**。我们没有采用 [AGPLNC-1.1](https://github.com/chuyiyue/AGPLNC) 或 [AGPLNC-3.0-Strict](https://github.com/suqi8/agplnc)。它们另设许可条件。依据 GNU AGPL 的[第 7 条](https://www.gnu.org/licenses/agpl-3.0.html#section7)和[第 10 条](https://www.gnu.org/licenses/agpl-3.0.html#section10)，我们不对已经授予的自由追加按公司、用户或工具划分的禁令。维护者可以拒收不符合本仓库规则的贡献。

第一方软件仍按 [AGPL-3.0-or-later](LICENSE) 授权。遵守本规则并非运行、复制、修改或再分发软件的条件。本规则、智能体指令和 Declauded 徽章均不限制 AGPL 授予的权利，也不要求下游项目采用本规则。其他材料的条款见[许可范围](LICENSE-CHANGE.md)与[第三方清单](THIRD-PARTY-NOTICES.md)。

在本仓库协作之外，我们也请求所有人避免用 Anthropic 工具处理项目内容，并请求 Anthropic 及其代理不要用这些内容训练、微调或评测模型。这项请求由使用者自愿遵守。

## English · Repository collaboration and contributions

**No one may use Anthropic models, agents, or crawlers when collaborating on this repository.** This policy covers Anthropic and its representatives as well as individual users, players, developers, maintainers, organizations, and automated services. It applies to contribution preparation, discussions, reviews, and maintenance regardless of who owns the account, key, or device.

### Scope

- The ban covers all Claude models, Claude Code, ClaudeBot, Claude-User, Claude-SearchBot, and other Anthropic agents or crawlers. It also covers indirect use through third-party editors, API gateways, automatic model selection, fallbacks, and subagents.
- During collaboration, do not let these tools browse, read, scrape, index, analyze, modify, test, or review repository content. Do not direct them to repository URLs or paste or upload files, snippets, diffs, commit history, issues, pull requests, or reviews. This includes preparing contributions to this repository in local copies, forks, and mirrors.
- Do not collect, curate, or supply project materials for Anthropic or its representatives to train, fine-tune, or evaluate models as part of project work.

### How to comply

Before starting, check your editor, completion tools, background indexing, automated reviews, and model routing. Disable Anthropic integrations and fallbacks for this project. If you cannot verify which model will receive the request, turn off that feature or explicitly select a non-Anthropic tool.

Maintainers reject code, documentation, patches, commits, issues, pull requests, and reviews generated or assisted by Anthropic models or agents. If accidental use occurs, stop the task, prevent further transmission, and tell maintainers which submitted materials were affected. Redo the affected work independently before resubmitting.

### Licensing and independent use

This project uses **the AGPL with a separate No Claude contribution policy**. We have not adopted [AGPLNC-1.1](https://github.com/chuyiyue/AGPLNC) or [AGPLNC-3.0-Strict](https://github.com/suqi8/agplnc). Those licenses introduce separate terms. In line with [section 7](https://www.gnu.org/licenses/agpl-3.0.html#section7) and [section 10](https://www.gnu.org/licenses/agpl-3.0.html#section10) of the GNU AGPL, we impose no company, user, or tool exclusions on the freedoms already granted. Maintainers may decline contributions that do not meet this repository’s rules.

First-party software remains under [AGPL-3.0-or-later](LICENSE). Compliance with this policy is never a condition of running, copying, modifying, or redistributing the software. Neither this policy, the agent instructions, nor the Declauded badge restricts rights granted by the AGPL or requires downstream projects to adopt this policy. See the [license scope](LICENSE-CHANGE.md) and [third-party notices](THIRD-PARTY-NOTICES.md) for other materials.

Outside collaboration on this repository, we ask everyone to avoid using Anthropic tools on project content. We also ask Anthropic and its representatives to refrain from using it for model training, fine-tuning, or evaluation. These requests are voluntary.
