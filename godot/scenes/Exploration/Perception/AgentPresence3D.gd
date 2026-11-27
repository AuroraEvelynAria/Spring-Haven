class_name AgentPresence3D
extends Node

## 在场感知:让同一间 3D 房间里多个 AI 本体互相「看见」。
##
## 与 PerceptionRay3D 的分工:射线回答「我正前方有什么物件」,这里回答
## 「另一个角色在不在我看得见的地方、她是不是也看着我、她现在在做什么」。
## 输出严格沿用 perception.v1 的语义纪律:只有距离、方位词、朝向词与动作词,
## 绝不包含坐标、朝向向量、速度或截图 —— 调用方可以安全地塞进 LLM 上下文。

const PROTOCOL := "spring_heaven.perception.v1"
const EYE_HEIGHT_METERS := 1.45
const DEFAULT_MAX_DISTANCE_METERS := 12.0
const FACING_TOWARD_DOT := 0.55
const SECTOR_DEGREES := 45.0
const LOS_COLLISION_MASK := 1 | 2
const ROLE_ID_LIMIT := 32
const DISPLAY_NAME_LIMIT := 32

const BEARING_WORDS := {
	"front": "正前方",
	"front_right": "右前方",
	"right": "右手边",
	"back_right": "右后方",
	"back": "正后方",
	"back_left": "左后方",
	"left": "左手边",
	"front_left": "左前方",
}
const ACTIVITY_WORDS := {
	"idle": "站着没动",
	"move_to": "正往别处走",
	"follow": "正跟着谁",
}

var _bodies: Dictionary = {}


## 注册一个可被其他角色看见的本体。role_id 与感知协议里的角色标识保持一致。
func register_agent(role_id: String, body: Node3D) -> bool:
	var normalized := _normalize_role_id(role_id)
	if normalized.is_empty() or not is_instance_valid(body):
		return false
	_bodies[normalized] = body
	return true


func unregister_agent(role_id: String) -> void:
	_bodies.erase(_normalize_role_id(role_id))


func has_agent(role_id: String) -> bool:
	return _bodies.has(_normalize_role_id(role_id))


func registered_roles() -> Array[String]:
	var roles: Array[String] = []
	for key in _bodies:
		roles.append(str(key))
	roles.sort()
	return roles


## 某个角色此刻看见的同场者。形状与 PerceptionRay3D.scan() 对齐(同一协议、
## 同一 observations 字段),调用方可以把两者直接合并成一份感知快照。
func observe(observer_role_id: String, max_distance := DEFAULT_MAX_DISTANCE_METERS) -> Dictionary:
	var observer_id := _normalize_role_id(observer_role_id)
	var observer := _bodies.get(observer_id, null) as Node3D
	var observations: Array[Dictionary] = []
	var mutual_roles: Array[String] = []
	if is_instance_valid(observer):
		for key in registered_roles():
			if key == observer_id:
				continue
			var target := _bodies.get(key, null) as Node3D
			if not is_instance_valid(target):
				continue
			var observation := _build_observation(observer_id, observer, key, target, max_distance)
			if observation.is_empty():
				continue
			observations.append(observation)
			if bool(observation.get("mutual_gaze", false)):
				mutual_roles.append(key)
	observations.sort_custom(
		func(left: Dictionary, right: Dictionary) -> bool:
			return float(left.get("distance_m", 0.0)) < float(right.get("distance_m", 0.0))
	)
	return {
		"protocol": PROTOCOL,
		"role_id": observer_id,
		"observed_at_unix": int(Time.get_unix_time_from_system()),
		"observations": observations,
		"mutual_gaze_with": mutual_roles,
	}


