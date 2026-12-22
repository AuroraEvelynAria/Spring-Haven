extends RefCounted

## 细节都附在所属的家具上。挪餐桌时面包屑一起走，小圆几收回时书回茶几。
const Household := preload("res://scenes/SharedHome/HomeHousehold.gd")
var plan: Node3D
var linen := Node3D.new()
var folded := Node3D.new()
var washer := Node3D.new()
var drum := Node3D.new()
var crumbs := Node3D.new()
var pages := Node3D.new()
var open_book := Node3D.new()
var closed_book := Node3D.new()
var _leaf := Node3D.new()
var _cover := Node3D.new()
var bundle := Node3D.new()
var broom := Node3D.new()
var pan := Node3D.new()
var grocery := Node3D.new()
var _t := 0.0


func _piece(parent: Node3D, at: Vector3, size: Vector3, color: String) -> MeshInstance3D:
	return plan._panel(parent,at,size,color)


func build(room: Node3D) -> void:
	plan = room
	plan.stations["fridge"] = [Vector3(4.67,0,1.56),Vector3(4.44,1,1.03)]
	plan.stations["washer"] = [Vector3(4.90,0,3.64),Vector3(5.56,0.60,3.80)]
	plan.stations["nook"] = plan.stations.east
	_machine()
	_clothing()
	_reading()
	_kitchen()
	plan.add_child(bundle)
	plan.add_child(broom)
	plan.dining.add_child(pan)
	pan.position = plan.TABLE+Vector3(-0.94,0.025,0.43)
	_piece(pan,Vector3.ZERO,Vector3(0.282,0.019,0.179),"4c9891")
	_piece(pan,Vector3(0,0.034,0.083),Vector3(0.283,0.064,0.016),"6fb4a8")
	_piece(pan,Vector3(0,0.044,0.162),Vector3(0.059,0.035,0.16),"a96438")
	pan.hide()
	plan.add_child(grocery)
	_piece(grocery,Vector3.ZERO,Vector3(0.43,0.116,0.23),"8bb2a3")
	for i in 6:
		var egg := SphereMesh.new()
		egg.radius = 0.05
		egg.height = 0.146
		plan._mesh(grocery,egg,Vector3(-0.13+i%3*0.13,0.064,-0.056+floori(i/3.0)*0.112),plan._material("fff3cc" if i%2 else "f9b373"))
	grocery.hide()
	bundle.hide()
	broom.hide()
	for i in 3:
		_piece(bundle,Vector3(0,i*0.058,0),Vector3(0.41-i*0.025,0.063,0.245),["539999","ffd598","e98162"][i])
	_piece(broom,Vector3(0,0.64,0),Vector3(0.031,1.19,0.031),"b97844")
	_piece(broom,Vector3(0,0.105,0),Vector3(0.33,0.07,0.074),"599c8c")
	for j in 12:
		_piece(broom,Vector3(j*0.028-0.152,0.047,0),Vector3(0.026,0.09,0.068),"e8b265" if j%2 else "f3d798")


func _machine() -> void:
	plan.add_child(washer)
	washer.position = Vector3(5.44,0.43,3.87)
	washer.rotation.y = -PI/2
	_piece(washer,Vector3.ZERO,Vector3(0.65,0.82,0.04),"f9f2df")
	_piece(washer,Vector3(0,0.29,0.025),Vector3(0.60,0.15,0.02),"9ebeb3")
	for i in 3:
		plan._disc(washer,Vector3(-0.2+0.081*i,0.29,0.05),0.026,0.02,"de774f" if i==0 else "fffce8").rotation.x = PI/2
	plan._disc(washer,Vector3(0.2,0.29,0.04),0.061,0.035,"fff5da").rotation.x = PI/2
	washer.add_child(drum)
	drum.position = Vector3(0,-0.086,0.05)
	for i in 3:
		plan._disc(drum,Vector3(0,0,i*0.019),[0.262,0.232,0.191][i],0.026,["72a59a","fcf3dd","426375"][i]).rotation.x = PI/2
	for i in 5:
		var at := Vector3(0.10,0,0.058).rotated(Vector3.BACK,1.257*i)
		plan._disc(drum,at,0.052+i*0.006,0.013,["86bacc","fceac9","5e9893","80b4b0","f1a384"][i]).rotation.x = PI/2


func _clothing() -> void:
	plan.add_child(linen)
	linen.position = Vector3(2.87,2.23,-4.035)
	_piece(linen,Vector3.ZERO,Vector3(2.05,0.015,0.014),"a07b5e")
	for i in 2:
		var shirt := Node3D.new()
		linen.add_child(shirt)
		shirt.position.x = -0.376 if i==0 else 0.376
		var color := "57b1a9" if i==0 else "ed875c"
		_piece(shirt,Vector3(0,-0.334,0),Vector3(0.476,0.637,0.053),color)
		_piece(shirt,Vector3(0,-0.088,0.031),Vector3(0.031,0.14,0.009),"fff3cc")
		_piece(shirt,Vector3(0,-0.027,0.03),Vector3(0.172,0.046,0.014),"fff3cc")
		for side in [-1,1]:
			_piece(shirt,Vector3(0.29*side,-0.135,0),Vector3(0.19,0.264,0.05),color).rotation.z = 0.29*side
			_piece(shirt,Vector3(0.17*side,-0.009,0.034),Vector3(0.035,0.11,0.04),"ddb052")
		for j in 3:
			_piece(shirt,Vector3(0,-0.49-j*0.06,0.029),Vector3(0.477,0.022,0.009),"fff3cc")
	plan.add_child(folded)
	folded.position = Vector3(3.19,0.644,-2.49)
	for i in 2:
		_piece(folded,Vector3(0,0.07*i,0),Vector3(0.52,0.072,0.32),"ed875c" if i==0 else "57b1a9")
		_piece(folded,Vector3(0,0.07*i,0.161),Vector3(0.51,0.021,0.003),"ffefcf")


