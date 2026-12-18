extends Control

signal closed

const Paper := preload("res://scripts/ui/MorningPaper.gd")
const KIT := preload("res://scenes/Settings/sections/SettingsUIKit.gd")
const SECTION_ADVANCED := preload("res://scenes/Settings/sections/SettingsSectionAdvanced.gd")
const SECTION_KNOWLEDGE := preload("res://scenes/Settings/sections/SettingsSectionKnowledge.gd")
const SECTION_PROVIDER := preload("res://scenes/Settings/sections/SettingsSectionProvider.gd")
const SECTION_GENERAL := preload("res://scenes/Settings/sections/SettingsSectionGeneral.gd")
const SETTINGS_CATEGORIES := [
	{"id": "general", "icon": "theme", "label": "体验"},
	{"id": "ai", "icon": "spark", "label": "AI 服务"},
	{"id": "knowledge", "icon": "book", "label": "记忆与知识"},
	{"id": "life", "icon": "leaf", "label": "生活与世界"},
	{"id": "advanced", "icon": "sliders", "label": "高级"},
]
const SETTINGS_SUBCATEGORIES := {
	"general": [
		{"id": "appearance", "label": "主题与颜色"},
		{"id": "window_audio", "label": "窗口与声音"},
		{"id": "readability", "label": "字体与可读性"},
	],
	"ai": [
		{"id": "chat", "label": "对话模型"},
		{"id": "capabilities", "label": "能力模型"},
		{"id": "fallbacks", "label": "备用模型"},
		{"id": "network", "label": "网络与代理"},
	],
	"knowledge": [
		{"id": "retrieval", "label": "检索设置"},
		{"id": "documents", "label": "文档管理"},
		{"id": "editor", "label": "文档编辑"},
		{"id": "test", "label": "检索测试"},
	],
	"life": [
		{"id": "autonomy", "label": "自主生活"},
		{"id": "presentation", "label": "2D 舞台"},
	],
	"advanced": [
		{"id": "reliability", "label": "可靠性"},
		{"id": "state", "label": "当前状态"},
		{"id": "runtime", "label": "运行参数"},
		{"id": "interaction", "label": "互动数值"},
	],
}
const DEFAULT_SETTINGS_SUBCATEGORIES := {
	"general": "appearance",
	"ai": "chat",
	"knowledge": "retrieval",
	"life": "autonomy",
	"advanced": "reliability",
}
var _scrim: ColorRect
var _panel: PanelContainer
var _content: VBoxContainer
var _index := VBoxContainer.new()
var _heading := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _developer_discard_dialog: ConfirmationDialog
var _settings_category := "general"
var _settings_subcategory := "appearance"
var _settings_subcategory_by_category: Dictionary = DEFAULT_SETTINGS_SUBCATEGORIES.duplicate(true)
var _category_drafts: Dictionary = {}
var _category_buttons: Dictionary = {}
var _subcategory_buttons: Dictionary = {}
var _advanced: SECTION_ADVANCED
var _knowledge: SECTION_KNOWLEDGE
var _provider: SECTION_PROVIDER
var _general: SECTION_GENERAL

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_advanced = SECTION_ADVANCED.new()
	_advanced.prepare(self)
	_advanced.request_rebuild = _rebuild_content
	_knowledge = SECTION_KNOWLEDGE.new()
	_knowledge.prepare(self)
	_knowledge.is_panel_category = _is_panel_category
	_provider = SECTION_PROVIDER.new()
	_provider.prepare(self)
	_provider.is_panel_category = _is_panel_category
	_provider.capture_category_draft = _capture_visible_category_draft
	_provider.restore_category_draft = _restore_visible_category_draft
	_provider.request_rebuild = _rebuild_content
	_provider.on_status_loaded = _forward_provider_status
	_general = SECTION_GENERAL.new()
	_general.prepare(self)
	_build_shell()
	_build_developer_discard_dialog()
	get_viewport().size_changed.connect(_update_panel_size)
	hide()
	Global.theme_changed.connect(_on_theme_changed)

