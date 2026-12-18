extends Control

## 只有启动场景播放片头。退出小家或工坊时直接回主菜单。
const Ink := preload("res://scenes/SharedHome/HomeInk.gd")
const Book := preload("res://scripts/ui/HomeBook.gd")
var _edition: Button
const Paper := preload("res://scripts/ui/MorningPaper.gd")
const Dawn := preload("res://scenes/MainMenu/DawnWindow.gd")
const Wizard := preload("res://scenes/MainMenu/FirstRunWizard.gd")
const Sounds := preload("res://scenes/SharedHome/HomeSounds.gd")
const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const MENU := "res://scenes/MainMenu/MainMenu.tscn"
const HOME := "res://scenes/SharedHome/SharedHome.tscn"
const PAGES := [
	["天还没亮","小奈趴在窗边，轻轻敲了敲花盆。","「小玲，快看。昨天还只有一片叶子呢。」"],
	["多摆一只杯子","小玲刚放下茶，又折回了厨房。","「再拿一只吧。靠窗的位置要留着呀。」"],
	["给今天回家的人","晨光落在窗台上。花盆底下，压着一封信。","「门没锁。茶凉了就叫我，再泡一壶。」"]
]
enum Stage { TITLE, STORY, SOUND, DIALOGUE }
const TITLE_TIME := 1.85
const PAGE_TIME := 4.4
var stage := Stage.TITLE
var art := Dawn.new()
var _page_center := CenterContainer.new()
var sheet := PanelContainer.new()
var column := VBoxContainer.new()
var skip: Button
var _wizard: Control
var _preview := AudioStreamPlayer.new()
var _elapsed := 0.0
var _first := true
var _replay := false
var _display: Dictionary
var _audio: Dictionary
var _welcome: Dictionary
var _status: Label
var _leaving := false
var _local: Button
var _online: Button
var _rule: Paper.Rule
var _turn: Tween
var _badge: TextureRect
var _slide := 0.0


func _ready() -> void:
	_replay = get_tree().has_meta("replay_welcome")
	if _replay:
		get_tree().remove_meta("replay_welcome")
	_display = Settings.settings.display.duplicate()
	_audio = Settings.settings.audio.duplicate()
	_welcome = Settings.settings.welcome.duplicate()
	_first = _replay or not _welcome.completed
	if _first and Global.is_state_loaded():
		var memory := Memory.new()
		memory.local_only = _welcome.local_lines
		memory.open("user://SpringHaven/shared_home/%s.json" % Global.get_active_save_id())
		_welcome.local_lines = memory.local_only
	add_child(_preview)
	art.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(art)
	_page_center.mouse_filter = MOUSE_FILTER_IGNORE
	_page_center.use_top_left = true
	add_child(_page_center)
	_page_center.add_child(sheet)
	sheet.add_theme_stylebox_override("panel",Ink.paper(Color("fffaf0"),26,38,30,true))
	sheet.add_child(column)
	column.add_theme_constant_override("separation",12 if Book.enabled() else 18)
	if Book.enabled():
		sheet.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	sheet.hide()
	skip = _button("Skip","跳过    Esc",_skip)
	skip.add_theme_stylebox_override("normal",Ink.paper(Ink.SHEET,22,16,5,true))
	add_child(skip)
	skip.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	skip.grow_horizontal = GROW_DIRECTION_BEGIN
	skip.offset_right = -32
	skip.offset_top = 24
	skip.offset_left = -172
	skip.offset_bottom = 66
	_edition = _button("Edition","全屏封面" if Book.enabled() else "绘本模式",_toggle_edition)
	_edition.add_theme_stylebox_override("normal",Ink.paper(Ink.SHEET,22,16,5,true))
	add_child(_edition)
	_edition.position = Vector2(32,20)
	_edition.hide()
	resized.connect(_layout)
	_layout()
	if not _first and not _welcome.short_intro:
		_leave.bind(MENU).call_deferred()
	elif _replay:
		_story(0)


