extends Node3D

## 所有食物和门板在同一个局部坐标系里。开门角度只影响外观，导航仍以箱体为界。
const INSIDE := 1 << 10
const House := preload("res://scenes/SharedHome/HomeHousehold.gd")
const AT := Vector3(4.39,0,0.55)
const SHELL := "aad0bc"
const ENAMEL := "e7f0d5"
const IVORY := "fff2da"
var doors: Array[Node3D] = []
var eggs: Array[Node3D] = []
var bread: Array[Node3D] = []
var glow := OmniLight3D.new()
var fraction := 0.0
var _plan: Node3D
var _eggs := 0
var _bread := 0


func _box(parent: Node3D, at: Vector3, size: Vector3, tint: String) -> MeshInstance3D:
	return _plan._panel(parent,at,size,tint)


func _oval(parent: Node3D, at: Vector3, size: Vector3, tint: String) -> MeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 16
	ball.rings = 8
	var part: MeshInstance3D = _plan._mesh(parent,ball,at,_plan._material(tint))
	part.scale = size
	return part


func build(room: Node3D) -> void:
	_plan = room
	room.add_child(self)
	position = AT
	_box(self,Vector3(0,1,-0.35),Vector3(0.95,2,0.08),SHELL)
	_box(self,Vector3(0,1,-0.296),Vector3(0.87,1.88,0.033),"d5ebdf")
	for y in [0.055,1.953]:
		_box(self,Vector3(0,y,0),Vector3(0.95,0.094,0.78),SHELL)
	for side in [-1,1]:
		_box(self,Vector3(0.45*side,1.0,0),Vector3(0.05,1.88,0.78),SHELL)
		var hinge := Node3D.new()
		add_child(hinge)
		doors.append(hinge)
		hinge.position = Vector3(0.473*side,0,0.396)
		_box(hinge,Vector3(-side*0.235,1,0.021),Vector3(0.462,1.938,0.064),ENAMEL)
		_box(hinge,Vector3(-side*0.235,1,-0.019),Vector3(0.403,1.846,0.025),"bedacf")
		_box(hinge,Vector3(-side*0.391,1.07,0.103),Vector3(0.038,0.38,0.045),"a46137")
		for yy in [0.901,1.239]:
			_box(hinge,Vector3(-side*0.391,yy,0.067),Vector3(0.041,0.04,0.077),"c58146")
		for yy in [0.38,0.83,1.39]:
			_box(hinge,Vector3(-side*0.23,yy,-0.095),Vector3(0.37,0.025,0.13),IVORY)
			_box(hinge,Vector3(-side*0.23,yy+0.047,-0.151),Vector3(0.37,0.081,0.028),"94b9ad")
	for y in [0.51,0.90,1.245,1.595]:
		_box(self,Vector3(0,y,0.006),Vector3(0.852,0.025,0.558),"e8f4e8")
		_box(self,Vector3(0,y,0.292),Vector3(0.848,0.038,0.033),"75a99d")
	_box(self,Vector3(0,1.872,0.12),Vector3(0.62,0.035,0.19),"fffbd6")
	add_child(glow)
	glow.position = Vector3(0,1.28,0.51)
	glow.layers |= INSIDE
	glow.light_cull_mask = INSIDE
	glow.light_color = Color("fff0d4")
	glow.omni_range = 1.58
	glow.omni_attenuation = 1.1
	glow.light_specular = 0.1
	glow.light_energy = 0
	glow.hide()
	_food()
	_bottles()
	_angle(0)


