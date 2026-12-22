extends CanvasLayer

const Plan := preload("res://scenes/SharedHome/HomePlan.gd")
const LightingType := preload("res://scenes/SharedHome/HomeLight.gd")
const Life := preload("res://scenes/SharedHome/HomeLife.gd")
const Together := preload("res://scenes/SharedHome/HomeTogether.gd")
const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const Journal := preload("res://scenes/SharedHome/HomeJournal.gd")
const Paper := preload("res://scripts/ui/MorningPaper.gd")
const Ink := preload("res://scenes/SharedHome/HomeInk.gd")
const INK := Ink.INK
const PAPER := Paper.PAPER
const ACTIVE := Color("e2b78d")
const DARK := Color("333628ed")
var _drawer := VBoxContainer.new()
var _plate: Button
var _note := PanelContainer.new()
var _note_time := 0.0
var _home: Node3D
var _clock: Label

var _time_tab: Button
var _date: Label
var _landscape: TextureRect
var _top_sheet: PanelContainer
var _shelf: PanelContainer
var _tools: PanelContainer
var _pause_icon: LucideIcon
var _camera_icon: LucideIcon
var _menu_icon: LucideIcon
var _lines: Array[Label] = []
var _names: Array[Label] = []
var _mail: Button
var quiet := false
var _paused := false
var _tracking := false
var _walk_hint := 0.0
var _bar := HBoxContainer.new()
var _switches: GridContainer
var _faces: Array[Ink.Face] = []
var _lights: Array[LucideIcon] = []
var _speaker: Label
var _tail: Polygon2D
var _tip: Label
var _aim := Panel.new()
var _bubble: Label
var _who := -1
var _duration := 0.0
var _notice: Label
var _notice_time := 0.0
var _friends: Array[Button] = []
var _lamps: Array[Button] = []
var _api: Button
var _dialogue_info: Label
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
	return Ink.paper(color,14 if radius>4 else 4,14,7)


func _accent(button: Button) -> void:
	button.add_theme_stylebox_override("normal",_style(Paper.PINE))
	for state in ["hover","pressed","disabled"]:
		button.add_theme_stylebox_override(state,_style(Paper.SEAL.darkened(0.22)))
	Paper.text_color(button,PAPER)


func _toggle_drawer() -> void:
	drawer(not _tools.visible)


func drawer(open: bool) -> void:
	_tools.visible = open
	_drawer.visible = open
	_menu_icon.icon_name = "x" if open else "menu"
	if open:
		_tools.reset_size()


func drawer_open() -> bool:
	return _tools.visible


func quiet_view(hide_ui: bool) -> void:
	drawer(false)
	quiet = hide_ui
	visible = not quiet
	if quiet:
		_notice_time = 0


func _do(action: Callable) -> void:
	drawer(false)
	action.call()


func _clock_face() -> void:
	_time_tab = Ink.hit(self,Vector2(199,66),"切换时段   H",_do.bind(_home.jump_period),true)
	_time_tab.size = _time_tab.custom_minimum_size
	_time_tab.position = Vector2(24,22)
	_landscape = Ink.picture(_time_tab,Ink.SUN,Vector2(-4,-3),72)
	_clock = Ink.caption(_time_tab,Vector2(77,3),110,36,30)
	_clock.add_theme_font_override("font",Ink.Digits)
	_date = Ink.caption(_time_tab,Vector2(77,36),116,24,15,Ink.SOFT)


