extends RefCounted

## 坐标以厘米保存，朝向是相对原始模型的四分之一圈数。餐桌和两把椅子共用一个锚点。
const Plan := preload("res://scenes/SharedHome/HomePlan.gd")
const Catalog := preload("res://scenes/SharedHome/HomeCatalog.gd")
const TITLES := Catalog.TITLES
const AISLES := [Vector3(-1.39,0,2.97),Vector3(-2.94,0,2.94),Vector3(-1.06,0,3.42),
	Vector3(-1.43,0,0),Vector3(1.43,0,0),Vector3(0,0,-1.91),Vector3(0,0,1.91)]
const FLOOR := Rect2(-6.19,-4.39,12.38,8.78)
var plan: Plan
var _bodies: Array[Node] = []
var blocked_at := Vector3.INF


func setup(room: Plan) -> void:
	plan = room
	for body in plan.find_children("*","StaticBody3D",true,false):
		if body.global_position.y>0 and body.global_position.y<2:
			_bodies.append(body)


func origin(key: String) -> Vector3:
	return Plan.TABLE+Plan.OFFSETS[plan.layout] if key=="table" else plan.movable[key].origin


func center(key: String) -> Vector3:
	return plan.table_at() if key=="table" else plan.movable[key].item.position


func pose(key: String) -> Array:
	var point := center(key)
	var turn := 0
	if key!="table":
		var entry: Dictionary = plan.movable[key]
		turn = posmod(roundi((entry.item.rotation_degrees.y-entry.yaw)/90.0),4)
	return [roundi(point.x*100),roundi(point.z*100),turn]


func move(key: String, placement: Array) -> void:
	var point := Vector3(placement[0]*0.01,0,placement[1]*0.01)
	if key=="table":
		plan.set_layout(plan.layout,point-Plan.TABLE)
		update_nook()
		return
	var entry: Dictionary = plan.movable[key]
	entry.item.position = point
	entry.item.rotation_degrees.y = entry.yaw+90*placement[2]
	if key.begins_with("lamp"):
		var light := plan.lamps[int(key.right(1))]
		light.position = point+Vector3.UP*light.position.y
	update_nook()


func update_nook() -> void:
	plan.stations.nook = plan.stations.east
	if is_out("endtable"):
		var at := center("endtable")
		for axis in [Vector3.BACK,Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD]:
			var spot: Vector3 = at+axis*0.79
			if Plan.room_at(spot)!=Plan.room_at(at):
				continue
			var clear := true
			for body in _bodies:
				if body.collision_layer!=0 and _rect(body).grow(0.43).has_point(Vector2(spot.x,spot.z)):
					clear = false
					break
			if clear:
				plan.stations.nook = [spot,at+Vector3.UP*0.54]
				break
	plan.house.book_place()


func is_out(key: String) -> bool:
	return key=="table" or plan.movable[key].item.visible


func palette(key: String) -> int:
	return 0 if key=="table" else plan.movable[key].color


func apply(poses: Dictionary) -> void:
	for key in TITLES:
		var point := origin(key)
		var value: Array = poses.get(key,[roundi(point.x*100),roundi(point.z*100),0])
		move(key,value)
		if key not in Catalog.FIXED:
			Catalog.set_out(plan.movable[key],value[4]==1 if value.size()>3 else (key in poses or key not in Catalog.STOCK))
			Catalog.dye(plan.movable[key],int(value[3]) if value.size()>3 else 0)
	update_nook()


func retrieve(key: String, people: Array) -> bool:
	if key in Catalog.FIXED or is_out(key):
		return false
	var saved := pose(key)
	Catalog.set_out(plan.movable[key],true)
	# 优先放回原处，原位被占时向四周找一个空位。
	for radius in 13:
		for n in maxi(1,radius*8):
			var offset := Vector2.RIGHT.rotated(TAU*n/maxi(1,radius*8))*float(radius)*0.20
			move(key,[saved[0]+roundi(offset.x*10)*10,saved[1]+roundi(offset.y*10)*10,saved[2]])
			if problem(key,people)=="":
				return true
	move(key,saved)
	Catalog.set_out(plan.movable[key],false)
	update_nook()
	return false


func snapshot() -> Dictionary:
	var changes := {}
	for key in TITLES:
		var place := pose(key)
		var moved: bool = not center(key).is_equal_approx(origin(key)) or place[2]!=0
		if palette(key)!=0 or is_out(key)==Catalog.STOCK.has(key) or (moved and not is_out(key)):
			place.append_array([palette(key),int(is_out(key))])
			changes[key] = place
		elif moved:
			changes[key] = place
	return changes


