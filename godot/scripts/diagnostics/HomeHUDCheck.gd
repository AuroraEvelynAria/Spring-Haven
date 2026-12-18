extends SceneTree

## 在独立的小家里真实点击各入口，确保图画没有拦住按钮或误触室内物件。
const Scene := preload("res://scenes/SharedHome/SharedHome.tscn")
const Home := preload("res://scenes/SharedHome/SharedHome.gd")
var h: Home
var checks := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)


func _click(point: Vector2, key: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = key
	e.position = point
	e.global_position = point
	e.pressed = true
	root.push_input(e,true)
	e = e.duplicate()
	e.pressed = false
	root.push_input(e,true)
	for i in 3:
		await process_frame


func _key(key: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.pressed = true
	root.push_input(e)
	e = e.duplicate()
	e.pressed = false
	root.push_input(e)
	for i in 3:
		await process_frame


func _run() -> void:
	h = Scene.instantiate()
	h.memory_path = ":memory:"
	h.online_dialogue = false
	root.add_child(h)
	for j in 20:
		await process_frame
	var ui := h.hud
	var frame := root.get_visible_rect()
	for entry in [ui._time_tab,ui._bar,ui._shelf,ui._top_sheet]:
		_check(frame.encloses(entry.get_global_rect()),"四角入口都在视窗内")
		_check(not frame.grow_individual(-230,-100,-230,-100).intersects(entry.get_global_rect()),"中央留给房间")
	_check(not ui.drawer_open() and not ui._tip.visible,"默认不挡画面")
	var menu: Button = ui._menu_icon.get_parent()
	await _click(menu.get_global_rect().get_center())
	_check(ui.drawer_open() and frame.encloses(ui._tools.get_global_rect()),"打开菜单且不溢出")
	_check(not ui._tools.get_global_rect().intersects(ui._shelf.get_global_rect()),"菜单不遮常用操作")
	await _click(ui._lamps[0].get_global_rect().get_center())
	_check(h.sun.lamp_modes[0]!=0 and ui.drawer_open(),"调整灯光不关菜单")
	await _key(KEY_ESCAPE)
	_check(not ui.drawer_open() and h.is_inside_tree(),"Esc 先收菜单")
	await _click(ui._friends[1].get_global_rect().get_center())
	_check(h.follow==1,"点小奈跟随")
	await _click(ui._camera_icon.get_parent().get_global_rect().get_center())
	_check(h.auto_watch,"恢复自动跟拍")
	await _click(ui._pause_icon.get_parent().get_global_rect().get_center())
	_check(h.life.paused and ui._tip.visible,"暂停")
	await _key(KEY_P)
	_check(not h.life.paused,"恢复生活")
	await _key(KEY_F9)
	var hour := h.memory.hour
	await _check_quiet(hour)
	await _click(frame.get_center(),MOUSE_BUTTON_RIGHT)
	_check(ui.visible and not ui.quiet,"右键恢复")
	await _key(KEY_F9)
	await _key(KEY_ESCAPE)
	_check(ui.visible and not ui.quiet,"Esc 恢复")
	await _key(KEY_F9)
	await _key(KEY_J)
	_check(ui.visible and ui.journal.visible,"净屏时仍可打开手记")
	await _key(KEY_ESCAPE)
	for i in 2:
		var b: Button = ui._shelf.get_child(0).get_child(i)
		await _click(b.get_global_rect().get_center())
		_check(ui.journal.visible and ui.journal.tab==i,"点图标打开邀约或手记")
		await _key(KEY_ESCAPE)
	h.life.speech.emit(0,"茶杯碰在一起，音还不一样。")
	await process_frame
	_check(ui._speaker.get_rect().end.x<ui._bubble.get_theme_stylebox("normal").content_margin_left and ui._bubble.horizontal_alignment==HORIZONTAL_ALIGNMENT_LEFT,"姓名不遮首字")
	var door: Button = ui._shelf.get_child(0).get_child(3)
	await _click(door.get_global_rect().get_center())
	_check(h.player!=null and not ui._bar.visible and not ui._shelf.visible,"第一人称让出视野")
	await _key(KEY_TAB)
	_check(h.player==null and ui._shelf.visible,"俯视恢复")
	await _click(menu.get_global_rect().get_center())
	await _click(ui._brunch.get_global_rect().get_center())
	_check(h.breakfast.active() and not ui.drawer_open(),"从菜单跳到早餐")
	_check(not ui._breakfast_action.get_global_rect().intersects(ui._bar.get_global_rect()) and not ui._breakfast_action.get_global_rect().intersects(ui._shelf.get_global_rect()),"早餐与底栏不重叠")
	h.queue_free()
	await process_frame
	print("HOME_HUD_CHECK checks=%d failures=%d"%[checks,failed])
	quit(int(failed>0))


func _check_quiet(hour: float) -> void:
	for i in 5:
		await process_frame
	_check(not h.hud.visible and h.hud.quiet and h.memory.hour!=hour,"隐藏界面后生活仍继续")
