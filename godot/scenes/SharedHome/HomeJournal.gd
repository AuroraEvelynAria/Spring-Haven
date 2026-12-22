extends ColorRect

const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const Together := preload("res://scenes/SharedHome/HomeTogether.gd")
const Plan := preload("res://scenes/SharedHome/HomePlan.gd")
const Paper := preload("res://scripts/ui/MorningPaper.gd")
const INK := Paper.INK
const SOFT := Color("796758")
const GREEN := Paper.PINE
const PAPER := Paper.PAPER
const Ink := preload("res://scenes/SharedHome/HomeInk.gd")
const HONEY := Color("efd9bd")
const ROSE := Color("945543")
const TITLES := ["一起做点事", "小家手记", "她们的故事", "留给你的几页", "家务簿"]
const RIGHT_TITLES := ["照料小家", "一起度过的时刻", "那一天", "你不在的时候", "最近做过的事"]
const TABS := ["邀约  Q", "手记  J", "故事  K", "留信  N", "家务  U"]
const TAB_COLORS := [Color("ead8ac"),Color("d2dfca"),Color("efd2c2"),Color("d4dfe2"),Color("e7dec9")]

var tab := 0
var _frame := Control.new()
var _left: VBoxContainer
var _right: VBoxContainer
var _leaf_fx: TextureRect
var _turn: Tween
var _hint := ""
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
	color = Color("251e2285")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_frame)
	_frame.size = Vector2(940,558)
	_frame.pivot_offset = _frame.size/2
	_frame.draw.connect(_draw_book)
	resized.connect(_center)
	resized.connect(_clear_leaf)
	hide()


func _center() -> void:
	_frame.position = ((size-_frame.size)*0.5).round()
	_frame.scale = Vector2.ONE*minf(1.0,minf(size.x/960,size.y/582))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		_home.notebook(-1)


# Each leaf springs slightly upward from the seam. The same contour, offset,
# draws the deckled edges, cloth cover and shadow beneath the top sheet.
func _leaf(side: int, outset: float, drop: float, tint: Color) -> void:
	var path := PackedVector2Array()
	var w := 444+outset
	for j in 2:
		var bottom := j==1
		for n in 61:
			var t := (60-n if bottom else n)/60.0
			var y := (518+outset if bottom else 56-outset)-13*sin(pow(t,0.60)*PI*0.86)
			if t>0.965:
				y += (-1 if bottom else 1)*7*pow((t-0.965)/0.035,3)
			path.append(Vector2(470+side*w*t,y+drop))
	_frame.draw_colored_polygon(path,tint)
	path.append(path[0])
	_frame.draw_polyline(path,Color("77563845"),1.0,true)


func _draw_book() -> void:
	for i in TABS.size():
		var x := 489+83*i
		var y := 2 if i==tab else 10
		var shape := Ink.paper(GREEN if i==tab else TAB_COLORS[i],7,0,0)
		_frame.draw_style_box(shape,Rect2(x,y,79,60))
		_frame.draw_line(Vector2(x+8,y+4),Vector2(x+71,y+4),Color("fff5dc7f"),1)
	for side in [-1,1]:
		_leaf(side,11,12,Color("120c0c36"))
		_leaf(side,10,6,Color("45594e"))
		_leaf(side,8,4,Color("728574"))
		_leaf(side,4,6,Color("cdb798"))
		_leaf(side,3,4,Color("f6e4c7"))
		_leaf(side,2,2,Color("e5d4ba"))
		_leaf(side,0,0,Color("fff8e9") if side<0 else Color("fffaf0"))
		var x := 59 if side<0 else 507
		for y in [114,461]:
			_frame.draw_line(Vector2(x,y),Vector2(x+374,y),Color("96795760"),1,true)
		for y in range(132,454,19):
			for column in range(x+6,x+374,19):
				_frame.draw_circle(Vector2(column,y),0.85,Color("b68a5733"))
		for k in 46:
			var shadow := Color(0.39,0.25,0.13,0.17*pow(1-k/46.0,2))
			_frame.draw_line(Vector2(470+side*k,57-0.17*k),Vector2(470+side*k,518-0.17*k),shadow)
	for y in range(94,488,72):
		for side in [-1,1]:
			_frame.draw_circle(Vector2(470+side*7,y),2.8,Color("887059"))
		_frame.draw_line(Vector2(462,y),Vector2(478,y),Color("aa9072"),3.5,true)
		_frame.draw_line(Vector2(463,y-1),Vector2(477,y-1),Color("fff3d8"),2,true)
	# Silk tail peeking out beneath the last page.
	_frame.draw_colored_polygon(PackedVector2Array([Vector2(527,511),Vector2(548,510),Vector2(551,553),Vector2(539,544),Vector2(530,555)]),Color("b76651"))
	_frame.draw_line(Vector2(531,512),Vector2(534,546),Color("efc091"),1,true)
	_frame.draw_string(Paper.HAND,Vector2(61,98),TITLES[tab],HORIZONTAL_ALIGNMENT_LEFT,215,28,GREEN)
	_frame.draw_string(Ink.Pen,Vector2(233,97),"第 %d 天    %s" % [_memory.day,_home.sun.clock_text()],HORIZONTAL_ALIGNMENT_RIGHT,196,17,SOFT)
	_frame.draw_string(Paper.HAND,Vector2(509,98),RIGHT_TITLES[tab],HORIZONTAL_ALIGNMENT_LEFT,302,23,GREEN)
	_frame.draw_texture_rect([Ink.ACTIONS[0],Ink.PENCILS,Ink.ACTIONS[1],Ink.POST,Ink.SPROUT][tab],Rect2(836,61,43,43),false)
	_frame.draw_string(Ink.Pen,Vector2(61,487),_hint,HORIZONTAL_ALIGNMENT_LEFT,370,14,SOFT)
	_frame.draw_string(Ink.Pen,Vector2(509,487),"—   %02d   —" % ((tab+1)*2),HORIZONTAL_ALIGNMENT_LEFT,120,15,SOFT)


