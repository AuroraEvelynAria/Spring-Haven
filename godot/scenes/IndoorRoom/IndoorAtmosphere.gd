extends Node3D

## 只负责室内光景，编辑器和步行模式共享；不修改导入的材质。
const HORIZON := preload("res://shaders/indoor_evening.gdshader")
const CURTAIN := preload("res://shaders/indoor_sheer.gdshader")
const CONTACT := preload("res://shaders/indoor_contact.gdshader")
const PRINT := preload("res://shaders/indoor_print.gdshader")
const CEILING_LAYER := 2

var _landscape: MeshInstance3D
var _sky := ShaderMaterial.new()
var _cloth := ShaderMaterial.new()
var _shade_materials: Array[StandardMaterial3D] = []
var _dust: CPUParticles3D
var _wall: ShaderMaterial
var _bounce: OmniLight3D


func build(room: Node3D, furniture: Array[Node3D]) -> void:
	_wall = room.get_node("Architecture/NorthWall/Left").mesh.material
	_sky.shader = HORIZON
	_sky.render_priority = -6
	_landscape = _quad("Sunset", Vector2(8.0, 5.0), _sky, Vector3(0, 1.68, -2.59))
	_cloth.shader = CURTAIN
	_cloth.render_priority = 1
	for side in [-1, 1]:
		var cloth := _quad("Curtain", Vector2(0.48, 1.53), _cloth, Vector3(side * 1.085, 1.717, -2.30))
		cloth.mesh.subdivide_width = 52
		cloth.mesh.subdivide_depth = 24
	var rod := MeshInstance3D.new()
	rod.name = "CurtainRail"
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.016
	cylinder.bottom_radius = 0.016
	cylinder.height = 2.78
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color("a77850")
	cylinder.material = brass
	rod.mesh = cylinder
	rod.rotation.z = PI / 2.0
	rod.position = Vector3(0, 2.49, -2.30)
	add_child(rod)
	_bounce = OmniLight3D.new()
	_bounce.name = "WindowBounce"
	_bounce.position = Vector3(-0.46, 1.70, -2.04)
	_bounce.omni_range = 4.1
	_bounce.omni_attenuation = 0.92
	_bounce.light_specular = 0.11
	add_child(_bounce)
	_build_dust()
	_build_details(room)
	for item in furniture:
		add_contact(item, item.get_meta("footprint"))
	var lamp := room.get_node("Furniture/FloorLamp/Visual")
	for part: MeshInstance3D in lamp.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var source := part.get_active_material(i) as StandardMaterial3D
			if source != null and source.resource_name in ["Natural flax shade", "Frosted warm glass", "Shade lining"]:
				var shade := source.duplicate() as StandardMaterial3D
				shade.emission_enabled = true
				shade.emission = Color("ffbd69")
				part.set_surface_override_material(i, shade)
				_shade_materials.append(shade)


func _build_details(room: Node3D) -> void:
	# 挂画贴在踢脚线投影内。桌上的物件随家具一起收回、旋转和预览。
	_box(self, Vector3(0.98, 0.723, 0.032), Vector3(-2.055, 1.72, -2.382), "774a34")
	var print_material := ShaderMaterial.new()
	print_material.shader = PRINT
	_quad("LastTrain", Vector2(0.94, 0.685), print_material, Vector3(-2.055, 1.72, -2.364))
	var desk := room.get_node("Furniture/WritingDesk/Visual")
	var stack := Node3D.new()
	stack.name = "Stories"
	stack.position = Vector3(-0.392, 0.76, -0.074)
	desk.add_child(stack)
	for i in 3:
		var volume := Node3D.new()
		volume.position.y = i * 0.035
		volume.rotation.y = [0.10, -0.06, 0.18][i]
		stack.add_child(volume)
		var color: String = ["345265", "b45c45", "528b82"][i]
		for y in [0.002, 0.033]:
			_box(volume, Vector3(0.21, 0.004, 0.153), Vector3(0, y, 0), color)
		_box(volume, Vector3(0.205, 0.027, 0.146), Vector3(0, 0.0175, 0), "f8e6ba")
		_box(volume, Vector3(0.21, 0.032, 0.007), Vector3(0, 0.0175, 0.073), color)
		_box(volume, Vector3(0.083, 0.009, 0.002), Vector3(-0.016, 0.018, 0.077), "e3be83")
	var cup := Node3D.new()
	cup.name = "Tea"
	cup.position = Vector3(0.412, 0.76, 0.1)
	desk.add_child(cup)
	var cup_mesh := CylinderMesh.new()
	cup_mesh.top_radius = 0.048
	cup_mesh.bottom_radius = 0.038
	cup_mesh.height = 0.099
	_part(cup, cup_mesh, Vector3.UP * 0.0495, "f1d5b1")
	var tea := CylinderMesh.new()
	tea.top_radius = 0.044
	tea.bottom_radius = tea.top_radius
	tea.height = 0.001
	_part(cup, tea, Vector3.UP * 0.0994, "784025")
	var handle := TorusMesh.new()
	handle.inner_radius = 0.023
	handle.outer_radius = 0.032
	_part(cup, handle, Vector3(0.049, 0.05, 0), "f1d5b1").rotation.x = PI / 2.0


