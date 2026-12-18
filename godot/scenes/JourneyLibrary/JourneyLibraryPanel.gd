class_name JourneyLibraryPanel
extends Control

signal journey_selected(save_id: String)
signal new_journey_requested(display_name: String)

const Ink := preload("res://scenes/SharedHome/HomeInk.gd")
const Book := preload("res://scripts/ui/HomeBook.gd")
var _book := Book.new()
const Paper := preload("res://scripts/ui/MorningPaper.gd")
const CONVERSATION_ARCHIVE := preload("res://scripts/domain/ConversationArchive.gd")

var _scrim: ColorRect
var _panel: PanelContainer
var _transition: Tween
var _binding: PanelContainer
var _garden: TextureRect
var _new_button: Button
var _rows: VBoxContainer
var _title: Label
var _close_button: Button
var _search_input: LineEdit
var _show_archived: CheckBox
var _status: Label
var _rename_dialog: ConfirmationDialog
var _rename_input: LineEdit
var _rename_save_id := ""
var _archive_dialog: ConfirmationDialog
var _archive_save_id := ""
var _new_dialog: ConfirmationDialog
var _new_name_input: LineEdit


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_shell()
	_build_dialogs()
	get_viewport().size_changed.connect(_update_panel_size)
	Global.save_catalog_changed.connect(_refresh_rows)
	Global.theme_changed.connect(_on_theme_changed)
	hide()


func show_panel() -> void:
	if _transition and _transition.is_valid():
		_transition.kill()
	Book.turn(self,false,null,_binding)
	_apply_panel_style()
	_refresh_rows()
	_update_panel_size()
	show()
	modulate.a = 1.0
	_panel.scale = Vector2.ONE
	if not Paper.still() and not Book.enabled():
		_panel.pivot_offset = _panel.size*0.5
		_transition = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_transition.tween_property(self,"modulate:a",1.0,0.19).from(0.0)
		_transition.tween_property(_panel,"scale",Vector2.ONE,0.3).from(Vector2(0.976,0.976))
		for i in mini(6,_rows.get_child_count()):
			Paper.reveal(_rows.get_child(i),0.05+i*0.036)


func close_panel() -> void:
	if _transition and _transition.is_valid():
		_transition.kill()
	if Paper.still() or Book.enabled():
		Book.turn(self,true,_binding)
		hide()
		return
	_transition = create_tween()
	_transition.tween_property(self,"modulate:a",0.0,0.13)
	_transition.tween_callback(hide)


func _build_shell() -> void:
	add_child(_book)
	_scrim = ColorRect.new()
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.color = Color(Paper.INK,0.48)
	_scrim.gui_input.connect(_on_scrim_input)
	add_child(_scrim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_panel)
	var book := HBoxContainer.new()
	book.add_theme_constant_override("separation",0)
	_panel.add_child(book)
	_binding = PanelContainer.new()
	_binding.item_rect_changed.connect(_book.queue_redraw)
	_binding.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	book.add_child(_binding)
	var spine := VBoxContainer.new()
	_binding.add_child(spine)
	var inset := MarginContainer.new()
	for side in ["left","right","top"]:
		inset.add_theme_constant_override("margin_"+side,24)
	spine.add_child(inset)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation",18)
	inset.add_child(left)
	var stamp := TextureRect.new()
	stamp.texture = Ink.POST
	stamp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stamp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stamp.custom_minimum_size = Vector2(96,96)
	left.add_child(stamp)
	_title = Label.new()
	_title.text = "旅程档案"
	_title.add_theme_font_override("font",Paper.HAND)
	_title.add_theme_font_size_override("font_size",32)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(_title)
	_new_button = Button.new()
	_new_button.text = "＋ 新建旅程"
	_new_button.pressed.connect(_request_new_journey)
	left.add_child(_new_button)
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spine.add_child(space)
	_garden = TextureRect.new()
	_garden.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_garden.stretch_mode = TextureRect.STRETCH_SCALE
	spine.add_child(_garden)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+side,24)
	book.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",18)
	margin.add_child(content)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation",14)
	content.add_child(header)
	_search_input = LineEdit.new()
	_search_input.placeholder_text = "搜索旅程名称"
	_search_input.clear_button_enabled = true
	_search_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_input.add_theme_font_override("font",Ink.Pen)
	_search_input.add_theme_font_size_override("font_size",17)
	_search_input.text_changed.connect(func(_value: String): _refresh_rows())
	header.add_child(_search_input)
	_show_archived = CheckBox.new()
	_show_archived.text = "显示已归档"
	_show_archived.add_theme_font_override("font",Ink.Pen)
	_show_archived.add_theme_font_size_override("font_size",16)
	_show_archived.toggled.connect(func(_enabled: bool): _refresh_rows())
	header.add_child(_show_archived)
	_close_button = Button.new()
	_close_button.text = "Esc  ×"
	_close_button.tooltip_text = "关闭旅程档案"
	_close_button.pressed.connect(close_panel)
	header.add_child(_close_button)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	content.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation",10)
	scroll.add_child(_rows)
	var foot := HBoxContainer.new()
	content.add_child(foot)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_override("font",Ink.Pen)
	_status.add_theme_font_size_override("font_size",16)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_status)
	foot.add_child(Paper.Sprig.new())
	_apply_panel_style()
	_apply_control_colors()
	_update_panel_size()


