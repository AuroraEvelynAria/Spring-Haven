extends ColorRect

const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const Together := preload("res://scenes/SharedHome/HomeTogether.gd")
const Plan := preload("res://scenes/SharedHome/HomePlan.gd")
const Paper := preload("res://scripts/ui/MorningPaper.gd")
const INK := Paper.INK
const SOFT := Color("796758")
const GREEN := Paper.PINE
const PAPER := Paper.PAPER
const HONEY := Color("eec6a8")

var tab := 0
var _frame := PanelContainer.new()
var _home: Node3D
var _memory: Memory
var _story_panel: VBoxContainer
var _story_rows: Array[Button] = []


class Stamp extends Control:
	var kind := 0
	func _draw() -> void:
		var c := Vector2(32,32)
		var dark := Color("683d33")
		var leaf := Color("548670")
		var cream := Color("fff9e0")
		var clay := Color("ce6744")
		var amber := Color("f5ae43")
		draw_circle(c,31,[Color("f7d7a2"),Color("cae1cb"),Color("f1d1c2"),Color("cce2da")][kind])
		match kind:
			0:
				draw_arc(c+Vector2(12,3),8,-2,2,22,cream,4,true)
				draw_circle(c+Vector2(-2,4),15,cream)
				draw_rect(Rect2(15,32,30,4),cream)
				draw_set_transform(Vector2(30,32),0,Vector2(1,0.32))
				draw_circle(Vector2.ZERO,15,cream)
				draw_circle(Vector2.ZERO,12,dark)
				draw_circle(Vector2(2,1),9,clay)
				draw_set_transform(Vector2.ZERO)
				for x in [24,33]:
					draw_polyline(PackedVector2Array([Vector2(x,23),Vector2(x+2,19),Vector2(x,15)]),cream,2,true)
				draw_line(Vector2(11,51),Vector2(49,51),dark,2,true)
			1:
				for s in [-1,1]:
					var poly := PackedVector2Array([c+Vector2(0,-9),c+Vector2(s*18,-14),c+Vector2(s*18,11),c+Vector2(0,16)])
					draw_colored_polygon(poly,cream)
					draw_polyline(poly,leaf,2.5,true)
					for y in [-3,2,7]:
						draw_line(c+Vector2(4*s,y),c+Vector2(13*s,y-2),leaf,1,true)
				draw_line(Vector2(32,23),Vector2(32,49),dark,1.5,true)
				draw_line(Vector2(42,20),Vector2(42,33),clay,4,true)
			2:
				for i in 3:
					var y := 40-i*10
					draw_rect(Rect2(17,y,30,9),[clay,cream,leaf][i])
					for x in [17,47]:
						draw_circle(Vector2(x,y+4.5),4.5,[clay,cream,leaf][i])
				draw_line(Vector2(24,20),Vector2(24,29),cream,2)
				draw_line(Vector2(28,20),Vector2(28,29),cream,1)
			3:
				draw_line(Vector2(32,18),Vector2(32,46),leaf,3,true)
				for i in 7:
					draw_circle(Vector2(32,22)+Vector2.RIGHT.rotated(TAU*i/7)*8,5,cream)
				draw_circle(Vector2(32,22),5,amber)
				draw_colored_polygon(PackedVector2Array([Vector2(20,38),Vector2(44,38),Vector2(41,53),Vector2(23,53)]),clay)
				draw_rect(Rect2(18,36,28,5),dark)


func _ready() -> void:
	color = Color("24182c90")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_frame.add_theme_stylebox_override("panel",_paper(PAPER,27,23,18))
	add_child(_frame)
	_frame.custom_minimum_size = Vector2(758,475)
	_frame.resized.connect(_center)
	resized.connect(_center)
	hide()


func _center() -> void:
	_frame.position = (size-_frame.size)*0.5


func _paper(tint: Color, h: int, v: int, radius := 10) -> StyleBoxFlat:
	return Paper.sheet(tint,h,v,radius>14)


func _box(parent: Control, horizontal := true, gap := 10) -> BoxContainer:
	var box: BoxContainer = HBoxContainer.new() if horizontal else VBoxContainer.new()
	box.add_theme_constant_override("separation",gap)
	parent.add_child(box)
	return box