## 一对角色的互视结论。给场景循环用的轻量查询,不做多余分配。
func describe_pair(role_a: String, role_b: String) -> Dictionary:
	var first := _normalize_role_id(role_a)
	var second := _normalize_role_id(role_b)
	if first.is_empty() or second.is_empty() or first == second:
		return {}
	var first_body := _bodies.get(first, null) as Node3D
	var second_body := _bodies.get(second, null) as Node3D
	if not is_instance_valid(first_body) or not is_instance_valid(second_body):
		return {}
	var distance := _planar_distance(first_body.global_position, second_body.global_position)
	var first_sees := sees(first, second)
	var second_sees := sees(second, first)
	return {
		"distance_m": snappedf(distance, 0.1),
		"a_sees_b": first_sees,
		"b_sees_a": second_sees,
		"a_facing_b": _faces(first_body, second_body),
		"b_facing_a": _faces(second_body, first_body),
		"mutual_gaze": (
			first_sees
			and second_sees
			and _faces(first_body, second_body)
			and _faces(second_body, first_body)
		),
	}


func sees(observer_role_id: String, target_role_id: String) -> bool:
	var observer := _bodies.get(_normalize_role_id(observer_role_id), null) as Node3D
	var target := _bodies.get(_normalize_role_id(target_role_id), null) as Node3D
	if not is_instance_valid(observer) or not is_instance_valid(target):
		return false
	# 与 observe() 用同一条距离上限,免得「配对结论」和「感知快照」互相矛盾
	if _planar_distance(observer.global_position, target.global_position) > DEFAULT_MAX_DISTANCE_METERS:
		return false
	return _has_line_of_sight(observer, target)


func mutual_gaze(role_a: String, role_b: String) -> bool:
	return bool(describe_pair(role_a, role_b).get("mutual_gaze", false))


## 视线遮挡判定:从观察者眼睛打到对方眼睛。打中别人(墙、家具)就是被挡住。
func _has_line_of_sight(observer: Node3D, target: Node3D) -> bool:
	var world := observer.get_world_3d()
	if world == null:
		return false
	var from := observer.global_position + Vector3.UP * EYE_HEIGHT_METERS
	var to := target.global_position + Vector3.UP * EYE_HEIGHT_METERS
	var exclusions: Array[RID] = []
	if observer is CollisionObject3D:
		exclusions.append((observer as CollisionObject3D).get_rid())
	var query := PhysicsRayQueryParameters3D.create(from, to, LOS_COLLISION_MASK, exclusions)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	if _hit_belongs_to(hit.get("collider"), target):
		return true
	# 碰撞点在对方身后 = 中间没有遮挡物(对方不是物理体时也走这条分支)
	var hit_position := Vector3(hit.get("position", from))
	return from.distance_to(hit_position) >= from.distance_to(to) - 0.05


func _build_observation(
	observer_id: String,
	observer: Node3D,
	target_id: String,
	target: Node3D,
	max_distance: float
) -> Dictionary:
	var distance := _planar_distance(observer.global_position, target.global_position)
	if distance > max_distance:
		return {}
	var in_sight := _has_line_of_sight(observer, target)
	var facing := _facing_word(target, observer)
	var mutual := in_sight and _faces(observer, target) and _faces(target, observer)
	var activity := _activity_word(target)
	var bearing := _bearing_word(observer, target)
	var display_name := _display_name_of(target, target_id)
	return {
		"entity_id": target_id,
		"kind": "agent",
		"name": display_name,
		"description": _compose_description(
			display_name, bearing, distance, in_sight, facing, activity
		),
		"distance_m": snappedf(distance, 0.1),
		"bearing": bearing,
		"facing": facing,
		"activity": activity,
		"in_sight": in_sight,
		"mutual_gaze": mutual,
	}


func _compose_description(
	display_name: String,
	bearing: String,
	distance: float,
	in_sight: bool,
	facing: String,
	activity: String
) -> String:
	var bearing_word := str(BEARING_WORDS.get(bearing, "附近"))
	var activity_word := str(ACTIVITY_WORDS.get(activity, ""))
	if not in_sight:
		return "%s在%s约 %.1f 米外,视线被挡住了,看不见。" % [
			display_name, bearing_word, distance
		]
	var sentence := "%s在%s约 %.1f 米处" % [display_name, bearing_word, distance]
	match facing:
		"toward_me":
			sentence += ",正看着你"
		"away_from_me":
			sentence += ",背对着你"
		_:
			sentence += ",侧对着你"
	if not activity_word.is_empty():
		sentence += "," + activity_word
	return sentence + "。"


