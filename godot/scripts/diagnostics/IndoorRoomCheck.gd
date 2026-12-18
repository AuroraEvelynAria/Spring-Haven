extends SceneTree

const EDITOR_SCENE := preload("res://scenes/IndoorRoom/IndoorRoomEditor.tscn")
const LAYOUT_BACKUP_SUFFIX := ".bak"
const ORIGINAL_FURNITURE := ["Sofa", "CoffeeTable", "LoungeChair", "FloorLamp", "Sideboard"]
const V3_ADDITIONS := [
	"RattanChair", "RoundPouf", "RoundSideTable", "WritingDesk", "OpenBookcase",
	"SingleBed", "Nightstand", "CeramicPlanter",
]

const CATALOG := ORIGINAL_FURNITURE + V3_ADDITIONS + ["Wardrobe"]
const STOCK_PLACED := ["FloorLamp", "RattanChair", "WritingDesk", "SingleBed", "Nightstand", "CeramicPlanter", "Wardrobe"]

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var test_layout_path := "user://diagnostics/indoor_room_check_%d_%d.json" % [
		OS.get_process_id(), Time.get_ticks_usec(),
	]
	var editor := EDITOR_SCENE.instantiate()
	editor.set("save_path", test_layout_path)
	root.add_child(editor)
	for _frame in 8:
		await process_frame

	var room: Node3D = editor.call("get_room")
	if not _expect(is_instance_valid(room), "编辑器没有挂载 IndoorRoom"):
		await _finish(editor, test_layout_path)
		return
	var furniture: Array[Node3D] = room.call("get_furniture")
	if not _check_catalog(editor, room, furniture):
		await _finish(editor, test_layout_path)
		return
	var room_bounds: Rect2 = room.call("get_room_bounds")
	_expect(room_bounds == Rect2(-2.9, -2.4, 5.8, 4.8), "房间边界不匹配")
	_expect(room.get_node_or_null("Architecture/Floor/Collision") is CollisionShape3D, "房间地板缺少碰撞代理")
	_expect(room.get_node_or_null("Furniture/FloorLamp/LampLight") is OmniLight3D, "落地灯缺少跟随家具的光源")
	_check_cameras(editor, room, room_bounds)
	_check_wall_inner_face(room, "NorthWall", Vector3.BACK, room_bounds.position.y)
	_check_wall_inner_face(room, "SouthWall", Vector3.FORWARD, room_bounds.end.y)
	_check_wall_inner_face(room, "EastWall", Vector3.LEFT, room_bounds.end.x)
	_check_wall_inner_face(room, "WestWall", Vector3.RIGHT, room_bounds.position.x)
	_check_north_window(room)

	_expect(editor.call("restore_default_layout"), "卧室默认落点碰撞或越界")
	_check_desk_accessory(editor, room)
	await _check_reading(editor, room)
	await _check_doors(editor, room)
	_expect(editor.call("restore_default_layout"), "无法恢复卧室布置")
	var sofa := room.get_node("Furniture/Sofa") as Node3D
	var table := room.get_node("Furniture/CoffeeTable") as Node3D
	_expect(editor.call("try_place", "Sofa", Vector2(-0.5, 0.18), 15.0), "有效家具布局被拒绝")
	_expect(not editor.call("try_place", "CoffeeTable", Vector2(-0.5, 0.18), 0.0), "重叠家具没有被拒绝")
	_expect(table.position != Vector3(-0.5, 0.0, 0.18), "被拒绝的家具位置发生改变")
	_expect(editor.call("try_place", "Sofa", Vector2(-3.2, -2.0), 0.0) == false, "越界家具没有被拒绝")
	_expect(editor.call("save_layout"), "布局保存失败")
	_expect(editor.call("restore_default_layout"), "默认布局恢复失败")
	_expect(editor.call("load_layout"), "布局重新加载失败")
	_expect(absf(sofa.position.x - (-0.5)) < 0.001, "布局重载没有恢复保存的位置")
	_expect(absf(sofa.rotation_degrees.y - 15.0) < 0.001, "布局重载没有恢复保存的角度")
	_check_layout_backup(editor, sofa, test_layout_path)
	_expect(editor.call("restore_default_layout"), "备份检查后无法恢复卧室布置")
	await _check_furniture_editing(editor, room)
	await _check_catalog_placement(editor, room, test_layout_path)
	_expect(room.call("set_lighting_preset", "dusk", false), "黄昏灯光预设失败")
	_expect(room.call("get_lighting_preset") == "dusk", "黄昏灯光状态没有生效")
	var renderer: String = room.call("get_renderer_name")
	_expect(not renderer.is_empty(), "没有报告当前渲染器")
	_expect(not str(room.call("get_gi_summary")).is_empty(), "没有报告 GI 状态")
	_check_environment(room, renderer)
	print("INDOOR_ROOM_RENDERER=", renderer)
	if renderer == "forward_plus":
		var expected_furniture_gi_mode := (
			GeometryInstance3D.GI_MODE_DYNAMIC
			if bool(room.call("is_gi_available"))
			else GeometryInstance3D.GI_MODE_DISABLED
		)
		var furniture_gi_mode_matches := true
		for item in furniture:
			for child in item.find_children("*", "GeometryInstance3D", true, false):
				var geometry := child as GeometryInstance3D
				furniture_gi_mode_matches = furniture_gi_mode_matches and geometry.gi_mode == expected_furniture_gi_mode
		_expect(furniture_gi_mode_matches, "Forward+ 下家具 GI 模式与当前 GI 方案不匹配")

	await _check_walk_mode(editor, room)
	await _finish(editor, test_layout_path)


