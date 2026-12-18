extends StaticBody3D

## 室内阅读动作。正面沿 +Z，骨骼姿势在模型空间计算，不改动原模型。
const MODEL := "res://local_assets/life_lab/nai_full.glb"
const Atmosphere := preload("res://scenes/IndoorRoom/IndoorAtmosphere.gd")
const READER_SHADER := preload("res://shaders/indoor_reader.gdshader")
const TURN_DURATION := 0.92

var _body := preload("res://scenes/IndoorRoom/RoomDoll.gd").new()
var _book := _body.book
var _page := _body.page
var _rig: Skeleton3D
var _head: Node3D
var _rustle := AudioStreamPlayer.new()
var _elapsed := 0.0
var _turn := 1.0
var _gaze := 0.0
var _pitch := 0.40
var _base_yaw := 0.0
var _bones := {}


func setup(yaw: float, use_local := true) -> void:
	_base_yaw = yaw
	rotation.y = yaw
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.26
	capsule.height = 1.66
	shape.shape = capsule
	shape.position.y = capsule.height * 0.5
	add_child(shape)
	var target := Perceivable3D.new()
	target.entity_id = "window_reader"
	target.display_name = "小奈"
	target.available_actions = ["read_together"]
	add_child(target)
	Atmosphere.add_contact(self, Vector2(0.42, 0.27))
	_body.scale = Vector3.ONE * 0.79
	add_child(_body)
	if not use_local or not _load_model():
		_body.build_doll()
		_head = _body.head
	_body.build_book()
	if DisplayServer.get_name() != "headless":
		_rustle.stream = page_sound()
	add_child(_rustle)
	animate(0.0, Vector3.ZERO, false, false)


func _load_model() -> bool:
	if not ResourceLoader.exists(MODEL):
		return false
	var scene := load(MODEL) as PackedScene
	if scene == null:
		return false
	var model := scene.instantiate() as Node3D
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty():
		model.free()
		return false
	_rig = rigs[0]
	for key in ["首", "頭", "左腕", "左ひじ", "左手首", "右腕", "右ひじ", "右手首", "上半身"]:
		var index := _rig.find_bone(key)
		if index < 0:
			model.free()
			_rig = null
			return false
		_bones[key] = index
	model.rotation.y = PI
	_body.add_child(model)
	# 背光时保留脸部和衣服的固有色。
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var src := part.get_active_material(i) as StandardMaterial3D
			if src == null:
				continue
			var mat := ShaderMaterial.new()
			mat.shader = READER_SHADER
			mat.set_shader_parameter("painted", src.albedo_texture)
			mat.set_shader_parameter("tint", src.albedo_color)
			part.set_surface_override_material(i, mat)
	for sign_x in [-1.0, 1.0]:
		var side := "左" if sign_x > 0 else "右"
		_aim_arm(side + "腕", Vector3(sign_x * 0.26, -1, 0.31))
		_aim_arm(side + "ひじ", Vector3(-sign_x * 0.23, 0.15, 1))
		_aim_arm(side + "手首", Vector3(-sign_x * 0.54, 0.40, 0.85))
	return true


func _aim_arm(key: String, direction: Vector3) -> void:
	var index: int = _bones[key]
	var parent := _rig.get_bone_global_pose(_rig.get_bone_parent(index)).basis.orthonormalized()
	var rest := _rig.get_bone_rest(index).basis.orthonormalized()
	var delta := Quaternion((parent * rest).y, direction.normalized())
	_rig.set_bone_pose_rotation(index, parent.get_rotation_quaternion().inverse()
			* delta * parent.get_rotation_quaternion() * rest.get_rotation_quaternion())


func _pose(key: String, angles: Vector3) -> void:
	var index: int = _bones[key]
	var parent := _rig.get_bone_global_rest(_rig.get_bone_parent(index)).basis.get_rotation_quaternion()
	var rest := _rig.get_bone_rest(index).basis.get_rotation_quaternion()
	_rig.set_bone_pose_rotation(index, parent.inverse() * Quaternion.from_euler(angles) * parent * rest)


func turn_page() -> void:
	if _turn >= 1.0:
		_turn = 0.0
		if _rustle.stream:
			var settings := get_node_or_null("/root/Settings")
			var audio: Dictionary = settings.settings.get("audio", {}) if settings else {}
			var volume := clampf(float(audio.get("master", 0.8)), 0, 1)
			_rustle.volume_linear = volume * 0.22
			_rustle.pitch_scale = 1.0 + 0.065 * sin(_elapsed)
			_rustle.play()


static func page_sound() -> AudioStreamWAV:
	# 纸张掀起和落下的两次轻响。用局部随机源，避免影响模拟器的随机序列。
	var rng := RandomNumberGenerator.new()
	rng.seed = 94
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	var samples := PackedByteArray()
	var count := int(stream.mix_rate * 0.82)
	samples.resize(count * 2)
	var low := 0.0
	var mid := 0.0
	for i in count:
		var t := float(i) / stream.mix_rate
		var lift := exp(-pow((t - 0.23) / 0.118, 2))
		var settle := exp(-pow((t - 0.61) / 0.064, 2))
		var noise := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.08)
		mid = lerpf(mid, noise, 0.24 + 0.10 * lift)
		var value := (mid - low) * (lift + settle * 0.70) + low * 0.55 * settle
		samples.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 32767.0))
	stream.data = samples
	return stream


func animate(delta: float, eye: Vector3, attention: bool, look_out: bool) -> void:
	_elapsed += delta
	_turn = minf(1.0, _turn + delta / TURN_DURATION)
	var leaf := sin(_turn * PI)
	_page.visible = _turn < 1.0
	_page.rotation.z = lerpf(0.23, PI - 0.23, smoothstep(0.0, 1.0, _turn))
	var breath := sin(_elapsed * 1.95)
	var focus := eye - (position + Vector3.UP * 1.47)
	var yaw := _base_yaw + sin(_elapsed * 0.78) * 0.035
	var pitch := 0.40 + sin(_elapsed * 1.24) * 0.025
	if attention or look_out:
		yaw = atan2(focus.x, focus.z)
		pitch = clampf(-atan2(focus.y, Vector2(focus.x, focus.z).length()), -0.29, 0.35)
	var follow := 1.0 - exp(-delta * 4.2)
	var diff := angle_difference(_base_yaw, yaw)
	var body_yaw := _base_yaw + clampf(diff * 0.63, -1.25, 1.25)
	rotation.y = lerp_angle(rotation.y, body_yaw, follow * 0.64)
	_gaze = lerp_angle(_gaze, clampf(angle_difference(rotation.y, yaw), -0.79, 0.79), follow)
	_pitch = lerpf(_pitch, pitch, follow)
	var lean := 0.018 * breath + 0.04 * leaf
	var gaze := Vector3(_pitch, _gaze + 0.031 * sin(_elapsed * 2.1), 0.028 * sin(_elapsed * 1.4))
	if _rig != null:
		_pose("上半身", Vector3(lean, 0, 0))
		_pose("首", gaze * 0.40)
		_pose("頭", gaze * 0.60)
	else:
		_head.rotation = gaze
		_head.position.y = 1.84 + breath * 0.009
	_book.position = Vector3(0, 1.525 - lean * 0.31, 0.316 + lean * 0.25)
	_book.rotation.x = -0.78 + lean + 0.06 * leaf