func _toggle_edition() -> void:
	if not Book.toggle():
		_edition.text = "样式保存失败"
		return
	_edition.text = "全屏封面" if Book.enabled() else "绘本模式"
	sheet.add_theme_stylebox_override("panel",StyleBoxEmpty.new() if Book.enabled() else Ink.paper(Color("fffaf0"),26,38,30,true))
	column.add_theme_constant_override("separation",12 if Book.enabled() else 18)
	_elapsed = 0
	art.queue_redraw()
	_layout()


func _layout() -> void:
	# 换页时新标签还未分配宽度。由容器在换行完成后居中，避免用临时行高定位按钮。
	var bound := Book.enabled()
	art.material = Book.paper_material() if bound and not art.emblem else null
	var width := minf(556,size.x*0.342) if bound else minf(568,size.x*0.5-26)
	var x := size.x*0.693 if bound else minf(size.x*0.733,size.x-width*0.5-28)+_slide
	sheet.custom_minimum_size.x = width
	_page_center.position = Vector2(x,size.y*(0.487 if bound else 0.50)).round()


func _set_slide(value: float) -> void:
	_slide = value
	_layout()


func _animate_page(direction: float) -> void:
	if _turn and _turn.is_valid():
		_turn.kill()
	_set_slide(0.0)
	if Paper.still() or Book.enabled():
		return
	_turn = create_tween().set_parallel(true).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_turn.tween_method(_set_slide,20.0*direction,0.0,0.34)
	_turn.tween_property(_badge,"rotation",0.0,0.44).from(-0.27*direction).set_trans(Tween.TRANS_BACK)
	Paper.unfold(column)


func _process(delta: float) -> void:
	if _leaving:
		return
	_elapsed += delta
	if not Paper.still():
		art.seconds += delta
		art.queue_redraw()
	elif stage==Stage.TITLE and art.seconds<1.0:
		art.seconds = 1.0
		art.queue_redraw()
	if stage==Stage.TITLE:
		if _elapsed>=TITLE_TIME:
			if _first:
				_story(0)
			else:
				_leave(MENU)
	elif stage==Stage.STORY:
		art.dawn = float(art.page)*0.5 if Paper.still() else smoothstep(0,2.4,art.page+_elapsed/PAGE_TIME)
		if not Paper.still() and is_instance_valid(_rule):
			_rule.progress = _elapsed/PAGE_TIME
			_rule.queue_redraw()
		if _elapsed>=PAGE_TIME:
			_next()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or (_wizard and _wizard.visible):
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_skip()
	elif event.is_action_pressed("ui_accept") and stage<=Stage.STORY:
		get_viewport().set_input_as_handled()
		_next()


func _skip() -> void:
	if not _first:
		_leave(MENU)
	elif stage<=Stage.STORY:
		_sound()
	elif stage==Stage.DIALOGUE:
		_sound()
	elif _replay:
		_leave(MENU)


func _next() -> void:
	if stage==Stage.TITLE:
		if _first:
			_story(0)
		else:
			_leave(MENU)
	elif stage==Stage.STORY:
		if art.page+1<PAGES.size():
			_story(art.page+1)
		else:
			_sound()


func _reset(next: Stage, caption: String, title: String, motif: Texture2D, direction := 1.0) -> void:
	if stage==Stage.TITLE and not _replay and _elapsed>0.1:
		Paper.dissolve(self)
	if stage!=Stage.TITLE:
		Book.turn(self,direction<0)
	stage = next
	_elapsed = 0
	art.emblem = false
	skip.visible = stage==Stage.STORY
	_edition.visible = skip.visible
	if stage>=Stage.SOUND:
		art.page = 2
		art.dawn = 1
	for c in column.get_children():
		column.remove_child(c)
		c.queue_free()
	art.queue_redraw()
	var row := _row()
	_badge = TextureRect.new()
	_badge.texture = motif
	_badge.custom_minimum_size = Vector2(49,49)
	_badge.pivot_offset = Vector2(24,24)
	_badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_badge)
	row.add_child(_label(caption,18,Ink.FOCUS))
	row.add_child(Paper.Sprig.new())
	column.add_child(_label(title,36,Ink.INK))
	sheet.show()
	_animate_page.call_deferred(direction)


