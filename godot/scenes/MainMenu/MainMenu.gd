extends Control

const SETTINGS_SCENE := preload("res://scenes/Settings/SettingsPanel.tscn")
const SETTINGS_PANEL_SCRIPT := preload("res://scenes/Settings/SettingsPanel.gd")
const JOURNEY_LIBRARY_SCENE := preload("res://scenes/JourneyLibrary/JourneyLibraryPanel.tscn")
const Paper := preload("res://scripts/ui/MorningPaper.gd")
const WINDOW_CLIP_SHADER := preload("res://shaders/rounded_clip.gdshader")
const WINDOW_ROOM_SCRIPT := preload("res://scenes/Exploration/GrayboxRoom.gd")
const BUTTON_TWEEN_META := "_menu_button_tween"

## 晨光绘本主菜单。旅程与小家独立进入，旧的实时窗景仍可展开。
const TIER_MAIN := 0
const TIER_SECONDARY := 1
const TIER_QUIET := 2
const BUTTON_HEIGHTS := {TIER_MAIN: 55.0, TIER_SECONDARY: 39.0, TIER_QUIET: 38.0}

## 三枚「在家」签:她们仨就在里面。小玲的签色跟主题 primary 动态走。
const CHARACTER_NAMES := ["小玲", "小奈", "汐汐"]
const NAI_TAG_COLOR := Color(0.78, 0.86, 1.0)
const XIXI_TAG_COLOR := Color(0.494, 0.784, 0.910)

var _root_layout: MarginContainer
var _columns: HBoxContainer
var _window_card: PanelContainer
var _window_content: Control
var _window_viewport_container: SubViewportContainer
var _window_viewport: SubViewport
var _window_camera: Camera3D
var _window_sun: DirectionalLight3D
var _living_warm_light: OmniLight3D
var _dining_warm_light: OmniLight3D
var _window_fallback: TextureRect
var _home_tags: Array[PanelContainer] = []
var _home_tag_dots: Array[Panel] = []
var _home_tag_labels: Array[Label] = []
var _index: VBoxContainer
var _home_button: Button
var _window_button: Button
var _title: Label
var _subtitle: Label
var _start_button: Button
var _new_game_button: Button
var _journey_library_button: Button
var _life_lab_button: Button
var _studio_button: Button
var _indoor_room_button: Button
var _settings_button: Button
var _version: Label
var _background: TextureRect
var _petal_layer: Control
var _settings: SETTINGS_PANEL_SCRIPT
var _journey_library: JourneyLibraryPanel
var _new_game_confirmation: ConfirmationDialog
var _save_error_dialog: AcceptDialog
var _model_setup_dialog: ConfirmationDialog
var _core_startup_dialog: AcceptDialog
var _model_setup_checked := false
var _startup_status: StartupStatusLine
var _first_run_wizard: FirstRunWizard
var _core_ready_for_journeys := false
var _living_light_base := 0.45
var _dining_light_base := 0.42
var _light_breath_tween: Tween

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_menu()
	_build_petal_layer()
	_settings = SETTINGS_SCENE.instantiate() as SETTINGS_PANEL_SCRIPT
	add_child(_settings)
	_journey_library = JOURNEY_LIBRARY_SCENE.instantiate() as JourneyLibraryPanel
	_journey_library.journey_selected.connect(_on_journey_selected)
	_journey_library.new_journey_requested.connect(_on_named_new_journey)
	add_child(_journey_library)
	Global.theme_changed.connect(_on_theme_changed)
	Global.font_size_changed.connect(_on_font_size_changed)
	Global.save_catalog_changed.connect(_refresh_active_journey_hint)
	_refresh_active_journey_hint()
	_index.modulate.a = 0
	create_tween().tween_property(_index,"modulate:a",1.0,0.18)
	Audio.play_default_music()
	# 启动状态行:Core 启动过程第一次有了看得见的反馈;就绪前旅程入口
	# 不放出半成品体验(生活实验室/角色工坊/设置不依赖 Core,不受限)。
	_startup_status = StartupStatusLine.new()
	_startup_status.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_startup_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_startup_status.detail_requested.connect(func() -> void: _show_core_startup_failure())
	add_child(_startup_status)
	_style_status()
	CompanionCore.health_changed.connect(_on_core_health_for_navigation)
	_update_journey_navigation()
	_check_first_run_model_setup.call_deferred()


# ── 布局骨架 ─────────────────────────────────────────────────────────


func _style_status() -> void:
	_startup_status._label.add_theme_stylebox_override("normal",Paper.sheet(Color(ThemeMgr.get_current_theme_data().bg,0.94),8,3))


func _build_background() -> void:
	_background = Paper.illustration(self)
	Paper.wash(self)