func _build_dialogs() -> void:
	_new_dialog = ConfirmationDialog.new()
	_new_dialog.title = "新建旅程"
	_new_dialog.ok_button_text = "创建并进入"
	_new_dialog.cancel_button_text = "取消"
	_new_name_input = LineEdit.new()
	_new_name_input.placeholder_text = "旅程名称，例如：和小玲小奈的家"
	_new_name_input.max_length = 48
	_new_name_input.custom_minimum_size = Vector2(430, 38)
	_new_dialog.get_label().get_parent().add_child(_new_name_input)
	_new_dialog.confirmed.connect(_confirm_new_journey)
	add_child(_new_dialog)

	_rename_dialog = ConfirmationDialog.new()
	_rename_dialog.title = "重命名旅程"
	_rename_dialog.ok_button_text = "保存名称"
	_rename_dialog.cancel_button_text = "取消"
	_rename_input = LineEdit.new()
	_rename_input.max_length = 48
	_rename_input.custom_minimum_size = Vector2(430, 38)
	_rename_dialog.get_label().get_parent().add_child(_rename_input)
	_rename_dialog.confirmed.connect(_confirm_rename)
	add_child(_rename_dialog)

	_archive_dialog = ConfirmationDialog.new()
	_archive_dialog.title = "归档旅程？"
	_archive_dialog.dialog_text = "旅程文件、聊天归档和心织记忆都会保留，可随时恢复。"
	_archive_dialog.ok_button_text = "归档"
	_archive_dialog.cancel_button_text = "取消"
	_archive_dialog.confirmed.connect(_confirm_archive)
	add_child(_archive_dialog)
	_style_dialogs()


func _refresh_rows() -> void:
	if not is_instance_valid(_rows):
		return
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var query := _search_input.text.strip_edges().to_lower() if is_instance_valid(_search_input) else ""
	var slots := Global.list_save_slots(bool(_show_archived.button_pressed) if is_instance_valid(_show_archived) else false)
	var visible_count := 0
	for slot in slots:
		if not query.is_empty() and query not in str(slot.get("display_name", "")).to_lower():
			continue
		_build_slot_row(slot)
		if slot.get("active",false):
			_rows.move_child(_rows.get_child(-1),0)
		visible_count += 1
	var recoverable := Global.list_recoverable_journeys()
	if not recoverable.is_empty():
		var separator := HSeparator.new()
		_rows.add_child(separator)
		var recovery_heading := Label.new()
		recovery_heading.text = "从聊天记录找回的旅程"
		recovery_heading.add_theme_font_size_override("font_size", 18)
		recovery_heading.add_theme_color_override("font_color", Color(ThemeMgr.get_current_theme_data().primary))
		_rows.add_child(recovery_heading)
		for summary in recoverable:
			_build_recovery_row(summary)
	if visible_count == 0 and recoverable.is_empty():
		var empty := Label.new()
		empty.text = "没有找到这段旅程，试试短一点的名字。" if not query.is_empty() else "还没有旅程。给第一本手记取个名字吧。"
		empty.custom_minimum_size.y = 114
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty.add_theme_font_override("font",Paper.HAND)
		empty.add_theme_font_size_override("font_size",18)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.add_theme_color_override("font_color", Color(ThemeMgr.get_current_theme_data().secondary, 0.96))
		_rows.add_child(empty)
	_set_status("%d 个旅程%s" % [visible_count, " · %d 个可恢复" % recoverable.size() if not recoverable.is_empty() else ""])


