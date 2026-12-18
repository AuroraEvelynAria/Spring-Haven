extends SceneTree

## Run with --headless --fixed-fps 60. No real dialogue requests, layout saves or credentials.
const EDITOR := preload("res://scenes/IndoorRoom/IndoorRoomEditor.tscn")
const Plan := preload("res://scenes/SharedHome/HomePlan.gd")
const Home := preload("res://scenes/SharedHome/SharedHome.gd")
var _failures := 0
var _checks := 0
var _speech := []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	_checks += 1
	if not ok:
		push_error(detail)
		_failures += 1


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event)


func _enter(editor: Node) -> Home:
	editor.get_node("%SharedHome").pressed.emit()
	var home: Home = editor.get("_home")
	home.set_dialogue(false)
	home.life._rng.seed = 20261218
	home.life.speech.connect(func(i: int, line: String): _speech.append([i, line]))
	return home


func _run() -> void:
	var editor := EDITOR.instantiate()
	editor.set("home_memory_path", ":memory:")
	editor.set("save_path", "user://diagnostics/unsaved_%d.json" % Time.get_ticks_usec())
	root.add_child(editor)
	await process_frame
	_check(editor.call("try_place", "Sofa", Vector2(-0.5, 0.18), 15.0), "准备未保存的单间布局")
	var sofa := editor.call("get_room").get_node("Furniture/Sofa") as Node3D
	var before := sofa.transform
	var previous_msaa := root.msaa_3d
	var home := _enter(editor)
	var life := home.life
	for i in 30:
		await physics_frame
	_check(not editor.visible and not editor.is_processing_input(), "新家应独占画面和输入")
	_check(life.ready_to_live and life.agents.size()==2 and life.visits==[1,1], "两人的开场活动")
	_check(root.get_camera_3d()==home.overview, "打开俯视相机")
	_check(home.dialogue._child.is_empty(), "关闭联网后不应启动对话服务")
	var map := life._nav_map
	var start: Vector3 = Plan.STATIONS["tea"][0]
	for job in Plan.STATIONS:
		var target: Vector3 = Plan.STATIONS[job][0]
		var point := NavigationServer3D.map_get_closest_point(map,target)
		var path := NavigationServer3D.map_get_path(map,start,target,true)
		_check(point.distance_to(target)<0.12 and not path.is_empty() and
			path[-1].distance_to(target)<0.12, "站位不可达 "+job)
	_press(KEY_2)
	_check(home.follow==1, "跟随小奈")
	_press(KEY_TAB)
	await physics_frame
	_check(home.player!=null and root.get_camera_3d()!=home.overview, "切换为第一人称")
	_press(KEY_L)
	_check(home.sun.lamp_modes[2]!=0, "切换所在地的灯")
	_press(KEY_L)
	_press(KEY_L)
	_check(home.sun.lamp_modes[2]==0, "恢复自动照明")
	_press(KEY_ESCAPE)
	_check(home.player==null and home.follow==1, "返回跟随相机")
	_press(KEY_0)
	_check(home.follow==-1, "返回全屋")
	_press(KEY_P)
	var frozen := home.sun.hour
	for i in 10:
		await physics_frame
	_check(life.paused and home.sun.hour==frozen, "暂停时钟")
	_press(KEY_P)
	_press(KEY_H)
	for i in 150:
		await physics_frame
	_check(home.sun.darkness>0.9 and home.sun.energy[0]>0.9 and home.sun.energy[1]<0.1, "入夜后有人房间开灯")
	for i in 1300:
		if life._shared>=0.9:
			break
		await physics_frame
	_check(life._shared>=0 and life.meeting=="tea", "两人在客厅会合")
	_check(life.visits==[2,2] and _speech.size()>=3, "先邀请，再见面交谈")
	_press(KEY_TAB)
	for i in 4:
		await physics_frame
	_check(home.nearby()==0, "在客厅看向小玲")
	_press(KEY_E)
	_check(life._greet[0]>0, "回应问候")
	_press(KEY_F)
	_check(home.seat!=null and home.plan.guest_cup.visible, "入座后给玩家留第三杯茶")
	_press(KEY_ESCAPE)
	_check(home.seat==null and home.player.input_enabled, "离座恢复走动")
	_press(KEY_TAB)
	# 开场的四句对话，外加给玩家倒茶的时间。
	for i in 1150:
		if life.meetings_finished==1:
			break
		await physics_frame
	_check(life.meetings_finished==1 and home.plan.cups[0].visible, "喝完茶将杯子放回桌上")
	if DisplayServer.get_name()=="headless":
		for i in 9200:
			if life.meetings_finished>=3 and life.rooms_visited==[15,15]:
				break
			await physics_frame
		_check(life.meetings_finished>=3, "窗边与餐桌的双人活动")
		_check(life.rooms_visited==[15,15], "两人走遍四间房")
		_check(life.failures==0, "寻路失败 %d 次" % life.failures)
	_press(KEY_T)
	_check(life.meeting=="tea", "主动邀约")
	_press(KEY_ESCAPE)
	await process_frame
	await process_frame
	_check(editor.visible and editor.is_processing_input() and root.msaa_3d==previous_msaa, "恢复工坊状态")
	_check(sofa.transform==before and editor.call("_has_unsaved_changes"), "未保存的家具位置丢失")
	home = _enter(editor)
	for i in 15:
		await physics_frame
	_check(home.life.ready_to_live and root.get_camera_3d()==home.overview, "再次进入新家")
	home.leave()
	await process_frame
	editor.queue_free()
	await process_frame
	print("SHARED_HOME_CHECK checks=%d failures=%d" % [_checks,_failures])
	quit(int(_failures>0))
