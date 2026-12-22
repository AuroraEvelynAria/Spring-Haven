extends Node3D

## 本机可选的人形动作适配器。仅接收命令行指定目录下的两个自带贴图的 GLB。
## 不改原蒙皮、骨骼或导航碰撞体。用静止姿势求每条链的长度和局部旋转。
const PAINT := preload("res://shaders/indoor_reader.gdshader")
const SIDES := ["右","左"]
var rig: Skeleton3D
var joints := {}
var rest := {}
var units := 1.0
var hip_height := 0.0
var _lean := 0.0
var _arm_mix := [0.0,0.0]
var _loaded := false
var _digits := [[],[]]
var _curl := [0.0,0.0]


static func directory() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--home-rigs="):
			var path := arg.trim_prefix("--home-rigs=").replace("\\","/")
			if path.is_absolute_path() and not path.begins_with("//") and not "://" in path:
				return path.simplify_path()
	return ""


func bind(path: String, height: float) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path,state)!=OK:
		return false
	var model := doc.generate_scene(state) as Node3D
	if not model:
		return false
	add_child(model)
	var rigs := model.find_children("*","Skeleton3D",true,false)
	var parts := model.find_children("*","MeshInstance3D",true,false)
	if rigs.size()!=1 or parts.is_empty():
		return false
	rig = rigs[0]
	# 两套 MMD 转换文件的骨架空间都以 +Z 为正面。
	model.rotation.y = PI
	var required := ["上半身","首","頭"]
	for side in SIDES:
		for bone in ["腕","ひじ","手首","中指１","足","ひざ","足首"]:
			required.append(side+bone)
		if rig.find_bone(side+"足D")>=0:
			for bone in ["足D","ひざD","足首D"]:
				required.append(side+bone)
	for name_in_file in required:
		var index := rig.find_bone(name_in_file)
		if index<0:
			return false
		joints[name_in_file] = index
		rest[name_in_file] = rig.get_bone_global_rest(index)
	# 指节可选。缺少手指的骨架仍然使用同一套手臂与掌心约束。
	for i in 2:
		for finger in ["人指","中指","薬指","小指","親指"]:
			for segment in ["１","２","３"]:
				var bone := rig.find_bone(SIDES[i]+finger+segment)
				if bone>=0:
					var amount := 0.26 if finger=="親指" else (0.44 if segment=="１" else 0.63)
					_digits[i].append([bone,rig.get_bone_pose_rotation(bone),amount,finger=="人指"])
	var head: Vector3 = rest["頭"].origin
	if head.y<0.1 or rest["左腕"].origin.x<=rest["右腕"].origin.x:
		return false
	units = height/head.y
	scale = Vector3.ONE*units/get_parent_node_3d().scale.y
	hip_height = rest["左足"].origin.y*units
	for part: MeshInstance3D in parts:
		if not part.mesh:
			continue
		for i in part.mesh.get_surface_count():
			var src := part.get_active_material(i) as StandardMaterial3D
			if not src:
				continue
			var mat := ShaderMaterial.new()
			mat.shader = PAINT
			mat.set_shader_parameter("painted",src.albedo_texture)
			mat.set_shader_parameter("tint",src.albedo_color)
			part.set_surface_override_material(i,mat)
	_loaded = true
	return true


func _at(key: String) -> Vector3:
	return rig.get_bone_global_pose(joints[key]).origin


func _orient(key: String, turn: Quaternion) -> void:
	var index: int = joints[key]
	var parent := rig.get_bone_global_pose(rig.get_bone_parent(index)).basis.get_rotation_quaternion()
	var base: Quaternion = rest[key].basis.get_rotation_quaternion()
	rig.set_bone_pose_rotation(index,(parent.inverse()*turn*base).normalized())


# 在骨架空间解两段肢体。肘朝外后方、膝朝前，超出手臂范围时不拉伸骨骼。
func _limb(a: String, b: String, c: String, goal: Vector3, pole: Vector3, tip := "") -> void:
	var start := _at(a)
	var upper: Vector3 = rest[b].origin-rest[a].origin
	var lower: Vector3 = rest[c].origin-rest[b].origin
	var length_a := upper.length()
	var length_b := lower.length()
	if tip!="":
		length_b += rest[tip].origin.distance_to(rest[c].origin)
	var direction := (goal-start).normalized()
	if direction.is_zero_approx():
		return
	var d := clampf(start.distance_to(goal),absf(length_a-length_b)+0.001,length_a+length_b-0.001)
	var along := (length_a*length_a-length_b*length_b+d*d)/(2.0*d)
	var across := sqrt(maxf(0.0,length_a*length_a-along*along))
	var outward := pole.slide(direction).normalized()
	var bend := direction*along+outward*across
	var end := (direction*d-bend).normalized()
	_orient(a,Quaternion(upper.normalized(),bend.normalized()))
	_orient(b,Quaternion(lower.normalized(),end))
	if tip!="":
		var fingers: Vector3 = rest[tip].origin-rest[c].origin
		_orient(c,Quaternion(fingers.normalized(),end))
	else:
		_orient(c,Quaternion.IDENTITY)


