extends Control

signal closed

const Ink := preload("res://scenes/SharedHome/HomeInk.gd")
const Book := preload("res://scripts/ui/HomeBook.gd")
var _book := Book.new()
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
var _binding: PanelContainer
var _pad := MarginContainer.new()
var _margin := MarginContainer.new()
var _garden: TextureRect
var _cover: TextureRect
var _scrim: ColorRect
var _panel: PanelContainer
var _visibility_tween: Tween
var _closing := false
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
	if _visibility_tween and _visibility_tween.is_valid():
		_visibility_tween.kill()
	_closing = false
	_apply_panel_style()
	_update_panel_size()
	if not visible:
		Book.turn(self)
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
	if Book.enabled() or Paper.still():
		modulate.a = 1.0
		_panel.scale = Vector2.ONE
		return
	modulate.a = 0.0
	_panel.scale = Vector2(0.99, 0.99)
	_panel.pivot_offset = _panel.size / 2.0
	var tween := create_tween().set_parallel(true)
	_visibility_tween = tween
	tween.tween_property(self, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT)
	tween.tween_property(_panel, "scale", Vector2.ONE, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

func close_panel() -> void:
	if _closing or not visible:
		return
	_closing = true
	if _visibility_tween and _visibility_tween.is_valid():
		_visibility_tween.kill()
	_general.stop_preview()
	_provider.cancel_pending_requests()
	_visibility_tween = create_tween()
	if Book.enabled() or Paper.still():
		_visibility_tween.tween_interval(0.10)
	else:
		_visibility_tween.tween_property(self, "modulate:a", 0.0, 0.18)
	_visibility_tween.tween_callback(func():
		Book.turn(self,true)
		hide()
		_closing = false
		closed.emit()
	)

func set_cover(art: TextureRect) -> void:
	_cover.texture = art.texture
	_cover.material = art.material


func _build_shell() -> void:
	_cover = Paper.illustration(self)
	var clock := preload("res://scripts/ui/CoverClock.gd")
	_cover.texture = clock.painting(Vector2i(clock.period_at(Time.get_time_dict_from_system().hour),0))
	add_child(_book)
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
	_binding = PanelContainer.new()
	_binding.custom_minimum_size.x = 232
	pages.add_child(_binding)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",0)
	_binding.add_child(column)
	column.add_child(_pad)
	_pad.add_child(_index)
	_index.add_theme_constant_override("separation",9)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(gap)
	_garden = TextureRect.new()
	_garden.texture = Ink.GARDEN
	_garden.custom_minimum_size = Vector2(220,123)
	_garden.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_garden.stretch_mode = TextureRect.STRETCH_SCALE
	_garden.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_garden)
	_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pages.add_child(_margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation",20)
	_margin.add_child(page)
	page.add_child(_heading)
	_heading.add_theme_constant_override("separation",10)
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
	var ink := Color(data.text)
	var book := HBoxContainer.new()
	book.alignment = BoxContainer.ALIGNMENT_CENTER
	book.add_theme_constant_override("separation",12)
	book.custom_minimum_size.y = 54 if Book.enabled() else 68
	_index.add_child(book)
	var sprig := Paper.Sprig.new()
	sprig.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	book.add_child(sprig)
	var title := Label.new()
	title.text = "设 置"
	title.add_theme_font_override("font",Paper.HAND)
	title.add_theme_font_size_override("font_size",32)
	title.add_theme_color_override("font_color",ink if data.is_dark else Ink.FOCUS)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	book.add_child(title)
	var header := HBoxContainer.new()
	_heading.add_child(header)
	var section := Label.new()
	for category in SETTINGS_CATEGORIES:
		if category.id==_settings_category:
			section.text = "游戏体验" if category.id=="general" else str(category.label)
	section.add_theme_font_size_override("font_size",29)
	section.add_theme_font_override("font",Paper.HAND)
	section.add_theme_color_override("font_color",ink)
	section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(section)
	var close := Ink.hit(header,Vector2(79,38),"关闭设置",_request_close_panel)
	close.name = "CloseSettings"
	close.focus_mode = Control.FOCUS_ALL
	Ink.detail(close,"x",Vector2(48,9),ink)
	Ink.caption(close,Vector2(12,5),32,27,15,Color(ink,0.84)).text = "Esc"
	for state in ["normal","hover","pressed"]:
		close.add_theme_stylebox_override(state,Ink.paper(Color(ink,0.05 if state=="normal" else 0.13),19))


func _build_category_navigation(data: Dictionary) -> void:
	_category_buttons.clear()
	var icons := [Ink.RADIO,Ink.POST,Ink.ACTIONS[1],Ink.SPROUT,Ink.PENCILS]
	for i in SETTINGS_CATEGORIES.size():
		var category: Dictionary = SETTINGS_CATEGORIES[i]
		var id := str(category.id)
		var selected := id==_settings_category
		var button := Button.new()
		button.name = "Category_"+id
		button.text = str(category.label)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.custom_minimum_size.y = 50 if Book.enabled() else 56
		button.add_theme_font_override("font",Paper.HAND if selected else Ink.Pen)
		button.add_theme_font_size_override("font_size",clampi(int(Settings.settings.ui.font_size)+3,17,21))
		Ink.picture(button,icons[i],Vector2(12,6 if Book.enabled() else 9),37)
		for state in ["normal","hover","pressed"]:
			var bg := Ink.FOCUS if selected else Color(data.text,0.0 if state=="normal" else 0.065)
			if selected and data.is_dark:
				bg = Color(data.text,0.16)
			var style := Ink.paper(bg,22,10,3)
			style.content_margin_left = 60
			button.add_theme_stylebox_override(state,style)
		Paper.text_color(button,Paper.PAPER if selected else Color(data.text))
		button.pressed.connect(_switch_settings_category.bind(id),CONNECT_DEFERRED)
		_index.add_child(button)
		_category_buttons[id] = button


func _build_subcategory_navigation(data: Dictionary) -> void:
	_subcategory_buttons.clear()
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation",18)
	tabs.add_theme_constant_override("v_separation",5)
	_heading.add_child(tabs)
	for definition in SETTINGS_SUBCATEGORIES[_settings_category]:
		var id := str(definition.id)
		var selected := id==_settings_subcategory
		var button := Button.new()
		button.name = "Tab_"+id
		button.text = str(definition.label)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_font_override("font",Paper.HAND if selected else Ink.Pen)
		button.add_theme_font_size_override("font_size",maxi(17,int(Settings.settings.ui.font_size)))
		var accent := KIT.marker_color(data)
		for state in ["normal","hover","pressed"]:
			var bg := Ink.paper(Color(data.text,0.05 if state!="normal" else 0.0),0,3,8)
			bg.border_width_bottom = 2
			bg.border_color = accent if selected else Color.TRANSPARENT
			button.add_theme_stylebox_override(state,bg)
		Paper.text_color(button,accent if selected else Color(data.text,0.8))
		button.pressed.connect(_switch_settings_subcategory.bind(id),CONNECT_DEFERRED)
		tabs.add_child(button)
		_subcategory_buttons[id] = button

func _switch_settings_category(category_id: String) -> void:
	if category_id == "interaction":
		category_id = "advanced"
		_settings_subcategory_by_category["advanced"] = "interaction"
	if category_id == _settings_category:
		return
	var categories := SETTINGS_SUBCATEGORIES.keys()
	Book.turn(self,categories.find(category_id)<categories.find(_settings_category))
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
	var tabs := _subcategory_buttons.keys()
	Book.turn(self,tabs.find(subcategory_id)<tabs.find(_settings_subcategory))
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
	var bg := Color(data.bg)
	var surface := Color("fffaf0") if ThemeMgr.current_theme_name=="haru" else bg
	var trim := surface.lerp(Color(data.text),0.06) if data.is_dark else bg.lerp(Paper.KRAFT,0.62)
	_panel.add_theme_stylebox_override("panel",Ink.paper(surface,24))
	var binding := Ink.paper(trim,24)
	binding.corner_radius_top_right = 0
	binding.corner_radius_bottom_right = 0
	_binding.add_theme_stylebox_override("panel",binding)
	_binding.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_garden.texture = Ink.GARDEN_NIGHT if data.is_dark else Ink.GARDEN
	_book.bind_panel(_panel,_binding,_scrim,true)

func _update_panel_size() -> void:
	if _panel:
		var viewport_size := get_viewport_rect().size
		var bound := Book.enabled()
		var half := floorf(minf(624,viewport_size.x*0.375))
		_binding.custom_minimum_size.x = half if bound else 232.0
		_pad.add_theme_constant_override("margin_top",4 if bound else 16)
		for side in ["left","right"]:
			_pad.add_theme_constant_override("margin_"+side,int((half-294)*0.5) if bound else 16)
			_margin.add_theme_constant_override("margin_"+side,26 if bound else 36)
		for side in ["top","bottom"]:
			_margin.add_theme_constant_override("margin_"+side,10 if bound else 26)
		_index.add_theme_constant_override("separation",5 if bound else 9)
		_garden.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if bound else Control.SIZE_FILL
		_garden.custom_minimum_size = Vector2(252,141) if bound else Vector2(220,123)
		_content.add_theme_constant_override("separation",12 if bound else 15)
		if bound:
			_panel.custom_minimum_size = Vector2(half*2,minf(700,viewport_size.y*0.692))
			return
		var wide := int(Settings.settings.ui.font_size)>=19
		var width := minf(1248.0,viewport_size.x-32.0) if wide else minf(1128.0,viewport_size.x-48.0)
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
		get_viewport().set_input_as_handled()
		_request_close_panel()