func _reading() -> void:
	plan.add_child(pages)
	pages.add_child(open_book)
	pages.add_child(closed_book)
	open_book.add_child(_cover)
	open_book.add_child(_leaf)
	_piece(_leaf,Vector3.ZERO,Vector3(0.044,0.005,0.093),"ce4735").rotation.y = 0.37
	_piece(_leaf,Vector3(0,0.004,0),Vector3(0.005,0.002,0.113),"ffae60").rotation.y = 0.37
	_leaf.hide()
	for side in [-1,1]:
		var half := _cover if side<0 else open_book
		_piece(half,Vector3(side*0.089,0.012,0),Vector3(0.18,0.018,0.223),"498086")
		_piece(half,Vector3(side*0.083,0.031,0),Vector3(0.163,0.026,0.211),"fff1c8").rotation.z = side*0.073
		for n in 5:
			_piece(half,Vector3(side*0.087,0.048,-0.058+n*0.026),Vector3(0.104,0.003,0.005),"907665").rotation.z = side*0.073
	_piece(closed_book,Vector3(0,0.029,0),Vector3(0.181,0.04,0.21),"fff3cb")
	for y in [0.006,0.052]:
		_piece(closed_book,Vector3(0,y,0),Vector3(0.188,0.01,0.224),"498086")
	_piece(closed_book,Vector3(0,0.06,-0.017),Vector3(0.105,0.006,0.07),"eecb83")
	_piece(closed_book,Vector3(0.045,0.04,0.13),Vector3(0.034,0.007,0.082),"e44a34").rotation.y = 0.43


func book_place() -> void:
	var table: Node3D = plan.movable.endtable.item
	var on_side: bool = table.visible and plan.stations.nook[1].is_equal_approx(table.position+Vector3.UP*0.54)
	pages.position = table.position+Vector3.UP*0.523 if on_side else Vector3(-3.11,0.428,1.91)
	pages.rotation.y = -0.19 if on_side else 0
	pages.scale = Vector3.ONE*(1.0 if on_side else 0.73)


func _kitchen() -> void:
	plan.dining.add_child(crumbs)
	crumbs.position = plan.TABLE+Vector3(-1.00,0.009,0.13)
	for i in 15:
		var p := Vector3(cos(i*7.7)*0.15,0,sin(i*5.0)*0.23)
		plan._disc(crumbs,p,0.012+0.005*(i%4),0.01,"f0b458" if i%2 else "94572f")


func sync(house: Household) -> void:
	for shirt in linen.get_children():
		shirt.show()
	for crumb in crumbs.get_children():
		crumb.show()
	pan.hide()
	grocery.hide()
	linen.visible = house.hanging()
	folded.visible = house.last.has("gather") and not linen.visible and not house.washed()
	pages.visible = house.last.has("novel")
	_leaf.hide()
	_cover.transform = Transform3D.IDENTITY
	open_book.position.x = 0
	open_book.visible = house.reading()
	closed_book.visible = not house.reading()
	crumbs.visible = house.crumbs()
	plan.fridge.stock(house)
	book_place()


func working(id: String, seconds: float, helped: bool, doll: Node3D) -> void:
	if id=="mark" and seconds>0:
		var at := pages.global_position
		var toward: Vector3 = plan.stations.nook[0]-at
		toward.y = 0
		var lean := smoothstep(0.16,1.52,seconds)*(1.0-smoothstep(3.16,4.0,seconds))
		var stand := at+toward.normalized()*0.492
		stand.y = 0
		doll.work_at(stand,at,lean,0.74)
		doll.reach_to(0,at+Vector3(0.052,0.07,0.054),lean)
		doll.reach_to(1,at+Vector3(-0.088,0.074,-0.037),lean)
		var place := smoothstep(0.62,1.88,seconds)
		_leaf.visible = seconds>0.42
		_leaf.position = open_book.to_local(doll.watering_grip()).lerp(Vector3(0.116,0.058,0.091),place)
		var shut := smoothstep(2.2,3.78,seconds)
		_cover.rotation.z = -PI*shut
		_cover.position.y = 0.106*shut
		open_book.position.x = -0.089*shut
	elif id=="sweep":
		pan.visible = helped
		for i in crumbs.get_child_count():
			crumbs.get_child(i).visible = seconds<(0.55+i*0.225)
	elif id=="air" and seconds>0.0:
		linen.visible = seconds>1.25
		linen.get_child(1).visible = seconds>1.25
		linen.get_child(2).visible = seconds>2.72
		folded.hide()
	elif id=="gather":
		linen.get_child(2).visible = seconds<1.0
		linen.get_child(1).visible = seconds<1.92
		linen.visible = seconds<2.3
	elif id=="supply":
		grocery.visible = seconds<3.45
		grocery.global_transform = Transform3D(doll.global_basis.orthonormalized(),doll.to_global(Vector3(0,1.174,0.482)))
		plan.fridge.supplying(seconds,grocery)
		if grocery.visible:
			doll.support(grocery,Vector3(0.16,-0.098,-0.065),1.0-smoothstep(1.21,1.86,seconds))


func animate(delta: float, washing: bool) -> void:
	_t += delta
	if washing:
		drum.rotation.z += delta*6.5
	if linen.visible:
		for i in 2:
			linen.get_child(i+1).rotation.x = sin(_t*2.3+0.7*i)*0.115