func _build_menu() -> void:
	_root_layout = MarginContainer.new()
	_root_layout.name = "MenuRoot"
	_root_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_layout.add_theme_constant_override("margin_left", 52)
	_root_layout.add_theme_constant_override("margin_right", 64)
	_root_layout.add_theme_constant_override("margin_top", 76)
	_root_layout.add_theme_constant_override("margin_bottom", 56)
	_root_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root_layout)
	_columns = HBoxContainer.new()
	_columns.name = "MenuColumns"
	_columns.add_theme_constant_override("separation", 64)
	_columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_layout.add_child(_columns)
	_build_index()
	var tools := HBoxContainer.new()
	tools.name = "CornerTabs"
	tools.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	tools.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tools.offset_right = -32
	tools.offset_top = 24
	tools.add_theme_constant_override("separation", 12)
	add_child(tools)
	_window_button = _add_menu_button(tools,"WindowButton","看看窗景",TIER_QUIET,_toggle_window)
	_settings_button = _add_menu_button(tools,"SettingsButton","设置",TIER_QUIET,_on_settings_pressed)
	_build_dialogs()
	_build_version_label()
	_update_visuals()


func _toggle_window() -> void:
	# 保留老门厅的实时窗景，翻到这一页才创建 3D 场景。
	if not _window_card:
		_build_window_card()
		if _window_viewport_container:
			_window_viewport_container.resized.connect(_update_window_clip_size)
		_update_visuals()
	else:
		_window_card.visible = not _window_card.visible
	_window_button.text = "收起窗景" if _window_card.visible else "看看窗景"
	if _window_viewport:
		_window_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _window_card.visible else SubViewport.UPDATE_DISABLED


func _build_window_card() -> void:
	_window_card = PanelContainer.new()
	_window_card.name = "HomeWindowCard"
	_window_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_window_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_columns.add_child(_window_card)

	_window_content = Control.new()
	_window_content.name = "WindowContent"
	_window_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window_card.add_child(_window_content)

	if DisplayServer.get_name() == "headless":
		# headless(CI/无渲染)不建 SubViewport:窗卡退为主题色渐变纸卡,
		# 落花层照常覆盖,不炸、不黑块。
		push_warning("主菜单窗景:headless 环境,窗卡降级为渐变纸卡")
		_build_window_fallback()
		_build_home_tags()
		return
	if not _build_window_viewport():
		push_warning("主菜单窗景:GrayboxRoom 实例化失败,窗卡降级为渐变纸卡")
		_build_window_fallback()
	_build_home_tags()


## 「家的窗」:GrayboxRoom(纯程序化家具、零外部资产)实例化进独立
## world_3d 的 SubViewport,配晨光/夜色可切的三灯一机。可行性探针结论:
## 房间自建全屋家具、不依赖任何父节点;own_world_3d 下 world_3d 需显式
## 赋值,相机需先进树再 look_at。
func _build_window_viewport() -> bool:
	_window_viewport_container = SubViewportContainer.new()
	_window_viewport_container.name = "WindowViewportContainer"
	_window_viewport_container.stretch = true
	_window_viewport_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_window_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var clip_material := ShaderMaterial.new()
	clip_material.shader = WINDOW_CLIP_SHADER
	clip_material.set_shader_parameter("corner_radius", 5.0)
	_window_viewport_container.material = clip_material

	_window_viewport = SubViewport.new()
	_window_viewport.name = "WindowViewport"
	_window_viewport.own_world_3d = true
	_window_viewport.world_3d = World3D.new()
	_window_viewport.transparent_bg = true
	_window_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_window_viewport.msaa_3d = Viewport.MSAA_2X
	_window_viewport_container.add_child(_window_viewport)
	# 视口随容器入树后才实例化房间:GrayboxRoom._ready 是同步构建,
	# 不在树上就永远不跑,四区校验必然失败(首跑实拍逮到的降级真凶)。
	_window_content.add_child(_window_viewport_container)

	var room: Node3D = WINDOW_ROOM_SCRIPT.new()
	room.name = "GrayboxRoom"
	_window_viewport.add_child(room)
	# 四区节点做实例化成功的硬校验,失败即整体降级(不改 GrayboxRoom 本体)。
	if not (room.has_node("Architecture") and room.has_node("KitchenArea") \
			and room.has_node("LivingArea") and room.has_node("DiningArea")):
		_window_viewport_container.queue_free()
		_window_viewport = null
		_window_viewport_container = null
		return false

	_window_sun = DirectionalLight3D.new()
	_window_sun.name = "WindowSun"
	_window_sun.rotation_degrees = Vector3(-54, -32, 0)
	# 诊断结论(实拍:天花板硬边暖光带 + 两帧间变宽):房间是全封闭体,
	# 投影开启时太阳本应一丝都进不来——画面里可见的"阳光"全是阴影贴图
	# 在掠射角下的渗漏,呈贴图格网硬边;暖灯 ±4% 呼吸推移明度阈值,硬边
	# 的可视宽度就跟着两帧变形。成因移除:菜单静景关太阳投影,阳光改为
	# 无终止边的柔和方向光洗(深度感交给两盏暖灯的局部光池)。
	_window_sun.shadow_enabled = false
	_window_viewport.add_child(_window_sun)

	# 暖灯:位置沿 ExplorationWorld 的 LivingWarmLight/DiningWarmLight,
	# 下沉 10cm 拉开与天花板的距离——近场光池的天花投影边缘更柔。
	_living_warm_light = OmniLight3D.new()
	_living_warm_light.name = "LivingWarmLight"
	_living_warm_light.position = Vector3(1.4, 2.4, 0.5)
	_window_viewport.add_child(_living_warm_light)

	_dining_warm_light = OmniLight3D.new()
	_dining_warm_light.name = "DiningWarmLight"
	_dining_warm_light.position = Vector3(1.3, 2.45, -2.4)
	_window_viewport.add_child(_dining_warm_light)

	# 相机:东南角向房间中心看,对角线扫过厨房-客厅-餐桌,FOV 50。
	_window_camera = Camera3D.new()
	_window_camera.name = "WindowCamera"
	_window_viewport.add_child(_window_camera)
	_window_camera.position = Vector3(3.2, 2.3, 5.4)
	_window_camera.fov = 50.0
	_window_camera.look_at(Vector3(0.0, 0.9, 0.5))
	return true