func _controls() -> void:
	var top := HBoxContainer.new()
	_top_sheet = Ink.strip(self,top,22,6)
	_pause_icon = Ink.icon(top,"pause","暂停   P",_home.toggle_pause)
	_camera_icon = Ink.icon(top,"camera","自动跟拍   C",_home.toggle_watch)
	_menu_icon = Ink.icon(top,"menu","小家菜单",_toggle_drawer)
	_menu_icon.get_parent().name = "MoreHomeActions"
	add_child(_bar)
	_bar.add_theme_constant_override("separation",10)
	for i in 2:
		var b := Ink.hit(_bar,Vector2(156,58),"",_do.bind(_home.watch.bind(i)),true)
		var portrait := Ink.picture(b,Ink.PORTRAITS[i],Vector2(-4,-6),66)
		var face := Ink.Face.new()
		portrait.add_child(face)
		_faces.append(face)
		var title := Ink.caption(b,Vector2(65,4),86,24,18,Ink.FOCUS)
		title.add_theme_font_override("font",Paper.HAND)
		_names.append(title)
		_lines.append(Ink.caption(b,Vector2(65,28),89,22,14,Ink.SOFT))
		_friends.append(b)
	var dock := HBoxContainer.new()
	_shelf = Ink.strip(self,dock,23,8)
	var actions := [_home.notebook.bind(0),_home.notebook.bind(1),_home.editor.begin,_home.toggle_view]
	for i in 4:
		var b := Ink.hit(dock,Vector2(59,62),["一起做点事   Q","小家手记   J","布置小家   Z","走进小家   Tab"][i],_do.bind(actions[i]))
		Ink.picture(b,Ink.ACTIONS[i],Vector2(10,0),39)
		var caption := Ink.caption(b,Vector2(0,37),59,22,15)
		caption.text = ["邀约","手记","布置","进屋"][i]
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mail = _button(self,"",_home.notebook.bind(3))
	_mail.visible = not _home.memory.away.rows.is_empty()
	if _mail.visible:
		_mail.text = "留给你的 %d 件小事   N"%_home.memory.away.rows.size()
		_mail.position = Vector2(24,99)


func _section(title: String) -> GridContainer:
	var label := Label.new()
	label.text = title
	label.add_theme_color_override("font_color",Ink.FOCUS)
	label.add_theme_font_override("font",Paper.HAND)
	label.add_theme_font_size_override("font_size",18)
	label.custom_minimum_size.y = 34
	var line := Ink.paper(Color.TRANSPARENT,0,0,4)
	line.border_width_bottom = 1
	line.border_color = Color("dbcdb6")
	label.add_theme_stylebox_override("normal",line)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_drawer.add_child(label)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",3)
	_drawer.add_child(grid)
	return grid


func _tool(parent: GridContainer, glyph: String, title: String, action: Callable, keep_open := false) -> Button:
	var b := _button(parent,title,action if keep_open else _do.bind(action))
	b.custom_minimum_size = Vector2(148,34)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var mark := Ink.detail(b,glyph,Vector2(6,7))
	if parent==_switches:
		_lights.append(mark)
	for state in ["normal","hover","pressed"]:
		var bg := Ink.paper(Color.TRANSPARENT if state=="normal" else Color("efdfc4"),8,6,4)
		bg.content_margin_left = 32
		b.add_theme_stylebox_override(state,bg)
	return b


func _build_tools() -> void:
	_tools = PanelContainer.new()
	_tools.add_theme_stylebox_override("panel",Ink.paper(Ink.SHEET,16,18,14,true))
	_tools.add_child(_drawer)
	_drawer.add_theme_constant_override("separation",5)
	var daily := _section("小家日常")
	_brunch = _tool(daily,"utensils","跳到早餐   B",_home.breakfast_button)
	_brunch.tooltip_text = "快进到下一次早餐，正在吃早饭时可以随时加入"
	_tool(daily,"coffee","约喝茶   T",_home.life.invite)
	_tool(daily,"book-open","故事簿   K",_home.notebook.bind(2))
	_tool(daily,"list-checks","家务簿   U",_home.notebook.bind(4))
	_tool(daily,"refrigerator","打开冰箱   I",_home.pantry.open)
	_move_table = _tool(daily,"move","移动桌椅   M",_home.change_layout)
	_tool(daily,"smartphone","她们的手机   O",_home.mobile.open)
	_switches = _section("房间灯光")
	for i in 4:
		var light := _tool(_switches,"lightbulb",Plan.ROOMS[i],_home.toggle_light.bind(i),true)
		light.tooltip_text = "切换房间灯光，再按两次恢复自动感应"
		_lamps.append(light)
	var view := _section("观察与对话")
	_tool(view,"house","全屋视角   0",_home.watch.bind(-1))
	_tool(view,"scan-eye","她们的视线   V",func(): _home.vision_view = not _home.vision_view)
	_api = _tool(view,"message-circle","联网优先",func(): _home.set_dialogue(not _home.dialogue.enabled),true)
	_api.tooltip_text = "切换本地台词或模型。模型可收到角色人设、心情、活动和相关小家经历。F8 查看来源。"
	_tool(view,"messages-square","对白来源   F8",toggle_dialogue_info)
	var clean := _tool(view,"eye-off","隐藏界面   F9",quiet_view.bind(true))
	clean.tooltip_text = "再按 F9、Esc 或点鼠标右键恢复界面"
	_tool(view,"log-out","返回菜单" if _home.closed.get_connections().is_empty() else "返回工坊",_home.leave)
	var hint := Label.new()
	hint.text = "左键平移   中键环绕   双击中键回正\n滚轮缩放   右键回全屋"
	hint.add_theme_color_override("font_color",Ink.SOFT)
	hint.add_theme_font_override("font",Ink.Pen)
	hint.add_theme_font_size_override("font_size",14)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.custom_minimum_size.y = 29
	hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_drawer.add_child(hint)
	drawer(false)