func _check_environment(room: Node3D, renderer: String) -> void:
	var world_environment := room.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if not _expect(world_environment != null and world_environment.environment != null,
		"室内缺少环境资源"):
		return
	var environment := world_environment.environment
	var material := environment.sky.sky_material as PanoramaSkyMaterial if environment.sky != null else null
	_expect(material != null and material.panorama != null and material.panorama.get_width() > 0,
		"室内天空缺少可加载的 HDR 全景")
	_expect(environment.background_mode == Environment.BG_SKY
		and environment.ambient_light_source == Environment.AMBIENT_SOURCE_SKY
		and environment.ambient_light_sky_contribution > 0.0
		and environment.reflected_light_source == Environment.REFLECTION_SOURCE_SKY,
		"HDRI 未参与窗景、漫反射或镜面反射")
	var expected_sdfgi := renderer == "forward_plus" and not bool(room.call("is_gi_available"))
	_expect(environment.sdfgi_enabled == expected_sdfgi and (not expected_sdfgi or environment.sdfgi_read_sky_light),
		"SDFGI 状态与当前渲染器或天空采光配置不符")


func _check_desk_accessory(editor: Node, room: Node3D) -> void:
	var desk := room.get_node("Furniture/WritingDesk") as Node3D
	var laptop := desk.get_node_or_null("Visual/Laptop") as Node3D
	if not _expect(laptop != null and not laptop.find_children("*", "MeshInstance3D", true, false).is_empty(),
		"书桌缺少独立的开盖笔记本模型"):
		return
	var before := desk.to_local(laptop.global_position)
	_expect(editor.call("try_place", "WritingDesk", Vector2(0.70, 1.65), 90.0)
		and is_equal_approx(before.y, 0.76) and desk.to_local(laptop.global_position).is_equal_approx(before),
		"笔记本没有随书桌平移、转向或保持桌面高度")
	var action := editor.get_node("%FurnitureList/WritingDesk/Action") as Button
	action.pressed.emit()
	_expect(not desk.visible and not laptop.is_visible_in_tree(), "收回书桌后笔记本仍显示")
	_expect(editor.call("restore_default_layout") and laptop.is_visible_in_tree(), "笔记本未随桌恢复")


func _check_reading(editor: Node, room: Node3D) -> void:
	var headless := DisplayServer.get_name() == "headless"
	var walk := editor.get_node("%Walk") as Button
	var chair := room.get_node("Furniture/RattanChair") as Node3D
	var original := chair.transform
	_expect(room.call("get_lighting_preset") == "sunset" and editor.get_node("%Sunset").button_pressed,
		"晚霞预设与工坊初始选择不一致")
	walk.pressed.emit()
	var visit := room.get_node_or_null("Visit")
	var player := room.get_node_or_null("Player3D") as CharacterBody3D
	if not _expect(visit != null and visit.has_node("Reader") and player != null, "默认房间没有阅读者"):
		editor.call("_stop_walk")
		return
	var reader := visit.get_node("Reader") as Node3D
	await _aim_walk(player, Vector3(0, 0.04, 1.35), reader.position + Vector3.UP * 1.35)
	var target := _walk_target(player, headless)
	_expect(target.get("entity_id") == "window_reader", "玩家射线未命中小奈")
	_request_interaction(player, target, headless)
	if not _expect(visit.get("seated") and not player.get("input_enabled")
			and room.get_viewport().get_camera_3d() == visit.get_node_or_null("SeatView"), "一起读没有切换到坐姿"):
		editor.call("_stop_walk")
		return
	await create_timer(0.55).timeout
	var first: String = editor.get_node("%Line").text
	_push_key(KEY_E)
	var passage: String = editor.get_node("%Line").text
	_expect(first != passage and not passage.is_empty(), "坐下后 E 未翻页")
	_push_key(KEY_F)
	_expect(editor.get_node("%Line").text != passage and visit.get("seated"), "一起看窗外未响应")
	_push_key(KEY_ESCAPE)
	_expect(player.get("input_enabled") and not visit.get("seated") and chair.transform.is_equal_approx(original),
		"起身未恢复移动，或修改了家具")
	# 推进短篇时钟，无须实际等待一分钟。
	visit.call("_process", 56.0)
	_expect(room.call("get_lighting_preset") == "dusk" and room.call("is_floor_lamp_enabled"), "入夜没有自动亮灯")
	_push_key(KEY_ESCAPE)
	_expect(not room.has_node("Visit") and not room.has_node("Player3D")
		and room.call("get_lighting_preset") == "sunset" and not room.call("is_floor_lamp_enabled"),
		"退回工坊后阅读者、时段或自动灯态残留")

	(editor.get_node("%FurnitureList/RattanChair/Action") as Button).pressed.emit()
	await physics_frame
	walk.pressed.emit()
	visit = room.get_node("Visit")
	player = room.get_node("Player3D")
	reader = visit.get_node("Reader")
	await _aim_walk(player, Vector3(0, 0.04, 1.35), reader.position + Vector3.UP * 1.35)
	target = _walk_target(player, headless)
	_request_interaction(player, target, headless)
	_expect(not chair.visible and not visit.get("seated") and editor.get_node("%Caption").visible,
		"收回藤椅后不能站着听书")
	visit.call("interact", "floor_lamp", ["toggle_light"])
	visit.call("interact", "floor_lamp", ["toggle_light"])
	visit.call("_process", 56.0)
	_expect(not room.call("is_floor_lamp_enabled"), "自动入夜覆盖了手动关灯")
	_push_key(KEY_ESCAPE)
	_expect(editor.call("restore_default_layout"), "阅读检查后无法恢复房间")
	_expect(editor.call("try_place", "RattanChair", Vector2(-0.63, -1.42), 122.0), "无法测试移椅")
	await physics_frame
	await physics_frame
	walk.pressed.emit()
	visit = room.get_node("Visit")
	reader = visit.get_node("Reader")
	_expect(reader.position.distance_to(chair.position) > 0.75, "阅读者占用了移动后的藤椅")
	player = room.get_node("Player3D")
	await _aim_walk(player, Vector3(-0.64, 0.04, 0.06), chair.position + Vector3.UP * 0.58)
	target = _walk_target(player, headless)
	_expect(target.get("entity_id") == "rattan_chair", "移椅后交互射线没有命中座椅")
	_request_interaction(player, target, headless)
	_expect(visit.get("seated") and room.get_viewport().get_camera_3d().position.is_equal_approx(
		chair.position + Vector3.UP * 1.19), "移动后的藤椅没有带动坐姿视角")
	editor.call("_stop_walk")
	_expect(editor.call("restore_default_layout"), "移椅后无法恢复房间")


