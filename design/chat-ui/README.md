# 聊天界面设计稿（HTML → Godot 流程）

用浏览器快速迭代聊天 UI 的观感，定稿后再移植进 Godot。
**对话内容全部为合成数据，不含任何真实存档信息。**

## 打开方式

- 方式一（已起好的本地服务）：打开 <http://127.0.0.1:8123/design/chat-ui/index.html>
- 方式二：直接双击 `index.html`（游戏字体通过相对路径 `../../godot/assets/fonts/` 加载，file:// 下同样生效；字体加载失败时会回退到楷体）

## 顶部工具条

| 控件 | 作用 |
|---|---|
| 变体 A / B / C | 三套聊天阅读层方案（见下） |
| 主题下拉 | amber / haru_night / graphite / haru，token 与 `ThemeManager.THEMES` 一致 |
| 宽度 1280/1024/720/460 | 预览 GameWorld 聊天区在不同窗口宽度下的表现 |
| 输入框 / 动作按钮 / 🎙️ | 可交互：发送走「发送中 → 已送达 → 打字指示 → 打字机回复」，动作按钮插入系统行 |

## 三个变体

- **A · 胶囊气泡（现状精修）**：对应当前 dashboard 的渲染——用户侧胶囊气泡（primary 9%），AI 侧「名字牌 + 5% 底板 + 3px 角色色缘条 + 17px 正文」。在保持现有结构的前提下修了层级与呼吸感（顶部渐隐、日期分隔、送达状态、打字指示）。
- **B · 信纸流（视觉小说）**：无气泡散文流，680px 居中阅读列，AI 正文 17px/行高 2.05，名字用角色色小字牌；用户消息以「……」引用式右对齐；输入区去玻璃、只留一条上边线。
- **C · 旧版复兴（双侧气泡）**：还原备份工程（`F:\SpringHeaven(Backup)`）里当年截图的样子——双侧圆角气泡 + 头像圆牌（🐾/🐇），气泡按角色色 11% 着色，用户侧 accent 10%。

## Token 对照（HTML ↔ ThemeManager.THEMES）

| CSS 变量 | Godot | 用途 |
|---|---|---|
| `--bg --primary --accent --text --secondary` | `data.bg / primary / accent / text / secondary` | 五个基础 token，逐字取自 THEMES |
| `--card` | `Color(1,1,1,0.055)`（浅色主题换 `Color(text,0.045)`） | 按钮/输入框底 |
| `--card-border` | `Color(1,1,1,0.12)` / 浅色 `Color(text,0.14)` | 描边 |
| `--plate` | `Color(data.text, 0.05 or 0.04)` | AI 底板（对应 `_add_message` 的 plate_alpha） |
| `--glass` | `_glass_material(data, 1.8)` | 输入区玻璃面板 |
| `--ling: #F5A97F` `--nai: #B8A6D9` | `ROLE_DATA.ling/nai.color` | 角色色，缘条/名字/头像 |

## 定稿后的移植面（GameWorld.gd）

- `_add_message`：按定稿变体重排用户/AI 消息节点；**保持 `_chat_list`、`_chat_input`、`_send_button`、`_message_nodes` 等诊断依赖的字段名不变**。
- `_build_input_area`：仅动样式（StyleBox/字号/间距），不动 `_apply_action`、语音、回复路由逻辑。
- 新增元素（日期分隔、打字指示、送达状态行）在 `_add_message` / `_add_system_message` 内实现，不改 `CompanionCore` 契约。
- 主题接入走 `ThemeMgr.get_current_theme_data()`，不硬编码色值。