func _story(index: int) -> void:
	var direction := -1.0 if index<art.page else 1.0
	art.page = index
	if Paper.still():
		art.dawn = float(index)*0.5
	art.turned_at = art.seconds
	var data: Array = PAGES[index]
	_reset(Stage.STORY,"初见手记    %d / 3" % (index+1),data[0],[Ink.SPROUT,Ink.ACTIONS[0],Ink.POST][index],direction)
	column.add_child(_label(data[1],20,Ink.SOFT))
	column.add_child(_label(data[2],22,Ink.FOCUS))
	_rule = Paper.Rule.new()
	_rule.tint = Color(Paper.PINE,0.25)
	column.add_child(_rule)
	var row := _row()
	row.add_child(_button("Previous","上一页" if index>0 else "重新读",_story.bind(maxi(0,index-1))))
	row.add_child(_button("Next","翻一页" if index<2 else "打开信封",_next,true))


func _sound() -> void:
	_reset(Stage.SOUND,"回家之前    1 / 2","让小家舒服一点",Ink.RADIO,-1.0 if stage==Stage.DIALOGUE else 1.0)
	var row := _row()
	row.add_child(_label("显示方式"))
	var modes := OptionButton.new()
	modes.name = "DisplayMode"
	modes.add_item("全屏")
	var keys := Settings.RESOLUTIONS.keys()
	for key in keys:
		modes.add_item("窗口   "+str(key))
	modes.select(0 if _display.fullscreen else maxi(0,keys.find(_display.resolution))+1)
	modes.item_selected.connect(func(id: int):
		_display.fullscreen = id==0
		if id>0:
			_display.resolution = keys[id-1]
	)
	_style(modes,false)
	row.add_child(modes)
	_volume("master","小家音效")
	_volume("music","背景音乐")
	row = _row()
	row.add_child(_button("Listen","试听杯子声",_listen))
	var splash := CheckButton.new()
	splash.name = "ShortIntro"
	splash.text = "下次播放短开屏"
	splash.button_pressed = _welcome.short_intro
	splash.toggled.connect(func(on: bool): _welcome.short_intro = on)
	_style(splash,false)
	row.add_child(splash)
	column.add_child(_label("进屋后生效。以后可以从主菜单重看引导。",16,Paper.PINE))
	row = _row()
	row.add_child(_button("Read","重读故事",_story.bind(0)))
	if _replay:
		row.add_child(_button("Cancel","返回菜单",_leave.bind(MENU)))
	row.add_child(_button("Continue","选对话方式",_dialogue,true))


func _volume(key: String, caption: String) -> void:
	var row := _row()
	row.add_child(_label(caption))
	var slider := HSlider.new()
	slider.name = key.capitalize()+"Level"
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.value = roundf(float(_audio[key])*100.0)
	slider.custom_minimum_size.x = 212
	slider.size_flags_vertical = SIZE_SHRINK_CENTER
	slider.add_theme_stylebox_override("slider",Paper.sheet(Paper.KRAFT,2,4))
	slider.add_theme_stylebox_override("grabber_area",Paper.sheet(Paper.MOSS,2,4))
	slider.add_theme_stylebox_override("grabber_area_highlight",Paper.sheet(Paper.PINE,2,4))
	var value := _label("%d%%" % slider.value,17,Paper.PINE)
	value.custom_minimum_size.x = 58
	value.size_flags_horizontal = SIZE_SHRINK_END
	slider.value_changed.connect(func(level: float):
		_audio[key] = level/100.0
		value.text = "%d%%" % level
		if key=="master":
			_preview.volume_db = Sounds.meal_db(_audio.master,_audio.breakfast)
	)
	row.add_child(slider)
	row.add_child(value)


func _listen() -> void:
	if not _preview.stream:
		var sounds := Sounds.new()
		_preview.stream = sounds.breakfast_clip("cup")
		sounds.free()
	_preview.volume_db = Sounds.meal_db(_audio.master,_audio.breakfast)
	_preview.play()


