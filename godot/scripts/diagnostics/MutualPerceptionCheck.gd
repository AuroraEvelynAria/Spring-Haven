extends SceneTree

## ADR-017 在场感知的验收(第二阶段起覆盖三 AI 同场:ling / nai / xixi)。
## 纯夹具,不加载场景、不依赖自动加载单例,可直接进 CI。

const PRESENCE_SCRIPT := preload("res://scenes/Exploration/Perception/AgentPresence3D.gd")
const FORBIDDEN_KEYS := [
	"position",
	"world_position",
	"coordinates",
	"velocity",
	"speed",
	"transform",
	"node_path",
	"screenshot",
	"image",
]

var _failures: Array[String] = []
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var ling := _add_agent(world, "ling", Vector3(-1.0, 0.0, 0.0))
	var nai := _add_agent(world, "nai", Vector3(1.0, 0.0, 0.0))
	var presence = PRESENCE_SCRIPT.new()
	world.add_child(presence)
	_expect(presence.register_agent("ling", ling), "小玲注册失败")
	_expect(presence.register_agent("nai", nai), "小奈注册失败")
	_expect(not presence.register_agent("", ling), "空角色标识不应注册成功")
	_expect(not presence.register_agent("ghost", null), "空本体不应注册成功")
	_expect(presence.registered_roles() == ["ling", "nai"], "注册角色清单错误")
	await physics_frame
	await physics_frame

	# ① 面对面:双方都看得见,而且是四目相对
	_face(ling, nai.global_position)
	_face(nai, ling.global_position)
	await physics_frame
	var observation: Dictionary = presence.observe("ling")
	_expect(str(observation.get("protocol", "")) == "spring_heaven.perception.v1", "感知协议标识错误")
	_expect(str(observation.get("role_id", "")) == "ling", "观察者角色绑定错误")
	var others = observation.get("observations", [])
	_expect(others is Array and (others as Array).size() == 1, "同场观察数量错误")
	if others is Array and (others as Array).size() == 1:
		var entry: Dictionary = (others as Array)[0]
		_expect(str(entry.get("entity_id", "")) == "nai", "同场实体不是小奈")
		_expect(str(entry.get("kind", "")) == "agent", "同场实体类型不是 agent")
		_expect(str(entry.get("name", "")) == "nai", "无 display_name 时应回落到角色标识")
		_expect(bool(entry.get("in_sight", false)), "面对面时却判定看不见")
		_expect(str(entry.get("facing", "")) == "toward_me", "小奈明明正对着小玲")
		_expect(bool(entry.get("mutual_gaze", false)), "面对面却没有判定为四目相对")
		_expect(str(entry.get("bearing", "")) == "front", "正前方方位判定错误")
		_expect(str(entry.get("activity", "")) == "idle", "待机动作词错误")
		_expect(absf(float(entry.get("distance_m", 0.0)) - 2.0) < 0.2, "距离量化错误")
		_expect(not str(entry.get("description", "")).is_empty(), "缺少语义描述")
	var mutual_roles = observation.get("mutual_gaze_with", [])
	_expect(
		mutual_roles is Array and (mutual_roles as Array).has("nai"),
		"互视清单里没有小奈"
	)
	_expect(not _contains_forbidden_key(observation), "同场感知泄漏了坐标或运动字段")

	# ② 只有一方在看:仍然看得见,但不算四目相对
	_face(nai, ling.global_position + Vector3(4.0, 0.0, 0.0))
	await physics_frame
	var one_sided: Dictionary = presence.observe("ling")
	var one_sided_entry: Dictionary = (one_sided.get("observations", []) as Array)[0]
	_expect(not bool(one_sided_entry.get("mutual_gaze", true)), "单方面注视被误判成互视")
	_expect(bool(one_sided_entry.get("in_sight", false)), "转身不该影响可见性")
	_expect(str(one_sided_entry.get("facing", "")) != "toward_me", "背对时朝向词错误")
	var pair: Dictionary = presence.describe_pair("ling", "nai")
	_expect(bool(pair.get("a_sees_b", false)) and bool(pair.get("b_sees_a", false)), "双向可见性错误")
	_expect(not bool(pair.get("mutual_gaze", true)), "describe_pair 误判互视")
	_expect(absf(float(pair.get("distance_m", 0.0)) - 2.0) < 0.2, "describe_pair 距离错误")

	# ③ 中间加一堵墙:看得见位置,但被挡住
	var wall := _add_wall(world, Vector3.ZERO)
	await physics_frame
	await physics_frame
	var blocked: Dictionary = presence.observe("ling")
	var blocked_entry: Dictionary = (blocked.get("observations", []) as Array)[0]
	_expect(not bool(blocked_entry.get("in_sight", true)), "隔着墙仍判定为看得见")
	_expect(str(blocked_entry.get("description", "")).contains("看不见"), "被挡住时缺少语义描述")
	_expect(not bool(blocked_entry.get("mutual_gaze", true)), "隔着墙判定为四目相对")
	_expect(not presence.sees("ling", "nai"), "sees() 无视墙体遮挡")
	_expect(not presence.mutual_gaze("ling", "nai"), "mutual_gaze() 无视墙体遮挡")
	wall.queue_free()
	await physics_frame
	await physics_frame
	_expect(presence.sees("ling", "nai"), "墙体移除后视线没有恢复")

	# ④ 感知距离上限与未注册角色
	var far: Dictionary = presence.observe("ling", 0.5)
	_expect((far.get("observations", []) as Array).is_empty(), "超出感知距离仍然返回观察")
	_expect(not presence.sees("ling", "ghost"), "未注册角色不应可见")
	_expect(presence.describe_pair("ling", "ghost").is_empty(), "未注册角色不应有配对结论")
	_expect(presence.describe_pair("ling", "ling").is_empty(), "自己不该和自己配对")

	# ⑤ 三 AI 同场(ADR-017 第二阶段):第三本体注册后,感知层零改动即互见
	var xixi := _add_agent(world, "xixi", Vector3(1.0, 0.0, 3.0))
	_expect(presence.register_agent("xixi", xixi), "汐汐注册失败")
	_expect(presence.registered_roles() == ["ling", "nai", "xixi"], "三角色注册清单错误")
	await physics_frame

	# 小玲的同场观察同时含小奈与汐汐,且按距离升序
	var three: Dictionary = presence.observe("ling")
	var three_others = three.get("observations", [])
	_expect(three_others is Array and (three_others as Array).size() == 2, "三人同场观察数量错误")
	if three_others is Array and (three_others as Array).size() == 2:
		var nearer: Dictionary = (three_others as Array)[0]
		var farther: Dictionary = (three_others as Array)[1]
		_expect(
			float(nearer.get("distance_m", 0.0)) <= float(farther.get("distance_m", 0.0)),
			"三人同场观察没有按距离升序"
		)
		var seen_ids := [str(nearer.get("entity_id", "")), str(farther.get("entity_id", ""))]
		_expect(seen_ids.has("nai") and seen_ids.has("xixi"), "同场观察缺少小奈或汐汐")

	# 小奈与汐汐:面对面判定互视,背对时只是单向注视
	_face(nai, xixi.global_position)
	_face(xixi, nai.global_position)
	await physics_frame
	var nai_xixi: Dictionary = presence.describe_pair("nai", "xixi")
	_expect(
		bool(nai_xixi.get("a_sees_b", false)) and bool(nai_xixi.get("b_sees_a", false)),
		"小奈与汐汐双向可见性错误"
	)
	_expect(bool(nai_xixi.get("mutual_gaze", false)), "小奈与汐汐面对面却非互视")
	_face(xixi, xixi.global_position + Vector3(0.0, 0.0, 4.0))
	await physics_frame
	var one_sided_xixi: Dictionary = presence.describe_pair("nai", "xixi")
	_expect(not bool(one_sided_xixi.get("mutual_gaze", true)), "汐汐背对时仍判互视")
	_expect(bool(one_sided_xixi.get("a_sees_b", false)), "背对不该影响小奈看见汐汐")

	# 小奈与汐汐中间加墙:可见与互视一起被挡住,移墙恢复
	var pair_wall := _add_wall(world, Vector3(1.0, 0.0, 1.5))
	await physics_frame
	await physics_frame
	_expect(not presence.sees("nai", "xixi"), "小奈与汐汐隔墙仍可见")
	_expect(not presence.mutual_gaze("nai", "xixi"), "小奈与汐汐隔墙仍互视")
	pair_wall.queue_free()
	await physics_frame
	await physics_frame
	_expect(presence.sees("nai", "xixi"), "移墙后小奈与汐汐视线没有恢复")

	# 未注册角色:对汐汐同样不可见、无配对结论
	_expect(not presence.sees("xixi", "ghost"), "未注册角色对汐汐不应可见")
	_expect(presence.describe_pair("xixi", "ghost").is_empty(), "汐汐与未注册角色不应有配对结论")

	world.queue_free()
	if _failures.is_empty():
		print("MUTUAL_PERCEPTION_CHECK passed=", _checks)
		quit(0)
		return
	for failure in _failures:
		printerr("MUTUAL_PERCEPTION_CHECK failure=", failure)
	quit(1)


