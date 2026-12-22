extends "res://scenes/IndoorRoom/RoomDoll.gd"

const Plan := preload("res://scenes/SharedHome/HomePlan.gd")

var _cups: Array[Node3D] = []
var _stride := 0.0
var _clock := 0.0
var _pace := 0.0
var _bed_time := 0.0
var _bed_pose := Transform3D.IDENTITY
var _standing := Transform3D.IDENTITY
var _bed_side := 0
var _bent := Node3D.new()
var _bite := Node3D.new()
var _sitting := false
var _glance := 0.0
var _yaw := 0.0
var _tired := 0.0
var _breath := 0.0
var _blink_due := 2.1
var _blink := 0.0
var _before_reach := {}
const Human := preload("res://scenes/SharedHome/HomeRig.gd")
var human: Human
var seat_weight := 0.0
var cushion_height := 0.491
var torso_turn := 0.0
var hand_goals := [Vector3.ZERO,Vector3.ZERO]
var grip_weight := [0.0,0.0]
var pointing := -1
var bend_angle := 0.0
var bite_amount := 0.0
var pickup_weight := 0.0
var pickup_point := Vector3.ZERO
var activity := "idle"


func setup(ling: bool) -> void:
	build_doll(ling)
	build_book()
	add_child(_bent)
	add_child(_bite)
	for side in [-1,1]:
		_ball(_bent,Vector3(0.19,0.18,0.38),Vector3(side*0.14,0.64,0.159),"344058")
		_ball(_bent,Vector3(0.16,0.43,0.165),Vector3(side*0.14,0.422,0.296),"e7ceae")
		_ball(_bent,Vector3(0.21,0.19,0.31),Vector3(side*0.14,0.205,0.349),"583544")
	_box(_bite,Vector3(0.114,0.048,0.104),Vector3.ZERO,"d79045")
	_box(_bite,Vector3(0.09,0.014,0.082),Vector3.UP*0.03,"ffe6ac")
	_bite.hide()
	_bent.hide()
	head.position.y = 1.84
	rotation.y = PI
	scale = Vector3.ONE * (0.73 if ling else 0.76)
	_standing = transform
	_bed_side = 0 if ling else 1
	_blink_due += _bed_side*1.26
	for sign_x in [-1, 1]:
		var cup := Plan.mug()
		cup.position = Vector3(sign_x*0.16, 1.38, 0.395)
		add_child(cup)
		_cups.append(cup)
	pose(0.0, 0.0, "idle")
	var directory := Human.directory()
	var model := preload("res://scripts/domain/ResidentProfiles.gd").asset("ling" if ling else "nai","model") if directory=="" else directory.path_join("ling.glb" if ling else "nai.glb")
	if model!="":
		var adapter := Human.new()
		add_child(adapter)
		if adapter.bind(model,1.39 if ling else 1.43):
			human = adapter
			for part in get_children():
				if part is MeshInstance3D:
					part.hide()
			head.hide()
			for group in [_bent,arms[0],arms[1],legs[0],legs[1]]:
				for part in group.get_children():
					part.hide()
			human.follow(self,0.0)
		else:
			adapter.free()
			push_warning("本机人形骨骼未就绪，继续使用布偶。")


# 与 RoomDoll 的手心球体共用坐标。动作由手臂带动物品，或由物品上的接触点带动手臂。
func palm(i: int) -> Vector3:
	return arms[i].to_global(Vector3(0.074*(1-2*i),0.224,0.32))


func watering_grip() -> Vector3:
	return palm(0)


func cup_grip(i: int) -> Vector3:
	return palm(i)+global_basis*Vector3(0,-0.075,0.092)


func support(item: Node3D, offset: Vector3, amount := 1.0) -> void:
	for i in 2:
		var at := offset
		at.x *= 2*i-1
		reach_to(i,item.to_global(at),amount)


# 茶几比手腕低，先屈膝俯身。给下一帧保留原来的摆臂姿势，避免反复拉长。
func reach_to(i: int, at: Vector3, weight: float) -> void:
	var arm := arms[i]
	if not _before_reach.has(i):
		_before_reach[i] = arm.basis
	var hand := to_local(palm(i))-arm.position
	var target := to_local(at)-arm.position
	if weight<=0.0 or target.length()<0.01:
		return
	var turn := Quaternion(hand.normalized(),target.normalized())
	var extension := clampf(target.length()/hand.length(),0.79,1.65)
	# 只沿伸手方向拉伸，避免拿到远处物品时整条袖子和手掌都变粗。
	var axis := hand.normalized()
	var stretch := lerpf(1.0,extension,weight)-1.0
	var along := Basis(Vector3.RIGHT+axis*(axis.x*stretch),
		Vector3.UP+axis*(axis.y*stretch),Vector3.BACK+axis*(axis.z*stretch))
	arm.basis = Basis(Quaternion.IDENTITY.slerp(turn,weight))*along*arm.basis