## 方位词:以观察者自己的视觉朝向为基准,八分扇区。
func _bearing_word(observer: Node3D, target: Node3D) -> String:
	var forward := _forward_of(observer)
	var direction := _planar_direction(observer.global_position, target.global_position)
	if forward.length_squared() <= 0.0001 or direction.length_squared() <= 0.0001:
		return "front"
	var angle := rad_to_deg(acos(clampf(forward.dot(direction), -1.0, 1.0)))
	var sector := int(round(angle / SECTOR_DEGREES))
	var is_right := forward.cross(direction).y < 0.0
	match sector:
		0:
			return "front"
		1:
			return "front_right" if is_right else "front_left"
		2:
			return "right" if is_right else "left"
		3:
			return "back_right" if is_right else "back_left"
		_:
			return "back"


## 朝向词:target 是否把脸朝向 observer。
func _facing_word(target: Node3D, observer: Node3D) -> String:
	var forward := _forward_of(target)
	var direction := _planar_direction(target.global_position, observer.global_position)
	if forward.length_squared() <= 0.0001 or direction.length_squared() <= 0.0001:
		return "sideways"
	var dot := forward.dot(direction)
	if dot >= FACING_TOWARD_DOT:
		return "toward_me"
	if dot <= -FACING_TOWARD_DOT:
		return "away_from_me"
	return "sideways"


func _faces(from_body: Node3D, to_body: Node3D) -> bool:
	var forward := _forward_of(from_body)
	var direction := _planar_direction(from_body.global_position, to_body.global_position)
	if forward.length_squared() <= 0.0001 or direction.length_squared() <= 0.0001:
		return false
	return forward.dot(direction) >= FACING_TOWARD_DOT


## 角色本体优先自报视觉朝向(LingAgent3D 的 VisualPivot 才是真正的"脸"),
## 没有接口时退回到节点自身的前向。
func _forward_of(body: Node3D) -> Vector3:
	if body.has_method("get_visual_forward"):
		var reported = body.call("get_visual_forward")
		if reported is Vector3:
			var vector: Vector3 = reported
			vector.y = 0.0
			if vector.length_squared() > 0.0001:
				return vector.normalized()
	var forward := -body.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() <= 0.0001:
		return Vector3(0.0, 0.0, -1.0)
	return forward.normalized()


func _activity_word(target: Node3D) -> String:
	if not target.has_method("get_action_state"):
		return "idle"
	var state_variant = target.call("get_action_state")
	if not state_variant is Dictionary:
		return "idle"
	var mode := str((state_variant as Dictionary).get("mode", "idle"))
	return mode if ACTIVITY_WORDS.has(mode) else "idle"


func _display_name_of(body: Node3D, fallback: String) -> String:
	if body.has_method("get_display_name"):
		var reported = body.call("get_display_name")
		if reported is String and not str(reported).strip_edges().is_empty():
			return str(reported).strip_edges().left(DISPLAY_NAME_LIMIT)
	for property in body.get_property_list():
		if str(property.get("name", "")) != "display_name":
			continue
		var property_value = body.get("display_name")
		if property_value is String and not str(property_value).strip_edges().is_empty():
			return str(property_value).strip_edges().left(DISPLAY_NAME_LIMIT)
	return fallback.left(DISPLAY_NAME_LIMIT)


func _hit_belongs_to(collider, target: Node3D) -> bool:
	if not collider is Node or not is_instance_valid(target):
		return false
	var current := collider as Node
	for _depth in 8:
		if current == target:
			return true
		current = current.get_parent()
		if current == null:
			return false
	return false


func _planar_distance(from: Vector3, to: Vector3) -> float:
	return Vector2(from.x - to.x, from.z - to.z).length()


func _planar_direction(from: Vector3, to: Vector3) -> Vector3:
	var delta := to - from
	delta.y = 0.0
	if delta.length_squared() <= 0.0001:
		return Vector3.ZERO
	return delta.normalized()


func _normalize_role_id(value: String) -> String:
	return value.strip_edges().left(ROLE_ID_LIMIT)