func _add_agent(parent: Node3D, role_id: String, at: Vector3) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.name = role_id
	body.collision_layer = 2
	body.collision_mask = 3
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.29
	capsule.height = 1.62
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.81, 0.0)
	body.add_child(shape)
	parent.add_child(body)
	body.global_position = at
	return body


func _add_wall(parent: Node3D, at: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.name = "Wall"
	wall.collision_layer = 1
	wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.2, 2.4, 2.4)
	shape.shape = box
	shape.position = Vector3(0.0, 1.0, 0.0)
	wall.add_child(shape)
	parent.add_child(wall)
	wall.global_position = at
	return wall


func _face(body: Node3D, target: Vector3) -> void:
	var flat_target := Vector3(target.x, body.global_position.y, target.z)
	if flat_target.distance_to(body.global_position) <= 0.001:
		return
	body.look_at(flat_target, Vector3.UP)


func _contains_forbidden_key(value: Variant) -> bool:
	if value is Dictionary:
		for key_variant in value:
			if str(key_variant).to_lower() in FORBIDDEN_KEYS:
				return true
			if _contains_forbidden_key((value as Dictionary)[key_variant]):
				return true
	elif value is Array:
		for item in value:
			if _contains_forbidden_key(item):
				return true
	return false


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures.append(message)