# 物品的接触点使用世界坐标。布偶调整袖子，骨架则直接用掌心解算。
func grasp(i: int, contact: Vector3, amount: float) -> void:
	hand_goals[i] = contact
	grip_weight[i] = clampf(amount,0.0,1.0)
	if grip_weight[i]>0.0 and not human:
		reach_to(i,contact,grip_weight[i])


func contact_point(i: int) -> Vector3:
	if human:
		return human.rig.to_global(human._at(human.SIDES[i]+"中指１"))
	return palm(i)


func face_anchor() -> Vector3:
	return human.rig.to_global(human._at("頭"))+Vector3.UP*0.05 if human else head.global_position


func focus_on(point: Vector3, amount: float) -> void:
	var eye := face_anchor()
	var aim := global_basis.orthonormalized().inverse()*(point-eye)
	if aim.length_squared()<0.001:
		return
	var yaw := clampf(atan2(aim.x,aim.z),-1.08,1.08)
	var tilt := clampf(atan2(-aim.y,Vector2(aim.x,aim.z).length()),-0.42,0.72)
	torso_turn = yaw*0.31*amount
	head.rotation.y = lerpf(head.rotation.y,yaw,amount)
	head.rotation.x = lerpf(head.rotation.x,tilt,amount)


func glance_at(point: Vector3) -> void:
	var toward := to_local(point)
	_yaw = clampf(atan2(toward.x,toward.z),-0.78,0.78)
	_glance = 1.55


func stretch() -> void:
	_tired = 2.65


func find_bookmark(seconds: float) -> void:
	var pause := smoothstep(0.04,0.61,seconds)*(1.0-smoothstep(1.25,2.04,seconds))
	head.rotation.z += 0.26*pause
	head.rotation.x += 0.13*pause
	book.rotation.x += 0.18*pause
	book.position.y += 0.05*pause
	var flip := smoothstep(1.88,2.78,seconds)
	page.visible = flip>0.0 and flip<1.0
	page.rotation.z = lerpf(0.24,PI-0.24,flip)