func _food() -> void:
	_box(self,Vector3(0,0.972,0.09),Vector3(0.77,0.114,0.344),"78afa4")
	_box(self,Vector3(0,1.048,-0.047),Vector3(0.75,0.112,0.143),"8bb5a3")
	for level in 3:
		_box(self,Vector3(0,1.260+level*0.012,0.207-0.079*level),Vector3(0.775,0.018+level*0.024,0.077),"e3be8b")
	for k in 9:
		var egg := Node3D.new()
		add_child(egg)
		eggs.append(egg)
		if k<5:
			egg.position = Vector3((k-2)*0.137,1.046,0.18)
		else:
			egg.position = Vector3((k-6.5)*0.137,1.098,-0.049)
		_oval(egg,Vector3.ZERO,Vector3(0.13,0.169,0.129),"f9bf89" if k%2 else "fff0cf")
		var slice := Node3D.new()
		add_child(slice)
		bread.append(slice)
		var level := k%3
		var group := floori(k/3.0)
		slice.position = Vector3((group-1)*0.261-0.023*level+0.026,1.269+0.026*level,0.207-0.079*level)
		slice.rotation.x = -0.095
		slice.rotation.z = 0.03*(level-1)
		slice.scale = Vector3.ONE*0.925
		for i in 2:
			var crust := "bd6f32" if i==0 else "ffe3a1"
			var z := i*0.009
			_box(slice,Vector3(0,0.078,z),Vector3(0.185-0.034*i,0.159-0.031*i,0.057),crust)
			for side in [-1,1]:
				_oval(slice,Vector3(0.046*side,0.154,z),Vector3(0.137-0.035*i,0.131-0.033*i,0.061),crust)
		for j in 4:
			_oval(slice,Vector3(sin(j*4.1)*0.051,0.049+0.033*j,0.039),Vector3(0.012,0.011,0.006),"e2ae62")
	_box(self,Vector3(0,0.207,0.03),Vector3(0.798,0.18,0.52),"95c5ae")
	for i in 7:
		_oval(self,Vector3(-0.30+0.10*i,0.321+0.02*sin(i),0.16-0.068*(i%2)),Vector3(0.167,0.17,0.176),["ea6a49","f1a641","8bb04e"][i%3])
		_oval(self,Vector3(-0.30+0.1*i,0.401+0.02*sin(i),0.16-0.068*(i%2)),Vector3(0.083,0.028,0.024),"4f884a")
	_box(self,Vector3(0,0.303,0.299),Vector3(0.798,0.073,0.021),IVORY)


func _bottles() -> void:
	for j in 3:
		var at := Vector3((j-1)*0.247,0.52,0.12)
		_plan._disc(self,at+Vector3.UP*0.13,0.097,0.252,["b54242","eaa245","7ca444"][j])
		_plan._disc(self,at+Vector3.UP*0.135,0.099,0.118,IVORY)
		_plan._disc(self,at+Vector3.UP*0.268,0.103,0.039,["df5842","efad37","92bd63"][j])
		_oval(self,at+Vector3(0,0.13,0.102),Vector3(0.058,0.067,0.012),["bc313b","ed9f33","729a54"][j])
	for k in 3:
		var x := 0.233*(k-1)
		_box(self,Vector3(x,1.722,0.08),Vector3(0.157,0.22,0.159),IVORY)
		_box(self,Vector3(x,1.718,0.08),Vector3(0.159,0.107,0.162),["68a89a","e3976c","7ca7cc"][k])
		_box(self,Vector3(x,1.841,0.08),Vector3(0.158,0.022,0.16),"e8cca1")
	for s in 2:
		for k in 2:
			var x := (1-2*s)*(0.157+0.134*k)
			var at := Vector3(x,0.841,-0.102)
			_plan._disc(doors[s],at+Vector3.UP*0.13,0.048,0.258,"e6a04a" if k==0 else "c26554")
			_plan._disc(doors[s],at+Vector3.UP*0.14,0.049,0.094,IVORY)
			_plan._disc(doors[s],at+Vector3.UP*0.286,0.03,0.06,"4d8172")


func inspection_layer() -> void:
	for part: MeshInstance3D in find_children("*","MeshInstance3D",true,false):
		part.layers |= INSIDE


func stock(house: House) -> void:
	_eggs = house.eggs
	_bread = house.bread
	_display(_eggs,_bread)


func _display(egg_count: int, slices: int) -> void:
	for i in 9:
		eggs[i].visible = i<egg_count
		bread[i].visible = i<slices


func _angle(amount: float) -> void:
	fraction = amount
	for i in 2:
		doors[i].rotation.y = (i*2-1)*smoothstep(0,1,amount)*2.28
	glow.visible = amount>0.04
	glow.light_energy = 0.05*smoothstep(0.03,0.45,amount)


func step(delta: float, opened: bool) -> void:
	var target := 1.0 if opened else 0.0
	if fraction!=target:
		_angle(move_toward(fraction,target,delta*1.7))


func supplying(seconds: float, carton: Node3D) -> void:
	if seconds>1.0 and seconds<2.5:
		var transform_at := Transform3D(Basis.IDENTITY,to_global(Vector3(0,0.972,0.095)))
		carton.global_transform = carton.global_transform.interpolate_with(transform_at,smoothstep(1.0,2.5,seconds))
	carton.visible = seconds<2.5
	_display(9 if seconds>=2.5 else _eggs,9 if seconds>=3.0 else _bread)


func picked(camera: Camera3D, screen: Vector2) -> bool:
	var box := AABB(Vector3(-0.48,0,-0.39),Vector3(0.96,2,0.9))
	var ray := camera.project_ray_normal(screen)
	var origin := camera.project_ray_origin(screen)
	return box.intersects_ray(to_local(origin),ray)!=null
