extends Node3D

## 室内房间的建筑壳体与静态碰撞。
## 家具保持独立 PackedScene，方便编辑器移动和未来替换资产。

const ROOM_HALF_X := 2.9
const ROOM_HALF_Z := 2.4
const WALL_HEIGHT := 2.82
const WALL_THICKNESS := 0.16
const OUTER_HALF_X := ROOM_HALF_X + WALL_THICKNESS
const OUTER_HALF_Z := ROOM_HALF_Z + WALL_THICKNESS
const WALL_CENTER_X := ROOM_HALF_X + WALL_THICKNESS * 0.5
const WALL_CENTER_Z := ROOM_HALF_Z + WALL_THICKNESS * 0.5
const WINDOW_WIDTH := 2.20
const WINDOW_HEIGHT := 1.30
const WINDOW_CENTER_Y := 1.68
const DOOR_OPENING := Vector2(1.08, 2.12)
const DOOR_HEAD := 2.18
const VESTIBULE_DEPTH := 0.90
const RoomDoor := preload("res://scenes/IndoorRoom/IndoorRoomDoor.gd")
const COLLISION_LAYER := 1
const ROOM_LAYER := 1
const CEILING_LAYER := 2
const SOFT_SURFACE_SHADER := preload("res://shaders/indoor_soft_surface.gdshader")

var _floor_material: ShaderMaterial
var _wall_material: ShaderMaterial
var _wood_material: ShaderMaterial
var _frame_material: StandardMaterial3D
var _door_material: ShaderMaterial
var _door: RoomDoor


func get_entry_door() -> RoomDoor:
	return _door


func _ready() -> void:
	if has_node("Floor"):
		return
	_build_materials()
	_build_architecture()


func _build_materials() -> void:
	_floor_material = _surface_material(Color("8a6b54"), 0.86, 0.0, 16.0, 0.018)
	_floor_material.set_shader_parameter("wood_planks", true)
	_wall_material = _surface_material(Color("e1d9cd"), 0.94, 0.0, 7.0, 0.008)
	_wood_material = _surface_material(Color("9b6845"), 0.72, 0.0, 22.0, 0.028)
	_door_material = _surface_material(Color("b18d66"), 0.68, 0.0, 18.0, 0.013)
	_frame_material = StandardMaterial3D.new()
	_frame_material.albedo_color = Color("384047")
	_frame_material.roughness = 0.55
	_frame_material.metallic = 0.25


func _surface_material(
	color: Color,
	roughness: float,
	metallic: float,
	micro_scale: float,
	micro_strength: float
) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SOFT_SURFACE_SHADER
	material.set_shader_parameter("albedo_tint", color)
	material.set_shader_parameter("roughness", roughness)
	material.set_shader_parameter("metallic", metallic)
	material.set_shader_parameter("micro_scale", micro_scale)
	material.set_shader_parameter("micro_strength", micro_strength)
	return material


func _build_architecture() -> void:
	_add_box_body(
		self,
		"Floor",
		Vector3(ROOM_HALF_X * 2.0, 0.12, ROOM_HALF_Z * 2.0),
		Vector3(0.0, -0.06, 0.0),
		_floor_material
	)
	_build_north_wall()
	_add_box_body(
		self,
		"SouthWall",
		Vector3(OUTER_HALF_X * 2.0, WALL_HEIGHT, WALL_THICKNESS),
		Vector3(0.0, WALL_HEIGHT * 0.5, WALL_CENTER_Z),
		_wall_material
	)
	_add_box_body(
		self,
		"WestWall",
		Vector3(WALL_THICKNESS, WALL_HEIGHT, ROOM_HALF_Z * 2.0),
		Vector3(-WALL_CENTER_X, WALL_HEIGHT * 0.5, 0.0),
		_wall_material
	)
	_build_east_entry()
	var ceiling := _add_box_visual(
		self,
		"Ceiling",
		Vector3(OUTER_HALF_X * 2.0, 0.16, OUTER_HALF_Z * 2.0),
		Vector3(0.0, WALL_HEIGHT + 0.02, 0.0),
		_wall_material,
		CEILING_LAYER
	)
	# The overhead view hides the ceiling surface but retains its daylight shadow.
	ceiling.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ceiling_shadow := MeshInstance3D.new()
	ceiling_shadow.name = "CeilingShadow"
	ceiling_shadow.mesh = ceiling.mesh
	ceiling_shadow.position = ceiling.position
	ceiling_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	ceiling_shadow.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(ceiling_shadow)
	_add_box_visual(
		self,
		"NorthSkirting",
		Vector3(5.55, 0.09, 0.05),
		Vector3(0.0, 0.045, -ROOM_HALF_Z + 0.022),
		_wood_material
	)
	_add_box_visual(
		self,
		"SouthSkirting",
		Vector3(5.55, 0.09, 0.05),
		Vector3(0.0, 0.045, ROOM_HALF_Z - 0.022),
		_wood_material
	)
	_add_box_visual(
		self,
		"WestSkirting",
		Vector3(0.05, 0.09, ROOM_HALF_Z * 2.0),
		Vector3(-ROOM_HALF_X + 0.022, 0.045, 0.0),
		_wood_material
	)
	_build_window()
	_add_box_visual(
		self,
		"CeilingBeam",
		Vector3(5.45, 0.10, 0.12),
		Vector3(0.0, WALL_HEIGHT - 0.06, 0.0),
		_wood_material,
		CEILING_LAYER
	)