func pose(delta: float, speed: float, action: String) -> void:
	activity = action
	cushion_height = 0.491
	torso_turn = 0.0
	grip_weight.fill(0.0)
	pointing = -1
	seat_weight = 0.0
	bend_angle = 0.0
	bite_amount = 0.0
	pickup_weight = 0.0
	for i in _before_reach:
		arms[i].basis = _before_reach[i]
	_before_reach.clear()
	if _sitting:
		stand()
	_clock += delta
	var asleep := action=="sleep"
	if asleep and _bed_time==0:
		_bed_pose = global_transform
	_bed_time = move_toward(_bed_time,1.0 if asleep else 0.0,delta*0.95)
	_breath = sin(_clock*(2.13+_bed_side*0.26)+_bed_side*1.2)
	_glance = maxf(0,_glance-delta)
	_tired = maxf(0,_tired-delta)
	if action in ["sleep","greet","wash","collect","tray","carry","talk","sip","hold_cup","hang","sweep","water"]:
		_glance = 0.0
	if action not in ["rest","desk","leaf","bloom","music"] or speed>0.12:
		_tired = 0.0
	var stretch_weight := smoothstep(0.0,0.86,_tired)*(1.0-smoothstep(1.7,2.65,_tired))
	_blink_due -= delta
	if _blink_due<=0.0:
		_blink = 0.14
		_blink_due = 3.55+1.17*sin(_clock*0.68+_bed_side)
	_blink = maxf(0.0,_blink-delta)
	var shut := _bed_time>0.48 or _blink>0 or stretch_weight>0.66
	head.position.y = 1.84+0.012*_breath
	for i in 2:
		eyes[i].scale.y = 0.012 if shut else 0.083
		eyes[i].scale.x = 0.077 if shut else 0.049
		highlights[i].visible = not shut
	if _bed_time>0.0:
		book.hide()
		for i in 2:
			_cups[i].hide()
			legs[i].rotation.x = 0.0
			arms[i].rotation.x = 1.83
		var k := smoothstep(0,1,_bed_time)
		var lying := Transform3D(Basis(Vector3.RIGHT,-PI/2).scaled(_standing.basis.get_scale()),
			Vector3(Plan.BED_X[_bed_side],0.795+0.008*sin(_clock*2.14),-2.30))
		var origin_pose := _bed_pose if asleep else get_parent_node_3d().global_transform*_standing
		global_transform = origin_pose.interpolate_with(lying,k)
		global_position.y += 0.18*sin(k*PI)
		head.rotation = Vector3(0.05,sin(_clock*0.85)*0.05+0.18*(1-_bed_side*2),0)
		return
	transform = _standing
	_stride += speed * delta * 6.45
	_pace = move_toward(_pace, clampf(speed/1.1,0,1),delta*6)
	var step := sin(_stride) * _pace
	var reading := action == "book" or action == "shelf"
	var tea := action in ["carry","sip","hold_cup","tea"]
	var working := action in ["leaf","bloom","bed","cook","desk","dish","tea"]
	var talking := action in ["talk","greet","hold_cup"]
	var resting := action=="rest"
	var sip := maxf(0,sin(_clock*2.45)) if action == "sip" else 0.0
	var lean := 0.12+0.12*sin(_clock*3) if working else 0.0
	position.y = 0.034 * absf(step)
	rotation.z = step * 0.043
	head.rotation.x = 0.28 if reading else lean + sin(_clock*5.6)*(0.10 if talking else 0.027)
	head.rotation.y = sin(_clock*1.6)*0.095
	head.rotation.z = 0.08 if talking else 0.0
	if resting:
		head.rotation.x = 0.27+sin(_clock*1.6)*0.075
		head.rotation.z = -0.17
	if action=="laugh":
		head.rotation.x = -0.12+sin(_clock*12.5)*0.08
		position.y += 0.036*absf(sin(_clock*7.6))
	elif action=="nod":
		head.rotation.x = 0.12+0.21*sin(_clock*6.5)
	var glance := smoothstep(0.0,0.54,_glance)*(1.0-smoothstep(1.12,1.55,_glance))
	torso_turn = _yaw*glance*0.24
	head.rotation.y = lerpf(head.rotation.y,_yaw,glance)
	head.rotation.x = lerpf(head.rotation.x,0.21*(1.0-smoothstep(0.0,0.31,absf(_glance-0.79))),glance)
	head.rotation.z += glance*0.11*(1-2*_bed_side)
	head.rotation.x = lerpf(head.rotation.x,-0.35,stretch_weight)
	head.rotation.z -= stretch_weight*0.15*(1-2*_bed_side)
	if action=="collect":
		head.rotation.x = 0.38
	book.visible = reading
	book.position = Vector3(0,1.525,0.33)
	book.rotation.x = -0.82
	var flip := fmod(_clock,4.0)
	page.visible = flip<0.78
	page.rotation.z = lerpf(0.24,PI-0.24,smoothstep(0,0.78,flip))
	for i in 2:
		var side := i*2-1
		legs[i].rotation.x = step * 0.61 * side
		arms[i].scale.z = 1.0
		var rest := 1.94 - step * 0.38 * side
		if action=="collect":
			rest = 0.18
		elif reading or tea:
			rest = -0.34*sip
		elif action=="tray":
			rest = 0.30+0.018*step
		elif action=="hang":
			rest = -0.71+0.47*sin(_clock*3.1+i*0.65)
		elif action=="sweep":
			rest = 0.65+0.31*sin(_clock*6.0+i*0.21)
		elif action=="wash":
			rest = 0.53+0.23*sin(_clock*7+i*1.2)
		elif action=="water":
			rest = 0.28+0.06*sin(_clock*4.5)
		elif resting:
			rest = -0.1 if i==0 else 1.6
		elif working:
			rest = 0.55 + sin(_clock*4.5+i)*0.32
		elif action=="give":
			rest = 0.28
		elif (talking or action=="laugh") and i==1:
			rest = 0.15 + sin(_clock*6.0)*0.31
		rest = lerpf(rest,-0.98 if i==_bed_side else -0.65,stretch_weight)
		arms[i].rotation.z = side*(-0.46*stretch_weight)
		arms[i].rotation.x = lerpf(arms[i].rotation.x,rest,minf(1,delta*9))
		_cups[i].visible = tea and (action == "carry" or i==0)
		# 杯子跟随手腕，在走路、举杯、放下之间过渡时也保持接触。
		_cups[i].global_position = cup_grip(i)
		_cups[i].rotation.x = -0.44*sip