## headless / 实例化失败时的降级:主题色渐变纸卡(落花由覆盖层照常飘)。
func _build_window_fallback() -> void:
	_window_fallback = TextureRect.new()
	_window_fallback.name = "WindowFallback"
	_window_fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_window_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window_fallback.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_window_fallback.stretch_mode = TextureRect.STRETCH_SCALE
	var gradient := Gradient.new()
	var gradient_texture := GradientTexture2D.new()
	gradient_texture.gradient = gradient
	gradient_texture.fill_from = Vector2(0.5, 0.0)
	gradient_texture.fill_to = Vector2(0.5, 1.0)
	gradient_texture.width = 16
	gradient_texture.height = 256
	_window_fallback.texture = gradient_texture
	_window_content.add_child(_window_fallback)


## 卡右下角浮三枚「在家」签:8px 角色色圆点 + 名字,签底纸色 85%。
func _build_home_tags() -> void:
	var row := HBoxContainer.new()
	row.name = "HomeTags"
	row.alignment = BoxContainer.ALIGNMENT_END
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	# 统一对齐系统:行矩形右缘锚死在窗卡右缘内缩 20px、底缘内缩 20px;
	# 行宽给足余量、签体靠 ALIGNMENT_END 贴右。旧版零宽锚点 + 容器自适应
	# 把行挤出了窗卡(实拍左端悬在卡缘、垂到卡底之下)。
	row.offset_left = -480.0
	row.offset_top = -50.0
	row.offset_right = -20.0
	row.offset_bottom = -20.0
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window_content.add_child(row)
	for character_name in CHARACTER_NAMES:
		var tag := PanelContainer.new()
		tag.name = "HomeTag" + character_name
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tag_row := HBoxContainer.new()
		tag_row.add_theme_constant_override("separation", 6)
		tag_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.add_child(tag_row)
		var dot := Panel.new()
		dot.name = "HomeTagDot"
		dot.custom_minimum_size = Vector2(8, 8)
		# HBox 子项默认垂直拉伸,8x8 会被拉成竖条;收成居中收缩才是圆点。
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag_row.add_child(dot)
		_home_tag_dots.append(dot)
		var name_label := Label.new()
		name_label.text = character_name
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.add_theme_font_size_override("font_size", 13)
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag_row.add_child(name_label)
		_home_tag_labels.append(name_label)
		row.add_child(tag)
		_home_tags.append(tag)


func _build_index() -> void:
	_index = VBoxContainer.new()
	_index.name = "MorningIndex"
	_index.custom_minimum_size.x = 332
	_index.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_index.add_theme_constant_override("separation", 8)
	_columns.add_child(_index)
	var crest := HBoxContainer.new()
	crest.alignment = BoxContainer.ALIGNMENT_CENTER
	crest.add_theme_constant_override("separation", 10)
	_index.add_child(crest)
	crest.add_child(Paper.Sprig.new())
	var nameplate := Label.new()
	nameplate.text = "S P R I N G    H A V E N"
	nameplate.add_theme_color_override("font_color",Paper.PINE)
	nameplate.add_theme_font_size_override("font_size",15)
	crest.add_child(nameplate)
	_title = Label.new()
	_title.name = "MenuTitle"
	_title.text = "春日庭院"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_override("font",Paper.HAND)
	_title.add_theme_font_size_override("font_size",68)
	_title.add_theme_color_override("font_color", Paper.PINE)
	_title.rotation = -0.024
	_index.add_child(_title)
	_subtitle = Label.new()
	_subtitle.name = "MenuSubtitle"
	_subtitle.text = "絮语 · 陪伴 · 三个人的家"
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_color_override("font_color",Paper.INK.lightened(0.19))
	_subtitle.add_theme_font_size_override("font_size",16)
	_subtitle.custom_minimum_size.y = 42
	_index.add_child(_subtitle)
	_home_button = _add_menu_button(_index,"SharedHomeButton","回到双人小家",TIER_MAIN,_enter_home)
	_home_button.tooltip_text = "看看小玲和小奈今天在做什么"
	_heading("JourneyGroupLabel", "旅 程")
	_start_button = _add_menu_button(_index,"StartButton","开始你的旅程",TIER_SECONDARY,_on_start_pressed)
	_start_button.clip_text = true
	_start_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var journeys := _row()
	_new_game_button = _add_menu_button(journeys,"NewGameButton","新旅程",TIER_SECONDARY,_on_new_game_pressed)
	_journey_library_button = _add_menu_button(journeys,"JourneyLibraryButton","旅程档案",TIER_SECONDARY,_on_journey_library_pressed)
	_heading("WorldGroupLabel", "她 们 的 世 界")
	var studios := _row()
	_indoor_room_button = _add_menu_button(studios,"IndoorRoomButton","室内工坊",TIER_SECONDARY,_on_indoor_room_pressed)
	_studio_button = _add_menu_button(studios,"CharacterStudioButton","角色工坊",TIER_SECONDARY,_on_studio_pressed)
	_life_lab_button = _add_menu_button(_index,"LifeLabButton","团子生活实验室",TIER_SECONDARY,_on_life_lab_pressed)