func _check_doors(editor: Node, room: Node3D) -> void:
	var door := room.get_node_or_null("Architecture/EntryDoor") as AnimatableBody3D
	var panel := room.get_node_or_null("Furniture/Wardrobe/Visual/FrontPanel") as Node3D
	var rear_panel := room.get_node_or_null("Furniture/Wardrobe/Visual/RearPanel") as Node3D
	var carcass := room.get_node_or_null("Furniture/Wardrobe/Visual/Carcass") as Node3D
	if not _expect(door != null and panel != null and rear_panel != null and carcass != null
		and room.has_node("Architecture/EntryLanding/Floor/Collision"), "缺少可动门扇、双轨柜门、柜体或门廊地板"):
		return
	# The asset bounds are centred in depth: 560 mm for the carcass and 32 mm per panel.
	var half_panel_depth := 0.016
	_expect(rear_panel.position.z - half_panel_depth > carcass.position.z + 0.28
		and panel.position.z - rear_panel.position.z > half_panel_depth * 2.0,
		"衣柜滑门的两条轨道与柜体面框有交叠")
	var panel_home := panel.position
	var walk := editor.get_node("%Walk") as Button
	walk.pressed.emit()
	var player := room.get_node_or_null("Player3D") as CharacterBody3D
	if not _expect(player != null, "卧室默认布置无法进入步行"):
		return
	var headless := DisplayServer.get_name() == "headless"
	var start := Vector3(1.54, 0.04, 1.60)
	await _aim_walk(player, start, Vector3(3.3, 1.34, 1.60))
	var across := Vector3(1.89, 0, 0)
	_expect(player.test_move(player.global_transform, across), "关闭房门没有阻挡穿过门洞")
	var target := _walk_target(player, headless)
	_expect(target.get("entity_id") == "entry_door", "房门未进入正常步行交互射线")
	_request_interaction(player, target, headless)
	await create_timer(0.83).timeout
	_expect(is_equal_approx(door.rotation.y, PI * 0.5), "空旷房门未完整打开")
	_expect(not player.test_move(player.global_transform, across), "房门打开后仍挡住通道")
	_expect(_floor_collider(room, Vector3(3.45, 0, 1.60)) == room.get_node("Architecture/EntryLanding/Floor"),
		"打开的门外没有可行走地板")

	var door_shape := door.get_node("Collision") as CollisionShape3D
	await _aim_walk(player, Vector3(2.25, 0.04, 1.60), door_shape.global_position)
	target = _walk_target(player, headless)
	_expect(target.get("entity_id") == "entry_door", "打开的房门无法再次瞄准")
	_request_interaction(player, target, headless)
	await create_timer(0.83).timeout
	_expect(door.rotation.y > 0.0 and door.rotation.y < PI * 0.5
		and str(door.call("action_hint")).contains("挡住"), "关闭房门时没有避让人物")
	await _aim_walk(player, start, door_shape.global_position)
	target = _walk_target(player, headless)
	_expect(target.get("entity_id") == "entry_door", "让开后无法瞄准受阻的房门")
	_request_interaction(player, target, headless)
	await create_timer(0.83).timeout
	_expect(is_zero_approx(door.rotation.y) and player.test_move(player.global_transform, across),
		"房门重试未恢复关闭和碰撞")

	await _aim_walk(player, Vector3(1.10, 0.04, -0.34), Vector3(2.54, 1.34, -0.34))
	target = _walk_target(player, headless)
	_expect(target.get("entity_id") == "wardrobe", "衣柜未进入正常步行交互射线")
	_request_interaction(player, target, headless)
	await create_timer(0.57).timeout
	var panel_moved := absf(panel.position.x - panel_home.x) > 0.65
	_expect(panel_moved and absf(panel.position.x) + 0.352 <= 0.70 and is_equal_approx(panel.position.z, panel_home.z),
		"衣柜滑门未正确露出内格或超出家具占地")
	_request_interaction(player, target, headless)
	await create_timer(0.57).timeout
	_expect(panel.position.is_equal_approx(panel_home), "再次操作未关上柜门")
	_push_key(KEY_ESCAPE)
	_expect(is_zero_approx(door.rotation.y) and panel.position.is_equal_approx(panel_home), "退出步行未复位门扇")

	walk.pressed.emit()
	player = room.get_node_or_null("Player3D") as CharacterBody3D
	if not _expect(player != null, "无法准备房门受阻测试"):
		return
	await _aim_walk(player, Vector3(2.25, 0.04, 1.60), Vector3(3.3, 1.34, 1.60))
	target = _walk_target(player, headless)
	_request_interaction(player, target, headless)
	await create_timer(0.83).timeout
	_expect(door.rotation.y > 0.0 and door.rotation.y < PI * 0.49
		and str(door.call("action_hint")).contains("挡住"), "人物站在开门范围内，门扇没有在碰撞前停止")
	_push_key(KEY_ESCAPE)

	_expect(editor.call("try_place", "FloorLamp", Vector2(2.46, 1.52), 0.0), "无法准备挡门家具")
	await physics_frame
	await physics_frame
	walk.pressed.emit()
	player = room.get_node_or_null("Player3D") as CharacterBody3D
	if not _expect(player != null, "挡门家具意外阻止了玩家进入房间"):
		return
	await _aim_walk(player, Vector3(1.34, 0.04, 1.16), Vector3(3.30, 1.34, 1.16))
	target = _walk_target(player, headless)
	_request_interaction(player, target, headless)
	await create_timer(0.83).timeout
	_expect(door.rotation.y > 0.0 and door.rotation.y < PI * 0.49
		and str(door.call("action_hint")).contains("挡住"), "门扇穿过了挡在开门范围内的家具")
	_push_key(KEY_ESCAPE)


