extends Control

const Paper := preload("res://scripts/ui/MorningPaper.gd")
const Layout := preload("res://scenes/SharedHome/HomeLayout.gd")
const Catalog := Layout.Catalog
const Tile := preload("res://scenes/SharedHome/HomeCatalogTile.gd")
const Life := preload("res://scenes/SharedHome/HomeLife.gd")
const PLAN_INK := Color("45705a")
const PALE := Color("e6ecd9")
var _home: Node3D
var _layout: Layout
var _camera: Camera3D
var _panel := PanelContainer.new()
var _hint: Label
var _selection: Label
var _stock := GridContainer.new()
var _page: Button
var _labels: Label
var _swatches: Array[Button] = []
var _put_away: Button
var _offset := 0
var _turn: Button
var _undo: Button
var _resume := false
var _back_to_player := false
var _old_size := 0.0
var _history: Array[Dictionary] = []
var _before: Dictionary
var _anchor: Vector3
var _grab: Vector3
var _issue := ""
var _blocked := Vector3.INF
var selected := "table"
var dragging := false


func _label(parent: Control, words: String, pt: int, color := Paper.INK) -> Label:
	var l := Label.new()
	parent.add_child(l)
	l.text = words
	l.add_theme_font_override("font",Paper.HAND)
	l.add_theme_color_override("font_color",color)
	l.add_theme_font_size_override("font_size",pt)
	return l


func _button(parent: Control, words: String, callback: Callable, accent := false) -> Button:
	var b := Button.new()
	b.text = words
	b.focus_mode = FOCUS_NONE
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.add_theme_font_override("font",Paper.HAND)
	b.add_theme_font_size_override("font_size",17)
	b.add_theme_stylebox_override("normal",Paper.sheet(Paper.PINE if accent else Paper.KRAFT,10,8))
	b.add_theme_stylebox_override("hover",Paper.sheet(PLAN_INK if accent else Color("f6d69d"),10,8))
	b.add_theme_stylebox_override("pressed",Paper.sheet(Paper.MOSS,10,8))
	b.add_theme_stylebox_override("disabled",Paper.sheet(Color("f4f1e8"),10,8))
	Paper.text_color(b,Paper.PAPER if accent else Paper.INK)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func build(home: Node3D) -> void:
	_home = home
	_layout = home.layout
	_camera = home.overview
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hide()
	add_child(_panel)
	_panel.mouse_filter = MOUSE_FILTER_STOP
	_panel.resized.connect(_frame_room)
	_panel.custom_minimum_size.x = 284
	_panel.add_theme_stylebox_override("panel",Paper.sheet(Paper.PAPER,16,14,true))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",8)
	_panel.add_child(box)
	var heading := HBoxContainer.new()
	box.add_child(heading)
	heading.add_child(Paper.Sprig.new())
	_label(heading,"布置小家",25,Paper.PINE)
	_label(heading,"   一楼",15,Paper.MOSS)
	var storage := _row(box)
	_labels = _label(storage,"",17,Paper.PINE)
	_labels.size_flags_horizontal = SIZE_EXPAND_FILL
	_page = _button(storage,"下页  ›",_next_page)
	_page.custom_minimum_size.x = 76
	_page.add_theme_font_size_override("font_size",14)
	box.add_child(_stock)
	_stock.columns = 3
	_stock.add_theme_constant_override("h_separation",5)
	_stock.add_theme_constant_override("v_separation",5)
	_stock.custom_minimum_size.y = 139
	for i in 6:
		var tile := Tile.new()
		tile.focus_mode = FOCUS_NONE
		tile.custom_minimum_size = Vector2(80,67)
		tile.add_theme_stylebox_override("normal",Paper.sheet(Paper.KRAFT,0,0))
		tile.add_theme_stylebox_override("hover",Paper.sheet(Color("f5d19d"),0,0))
		tile.add_theme_stylebox_override("pressed",Paper.sheet(PALE,0,0))
		tile.pressed.connect(func(): retrieve(tile.key))
		_stock.add_child(tile)
	_selection = _label(box,"",19,Paper.PINE)
	_selection.add_theme_stylebox_override("normal",Paper.sheet(PALE,10,7))
	var colors := _row(box)
	for i in Catalog.COLORS.size():
		var button := Button.new()
		button.focus_mode = FOCUS_NONE
		button.custom_minimum_size = Vector2(35,31)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.tooltip_text = Catalog.COLOR_NAMES[i]
		button.pressed.connect(dye.bind(i))
		colors.add_child(button)
		_swatches.append(button)
	var actions := _row(box)
	_turn = _button(actions,"旋转   R",rotate_item)
	_put_away = _button(actions,"收进柜子",store_item)
	_label(box,"拖动圆点摆放   ·   方向键微调 10 厘米",14)
	_hint = _label(box,"",15,PLAN_INK)
	_hint.custom_minimum_size = Vector2(236,49)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var tools := _row(box)
	_undo = _button(tools,"撤销   U",undo)
	_button(tools,"恢复初始",reset)
	_button(box,"保存布置    Enter",confirm,true)
	_button(box,"放弃修改    Esc",cancel)
	resized.connect(_frame_room)


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",7)
	parent.add_child(row)
	return row


