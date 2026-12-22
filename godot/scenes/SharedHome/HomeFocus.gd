extends RefCounted

## 只用家具实际碰撞体选取目标。桌面的突出物、灯罩只参与选取，不会挡路。
const Plan := preload("res://scenes/SharedHome/HomePlan.gd")
const Catalog := preload("res://scenes/SharedHome/HomeCatalog.gd")
const TOUCH := 1 << 10
const REACH := 2.68
const SEATS := ["rattan_chair","lounge_chair","round_pouf","sofa"]
const NAMES := {"rattan_chair":"藤椅","lounge_chair":"扶手椅","round_pouf":"圆凳","sofa":"沙发"}


static func setup(plan: Plan) -> void:
	_pad(plan,"writing_desk",Vector3(-3.1,0.93,-4),Vector3(0.94,0.35,0.38))
	_pad(plan.pendant_fixture,"pendant",Vector3(2.75,2.11,2.33),Vector3(0.54,0.32,0.54))
	_pad(plan,"bed_light",Vector3(4.42,0.81,-4.03),Vector3(0.34,0.66,0.34))
	_pad(plan,"record",Vector3(-2.96,0.82,4.06),Vector3(0.74,0.27,0.44))
	_pad(plan,"counter",Vector3(5.8,1.08,2.56),Vector3(0.52,0.36,1.47))
	_pad(plan,"counter",Vector3(5.83,0.95,1.2),Vector3(0.55,0.10,0.78))
	_pad(plan,"counter",Vector3(5.44,0.43,3.87),Vector3(0.26,0.83,0.65))


static func _pad(parent: Node3D, id: String, at: Vector3, extent: Vector3) -> void:
	var area := Area3D.new()
	area.set_meta("home_target",id)
	area.collision_layer = TOUCH
	area.collision_mask = 0
	area.monitoring = false
	area.position = at
	var hit := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = extent
	hit.shape = shape
	area.add_child(hit)
	parent.add_child(area)


static func pick(home: Node3D) -> Dictionary:
	if not home.player or home.life.paused or home.editor.visible or home.hud.journal.visible or home.pantry.visible:
		return {}
	if home.breakfast.joined or home.together.active():
		return {}
	if home.seat:
		return {"action":"rise","hint":"起身"}
	var cam := home.get_viewport().get_camera_3d()
	var eye := cam.global_position
	var space := home.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(eye,eye-cam.global_basis.z*REACH,1|TOUCH)
	query.collide_with_areas = true
	var hit := space.intersect_ray(query)
	var who: int = home.nearby()
	if who>=0:
		var target: Vector3 = home.life.agents[who].position+Vector3.UP*1.12
		# 视线正对同伴时，她挡在身后的家具之前。
		if hit.is_empty() or (eye.distance_to(target)<eye.distance_to(hit.position)+0.24 and -cam.global_basis.z.dot((target-eye).normalized())>0.936):
			return {"action":"greet","hint":"和"+home.life.NAMES[who]+"打招呼","index":who}
	if not hit.is_empty() and not hit.collider.has_meta("home_target") and absf(hit.normal.y)<0.5:
		return {}
	if hit.is_empty() or not hit.collider.has_meta("home_target"):
		# 只在准星没有点到家具时放宽一点角度，每根射线仍会被墙截住。
		for delta in [Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT,Vector2.UP]:
			query.to = eye+cam.global_basis*Vector3(delta.x*0.067,-delta.y*0.067,-1).normalized()*REACH
			var side := space.intersect_ray(query)
			if not side.is_empty() and side.collider.has_meta("home_target"):
				hit = side
				break
	if hit.is_empty() or not hit.collider.has_meta("home_target"):
		return {}
	var body: Node3D = hit.collider
	var id: String = body.get_meta("home_target")
	var key: String = body.get_meta("home_key","")
	var item := describe(home,id,key,body,hit.position)
	if not item.is_empty():
		item["body"] = body
	return item


static func describe(home: Node3D, id: String, key: String, body: Node3D, point: Vector3) -> Dictionary:
	var dining: bool = body.get_parent()==home.plan.dining
	if id=="sofa" and home.life.moment.active():
		return {}
	if id in SEATS:
		if dining and home.breakfast.active():
			return {"action":"join","hint":"加入早餐"}
		var label: String = Catalog.TITLES.get(key,NAMES[id])
		return {"action":"sit","hint":"坐到"+label+"上"}
	match id:
		"table":
			if home.breakfast.active():
				return {"action":"join","hint":"加入早餐"}
			if home.memory.has_plate():
				return {"action":"plate","hint":"吃留给你的早餐"}
			return {"action":"diary","index":4,"hint":"在餐桌旁翻家务簿"}
		"coffee_table":
			return {"action":"sit","hint":"在茶几旁坐下"} if home.can_sit() else {"action":"tea","hint":"约她去泡茶"}
		"floor_lamp","bed_light","pendant":
			var index := 3 if id=="pendant" else (1 if id=="bed_light" else int(key.right(1)))
			return {"action":"light","index":index,"hint":"调节灯光"}
		"sideboard","record":
			if key=="cabinet":
				return {"action":"diary","index":3,"hint":"看看她们留下的信"}
			return {"action":"record","hint":"收起唱片" if home.life.guest_record else "放一张唱片"}
		"writing_desk","open_bookcase","round_side_table":
			return {"action":"read","hint":"邀她去窗边读书"}
		"single_bed":
			return {"action":"fold","hint":"一起叠毯子"}
		"ceramic_planter":
			return {"action":"water","hint":"一起照料客厅的小花"}
		"nightstand":
			return {"action":"diary","index":1,"hint":"翻开小家手记"}
		"wardrobe_carcass":
			return {"action":"diary","index":4,"hint":"查看洗晒记录"}
		"fridge":
			if home.pantry.in_reach():
				return {"action":"fridge","hint":"打开冰箱"}
			return {}
		"counter":
			if point.z>3.45:
				if home.life.chores.job=="wash" and not home.life.chores.helped:
					return {"action":"help","hint":"帮忙分衣服"}
				return {"action":"diary","index":4,"hint":"查看洗衣进度"}
			if point.z>2.63:
				return {"action":"tea","hint":"一起泡茶"}
			if home.breakfast.active():
				return {"action":"join","hint":"加入早餐"}
			if point.z>1.73:
				if home.life.chores.job=="rinse":
					return {"action":"diary","index":4,"hint":"查看家务簿"} if home.life.chores.helped else {"action":"help","hint":"帮忙递干布"}
				return {"action":"tap","hint":"关上水龙头" if home.plan.faucet.visible else "打开水龙头"}
			return {"action":"diary","index":4,"hint":"查看食材和家务"}
	return {}