func _aim_walk(player: CharacterBody3D, location: Vector3, at: Vector3) -> void:
	player.global_position = location
	player.velocity = Vector3.ZERO
	var rig := player.get_node("CameraRig") as Node3D
	for frame in 3:
		await physics_frame
	await process_frame
	await process_frame
	rig.look_at(Vector3(at.x, rig.global_position.y, at.z))
	var camera := player.get_viewport().get_camera_3d()
	camera.look_at(at)
	for frame in 5:
		await physics_frame


func _walk_target(player: CharacterBody3D, headless: bool) -> Dictionary:
	return player.call("_scan_interact_target" if headless else "get_interact_target")


func _check_walk_mode(editor: Node, room: Node3D) -> void:
	var walk := editor.get_node_or_null("%Walk") as Button
	var plan := room.get_node("Cameras/Plan") as Camera3D
	var lamp := room.get_node("Furniture/FloorLamp/LampLight") as OmniLight3D
	if not _expect(walk != null, "缺少步行模式入口"):
		return
	for item in room.call("get_furniture"):
		var perceivable := item.get_node_or_null("Collision/Perceivable3D") as Perceivable3D
		_expect(perceivable != null and perceivable.display_name == str(item.get_meta("label")),
			"家具缺少与碰撞体关联的感知名称")

	var environment := (room.get_node("WorldEnvironment") as WorldEnvironment).environment
	var sky := environment.sky
	var dusk_sky_energy := environment.background_energy_multiplier
	room.call("set_lighting_preset", "day", false)
	var day_sky_energy := environment.background_energy_multiplier
	_expect(dusk_sky_energy > 0.0 and day_sky_energy > dusk_sky_energy and environment.sky == sky,
		"日间与黄昏应使用同一全景，且日间应更亮")
	_expect(is_zero_approx(lamp.light_energy), "日间预设未关闭落地灯")
	_expect(room.call("toggle_floor_lamp", false) and lamp.light_energy > 0.0, "日间无法手动开灯")
	room.call("set_lighting_preset", "dusk", true)
	_expect(not room.call("toggle_floor_lamp", false), "黄昏过渡中无法手动关灯")
	await create_timer(0.85).timeout
	var window := room.get_node("WindowLight") as DirectionalLight3D
	_expect(is_zero_approx(lamp.light_energy) and is_equal_approx(window.light_energy, 0.16),
		"手动关灯中断黄昏过渡，或被预设重新点亮")
	_expect(is_equal_approx(environment.background_energy_multiplier, dusk_sky_energy) and environment.sky == sky,
		"黄昏动画没有完成天空亮度过渡")

	var blocked_spawn := Vector2(0.0, 1.35)
	if not _expect(editor.call("try_place", "FloorLamp", blocked_spawn, 0.0), "无法布置出生点障碍"):
		return
	await physics_frame
	await physics_frame
	walk.pressed.emit()
	var player := room.get_node_or_null("Player3D") as CharacterBody3D
	if not _expect(player != null, "默认位置被占用时无法进入房间"):
		return
	_expect(Vector2(player.position.x, player.position.z).distance_to(blocked_spawn) > 0.50,
		"玩家与占用出生点的家具相交")
	_expect(not plan.current and editor.get_node("%WalkOverlay").visible, "步行视角或提示未激活")
	_push_key(KEY_ESCAPE)
	_expect(room.get_node_or_null("Player3D") == null and plan.current, "Esc 未返回俯视布局")
	_expect(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED, "退出步行后鼠标仍被捕获")

	if not _expect(editor.call("try_place", "FloorLamp", Vector2(0.0, 0.42), 0.0), "无法放置瞄准测试灯具"):
		return
	var fixture := lamp.get_parent() as Node3D
	var saved_pose := fixture.transform
	await physics_frame
	await physics_frame
	(editor.get_node("%Hero") as Button).pressed.emit()
	walk.pressed.emit()
	player = room.get_node_or_null("Player3D") as CharacterBody3D
	if not _expect(player != null, "无法再次进入房间"):
		return
	var rig := player.get_node("CameraRig") as Node3D
	var lamp_center := fixture.global_position
	rig.look_at(Vector3(lamp_center.x, rig.global_position.y, lamp_center.z))
	await physics_frame
	await physics_frame
	var headless := DisplayServer.get_name() == "headless"
	if not headless:
		await _check_walking_collision(player, fixture.get_node("Collision"))
		# A glancing collision can slide the player sideways. Aim from the final pose.
		var camera := player.get_viewport().get_camera_3d()
		var lamp_shape := fixture.get_node("Collision/Shape") as CollisionShape3D
		camera.look_at(lamp_shape.global_position)
		await physics_frame
		await physics_frame
	var target: Dictionary = player.call("_scan_interact_target") if headless else player.call("get_interact_target")
	_expect(target.get("entity_id", "") == "floor_lamp", "玩家射线未识别移动后的落地灯")
	_request_interaction(player, target, headless)
	_expect(room.call("is_floor_lamp_enabled"), "落地灯交互未开灯")
	await create_timer(0.85).timeout
	_expect(lamp.light_energy > 0.0, "落地灯状态开启后没有实际出光")
	_request_interaction(player, target, headless)
	_expect(not room.call("is_floor_lamp_enabled"), "再次操作落地灯未关灯")
	_push_key(KEY_ESCAPE)
	_expect((room.get_node("Cameras/Hero") as Camera3D).current, "Esc 未返回原电影视角")
	_expect(lamp.get_parent().transform.is_equal_approx(saved_pose), "步行过程中改变了家具布局")