func _build_east_entry() -> void:
	var start := DOOR_OPENING.x
	var end := DOOR_OPENING.y
	var width := end - start
	var center := (start + end) * 0.5
	_add_east_wall_section("EastWall", -ROOM_HALF_Z, start)
	_add_east_wall_section("EastWallEnd", end, ROOM_HALF_Z)
	_add_box_body(self, "EastLintel", Vector3(WALL_THICKNESS, WALL_HEIGHT - DOOR_HEAD, width),
		Vector3(WALL_CENTER_X, (WALL_HEIGHT + DOOR_HEAD) * 0.5, center), _wall_material)

	var frame_x := ROOM_HALF_X - 0.012
	for edge in [start, end]:
		_add_box_visual(self, "EntryJamb", Vector3(0.045, DOOR_HEAD, 0.045),
			Vector3(frame_x, DOOR_HEAD * 0.5, edge), _door_material)
	_add_box_visual(self, "EntryHeader", Vector3(0.045, 0.045, width + 0.045),
		Vector3(frame_x, DOOR_HEAD, center), _door_material)

	var landing := Node3D.new()
	landing.name = "EntryLanding"
	landing.position = Vector3(ROOM_HALF_X, 0.0, center)
	add_child(landing)
	var half_depth := VESTIBULE_DEPTH * 0.5
	var half_width := width * 0.5
	_add_box_body(landing, "Floor", Vector3(VESTIBULE_DEPTH, 0.12, width),
		Vector3(half_depth, -0.06, 0.0), _floor_material)
	_add_box_body(landing, "EndWall", Vector3(WALL_THICKNESS, WALL_HEIGHT, width + WALL_THICKNESS * 2.0),
		Vector3(VESTIBULE_DEPTH + WALL_THICKNESS * 0.5, WALL_HEIGHT * 0.5, 0.0), _wall_material)
	for side: int in [-1, 1]:
		var side_name := "NorthWall" if side < 0 else "SouthWall"
		_add_box_body(landing, side_name, Vector3(VESTIBULE_DEPTH, WALL_HEIGHT, WALL_THICKNESS),
			Vector3(half_depth, WALL_HEIGHT * 0.5, side * (half_width + WALL_THICKNESS * 0.5)), _wall_material)
	var roof := _add_box_visual(landing, "Ceiling", Vector3(VESTIBULE_DEPTH, 0.16, width),
		Vector3(half_depth, WALL_HEIGHT + 0.02, 0.0), _wall_material, CEILING_LAYER)
	roof.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	_build_entry_door(end)


func _add_east_wall_section(wall_name: String, from_z: float, to_z: float) -> void:
	var center_z := (from_z + to_z) * 0.5
	var span := to_z - from_z
	_add_box_body(self, wall_name, Vector3(WALL_THICKNESS, WALL_HEIGHT, span),
		Vector3(WALL_CENTER_X, WALL_HEIGHT * 0.5, center_z), _wall_material)
	_add_box_visual(self, wall_name + "Skirting", Vector3(0.05, 0.09, span - 0.05),
		Vector3(ROOM_HALF_X - 0.022, 0.045, center_z), _wood_material)


func _build_entry_door(opening_end: float) -> void:
	_door = RoomDoor.new()
	_door.name = "EntryDoor"
	_door.position = Vector3(ROOM_HALF_X + 0.035, 0.0, opening_end - 0.055)
	_door.collision_layer = COLLISION_LAYER
	_door.collision_mask = 0
	_door.sync_to_physics = false
	var center := Vector3(0.0, 1.085, -0.487)
	var size := Vector3(0.048, 2.13, 0.982)
	var slab := _add_box_visual(_door, "DoorSlab", size, center, _door_material)
	slab.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = shape
	collision.position = center
	_door.add_child(collision)
	for side: int in [-1, 1]:
		var lever_z := -0.86
		var mount := _add_box_visual(_door, "HandleMount", Vector3(0.017, 0.06, 0.034),
			Vector3(side * 0.031, 1.02, lever_z), _frame_material)
		var handle := _add_box_visual(_door, "Handle", Vector3(0.055, 0.020, 0.12),
			Vector3(side * 0.056, 1.02, lever_z + 0.043), _frame_material)
		mount.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		handle.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	var perceivable := Perceivable3D.new()
	perceivable.name = "Perceivable3D"
	perceivable.entity_id = "entry_door"
	perceivable.display_name = "房门"
	perceivable.description = "带深色拉手、向房间内打开的木门。"
	perceivable.available_actions = ["toggle_door"]
	_door.add_child(perceivable)
	add_child(_door)