func follow(doll: Node3D, delta: float) -> void:
	if not _loaded:
		return
	var seat: float = doll.seat_weight
	var sleep := smoothstep(0,1,doll._bed_time)
	var stride: float = doll._stride
	var pace: float = doll._pace*(1.0-seat)*(1.0-sleep)
	var lean := 0.05
	if doll.activity in ["tray","collect","water","sweep","wash","dish","desk","cook"]:
		lean = 0.31
	if doll.activity=="wipe":
		lean = 0.86
	if doll.activity=="sweep":
		lean = 0.61
	if doll.activity=="tray":
		lean = 0.36
	if doll.activity=="wash" and not doll._before_reach.is_empty():
		lean = 0.55
	if doll.bend_angle>0:
		lean *= 1.0-smoothstep(0.0,0.7,doll.bend_angle)
	_lean = move_toward(_lean,lerpf(lean,0.13,seat)*(1.0-sleep),delta*2.5)
	var twist: float = sin(stride)*pace*0.077+doll.torso_turn
	# 抵消布偶坐下的高度偏移，髋关节落在椅面上方。步幅跟随真实水平速度。
	var drop: float = -0.006-0.033*pace+seat*(doll.cushion_height+0.107-hip_height-doll.global_position.y)
	position = Vector3(0,drop/doll.scale.y,-seat*0.026)
	_orient("上半身",Quaternion.from_euler(Vector3(_lean+0.008*doll._breath,twist,0)))
	var angles: Vector3 = doll.head.rotation
	angles.x -= doll.bend_angle*0.24
	_orient("首",Quaternion.from_euler(angles*0.45+Vector3.RIGHT*_lean*0.42))
	_orient("頭",Quaternion.from_euler(angles+Vector3.RIGHT*_lean*0.17))
	for i in 2:
		var side: String = SIDES[i]
		var sign_x := float(2*i-1)
		var swing := sin(stride)*sign_x*pace
		var lift := maxf(0,cos(stride)*sign_x)*pace
		var foot: Vector3 = rest[side+"足首"].origin
		foot.z += (swing*0.216+0.037)/units
		foot.y += (lift*0.08+0.033*pace)/units
		foot = foot.lerp(Vector3(foot.x,rest[side+"足首"].origin.y+(hip_height-0.587)/units,0.378/units),seat)
		if doll.bend_angle>0.0:
			var at: Vector3 = doll.to_local(rig.to_global(foot))
			var pivot := Vector3.UP*0.69
			foot = rig.to_local(doll.to_global(pivot+(at-pivot).rotated(Vector3.RIGHT,-doll.bend_angle)))
		if sleep==0.0:
			var world_foot := rig.to_global(foot)
			world_foot.y = rest[side+"足首"].origin.y*units+0.08*lift
			foot = rig.to_local(world_foot)
		_limb(side+"足",side+"ひざ",side+"足首",foot,Vector3.BACK)
		if joints.has(side+"足D"):
			_limb(side+"足D",side+"ひざD",side+"足首D",foot,Vector3.BACK)
		var hand := rig.to_local(doll.palm(i))
		var shoulder := _at(side+"腕")
		var side_rest := shoulder+Vector3(0.127*sign_x,-0.429,-swing*0.145+0.046)/units
		var active: bool = doll._before_reach.has(i) or doll.arms[i].rotation.x<1.32 or seat>0.4
		_arm_mix[i] = move_toward(_arm_mix[i],1.0 if active else 0.0,delta*7.0)
		if doll._before_reach.has(i) or doll._cups[i].visible:
			_arm_mix[i] = 1.0
		hand = side_rest.lerp(hand,_arm_mix[i]*(1.0-sleep))
		var eating: bool = doll.pickup_weight>0.0 and i==doll._bed_side
		if seat>0 and (eating or not doll._before_reach.has(i)):
			var table_edge := Vector3(0.176*sign_x,rig.to_local(doll.global_position).y+0.73/units,0.319/units)
			if doll.activity=="album":
				table_edge = Vector3(sign_x*0.112,0.604-rig.global_position.y,0.254)/units
			hand = hand.lerp(table_edge,seat)
		if eating:
			# 人形头身比例与布偶不同，整段轨迹从餐盘到嘴边，避免半途举过眼睛。
			var face := rig.get_bone_global_pose(joints["頭"])
			var mouth := face.origin+Basis.from_euler(angles)*Vector3(0.0,0.006,0.13)/units
			var food := rig.to_local(doll.pickup_point).lerp(mouth,doll.bite_amount)
			food.z += 0.045*sin(PI*doll.bite_amount)/units
			var fingers_at := food+Vector3(0.065*sign_x,-0.024,-0.012)/scale.y
			hand = hand.lerp(fingers_at,doll.pickup_weight)
		var grip: float = doll.grip_weight[i]
		if grip>0.0:
			var contact := rig.to_local(doll.hand_goals[i])
			if doll.pointing==i:
				contact -= (contact-shoulder).normalized()*0.056/units
			hand = hand.lerp(contact,grip)
		if grip>0.0 or _curl[i]>0.0:
			_curl[i] = move_toward(_curl[i],grip,delta*6.5)
			for digit in _digits[i]:
				var curl: float = 0.0 if doll.pointing==i and digit[3] else _curl[i]*digit[2]
				rig.set_bone_pose_rotation(digit[0],digit[1]*Quaternion(Vector3.FORWARD,sign_x*curl))
		_limb(side+"腕",side+"ひじ",side+"手首",hand,Vector3(0.72*sign_x,-1.0,-0.61),side+"中指１")
		var fingers := rig.to_global(_at(side+"中指１"))
		if doll._cups[i].visible:
			doll._cups[i].global_position = fingers+doll.global_basis*Vector3(0,-0.075,0.094)
		if doll._bite.visible and i==doll._bed_side:
			doll._bite.global_position = fingers+doll.global_basis*Vector3(-0.065*sign_x,0.024,0.012)
