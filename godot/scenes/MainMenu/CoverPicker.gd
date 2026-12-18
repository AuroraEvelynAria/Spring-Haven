extends Control

const Clock := preload("res://scripts/ui/CoverClock.gd")
const Ink := preload("res://scenes/SharedHome/HomeInk.gd")
const Paper := preload("res://scripts/ui/MorningPaper.gd")
const RAIN := preload("res://assets/shared_home/hud/shower.svg")
const NOON := preload("res://assets/shared_home/hud/noon.svg")
const SYMBOLS := [Ink.SUN,NOON,Ink.DUSK,Ink.MOON]
signal changed

# 预览时段只留在当前菜单，天气偏好单独保存。
var preview := -1
var _periods: Array[Button] = []
var _weather: Array[Button] = []
var _hint := Label.new()
var _panel := PanelContainer.new()
var _trigger: Button


func attach(trigger: Button) -> void:
	_trigger = trigger
	trigger.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	trigger.add_theme_constant_override("icon_max_width",32)
	trigger.add_theme_constant_override("h_separation",7)
	trigger.tooltip_text = "预览其他时段，选择封面天气"
	trigger.pressed.connect(open)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hide()
	mouse_filter = MOUSE_FILTER_STOP
	add_child(_panel)
	_panel.mouse_filter = MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel",Ink.paper(Color("fffaef"),22,20,18,true))
	_panel.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	_panel.grow_horizontal = GROW_DIRECTION_BEGIN
	_panel.offset_right = -24
	_panel.offset_top = 84
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",13)
	_panel.add_child(column)
	var title := HBoxContainer.new()
	column.add_child(title)
	var caption := Label.new()
	caption.text = "窗外的时光"
	caption.add_theme_font_override("font",Paper.HAND)
	caption.add_theme_font_size_override("font_size",22)
	caption.add_theme_color_override("font_color",Ink.FOCUS)
	caption.size_flags_horizontal = SIZE_EXPAND_FILL
	title.add_child(caption)
	var close := _choice(title,"收起",dismiss)
	close.size_flags_horizontal = SIZE_SHRINK_END
	Paper.pill(close,false,true)
	var times := HBoxContainer.new()
	times.add_theme_constant_override("separation",6)
	column.add_child(times)
	for i in Clock.NAMES.size():
		_periods.append(_choice(times,Clock.NAMES[i],_set_time.bind(i)))
	_periods.append(_choice(column,"跟随本机时间",_set_time.bind(-1)))
	var rule := Paper.Rule.new()
	rule.tint = Color(Ink.SOFT,0.24)
	column.add_child(rule)
	var weather := HBoxContainer.new()
	weather.add_theme_constant_override("separation",6)
	column.add_child(weather)
	for i in Clock.WEATHER.size():
		_weather.append(_choice(weather,["每日天气","晴天","雨天"][i],_set_weather.bind(i)))
	_hint.add_theme_font_override("font",Ink.Pen)
	_hint.add_theme_font_size_override("font_size",15)
	_hint.add_theme_color_override("font_color",Ink.SOFT)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_hint)


func _choice(parent: Container, caption: String, action: Callable) -> Button:
	var button := Button.new()
	parent.add_child(button)
	button.text = caption
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.pressed.connect(action)
	return button


func refresh(sky: Vector2i) -> void:
	var pref := str(Settings.settings.ui.cover_weather)
	_trigger.icon = RAIN if sky.y==1 else SYMBOLS[sky.x]
	_trigger.text = Clock.NAMES[sky.x]+(" · 雨" if sky.y==1 else " · 晴")
	for i in _periods.size():
		Paper.pill(_periods[i],i==(4 if preview==-1 else preview),true)
	for i in _weather.size():
		Paper.pill(_weather[i],Clock.WEATHER[i]==pref,true)
	_hint.text = "时段仅供预览，天气选择会保留。" if preview!=-1 else "每日天气按本机日期变化。"


func open() -> void:
	show()
	Paper.reveal(_panel)
	_periods[preview].grab_focus.call_deferred()


func dismiss() -> void:
	hide()
	_trigger.grab_focus()


func _set_time(id: int) -> void:
	preview = id
	changed.emit()


func _set_weather(id: int) -> void:
	var old := str(Settings.settings.ui.cover_weather)
	Settings.settings.ui.cover_weather = Clock.WEATHER[id]
	if not Settings.save():
		Settings.settings.ui.cover_weather = old
		_hint.text = "天气保存失败，请稍后重试。"
		return
	changed.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		accept_event()
		dismiss()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		dismiss()
