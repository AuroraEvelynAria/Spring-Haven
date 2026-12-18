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
	for sign_x in [-1, 1]:
		var cup := Plan.mug()
		cup.position = Vector3(sign_x*0.16, 1.38, 0.395)
		add_child(cup)
		_cups.append(cup)
	pose(0.0, 0.0, "idle")


func watering_grip() -> Vector3:
	return arms[0].to_global(Vector3(0.074,0.224,0.32))


func pose(delta: float, speed: float, action: String) -> void:
	if _sitting:
		stand()
	_clock += delta
	var asleep := action=="sleep"
	if asleep and _bed_time==0:
		_bed_pose = global_transform
	_bed_time = move_toward(_bed_time,1.0 if asleep else 0.0,delta*0.95)
	var shut := _bed_time>0.48 or fmod(_clock+_bed_side*1.41,4.3)<0.115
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
	var tea := action == "carry" or action == "sip" or action == "tea"
	var working := action in ["leaf","bloom","bed","cook","desk","dish","tea"]
	var talking := action in ["talk","greet"]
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
		if reading or tea:
			rest = -0.34*sip
		elif action=="tray":
			rest = 0.30+0.018*step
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
		arms[i].rotation.x = lerpf(arms[i].rotation.x,rest,minf(1,delta*9))
		_cups[i].visible = tea and (action == "carry" or i==0)
		# 杯子跟随手腕，在走路、举杯、放下之间过渡时也保持接触。
		_cups[i].position = arms[i].transform*Vector3(-0.074*side,0.224,0.32)+Vector3(0,-0.075,0.074)
		_cups[i].rotation.x = -0.44*sip


func stand() -> void:
	_sitting = false
	_bent.hide()
	_bite.hide()
	for leg in legs:
		leg.show()
	transform = _standing


func sit(center: Vector3, t: float, side: float, bite: float, seconds: float) -> void:
	_sitting = true
	var k := smoothstep(0.0,0.89,t)
	var lower := smoothstep(0.47,1.0,t)
	var base := get_parent_node_3d().global_transform*_standing
	var facing := Basis(Vector3.UP,side*0.15).scaled(_standing.basis.get_scale())
	var place := center+Vector3(0,0.079,0.07)
	global_transform = base.interpolate_with(Transform3D(facing,place),k)
	global_position.y += 0.06*sin(k*PI)-lower*0.021
	_bent.visible = lower>0.22
	for n in 2:
		legs[n].visible = not _bent.visible
		legs[n].rotation.x = -0.34*lower
		var reach := 0.64+0.07*sin(_clock*2.8+n)
		if n==_bed_side:
			reach -= 0.96*bite
		arms[n].rotation.x = lerpf(1.9,reach,k)
	_bite.visible = bite>0.045
	_bite.position = arms[_bed_side].transform*Vector3(-side*0.074,0.247,0.384)
	_bite.rotation.x = -0.4*bite
	_bite.position.x *= 1.0-0.46*bite
	head.rotation.y = side*(0.18+0.27*sin(seconds*1.53))*(1.0-bite)
	head.rotation.x = 0.17+0.09*cos(_clock*3)+bite*0.14
	head.rotation.z = 0.04*sin(seconds*2.0+_bed_side)
	if bite>0.76:
		for n in 2:
			eyes[n].scale.y = 0.014
			highlights[n].hide()


func work_at(at: Vector3, target: Vector3, amount: float) -> void:
	var direction := target-at
	var yaw := atan2(direction.x,direction.z)
	var destination := Transform3D(Basis(Vector3.UP,yaw).scaled(_standing.basis.get_scale()),at)
	global_transform = global_transform.interpolate_with(destination,amount)
	head.rotation.x = lerpf(head.rotation.x,0.34,amount)
	for i in 2:
		arms[i].rotation.x = lerpf(arms[i].rotation.x,0.27+0.14*sin(_clock*7+i),amount)
		arms[i].scale.z = 1.0+amount*(0.37+sin(_clock*6+i)*0.06)