func _build_slot_row(slot: Dictionary) -> void:
	var data := ThemeMgr.get_current_theme_data()
	var active := bool(slot.get("active",false))
	var archived := bool(slot.get("archived",false))
	var card := PanelContainer.new()
	var tone := Color(data.text,0.045)
	if active:
		tone = Color("95b59b",0.19 if data.is_dark else 0.22)
	card.add_theme_stylebox_override("panel",Ink.paper(tone,18,16,17))
	_rows.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	card.add_child(row)
	var icon := TextureRect.new()
	icon.texture = Ink.POST if archived else (Ink.ACTIONS[3] if active else Ink.ACTIONS[1])
	icon.custom_minimum_size = Vector2(56,56)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 2)
	row.add_child(details)
	var name := Label.new()
	name.text = str(slot.get("display_name", "未命名旅程"))
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.tooltip_text = name.text
	name.add_theme_font_override("font",Paper.HAND)
	name.add_theme_font_size_override("font_size",22)
	name.add_theme_color_override("font_color", Color(data.text))
	details.add_child(name)
	var metadata := Label.new()
	var recovery := " · 部分恢复" if str(slot.get("recovery_kind", "complete")) == "conversation_only" else ""
	metadata.text = "%s · %d 条归档消息%s%s" % [
		CONVERSATION_ARCHIVE.format_local_timestamp(int(slot.get("updated_at", 0))),
		int(slot.get("message_count", 0)),
		recovery,
		" · 已归档" if bool(slot.get("archived", false)) else "",
	]
	metadata.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	metadata.tooltip_text = metadata.text
	metadata.add_theme_font_override("font",Ink.Pen)
	metadata.add_theme_font_size_override("font_size",15)
	metadata.add_theme_color_override("font_color",Color(data.text,0.76))
	details.add_child(metadata)
	var slot_id := str(slot.get("save_id", ""))
	if archived:
		_action(row,"恢复",_restore_slot.bind(slot_id))
		return
	_action(row,"改名",_request_rename.bind(slot_id,name.text))
	if not active:
		_action(row,"归档",_request_archive.bind(slot_id))
	var load_button := _action(row,"继续旅程" if active else "载入",_select_slot.bind(slot_id),active)
	load_button.disabled = not bool(slot.get("file_available",false))
	if load_button.disabled:
		load_button.tooltip_text = "找不到这段旅程的存档文件"


func _action(parent: Container, caption: String, callback: Callable, lead := false) -> Button:
	var b := Button.new()
	b.text = caption
	Paper.pill(b,lead,true,ThemeMgr.get_current_theme_data().is_dark)
	b.pressed.connect(callback,CONNECT_DEFERRED)
	parent.add_child(b)
	return b


func _build_recovery_row(summary: Dictionary) -> void:
	var data := ThemeMgr.get_current_theme_data()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_rows.add_child(row)
	var details := Label.new()
	details.text = "%s · %d 条消息 · 属性和日程将使用默认值" % [
		CONVERSATION_ARCHIVE.format_local_timestamp(int(summary.get("updated_at", 0))),
		int(summary.get("message_count", 0)),
	]
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_color_override("font_color", Color(data.text, 0.88))
	row.add_child(details)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_action(row,"恢复",_recover_journey.bind(str(summary.get("save_id",""))))


func _select_slot(slot_id: String) -> void:
	hide()
	journey_selected.emit(slot_id)


func _request_new_journey() -> void:
	_new_name_input.text = ""
	_new_dialog.popup_centered(Vector2i(_dialog_width(500), 170))
	_new_name_input.call_deferred("grab_focus")


func _confirm_new_journey() -> void:
	hide()
	new_journey_requested.emit(_new_name_input.text.strip_edges())


func _request_rename(slot_id: String, current_name: String) -> void:
	_rename_save_id = slot_id
	_rename_input.text = current_name
	_rename_dialog.popup_centered(Vector2i(_dialog_width(500), 170))
	_rename_input.call_deferred("select_all")
	_rename_input.call_deferred("grab_focus")


func _confirm_rename() -> void:
	var result: Dictionary = Global.rename_save_slot(_rename_save_id, _rename_input.text)
	_refresh_rows()
	_set_status(str(result.get("message", "重命名失败")), bool(result.get("ok", false)))


func _request_archive(slot_id: String) -> void:
	_archive_save_id = slot_id
	_archive_dialog.popup_centered(Vector2i(_dialog_width(480), 190))


func _confirm_archive() -> void:
	var result: Dictionary = Global.set_save_slot_archived(_archive_save_id, true)
	_refresh_rows()
	_set_status(str(result.get("message", "归档失败")), bool(result.get("ok", false)))


func _restore_slot(slot_id: String) -> void:
	var result: Dictionary = Global.set_save_slot_archived(slot_id, false)
	_refresh_rows()
	_set_status(str(result.get("message", "恢复失败")), bool(result.get("ok", false)))