func _build_north_wall() -> void:
	# The closed window blocks movement across the full wall. Its opening lets daylight through.
	var wall := _add_box_body(
		self,
		"NorthWall",
		Vector3(OUTER_HALF_X * 2.0, WALL_HEIGHT, WALL_THICKNESS),
		Vector3(0.0, 0.0, -WALL_CENTER_Z),
		null
	)
	var collision := wall.get_node("Collision") as CollisionShape3D
	collision.position.y = WALL_HEIGHT * 0.5
	var opening_half_width := WINDOW_WIDTH * 0.5
	var opening_bottom := WINDOW_CENTER_Y - WINDOW_HEIGHT * 0.5
	var opening_top := WINDOW_CENTER_Y + WINDOW_HEIGHT * 0.5
	var side_width := OUTER_HALF_X - opening_half_width
	var side_center := opening_half_width + side_width * 0.5
	var side_size := Vector3(side_width, WALL_HEIGHT, WALL_THICKNESS)
	_add_box_visual(wall, "Left", side_size,
		Vector3(-side_center, WALL_HEIGHT * 0.5, 0.0), _wall_material)
	_add_box_visual(wall, "Right", side_size,
		Vector3(side_center, WALL_HEIGHT * 0.5, 0.0), _wall_material)
	_add_box_visual(wall, "Below", Vector3(WINDOW_WIDTH, opening_bottom, WALL_THICKNESS),
		Vector3(0.0, opening_bottom * 0.5, 0.0), _wall_material)
	_add_box_visual(wall, "Above", Vector3(WINDOW_WIDTH, WALL_HEIGHT - opening_top, WALL_THICKNESS),
		Vector3(0.0, (opening_top + WALL_HEIGHT) * 0.5, 0.0), _wall_material)


func _build_window() -> void:
	var window := Node3D.new()
	window.name = "Window"
	add_child(window)
	var center := Vector3(0.0, WINDOW_CENTER_Y, -WALL_CENTER_Z)
	var width := WINDOW_WIDTH
	var height := WINDOW_HEIGHT
	var frame_t := 0.044
	_add_box_visual(window, "FrameTop", Vector3(width, frame_t, 0.08),
		center + Vector3(0.0, height * 0.5, 0.0), _frame_material)
	_add_box_visual(window, "FrameBottom", Vector3(width, frame_t, 0.08),
		center + Vector3(0.0, -height * 0.5, 0.0), _frame_material)
	_add_box_visual(window, "FrameLeft", Vector3(frame_t, height, 0.08),
		center + Vector3(-width * 0.5, 0.0, 0.0), _frame_material)
	_add_box_visual(window, "FrameRight", Vector3(frame_t, height, 0.08),
		center + Vector3(width * 0.5, 0.0, 0.0), _frame_material)
	_add_box_visual(window, "MullionV", Vector3(0.036, height - frame_t, 0.068), center, _frame_material)
	_add_box_visual(window, "Latch", Vector3(0.019, 0.092, 0.021),
		center + Vector3(0.020, -0.13, 0.043), _frame_material)
	var glass_material := StandardMaterial3D.new()
	glass_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_material.albedo_color = Color(0.77, 0.87, 0.91, 0.15)
	glass_material.roughness = 0.22
	glass_material.metallic_specular = 0.45
	glass_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# A single pane avoids blending the front and back faces of a transparent box.
	var pane := QuadMesh.new()
	pane.size = Vector2(width - frame_t, height - frame_t)
	pane.material = glass_material
	var glass := MeshInstance3D.new()
	glass.name = "Glass"
	glass.mesh = pane
	glass.position = center
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	window.add_child(glass)
	_add_box_visual(window, "Sill", Vector3(width + 0.06, 0.033, 0.19),
		center + Vector3(0.0, -height * 0.5 - 0.04, 0.05), _wall_material)


func _add_box_body(
	parent: Node3D,
	body_name: String,
	size: Vector3,
	position_value: Vector3,
	material: Material
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.position = position_value
	body.collision_layer = COLLISION_LAYER
	body.collision_mask = 0
	parent.add_child(body)
	if material != null:
		_add_box_visual(body, "Visual", size, Vector3.ZERO, material)
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body


func _add_box_visual(
	parent: Node3D,
	visual_name: String,
	size: Vector3,
	position_value: Vector3,
	material: Material,
	layers: int = ROOM_LAYER
) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.name = visual_name
	visual.position = position_value
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	visual.mesh = mesh
	visual.layers = layers
	parent.add_child(visual)
	return visual
