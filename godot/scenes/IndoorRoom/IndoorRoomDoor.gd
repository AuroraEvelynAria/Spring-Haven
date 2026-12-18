extends AnimatableBody3D

signal state_changed

const OPEN_YAW := PI * 0.5
const TRAVEL_SECONDS := 0.68
const MAX_ANGLE_STEP := PI / 120.0

var _shape: CollisionShape3D
var _progress := 0.0
var _goal := 0.0
var _blocked := false


func _ready() -> void:
	_shape = $Collision
	set_physics_process(false)


func toggle() -> void:
	if _blocked:
		_blocked = false
	else:
		_goal = 1.0 - _goal
	set_physics_process(true)
	state_changed.emit()


func action_hint() -> String:
	var action := "关门" if _goal > 0.0 else "开门"
	return "门被挡住 · E 重试" if _blocked else "E %s" % action


func reset_closed() -> void:
	_progress = 0.0
	_goal = 0.0
	_blocked = false
	rotation.y = 0.0
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	var next := move_toward(_progress, _goal, delta / TRAVEL_SECONDS)
	var current_yaw := rotation.y
	var target_yaw := smoothstep(0.0, 1.0, next) * OPEN_YAW
	var steps := maxi(1, ceili(absf(target_yaw - current_yaw) / MAX_ANGLE_STEP))
	for step in range(1, steps + 1):
		var progress := lerpf(_progress, next, float(step) / steps)
		var yaw := smoothstep(0.0, 1.0, progress) * OPEN_YAW
		if _hits_obstacle(yaw):
			# Keep the last safe angle, including any clear substeps this tick.
			_progress = lerpf(_progress, next, float(step - 1) / steps)
			_blocked = true
			set_physics_process(false)
			state_changed.emit()
			return
		rotation.y = yaw
	_progress = next
	if _progress == _goal:
		set_physics_process(false)


func _hits_obstacle(yaw: float) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shape.shape
	query.transform = (get_parent() as Node3D).global_transform * Transform3D(Basis(Vector3.UP, yaw), position) * _shape.transform
	query.collision_mask = collision_layer
	query.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