func _dialogue() -> void:
	_reset(Stage.DIALOGUE,"回家之前    2 / 2","听她们聊聊天",Ink.ACTIONS[1])
	_local = _button("Local","用本地台词",_select.bind(true))
	_online = _button("Provider","优先用模型",_select.bind(false))
	var row := _row()
	row.add_child(_local)
	row.add_child(_online)
	_status = _label("",18,Paper.PINE)
	_status.custom_minimum_size.y = 62
	column.add_child(_status)
	_select(_welcome.local_lines)
	var config := _button("Connect","配置或测试模型",_configure)
	column.add_child(config)
	column.add_child(_label("进屋后按 Tab 走近她们，按 B 一起吃早餐。",17,Paper.INK))
	if not Global.is_state_loaded():
		column.add_child(_label("当前没有可用旅程。这次可以参观，手记不会保存。",16,Paper.SEAL))
	row = _row()
	row.add_child(_button("Back","上一步",_sound))
	row.add_child(_button("GoHome","回到双人小家",_finish,true))


func _select(local: bool) -> void:
	_welcome.local_lines = local
	_style(_local,local)
	_style(_online,not local)
	_local.text = ("已选  ·  " if local else "")+"本地台词"
	_online.text = ("" if local else "已选  ·  ")+"优先用模型"
	Paper.reveal(_status)
	_status.text = "小家使用写好的对白，无需密钥。她们照常做饭、读书，也会记得昨天的事。" if local else "部分闲聊会向主用或备用模型发送人设、心情和相关小家经历，可能收费。按 F8 查看来源。"


func _configure() -> void:
	if not CompanionCore.is_active():
		_status.text = "对话核心还未连接。可以先用本地台词回家，稍后在主菜单的游戏设置里配置模型。"
		return
	if not is_instance_valid(_wizard):
		_wizard = Wizard.new()
		_wizard.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		add_child(_wizard)
		_wizard.wizard_completed.connect(_select.bind(false))
		_wizard.visibility_changed.connect(func(): sheet.visible = not _wizard.visible)
	_wizard.open_wizard()


func _finish() -> void:
	if _leaving:
		return
	var old := Settings.settings.duplicate(true)
	_welcome.completed = true
	Settings.settings.display = _display.duplicate()
	Settings.settings.audio = _audio.duplicate()
	Settings.settings.welcome = _welcome.duplicate()
	if not Settings.save():
		Settings.settings = old
		_status.text = "设置保存失败。请检查存档目录后重试，或先用本地台词参观。"
		if not column.has_node("Visit"):
			column.add_child(_button("Visit","暂不保存，先参观",_visit))
		return
	Settings.apply_display()
	Audio.apply_volume()
	Audio.play_default_music()
	get_tree().set_meta("welcome_local_lines",_welcome.local_lines)
	_leave(HOME)


func _visit() -> void:
	get_tree().set_meta("welcome_visit",true)
	_leave(HOME)


func _leave(scene: String) -> void:
	if _leaving:
		return
	_leaving = true
	if scene==MENU and (_elapsed>0.1 or _replay):
		Paper.dissolve(self)
	if not UI.switch_scene(scene):
		_leaving = false
		if get_tree().has_meta("welcome_local_lines"):
			get_tree().remove_meta("welcome_local_lines")
		if get_tree().has_meta("welcome_visit"):
			get_tree().remove_meta("welcome_visit")
		if is_instance_valid(_status):
			_status.text = "无法进入小家，请检查游戏文件并重试。"


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",16)
	column.add_child(row)
	return row


func _label(value: String, font_size := 19, tint := Paper.INK) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font",Paper.HAND)
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",tint)
	label.text = value
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _style(button: Button, active: bool) -> void:
	Paper.pill(button,active)
	if button is OptionButton or button is CheckButton:
		button.add_theme_color_override("icon_normal_color",Ink.FOCUS)


func _button(id: String, caption: String, action: Callable, active := false) -> Button:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.pressed.connect(action)
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	_style(button,active)
	return button