func _check_walking_collision(player: CharacterBody3D, obstacle: Node) -> void:
	var start := player.position
	var event := InputEventKey.new()
	event.physical_keycode = KEY_W
	event.pressed = true
	Input.parse_input_event(event)
	var touched_obstacle := false
	for _frame in 40:
		await physics_frame
		for index in player.get_slide_collision_count():
			if player.get_slide_collision(index).get_collider() == obstacle:
				touched_obstacle = true
	event = InputEventKey.new()
	event.physical_keycode = KEY_W
	Input.parse_input_event(event)
	_expect(player.position.distance_to(start) > 0.2, "W 键未让玩家移动")
	_expect(touched_obstacle, "步行时没有碰到落地灯的碰撞代理")


func _request_interaction(player: Node, target: Dictionary, headless: bool) -> void:
	# A headless display has no mouse capture. The windowed run exercises the E key path.
	if headless:
		player.emit_signal("interact_requested", target)
	else:
		_push_key(KEY_E)


func _push_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event)
	event = InputEventKey.new()
	event.physical_keycode = key
	root.push_input(event)


func _check_cameras(editor: Node, room: Node3D, room_bounds: Rect2) -> void:
	var plan := room.get_node_or_null("Cameras/Plan") as Camera3D
	var hero := room.get_node_or_null("Cameras/Hero") as Camera3D
	var plan_button := editor.get_node_or_null("%Plan") as Button
	var hero_button := editor.get_node_or_null("%Hero") as Button
	if not _expect(plan != null and hero != null and plan_button != null and hero_button != null, "房间编辑器缺少相机或相机切换按钮"):
		return

	var hero_center := room.to_local(hero.global_position)
	_expect(room_bounds.has_point(Vector2(hero_center.x, hero_center.z)), "电影相机已移出房间边界")
	for part_name in ["Ceiling", "CeilingBeam"]:
		var roof_part := room.get_node_or_null("Architecture/" + part_name) as MeshInstance3D
		_expect(roof_part != null and (roof_part.layers & plan.cull_mask) == 0,
			"俯视相机没有排除 %s" % part_name)
	_expect(plan.current, "房间编辑器没有默认进入俯视模式")
	hero_button.pressed.emit()
	_expect(hero.current, "电影视角按钮没有切换相机")
	plan_button.pressed.emit()
	_expect(plan.current, "俯视编辑按钮没有切回相机")


func _check_wall_inner_face(room: Node3D, wall: String, inward: Vector3, expected: float) -> void:
	var collision := room.get_node_or_null("Architecture/%s/Collision" % wall) as CollisionShape3D
	if not _expect(collision != null and not collision.disabled and collision.shape is BoxShape3D,
		"%s 缺少生效的墙体碰撞" % wall):
		return
	var box := collision.shape as BoxShape3D
	var inner_face := room.to_local(collision.to_global(box.size * inward * 0.5))
	_expect(is_equal_approx(inner_face.dot(inward.abs()), expected),
		"%s 的碰撞内沿与布局边界不一致" % wall)