func _enter_home() -> void:
	_set_navigation_disabled(true)
	if not UI.switch_scene("res://scenes/SharedHome/SharedHome.tscn"):
		_set_navigation_disabled(false)


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",12)
	_index.add_child(row)
	return row


func _heading(id: String, words: String) -> void:
	var row := _row()
	row.custom_minimum_size.y = 32
	row.add_child(Paper.Rule.new())
	var label := Label.new()
	label.name = id
	label.text = words
	label.add_theme_color_override("font_color",Paper.SEAL.darkened(0.24))
	label.add_theme_font_size_override("font_size",15)
	row.add_child(label)
	row.add_child(Paper.Rule.new())


func _build_dialogs() -> void:
	_new_game_confirmation = ConfirmationDialog.new()
	_new_game_confirmation.title = "开始新旅程"
	_new_game_confirmation.dialog_text = "当前旅程会完整保留。新旅程将使用独立的对话、属性、生活状态与心织记忆作用域。"
	_new_game_confirmation.ok_button_text = "开始新旅程"
	_new_game_confirmation.cancel_button_text = "取消"
	_new_game_confirmation.confirmed.connect(_start_new_game)
	add_child(_new_game_confirmation)
	_save_error_dialog = AcceptDialog.new()
	_save_error_dialog.title = "无法使用本地存档"
	_save_error_dialog.ok_button_text = "知道了"
	add_child(_save_error_dialog)
	_model_setup_dialog = ConfirmationDialog.new()
	_model_setup_dialog.title = "连接聊天模型"
	_model_setup_dialog.dialog_text = (
		"本地 Companion Core 已就绪，但还没有可用的聊天模型。\n"
		+ "配置 OpenAI-compatible 服务后即可与小玲和小奈对话。"
	)
	_model_setup_dialog.ok_button_text = "打开模型设置"
	_model_setup_dialog.cancel_button_text = "稍后"
	_model_setup_dialog.confirmed.connect(_open_model_settings)
	add_child(_model_setup_dialog)
	_core_startup_dialog = AcceptDialog.new()
	_core_startup_dialog.title = "Companion Core 未启动"
	_core_startup_dialog.ok_button_text = "知道了"
	_core_startup_dialog.add_button("📂 打开游戏目录", true, "open_game_directory")
	_core_startup_dialog.add_button("🔄 重试连接", true, "retry_core_connection")
	_core_startup_dialog.custom_action.connect(_on_core_startup_dialog_action)
	add_child(_core_startup_dialog)


func _build_version_label() -> void:
	_version = Label.new()
	_version.name = "VersionLabel"
	_version.text = "v0.6.0  ·  双团子生活实验室"
	_version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_version.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_version.add_theme_font_size_override("font_size", 12)
	_version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_version.offset_left = -280.0
	_version.offset_top = -44.0
	_version.offset_right = -64.0
	_version.offset_bottom = -24.0
	_version.add_theme_color_override("font_color",Paper.PAPER)
	_version.add_theme_stylebox_override("normal",Paper.sheet(Color(Paper.INK,0.72),10,4))
	_version.offset_right = -24
	_version.offset_left = -212
	add_child(_version)


func _build_petal_layer() -> void:
	_petal_layer = PetalLayer.new()
	_petal_layer.name = "PetalLayer"
	add_child(_petal_layer)
	_petal_layer.setup(20260718)


# ── 按钮与皮肤 ───────────────────────────────────────────────────────


func _add_menu_button(
	parent: Node, button_name: String, label_text: String, tier: int, handler: Callable
) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = label_text
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = Vector2(0, float(BUTTON_HEIGHTS.get(tier, 46.0)))
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	_apply_button_skin(button, tier)
	if handler.is_valid():
		button.pressed.connect(handler)
	return button


## 悬停只改变配色，按下时仅做一次回弹，命中范围不会随悬停反复变化。
func _apply_button_skin(button: Button, tier: int) -> void:
	_refresh_button_skin(button, tier)
	button.pressed.connect(func(): _press_bounce(button))