func _label(parent: Control, words: String, pt := 16, tint := INK) -> Label:
	var label := Label.new()
	parent.add_child(label)
	label.text = words
	label.add_theme_font_size_override("font_size",pt)
	label.add_theme_color_override("font_color",tint)
	return label


func _button(parent: Control, words: String, action: Callable, tint: Color) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.text = words
	b.add_theme_font_size_override("font_size",16)
	b.add_theme_stylebox_override("normal",_paper(tint,14,9))
	b.add_theme_stylebox_override("hover",_paper(HONEY.lightened(0.23),14,9))
	b.add_theme_stylebox_override("pressed",_paper(HONEY,14,9))
	b.add_theme_stylebox_override("disabled",_paper(Color("ecdfca"),14,9))
	for state in ["font_color","font_hover_color","font_pressed_color"]:
		b.add_theme_color_override(state,INK)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func open(home: Node3D, which: int) -> void:
	tab = which
	_home = home
	_memory = home.memory
	for child in _frame.get_children():
		_frame.remove_child(child)
		child.queue_free()
	var page := _box(_frame,false,16)
	var header := _box(page)
	header.add_child(Paper.Sprig.new())
	var title := _label(header,"第 %d 天  /  %s" % [_memory.day,home.sun.clock_text()],21,GREEN)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(header,"一起做点事  Q",home.notebook.bind(0),HONEY if tab==0 else Color.TRANSPARENT)
	_button(header,"小家手记  J",home.notebook.bind(1),HONEY if tab==1 else Color.TRANSPARENT)
	_button(header,"她们的故事  K",home.notebook.bind(2),HONEY if tab==2 else Color.TRANSPARENT)
	_button(header,"收起  Esc",home.notebook.bind(-1),Color("ede1d0"))
	if tab==0:
		_tasks(page)
	elif tab==2:
		_stories(page)
	else:
		_journal(page)
	if not _memory.warning.is_empty():
		_label(page,_memory.warning,14,Color("a54938"))
	show()
	_frame.reset_size()
	_center.call_deferred()


func _tasks(page: Control) -> void:
	var info := "想和她们做点什么？"
	if _home.breakfast.active():
		info = "正在吃早饭。收起后按 B 加入，或等她们收拾完再约。"
	elif _home.together.active():
		info = "正在"+Together.TITLES[_home.together.index]+"，结束后再约下一件吧。"
	elif not _home._resume_on_close:
		info = "生活已暂停。收起后按 P 继续，再来邀请她们吧。"
	_label(page,info,21)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",14)
	grid.add_theme_constant_override("v_separation",14)
	page.add_child(grid)
	var note := [
		"挑一款喜欢的茶味" if _memory.flavour<0 else "上次选了"+Memory.TASTES[_memory.flavour],
		"读《沿河的末班车》" if _memory.page==0 else ("再读一遍" if _memory.page==Memory.PAGES.size() else "从第 %d 页继续" % _memory.next_page()),
		"一人拉住毯子的一角","给窗边的小花浇水"]
	for i in 4:
		var id: String = Memory.TASKS[i]
		var done: bool = _home.together.disabled(id)
		var b := _button(grid,"",_home.start_activity.bind(id),Color("fffdf5"))
		b.custom_minimum_size = Vector2(345,127)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = done or _home.breakfast.active() or _home.together.active() or not _home._resume_on_close
		var icon := Stamp.new()
		icon.kind = i
		b.add_child(icon)
		icon.position = Vector2(17,30)
		var col := _box(b,false,4)
		col.position = Vector2(98,18)
		var partner: int = Memory.PARTNERS[i]
		_label(col,_home.life.NAMES[partner]+"    /    "+Plan.ROOMS[Together.ROOMS[i]],14,GREEN)
		_label(col,"%d   %s" % [i+1,Together.TITLES[i]],21)
		_label(col,"今天完成了  ·  明天再来" if done else note[i],15,SOFT)
		for node: Control in b.find_children("*","Control",true,false):
			node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label(page,"点选或按 1 – 4 邀请    ·    俯视时可直接配合，走进小家后请靠近她。",15,SOFT)


