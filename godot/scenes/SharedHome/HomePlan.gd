extends Node3D

# 全部尺寸按米。俯视只改变外墙的显示，物理世界与第一人称共用。
const SURFACE := preload("res://scenes/SharedHome/home_surface.gdshader")
const CLOTH := preload("res://shaders/indoor_sheer.gdshader")
const ART := preload("res://shaders/indoor_print.gdshader")
const HORIZON := preload("res://shaders/indoor_evening.gdshader")
const Atmosphere := preload("res://scenes/IndoorRoom/IndoorAtmosphere.gd")
const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const WALK := 2
const PLAN := 4
# 每一面外墙有实体层和过渡层。第一人称、手机与阴影始终使用实体。
const FADE := preload("res://scenes/SharedHome/home_wall_fade.gdshader")
const FADE_SHIFT := 4
const NORTH := 1 << 11
const SOUTH := 1 << 12
const WEST := 1 << 13
const EAST := 1 << 14
const OVERVIEW := 1 | PLAN
const SIDES := [NORTH,SOUTH,WEST,EAST]
const FADE_SECONDS := 0.30
const FULL_HEIGHT := 2.87
const ROOMS := ["书房", "卧室", "客厅", "餐厨"]
const CENTERS := [Vector3(-3.1, 0, -2.2), Vector3(3.1, 0, -2.2), Vector3(-3.1, 0, 2.2), Vector3(3.1, 0, 2.2)]
const WOOD := "a36a49"
const TRIM := "754936"
const CREAM := "fff0d6"
const GREEN := "66958a"
const TEA_SEAT := Vector3(-3.33,0,3.59)
const BED_X := [3.19,5.29]

# 站位和视线落点分开，避免把目标设在家具内部。
const STATIONS := {
	"book": [Vector3(-3.99, 0, -3.12), Vector3(-3.0, 1.2, -4.4)],
	"desk": [Vector3(-2.32, 0, -2.78), Vector3(-3.11, 0.8, -3.97)],
	"shelf": [Vector3(-5.24, 0, -1.88), Vector3(-5.98, 1.0, -1.88)],
	"bed": [Vector3(4.24, 0, -2.60), Vector3(5.13, 0.6, -3.32)],
	"tuck": [Vector3(2.29, 0, -2.64), Vector3(3.19, 0.6, -3.32)],
	"bloom": [Vector3(2.32, 0, -3.34), Vector3(2.13, 0.7, -4.0)],
	"cook": [Vector3(4.99, 0, 1.47), Vector3(5.86, 1.0, 1.12)],
	"tea": [Vector3(4.93, 0, 2.95), Vector3(5.88, 1.0, 2.97)],
	"dish": [Vector3(2.73, 0, 0.65), Vector3(2.53, 0.8, 2.35)],
	"leaf": [Vector3(-5.07, 0, 3.36), Vector3(-5.75, 0.8, 3.81)],
	"music": [Vector3(-2.06, 0, 3.30), Vector3(-2.72, 0.8, 4.12)],
	"west": [Vector3(-4.39, 0, 2.13), Vector3(-2.38, 1, 2.13)],
	"east": [Vector3(-2.24, 0, 2.13), Vector3(-4.39, 1, 2.13)],
	"window_l": [Vector3(-4.12, 0, -2.72), Vector3(-2.74, 1.3, -4.4)],
	"window_r": [Vector3(-2.19, 0, -2.72), Vector3(-2.74, 1.3, -4.4)],
	"meal_l": [Vector3(1.14, 0, 2.3), Vector3(3.80, 1, 2.3)],
	"meal_r": [Vector3(3.98, 0, 2.3), Vector3(1.52, 1, 2.3)],
}
var cloth := ShaderMaterial.new()
var horizon := ShaderMaterial.new()
var lamps: Array[OmniLight3D] = []
var shades: Array[StandardMaterial3D] = []
var steam: CPUParticles3D
var cups: Array[Node3D] = []
var cup_spots: Array[Vector3] = []
var table_steam: CPUParticles3D
var guest_cup: Node3D
var biscuits := Node3D.new()
var covers: Array[Node3D] = []
var leave_light := false
var sleep_light := 1.0
const TABLE := Vector3(2.75,0,2.43)
const ARRANGEMENTS := ["餐厨中央","靠近客厅","靠近窗边"]
const OFFSETS := [Vector3.ZERO,Vector3(-0.52,0,0.35),Vector3(0.46,0,0.44)]
var dining := Node3D.new()
var stations := STATIONS.duplicate(true)
var layout := 0
var breakfast := Node3D.new()
var covered := Node3D.new()
var jam_jar := Node3D.new()
var strawberry := Node3D.new()
var chairs: Array[Node3D] = []
var place_settings: Array[Node3D] = []
var food: Array[Node3D] = []
var crumbs: Array[Node3D] = []
var breakfast_mist: CPUParticles3D
var faucet := Node3D.new()
var drying := Node3D.new()
var napkin: MeshInstance3D
var stove_mist: CPUParticles3D
var pan := Node3D.new()
var egg := Node3D.new()
var juice := Node3D.new()
var pendant_fixture := Node3D.new()
var desk_tea: Node3D
var vinyl: MeshInstance3D
var _music_mark := Node3D.new()
var _rest_mark := Node3D.new()
var cookie_halves: Array[Node3D] = []
var keepsakes := {}
var _quilt := Node3D.new()
var _blooms: Array[Node3D] = []
var _watering := Node3D.new()
var _drops: Array[MeshInstance3D] = []
var _bookmark := Node3D.new()
var _infusion := Node3D.new()
var _petals := 0
var movable := {}
var fridge := preload("res://scenes/SharedHome/HomeFridge.gd").new()
var house := preload("res://scenes/SharedHome/HomeHouseProps.gd").new()
var _materials := {}
var _chime := Node3D.new()
var _tail := Node3D.new()
var _pinwheel := Node3D.new()
var _rotor := Node3D.new()
var _wind := 0.0
var _facades := {}
var _wall_materials := {}
var _wall_progress := {}