func _refresh_button_skin(button: Button, tier: int) -> void:
	for state in ["normal","hover","pressed","disabled"]:
		button.add_theme_stylebox_override(state,_menu_style(tier,state in ["hover","pressed"]))
	var focus := Paper.sheet(Color.TRANSPARENT)
	focus.set_border_width_all(2)
	focus.border_color = Color(Paper.SEAL,0.82)
	focus.set_expand_margin_all(3)
	button.add_theme_stylebox_override("focus",focus)
	Paper.text_color(button, Paper.PAPER if tier==TIER_MAIN else Paper.INK)
	var bump: int = [7,3,2][tier]
	button.add_theme_font_size_override("font_size", int(Settings.settings.ui.font_size)+bump)


func _menu_style(tier: int, hover: bool) -> StyleBoxFlat:
	var fill := Color(Paper.PAPER,0.65)
	if tier==TIER_MAIN:
		fill = Paper.PINE if not hover else Paper.SEAL.darkened(0.18)
	elif hover:
		fill = Paper.KRAFT
	elif tier==TIER_QUIET:
		fill = Paper.PAPER
	var box := Paper.sheet(fill,20,5,tier!=TIER_SECONDARY)
	box.set_border_width_all(1)
	box.border_color = Color(Paper.PINE,0.25 if not hover else 0.62)
	return box


func _update_home_tag_visuals(data: Dictionary) -> void:
	if _home_tags.is_empty():
		return
	# 签底 0.92 不透明:签压在 3D 静景上,底越透、文字有效对比度越跟着
	# 场景明暗漂移;加浓后文字坐在稳定的纸面上(≥3.5:1 两主题均成立)。
	var paper := Color(Color.WHITE, 0.92) if not bool(data.is_dark) \
		else Color(Color(str(data.bg)).lightened(0.05), 0.92)
	var border := Color(Color(str(data.text)), 0.20)
	for tag in _home_tags:
		var style := StyleBoxFlat.new()
		style.bg_color = paper
		style.border_color = border
		style.set_border_width_all(1)
		style.set_corner_radius_all(14)
		style.content_margin_left = 12
		style.content_margin_right = 12
		style.content_margin_top = 5
		style.content_margin_bottom = 5
		tag.add_theme_stylebox_override("panel", style)
	var dot_colors := [
		Color(str(data.primary)),
		NAI_TAG_COLOR,
		XIXI_TAG_COLOR,
	]
	for index in _home_tag_dots.size():
		if not is_instance_valid(_home_tag_dots[index]):
			continue
		var dot_style := StyleBoxFlat.new()
		dot_style.bg_color = dot_colors[index]
		dot_style.set_corner_radius_all(4)
		_home_tag_dots[index].add_theme_stylebox_override("panel", dot_style)
	for label in _home_tag_labels:
		label.add_theme_color_override("font_color", Color(str(data.text)))


func _update_window_fallback_visuals(data: Dictionary) -> void:
	if not (is_instance_valid(_window_fallback) and _window_fallback.texture is GradientTexture2D):
		return
	var gradient := (_window_fallback.texture as GradientTexture2D).gradient
	gradient.set_color(0, Color(str(data.primary), 0.16))
	gradient.set_color(1, Color(str(data.primary), 0.03))


# ── 窗内灯光:主题联动只改参数,零布局变化 ───────────────────────────


func _apply_window_lighting(data: Dictionary) -> void:
	if not is_instance_valid(_window_sun):
		return
	if bool(data.is_dark):
		# 夜话:夜就该更暗更局部——微弱月光打底,暖灯收成灯罩范围的
		# 局部光池(旧版 1.5 能量 + range 8 把整间房灌成橙,窗比整个
		# UI 还亮一档),整窗曝光压在 UI 之下。
		_window_sun.light_energy = 0.10
		_window_sun.light_color = Color(0.45, 0.55, 0.85)
		_living_light_base = 1.05
		_dining_light_base = 1.0
		if is_instance_valid(_living_warm_light):
			_living_warm_light.light_color = Color(1.0, 0.62, 0.38)
			_living_warm_light.omni_range = 3.2
			_living_warm_light.omni_attenuation = 1.5
		if is_instance_valid(_dining_warm_light):
			_dining_warm_light.light_color = Color(1.0, 0.68, 0.42)
			_dining_warm_light.omni_range = 3.0
			_dining_warm_light.omni_attenuation = 1.5
	else:
		# 明昼:暖白晨光铺满(无投影=无硬边),暖灯只做点缀;
		# range 收窄到房间尺度,截断永远落在墙外,室内见不到终止边。
		_window_sun.light_energy = 1.1
		_window_sun.light_color = Color(1.0, 0.95, 0.88)
		_living_light_base = 0.45
		_dining_light_base = 0.42
		if is_instance_valid(_living_warm_light):
			_living_warm_light.light_color = Color(1.0, 0.71, 0.47)
			_living_warm_light.omni_range = 7.0
			_living_warm_light.omni_attenuation = 1.25
		if is_instance_valid(_dining_warm_light):
			_dining_warm_light.light_color = Color(1.0, 0.76, 0.55)
			_dining_warm_light.omni_range = 6.5
			_dining_warm_light.omni_attenuation = 1.25
	if is_instance_valid(_living_warm_light):
		_living_warm_light.light_energy = _living_light_base
	if is_instance_valid(_dining_warm_light):
		_dining_warm_light.light_energy = _dining_light_base
	# 呼吸从新基准重新起跳。
	_start_window_light_breath()