func show_panel(initial_category: String = "") -> void:
	if initial_category == "interaction":
		_settings_category = "advanced"
		_settings_subcategory_by_category["advanced"] = "interaction"
	elif initial_category in DEFAULT_SETTINGS_SUBCATEGORIES:
		_settings_category = initial_category
	_settings_subcategory = str(_settings_subcategory_by_category.get(
		_settings_category, DEFAULT_SETTINGS_SUBCATEGORIES.get(_settings_category, "")
	))
	_advanced.reset_for_show(Settings.get_interaction_scope_save_id())
	_provider.reset_for_show("")
	_knowledge.reset_for_show("")
	_category_drafts.clear()
	_rebuild_content()
	show()
	_provider.refresh_status.call_deferred()
	modulate.a = 0.0
	_panel.scale = Vector2(0.99, 0.99)
	_panel.pivot_offset = _panel.size / 2.0
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT)
	tween.tween_property(_panel, "scale", Vector2.ONE, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

func close_panel() -> void:
	_general.stop_preview()
	_provider.cancel_pending_requests()
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.18)
	await tween.finished
	hide()
	closed.emit()

func _build_shell() -> void:
	Paper.illustration(self)
	_scrim = ColorRect.new()
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.color = Color(Paper.INK,0.48)
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_scrim.gui_input.connect(_on_scrim_input)
	add_child(_scrim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_panel)
	var pages := HBoxContainer.new()
	pages.add_theme_constant_override("separation",0)
	_panel.add_child(pages)
	var binding := PanelContainer.new()
	binding.custom_minimum_size.x = 220
	binding.add_theme_stylebox_override("panel",Paper.sheet(Paper.KRAFT,18,24))
	pages.add_child(binding)
	binding.add_child(_index)
	_index.add_theme_constant_override("separation",10)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["top","bottom","left","right"]:
		margin.add_theme_constant_override("margin_"+side,26 if side in ["left","right"] else 20)
	pages.add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation",16)
	margin.add_child(page)
	page.add_child(_heading)
	_heading.add_theme_constant_override("separation",14)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	page.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 15)
	_scroll.add_child(_content)
	_apply_panel_style()
	_update_panel_size()

func _build_developer_discard_dialog() -> void:
	_developer_discard_dialog = ConfirmationDialog.new()
	_developer_discard_dialog.title = "放弃未保存的设置？"
	_developer_discard_dialog.dialog_text = "关闭设置会丢弃当前尚未保存的模型连接、运行参数、角色属性、后台生活或互动数值修改。"
	_developer_discard_dialog.ok_button_text = "放弃并关闭"
	_developer_discard_dialog.cancel_button_text = "继续编辑"
	_developer_discard_dialog.confirmed.connect(func():
		_advanced.reset_draft_state()
		_provider.reset_draft_state()
		_knowledge.reset_draft_state()
		_category_drafts.clear()
		close_panel()
	)
	add_child(_developer_discard_dialog)

func _is_panel_category(category_id: String) -> bool:
	return _settings_category == category_id

func _forward_provider_status(status: Dictionary) -> void:
	_knowledge.apply_status_data(status)

func _rebuild_content() -> void:
	# Core 与维护等异步请求可能在切页后返回：先释放旧树的控件引用再清空子节点，
	# 绝不让迟到的回调触达已被 queue_free 的控件。缓存的数据与草稿仍保留在节实例上。
	_general.release_controls()
	_provider.release_controls()
	_advanced.release_controls()
	_knowledge.release_controls()
	for container in [_content,_index,_heading]:
		for child in container.get_children():
			container.remove_child(child)
			child.queue_free()
	_scroll.scroll_vertical = 0
	_scroll.scroll_horizontal = 0
	var data := ThemeMgr.get_current_theme_data()
	_build_header(data)
	_build_category_navigation(data)
	_build_subcategory_navigation(data)
	match _settings_category:
		"ai":
			_provider.build(_content, data, _settings_subcategory)
		"knowledge":
			_knowledge.build(_content, data, _settings_subcategory)
		"life":
			_build_life_settings_pages(data)
		"advanced":
			_build_advanced_settings_pages(data)
		_:
			_general.build(_content, data, _settings_subcategory)
	KIT.apply_content_readability(_content, data)