func _next_page() -> void:
	_offset += 6
	_refresh_catalog()


func _refresh_catalog() -> void:
	var keys := []
	for key in Catalog.TITLES:
		if not _layout.is_out(key):
			keys.append(key)
	if _offset>=keys.size():
		_offset = 0
	_labels.text = "收纳柜  ·  %d 件" % keys.size() if not keys.is_empty() else "都摆好啦，柜子空了"
	_page.visible = keys.size()>6
	_page.text = "%d / %d  ›" % [floori(_offset/6.0)+1,ceili(keys.size()/6.0)]
	for i in 6:
		var tile := _stock.get_child(i) as Tile
		tile.visible = _offset+i<keys.size()
		if tile.visible:
			var key: String = keys[_offset+i]
			tile.show_item(key,_layout.plan.movable[key])
	for i in _swatches.size():
		var b := _swatches[i]
		b.disabled = selected in Catalog.FIXED
		var base := Paper.sheet(Color(Catalog.COLORS[i]),0,0)
		base.set_corner_radius_all(12)
		base.set_border_width_all(3 if i==_layout.palette(selected) else 1)
		base.border_color = PLAN_INK if i==_layout.palette(selected) else Color("d5b89a")
		b.add_theme_stylebox_override("normal",base)
		var hover := base.duplicate() as StyleBoxFlat
		hover.set_border_width_all(3)
		hover.border_color = Paper.PAPER
		b.add_theme_stylebox_override("hover",hover)
		b.add_theme_stylebox_override("pressed",hover)
		b.add_theme_stylebox_override("disabled",base)
		b.modulate.a = 0.36 if b.disabled else 1.0


func retrieve(key: String) -> void:
	if dragging:
		return
	var before := _layout.snapshot()
	if not _layout.retrieve(key,_home.life.agents):
		_warn("附近没有空位，先把别的家具挪开吧。")
		return
	_remember(before)
	_select(key)
	_hint.text = "已经取出。拖动绿色圆点换个位置。"


func store_item() -> void:
	if dragging or selected in Catalog.FIXED:
		return
	_remember(_layout.snapshot())
	Catalog.set_out(_layout.plan.movable[selected],false)
	_layout.update_nook()
	_offset = 0
	_select("table")
	_hint.text = "已收好。点柜子里的家具就能再取出。"


func dye(shade: int) -> void:
	if dragging or selected in Catalog.FIXED or shade==_layout.palette(selected):
		return
	_remember(_layout.snapshot())
	Catalog.dye(_layout.plan.movable[selected],shade)
	_select(selected)


func begin() -> void:
	if visible or not _home.life.ready_to_live:
		return
	if _home.breakfast.active() or _home.together.active() or _home.life.meeting in ["meal","album"]:
		_home.hud.notice("等这次活动结束，再按 Z 搬家具吧")
		return
	_back_to_player = _home.player!=null
	if _back_to_player:
		_home.toggle_view()
	_resume = not _home.life.paused
	if _resume:
		_home.toggle_pause()
	_home._pan = false
	_history.clear()
	_offset = 0
	_old_size = _camera.size
	_home.hud.hide()
	_home.plan.pendant_fixture.hide()
	show()
	_frame_room()
	_select("table")