func _paper(tint: Color, h: int, v: int) -> StyleBoxFlat:
	return Ink.paper(tint,8,h,v)


func _page(x: float) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	_frame.add_child(scroll)
	scroll.position = Vector2(x,127)
	scroll.size = Vector2(380,322)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var bar := scroll.get_v_scroll_bar()
	bar.add_theme_stylebox_override("scroll",Ink.paper(Color.TRANSPARENT,3,3,3))
	for key in ["grabber","grabber_highlight","grabber_pressed"]:
		bar.add_theme_stylebox_override(key,Ink.paper(Color("b8b09b"),3,3,5))
	var page := _box(scroll,false,12) as VBoxContainer
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return page


func _box(parent: Control, horizontal := true, gap := 10) -> BoxContainer:
	var box: BoxContainer = HBoxContainer.new() if horizontal else VBoxContainer.new()
	box.add_theme_constant_override("separation",gap)
	parent.add_child(box)
	return box


func _label(parent: Control, words: String, pt := 16, tint := INK) -> Label:
	var label := Label.new()
	parent.add_child(label)
	label.text = words
	label.add_theme_font_override("font",Paper.HAND if pt>=19 else Ink.Pen)
	label.add_theme_font_size_override("font_size",pt)
	label.add_theme_color_override("font_color",tint)
	return label


func _button(parent: Control, words: String, action: Callable, tint: Color) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.text = words
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",Paper.HAND)
	b.add_theme_font_size_override("font_size",16)
	b.add_theme_stylebox_override("normal",_paper(tint,14,9))
	b.add_theme_stylebox_override("hover",_paper(HONEY.lightened(0.23),14,9))
	b.add_theme_stylebox_override("pressed",_paper(HONEY,14,9))
	b.add_theme_stylebox_override("disabled",_paper(Color.TRANSPARENT,14,9))
	for state in ["font_color","font_hover_color","font_pressed_color"]:
		b.add_theme_color_override(state,INK)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _text(parent: Control, words: String, pt := 17, tint := INK) -> Label:
	var line := _label(parent,words,pt,tint)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return line


func _picture(parent: Control, art: Texture2D, extent: Vector2) -> TextureRect:
	var pic := TextureRect.new()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture = art
	pic.custom_minimum_size = extent
	parent.add_child(pic)
	return pic


func _empty(line: String) -> void:
	var art := _picture(_right,Ink.GARDEN,Vector2(280,186))
	art.modulate = Color("f6eee6")
	_text(_right,line,18,SOFT).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


# 上一次渲染的整张跨页作为正面，排版中的新页由屏幕纹理提供背面。
# 过渡单独挂在 HUD 上，合上时可以立即恢复游戏和鼠标捕获。
func _clear_leaf() -> void:
	if is_instance_valid(_leaf_fx):
		_leaf_fx.hide()
		_leaf_fx.queue_free()
		_leaf_fx = null