func _check_north_window(room: Node3D) -> void:
	var north_wall := room.get_node_or_null("Architecture/NorthWall") as StaticBody3D
	var glass := room.get_node_or_null("Architecture/Window/Glass") as MeshInstance3D
	if not _expect(north_wall != null and glass != null, "房间缺少北墙或窗玻璃"):
		return

	for part_name in ["Left", "Right", "Below", "Above"]:
		var part := north_wall.get_node_or_null(part_name) as MeshInstance3D
		_expect(part != null and part.mesh != null and part.visible, "北墙缺少窗洞围板 %s" % part_name)

	for child in north_wall.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part.mesh == null or not part.is_visible_in_tree():
			continue
		var bounds := part.get_aabb()
		var front_face := Rect2(Vector2(bounds.position.x, bounds.position.y),
			Vector2(bounds.size.x, bounds.size.y))
		var pane_center := part.to_local(glass.global_position)
		_expect(not front_face.has_point(Vector2(pane_center.x, pane_center.y)),
			"北墙的 %s 遮住了窗洞中心" % part.name)

	_expect(glass.mesh is QuadMesh and glass.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"北窗缺少不投影的单层玻璃")
	var material := glass.get_active_material(0) as StandardMaterial3D if glass.mesh != null else null
	_expect(material != null and material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
		and material.albedo_color.a < 1.0 and glass.gi_mode == GeometryInstance3D.GI_MODE_DISABLED,
		"北窗玻璃不透光，或参与静态 GI 烘焙")
	_expect(not room.has_node("Architecture/Window/OutsideView"), "旧窗景挡住了 HDRI 天空")
	var collision := north_wall.get_node_or_null("Collision") as CollisionShape3D
	if not _expect(collision != null and not collision.disabled and collision.shape is BoxShape3D
		and north_wall.collision_layer != 0, "北墙缺少生效的碰撞体"):
		return
	var shape := collision.shape as BoxShape3D
	var collision_bounds := AABB(-shape.size * 0.5, shape.size)
	_expect(collision_bounds.has_point(collision.to_local(glass.global_position)), "关闭的北窗没有阻隔移动")


func _check_furniture_editing(editor: Node, room: Node3D) -> void:
	var lamp := room.get_node("Furniture/FloorLamp") as Node3D
	var lamp_light := lamp.get_node("LampLight") as OmniLight3D
	var collision := lamp.get_node("Collision/Shape") as CollisionShape3D
	var action := editor.get_node("%FurnitureList/FloorLamp/Action") as Button
	var snap := editor.get_node("%Snap") as Button
	var scroll := editor.get_node("%FurnitureScroll") as ScrollContainer
	await process_frame
	await process_frame
	scroll.ensure_control_visible(action)
	await process_frame
	await process_frame
	var origin := lamp.transform
	room.call("set_lighting_preset", "dusk", false)
	_expect(action.text == "收回" and snap.button_pressed, "默认家具操作或吸附状态不正确")
	_click_control(action)
	_expect(action.text == "取出" and not lamp.visible and collision.disabled and not lamp_light.is_visible_in_tree(),
		"收回后仍显示家具、灯光或碰撞")
	_expect(editor.call("_has_unsaved_changes"), "收回家具未计入布局改动")
	await physics_frame
	await physics_frame
	_expect(_floor_collider(room, origin.origin) != collision.get_parent(), "射线仍命中收回的落地灯")

	_click_control(action)
	var overlap := (room.get_node("Furniture/SingleBed") as Node3D).position
	_click_floor(editor, room, Vector2(overlap.x, overlap.z))
	_expect(action.text == "取消" and not lamp.visible and lamp.transform.is_equal_approx(origin), "重叠位置被提交")
	_click_floor(editor, room, Vector2(2.8, 1.0))
	_expect(action.text == "取消" and not lamp.visible, "吸附后仍越界的家具被放置")
	_push_key(KEY_ESCAPE)
	_expect(action.text == "取出" and not lamp.visible and lamp.transform.is_equal_approx(origin), "Esc 未取消放置")

	var raw_point := Vector2(0.137, 0.437)
	_click_control(action)
	_click_floor(editor, room, raw_point)
	_expect(action.text == "收回" and lamp.visible and not collision.disabled and lamp_light.is_visible_in_tree(),
		"放置后未恢复家具、灯光和碰撞")
	_expect(Vector2(lamp.position.x, lamp.position.z).is_equal_approx(Vector2(0.1, 0.4)), "落地灯未吸附到 10 cm 格点")
	await physics_frame
	await physics_frame
	_expect(_floor_collider(room, lamp.position) == collision.get_parent(), "放置后射线未命中落地灯")

	_click_control(action)
	_click_control(snap)
	_click_control(action)
	_click_floor(editor, room, raw_point)
	_expect(Vector2(lamp.position.x, lamp.position.z).distance_to(raw_point) < 0.001, "关闭吸附后落点仍被取整")
	_click_control(snap)

	_click_control(action)
	_expect(editor.call("save_layout") and editor.call("restore_default_layout") and lamp.visible,
		"混合状态无法保存或恢复默认布局")
	_expect(editor.call("load_layout") and action.text == "取出" and not lamp.visible and collision.disabled,
		"v4 重载未保留待放状态")
	_click_control(action)
	_expect(editor.call("save_layout") and action.text == "取出" and not lamp.visible,
		"保存时提交了未确认的预览")