func _button(parent: Node, text: String, action: Callable, size := 15) -> Button:
	var b := Button.new()
	b.text = text
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",Ink.Pen)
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
	label.add_theme_font_override("font",Ink.Pen)
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_stylebox_override("normal",_style(PAPER if light else DARK,12))
	label.add_theme_color_override("font_color",INK if light else PAPER)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func build(home: Node3D) -> void:
	_home = home
	layer = 7
	_clock_face()
	_controls()
	_story = _label(16)
	_story.hide()
	_build_tools()
	_dialogue_info = _label(15,true)
	_dialogue_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_dialogue_info.add_theme_constant_override("line_spacing",5)
	_dialogue_info.hide()
	_plate = _button(self,"吃掉留给你的吐司   Y",home.breakfast.take_plate,16)
	_accent(_plate)
	_plate.hide()
	_build_note()
	_vision = _label(15)
	_vision.hide()
	_breakfast_action = _button(self,"",_breakfast_help,16)
	_accent(_breakfast_action)
	_breakfast_action.hide()
	_aim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aim.size = Vector2(8,8)
	var dot := Ink.paper(PAPER,4)
	dot.set_border_width_all(1)
	dot.border_color = DARK
	_aim.add_theme_stylebox_override("panel",dot)
	_aim.hide()
	add_child(_aim)
	_tip = _label(16)
	_notice = _label(16)
	_notice.hide()
	_bubble = _label(18,true)
	_bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_speaker = Ink.caption(_bubble,Vector2(6,5),48,28,15,Color.WHITE)
	_speaker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tail = Polygon2D.new()
	_tail.polygon = PackedVector2Array([Vector2(-8,-2),Vector2(2,7),Vector2(8,-2)])
	_tail.color = PAPER
	_tail.antialiased = true
	_bubble.add_child(_tail)
	_bubble.hide()
	_offer = _button(self,"",home.accept_offer)
	_offer.add_theme_stylebox_override("normal",_style(ACTIVE))
	_offer.hide()
	_build_activity()
	add_child(_tools)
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
	_walk_hint = 5.0 if walking else 0.0
	_bar.visible = not walking
	_top_sheet.visible = not walking
	_shelf.visible = not walking
	drawer(false)


func toggle_dialogue_info() -> void:
	_dialogue_info.visible = not _dialogue_info.visible


