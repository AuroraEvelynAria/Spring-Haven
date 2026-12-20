# Contributing to Spring Haven / 参与春日庭院开发

Open an issue first for architectural changes. Keep pull requests focused, follow the existing Python or GDScript style, and run the relevant tests. Never include real saves, chat logs, knowledge bases, keys, or local assets in a commit.

架构改动请先开 Issue。PR 尽量只处理一个主题，遵循现有 Python 或 GDScript 风格，并运行相关测试。不要把真实存档、聊天记录、知识库、密钥或本地素材放入提交。

## No Claude · Repository policy / 仓库规则

Do not use Claude, Claude Code, or other Anthropic models or agents when contributing to this repository, including through third-party tools. Maintainers reject contributions prepared with their assistance, including issues and reviews. Check the [No Claude policy](NO-CLAUDE.md) before starting.

向本仓库贡献时，禁止使用 Claude、Claude Code 或其他 Anthropic 模型及智能体，包括通过第三方工具间接使用。维护者拒收由这些工具协助完成的贡献，包括 Issue 和评审意见。开始前请阅读 [No Claude 仓库规则](NO-CLAUDE.md)。

## Contribution license / 贡献许可

By submitting an original contribution for inclusion, you offer it under the license applicable to the material you are contributing to: **`AGPL-3.0-or-later` for first-party software**. See [LICENSE-CHANGE.md](LICENSE-CHANGE.md) for separate terms on documentation and assets. If a path mixes licenses or you are unsure which terms apply, discuss it before submitting. For third-party material, identify the source, version, license, and redistribution terms in the PR and preserve the original notices. Do not submit material you do not have the right to contribute.

提交原创贡献供项目纳入，即表示你按对应内容的许可提供这份贡献：**第一方软件使用 `AGPL-3.0-or-later`**。文档和素材的独立条款见 [许可范围](LICENSE-CHANGE.md)。遇到混合许可或不确定的内容，请先沟通。第三方材料须在 PR 中说明来源、版本、许可和再分发条件，并保留原始通知。请勿提交无权贡献的材料。

## Developer Certificate of Origin (DCO) / 开发者来源声明

Sign off each contribution commit with the name and email you use for Git:

每笔贡献提交都请使用自己的 Git 姓名和邮箱签署：

```sh
git commit -s -m "Describe the change"
```

The `Signed-off-by` trailer certifies the [Developer Certificate of Origin 1.1](https://developercertificate.org/). It is not a cryptographic signature, a transfer of copyright, or permission for the project to offer your contribution under unrelated terms. The sign-off does not replace checking third-party permissions.

`Signed-off-by` 表示你确认 [DCO 1.1](https://developercertificate.org/) 声明。它不是密码学签名、版权转让或允许项目另行授权的 CLA，也不能替代第三方许可核查。
