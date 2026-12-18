extends CanvasLayer

const Plan := preload("res://scenes/SharedHome/HomePlan.gd")
const LightingType := preload("res://scenes/SharedHome/HomeLight.gd")
const Life := preload("res://scenes/SharedHome/HomeLife.gd")
const Together := preload("res://scenes/SharedHome/HomeTogether.gd")
const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const Journal := preload("res://scenes/SharedHome/HomeJournal.gd")
const Paper := preload("res://scripts/ui/MorningPaper.gd")
const INK := Paper.INK
const PAPER := Paper.PAPER
const ACTIVE := Color("e2b78d")
const DARK := Color("333628ed")
var _drawer := VBoxContainer.new()
var _plate: Button
var _note := PanelContainer.new()
var _note_time := 0.0
var _home: Node3D
var _clock: Label
var _top := HBoxContainer.new()
var _bar := VBoxContainer.new()
var _switches := GridContainer.new()
var _tip: Label
var _bubble: Label
var _who := -1
var _duration := 0.0
var _notice: Label
var _notice_time := 0.0
var _friends: Array[Button] = []
var _lamps: Array[Button] = []
var _pause: Button
var _api: Button
var _view: Button
var _auto: Button
var _story: Label
var _brunch: Button
var _move_table: Button
var _breakfast_action: Button
var _vision: Label
var journal := Journal.new()
var _offer: Button
var _activity := PanelContainer.new()
var _stage := Label.new()
var _act: Button
var _end: Button
var _choices: Array[Button] = []
var _meter := ProgressBar.new()


func _style(color: Color, radius := 5) -> StyleBoxFlat:
	return Paper.sheet(color,14,8,radius>4)


func _accent(button: Button) -> void:
	button.add_theme_stylebox_override("normal",_style(Paper.PINE))
	for state in ["hover","pressed","disabled"]:
		button.add_theme_stylebox_override(state,_style(Paper.SEAL.darkened(0.22)))
	Paper.text_color(button,PAPER)


func _toggle_drawer() -> void:
	_drawer.visible = not _drawer.visible
	_bar.get_node("MoreHomeActions").text = "收起布置    －" if _drawer.visible else "灯光与布置   ＋"
	_bar.reset_size.call_deferred()