func _check_catalog(editor: Node, room: Node3D, furniture: Array[Node3D]) -> bool:
	var expected := CATALOG
	var members_match := furniture.size() == expected.size()
	for id: String in expected:
		members_match = members_match and room.has_node("Furniture/" + id)
	if not _expect(members_match, "家具清单缺少原版或新增条目"):
		return false
	for id: String in expected:
		var item := room.get_node("Furniture/" + id) as Node3D
		var shape := item.get_node("Collision/Shape") as CollisionShape3D
		var action := editor.get_node_or_null("%%FurnitureList/%s/Action" % id) as Button
		var starts_placed := id in STOCK_PLACED
		_expect(action != null and action.text == ("收回" if starts_placed else "取出"),
			"%s 未在清单显示正确的动作" % id)
		_expect(item.visible == starts_placed and shape.disabled == not starts_placed,
			"%s 默认放置状态与碰撞不符" % id)
	return true


func _check_catalog_placement(editor: Node, room: Node3D, path: String) -> void:
	_expect(editor.call("restore_default_layout"), "无法准备新增家具布置测试")
	var planter := room.get_node("Furniture/CeramicPlanter") as Node3D
	var shape := planter.get_node("Collision/Shape") as CollisionShape3D
	var action := editor.get_node("%FurnitureList/CeramicPlanter/Action") as Button
	var scroll := editor.get_node("%FurnitureScroll") as ScrollContainer
	# Let the restored layout status resize the sidebar before scrolling to the last row.
	await process_frame
	await process_frame
	scroll.scroll_vertical = ceili(scroll.get_v_scroll_bar().max_value)
	await process_frame
	await process_frame
	var rotate := editor.get_node("%Rotation").get_child(1) as Button
	var save := editor.get_node("%Save") as Button
	_expect(scroll.scroll_vertical > 0 and scroll.get_global_rect().has_point(action.get_global_rect().get_center()),
		"清单无法滚动至最后一件家具")
	_expect(root.get_visible_rect().encloses(rotate.get_global_rect())
		and root.get_visible_rect().encloses(save.get_global_rect()), "滚动清单后无法使用旋转或保存")
	var stock_pose := planter.transform
	_click_control(action)
	_expect(action.text == "取出" and not planter.visible and shape.disabled, "默认绿植无法收起")
	_click_control(action)
	_expect(action.text == "取消" and not planter.visible and shape.disabled,
		"取出新增家具时没有保持预览与布局分离")
	_click_control(rotate)
	_click_floor(editor, room, Vector2(-1.63, 1.36))
	var placed_pose := planter.transform
	_expect(planter.visible and not shape.disabled and action.text == "收回"
		and planter.position.is_equal_approx(Vector3(-1.6, 0.0, 1.4))
		and is_equal_approx(planter.rotation_degrees.y, 15.0), "新增家具未按吸附位置和预览角度放置")
	await physics_frame
	await physics_frame
	_expect(_floor_collider(room, planter.position) == shape.get_parent(), "放置后射线未命中新增家具")
	_expect(editor.call("save_layout"), "新增家具布局无法保存")
	var payload: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not _expect(payload is Dictionary and payload.get("version") == 4
		and payload.get("furniture", {}).size() == CATALOG.size(),
		"v4 存档未包含全部家具 ID"):
		return
	_expect(editor.call("restore_default_layout") and planter.visible and not shape.disabled
		and planter.transform.is_equal_approx(stock_pose), "恢复默认未恢复绿植落点")
	_expect(editor.call("load_layout") and planter.visible and planter.transform.is_equal_approx(placed_pose),
		"v4 重载丢失新增家具的位置、角度或放置状态")
	_check_legacy_layouts(editor, room, path, payload.furniture)