## 待机新增:窗内暖灯 ±4% 呼吸循环——灯光"活着"的感觉。
func _start_window_light_breath() -> void:
	if _light_breath_tween is Tween and _light_breath_tween.is_valid():
		_light_breath_tween.kill()
	if not (is_instance_valid(_living_warm_light) and is_instance_valid(_dining_warm_light)):
		return
	_light_breath_tween = create_tween().set_loops()
	_light_breath_tween.set_parallel(true)
	_light_breath_tween.tween_property(
		_living_warm_light, "light_energy", _living_light_base * 1.04, 2.8
	).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_light_breath_tween.tween_property(
		_dining_warm_light, "light_energy", _dining_light_base * 1.04, 2.8
	).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_light_breath_tween.chain().tween_property(
		_living_warm_light, "light_energy", _living_light_base, 2.8
	).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_light_breath_tween.tween_property(
		_dining_warm_light, "light_energy", _dining_light_base, 2.8
	).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)


func _press_bounce(button: Button) -> void:
	if not is_instance_valid(button):
		return
	button.pivot_offset = button.size / 2.0
	_kill_button_tween(button)
	var tween := create_tween()
	tween.tween_property(button, "scale", Vector2(0.95, 0.95), 0.07) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(button, "scale", Vector2.ONE, 0.22) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	button.set_meta(BUTTON_TWEEN_META, tween)


func _kill_button_tween(button: Button) -> void:
	if button.has_meta(BUTTON_TWEEN_META):
		var old: Tween = button.get_meta(BUTTON_TWEEN_META)
		if old is Tween and old.is_valid():
			old.kill()
		button.remove_meta(BUTTON_TWEEN_META)


func _update_window_clip_size() -> void:
	if not is_instance_valid(_window_viewport_container):
		return
	var material := _window_viewport_container.material as ShaderMaterial
	if material == null:
		return
	material.set_shader_parameter("clip_size", _window_viewport_container.size)


# ── 入口行为 ─────────────────────────────────────────────────────


func _on_start_pressed() -> void:
	if not Global.is_state_loaded():
		_show_save_error(Global.get_last_save_error())
		return
	_set_navigation_disabled(true)
	CompanionCore.set_save_id(Global.get_active_save_id())
	_enter_game_world()


func _on_new_game_pressed() -> void:
	_new_game_confirmation.popup_centered(Vector2i(520, 210))


func _start_new_game(display_name := "") -> void:
	_set_navigation_disabled(true)
	var local_result: Dictionary = Global.reset_default_state(display_name)
	if not bool(local_result.get("ok", false)):
		_set_navigation_disabled(false)
		_show_save_error(str(local_result.get("message", "无法写入新存档")))
		return
	var previous_save_id := str(local_result.get("previous_save_id", ""))
	CompanionCore.set_save_id(Global.get_active_save_id())
	if CompanionCore.has_credentials() and not previous_save_id.is_empty():
		var reset_result: Dictionary = await CompanionCore.reset_session(previous_save_id)
		if not bool(reset_result.get("ok", false)):
			push_warning("旧 Companion Core 即时会话暂未清理，将由后续维护处理")
	_enter_game_world()


func _on_named_new_journey(display_name: String) -> void:
	_start_new_game(display_name)


func _on_journey_library_pressed() -> void:
	_journey_library.show_panel()


func _on_journey_selected(target_save_id: String) -> void:
	_set_navigation_disabled(true)
	var result: Dictionary = Global.load_save_slot(target_save_id)
	if not bool(result.get("ok", false)):
		_set_navigation_disabled(false)
		_show_save_error(str(result.get("message", "无法载入旅程")))
		return
	CompanionCore.set_save_id(Global.get_active_save_id())
	_enter_game_world()


func _refresh_active_journey_hint() -> void:
	if not is_instance_valid(_start_button):
		return
	# 旅程名直接进文案:有 active 槽显示「继续「旅程名」」,无槽回退
	# 「开始你的旅程」;tooltip 沿用旧逻辑(save_catalog 变更即刷新)。
	for slot in Global.list_save_slots(true):
		if bool(slot.get("active", false)):
			var journey_name := str(slot.get("display_name", "当前旅程"))
			if journey_name.is_empty():
				journey_name = "当前旅程"
			_start_button.text = "继续「%s」" % journey_name
			_start_button.tooltip_text = "继续：%s" % journey_name
			return
	_start_button.text = "开始你的旅程"
	_start_button.tooltip_text = "继续当前旅程"