func stand() -> void:
	_sitting = false
	_bent.hide()
	_bite.hide()
	for leg in legs:
		leg.show()
	transform = _standing


# 按家具的坐面、朝向和角色身高落座。先转身，再屈膝把重心移向椅背。
func settle(at: Vector3, facing: Basis, height: float, t: float) -> void:
	_sitting = true
	cushion_height = height
	seat_weight = smoothstep(0.0,0.89,t)
	var lower := smoothstep(0.23,0.77,t)
	var base := get_parent_node_3d().global_transform*_standing
	var place := at+Vector3.UP*(height-0.01-0.495*_standing.basis.get_scale().y)
	var goal := Transform3D(facing.scaled(_standing.basis.get_scale()),place)
	global_transform = base.interpolate_with(goal,seat_weight)
	if activity=="album":
		# 靠近坐垫时先转脚尖，再将重心移到靠背前。
		global_basis = base.basis.orthonormalized().slerp(facing,smoothstep(0,0.60,t)).scaled(_standing.basis.get_scale())
	global_position.y += 0.072*sin(seat_weight*PI)
	_bent.visible = lower>0.22
	for n in 2:
		legs[n].visible = not _bent.visible
		legs[n].rotation.x = -0.34*lower
		arms[n].rotation.x = lerpf(arms[n].rotation.x,0.88,seat_weight)


func sit(center: Vector3, t: float, side: float, bite: float, seconds: float, plate: Vector3, pickup: float, holding: bool) -> void:
	settle(center+Vector3(0,0,0.046),Basis(Vector3.UP,side*0.15),0.491,t)
	var k := seat_weight
	bite_amount = bite
	pickup_weight = pickup
	for n in 2:
		var reach := 0.64+0.07*sin(_clock*2.8+n)
		if n==_bed_side:
			reach -= 0.96*bite
		arms[n].rotation.x = lerpf(1.9,reach,k)
	_bite.visible = holding
	if pickup>0:
		var sign_x := float(2*_bed_side-1)
		pickup_point = plate+Vector3(0.078*sign_x,0.085,-0.124)
		var from := to_local(pickup_point)
		var mouth := Vector3(0.06*sign_x,1.676,0.287)
		var food := from.lerp(mouth,bite)+Vector3.UP*0.09*sin(PI*bite)
		var grip := Vector3(0.065*sign_x,-0.024,-0.012)
		reach_to(_bed_side,to_global(food+grip),pickup)
		_bite.position = to_local(palm(_bed_side))-grip
	_bite.rotation.x = -0.4*bite
	head.rotation.y = side*(0.18+0.27*sin(seconds*1.53))*(1.0-bite)
	head.rotation.x = 0.17+0.09*cos(_clock*3)+bite*0.14
	head.rotation.z = 0.04*sin(seconds*2.0+_bed_side)
	if bite>0.76:
		for n in 2:
			eyes[n].scale.y = 0.014
			highlights[n].hide()


func work_at(at: Vector3, target: Vector3, amount: float, bend := 0.0) -> void:
	var direction := target-at
	var yaw := atan2(direction.x,direction.z)
	var destination := Transform3D(Basis(Vector3.UP,yaw).scaled(_standing.basis.get_scale()),at)
	global_transform = global_transform.interpolate_with(destination,amount)
	# 以髋部为支点俯身取低处的物品，腿和鞋子留在地面上。
	var lean := bend*amount
	bend_angle = lean
	if lean>0.0:
		var hip := Vector3.UP*0.69
		var pivot := to_global(hip)
		rotate_object_local(Vector3.RIGHT,lean)
		global_position += pivot-to_global(hip)
		for leg in legs:
			leg.rotation.x -= lean
	head.rotation.x = lerpf(head.rotation.x,0.34,amount)-lean*0.55
	for i in 2:
		arms[i].rotation.x = lerpf(arms[i].rotation.x,0.27+0.14*sin(_clock*7+i),amount)
		arms[i].scale.z = 1.0+amount*(0.37+sin(_clock*6+i)*0.06)
