extends Node3D

## 一次步行里的短篇。编辑时不注册人物碰撞，不向正式聊天和生活存档写入。
signal spoken(line: String)
signal seat_changed(active: bool)

const Reader := preload("res://scenes/IndoorRoom/WindowReader.gd")
const Player := preload("res://scenes/Exploration/Player/Player3D.gd")
const WINDOW := Vector3(0.12, 1.62, -2.48)
const SUNSET_HOLD := 35.0
const FADE_SECONDS := 28.0
const PASSAGES := [
	"「回家的那班车，沿着河开了很久。」",
	"「每过一座桥，水里就多亮起几扇窗。」",
	"「最后一座桥上，我看见有人在向我挥手。」",
	"我喜欢这里。她还没到家，就有人在等她了。",
]

var reader: Reader
var seated := false
var _room: IndoorRoom
var _player: Player
var _chair: Node3D
var _seat_camera: Camera3D
var _entry_preset: String
var _lamp_touched := false
var _elapsed := 0.0
var _routine := 0.0
var _next_page := 5.5
var _attention := 0.0
var _talk_time := 0.0
var _greeted := false
var _page := -1
var _reading := false
var _page_delay := 0.0
var _entry_yaw := 0.0
var _watching := false
var _pan: Tween


func begin(room: IndoorRoom, player: Player) -> void:
	_room = room
	_player = player
	_entry_preset = room.get_lighting_preset()
	_chair = room.get_node("Furniture/RattanChair")
	var spot := _find_spot()
	if spot == Vector3.INF:
		return
	reader = Reader.new()
	reader.name = "Reader"
	reader.position = spot
	add_child(reader)
	var toward := _chair.position - spot if _chair.visible else Vector3(0.4, 0, 1)
	var yaw := atan2(toward.x, toward.z) if toward.length() < 1.8 else 0.58
	reader.setup(yaw * 0.72, DisplayServer.get_name() != "headless")


func _find_spot() -> Vector3:
	# 先试座椅旁的两个位置，再试窗边空地；摆满时不挪动或穿过家具。
	var candidates: Array[Vector3] = []
	if _chair.visible:
		for offset in [Vector3(1.05, 0, 0.27), Vector3(-1.05, 0, 0.27),
				Vector3(0.88, 0, -0.1), Vector3(-0.88, 0, -0.1)]:
			candidates.append(_chair.transform * offset)
	for z in [-1.38, -0.85, -0.32, 0.24]:
		for x in [-0.66, 0.65, -1.24, 1.24, 0.0, -1.86]:
			candidates.append(Vector3(x, 0, z))
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.39
	shape.height = 1.70
	query.shape = shape
	query.collision_mask = 1
	for point in candidates:
		if not _room.get_room_bounds().grow(-0.42).has_point(Vector2(point.x, point.z)):
			continue
		if point.x > 1.26 and point.z > 0.63:
			continue
		if point.distance_to(_player.position) < 1.1:
			continue
		query.transform = global_transform * Transform3D(Basis.IDENTITY, point + Vector3.UP * 0.90)
		if space.intersect_shape(query, 1).is_empty():
			return point
	return Vector3.INF


func _process(delta: float) -> void:
	var before := _elapsed
	_elapsed += delta
	if _entry_preset == "sunset":
		if before < SUNSET_HOLD and _elapsed >= SUNSET_HOLD:
			_room.set_lighting_preset("dusk", true, FADE_SECONDS, true)
		var lights_on := SUNSET_HOLD + FADE_SECONDS * 0.68
		if before < lights_on and _elapsed >= lights_on and not _lamp_touched:
			if _room.get_node("Furniture/FloorLamp").visible and not _room.is_floor_lamp_enabled():
				_room.toggle_floor_lamp()
				if reader and _talk_time <= 0.0:
					_say("楼下那排灯也亮了。", 2.9)
	if not reader:
		return
	_talk_time -= delta
	_page_delay -= delta
	_attention -= delta
	var eye := _seat_camera.position if seated else _player.position + Vector3.UP * 1.3
	var near := reader.position.distance_to(Vector3(eye.x, 0, eye.z)) < 1.62
	if not _greeted and not seated and near and _elapsed > 0.7 and _can_see(eye, reader):
		_greeted = true
		_say("你回来啦。这一段，我想读给你听。" if _can_share_chair() else "回来啦。要听听我在读什么吗？")
	if not _reading and _attention <= 0:
		_routine = fmod(_routine + delta, 23.0)
		_next_page -= delta
		if _next_page <= 0.0:
			reader.turn_page()
			_next_page = 11.5
	var look_out := _watching or (not _reading and _routine > 9.0 and _routine < 14.0)
	var watch := _attention > 0.0
	reader.animate(delta, WINDOW if look_out and not watch else eye, watch, look_out)