func _frame_room() -> void:
	if not visible or size.y<1:
		return
	_panel.position = Vector2(24,(size.y-_panel.size.y)*0.5)
	var scale := minf((size.x-366.0)/12.8,(size.y-62.0)/9.62)
	_camera.size = size.y/scale
	var target := Vector3(-157.0/scale,0.6,-0.075)
	_camera.cull_mask = _home.plan.fade_walls(Vector3.BACK)
	_camera.position = target+Vector3(0,16,3.9)
	_camera.look_at(target)
	queue_redraw()


func _select(key: String) -> void:
	selected = key if _layout.is_out(key) else "table"
	key = selected
	_blocked = Vector3.INF
	_selection.text = Layout.TITLES[key]
	_turn.disabled = key not in Catalog.TURNABLE
	_put_away.disabled = key in Catalog.FIXED
	_refresh_catalog()
	if key not in Catalog.FIXED:
		_selection.text += "   ·   "+Catalog.COLOR_NAMES[_layout.palette(key)]
	_undo.disabled = _history.is_empty()
	_hint.add_theme_color_override("font_color",PLAN_INK)
	_hint.text = "桌椅和吊灯一起移动。\n中心点要留在浅色框里。" if key=="table" else "选好位置松手。\n右键取消这次拖动。"
	queue_redraw()


func _warn(message: String) -> void:
	_hint.add_theme_color_override("font_color",Paper.SEAL.darkened(0.17))
	_hint.text = message


func _world(screen: Vector2) -> Vector3:
	return Plane(Vector3.UP,0).intersects_ray(_camera.project_ray_origin(screen),_camera.project_ray_normal(screen))


func _project(point: Vector3) -> Vector2:
	return _camera.unproject_position(point)


func _screen_rect(rect: Rect2) -> Rect2:
	return Rect2(_project(Vector3(rect.position.x,0,rect.position.y)),_project(Vector3(rect.end.x,0,rect.end.y))-_project(Vector3(rect.position.x,0,rect.position.y)))


func _pick(screen: Vector2) -> String:
	for key in Layout.TITLES:
		if not _layout.is_out(key):
			continue
		if _project(_layout.center(key)).distance_to(screen)<17:
			return key
	for key in Layout.TITLES:
		if not _layout.is_out(key):
			continue
		var r := _screen_rect(_layout.footprint(key))
		if r.grow_individual(2,15,2,3).has_point(screen):
			return key
	return ""


func _draw() -> void:
	if not visible or not _layout:
		return
	var tint := Paper.SEAL if _issue!="" else Color("377756")
	if dragging:
		for x in range(-12,13):
			draw_line(_project(Vector3(x*0.5,0,-4.4)),_project(Vector3(x*0.5,0,4.4)),Color(Paper.PAPER,0.30),1.0)
		for z in range(-8,9):
			draw_line(_project(Vector3(-6.2,0,z*0.5)),_project(Vector3(6.2,0,z*0.5)),Color(Paper.PAPER,0.30),1.0)
	if selected=="table":
		var zone := _screen_rect(Rect2(2.10,2.32,1.30,0.73))
		draw_rect(zone,Color(Paper.PAPER,0.34))
		draw_rect(zone,Paper.PAPER,false,2)
	for key in Layout.TITLES:
		if not _layout.is_out(key):
			continue
		var p := _project(_layout.center(key))
		if key==selected:
			var bounds := _screen_rect(_layout.footprint(key)).grow(3)
			draw_rect(bounds,Color(tint,0.13))
			draw_rect(bounds,Paper.PAPER,false,5)
			draw_rect(bounds,tint,false,2)
			draw_circle(p,12,Paper.PAPER)
			draw_circle(p,9,tint)
			for d in [Vector2.UP,Vector2.RIGHT]:
				draw_line(p-d*5,p+d*5,Paper.PAPER,2)
		else:
			draw_circle(p+Vector2(1,2),9,Color(Paper.INK,0.32))
			draw_circle(p,8,Paper.PAPER)
			draw_circle(p,4,PLAN_INK)

	if _blocked.is_finite():
		var p := _project(_blocked)
		draw_circle(p,16,Paper.PAPER)
		draw_circle(p,13,Paper.SEAL)
		for line in [Vector2(5,5),Vector2(-5,5)]:
			draw_line(p-line,p+line,Paper.PAPER,3.0,true)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
			_revert_drag()
		if event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed:
				var key := _pick(event.position)
				if key=="":
					return
				_select(key)
				_before = _layout.snapshot()
				_anchor = _layout.center(key)
				_grab = _world(event.position)
				dragging = true
			elif dragging:
				dragging = false
				_finish_move()
		queue_redraw()
	elif dragging and event is InputEventMouseMotion:
		var shift := (_world(event.position)-_grab).snapped(Vector3(0.1,0,0.1))
		var target := _anchor+shift
		_layout.move(selected,[roundi(target.x*100),roundi(target.z*100),_layout.pose(selected)[2]])
		_issue = _layout.problem(selected,_home.life.agents)
		if _issue=="":
			_hint.text = "可以先放在这里"
			_hint.add_theme_color_override("font_color",PLAN_INK)
		else:
			_warn(_issue)
		queue_redraw()