func _journal(page: Control) -> void:
	var row := _box(page,true,16)
	for i in 2:
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.add_theme_stylebox_override("panel",_paper(Color("d8e9d9") if i==0 else Color("fae0cb"),16,12))
		row.add_child(panel)
		var body := _box(panel,false,5)
		_label(body,"%s   ·   %s" % [_home.life.NAMES[i],_memory.stage(i)],19,INK)
		var detail: String = "还没一起泡过茶" if _memory.flavour<0 else "记得你喜欢"+Memory.TASTES[_memory.flavour]
		if i==1:
			detail = "等你一起翻开第一页" if _memory.page==0 else "书签在第 %d / %d 页" % [_memory.page,Memory.PAGES.size()]
		_label(body,detail,16)
		var level: int = _memory.bond[i]
		_label(body,"默契   "+"● ".repeat(mini(6,level))+"○ ".repeat(maxi(0,6-level)),15,GREEN if i==0 else Color("a45238"))
	_label(page,"一起度过的时刻",20)
	if _memory.entries.is_empty():
		var line := "还没有写下第一笔。一起泡壶茶，或读一页书吧。"
		if _memory.has_plate():
			line = "桌上还有她们留给你的草莓吐司。收起手记，等她们忙完后按 Y 拿取。"
		var welcome := _label(page,line,16,SOFT)
		welcome.custom_minimum_size.y = 144
		welcome.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	else:
		var scroll := ScrollContainer.new()
		page.add_child(scroll)
		scroll.custom_minimum_size.y = 151
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var list := _box(scroll,false,9)
		for item in _memory.entries:
			var line := _box(list,true,16)
			var minute := int(item[1])
			var date := _label(line,"第 %d 天    %02d:%02d" % [item[0],floori(minute/60.0),minute%60],15,GREEN)
			date.custom_minimum_size.x = 145
			_label(line,_memory.entry_text(item),16)
	_label(page,"最近 12 条保存在本机   ·   每项活动每天增进一次默契   ·   围坐喝茶算三个人的约定",14,SOFT)


func _stories(page: Control) -> void:
	var stories := _memory.stories
	var summary := PanelContainer.new()
	summary.add_theme_stylebox_override("panel",_paper(Color("d8e9d9"),16,11))
	page.add_child(summary)
	var intro := _box(summary,false,4)
	_label(intro,"小玲  &  小奈     ·     "+stories.stage(),20,GREEN)
	_label(intro,stories.detail(),16)
	_story_rows.clear()
	if stories.history.is_empty():
		var empty := _label(page,"她们的小故事会留在这里。\n\n收起手记，听听她们在聊什么吧。",18,SOFT)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty.custom_minimum_size.y = 228
		return
	var body := _box(page,true,14)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(241,238)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var list := _box(scroll,false,6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in stories.history.size():
		var row: Array = stories.history[i]
		var b := _button(list,"第 %d 天   %s" % [row[0],stories.BOOK[row[2]].title],_read_story.bind(i),Color("f4e9d5"))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size",15)
		_story_rows.append(b)
	var detail := PanelContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_stylebox_override("panel",_paper(Color("fffdf6"),17,12))
	body.add_child(detail)
	_story_panel = VBoxContainer.new()
	_story_panel.add_theme_constant_override("separation",8)
	detail.add_child(_story_panel)
	_read_story(0)
	_label(page,"收录已完成的小事   ·   最近 32 段保存在本机   ·   点左边的标题重读",14,SOFT)


func _read_story(index: int) -> void:
	for i in _story_rows.size():
		_story_rows[i].add_theme_stylebox_override("normal",_paper(HONEY if index==i else Color("f4e9d5"),14,9))
	for child in _story_panel.get_children():
		_story_panel.remove_child(child)
		child.queue_free()
	var row: Array = _memory.stories.history[index]
	var data: Dictionary = _memory.stories.BOOK[row[2]]
	var minute := int(row[1])
	var room := Plan.room_at(Plan.STATIONS[_home.life.MEETINGS[data.place][0]][0])
	_label(_story_panel,"%s    /    第 %d 天  %02d:%02d    ·    %s" % [data.title,row[0],floori(minute/60.0),minute%60,Plan.ROOMS[room]],17,INK)
	if data.tone=="quiet":
		_label(_story_panel,"悄悄做的小事",15,GREEN)
		for text in data.lines:
			var entry := _label(_story_panel,text,16)
			entry.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return
	for i in data.lines.size():
		var who: int = (data.first+i)%2
		var line := _box(_story_panel,true,12)
		_label(line,_home.life.NAMES[who],15,GREEN if who==0 else Color("ab5034"))
		var words := _label(line,data.lines[i],15)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