# 以侧面为中心淡入淡出，快速转身和双击回正也保留过渡时间。
func fade_walls(flat: Vector3, delta := 0.0) -> int:
	var facing := [flat.z,-flat.z,flat.x,-flat.x]
	var mask := OVERVIEW
	for i in 4:
		var side: int = SIDES[i]
		var goal := inverse_lerp(-0.18,0.20,clampf(facing[i],-0.18,0.20))
		var last: float = _wall_progress.get(side,goal)
		var progress := move_toward(last,goal,delta/FADE_SECONDS) if delta>0 else goal
		if progress>=1.0:
			mask |= side
		elif progress>0.0:
			mask |= side << FADE_SHIFT
		if _wall_progress.has(side) and progress==last:
			continue
		_wall_progress[side] = progress
		var opacity := smoothstep(0.0,1.0,progress)
		for material: ShaderMaterial in _wall_materials[side].values():
			material.set_shader_parameter(&"wall_opacity",opacity)
		for part: MeshInstance3D in _facades[side]:
			part.set_instance_shader_parameter(&"wall_opacity",opacity)
	return mask


func _wall_cap(at: Vector3, width: Vector3, side: int) -> void:
	var cap := _box(at+Vector3.UP*FULL_HEIGHT,width+Vector3(0.012,0.06,0.012),WOOD,side)
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func room_at(p: Vector3) -> int:
	return (2 if p.z > 0 else 0) + (1 if p.x > 0 else 0)


func _ready() -> void:
	cloth.shader = CLOTH
	cloth.render_priority = 2
	horizon.shader = HORIZON
	horizon.render_priority = -6
	for side in SIDES:
		_facades[side] = []
		_wall_materials[side] = {}
	_shell()
	_study()
	_bedroom()
	_lounge()
	_kitchen()
	_keepsakes()
	fridge.inspection_layer()
	_window_crafts()
	for i in 4:
		_lighting(i)
	preload("res://scenes/SharedHome/HomeCatalog.gd").prepare(self)
	set_layout(0)
	house.build(self)
	# 窗饰与窗框共用透明度，避免绕到窗外时饰品悬空。
	for decor in [_chime,_pinwheel,keepsakes.garland,keepsakes.boat,house.linen]:
		for part: MeshInstance3D in decor.find_children("*","MeshInstance3D",true,false):
			part.layers = WALK | NORTH
	for part: MeshInstance3D in find_children("*","MeshInstance3D",true,false):
		var side := part.layers & (NORTH|SOUTH|WEST|EAST)
		if not _facades.has(side):
			continue
		var mat := part.get_active_material(0) as ShaderMaterial
		if mat and mat.shader==SURFACE:
			# 复用网格和父节点动画，过渡层不写入深度，也不重复投影。
			var group: Dictionary = _wall_materials[side]
			if not group.has(mat):
				var fade := ShaderMaterial.new()
				fade.shader = FADE
				fade.set_shader_parameter("tint",mat.get_shader_parameter("tint"))
				fade.set_shader_parameter("glowing",mat.get_shader_parameter("finish")==4)
				group[mat] = fade
			var overlay := MeshInstance3D.new()
			overlay.mesh = part.mesh
			overlay.material_override = group[mat]
			overlay.layers = side << FADE_SHIFT
			overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.add_child(overlay)
		else:
			part.layers |= side << FADE_SHIFT
			_facades[side].append(part)


func _material(color: String, finish := 0) -> Material:
	var key := color + str(finish)
	if not _materials.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = SURFACE
		mat.set_shader_parameter("tint", Color(color))
		mat.set_shader_parameter("finish", finish)
		_materials[key] = mat
	return _materials[key]


func _mesh(parent: Node3D, mesh: PrimitiveMesh, p: Vector3, mat: Material, layer := 1) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	mesh.material = mat
	part.position = p
	part.layers = layer
	if layer == PLAN:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


func _box(p: Vector3, size: Vector3, color: String, layer := 1, finish := 0) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _mesh(self, box, p, _material(color, finish), layer)


func _disc(parent: Node3D, p: Vector3, radius: float, h: float, color: String) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = h
	return _mesh(parent, mesh, p, _material(color))


func _block(p: Vector3, size: Vector3, yaw := 0.0, target := "") -> StaticBody3D:
	var body := StaticBody3D.new()
	if target!="":
		body.set_meta("home_target",target)
	body.position = p
	body.rotation.y = deg_to_rad(yaw)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	return body


func _shell() -> void:
	_block(Vector3(0,-0.12,0),Vector3(12.4,0.24,8.8))
	_box(Vector3(0,-0.25,0),Vector3(12.72,0.28,9.12), TRIM)
	_box(Vector3(0,-0.38,0),Vector3(12.48,0.12,8.88), "513743")
	for i in 4:
		_box(CENTERS[i] - Vector3.UP * 0.06, Vector3(6.2,0.12,4.4),
			["b7825b","bc906f","b98561","c2b49a"][i], 1, 2 if i==3 else 1)
	# 外墙的窗洞和落地碰撞分开，窗户可透过真实的方向光。
	for x in [-3.1,3.1]:
		_window(Vector3(x,0,-4.48),0.0,6.2,3.08,NORTH)
		_wall(Vector3(x,0,4.48),Vector3(6.2,0,0.16),SOUTH)
	_window(Vector3(-6.28,0,2.2),90.0,4.4,2.32,WEST)
	_wall(Vector3(-6.28,0,-2.2), Vector3(0.16,0,4.4),WEST)
	_wall(Vector3(6.28,0,-2.2),Vector3(0.16,0,4.4),EAST)
	_window(Vector3(6.28,0,2.2),-90.0,4.4,2.32,EAST)
	# 四个宽门洞形成环形动线。南北相通的门靠近中央，横向的门对着过道。
	for side in [-1.0, 1.0]:
		_wall(Vector3(side*4.22,0,0),Vector3(3.96,0,0.14))
		_wall(Vector3(side*0.31,0,0),Vector3(0.62,0,0.14))
		_portal(Vector3(side*1.43,0,0),false)
		_wall(Vector3(0,0,side*3.56),Vector3(0.14,0,1.68))
		_wall(Vector3(0,0,side*0.55),Vector3(0.14,0,1.1))
		_portal(Vector3(0,0,side*1.91),true)
	var roof := _box(Vector3(0,2.92,0),Vector3(12.66,0.14,9.08),CREAM,WALK)
	roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shade := _box(roof.position,roof.mesh.size,CREAM)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func _wall(at: Vector3, width: Vector3, side := 0) -> void:
	_block(at+Vector3.UP*1.43,width+Vector3.UP*2.86)
	_box(at+Vector3.UP*1.43,width+Vector3.UP*2.86,"ebd9c3",WALK | side)
	if side!=0:
		_wall_cap(at,width,side)
	else:
		_box(at+Vector3.UP*0.22,width+Vector3.UP*0.44,"eedbc4",PLAN)
		_box(at+Vector3.UP*0.465,width+Vector3(0.012,0.05,0.012),WOOD,PLAN)
	_box(at+Vector3.UP*0.06,width+Vector3(0.022,0.12,0.022),WOOD)