func _set_navigation_disabled(disabled: bool) -> void:
	for button in [
		_start_button, _new_game_button, _journey_library_button,
		_settings_button, _life_lab_button, _studio_button, _indoor_room_button, _home_button, _window_button,
	]:
		if button:
			button.disabled = disabled
			button.self_modulate.a = 0.62 if disabled else 1.0
	# 恢复后重放 Core 就绪闸门,防止把未就绪的旅程入口一并放开。
	if not disabled:
		_update_journey_navigation()


func _show_save_error(message: String) -> void:
	var detail := message.strip_edges()
	if detail.is_empty():
		detail = "本地存档不可用。你可以检查磁盘权限，或明确开始一段新旅程。"
	_save_error_dialog.dialog_text = detail
	_save_error_dialog.popup_centered(Vector2i(560, 220))


func _enter_game_world() -> void:
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.35)
	await tween.finished
	UI.switch_scene("res://scenes/GameWorld/GameWorld.tscn")


func _on_settings_pressed() -> void:
	_settings.show_panel()


func _open_model_settings() -> void:
	_settings.show_panel("ai")


func _check_first_run_model_setup() -> void:
	if _model_setup_checked:
		return
	_model_setup_checked = true
	# Windows Defender 首扫 python 运行时可能远超 12s；新装的本地运行时放宽等待窗口。
	var deadline_ms := 12000
	if bool(CompanionCore.get_managed_core_status().get("runtime_created", false)):
		deadline_ms = 45000
	var deadline := Time.get_ticks_msec() + deadline_ms
	while not CompanionCore.is_active() and Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(0.25).timeout
	if not CompanionCore.is_active():
		_show_core_startup_failure()
		return
	var result: Dictionary = await CompanionCore.get_provider_status()
	if not bool(result.get("ok", false)):
		return
	var provider_data = result.get("data", {})
	if provider_data is Dictionary and not bool((provider_data as Dictionary).get("api_key_configured", false)):
		_open_first_run_wizard()


## 首启三步向导:替代旧的"连接聊天模型"弹窗惊吓(该对话框成员保留,
## MainMenuStartupCheck 断言依赖,但不再是首启主动路径)。
func _open_first_run_wizard() -> void:
	if not is_instance_valid(_first_run_wizard):
		_first_run_wizard = FirstRunWizard.new()
		_first_run_wizard.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_first_run_wizard.wizard_completed.connect(func() -> void:
			_refresh_active_journey_hint()
		)
		add_child(_first_run_wizard)
	_first_run_wizard.open_wizard()


func _on_core_health_for_navigation(active: bool, _message: String) -> void:
	if active == _core_ready_for_journeys:
		return
	_core_ready_for_journeys = active
	_update_journey_navigation()


func _update_journey_navigation() -> void:
	# Core 未就绪时只锁「继续旅程/新旅程」——点进去只会得到没有对话与
	# 记忆的半成品;其余入口不依赖 Core,保持可用。disabled 换肤已覆盖
	# 圆角轮廓,再叠一层 self_modulate 压暗(与入场 tween 的 modulate
	# 互不相扰)。
	if _start_button:
		_start_button.disabled = not _core_ready_for_journeys
		_start_button.self_modulate.a = 0.55 if not _core_ready_for_journeys else 1.0
	if _new_game_button:
		_new_game_button.disabled = not _core_ready_for_journeys
		_new_game_button.self_modulate.a = 0.55 if not _core_ready_for_journeys else 1.0


func _show_core_startup_failure() -> void:
	if not is_instance_valid(_core_startup_dialog):
		return
	var managed: Dictionary = CompanionCore.get_managed_core_status()
	var detail := str(managed.get("runtime_error", "")).strip_edges()
	if detail.is_empty():
		detail = str(managed.get("last_error", "")).strip_edges()
	if detail.is_empty():
		detail = "Core 在启动时限内没有返回健康状态"
	_core_startup_dialog.dialog_text = (
		"本地对话核心没有启动，聊天和记忆暂时不可用。\n\n"
		+ detail
		+ "\n\n请确认 companion-core 文件夹完整，并检查 Windows 安全中心是否隔离了运行文件。"
	)
	_core_startup_dialog.popup_centered(Vector2i(590, 280))


func _on_core_startup_dialog_action(action: StringName) -> void:
	if action == &"open_game_directory":
		OS.shell_open(OS.get_executable_path().get_base_dir())
		return
	if action == &"retry_core_connection":
		# 重试不再需要重启游戏:health 轮询发现连不上会自动重新拉起本地
		# Core;这里显式 reconnect 立即触发一轮,状态行会跟着回到启动中。
		_core_startup_dialog.hide()
		CompanionCore.connect_to_core()
		return


func _on_life_lab_pressed() -> void:
	if not Global.is_state_loaded():
		_show_save_error(Global.get_last_save_error())
		return
	_set_navigation_disabled(true)
	UI.switch_scene("res://scenes/LifeLab/LifeLabWorld.tscn")


func _on_studio_pressed() -> void:
	# 角色工坊是纯表现层(不读写存档),不需要 is_state_loaded 闸
	_set_navigation_disabled(true)
	UI.switch_scene("res://scenes/CharacterStudio/CharacterStudio.tscn")