func _build_header(data: Dictionary) -> void:
	var title := Label.new()
	title.text = "设 置"
	title.add_theme_font_override("font",Paper.HAND)
	title.add_theme_font_size_override("font_size",32)
	title.add_theme_color_override("font_color",Paper.PINE)
	var book := HBoxContainer.new()
	book.alignment = BoxContainer.ALIGNMENT_CENTER
	book.add_theme_constant_override("separation",12)
	_index.add_child(book)
	book.add_child(Paper.Sprig.new())
	book.add_child(title)
	_index.add_child(Paper.Rule.new())
	var header := HBoxContainer.new()
	_heading.add_child(header)
	var section := Label.new()
	for category in SETTINGS_CATEGORIES:
		if category.id==_settings_category:
			section.text = "体验设置" if category.id=="general" else str(category.label)
	section.add_theme_font_size_override("font_size",26)
	section.add_theme_font_override("font",Paper.HAND)
	section.add_theme_color_override("font_color",Color(data.text))
	section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(section)
	var close := Button.new()
	close.text = "收起   Esc"
	close.tooltip_text = "关闭设置"
	close.add_theme_font_size_override("font_size",15)
	Paper.text_color(close,Color(data.text))
	close.add_theme_stylebox_override("normal",Paper.sheet(Color(data.text,0.06)))
	close.add_theme_stylebox_override("hover",Paper.sheet(Color(data.text,0.12)))
	close.pressed.connect(_request_close_panel)
	header.add_child(close)


func _build_category_navigation(_data: Dictionary) -> void:
	_category_buttons.clear()
	for i in SETTINGS_CATEGORIES.size():
		var category: Dictionary = SETTINGS_CATEGORIES[i]
		var id := str(category.id)
		var selected := id==_settings_category
		var button := Button.new()
		button.text = "0%d    %s" % [i+1,category.label]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 48
		button.add_theme_font_size_override("font_size",clampi(int(Settings.settings.ui.font_size)+2,16,20))
		button.add_theme_stylebox_override("normal",Paper.sheet(Paper.PINE if selected else Color.TRANSPARENT,14,6,selected))
		var over := Paper.sheet(Paper.PINE if selected else Paper.PAPER,14,6)
		button.add_theme_stylebox_override("hover",over)
		button.add_theme_stylebox_override("pressed",over)
		Paper.text_color(button, Paper.PAPER if selected else Paper.INK)
		button.pressed.connect(_switch_settings_category.bind(id),CONNECT_DEFERRED)
		_index.add_child(button)
		_category_buttons[id] = button
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_index.add_child(space)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel",Paper.sheet(Paper.PAPER,6,6,true))
	frame.custom_minimum_size = Vector2(164,112)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_index.add_child(frame)
	var print_art := Paper.illustration(frame)
	var crop := AtlasTexture.new()
	crop.atlas = Paper.ART
	var extent := Paper.ART.get_size()
	crop.region = Rect2(extent*Vector2(0.42,0.12),extent*Vector2(0.47,0.53))
	print_art.texture = crop
	frame.set_deferred("rotation",-0.035)


func _build_subcategory_navigation(data: Dictionary) -> void:
	_subcategory_buttons.clear()
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation",12)
	tabs.add_theme_constant_override("v_separation",6)
	_heading.add_child(tabs)
	for definition in SETTINGS_SUBCATEGORIES[_settings_category]:
		var id := str(definition.id)
		var selected := id==_settings_subcategory
		var button := Button.new()
		button.text = str(definition.label)
		button.add_theme_font_size_override("font_size",maxi(16,int(Settings.settings.ui.font_size)))
		var accent := Color(data.primary) if data.is_dark else Paper.SEAL.darkened(0.15)
		for state in ["normal","hover","pressed"]:
			var bg := Paper.sheet(Color(data.text,0.06 if state!="normal" else 0.0),12,7)
			bg.border_width_bottom = 3
			bg.border_color = accent if selected else Color(data.text,0.14)
			button.add_theme_stylebox_override(state,bg)
		Paper.text_color(button,Color(data.text,1 if selected else 0.76))
		button.pressed.connect(_switch_settings_subcategory.bind(id),CONNECT_DEFERRED)
		tabs.add_child(button)
		_subcategory_buttons[id] = button

func _switch_settings_category(category_id: String) -> void:
	if category_id == "interaction":
		category_id = "advanced"
		_settings_subcategory_by_category["advanced"] = "interaction"
	if category_id == _settings_category:
		return
	_capture_visible_category_draft()
	_settings_category = category_id
	_settings_subcategory = str(_settings_subcategory_by_category.get(
		category_id, DEFAULT_SETTINGS_SUBCATEGORIES.get(category_id, "")
	))
	_rebuild_content()
	_restore_visible_category_draft()
	if category_id == "ai":
		_provider.refresh_status_if_needed.call_deferred()