func _portal(at: Vector3, along_z: bool) -> void:
	var width := Vector3(0.14,0,1.62) if along_z else Vector3(1.62,0,0.14)
	_box(at+Vector3.UP*2.565,width+Vector3.UP*0.59,"ebd9c3",WALK)
	_block(at+Vector3.UP*2.565,width+Vector3.UP*0.59)
	_box(at+Vector3.UP*2.26,width+Vector3(0.04,0.09,0.04),WOOD,WALK)
	for side in [-1,1]:
		var p: Vector3 = at + width.normalized() * 0.805 * side
		_box(p+Vector3.UP*1.13,Vector3(0.18,2.26,0.18),WOOD,WALK)
		_box(p+Vector3.UP*0.26,Vector3(0.18,0.52,0.18),WOOD,PLAN)
	_box(at+Vector3.UP*0.004,width+Vector3.UP*0.008,WOOD)


func _window(at: Vector3, yaw: float, width: float, opening: float, facade: int) -> void:
	var layer := WALK | facade
	var axis := Basis(Vector3.UP,deg_to_rad(yaw))
	var span := axis.x.abs() * width + axis.z.abs()*0.16
	_block(at+Vector3.UP*1.43,span+Vector3.UP*2.86)
	_wall_cap(at,span,facade)
	var unit := Node3D.new()
	unit.position = at
	unit.basis = axis
	add_child(unit)
	for side in [-1,1]:
		var end := (width-opening)*0.5
		_panel(unit,Vector3(side*(width-end)*0.5,1.43,0),Vector3(end,2.86,0.16),"ebd9c3",layer)
		_panel(unit,Vector3(side*opening*0.5,1.675,0),Vector3(0.06,1.46,0.19),TRIM,layer)
		var fabric := QuadMesh.new()
		fabric.size = Vector2(0.50,1.73)
		fabric.subdivide_width = 46
		fabric.subdivide_depth = 20
		var curtain := _mesh(unit,fabric,Vector3(side*opening*0.485,1.697,0.18),cloth,layer)
		curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_panel(unit,Vector3(0,0.47,0),Vector3(opening,0.94,0.16),"ebd9c3",layer)
	_panel(unit,Vector3(0,2.63,0),Vector3(opening,0.46,0.16),"ebd9c3",layer)
	_panel(unit,Vector3(0,1.675,0),Vector3(0.044,1.46,0.1),TRIM,layer)
	_panel(unit,Vector3(0,2.57,0.15),Vector3(opening+0.54,0.035,0.035),TRIM,layer)
	_panel(unit,Vector3(0,0.93,0.06),Vector3(opening+0.16,0.072,0.29),WOOD,layer)
	_panel(unit,Vector3(0,0.06,0),Vector3(width,0.12,0.187),WOOD)
	var scene := QuadMesh.new()
	scene.size = Vector2(opening+0.14,1.59)
	# 东窗过去只在第一人称可见，保留它原来的室内天空。
	var sky := _mesh(unit,scene,Vector3(0,1.675,-0.042),horizon,EAST if facade==EAST else layer)
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _panel(parent: Node3D, at: Vector3, size: Vector3, color: String, layer := 1) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _mesh(parent,box,at,_material(color),layer)


func _item(id: String, x: float, z: float, yaw: float, size: Vector3, key := "") -> Node3D:
	var scene := load("res://assets/indoor_room/"+id+".glb") as PackedScene
	var item := scene.instantiate() as Node3D
	item.position = Vector3(x,0,z)
	item.rotation_degrees.y = yaw
	add_child(item)
	var body := _block(item.position + Vector3.UP * size.y*0.5,size,yaw,id)
	body.set_meta("home_key",key)
	if key!="":
		body.reparent(item)
		movable[key] = {"model":id,"item":item,"origin":item.position,"yaw":yaw,"size":size,"body":body}
	Atmosphere.add_contact(item, Vector2(size.x,size.z))
	return item