func _revert_drag() -> void:
	if dragging:
		dragging = false
		_layout.apply(_before)
		_issue = ""
		_select(selected)


func _finish_move() -> void:
	var issue := _layout.problem(selected,_home.life.agents)
	if _before==_layout.snapshot():
		issue = ""
	elif issue!="":
		_layout.apply(_before)
	else:
		_remember(_before)
	_issue = ""
	_select(selected)
	if issue!="":
		_warn(issue+"，已放回原处")


func _remember(before: Dictionary) -> void:
	_history.append(before)
	if _history.size()>48:
		_history.pop_front()


func nudge(x: int, z: int) -> void:
	if dragging:
		return
	_before = _layout.snapshot()
	var pose := _layout.pose(selected)
	_layout.move(selected,[pose[0]+x*10,pose[1]+z*10,pose[2]])
	_finish_move()


func rotate_item() -> void:
	if _turn.disabled:
		return
	if not dragging:
		_before = _layout.snapshot()
	var pose := _layout.pose(selected)
	pose[2] = (pose[2]+1)%4
	_layout.move(selected,pose)
	if not dragging:
		_finish_move()
	else:
		_issue = _layout.problem(selected,_home.life.agents)
		queue_redraw()


func undo() -> void:
	_revert_drag()
	if not _history.is_empty():
		_layout.apply(_history.pop_back())
		_select(selected)


func reset() -> void:
	_revert_drag()
	var before := _layout.snapshot()
	if not before.is_empty():
		_remember(before)
		_layout.apply({})
		_select("table")


func cancel() -> void:
	_revert_drag()
	_layout.apply(_home.memory.furniture)
	_close()


func confirm() -> void:
	if dragging:
		return
	var changes := _layout.snapshot()
	var issue := _layout.validate(changes,_home.life.agents)
	if issue!="":
		_warn(issue)
		return
	if not _layout.reachable(Life.new_mesh(),_home.life.agents):
		_blocked = _layout.blocked_at
		_warn("她们走不到红叉处。\n请留出过道，或按 U 撤销。")
		queue_redraw()
		return
	var previous: Dictionary = _home.memory.furniture
	_home.memory.furniture = changes
	if not _home.memory.save():
		_home.memory.furniture = previous
		_warn(_home.memory.warning)
		return
	_home._layout_due = -1
	_home.life.rebuild_routes()
	_close()
	_home.hud.notice("布置好了，她们会按新位置走动" if _home.memory_path!="" else "本次布置已应用，未载入存档")


func _close() -> void:
	hide()
	_camera.size = _old_size
	_home._position_camera()
	_home.hud.show()
	if _resume:
		_home.toggle_pause()
	if _back_to_player:
		_home.toggle_view()


func handle(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if event.echo and code not in [KEY_LEFT,KEY_UP,KEY_RIGHT,KEY_DOWN]:
		return
	match code:
		KEY_ESCAPE:
			if dragging:
				_revert_drag()
			else:
				cancel()
		KEY_R: rotate_item()
		KEY_DELETE: store_item()
		KEY_U: undo()
		KEY_ENTER,KEY_KP_ENTER: confirm()
		KEY_LEFT: nudge(-1,0)
		KEY_RIGHT: nudge(1,0)
		KEY_UP: nudge(0,-1)
		KEY_DOWN: nudge(0,1)