func _can_see(from: Vector3, target: Node3D) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(to_global(from),
		target.global_position + Vector3.UP * 1.22, 1, [_player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit.collider == target


func _can_share_chair() -> bool:
	return reader != null and _chair.visible and reader.position.distance_to(_chair.position) < 1.7 \
		and _can_see(_chair.position + Vector3.UP * 1.18, reader)


func _can_join_seated() -> bool:
	return _can_share_chair() and _player.position.distance_to(_chair.position) < 2.85 \
		and _can_see(_player.position + Vector3.UP * 1.3, _chair)


func action_hint(id: String, actions: Array) -> String:
	match id:
		"window_reader":
			if "read_together" in actions:
				return "E 坐下一起读" if _can_join_seated() else "E 听她读一段"
		"rattan_chair":
			if "sit" in actions:
				return "E 陪小奈读书" if _can_share_chair() else "E 坐下"
	return _room.get_walk_action_hint(id, actions)


func interact(id: String, actions: Array) -> void:
	if action_hint(id, actions).is_empty():
		return
	match id:
		"window_reader":
			if _can_join_seated():
				_sit()
			else:
				_greeted = true
				_read_next()
		"rattan_chair":
			_sit()
		"floor_lamp":
			_lamp_touched = true
			_room.interact(id, actions)
			if reader:
				_say("嗯，这下看得清了。谢谢你。" if _room.is_floor_lamp_enabled() else "好呀。那就歇会儿眼睛。")
		_:
			_room.interact(id, actions)


func _say(line: String, seconds := 3.8) -> void:
	_attention = minf(2.5, seconds)
	_talk_time = seconds
	spoken.emit(line)


func _read_next() -> void:
	if _page_delay > 0.0 or not reader:
		return
	if _watching:
		_look_together(false)
	_page_delay = 1.0
	_page = (_page + 1) % PASSAGES.size()
	reader.turn_page()
	_say(PASSAGES[_page])
	if _page < PASSAGES.size() - 1:
		_attention = 0.4


func _sit() -> void:
	if seated or not _chair.visible:
		return
	_reading = _can_share_chair()
	seated = true
	_player.set_input_enabled(false)
	_seat_camera = Camera3D.new()
	_seat_camera.name = "SeatView"
	_seat_camera.near = 0.045
	_seat_camera.fov = 64
	add_child(_seat_camera)
	_seat_camera.position = _chair.position + Vector3.UP * 1.19
	var front := _chair.basis.z
	if _reading:
		var toward := (_chair.to_local(reader.global_position)).normalized()
		var yaw := atan2(toward.x, toward.z) * 0.76
		front = front.rotated(Vector3.UP, yaw)
	_entry_yaw = atan2(-front.x, -front.z)
	_seat_camera.rotation = Vector3(0.08 if _reading else -0.12, _entry_yaw, 0)
	_seat_camera.make_current()
	seat_changed.emit(true)
	if _reading:
		_greeted = true
		_page_delay = 0.45
		_say("我给你留了个位置。要从这儿接着读吗？" if _page >= 0 else "挨近一点。这本书里，也有一条回家的路。")


func handle_seat_input(event: InputEvent) -> bool:
	if not seated:
		return false
	if event is InputEventMouseMotion:
		if _pan and _pan.is_running() and event.relative.length_squared() > 1.0:
			_pan.kill()
		var turn := _seat_camera.rotation
		turn.y = clampf(turn.y - event.relative.x * _player.mouse_sensitivity, _entry_yaw - 1.95, _entry_yaw + 1.95)
		turn.x = clampf(turn.x - event.relative.y * _player.mouse_sensitivity, -1.0, 0.82)
		_seat_camera.rotation = turn
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F or event.physical_keycode == KEY_F:
			if _reading:
				_look_together(not _watching)
			return true
		if event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE:
			_stand()
			return true
		if event.keycode == KEY_E or event.physical_keycode == KEY_E:
			if _reading:
				_read_next()
			else:
				_stand()
			return true
	return false


func seat_hint() -> String:
	if not _reading:
		return "鼠标观察    ·    Esc 起身"
	var focus := "回到书页" if _watching else "一起看窗外"
	return "E 翻页    ·    F %s    ·    鼠标观察    ·    Esc 起身" % focus


func _look_together(active: bool) -> void:
	_watching = active
	if _pan:
		_pan.kill()
	var target := Vector3(0.08, _entry_yaw, 0)
	if active:
		var offset := WINDOW - _seat_camera.position
		var yaw := angle_difference(_entry_yaw, atan2(-offset.x, -offset.z))
		target.y += clampf(yaw * 0.45, -1.95, 1.95)
		target.x = 0.15
		if _entry_preset == "day":
			_say("云压得好低。今天就待在这里吧。")
		elif _entry_preset == "dusk" or _elapsed > SUNSET_HOLD + FADE_SECONDS * 0.45:
			_say("你看，对面那扇小窗也亮了。")
		else:
			_say("等一下。你看，云边上那一圈金色。")
		_attention = 0.18
	_pan = _seat_camera.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pan.tween_property(_seat_camera, "rotation", target, 0.74)
	_pan.parallel().tween_property(_seat_camera, "fov", 69.0 if active else 64.0, 0.74)
	seat_changed.emit(true)


func _stand() -> void:
	seated = false
	_watching = false
	_seat_camera.queue_free()
	_seat_camera = null
	_player.make_camera_current()
	_player.set_input_enabled(true)
	if _reading:
		_say("我把这页折个角，等你回来。", 2.8)
		_reading = false
		_next_page = 7.0
	seat_changed.emit(false)


func finish() -> void:
	if _entry_preset == "sunset" and _room.get_lighting_preset() != _entry_preset:
		_room.set_lighting_preset(_entry_preset, false, 0.0, _lamp_touched)
