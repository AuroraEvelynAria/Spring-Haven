# 第三方许可与归属 / Third-party notices

This is an inventory of known components and review items, not an exhaustive bill of materials for a binary release. The project's [AGPL notice](NOTICE) does not replace upstream terms or grant rights to external assets or services.

本清单记录已识别的组件及待核查项，不是二进制发行包的完整物料清单。[项目许可](LICENSE-CHANGE.md) 不替代上游条款，也不为外部素材或服务授予权利。

## 已识别的随仓库文件 / Identified files in the source tree

| Component / 组件 | Licence and attribution / 许可与归属 |
| --- | --- |
| Lucide icon font and codepoint data: `godot/assets/fonts/lucide.ttf`, `lucide-codepoints.json` | ISC, Lucide Icons and Contributors; listed Feather-derived icons also carry MIT terms and Cole Bemis's notice. Preserve the full [upstream notices](godot/assets/fonts/LUCIDE-LICENSE.txt). The import commit `96d7593` records Lucide 1.76.0; check the actual font and map against upstream before bundling. |
| LXGW WenKai: `LXGWWenKai-Light.ttf`, `LXGWWenKai-Medium.ttf`, `LXGWWenKai-Regular.ttf`, `LXGWWenKaiMono-Regular.ttf` in `godot/assets/fonts/` | Embedded metadata identifies SIL Open Font License 1.1 and LXGW/Klee copyright notices. Obtain and include the complete upstream OFL and applicable copyright notices for these exact faces in distributed copies; this table does not replace them. [Upstream project](https://github.com/lxgw/LxgwWenKai). |

### 双人小家与室内工坊 / Shared home and indoor workshop

- `godot/assets/indoor_room/overcast_soil_4k.hdr` is [Overcast Soil](https://polyhaven.com/a/overcast_soil) by Sergej Majboroda, distributed by Poly Haven under [CC0 1.0](https://polyhaven.com/license).
- The 16 furniture models and textures in that folder were built for this project. See the [procedural generator](tools/blender_generate_indoor_room_furnishings.py) and [source manifest](godot/assets/indoor_room/furniture_sources.json) for the wardrobe shell and build details.
- The new title illustration at `godot/assets/shared_home/morning.png` was generated with OpenAI image generation for this project. The shared home uses procedural dolls and synthesised sound effects. Optional local character models, imported audio overrides and service credentials are excluded.

## 构建与可选集成 / Build and optional integrations

- **Godot Engine:** The project uses the external Godot engine; a Windows build uses a separately obtained export template. Preserve the applicable MIT license, copyright, and component notices for the actual engine and template build. The [Godot engine license page](https://godotengine.org/license/) links its license and third-party notices; this does not establish terms for the project icon below.
- **Python and tooling:** [The project manifest](companion-core/pyproject.toml) declares `aiohttp` and `pypdf`; the [lock file](companion-core/requirements.lock.txt) records the test environment. The [Windows packager](tools/Build-Playable.ps1) uses PyInstaller with the local environment. Verify the actual frozen artifacts (including the bootloader, Python/SQLite, and bundled dependencies) and include the notices, license texts, and any required source or offers that apply to those artifacts. A dependency declaration is not proof of what is in the package.
- **Model and voice providers:** References to providers, endpoints, or external models are integration instructions, not redistributions or re-licensing of those services, voices, or model weights. Check provider terms independently, including attribution for any enabled external data service.

## 尚未获确认的分发范围 / Redistribution items to clear before release

| Material / 材料 | Release treatment / 发布处理 |
| --- | --- |
| MMD/PMX placeholders, converted GLB files and associated textures | The [placeholder conversion report](godot/docs/ling_placeholder_conversion_report.md) documents provenance of the conversion, not permission to redistribute. Keep the source and derived assets out unless covered by a verified grant. |
| Living/dining bakes and room assets, including separate in-progress indoor assets | The [room lightmap report](godot/docs/living_dining_lightmap_report.md) records the bake workflow, not source, furniture, or texture rights. Review later indoor additions separately; do not include unverified assets. |
| Optional `gd_cubism`, Cubism Core/SDK, and Live2D sample models (e.g. `mao_pro`, `shizuku`) | These are separate components. MIT notices for shaders do not authorize redistribution of the SDK, native runtime, or models. Keep local copies out unless each applicable grant is verified. The first-party adapter is not a license for its optional dependencies. |
| [Godot logo icon](godot/icon.svg), [boot splash](godot/assets/boot_splash.png), and the web-hosted README banner | Document the source, rights, and notices for each, or replace with cleared material. For the Godot logo, separately verify applicable upstream licensing and branding terms. |

A `.gitignore` entry is not proof of export exclusion. Check the archive, PCK, and executable contents from a clean build. When in doubt, omit or replace uncleared assets; do not infer commercial rights from the project's code license.

`.gitignore` 不等同于导出排除。请在干净环境中构建，并核查压缩包、PCK 与可执行文件内容。来源授权不明的素材应排除或替换，不能从项目代码许可推断商用权利。