func _rug(at: Vector3, w: float, d: float, color: String) -> void:
	var rug := PlaneMesh.new()
	rug.size = Vector2(w,d)
	_mesh(self,rug,at+Vector3.UP*0.001,_material(color,3)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _plant(x: float, z: float, key := "") -> void:
	_item("ceramic_planter",x,z,0,Vector3(0.44,0.8,0.43),key)


func _picture(at: Vector3, yaw: float, layer := 1) -> void:
	var board := _box(at,Vector3(1.26,0.91,0.043),TRIM,layer)
	board.rotation_degrees.y = yaw
	var art := QuadMesh.new()
	art.size = Vector2(1.19,0.84)
	var mat := ShaderMaterial.new()
	mat.shader = ART
	_mesh(board,art,Vector3(0,0,0.023),mat,layer)


func _study() -> void:
	_rug(Vector3(-3.22,0,-2.57),3.23,2.73,"678e92")
	var desk := _item("writing_desk",-3.13,-4,0,Vector3(1.27,0.76,0.58))
	var screen := (load("res://assets/indoor_room/open_laptop.glb") as PackedScene).instantiate() as Node3D
	desk.add_child(screen)
	screen.position = Vector3(0.08,0.76,0)
	for i in 3:
		_panel(desk,Vector3(-0.38,0.78+i*0.04,0),Vector3(0.21,0.04,0.16),["b56550","4d676d","e1ac5d"][i])
	_item("rattan_chair",-3.13,-3.11,174,Vector3(0.65,0.84,0.67))
	for z in [-2.3,-1.49]:
		_item("open_bookcase",-5.98,z,90,Vector3(0.78,1.57,0.32))
	_item("lounge_chair",-5.32,-0.72,145,Vector3(0.8,0.85,0.82),"reading")
	desk_tea = mug()
	add_child(desk_tea)
	desk_tea.position = Vector3(-3.67,0.77,-3.81)
	desk_tea.hide()
	_plant(-5.64,-3.87,"fern")
	_picture(Vector3(-5.36,1.72,-4.37),0,WALK | NORTH)
	_picture(Vector3(-3.84,1.65,-0.1),180,WALK)


# 独立曲面从床尾铺向肩头，边缘垂到床垫。让整个画面共用连续的法线。
func _duvet(parent: Node3D, fabric: Color) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	const NX := 32
	const NZ := 48
	for z in NZ+1:
		var t := float(z)/NZ
		var tint := fabric
		if z>=42 and z<=46:
			tint = Color("ffedc8")
		elif z in [7,9,40]:
			tint = Color("ffcd87")
		for x in NX+1:
			var u := 2.0*x/NX-1.0
			var ridge := 1.0-smoothstep(0.35,1,absf(u))
			var loft := 0.46+0.024*sin(t*9.0)-0.12*smoothstep(0.78,1,t)
			var height := (0.078+loft*ridge+0.013*sin(u*16+t*4))*smoothstep(0,0.086,t)
			if z==NZ:
				height = 0.035
			surface.set_color(tint)
			surface.add_vertex(Vector3(u*0.505,height,-1.255*t))
			if x>0 and z>0:
				var n := z*(NX+1)+x
				for idx in [n-NX-2,n-1,n,n-NX-2,n,n-NX-1]:
					surface.add_index(idx)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.96
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(mat)
	surface.generate_normals()
	var blanket := MeshInstance3D.new()
	blanket.mesh = surface.commit()
	parent.add_child(blanket)


func _bedroom() -> void:
	_rug(Vector3(4.00,0,-2.55),3.95,2.95,"b7726b")
	for i in 2:
		var x: float = BED_X[i]
		_item("single_bed",x,-3.16,0,Vector3(1.02,0.9,2.06))
		var cover := Node3D.new()
		add_child(cover)
		covers.append(cover)
		cover.position = Vector3(x,0.54,-2.125)
		_duvet(cover,Color("549e98" if i==0 else "c57663"))
		cover.hide()
	_box(Vector3(3.19,0.579,-2.58),Vector3(0.96,0.05,0.46),"78b8ae")
	_item("nightstand",4.42,-4.03,0,Vector3(0.44,0.52,0.39))
	_plant(2.08,-4.0)
	var wardrobe := _item("wardrobe_carcass",0.48,-3.55,90,Vector3(1.40,2.12,0.64))
	for side in [-1,1]:
		var door := (load("res://assets/indoor_room/wardrobe_panel.glb") as PackedScene).instantiate() as Node3D
		wardrobe.add_child(door)
		door.position = Vector3(side*0.345,0.08,0.305+side*0.02)
	_item("sideboard",4.34,-0.36,180,Vector3(1.45,0.68,0.42),"cabinet")
	_picture(Vector3(5.37,1.73,-4.37),0,WALK | NORTH)
	_item("round_pouf",5.52,-1.27,0,Vector3(0.52,0.4,0.52),"pouf")


func _lounge() -> void:
	_rug(Vector3(-3.51,0,2.04),3.67,2.75,"bd6750")
	_item("sofa",-3.38,0.66,0,Vector3(2.08,0.88,0.92),"sofa")
	_item("coffee_table",-3.33,2.10,0,Vector3(0.97,0.42,0.65))
	_item("round_pouf",TEA_SEAT.x,TEA_SEAT.z,0,Vector3(0.52,0.4,0.52))
	_item("sideboard",-2.94,4.07,180,Vector3(1.45,0.68,0.42))
	_item("lounge_chair",-5.50,2.0,81,Vector3(0.80,0.85,0.82),"armchair")
	_plant(-5.66,3.89)
	_picture(Vector3(-3.52,1.74,0.10),0,WALK)
	var player := _box(Vector3(-2.96,0.77,4.06),Vector3(0.71,0.17,0.43),TRIM)
	_panel(player,Vector3(0,0.087,0),Vector3(0.69,0.018,0.41),"dc9f63")
	for x in [-0.19,0.19]:
		_panel(player,Vector3(x,0,-0.22),Vector3(0.24,0.09,0.014),"423441")
	vinyl = _disc(player,Vector3(-0.045,0.11,0),0.197,0.019,"242036")
	_disc(vinyl,Vector3.UP*0.011,0.073,0.006,"ef7452")
	_disc(vinyl,Vector3.UP*0.018,0.013,0.02,"fff1b0")
	_disc(vinyl,Vector3(0.034,0.015,0),0.015,0.006,"ffdda1")
	_disc(player,Vector3(0.254,0.12,-0.13),0.041,0.065,"654538")
	_panel(player,Vector3(0.192,0.164,-0.026),Vector3(0.022,0.02,0.265),"ffeec0").rotation.y = -0.58
	_panel(player,Vector3(0.12,0.147,0.082),Vector3(0.055,0.048,0.06),"39394a")
	for x in [-3.53,-3.12]:
		var cup := mug()
		add_child(cup)
		cup.position = Vector3(x,0.425,2.10)
		cup_spots.append(cup.position)
		_disc(cup,Vector3.UP*0.098,0.076,0.017,"458780" if cups.is_empty() else "cd7965")
		cup.hide()
		cups.append(cup)
	table_steam = _steam(Vector3(-3.52,0.57,2.1))
	guest_cup = mug()
	add_child(guest_cup)
	guest_cup.position = Vector3(-3.33,0.425,2.27)
	guest_cup.hide()
	add_child(biscuits)
	biscuits.position = Vector3(-3.11,0.43,2.055)
	_disc(biscuits,Vector3.ZERO,0.135,0.014,"ffedcd")
	for i in 2:
		var cookie := _disc(biscuits,Vector3(-0.046+i*0.091,0.019+i*0.022,0),0.064,0.022,"c47838")
		for crumb in 4:
			_disc(cookie,Vector3(0.031,0.012,0).rotated(Vector3.UP,1.57*crumb),0.008,0.005,"593027")
	biscuits.hide()
	for side in [-1,1]:
		var half := Node3D.new()
		add_child(half)
		half.position = Vector3(-3.33+side*0.054,0.44,2.11)
		_panel(half,Vector3.ZERO,Vector3(0.106,0.038,0.175),"d99145")
		for chip in 3:
			_disc(half,Vector3(0.023*cos(chip*3.1),0.022,chip*0.053-0.05),0.012,0.009,"652e23")
		if side==1:
			_panel(half,Vector3(0.008,0.024,0.034),Vector3(0.034,0.009,0.076),"fff1ac").rotation.y = 0.68
		cookie_halves.append(half)
		half.hide()


func _kitchen() -> void:
	# 橱柜、灶台和水槽沿东墙排开，留出通往餐桌和客厅的通道。
	_block(Vector3(5.84,0.45,2.49),Vector3(0.71,0.9,3.5),0,"counter")
	_box(Vector3(5.84,0.45,2.49),Vector3(0.68,0.86,3.5),"55796d")
	_box(Vector3(5.84,0.90,2.49),Vector3(0.75,0.068,3.53),"dfd0b9")
	for i in 6:
		var z := 1.04+i*0.58
		_box(Vector3(5.49,0.46,z),Vector3(0.035,0.76,0.55),GREEN)
		_box(Vector3(5.455,0.76,z),Vector3(0.042,0.032,0.21),"daac68")
	_box(Vector3(5.83,0.94,1.20),Vector3(0.54,0.023,0.74),"343443")
	for z in [1.02,1.37]:
		_disc(self,Vector3(5.83,0.96,z),0.14,0.022,"72656a")
	add_child(pan)
	pan.position = Vector3(5.79,1,1.05)
	_disc(pan,Vector3.ZERO,0.195,0.054,"c05e41")
	_disc(pan,Vector3.UP*0.03,0.181,0.012,"3c3943")
	_panel(pan,Vector3(-0.31,0.037,0),Vector3(0.29,0.042,0.051),"70432d")
	pan.add_child(egg)
	_disc(egg,Vector3.UP*0.042,0.132,0.014,CREAM)
	_disc(egg,Vector3(0.03,0.065,0.01),0.069,0.033,"ff961e")
	egg.hide()
	_box(Vector3(5.82,0.94,2.2),Vector3(0.5,0.01,0.68),"586b77")
	_box(Vector3(5.82,0.946,2.2),Vector3(0.43,0.012,0.59),"88a4ae")
	_box(Vector3(6.09,1.08,2.23),Vector3(0.04,0.31,0.04),"b4b1a0")
	_box(Vector3(6.0,1.23,2.23),Vector3(0.21,0.04,0.04),"b4b1a0")
	_disc(self,Vector3(5.81,1.06,2.97),0.145,0.25,GREEN)
	_disc(self,Vector3(5.81,1.195,2.97),0.121,0.03,CREAM)
	steam = _steam(Vector3(5.8,1.25,2.97))
	fridge.build(self)
	_block(Vector3(4.39,1.0,0.55),Vector3(0.95,2,0.78),0,"fridge")
	_plant(0.52,3.89,"herb")
	stove_mist = _steam(Vector3(5.80,1.08,1.04))
	add_child(faucet)
	_disc(faucet,Vector3(5.915,1.08,2.23),0.025,0.287,"64bad4")
	for i in 12:
		_disc(faucet,Vector3(5.79+0.13*cos(i*2.6),0.968,2.23+0.17*sin(i*2.6)),0.022+i%4*0.008,0.04,"def5f9")
	faucet.hide()
	add_child(drying)
	for i in 3:
		_disc(drying,Vector3(5.75,0.951+0.023*i,1.74),0.154,0.025,CREAM)
	drying.hide()
	add_child(dining)
	dining.name = "Dining"
	var first := get_child_count()
	_rug(TABLE+Vector3(0,0,0.03),2.72,2.56,"819b87")
	_box(TABLE+Vector3.UP*0.747,Vector3(1.49,0.074,0.92),"bd8054")
	_block(TABLE+Vector3.UP*0.39,Vector3(1.49,0.78,0.92),0,"table")
	for x in [-0.63,0.63]:
		for z in [-0.34,0.34]:
			_box(TABLE+Vector3(x,0.36,z),Vector3(0.076,0.72,0.076),WOOD)
	add_child(breakfast)
	breakfast.hide()
	for i in 3:
		if i<2:
			var at := TABLE+seat_offset(i)
			chairs.append(_item("rattan_chair",at.x,at.z,0,Vector3(0.60,0.84,0.61)))
		_setting(i)
	_breakfast_keepsakes()
	breakfast.add_child(juice)
	juice.position = TABLE+Vector3(0.557,0.79,0.232)
	_disc(juice,Vector3.UP*0.128,0.079,0.255,"f5a63b")
	_disc(juice,Vector3.UP*0.26,0.079,0.028,"ffe4a9")
	_disc(juice,Vector3.UP*0.295,0.056,0.046,TRIM)
	juice.hide()
	napkin = _box(TABLE+Vector3.UP*0.799,Vector3(0.205,0.024,0.132),"528a85")
	napkin.hide()
	breakfast_mist = _steam(TABLE+Vector3(0.31,0.975,-0.23))
	# 物理碰撞、椅子和餐具共用一组相对坐标。
	for n in get_children().slice(first):
		n.reparent(dining,false)


func _breakfast_keepsakes() -> void:
	# 独立于洗碗时收走的餐具，跟着桌子移动。
	add_child(covered)
	covered.position = TABLE+Vector3(0,0.8,0.225)
	_disc(covered,Vector3.ZERO,0.195,0.023,"386766")
	_disc(covered,Vector3.UP*0.02,0.187,0.02,CREAM)
	for j in 6:
		_disc(covered,Vector3.UP*(0.042+j*0.02),0.163-0.0036*j*j,0.024,CREAM if j!=1 else "70998a")
	_disc(covered,Vector3.UP*0.17,0.032,0.045,"bd7748")
	var note := Node3D.new()
	covered.add_child(note)
	note.position = Vector3(0.29,0,0.01)
	note.rotation.y = -0.19
	_panel(note,Vector3.ZERO,Vector3(0.166,0.008,0.131),"fff1bf")
	for i in 3:
		_panel(note,Vector3(-0.025,0.007,-0.025+0.022*i),Vector3(0.073,0.003,0.005),"875937")
	_disc(note,Vector3(0.041,0.007,0.012),0.019,0.008,"cb4546")
	_panel(note,Vector3(0.04,0.01,-0.008),Vector3(0.034,0.007,0.012),"659065")
	covered.hide()
	breakfast.add_child(jam_jar)
	jam_jar.position = TABLE+Vector3(-0.32,0.79,0.195)
	_disc(jam_jar,Vector3.UP*0.083,0.076,0.156,"ab2537")
	_disc(jam_jar,Vector3.UP*0.09,0.077,0.066,"ffe5b0")
	_disc(jam_jar,Vector3.UP*0.171,0.081,0.028,"d8543f")
	_disc(jam_jar,Vector3(0,0.087,0.078),0.019,0.004,"c53931").rotation.x = PI/2
	_panel(jam_jar,Vector3(0,0.103,0.081),Vector3(0.032,0.009,0.005),"457458")
	food[1].add_child(strawberry)
	strawberry.position = Vector3(0,0.132,0)
	var berry := SphereMesh.new()
	berry.radius = 0.043
	berry.height = 0.083
	_mesh(strawberry,berry,Vector3.UP*0.007,_material("cf193a"))
	for i in 5:
		var tip := Vector3(0.014,0.046,0).rotated(Vector3.UP,TAU*i/5)
		_panel(strawberry,tip,Vector3(0.036,0.008,0.014),"4c853c").rotation.y = TAU*i/5
	for n in 5:
		_disc(strawberry,Vector3(0.041*cos(n*1.2566),0,0.041*sin(n*1.2566)),0.004,0.009,"ffe6b4")


func _setting(i: int) -> void:
	var set_node := Node3D.new()
	breakfast.add_child(set_node)
	place_settings.append(set_node)
	_disc(set_node,Vector3.ZERO,0.196,0.022,"386766")
	_disc(set_node,Vector3.UP*0.011,0.185,0.02,CREAM)
	var toast := Node3D.new()
	food.append(toast)
	set_node.add_child(toast)
	_panel(toast,Vector3.UP*0.049,Vector3(0.213,0.056,0.223),"a35a2c")
	_panel(toast,Vector3.UP*0.081,Vector3(0.19,0.015,0.20),"f6bf6a")
	if i==0:
		_disc(toast,Vector3.UP*0.099,0.085,0.016,"fff4de")
		_disc(toast,Vector3(0.02,0.116,0),0.043,0.027,"ef841e")
	else:
		_disc(toast,Vector3.UP*0.098,0.083,0.016,"b42c47")
		for j in 3:
			_disc(toast,Vector3(0.042*cos(j*2.1),0.11,0.042*sin(j*2.1)),0.015,0.012,"f48b7a")
	var bits := Node3D.new()
	set_node.add_child(bits)
	crumbs.append(bits)
	for j in 6:
		_disc(bits,Vector3(0.079*cos(j*2.36),0.024,0.108*sin(j*2.36)),0.014-j*0.001,0.009,"bc7347")
	var cup := mug()
	set_node.add_child(cup)
	cup.position = Vector3(0.268 if i!=1 else -0.268,-0.01,0.07 if i!=2 else -0.02)
	cup.scale = Vector3.ONE*0.84


func seat_offset(i: int) -> Vector3:
	return Vector3(0.374 if i==0 else -0.374,0,-0.793)


func table_at() -> Vector3:
	return TABLE+dining.position


func set_layout(index: int, offset := Vector3.INF) -> void:
	layout = index
	dining.position = OFFSETS[index] if offset==Vector3.INF else offset
	for key in ["meal_r","meal_l","dish"]:
		stations[key] = [STATIONS[key][0]+dining.position,STATIONS[key][1]+dining.position]
	var at := table_at()
	stations["seat0"] = [at+Vector3(1.21,0,-0.64),at+Vector3(0.38,1,-0.08)]
	stations["seat1"] = [at+Vector3(-1.21,0,-0.64),at+Vector3(-0.38,1,-0.08)]
	stations["serve"] = [at+Vector3(1.17,0,0.04),at+Vector3.UP*0.84]
	stations["wipe"] = [at+Vector3(-1.17,0,0.04),at+Vector3.UP*0.84]
	stations["cook"][0] = Vector3(5.08,0,1.47)
	stations["sink"] = [Vector3(5.11,0,2.23),Vector3(5.84,0.9,2.23)]
	for i in 3:
		place_settings[i].position = TABLE+Vector3([0.335,-0.335,0.0][i],0.8,-0.155 if i!=2 else 0.225)
	pendant_fixture.position = dining.position
	lamps[3].position = at+Vector3.UP*1.91
	if keepsakes.has("flowers"):
		keepsakes.flowers.position = at+Vector3(-0.58,0.79,0.294)


static func mug() -> Node3D:
	var root := Node3D.new()
	var cup := CylinderMesh.new()
	cup.top_radius = 0.079
	cup.bottom_radius = 0.064
	cup.height = 0.14
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("ffdeae")
	cup.material = mat
	var part := MeshInstance3D.new()
	part.mesh = cup
	part.position.y = 0.07
	root.add_child(part)
	var tea := MeshInstance3D.new()
	var surface := CylinderMesh.new()
	surface.top_radius = 0.068
	surface.bottom_radius = 0.068
	surface.height = 0.003
	mat = StandardMaterial3D.new()
	mat.albedo_color = Color("954429")
	surface.material = mat
	tea.mesh = surface
	tea.position.y = 0.14
	root.add_child(tea)
	return root


func _steam(at: Vector3) -> CPUParticles3D:
	var mist := CPUParticles3D.new()
	mist.emitting = false
	mist.amount = 17
	mist.lifetime = 1.54
	mist.direction = Vector3.UP
	mist.spread = 16.0
	mist.initial_velocity_min = 0.2
	mist.initial_velocity_max = 0.37
	mist.gravity = Vector3(0.028,0.06,0.0)
	mist.color_ramp = Gradient.new()
	mist.color_ramp.colors = PackedColorArray([Color(1,0.94,0.87,0.24),Color(1,1,1,0)])
	var mesh := SphereMesh.new()
	mesh.radius = 0.065
	mesh.height = 0.16
	mesh.rings = 5
	mesh.radial_segments = 9
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = mat
	mist.mesh = mesh
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mist.position = at
	add_child(mist)
	return mist


func _keepsakes() -> void:
	add_child(_quilt)
	_quilt.position = Vector3(5.29,0.61,-2.74)
	_panel(_quilt,Vector3.ZERO,Vector3(0.91,0.08,0.95),"cf8261")
	for z in [-0.39,-0.32,0.32,0.39]:
		_panel(_quilt,Vector3(0,0.042,z),Vector3(0.905,0.006,0.034),"ffe0a2")
	for x in 10:
		_panel(_quilt,Vector3(x*0.09-0.402,-0.03,0.506),Vector3(0.035,0.018,0.076),"ffce89")
	add_child(_bookmark)
	_bookmark.position = Vector3(-3.51,0.898,-3.93)
	_panel(_bookmark,Vector3.ZERO,Vector3(0.053,0.008,0.21),"e74c3f")
	_panel(_bookmark,Vector3(0,-0.036,0.105),Vector3(0.053,0.084,0.008),"e74c3f")
	add_child(_watering)
	_watering.position = Vector3(-5.45,0.95,3.64)
	_disc(_watering,Vector3.ZERO,0.115,0.195,"86bac6")
	_disc(_watering,Vector3(-0.124,0.02,0.134),0.023,0.22,"8ed7d7").rotation_degrees = Vector3(57,0,45)
	var handle := TorusMesh.new()
	handle.inner_radius = 0.064
	handle.outer_radius = 0.084
	_mesh(_watering,handle,Vector3(0.11,0,-0.07),_material("a8dddc")).rotation = Vector3(PI/2,0.67,0)
	for i in 10:
		var drop := _disc(_watering,Vector3(-0.21,-0.04,0.18),0.012,0.051,"a6e0fa")
		drop.top_level = true
		_drops.append(drop)
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 5:
		var bloom := Node3D.new()
		add_child(bloom)
		bloom.position = Vector3(-5.66,0.35,3.89)+Vector3(0.13,0,0).rotated(Vector3.UP,TAU*i/5)
		var h := 0.49+i%3*0.073
		_disc(bloom,Vector3.UP*h*0.5,0.009,h,"60804f")
		var flower := Node3D.new()
		bloom.add_child(flower)
		flower.position.y = h
		flower.rotation = Vector3(0,TAU*i/5,-0.58)
		for petal in 6:
			var offset := Vector3(0.052,0,0).rotated(Vector3.UP,petal*TAU/6)
			_disc(flower,offset,0.037,0.015,"ffdcc3" if i%2 else "fff5e2")
		_disc(flower,Vector3.UP*0.01,0.034,0.031,"f1a138")
		_blooms.append(bloom)
	add_child(_infusion)
	_infusion.position = Vector3(5.78,0.96,3.45)
	_disc(_infusion,Vector3.UP*0.06,0.094,0.155,"dc8d33")
	_disc(_infusion,Vector3.UP*0.06,0.095,0.073,"f5dc9c")
	_disc(_infusion,Vector3.UP*0.154,0.10,0.04,"834a34")
	# 物件由两人已经完成的故事驱动，和玩家的书签、茶杯分开。
	var note := _box(Vector3(4.62,1.55,1.012),Vector3(0.33,0.32,0.01),"ffd987")
	note.reparent(fridge.doors[1])
	note.add_child(_music_mark)
	note.add_child(_rest_mark)
	for side in [-1,1]:
		_panel(_music_mark,Vector3(side*0.055,0.012,0.012),Vector3(0.017,0.137,0.009),"78374e")
		_disc(_music_mark,Vector3(side*0.055-0.02,-0.067,0.012),0.032,0.01,"78374e").rotation.x = PI/2
	_panel(_music_mark,Vector3(0,0.08,0.012),Vector3(0.13,0.036,0.009),"78374e")
	for n in 3:
		_panel(_rest_mark,Vector3(-0.02*n,0.056-n*0.055,0.012),Vector3(0.026,0.11,0.008),"78444e").rotation.z = 0.68 if n==1 else -0.66
	_panel(note,Vector3(0.008,0.145,0.015),Vector3(0.086,0.059,0.025),"b84942")
	keepsakes["note"] = note
	var garland := Node3D.new()
	add_child(garland)
	garland.position = Vector3(-3.1,2.42,-4.25)
	for i in 13:
		var x := (i-6)*0.25
		var at := Vector3(x,x*x*0.112-0.22,0)
		if i<12:
			var cord := _panel(garland,at+Vector3(0.125,0.028*(x+0.125),0),Vector3(0.265,0.014,0.014),"6f5649")
			cord.rotation.z = 0.224*(x+0.125)
		var bead := SphereMesh.new()
		bead.radius = 0.042
		bead.height = 0.114
		var light := _material("fff0c5",4)
		_mesh(garland,bead,at-Vector3.UP*0.055,light).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	keepsakes["garland"] = garland
	var boat := Node3D.new()
	add_child(boat)
	boat.position = Vector3(-2.07,0.98,-4.36)
	for side in [-1,1]:
		_panel(boat,Vector3(side*0.064,0.03,0),Vector3(0.15,0.043,0.092),"ff9b76").rotation.z = 0.29*side
	_panel(boat,Vector3(0,0.088,0),Vector3(0.12,0.115,0.026),"ffe6b7").rotation.z = PI/4
	keepsakes["boat"] = boat
	var markers := Node3D.new()
	add_child(markers)
	markers.position = Vector3(-3.51,0.9,-3.98)
	for side in [-1,1]:
		_panel(markers,Vector3(0.077*side,0,0),Vector3(0.067,0.008,0.255),"fff2ce")
		_disc(markers,Vector3(0.077*side,0.008,0.076),0.024,0.008,"cc3441")
		_panel(markers,Vector3(0.077*side,0.012,0.054),Vector3(0.042,0.007,0.014),"53825f")
	keepsakes["markers"] = markers
	var flower_pot := Node3D.new()
	add_child(flower_pot)
	flower_pot.position = Vector3(2.75,0.785,2.12)
	_disc(flower_pot,Vector3.UP*0.09,0.089,0.18,"549fa7")
	for i in 3:
		var h := 0.39-i*0.05
		var x := (i-1)*0.07
		_disc(flower_pot,Vector3(x*0.5,h*0.5,0),0.008,h,"50825f").rotation.z = -x/h
		for p in 5:
			var petal := Vector3(0.04,0,0).rotated(Vector3.UP,p*TAU/5)
			_disc(flower_pot,Vector3(x,h,0)+petal,0.032,0.027,"fff0cc")
		_disc(flower_pot,Vector3(x,h+0.01,0),0.033,0.034,"e29339")
	keepsakes["flowers"] = flower_pot
	for item in keepsakes.values():
		item.hide()


func _window_crafts() -> void:
	add_child(_chime)
	_chime.position = Vector3(-2.49,2.47,-4.05)
	_disc(_chime,Vector3.DOWN*0.14,0.008,0.28,"ae6948")
	for i in 5:
		_disc(_chime,Vector3.DOWN*(0.28+i*0.037),0.08+sin(i*0.41)*0.094,0.04,
			["f2a045","70b6b2","3c999c","ffe6a0","277c82"][i])
	for i in 2:
		var knot := _tail if i else Node3D.new()
		_chime.add_child(knot)
		knot.position.y = -0.44
		_disc(knot,Vector3.DOWN*0.1,0.006,0.2,"c38242")
		_panel(knot,Vector3.DOWN*0.38,Vector3(0.112,0.36,0.012),"fff1ac" if i else "ff8262")
		for k in 3:
			_panel(knot,Vector3(0, -0.27-k*0.067, 0.009),Vector3(0.045,0.03,0.007),"bf4734" if i else "ffe4ac").rotation.z = k*0.45
	add_child(_pinwheel)
	_pinwheel.position = Vector3(-3.96,0.97,-4.29)
	_disc(_pinwheel,Vector3.UP*0.066,0.102,0.128,"e88d5a")
	_disc(_pinwheel,Vector3.UP*0.125,0.117,0.045,"ffd789")
	_disc(_pinwheel,Vector3.UP*0.335,0.013,0.52,"957353")
	_pinwheel.add_child(_rotor)
	_rotor.position = Vector3(0,0.608,0.039)
	for i in 4:
		var wing := Node3D.new()
		_rotor.add_child(wing)
		wing.rotation.z = i*PI*0.5
		_panel(wing,Vector3(-0.046,0.112,0),Vector3(0.118,0.218,0.015),["f77151","ffa53a","6cc1c1","fff2ae"][i]).rotation = Vector3(0,0.52,0.43)
	_disc(_rotor,Vector3(0,0,0.035),0.048,0.05,"f5b33c").rotation.x = PI/2


func breeze(delta: float) -> void:
	if not _chime.visible:
		return
	_wind += delta
	_chime.rotation.z = sin(_wind*2.2)*0.09+sin(_wind*3.74)*0.064
	_tail.rotation.z = 0.38+sin(_wind*3.15)*0.16
	_rotor.rotation.z -= delta*(1.64+1.44*sin(_wind*1.1))


func set_sleeping(index: int, value: bool) -> void:
	covers[index].visible = value
	if index==1:
		_quilt.visible = not value


func show_stories(memory: Memory) -> void:
	_chime.visible = memory.stories.seen.has("bell")
	_tail.visible = memory.stories.seen.has("ribbons")
	_pinwheel.visible = memory.stories.seen.has("mill")
	_music_mark.visible = memory.stories.seen.has("encore")
	_rest_mark.visible = not _music_mark.visible
	for prop in keepsakes:
		keepsakes[prop].visible = memory.stories.seen.has(memory.stories.PROPS[prop])


func apply_memory(memory: Memory) -> void:
	house.sync(memory.house)
	covered.visible = memory.has_plate()
	show_stories(memory)
	_bookmark.visible = memory.page>0
	_bookmark.position.y = 0.898
	_watering.hide()
	_infusion.visible = memory.flavour==1
	_infusion.position.y = 0.96
	_infusion.rotation.x = 0.0
	var liquid := guest_cup.get_child(1) as MeshInstance3D
	var mat := liquid.mesh.surface_get_material(0) as StandardMaterial3D
	mat.albedo_color = Color(["954429","ca752b","efaa40"][maxi(0,memory.flavour)])
	_petals = mini(5,memory.counts[3]*2)
	for i in _blooms.size():
		_blooms[i].visible = i<_petals
		_blooms[i].scale = Vector3.ONE
	work_on("fold",1.0 if memory.done("fold") else 0.0)


func work_on(task: String, progress: float, grip := Vector3.ZERO, taste := -1) -> void:
	var t := smoothstep(0.0,1.0,progress)
	match task:
		"fold":
			_quilt.rotation.y = (1.0-t)*0.17
			_quilt.scale = Vector3(1.0-0.09*t,1.0+0.87*t,1.0-0.62*t)
			_quilt.position.y = 0.61+t*0.035+sin(t*PI)*0.21
			_quilt.position.z = -2.74+t*0.25
		"water":
			_watering.show()
			_watering.rotation.z = sin(t*PI)*0.47
			_watering.global_position = grip-_watering.basis*Vector3(0.158,0,-0.11)
			var spout := _watering.to_global(Vector3(-0.185,0.055,0.22))
			for i in _drops.size():
				var drop := _drops[i]
				drop.visible = t>0.06 and t<0.94
				var f := fposmod(progress*3.8+i*0.1,1.0)
				drop.global_position = spout.lerp(Vector3(-5.66+0.038*sin(i*14.0),0.37,3.89),f*f)
			for i in range(_petals,mini(_petals+2,5)):
				_blooms[i].show()
				_blooms[i].scale = Vector3.ONE*maxf(0.02,t)
		"tea":
			_infusion.visible = taste==1
			_infusion.position.y = 0.96+0.27*sin(t*PI)
			_infusion.rotation.x = -0.9*sin(t*PI)
		"read":
			_bookmark.visible = true
			_bookmark.position.y = 0.898+0.11*sin(t*PI)


func _lighting(i: int) -> void:
	var sources := [Vector3(-1.68,1.30,-3.86),Vector3(4.42,1.0,-4.03),
		Vector3(-4.95,1.32,0.58),Vector3(2.75,2.1,2.33)]
	var at: Vector3 = sources[i]
	var shade := StandardMaterial3D.new()
	shade.albedo_color = Color("ffdfad")
	shade.emission_enabled = true
	shade.emission = Color("ffc478")
	shades.append(shade)
	if i==0 or i==2:
		var lamp := _item("floor_lamp",at.x,at.z,0,Vector3(0.46,1.55,0.46),"lamp%d" % i)
		for part: MeshInstance3D in lamp.find_children("*","MeshInstance3D",true,false):
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for index in part.mesh.get_surface_count():
				if part.get_active_material(index).resource_name in ["Natural flax shade","Shade lining","Frosted warm glass"]:
					part.set_surface_override_material(index,shade)
	else:
		var pendant := i==3
		var shell := CylinderMesh.new()
		shell.top_radius = 0.16 if pendant else 0.1
		shell.bottom_radius = 0.30 if pendant else 0.18
		shell.height = 0.23
		var mount := self as Node3D
		if pendant:
			add_child(pendant_fixture)
			mount = pendant_fixture
		_mesh(mount,shell,at,shade).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_disc(mount,at+Vector3(0,0.46 if pendant else -0.23,0),0.021,0.78 if pendant else 0.48,TRIM).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not pendant:
			_disc(self,at-Vector3.UP*0.46,0.12,0.04,TRIM)
	var lamp_light := OmniLight3D.new()
	lamp_light.position = at + (Vector3.DOWN*0.19 if i==3 else Vector3(0.0,0.04,0.0))
	lamp_light.light_color = Color("ffbb71")
	lamp_light.omni_range = 4.5
	lamp_light.omni_attenuation = 1.05
	lamp_light.light_specular = 0.14
	lamp_light.light_energy = 0.0
	lamp_light.shadow_enabled = true
	lamp_light.shadow_bias = 0.045
	lamp_light.shadow_normal_bias = 0.55
	lamp_light.shadow_blur = 1.15
	add_child(lamp_light)
	lamps.append(lamp_light)