func _switch_settings_subcategory(subcategory_id: String) -> void:
	if subcategory_id == _settings_subcategory:
		return
	var definitions = SETTINGS_SUBCATEGORIES.get(_settings_category, [])
	var valid := false
	if definitions is Array:
		for definition_variant in definitions:
			if definition_variant is Dictionary and str((definition_variant as Dictionary).get("id", "")) == subcategory_id:
				valid = true
				break
	if not valid:
		return
	_capture_visible_category_draft()
	_settings_subcategory = subcategory_id
	_settings_subcategory_by_category[_settings_category] = subcategory_id
	_rebuild_content()
	_restore_visible_category_draft()

func _build_life_settings_pages(data: Dictionary) -> void:
	_advanced.build_life_ambient_page(_content, data, _settings_subcategory)
	_general.build_life_presentation_page(_content, data, _settings_subcategory)

func _build_advanced_settings_pages(data: Dictionary) -> void:
	_advanced.build_advanced_page(_content, data, _settings_subcategory)

func _capture_visible_category_draft() -> void:
	match _settings_category:
		"ai":
			if _provider.has_unsaved_changes():
				_category_drafts["ai"] = _provider.capture_draft()
			else:
				_category_drafts.erase("ai")
		"knowledge":
			_category_drafts["knowledge"] = _knowledge.capture_draft()
		"life":
			_category_drafts["life"] = _advanced.capture_draft()
		"advanced":
			_category_drafts["advanced"] = _advanced.capture_draft()

func _restore_visible_category_draft() -> void:
	var draft = _category_drafts.get(_settings_category, {})
	if not draft is Dictionary or (draft as Dictionary).is_empty():
		return
	match _settings_category:
		"ai":
			_provider.restore_draft(draft as Dictionary)
		"knowledge":
			_knowledge.restore_draft(draft as Dictionary)
		"life":
			_advanced.restore_draft(draft as Dictionary)
		"advanced":
			_advanced.restore_draft(draft as Dictionary)

func _apply_panel_style() -> void:
	var data := ThemeMgr.get_current_theme_data()
	_panel.add_theme_stylebox_override("panel",Paper.sheet(Color(data.bg),0,0,true))

func _update_panel_size() -> void:
	if _panel:
		var viewport_size := get_viewport_rect().size
		var wide := int(Settings.settings.ui.font_size)>=19
		var width := minf(1248.0,viewport_size.x-32.0) if wide else minf(1112.0,viewport_size.x-48.0)
		_panel.custom_minimum_size = Vector2(width,minf(730.0,viewport_size.y-80.0))

func _on_theme_changed(_data: Dictionary) -> void:
	_update_panel_size()
	_apply_panel_style()
	if visible:
		call_deferred("_rebuild_content_preserving_developer_draft")

func _rebuild_content_preserving_developer_draft() -> void:
	if not visible:
		return
	_capture_visible_category_draft()
	if _advanced.handle_scope_change(Settings.get_interaction_scope_save_id()):
		_category_drafts.erase("advanced")
	_rebuild_content()
	_restore_visible_category_draft()

func _request_close_panel() -> void:
	if _provider.is_write_in_flight():
		_provider.warn_write_in_flight()
		return
	# 点名哪些区块没保存:笼统的"有未保存修改"让人不知道丢的是什么(外部测试反馈)
	var pending: Array[String] = []
	if _provider.has_unsaved_changes():
		pending.append("模型连接")
	if _knowledge.has_unsaved_changes():
		pending.append("知识库")
	if _advanced.has_unsaved_changes():
		pending.append("运行参数 / 生活 / 角色数值")
	if pending.is_empty():
		close_panel()
		return
	_developer_discard_dialog.dialog_text = (
		"以下设置尚未保存，关闭后会丢弃：%s。\n要保留请先在对应区块点「保存」，或选「继续编辑」。" % "、".join(pending)
	)
	_developer_discard_dialog.popup_centered(Vector2i(460, 200))

func _on_scrim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_request_close_panel()

func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		_request_close_panel()