func _check_legacy_layouts(editor: Node, room: Node3D, path: String, current_entries: Dictionary) -> void:
	var sofa := room.get_node("Furniture/Sofa") as Node3D
	var lamp := room.get_node("Furniture/FloorLamp") as Node3D
	var planter := room.get_node("Furniture/CeramicPlanter") as Node3D
	var wardrobe := room.get_node("Furniture/Wardrobe") as Node3D
	var desk := room.get_node("Furniture/WritingDesk") as Node3D
	var entries := {}
	for id: String in ORIGINAL_FURNITURE:
		entries[id] = current_entries[id].duplicate()
		entries[id].erase("placed")
	entries.Sofa.x = -0.6
	entries.Sofa.z = -1.77
	entries.Sofa.yaw_degrees = 8.0
	entries.FloorLamp.x = -2.62
	entries.FloorLamp.z = 1.15
	var legacy_path := path + ".legacy"
	editor.set("save_path", legacy_path)
	if _expect(_write_layout_fixture(legacy_path, 1, entries), "无法写入 v1 测试布局"):
		_expect(editor.call("load_layout") and lamp.visible and not planter.visible
			and not wardrobe.visible and not desk.visible
			and sofa.position.is_equal_approx(Vector3(-0.6, 0.0, -1.77))
			and is_equal_approx(sofa.rotation_degrees.y, 8.0), "v1 迁移未恢复原布局和默认收回")
	for id: String in ORIGINAL_FURNITURE:
		entries[id].placed = id != "FloorLamp"
	if _expect(_write_layout_fixture(legacy_path, 2, entries), "无法写入 v2 测试布局"):
		_expect(editor.call("load_layout") and not lamp.visible and not planter.visible,
			"v2 迁移未保留家具收回状态")

	var v3 := current_entries.duplicate(true)
	v3.erase("Wardrobe")
	# Old layouts may put a furniture piece directly inside the door's swing.
	v3.FloorLamp = {"x": 2.48, "z": 1.52, "yaw_degrees": 0.0, "placed": true}
	if _expect(_write_layout_fixture(legacy_path, 3, v3), "无法写入 v3 测试布局"):
		_expect(editor.call("load_layout") and not wardrobe.visible and desk.visible and planter.visible
			and lamp.position.is_equal_approx(Vector3(2.48, 0.0, 1.52)),
			"v3 迁移未保留门前摆放，或误放出新衣柜")
	var invalid := current_entries.duplicate()
	invalid.erase("CeramicPlanter")
	if _expect(_write_layout_fixture(legacy_path, 4, invalid), "无法写入缺件测试布局"):
		_expect(not editor.call("load_layout") and not wardrobe.visible and planter.visible,
			"缺少家具 ID 的 v4 文件被读取或覆盖了当前布局")
	invalid["UnknownItem"] = current_entries.CeramicPlanter
	var backup_path := legacy_path + LAYOUT_BACKUP_SUFFIX
	if _expect(_write_layout_fixture(legacy_path, 4, invalid)
		and _write_layout_fixture(backup_path, 3, v3), "无法准备旧备份迁移测试"):
		_expect(editor.call("restore_default_layout") and wardrobe.visible and editor.call("load_layout")
			and not wardrobe.visible and planter.visible, "未知 ID 未触发 v3 备份回退")
		var backup := FileAccess.get_file_as_string(backup_path)
		_expect(editor.call("save_layout") and FileAccess.get_file_as_string(backup_path) == backup,
			"保存时损坏的主档覆盖了有效旧备份")
	editor.set("save_path", path)
	_expect(editor.call("restore_default_layout"), "测试旧布局后无法恢复默认布置")


func _write_layout_fixture(path: String, version: int, entries: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var stored := file.store_string(JSON.stringify({"version": version, "furniture": entries}))
	file.close()
	return stored


func _click_control(control: Control) -> void:
	_click_at(control.get_global_transform_with_canvas() * (control.size * 0.5))


func _click_floor(editor: Node, room: Node3D, point: Vector2) -> void:
	var camera := room.get_node("Cameras/Plan") as Camera3D
	var view := editor.get_node("%RoomView") as Control
	var pixel := camera.unproject_position(room.to_global(Vector3(point.x, 0.0, point.y)))
	var ui_point := pixel * view.size / camera.get_viewport().get_visible_rect().size
	_click_at(view.get_global_transform_with_canvas() * ui_point)


func _click_at(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = pressed
		root.push_input(event, true)


func _floor_collider(room: Node3D, point: Vector3) -> Object:
	var from := room.to_global(point + Vector3.UP * 2.0)
	var to := room.to_global(point + Vector3.DOWN * 0.05)
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1)
	return room.get_world_3d().direct_space_state.intersect_ray(ray).get("collider")


func _check_layout_backup(editor: Node, item: Node3D, test_layout_path: String) -> void:
	var saved_placement := item.transform
	if not _expect(editor.call("restore_default_layout") and editor.call("save_layout"),
		"无法执行布局备份所需的第二次保存"):
		return
	var backup_path := test_layout_path + LAYOUT_BACKUP_SUFFIX
	if not _expect(FileAccess.file_exists(backup_path)
		and DirAccess.remove_absolute(ProjectSettings.globalize_path(test_layout_path)) == OK,
		"无法建立只剩备份的布局"):
		return
	_expect(editor.call("load_layout") and item.transform.is_equal_approx(saved_placement),
		"主布局缺失时未从备份恢复已保存的摆放")

	if not _expect(editor.call("restore_default_layout"), "无法准备主布局损坏检查"):
		return
	var file := FileAccess.open(test_layout_path, FileAccess.WRITE)
	if not _expect(file != null, "无法创建损坏的主布局"):
		return
	var stored := file.store_string("{")
	file.close()
	if not _expect(stored, "无法写入损坏的主布局内容"):
		return
	_expect(editor.call("load_layout") and item.transform.is_equal_approx(saved_placement),
		"主布局损坏时未从备份恢复已保存的摆放")


func _finish(editor: Node, test_layout_path: String) -> void:
	var legacy := test_layout_path + ".legacy"
	for path in [test_layout_path, test_layout_path + LAYOUT_BACKUP_SUFFIX, legacy, legacy + LAYOUT_BACKUP_SUFFIX]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	editor.queue_free()
	await process_frame
	if _failures.is_empty():
		print("INDOOR_ROOM_CHECK passed=", _checks)
		quit(0)
		return
	for failure in _failures:
		printerr("INDOOR_ROOM_CHECK failure=", failure)
	quit(1)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition
