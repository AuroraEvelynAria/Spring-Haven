class_name IndoorRoom
extends Node3D

signal door_state_changed

## 独立室内 MVP 房间。
## 房间壳体、家具碰撞与视觉分开，编辑器只依赖这里公开的布局 API。

const ROOM_BOUNDS := Rect2(-2.9, -2.4, 5.8, 4.8)
const Atmosphere := preload("res://scenes/IndoorRoom/IndoorAtmosphere.gd")
const SUNSET_PRESET := "sunset"
const DAY_PRESET := "day"
const DUSK_PRESET := "dusk"
const FORWARD_PLUS := "forward_plus"
const FLOOR_LAMP_ENERGY := 0.76
const LIGHT_TRANSITION_SECONDS := 0.8
const RoomArchitecture := preload("res://scenes/IndoorRoom/IndoorRoomGeometry.gd")
const Wardrobe := preload("res://scenes/IndoorRoom/IndoorRoomWardrobe.gd")

@onready var _architecture: RoomArchitecture = $Architecture
@onready var _wardrobe: Wardrobe = $Furniture/Wardrobe
@onready var _environment_node: WorldEnvironment = $WorldEnvironment
@onready var _window_light: DirectionalLight3D = $WindowLight
@onready var _ceiling_light: OmniLight3D = $CeilingLight
@onready var _lamp_light: OmniLight3D = $Furniture/FloorLamp/LampLight
@onready var _voxel_gi: VoxelGI = $VoxelGI
@onready var _furniture_root: Node3D = $Furniture

var _atmosphere := Atmosphere.new()
var _light_state: Dictionary
var _lighting_preset := DAY_PRESET
var _lamp_enabled := false
var _lighting_tween: Tween
var _lamp_tween: Tween


func _ready() -> void:
	_architecture.get_entry_door().state_changed.connect(door_state_changed.emit)
	var forward_plus := get_renderer_name() == FORWARD_PLUS
	_lamp_light.shadow_enabled = forward_plus
	_lamp_light.light_color = Color("ffb36e")
	if forward_plus:
		var use_voxel_gi := is_gi_available()
		# Furniture receives indirect light in both modes and never enters the static bake.
		var furniture_gi_mode := GeometryInstance3D.GI_MODE_DYNAMIC if use_voxel_gi else GeometryInstance3D.GI_MODE_DISABLED
		for item in get_furniture():
			for child in item.find_children("*", "GeometryInstance3D", true, false):
				(child as GeometryInstance3D).gi_mode = furniture_gi_mode
		_environment_node.environment.sdfgi_enabled = not use_voxel_gi
	_atmosphere.name = "Atmosphere"
	add_child(_atmosphere)
	_atmosphere.build(self, get_furniture())
	set_lighting_preset(DAY_PRESET, false)


func get_furniture() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for child in _furniture_root.get_children():
		if child is Node3D:
			result.append(child as Node3D)
	return result


func get_walk_action_hint(id: String, actions: Array) -> String:
	match id:
		"floor_lamp":
			if "toggle_light" in actions:
				return "E 关灯" if is_floor_lamp_enabled() else "E 开灯"
		"entry_door":
			if "toggle_door" in actions:
				return _architecture.get_entry_door().action_hint()
		"wardrobe":
			if "toggle_door" in actions:
				return _wardrobe.action_hint()
	return ""


func interact(id: String, actions: Array) -> void:
	if get_walk_action_hint(id, actions).is_empty():
		return
	match id:
		"floor_lamp":
			toggle_floor_lamp()
		"entry_door":
			_architecture.get_entry_door().toggle()
		"wardrobe":
			_wardrobe.toggle()


func reset_walk_doors() -> void:
	_architecture.get_entry_door().reset_closed()
	_wardrobe.reset_closed()


func get_room_bounds() -> Rect2:
	return ROOM_BOUNDS


func get_lighting_preset() -> String:
	return _lighting_preset


func get_renderer_name() -> String:
	return RenderingServer.get_current_rendering_method()


## 只表示 VoxelGI 数据是否已经加载。渲染器能力由 get_renderer_name() 单独报告。
func is_gi_available() -> bool:
	return is_instance_valid(_voxel_gi) and is_instance_valid(_voxel_gi.data)


func get_gi_summary() -> String:
	if get_renderer_name() != FORWARD_PLUS:
		return "无 SDFGI、SSAO、落地灯阴影"
	if is_gi_available():
		return "VoxelGI 数据已加载"
	if _environment_node.environment != null and _environment_node.environment.sdfgi_enabled:
		return "SDFGI 已启用"
	return "未配置 GI"


func make_camera_current(camera_name: String = "Hero") -> bool:
	var camera := get_node_or_null("Cameras/%s" % camera_name) as Camera3D
	if not is_instance_valid(camera):
		return false
	camera.make_current()
	return true


func set_lighting_preset(preset: String, animated := true, duration := LIGHT_TRANSITION_SECONDS, keep_lamp := false) -> bool:
	var normalized := preset.strip_edges().to_lower()
	if normalized not in [DAY_PRESET, SUNSET_PRESET, DUSK_PRESET]:
		return false
	_lighting_preset = normalized
	if not keep_lamp:
		_set_floor_lamp_enabled(normalized == DUSK_PRESET, animated)
	var values := _lighting_values(normalized)
	if _lighting_tween != null and _lighting_tween.is_valid():
		_lighting_tween.kill()
	if not animated or _light_state.is_empty():
		_apply_lighting_values(values)
		return true
	_lighting_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_lighting_tween.tween_method(_blend_lighting.bind(_light_state, values), 0.0, 1.0, duration)
	return true


func _blend_lighting(weight: float, from: Dictionary, to: Dictionary) -> void:
	var values := {}
	for key in to:
		values[key] = lerp(from[key], to[key], weight)
	_apply_lighting_values(values)


func toggle_floor_lamp(animated := true) -> bool:
	_set_floor_lamp_enabled(not _lamp_enabled, animated)
	return _lamp_enabled


func is_floor_lamp_enabled() -> bool:
	return _lamp_enabled


func _set_floor_lamp_enabled(enabled: bool, animated: bool) -> void:
	_lamp_enabled = enabled
	var energy := FLOOR_LAMP_ENERGY if enabled else 0.0
	if _lamp_tween != null and _lamp_tween.is_valid():
		_lamp_tween.kill()
	if not animated:
		_apply_lamp(energy)
		return
	_lamp_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_lamp_tween.tween_method(_apply_lamp, _lamp_light.light_energy, energy, 0.32)


func _apply_lamp(energy: float) -> void:
	_lamp_light.light_energy = energy
	_atmosphere.set_lamp(energy / FLOOR_LAMP_ENERGY)


func _lighting_values(preset: String) -> Dictionary:
	if preset == SUNSET_PRESET:
		return {
			"evening": 1.0, "night": 0.0,
			"sun_angle": Vector3(-28, 158, 0),
			"window_energy": 2.26,
			"window_color": Color("ffad61"),
			"ceiling_energy": 0.33,
			"ceiling_color": Color("ffccd4"),
			"ambient_energy": 0.32,
			"ambient_color": Color("b6b8ff"),
			"sky_energy": 0.48,
		}
	if preset == DUSK_PRESET:
		return {
			"evening": 1.0, "night": 1.0,
			"sun_angle": Vector3(-14, 150, 0),
			"window_energy": 0.16,
			"window_color": Color("8ea8d8"),
			"ceiling_energy": 0.44,
			"ceiling_color": Color("ffe6cb"),
			"ambient_energy": 0.12,
			"ambient_color": Color("8f9eb8"),
			"sky_energy": 0.24,
		}
	return {
		"evening": 0.0, "night": 0.0,
		"sun_angle": Vector3(-34, 156, 0),
		"window_energy": 1.15,
		"window_color": Color("fff4e0"),
		"ceiling_energy": 0.60,
		"ceiling_color": Color("f4f2ee"),
		"ambient_energy": 0.20,
		"ambient_color": Color("d9e2ef"),
		"sky_energy": 0.91,
	}


func _apply_lighting_values(values: Dictionary) -> void:
	_light_state = values
	_atmosphere.set_light(values.evening, values.night)
	_window_light.rotation_degrees = values.sun_angle
	_window_light.light_energy = float(values.window_energy)
	_window_light.light_color = values.window_color
	_ceiling_light.light_energy = float(values.ceiling_energy)
	_ceiling_light.light_color = values.ceiling_color
	_environment_node.environment.background_energy_multiplier = float(values.sky_energy)
	_environment_node.environment.ambient_light_energy = float(values.ambient_energy)
	_environment_node.environment.ambient_light_color = values.ambient_color