func _rect(body: StaticBody3D) -> Rect2:
	var shape := body.get_child(0) as CollisionShape3D
	var size: Vector3 = shape.shape.size
	var extent := (body.global_basis.x.abs()*size.x+body.global_basis.z.abs()*size.z)*0.5
	var pos := body.global_position
	return Rect2(pos.x-extent.x,pos.z-extent.z,extent.x*2,extent.z*2)


# 外接矩形交叠后，再沿两件家具各自的局部轴检查，允许斜放的椅子贴近书柜。
func _overlap(a: StaticBody3D, b: StaticBody3D) -> bool:
	var offset := a.global_position-b.global_position
	var first: Vector3 = a.get_child(0).shape.size*0.5
	var second: Vector3 = b.get_child(0).shape.size*0.5
	for axis: Vector3 in [a.global_basis.x,a.global_basis.z,b.global_basis.x,b.global_basis.z]:
		var width := first.dot((a.global_basis.inverse()*axis).abs())+second.dot((b.global_basis.inverse()*axis).abs())
		if absf(offset.dot(axis))>=width-0.0001:
			return false
	return true


func footprint(key: String) -> Rect2:
	if key!="table":
		return _rect(plan.movable[key].body)
	var p := plan.table_at()
	return Rect2(p.x-0.76,p.z-1.11,1.52,1.58)


func problem(key: String, people: Array) -> String:
	var area := footprint(key)
	var point := center(key)
	if not FLOOR.encloses(area):
		return "超出房间了"
	if key=="table":
		if absf(point.x-Plan.TABLE.x)>0.651 or point.z<2.32 or point.z>3.05:
			return "餐桌要留在餐厨的浅色框内"
	elif key.begins_with("lamp") and Plan.room_at(point)!=Plan.room_at(origin(key)):
		return "落地灯要留在原来的房间"
	for body: StaticBody3D in _bodies:
		if body.collision_layer==0:
			continue
		if (key=="table" and plan.dining.is_ancestor_of(body)) or (key!="table" and body==plan.movable[key].body):
			continue
		if area.intersects(_rect(body)) and (key=="table" or _overlap(plan.movable[key].body,body)):
			return "这里碰到墙或别的家具了"
	for actor in people:
		var at: Vector3 = actor.position
		if area.grow(0.34).has_point(Vector2(at.x,at.z)):
			return "等她们走开再搬吧"
	for stop in _stops():
		var p := Vector2(stop.x,stop.z)
		if area.grow(0.39).has_point(p):
			return "给走动和做事留点空间"
	return ""


func _stops() -> Array[Vector3]:
	var stops: Array[Vector3] = []
	for station in plan.stations.values():
		stops.append(station[0])
	stops.append_array(AISLES)
	return stops


func validate(poses: Dictionary, people: Array) -> String:
	for key in poses:
		if not TITLES.has(key) or (key=="table" and poses[key][2]!=0):
			return "有一件家具无法识别"
		if not is_out(key):
			continue
		var issue := problem(key,people)
		if issue!="":
			return TITLES[key]+" · "+issue
	return ""


# 用生活场景同一套网格参数试走。临时地图独立于当前路径，取消布置时不打断住户。
func reachable(mesh: NavigationMesh, people: Array) -> bool:
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh,source,plan.get_parent())
	NavigationServer3D.bake_from_source_geometry_data(mesh,source)
	if mesh.get_polygon_count()==0:
		return false
	var test_map := NavigationServer3D.map_create()
	var region := NavigationServer3D.region_create()
	NavigationServer3D.map_set_use_async_iterations(test_map,false)
	NavigationServer3D.region_set_use_async_iterations(region,false)
	NavigationServer3D.map_set_cell_size(test_map,mesh.cell_size)
	NavigationServer3D.map_set_cell_height(test_map,mesh.cell_height)
	NavigationServer3D.region_set_navigation_mesh(region,mesh)
	NavigationServer3D.region_set_map(region,test_map)
	NavigationServer3D.map_force_update(test_map)
	blocked_at = Vector3.INF
	var valid := true
	var stops := _stops()
	for actor in people:
		stops.append(actor.position)
	for stop in stops:
		var path := NavigationServer3D.map_get_path(test_map,AISLES[2],stop,true)
		if path.is_empty() or path[-1].distance_to(stop)>0.29:
			blocked_at = stop
			valid = false
			break
	NavigationServer3D.free_rid(region)
	NavigationServer3D.free_rid(test_map)
	return valid