func speak(i: int, text: String) -> void:
	_who = i
	_duration = 3.72
	_bubble.text = text
	var sheet := Ink.paper(PAPER,18,16,9,true)
	sheet.content_margin_left = 65
	_speaker.text = Life.NAMES[i]
	var tint := Color("41776a") if i==0 else Color("a34f35")
	_speaker.add_theme_stylebox_override("normal",Ink.paper(tint,14,0,0))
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
	_brunch.visible = true
	_plate.visible = not walking and _home.memory.has_plate() and not meal.active() and not life.paused and not life.together.active()
	if _plate.visible:
		_plate.reset_size()
		_plate.position = Vector2((size.x-_plate.size.x)/2,size.y-67)
	_move_table.tooltip_text = "当前位置  "+("自由布置" if _home.memory.furniture.has("table") else Plan.ARRANGEMENTS[_home.plan.layout])+"    ·    V 查看两人的视线"
	_move_table.text = "等空位搬桌   M" if _home._layout_due>=0 else "移动桌椅   M"
	if not life.paused:
		_note_time = maxf(0,_note_time-delta)
	_note.visible = _note_time>0 and not life.paused and not meal.active()
	if _note.visible:
		_note.position = Vector2(size.x-_note.size.x-45,95)
		_note.modulate.a = minf(smoothstep(0,0.28,_note_time),smoothstep(0,0.18,5.0-_note_time))
	_vision.visible = _home.vision_view
	if _vision.visible:
		_vision.text = _vision_status(0)+"     /     "+_vision_status(1)+"     ·    V"
		_vision.reset_size()
		_vision.position = Vector2(24, (148 if _mail.visible else 105) + (_dialogue_info.size.y+8 if _dialogue_info.visible else 0))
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
	_offer.visible = (not life.offer.is_empty() or life.chores.active()) and not life.paused
	_offer.disabled = life.chores.active() and life.chores.helped
	if _offer.visible and life.chores.active():
		var task := life.chores
		var phrase: String = task.House.JOBS[task.job][3]
		_offer.text = "一起"+task.label()+"中" if task.helped else "帮"+Life.NAMES[task.worker]+phrase+"   G"
		_offer.reset_size()
		_offer.position = Vector2(22,size.y-_offer.size.y-19)
	elif _offer.visible:
		var index := Memory.TASKS.find(life.offer)
		_offer.text = "答应"+Life.NAMES[Memory.PARTNERS[index]]+"  ·  "+Together.TITLES[index]+"   G"
		_offer.reset_size()
		_offer.position = Vector2(22,size.y-_offer.size.y-19)
	var time: String = {"day":"日间","gold":"晚霞","night":"夜晚"}[sun.period()]
	if sun.hour>=5 and sun.hour<9:
		time = "晨光"
	if _home.night_skip():
		time = "熟睡中  ×7"
	_story.visible = ((life.episode!="" or life.reminiscence.id!="") and life._shared>=0 or life.quiet_title!="") and not life.paused
	if _note.visible:
		_story.visible = false
	if life.chores.active() and not life.paused:
		_story.visible = true
		_story.text = Life.NAMES[life.chores.worker]+"在"+life.chores.label()+"     ·     U  家务簿"
	elif life.sharing!="" and not life.paused:
		_story.visible = true
		_story.text = "你不在的时候   /   "+life.Stories.BOOK[life.sharing].title+"     ·     N  重读"
	elif _story.visible and life.reminiscence.id!="":
		_story.text = "想起第 %d 天   /   %s"%[life.reminiscence.day,life.memory.stories.recollection_title(life.reminiscence.id)]
	elif _story.visible and life.quiet_title!="":
		_story.text = "悄悄做的小事   /   "+life.quiet_title
	elif _story.visible:
		_story.text = "小玲与小奈   /   "+life.Stories.BOOK[life.episode].title+"     ·     K  故事簿"
	if _story.visible:
		_story.reset_size()
		_story.position = Vector2((size.x-_story.size.x)/2.0,size.y-109)
	var room: String = Plan.ROOMS[Plan.room_at(_home.player.position)] if walking else "双人小家"
	if _home._at_breakfast:
		room = "餐厨"
	_clock.text = sun.clock_text()
	_date.text = ("%s   %s" % [room,time]) if walking else ("第 %d 天  ·  %s"%[_home.memory.day,time])
	if not walking and _home.memory.day>=10:
		_date.text = "第%d天 · %s"%[_home.memory.day,time]
	if _home.night_skip():
		_date.text = "熟睡中  ×7"
	_landscape.texture = Ink.MOON if sun.period()=="night" else (Ink.DUSK if sun.period()=="gold" and sun.hour>=12 else Ink.SUN)
	if _paused!=life.paused:
		_paused = life.paused
		_pause_icon.icon_name = "play" if _paused else "pause"
		_pause_icon.get_parent().tooltip_text = "继续生活   P" if _paused else "暂停   P"
	if _tracking!=_home.auto_watch:
		_tracking = _home.auto_watch
		_camera_icon.icon_name = "focus" if _tracking else "camera"
		_camera_icon.tint = Ink.FOCUS if _tracking else Ink.INK
		_camera_icon.get_parent().tooltip_text = "停止跟拍   C" if _tracking else "自动跟拍   C"
	_api.text = "联网优先" if _home.dialogue.enabled else "本地台词"
	if _dialogue_info.visible:
		_dialogue_info.text = _home.dialogue.summary()
		_dialogue_info.reset_size()
		_dialogue_info.position = Vector2(24,148 if _mail.visible else 105)
	_top_sheet.position = Vector2(size.x-_top_sheet.size.x-24,22)
	_tools.position = Vector2(size.x-_tools.size.x-24,80)
	_shelf.position = size-_shelf.size-Vector2(24,20)
	_bar.position = Vector2(24,size.y-_bar.size.y-24)
	var immersive: bool = life.together.active() and not life.paused
	_bar.visible = not walking and not immersive
	_shelf.visible = not walking and not immersive
	_mail.visible = not walking and not immersive and not _home.memory.away.rows.is_empty() and not _tools.visible
	if _offer.visible and not walking:
		_offer.position = Vector2(24,_bar.position.y-_offer.size.y-12)
	for i in 2:
		var current: String = Plan.ROOMS[Plan.room_at(life.agents[i].position)]
		var line: String = life.status(i)
		_friends[i].tooltip_text = "%s   ·   %s   ·   %s\n跟随%s   %d"%[current,line,life.mood(i),Life.NAMES[i],i+1]
		_names[i].text = Life.NAMES[i]+("   ◉" if _home.follow==i else "")
		_lines[i].text = line.split(" · ")[0]
		_faces[i].update_face(life.sleeping[i],life.visuals[i].eyes[0].scale.y<0.03,_duration>0 and i==_who)
	for i in 4:
		var on: bool = sun.energy[i]>0.15
		var glyph := "lightbulb" if on else "lightbulb-off"
		if _lights[i].icon_name!=glyph:
			_lights[i].icon_name = glyph
		var tint := Color("b5702f") if on else Ink.SOFT
		if _lights[i].tint!=tint:
			_lights[i].tint = tint
		var mode := "自动" if sun.lamp_modes[i]==0 else ("常亮" if sun.lamp_modes[i]>0 else "关闭")
		_lamps[i].text = Plan.ROOMS[i]+"   "+mode
	var message := ""
	if walking:
		_walk_hint = maxf(0.0,_walk_hint-delta)
		var focus: Dictionary = _home.Focus.pick(_home)
		var joined: bool = meal.active() and meal.joined
		_aim.visible = not life.paused and not joined and not life.together.active() and not _home.seat
		_aim.position = (size-_aim.size)*0.5
		_aim.modulate.a = 0.56 if focus.is_empty() else 1.0
		if not focus.is_empty():
			message = "E   ·   "+focus.hint
		elif _walk_hint>0 and not meal.active() and not _offer.visible:
			message = "WASD  走动     E / 左键  互动     Tab  俯视"
		# 第一人称只留一个底部操作区。对话气泡在操作区上方独立排版。
		_plate.hide()
		_story.hide()
		_offer.visible = _offer.visible and message.is_empty() and not meal.active() and not life.together.active()
		_breakfast_action.visible = _breakfast_action.visible and message.is_empty()
		if joined:
			_breakfast_action.text += "    ·    X  离开"
			_breakfast_action.reset_size()
			_breakfast_action.position.x = (size.x-_breakfast_action.size.x)*0.5
	else:
		_aim.hide()
	if life.paused:
		message = "已暂停    P  继续"
	_tip.text = message
	_tip.visible = not journal.visible and not message.is_empty() and (not life.together.active() or life.paused)
	if life.together.active():
		refresh_activity()
		_activity.visible = not life.paused
		_activity.position = Vector2((size.x-_activity.size.x)*0.5,size.y-_activity.size.y-22)
	_tip.reset_size()
	_tip.position = Vector2((size.x-_tip.size.x)*0.5,22 if life.paused else size.y-_tip.size.y-19)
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
		var margin := 124 if life.together.active() or _story.visible or meal.active() else 100
		if walking or camera.is_position_behind(p) or not Rect2(Vector2.ZERO,size).has_point(point):
			point = Vector2(size.x*0.5,size.y-margin)
		var bounds := Rect2(Vector2(12,96),Vector2(size.x-24,size.y-margin-96))
		if _tools.visible:
			bounds.end.x = _tools.position.x-12
		if _dialogue_info.visible:
			bounds.position.x = _dialogue_info.get_global_rect().end.x+12
			bounds.size.x -= bounds.position.x-12
		if bounds.size.x<_bubble.size.x:
			bounds.position.x = 12
			bounds.size.x = size.x-24
			bounds.position.y = _dialogue_info.get_global_rect().end.y+8
		_bubble.position = Vector2(clampf(point.x-_bubble.size.x*0.5,bounds.position.x,bounds.end.x-_bubble.size.x),
			clampf(point.y-_bubble.size.y,bounds.position.y,size.y-_bubble.size.y-margin))
		_speaker.position.y = (_bubble.size.y-_speaker.size.y)*0.5
		_tail.position = Vector2(clampf(point.x-_bubble.position.x,20,_bubble.size.x-20),_bubble.size.y-1)
		_tail.visible = not walking
		_bubble.modulate.a = minf(1,_duration*4)