func _on_indoor_room_pressed() -> void:
	_set_navigation_disabled(true)
	if not UI.switch_scene("res://scenes/IndoorRoom/IndoorRoomEditor.tscn"):
		_set_navigation_disabled(false)


# ── 主题 / 字号联动 ─────────────────────────────────────────────────


func _on_theme_changed(_data: Dictionary) -> void:
	_update_visuals()


func _on_font_size_changed(_size: int) -> void:
	_update_visuals()


func _update_visuals() -> void:
	var data := ThemeMgr.get_current_theme_data()
	for b in [_new_game_button,_start_button,_journey_library_button,_life_lab_button,_studio_button,_indoor_room_button]:
		_refresh_button_skin(b,TIER_SECONDARY)
	for b in [_settings_button,_window_button]:
		_refresh_button_skin(b,TIER_QUIET)
	_refresh_button_skin(_home_button,TIER_MAIN)
	if _startup_status:
		_style_status()
	if _window_card:
		_window_card.add_theme_stylebox_override("panel",Paper.sheet(Paper.PAPER,10,10,true))
		_update_home_tag_visuals(data)
		_update_window_fallback_visuals(data)
		_apply_window_lighting(data)
		_start_window_light_breath()


class PetalLayer extends Control:
	const PETAL_COUNT := 13
	const PETAL_ALPHA_SCALE := 0.63
	const PETAL_TINT := "#F7C9D4"

	var _rng := RandomNumberGenerator.new()
	var _particles: Array = []

	func setup(seed_value: int) -> void:
		_rng.seed = seed_value
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_initialize_particles()

	func _initialize_particles() -> void:
		_particles.clear()
		var viewport_size := size
		if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
			viewport_size = Vector2(1280, 720)
		# 春日落花:更大的花瓣状粒子,缓落+摇摆+旋转。
		for index in PETAL_COUNT:
			_particles.append({
				"position": Vector2(_rng.randf_range(0.0, viewport_size.x), _rng.randf_range(-40.0, viewport_size.y)),
				"speed": _rng.randf_range(14.0, 34.0),
				"radius": _rng.randf_range(3.2, 6.8),
				"alpha": _rng.randf_range(0.22, 0.5),
				"phase": _rng.randf_range(0.0, TAU),
				"sway": _rng.randf_range(18.0, 42.0),
				"spin": _rng.randf_range(-1.6, 1.6),
				"tint": _rng.randf_range(0.0, 1.0),
			})

	func _process(delta: float) -> void:
		var viewport_size := size
		if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
			viewport_size = Vector2(1280, 720)
		var now := Time.get_ticks_msec()
		for particle in _particles:
			particle.position.y += float(particle.speed) * delta
			particle.position.x += sin(now * 0.0006 + float(particle.phase)) * float(particle.sway) * delta
			if particle.position.y > viewport_size.y + 12.0:
				particle.position.y = -12.0
				particle.position.x = _rng.randf_range(0.0, viewport_size.x)
			if particle.position.x < -14.0:
				particle.position.x = viewport_size.x + 14.0
			elif particle.position.x > viewport_size.x + 14.0:
				particle.position.x = -14.0
		queue_redraw()

	func _draw() -> void:
		var data := ThemeMgr.get_current_theme_data()
		var is_dark := bool(data.is_dark)
		var primary := Color(str(data.primary))
		# 深色主题:花瓣染暖(accent 金)、alpha 再降一档、内芯禁纯白——
		# 旧版白色高光点在夜色里成了一粒粒噪点。
		var alpha_scale := PETAL_ALPHA_SCALE * (0.55 if is_dark else 1.0)
		var petal_tint := Color(PETAL_TINT, 1.0) if not is_dark else Color(str(data.accent))
		var tint_mix := 0.75 if is_dark else 0.55
		var now := Time.get_ticks_msec()
		for particle in _particles:
			var flicker: float = 0.78 + sin(now * 0.0011 + float(particle.phase)) * 0.22
			var alpha: float = float(particle.alpha) * flicker * alpha_scale
			var tint: float = float(particle.tint)
			var petal_color := Color(primary, alpha).lerp(Color(petal_tint, alpha), tint * tint_mix)
			draw_set_transform(
				particle.position,
				float(particle.phase) + now * 0.0009,
				Vector2(1.0, 0.52)
			)
			draw_circle(Vector2.ZERO, float(particle.radius), petal_color)
			if is_dark:
				draw_circle(Vector2.ZERO, float(particle.radius) * 0.55, Color(petal_color, alpha * 0.45))
			else:
				draw_circle(Vector2.ZERO, float(particle.radius) * 0.55, Color(Color.WHITE, alpha * 0.5))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			var bounds := Vector2(maxf(1.0, size.x), maxf(1.0, size.y))
			for particle in _particles:
				particle.position.x = fposmod(float(particle.position.x), bounds.x)
				particle.position.y = fposmod(float(particle.position.y), bounds.y)