func _flip(binding: int, backward: bool) -> void:
	if is_instance_valid(_leaf_fx):
		# 连点时直接落到目标页，不把半张卷起的纸印到下一页上。
		_clear_leaf()
		return
	if Paper.still() or DisplayServer.get_name()=="headless" or not is_inside_tree() or size.x<=0 or size.y<=0:
		return
	var frame := get_viewport().get_texture().get_image()
	if frame==null or frame.is_empty():
		return
	var leaf := TextureRect.new()
	_leaf_fx = leaf
	leaf.texture = ImageTexture.create_from_image(frame)
	leaf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	leaf.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	leaf.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	leaf.z_index = 90
	var fx := ShaderMaterial.new()
	fx.shader = preload("res://scripts/ui/BookTurn.gdshader")
	var rect := _frame.get_global_rect()
	var unit := rect.size/_frame.size
	var viewport := get_viewport_rect().size
	var top := Vector2(26,43) if binding==0 else Vector2(15,40)
	var bottom := Vector2(914,518) if binding==0 else Vector2(925,539)
	var start := (rect.position+top*unit)/viewport
	var end := (rect.position+bottom*unit)/viewport
	var bounds := Vector4(rect.get_center().x/viewport.x,start.x,end.x,start.y)
	fx.set_shader_parameter("origin_page",bounds)
	fx.set_shader_parameter("target_page",bounds)
	fx.set_shader_parameter("bottoms",Vector2(end.y,end.y))
	fx.set_shader_parameter("progress",0.0)
	fx.set_shader_parameter("binding",binding)
	fx.set_shader_parameter("emblem",Ink.SPROUT)
	fx.set_shader_parameter("direction",-1.0 if backward else 1.0)
	leaf.material = fx
	get_parent().add_child(leaf)
	var tween := leaf.create_tween()
	tween.tween_interval(0.035)
	tween.tween_property(fx,"shader_parameter/progress",1.0,0.50 if binding!=0 else 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(leaf.queue_free)


func close() -> void:
	if visible:
		_flip(-1,true)
	hide()


func _arrive(node: Control) -> Tween:
	if Paper.still() or DisplayServer.get_name()=="headless":
		return null
	var tween := node.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	node.modulate.a = 0
	tween.tween_property(node,"modulate:a",1.0,0.15)
	node.position.x -= 9
	tween.tween_property(node,"position:x",node.position.x+9,0.22)
	return tween


func open(home: Node3D, which: int) -> void:
	_center()
	_flip(0 if visible else 1,visible and which<tab)
	tab = which
	_home = home
	_memory = home.memory
	_story_rows.clear()
	_story_panel = null
	for child in _frame.get_children():
		_frame.remove_child(child)
		child.queue_free()
	_left = _page(59)
	_right = _page(507)
	_hint = ""
	match tab:
		0: _tasks(_left)
		4: _housekeeping(_left)
		2,3: _stories(_left)
		_: _journal(_left)
	if not _memory.warning.is_empty():
		_text(_left,_memory.warning,14,ROSE)
	for i in TABS.size():
		var b := _button(_frame,TABS[i],home.notebook.bind(i),Color.TRANSPARENT)
		for state in ["normal","hover","pressed"]:
			b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		b.add_theme_color_override("font_hover_color",ROSE)
		b.position = Vector2(489+83*i,2 if i==tab else 10)
		b.size = Vector2(79,43 if i==tab else 34)
		if i==tab:
			b.add_theme_color_override("font_color",PAPER)
			b.add_theme_color_override("font_hover_color",HONEY)
			b.add_theme_color_override("font_pressed_color",HONEY)
	var close := _button(_frame,"合上   Esc",home.notebook.bind(-1),Color.TRANSPARENT)
	close.position = Vector2(781,466)
	show()
	_center()
	_frame.queue_redraw()


func _card(parent: Control, icon: int, title: String, info: String) -> void:
	var row := _box(parent,true,14)
	var stamp := Stamp.new()
	stamp.kind = icon
	stamp.custom_minimum_size = Vector2(64,64)
	row.add_child(stamp)
	var words := _box(row,false,4)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(words,title,20,GREEN)
	_text(words,info,16,SOFT)


func _housekeeping(page: Control) -> void:
	var house := _memory.house
	var at := house.stamp(_memory.day,_memory.hour)
	var current = _home.life.chores
	var msg := "她们会自己照看家里。忙起来时，按 G 就能搭把手。"
	if current.active():
		msg = _home.life.NAMES[current.worker]+"在"+current.label()
		msg += "   ·   你也在帮忙" if current.helped else "   ·   收起后按 G 帮她"+house.JOBS[current.job][3]
	elif _home.breakfast.active():
		msg = "早餐进行中   ·   收起后按 B 来餐厨帮忙吧。"
	_text(page,msg,16,GREEN)
	var details := _box(page,false,15)
	var laundry := "待洗的衣服已经分好颜色了"
	if house.washed():
		laundry = "洗好了，等小奈拿去窗边晾晒"
	elif house.hanging():
		var left := house.dry_in(at)
		laundry = "已经晒干，可以收进来了" if left==0 else "正在晒太阳，约 %d 分钟后干透" % left
	elif house.last.has("gather"):
		laundry = "已经叠好，放在了床尾"
	_card(details,2,"窗边的衣裳",laundry)
	var fridge := "鸡蛋 %d 颗   ·   吐司 %d 片" % [house.eggs,house.bread]
	_card(details,0,fridge,"该补货了，小玲会记得" if mini(house.eggs,house.bread)<=3 else "还够三个人吃 %d 次早餐" % floori(mini(house.eggs,house.bread)/3.0))
	var place := "小圆几" if _home.plan.house.pages.position.y>0.50 else "客厅茶几"
	var note := "她看完书会把它留在"+place+"上"
	if house.last.has("novel"):
		note = place+("上摊着一本翻开的书" if house.reading() else "上有本夹着红叶的书")
		if house.novel_page>0:
			note = place+("上摊到第 %d 页" % house.novel_page if house.reading() else "上，红叶夹在第 %d 页" % house.marked_page)
	_card(details,1,"小奈的书",note)
	_hint = "餐桌边还有面包屑，小奈一会儿来打扫。" if house.crumbs() else "餐桌干干净净的。按 I 看看冰箱里的食材。"
	var right := _right
	if house.recent.is_empty():
		_empty("第一件家务做完，就会记在这里。")
	for record in house.recent:
		var time := int(record[1])
		var job: Array = house.JOBS[record[0]]
		var who: String = _home.life.NAMES[job[2]]
		if record[2]:
			who = "你和"+who
		var row := _box(right,true,18)
		_label(row,"第 %d 天  %02d:%02d" % [floori(time/1440.0),floori(time%1440/60.0),time%60],15,SOFT)
		_text(row,who+"  ·  "+job[0],15,GREEN if record[2] else INK)


func _tasks(page: Control) -> void:
	var info := "想和她们做点什么？"
	if _home.breakfast.active():
		info = "正在吃早饭。收起后按 B 加入，或等她们收拾完再约。"
	elif _home.together.active():
		info = "正在"+Together.TITLES[_home.together.index]+"，结束后再约下一件吧。"
	elif not _home._resume_on_close:
		info = "生活已暂停。收起后按 P 继续，再来邀请她们吧。"
	_hint = "点选或按 1 – 4 邀请，第一人称时请靠近她。"
	_text(page,info,17,GREEN)
	_text(_right,"一起动手，家里也会舒服一点。",17,GREEN)
	var note := [
		"挑一款喜欢的茶味" if _memory.flavour<0 else "上次选了"+Memory.TASTES[_memory.flavour],
		"读《沿河的末班车》" if _memory.page==0 else ("再读一遍" if _memory.page==Memory.PAGES.size() else "从第 %d 页继续" % _memory.next_page()),
		"一人拉住毯子的一角","给窗边的小花浇水"]
	for i in 4:
		var id: String = Memory.TASKS[i]
		var done: bool = _home.together.disabled(id)
		var b := _button(page if i<2 else _right,"",_home.start_activity.bind(id),Color.TRANSPARENT)
		b.custom_minimum_size = Vector2(330,108)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = done or _home.breakfast.active() or _home.together.active() or not _home._resume_on_close
		if b.disabled:
			b.modulate.a = 0.64
		var icon := Stamp.new()
		icon.kind = i
		b.add_child(icon)
		icon.position = Vector2(10,22)
		var col := _box(b,false,4)
		col.position = Vector2(93,11)
		var partner: int = Memory.PARTNERS[i]
		_label(col,_home.life.NAMES[partner]+"    /    "+Plan.ROOMS[Together.ROOMS[i]],14,GREEN)
		_label(col,"%d   %s" % [i+1,Together.TITLES[i]],21)
		_label(col,"今天完成了  ·  明天再来" if done else note[i],15,SOFT)
		for node: Control in b.find_children("*","Control",true,false):
			node.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _journal(page: Control) -> void:
	page.add_theme_constant_override("separation",17)
	_hint = "每件事每天增进一次默契，围坐喝茶也算约定。"
	for i in 2:
		var row := _box(page,true,12)
		var face := _picture(row,Ink.PORTRAITS[i],Vector2(74,80))
		face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var body := _box(row,false,5)
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tint := GREEN if i==0 else ROSE
		var header := _box(body,true,10)
		_label(header,_home.life.NAMES[i],22,tint)
		_label(header,_memory.stage(i),16,SOFT).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var detail: String = "还没一起泡过茶" if _memory.flavour<0 else "记得你喜欢"+Memory.TASTES[_memory.flavour]
		if i==1:
			detail = "等你一起翻开第一页" if _memory.page==0 else "书签在第 %d / %d 页" % [_memory.page,Memory.PAGES.size()]
		_text(body,detail,16)
		_text(body,_memory.habits.describe(i),16,tint)
		_text(body,_memory.habits.note(i),16,INK)
		var level: int = _memory.bond[i]
		_label(body,"默契   "+"● ".repeat(mini(6,level))+"○ ".repeat(maxi(0,6-level)),14,tint)
		if i==0:
			page.add_child(Paper.Rule.new())
	if _memory.entries.is_empty():
		var line := "还没有写下第一笔。\n一起泡壶茶，或读一页书吧。"
		if _memory.has_plate():
			line = "桌上还有她们留给你的草莓吐司。\n收起手记，等她们忙完后按 Y 拿取。"
		_empty(line)
		return
	for item in _memory.entries:
		var entry := _box(_right,false,4)
		var minute := int(item[1])
		_label(entry,"第 %d 天    %02d:%02d" % [item[0],floori(minute/60.0),minute%60],15,GREEN)
		_text(entry,_memory.entry_text(item),18)
		entry.add_child(Paper.Rule.new())


func _stories(page: Control) -> void:
	var stories := _memory.stories
	var rows := _memory.away.rows if tab==3 else stories.history
	_hint = "上次离家时的故事，保留最近 24 段。" if tab==3 else "点标题重读，最近 32 段保存在本机。"
	if tab==3:
		_text(page,"有些事，你回来时她们会亲口讲给你听。" if rows.is_empty() else _memory.away.summary(),18,GREEN)
	else:
		_text(page,"小玲  &  小奈     ·     "+stories.stage(),20,GREEN)
		_text(page,stories.detail(),16)
		if not stories.revisited.is_empty() or not stories.associations.is_empty():
			_text(page,stories.last_recollection(),16,GREEN)
		for item in _memory.favors:
			if item[2]>0:
				_text(page,"第 %d 天的早餐  ·  %s" % [item[2],Memory.FAVORS[item[0]][1]],16,ROSE)
				break
	if rows.is_empty():
		_empty("还没有新的留言。\n下次回家，来这里看看吧。" if tab==3 else "她们的小故事会留在这里。\n收起手记，听听她们在聊什么吧。")
		return
	var list := _box(page,false,6)
	for i in rows.size():
		var row: Array = rows[i]
		var b := _button(list,"第 %d 天    %s" % [row[0],stories.BOOK[row[2]].title],_read_story.bind(i),Color.TRANSPARENT)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		_story_rows.append(b)
	_story_panel = _right
	_read_story(0)


func _read_story(index: int) -> void:
	for i in _story_rows.size():
		_story_rows[i].add_theme_stylebox_override("normal",_paper(Color("dae3cf") if index==i else Color.TRANSPARENT,14,9))
	var scroll := _story_panel.get_parent() as ScrollContainer
	scroll.scroll_vertical = 0
	if _story_panel.get_child_count()>0:
		if _turn:
			_turn.kill()
		scroll.position.x = 507
		scroll.modulate.a = 1
		_turn = _arrive(scroll)
	for child in _story_panel.get_children():
		_story_panel.remove_child(child)
		child.queue_free()
	var row: Array = _memory.away.rows[index] if tab==3 else _memory.stories.history[index]
	var data: Dictionary = _memory.stories.BOOK[row[2]]
	var minute := int(row[1])
	var room := Plan.room_at(Plan.STATIONS[_home.life.MEETINGS[data.place][0]][0])
	_text(_story_panel,data.title,24,INK)
	_text(_story_panel,"第 %d 天  %02d:%02d    ·    %s" % [row[0],floori(minute/60.0),minute%60,Plan.ROOMS[room]],16,SOFT)
	_story_panel.add_child(Paper.Rule.new())
	if row[2] in _memory.stories.BREAKFAST_NOTES:
		_label(_story_panel,"早餐小记",16,GREEN)
		_text(_story_panel,_memory.stories.BREAKFAST_NOTES[row[2]],18)
	elif data.tone=="quiet":
		_label(_story_panel,"悄悄做的小事",16,GREEN)
		for words in data.lines:
			_text(_story_panel,words,18)
	else:
		for i in data.lines.size():
			var who: int = (data.first+i)%2
			var line := _box(_story_panel,true,12)
			_label(line,_home.life.NAMES[who],17,GREEN if who==0 else ROSE)
			_text(line,data.lines[i],18)