func _box(parent: Node, size: Vector3, at: Vector3, tint: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_part(parent, mesh, at, tint)


func _part(parent: Node, mesh: PrimitiveMesh, at: Vector3, tint: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint)
	mat.roughness = 0.84
	mesh.material = mat
	part.mesh = mesh
	part.position = at
	part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(part)
	return part


static func add_contact(item: Node3D, size: Vector2) -> void:
	var contact := MeshInstance3D.new()
	contact.name = "Contact"
	var plane := PlaneMesh.new()
	plane.size = size + Vector2(0.47, 0.47)
	var mat := ShaderMaterial.new()
	mat.shader = CONTACT
	mat.render_priority = -2
	plane.material = mat
	contact.mesh = plane
	contact.position.y = 0.002
	contact.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.add_child(contact)


func _quad(id: String, size: Vector2, mat: Material, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = id
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = mat
	part.mesh = quad
	part.position = at
	part.layers = CEILING_LAYER
	part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


func _build_dust() -> void:
	_dust = CPUParticles3D.new()
	_dust.name = "SunMotes"
	_dust.amount = 85
	_dust.lifetime = 8.0
	_dust.preprocess = 8.0
	_dust.position = Vector3(-0.46, 1.05, -1.12)
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(1.03, 0.78, 1.06)
	_dust.direction = Vector3(-0.4, 0.2, 0.3)
	_dust.spread = 70.0
	_dust.initial_velocity_min = 0.025
	_dust.initial_velocity_max = 0.075
	_dust.gravity = Vector3(0.0, -0.004, 0.0)
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color.TRANSPARENT, Color.WHITE, Color.TRANSPARENT])
	fade.offsets = PackedFloat32Array([0.0, 0.43, 1.0])
	_dust.color_ramp = fade
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.009, 0.009)
	var halo := GradientTexture2D.new()
	halo.width = 32
	halo.height = 32
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(0.5, 0.5)
	halo.fill_to = Vector2(1, 0.5)
	halo.gradient = Gradient.new()
	halo.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = halo
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mesh.material = mat
	_dust.mesh = mesh
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust.layers = CEILING_LAYER
	add_child(_dust)


func set_light(evening: float, night: float) -> void:
	_landscape.visible = evening > 0.001
	_sky.set_shader_parameter("opacity", evening)
	_sky.set_shader_parameter("blue_hour", night)
	_cloth.set_shader_parameter("evening", evening)
	_cloth.set_shader_parameter("blue_hour", night)
	_wall.set_shader_parameter("evening", evening * (1.0 - night))
	_bounce.light_color = Color("fff1de").lerp(Color("ffac75"), evening).lerp(Color("aba3ff"), night)
	_bounce.light_energy = lerpf(0.38, 0.84, evening) * (1.0 - 0.78 * night)
	_dust.visible = night < 0.9
	_dust.color = Color(1.0, 0.88, 0.58, 0.84 * (1.0 - night))


func set_lamp(amount: float) -> void:
	for shade in _shade_materials:
		shade.emission_energy_multiplier = 1.45 * amount