func _button(parent: Node, text: String, action: Callable, size := 15) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",size)
	for state in ["normal","hover","pressed","disabled"]:
		var color := PAPER if state=="normal" else ACTIVE
		b.add_theme_stylebox_override(state,_style(color))
	for key in ["font_color","font_hover_color","font_pressed_color","font_disabled_color"]:
		b.add_theme_color_override(key,INK)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _label(size: int, light := false) -> Label:
	var label := Label.new()
	add_child(label)
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_stylebox_override("normal",_style(PAPER if light else DARK,12))
	label.add_theme_color_override("font_color",INK if light else PAPER)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func build(home: Node3D) -> void:
	_home = home
	layer = 7
	_clock = _label(19,true)
	_clock.position = Vector2(22,20)
	_clock.add_theme_color_override("font_color",Paper.PINE)
	_clock.add_theme_font_override("font",Paper.HAND)
	add_child(_top)
	_top.add_theme_constant_override("separation",8)
	_pause = _button(_top,"暂停",home.toggle_pause)
	_button(_top,"换时段",home.jump_period)
	_button(_top,"约喝茶",home.life.invite)
	_view = _button(_top,"走进小家  Tab",home.toggle_view)
	_accent(_view)
	_button(_top,"返回菜单" if home.closed.get_connections().is_empty() else "返回工坊",home.leave)
	add_child(_bar)
	_bar.add_theme_constant_override("separation",8)
	_story = _label(16)
	_story.hide()
	for i in 2:
		var b := _button(_bar,"",home.watch.bind(i),16)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(188,65)
		var style := _style(PAPER)
		style.border_width_left = 5
		style.border_color = Paper.MOSS if i==0 else Paper.SEAL
		b.add_theme_stylebox_override("normal",style)
		_friends.append(b)
	var cameras := HBoxContainer.new()
	_bar.add_child(cameras)
	_button(cameras,"全屋  0",home.watch.bind(-1),15).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_auto = _button(cameras,"跟拍  C",home.toggle_watch,15)
	_auto.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_auto.tooltip_text = "她们说话时自动拉近镜头。拖动或缩放切回手动。"
	var invite := _button(_bar,"一起做点事    Q",home.notebook.bind(0),16)
	_accent(invite)
	var pages := HBoxContainer.new()
	_bar.add_child(pages)
	_button(pages,"手记  J",home.notebook.bind(1)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(pages,"故事  K",home.notebook.bind(2)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brunch = _button(_bar,"跳到早餐   B",home.breakfast_button,15)
	_brunch.tooltip_text = "快进到下一次早餐，正在吃早饭时可以随时加入"
	var more := _button(_bar,"灯光与布置   ＋",_toggle_drawer)
	more.name = "MoreHomeActions"
	more.tooltip_text = "调整灯光、移动餐桌、观察视线或切换对话模式"
	_bar.add_child(_drawer)
	_drawer.hide()
	_drawer.add_theme_constant_override("separation",6)
	_switches.columns = 2
	_drawer.add_child(_switches)
	_switches.add_theme_constant_override("h_separation",6)
	_switches.add_theme_constant_override("v_separation",6)
	for i in 4:
		var light := _button(_switches,Plan.ROOMS[i],home.toggle_light.bind(i),14)
		light.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		light.tooltip_text = "切换房间灯光，再按两次恢复自动感应"
		_lamps.append(light)
	_move_table = _button(_drawer,"移动餐桌   M",home.change_layout,15)
	_button(_drawer,"她们的视线   V",func(): home.vision_view = not home.vision_view)
	_api = _button(_drawer,"联网对话",func(): home.set_dialogue(not home.dialogue.enabled))
	_api.tooltip_text = "点击切换联网对话或本地台词。联网仅发送活动与时段。"
	_plate = _button(self,"吃掉留给你的吐司   Y",home.breakfast.take_plate,16)
	_accent(_plate)
	_plate.hide()
	_build_note()
	_vision = _label(15)
	_vision.hide()
	_breakfast_action = _button(self,"",_breakfast_help,16)
	_accent(_breakfast_action)
	_breakfast_action.hide()
	_tip = _label(14)
	_notice = _label(16)
	_notice.hide()
	_bubble = _label(17,true)
	_bubble.hide()
	_offer = _button(self,"",home.accept_offer)
	_offer.add_theme_stylebox_override("normal",_style(ACTIVE))
	_offer.hide()
	_build_activity()
	add_child(journal)
	view_changed()


func _build_note() -> void:
	add_child(_note)
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note.add_theme_stylebox_override("panel",Paper.sheet(PAPER,22,15,true))
	var page := VBoxContainer.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note.add_child(page)
	var title := Label.new()
	title.text = "睡得好吗？"
	title.add_theme_font_override("font",Paper.HAND)
	title.add_theme_font_size_override("font_size",25)
	title.add_theme_color_override("font_color",Paper.PINE)
	page.add_child(title)
	page.add_child(Paper.Rule.new())
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(line)
	line.add_child(Paper.Sprig.new())
	var from := Label.new()
	from.text = "小玲  &  小奈"
	from.add_theme_font_size_override("font_size",17)
	from.add_theme_color_override("font_color",Paper.SEAL.darkened(0.21))
	line.add_child(from)
	_note.rotation = -0.037
	_note.hide()
	_home.breakfast.note_opened.connect(func():
		_note_time = 5.0
		_notice_time = 0.0
	)


func _build_activity() -> void:
	add_child(_activity)
	_activity.add_theme_stylebox_override("panel",_style(DARK,14))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",11)
	_activity.add_child(row)
	row.add_child(_stage)
	_stage.add_theme_font_size_override("font_size",16)
	_stage.add_theme_color_override("font_color",PAPER)
	_meter.custom_minimum_size = Vector2(180,9)
	_meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_meter.show_percentage = false
	_meter.max_value = 1
	_meter.step = 0.002
	_meter.add_theme_stylebox_override("background",_style(Color("554553"),4))
	_meter.add_theme_stylebox_override("fill",_style(ACTIVE,4))
	row.add_child(_meter)
	for i in 3:
		_choices.append(_button(row,"%d  %s" % [i+1,Memory.TASTES[i]],_home.together.act.bind(i)))
	_act = _button(row,"",_home.together.act)
	_act.add_theme_stylebox_override("normal",_style(ACTIVE))
	_end = _button(row,"先放下  X",_home.end_activity)
	_activity.hide()


func refresh_activity() -> void:
	var coop: Together = _home.together
	_activity.visible = coop.active()
	if not coop.active():
		return
	if coop.phase==Together.Phase.TRAVEL:
		_notice_time = 0.0
	var i := coop.index
	var name: String = Life.NAMES[coop.partner]
	var text: String = name+"   ·   "+Together.TITLES[i]
	var ready := coop.phase==Together.Phase.READY and coop.nearby
	var done := coop.phase==Together.Phase.FINISHED
	if not coop.nearby and not done:
		text = "去%s找%s   ·   靠近她或按 Tab 切回俯视" % [Plan.ROOMS[Together.ROOMS[i]],name]
	elif coop.phase==Together.Phase.TRAVEL:
		text = name+"正走向"+Plan.ROOMS[Together.ROOMS[i]]
	elif done:
		text = "第 %d 页  ·  已夹好书签" % _home.memory.page if i==1 else Together.TITLES[i]+"  ·  完成"
	_stage.text = text
	_meter.visible = coop.phase==Together.Phase.WORK
	_meter.value = coop.progress
	for n in 3:
		_choices[n].visible = ready and i==0
		if _choices[n].visible:
			_choices[n].modulate = ACTIVE if n==_home.memory.flavour else Color.WHITE
	_act.visible = (ready and i!=0) or (done and i==1 and coop.nearby)
	_act.text = coop.action_label()+"   E"
	_end.text = ("去喝茶   X" if i==0 else "收好   X") if done else "先放下   X"
	_activity.reset_size()


func view_changed() -> void:
	var walking: bool = _home.player != null
	_bar.visible = not walking
	_top.visible = not walking


func speak(i: int, text: String) -> void:
	_who = i
	_duration = 3.72
	_bubble.text = Life.NAMES[i]+"   "+text
	var sheet := _style(PAPER)
	sheet.border_width_bottom = 3
	sheet.border_color = Paper.MOSS if i==0 else Paper.SEAL
	_bubble.add_theme_stylebox_override("normal",sheet)
	if _home.together.task=="read":
		_duration = 4.0
	_bubble.reset_size()


func notice(text: String) -> void:
	_notice.text = text
	_notice.reset_size()
	_notice_time = 2.2


func _breakfast_help() -> void:
	if not _home.breakfast.joined:
		_home.breakfast_button()
	else:
		_home.breakfast.help()


func _vision_status(i: int) -> String:
	var life: Life = _home.life
	if life.sleeping[i]:
		return Life.NAMES[i]+"  熟睡中"
	var objects := PackedStringArray()
	if life.sees_friend(i):
		objects.append(Life.NAMES[1-i])
	if life._seen_player[i]:
		objects.append("你")
	if life.can_see(i,_home.plan.table_at()+Vector3.UP*0.84):
		objects.append("餐桌")
	return Life.NAMES[i]+" 看见  "+("—" if objects.is_empty() else "、".join(objects))


func refresh(delta: float) -> void:
	var size := get_viewport().get_visible_rect().size
	var walking: bool = _home.player != null
	var sun: LightingType = _home.sun
	var life: Life = _home.life
	var meal := life.breakfast
	_brunch.text = ("退出早餐   X" if meal.joined else "加入早餐   B") if meal.active() else "跳到早餐   B"
	_brunch.visible = not meal.active() or meal.joined
	_plate.visible = _home.memory.has_plate() and not meal.active() and not life.paused and not life.together.active()
	if _plate.visible:
		_plate.reset_size()
		_plate.position = Vector2((size.x-_plate.size.x)/2,size.y-67)
	_move_table.tooltip_text = "当前位置  "+Plan.ARRANGEMENTS[_home.plan.layout]+"    ·    V 查看两人的视线"
	_move_table.text = "等空位搬桌   M" if _home._layout_due>=0 else "移动桌椅   M"
	if not life.paused:
		_note_time = maxf(0,_note_time-delta)
	_note.visible = _note_time>0 and not life.paused and not meal.active()
	if _note.visible:
		_note.position = Vector2(size.x-_note.size.x-45,185 if _home.vision_view else 95)
		_note.modulate.a = minf(smoothstep(0,0.28,_note_time),smoothstep(0,0.18,5.0-_note_time))
	_vision.visible = _home.vision_view
	if _vision.visible:
		_vision.text = _vision_status(0)+"     /     "+_vision_status(1)+"     ·    V"
		_vision.reset_size()
		_vision.position = Vector2(size.x-_vision.size.x-22,123 if _notice_time>0 else 72)
	_breakfast_action.visible = meal.active() and not life.paused
	if _breakfast_action.visible:
		var help := "加入  B"
		if meal.joined:
			help = "完成" if meal.helped() else meal.HELP[meal.help_index()]+"  E"
		_breakfast_action.disabled = meal.joined and meal.helped()
		var caption: String = meal.TITLES[meal.phase]
		if meal.phase==meal.Phase.COOK:
			caption = Life.NAMES[meal.cook]+"在煎蛋"
		if meal.phase==meal.Phase.EAT and meal._episode!="":
			caption = life.Stories.BOOK[meal._episode].title
		_breakfast_action.text = caption+"    ·    "+help
		_breakfast_action.reset_size()
		_breakfast_action.position = Vector2((size.x-_breakfast_action.size.x)*0.5,size.y-68)
	_offer.visible = not life.offer.is_empty() and not life.paused
	if _offer.visible:
		var index := Memory.TASKS.find(life.offer)
		_offer.text = "答应"+Life.NAMES[Memory.PARTNERS[index]]+"  ·  "+Together.TITLES[index]+"   G"
		_offer.reset_size()
		_offer.position = Vector2(22,size.y-_offer.size.y-19)
	var time: String = {"day":"日间","gold":"晚霞","night":"夜晚"}[sun.period()]
	if sun.hour>=5 and sun.hour<9:
		time = "晨光"
	if _home.night_skip():
		time = "熟睡中  ×7"
	_auto.modulate = Color("c7e1bf") if _home.auto_watch else Color.WHITE
	_story.visible = (life.episode!="" and life._shared>=0 or life.quiet_title!="") and not life.paused
	if _note.visible:
		_story.visible = false
	if _story.visible and life.quiet_title!="":
		_story.text = "悄悄做的小事   /   "+life.quiet_title
	elif _story.visible:
		_story.text = "小玲与小奈   /   "+life.Stories.BOOK[life.episode].title+"     ·     K  故事簿"
	if _story.visible:
		_story.reset_size()
		_story.position = Vector2((size.x-_story.size.x)/2.0,size.y-109)
	var room: String = Plan.ROOMS[Plan.room_at(_home.player.position)] if walking else "双人小家"
	if _home._at_breakfast:
		room = "餐厨"
	_clock.text = room+"   ·   第 %d 天   " % _home.memory.day+sun.clock_text()+"  "+time
	_clock.reset_size()
	_pause.text = "继续" if life.paused else "暂停"
	_api.text = "联网优先" if _home.dialogue.enabled else "本地台词"
	_top.position = Vector2(size.x-_top.size.x-22,20)
	_bar.position = Vector2(22,80)
	for i in 2:
		var current: String = Plan.ROOMS[Plan.room_at(life.agents[i].position)]
		var line: String = life.status(i)
		if line.begins_with("去"):
			line = line.split(" · ")[0]
		_friends[i].text = "%s   %s     %s\n%s  ·  %s" % ["●" if _home.follow==i else str(i+1),Life.NAMES[i],current,line,life.mood(i)]
	for i in 4:
		var symbol := "◉" if sun.energy[i]>0.15 else "○"
		_lamps[i].text = symbol+" "+Plan.ROOMS[i]
		_lamps[i].modulate = Color.WHITE if sun.lamp_modes[i]==0 else Color("ffce93")
	var message := "拖动平移   ·   滚轮缩放   ·   点角色跟随   ·   右键看全屋"
	if walking:
		var near: int = _home.nearby()
		var prompt: String = "E 和"+Life.NAMES[near]+"打招呼   ·   " if near>=0 else ""
		if _home.seat:
			message = "F 起身   ·   J 手记   ·   T 约喝茶   ·   Tab 俯视"
		else:
			if _home.can_sit():
				prompt += "F 坐到茶几旁   ·   "
			var station := life.together.current_station()
			if station>=0:
				prompt += "R "+Together.TITLES[station]+"   ·   "
			message = prompt+"Q 邀约   ·   J 手记   ·   WASD 走动   ·   L 灯   ·   Tab 俯视"
	if meal.active():
		message = ("X 离开   ·   " if meal.joined else "")+"Tab 切换视角"
	elif not walking:
		message = "V 视线   ·   拖动平移   ·   滚轮缩放   ·   右键看全屋"
	if _plate.visible:
		message = "餐桌上有张小纸条"
	if life.paused:
		message = "生活已暂停   ·   按 P 继续"
	_tip.text = message
	_tip.visible = not life.together.active() or life.paused
	if life.together.active():
		refresh_activity()
		_activity.visible = not life.paused
		_activity.position = Vector2((size.x-_activity.size.x)*0.5,size.y-_activity.size.y-22)
	_tip.reset_size()
	_tip.position = Vector2(size.x-_tip.size.x-22,size.y-_tip.size.y-19)
	if not life.paused:
		_notice_time -= delta
	_notice.visible = _notice_time>0
	_notice.position = Vector2((size.x-_notice.size.x)*0.5,139 if _duration>0 else 82)
	if not life.paused:
		_duration -= delta
	_bubble.visible = _duration>0 and _who>=0
	if _bubble.visible:
		var camera := get_viewport().get_camera_3d()
		var p: Vector3 = life.visuals[_who].head.global_position+Vector3.UP*0.65
		var point := camera.unproject_position(p)
		var margin := 126 if life.together.active() or _story.visible or meal.active() else 85
		if walking or camera.is_position_behind(p) or not Rect2(Vector2.ZERO,size).has_point(point):
			point = Vector2(size.x*0.5,size.y-margin)
		_bubble.position = Vector2(clampf(point.x-_bubble.size.x*0.5,12,size.x-_bubble.size.x-12),
			clampf(point.y-_bubble.size.y,75,size.y-_bubble.size.y-margin))
		_bubble.modulate.a = minf(1,_duration*4)