func _recover_journey(slot_id: String) -> void:
	var result: Dictionary = Global.recover_archived_journey(slot_id)
	_refresh_rows()
	_set_status(str(result.get("message", "恢复失败")), bool(result.get("ok", false)))


func _set_status(text: String, success := true) -> void:
	if not is_instance_valid(_status):
		return
	_status.text = text
	_status.add_theme_color_override(
		"font_color",
		Color(ThemeMgr.get_current_theme_data().text, 0.74) if success else Color("#D9534F")
	)


func _on_scrim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		close_panel()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_panel()


func _on_theme_changed(_data: Dictionary) -> void:
	_style_dialogs()
	_apply_panel_style()
	_apply_control_colors()
	_refresh_rows()


func _apply_panel_style() -> void:
	if not is_instance_valid(_panel):
		return
	var data := ThemeMgr.get_current_theme_data()
	var fill := Color("fffaf0") if ThemeMgr.current_theme_name=="haru" else Color(data.bg)
	_panel.add_theme_stylebox_override("panel",Ink.paper(fill,24))
	var trim := fill.lerp(Color(data.text),0.06) if data.is_dark else fill.lerp(Paper.KRAFT,0.75)
	var edge := Ink.paper(trim,24)
	edge.corner_radius_top_right = 0
	edge.corner_radius_bottom_right = 0
	_binding.add_theme_stylebox_override("panel",edge)
	_garden.texture = Ink.GARDEN_NIGHT if data.is_dark else Ink.GARDEN
	_book.bind_panel(_panel,_binding,_scrim)


func _style_dialogs() -> void:
	var data := ThemeMgr.get_current_theme_data()
	for dialog in [_new_dialog,_rename_dialog,_archive_dialog]:
		dialog.add_theme_stylebox_override("panel",Ink.paper(Color(data.bg),16,24,18))
		dialog.get_label().add_theme_font_override("font",Ink.Pen)
		dialog.get_label().add_theme_font_size_override("font_size",16)
		Paper.pill(dialog.get_ok_button(),true,true,data.is_dark)
		Paper.pill(dialog.get_cancel_button(),false,true,data.is_dark)
	for input in [_rename_input,_new_name_input]:
		input.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		input.add_theme_font_size_override("font_size",18)
		input.add_theme_stylebox_override("normal",Ink.paper(Color(data.text,0.08),20,16,8))


func _apply_control_colors() -> void:
	var data := ThemeMgr.get_current_theme_data()
	_title.add_theme_color_override("font_color", Color(data.text) if data.is_dark else Ink.FOCUS)
	Paper.pill(_close_button,false,true,data.is_dark)
	Paper.pill(_new_button,true,false,data.is_dark)
	_search_input.add_theme_stylebox_override("normal",Ink.paper(Color(data.text,0.065),21,17,10))
	if is_instance_valid(_show_archived):
		Paper.text_color(_show_archived,Color(data.text,0.94))
		for state in ["normal","hover","pressed","hover_pressed"]:
			var bg := Color(data.text,0.06) if state=="hover" else Color.TRANSPARENT
			if state in ["pressed","hover_pressed"]:
				bg = Color("8cb39a",0.24)
			_show_archived.add_theme_stylebox_override(state,Ink.paper(bg,20,10,6))
	if is_instance_valid(_search_input):
		_search_input.add_theme_color_override("font_color", Color(data.text))
		_search_input.add_theme_color_override("font_placeholder_color", Color(data.text, 0.62))
		_search_input.add_theme_color_override("caret_color", Color(data.primary))
	if is_instance_valid(_status):
		_status.add_theme_color_override("font_color", Color(data.text, 0.74))


func _update_panel_size() -> void:
	if not is_instance_valid(_panel):
		return
	var viewport := get_viewport_rect().size
	var width := minf(1050.0,viewport.x-28)
	var height := clampf(275.0+_rows.get_child_count()*98.0,494.0,630.0)
	_panel.custom_minimum_size = Vector2(width,minf(height,viewport.y-80))
	if Book.enabled():
		_panel.custom_minimum_size = Vector2(minf(1220,viewport.x*0.854),minf(780,viewport.y*0.814))
	_binding.custom_minimum_size.x = 204 if width<930 else 238
	_garden.custom_minimum_size.y = _binding.custom_minimum_size.x*0.56


func _dialog_width(preferred: int) -> int:
	return mini(preferred, maxi(320, int(get_viewport_rect().size.x) - 32))
