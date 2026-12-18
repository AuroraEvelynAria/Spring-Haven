extends RefCounted

const VERSION := 4
const LEGACY_FURNITURE_IDS := ["Sofa", "CoffeeTable", "LoungeChair", "FloorLamp", "Sideboard"]
const V3_FURNITURE_IDS := LEGACY_FURNITURE_IDS + [
	"RattanChair", "RoundPouf", "RoundSideTable", "WritingDesk", "OpenBookcase",
	"SingleBed", "Nightstand", "CeramicPlanter",
]
const BACKUP_SUFFIX := ".bak"
# Edge contact is allowed. Ignore sub-millimeter rounding when comparing edges.
const EDGE_EPSILON := 0.0001


class Placement:
	var position_xz: Vector2
	var yaw_degrees: float
	var axis_x: Vector2
	var axis_z: Vector2
	var placed: bool

	func _init(center: Vector2, yaw: float, in_room := true) -> void:
		position_xz = center
		placed = in_room
		yaw_degrees = wrapf(yaw, -180.0, 180.0)
		# Godot's positive Y rotation takes local +X toward -Z.
		axis_x = Vector2.from_angle(-deg_to_rad(yaw_degrees))
		axis_z = Vector2(-axis_x.y, axis_x.x)


var _items: Dictionary[String, Node3D] = {}
var _half_sizes: Dictionary[String, Vector2] = {}
var _defaults: Dictionary[String, Placement] = {}
var _placed: Dictionary[String, bool] = {}
var _bounds: Rect2


func _init(items: Array[Node3D], bounds: Rect2) -> void:
	_bounds = bounds
	for item in items:
		var id := String(item.name)
		_items[id] = item
		_placed[id] = item.visible
		_half_sizes[id] = item.get_meta("footprint", Vector2.ZERO) * 0.5
	_defaults = _snapshot()


func get_item(id: String) -> Node3D:
	return _items.get(id)


func is_placed(id: String) -> bool:
	return _placed.get(id, false)


func set_placed(id: String, placed: bool) -> String:
	if not _items.has(id):
		return "找不到家具。"
	var placements := _snapshot()
	placements[id].placed = placed
	var problem := _validate(placements)
	if not problem.is_empty():
		return problem
	_apply(id, placements[id])
	return ""


func pick_at(position_xz: Vector2) -> String:
	for id in _items:
		if not _placed[id]:
			continue
		var item := _items[id]
		var placement := _current_placement(item)
		var offset := position_xz - placement.position_xz
		var half_size := _half_sizes[id]
		if absf(offset.dot(placement.axis_x)) <= half_size.x and absf(offset.dot(placement.axis_z)) <= half_size.y:
			return id
	return ""


func footprint_corners(id: String, position_xz: Vector2, yaw_degrees: float) -> PackedVector2Array:
	var placement := Placement.new(position_xz, yaw_degrees)
	var half_size := _half_sizes[id]
	var along_x := placement.axis_x * half_size.x
	var along_z := placement.axis_z * half_size.y
	return PackedVector2Array([
		position_xz - along_x - along_z,
		position_xz + along_x - along_z,
		position_xz + along_x + along_z,
		position_xz - along_x + along_z,
	])


## Checks a candidate without changing the room.
func get_placement_problem(id: String, position_xz: Vector2, yaw_degrees: float) -> String:
	if not _items.has(id) or not position_xz.is_finite() or not is_finite(yaw_degrees):
		return "无效的家具位置或角度。"
	var placements := _snapshot()
	placements[id] = Placement.new(position_xz, yaw_degrees)
	return _validate(placements)


## Returns an empty string on success, or the reason the furniture stayed put.
func try_place(id: String, position_xz: Vector2, yaw_degrees: float) -> String:
	var problem := get_placement_problem(id, position_xz, yaw_degrees)
	if problem.is_empty():
		_apply(id, Placement.new(position_xz, yaw_degrees))
	return problem


func restore_defaults() -> String:
	var problem := _validate(_defaults)
	if problem.is_empty():
		_apply_layout(_defaults)
	return problem


func save_to(path: String) -> String:
	var placements := _snapshot()
	var problem := _validate(placements)
	if not problem.is_empty():
		return problem
	var entries := {}
	for id in placements:
		var pose := placements[id]
		entries[id] = {
			"x": pose.position_xz.x,
			"z": pose.position_xz.y,
			"yaw_degrees": pose.yaw_degrees,
			"placed": pose.placed,
		}
	var payload := JSON.stringify({"version": VERSION, "furniture": entries}, "  ", true, true)
	var result := _write_layout(path, payload + "\n")
	return "" if result == OK else "无法写入布局文件（%s）。" % error_string(result)


func has_saved_layout(path: String) -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + BACKUP_SUFFIX)


func load_from(path: String) -> String:
	var placements: Dictionary[String, Placement] = {}
	var problem := _read_layout(path, placements)
	if not problem.is_empty():
		var backup := path + BACKUP_SUFFIX
		if not FileAccess.file_exists(backup) or not _read_layout(backup, placements).is_empty():
			return problem
	_apply_layout(placements)
	return ""


func _read_layout(path: String, placements: Dictionary[String, Placement]) -> String:
	placements.clear()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return "无法读取布局文件（%s）。" % error_string(FileAccess.get_open_error())
	var decoder := JSON.new()
	var parse_error := decoder.parse(file.get_as_text())
	file.close()
	var parsed: Variant = decoder.data
	if parse_error != OK or not parsed is Dictionary:
		return "布局文件已损坏。"
	var version: Variant = parsed.get("version")
	if not _is_finite_number(version) or float(version) not in [1.0, 2.0, 3.0, float(VERSION)]:
		return "布局文件版本不受支持。"
	var ids: Array
	match int(version):
		1, 2:
			ids = LEGACY_FURNITURE_IDS
		3:
			ids = V3_FURNITURE_IDS
		_:
			ids = _items.keys()
	var entries: Variant = parsed.get("furniture")
	if not entries is Dictionary or entries.size() != ids.size():
		return "文件中的家具与当前房间不匹配。"
	# Earlier saves own their arrangement, even when stock furniture has changed.
	for id: String in _defaults:
		if not entries.has(id):
			var stock := _defaults[id]
			placements[id] = Placement.new(stock.position_xz, stock.yaw_degrees, false)
	for id: String in ids:
		var entry: Variant = entries.get(id)
		if not entry is Dictionary:
			return "文件中的家具与当前房间不匹配。"
		var x: Variant = entry.get("x")
		var z: Variant = entry.get("z")
		var yaw: Variant = entry.get("yaw_degrees")
		if not (_is_finite_number(x) and _is_finite_number(z) and _is_finite_number(yaw)):
			return "「%s」的坐标或角度无效。" % _label(id)
		var placed: Variant = true if float(version) == 1.0 else entry.get("placed")
		if not placed is bool:
			return "「%s」的放置状态无效。" % _label(id)
		placements[id] = Placement.new(Vector2(float(x), float(z)), float(yaw), placed)
	return _validate(placements)


func _snapshot() -> Dictionary[String, Placement]:
	var placements: Dictionary[String, Placement] = {}
	for id in _items:
		placements[id] = _current_placement(_items[id])
	return placements


func _current_placement(item: Node3D) -> Placement:
	return Placement.new(Vector2(item.position.x, item.position.z), item.rotation_degrees.y, _placed[String(item.name)])


func _apply(id: String, placement: Placement) -> void:
	var item := _items[id]
	item.position = Vector3(placement.position_xz.x, item.position.y, placement.position_xz.y)
	item.rotation_degrees.y = placement.yaw_degrees
	_placed[id] = placement.placed
	_set_item_present(item, placement.placed)


func _set_item_present(item: Node3D, present: bool) -> void:
	item.visible = present
	for child in item.find_children("*", "CollisionShape3D", true, false):
		(child as CollisionShape3D).disabled = not present
	for child in item.find_children("*", "Light3D", true, false):
		(child as Light3D).visible = present


func _apply_layout(placements: Dictionary[String, Placement]) -> void:
	for id in placements:
		_apply(id, placements[id])


func _validate(placements: Dictionary[String, Placement]) -> String:
	var room_center := _bounds.get_center()
	var room_half := _bounds.size * 0.5 + Vector2.ONE * EDGE_EPSILON
	var ids := placements.keys()
	for index in ids.size():
		var id: String = ids[index]
		var pose := placements[id]
		if not pose.position_xz.is_finite() or not pose.axis_x.is_finite():
			return "「%s」的坐标或角度无效。" % _label(id)
		if not pose.placed:
			continue
		var half_size := _half_sizes[id]
		var from_center := (pose.position_xz - room_center).abs()
		var extent := pose.axis_x.abs() * half_size.x + pose.axis_z.abs() * half_size.y
		if from_center.x + extent.x > room_half.x or from_center.y + extent.y > room_half.y:
			return "「%s」超出房间边界。" % _label(id)
		for other_index in range(index):
			var other_id: String = ids[other_index]
			var other := placements[other_id]
			if other.placed and _overlaps(pose, half_size, other, _half_sizes[other_id]):
				return "「%s」与「%s」重叠。" % [_label(id), _label(other_id)]
	return ""


func _overlaps(first: Placement, first_half: Vector2, second: Placement, second_half: Vector2) -> bool:
	var offset := second.position_xz - first.position_xz
	# Separating axis test on the two local axes of each oriented footprint.
	for axis: Vector2 in [first.axis_x, first.axis_z, second.axis_x, second.axis_z]:
		var first_radius := absf(axis.dot(first.axis_x)) * first_half.x + absf(axis.dot(first.axis_z)) * first_half.y
		var second_radius := absf(axis.dot(second.axis_x)) * second_half.x + absf(axis.dot(second.axis_z)) * second_half.y
		if absf(offset.dot(axis)) >= first_radius + second_radius - EDGE_EPSILON:
			return false
	return true


func _label(id: String) -> String:
	return str(_items[id].get_meta("label", id))


func _is_finite_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


func _write_layout(path: String, payload: String) -> Error:
	var target := ProjectSettings.globalize_path(path)
	var parent := target.get_base_dir()
	var directory_error := DirAccess.make_dir_recursive_absolute(parent)
	if directory_error != OK:
		return directory_error
	var temporary := "%s.%d-%d.tmp" % [target, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored := file.store_string(payload)
	file.flush()
	file.close()
	# A buffered write can fail during flush or close without updating FileAccess.get_error().
	var result := ERR_FILE_CANT_WRITE
	if stored and FileAccess.get_file_as_bytes(temporary) == payload.to_utf8_buffer():
		result = _commit_layout(temporary, target)
	if result != OK:
		DirAccess.remove_absolute(temporary)
	return result


func _commit_layout(temporary: String, target: String) -> Error:
	var backup := target + BACKUP_SUFFIX
	var existing: Dictionary[String, Placement] = {}
	var rotate := FileAccess.file_exists(target) and _read_layout(target, existing).is_empty()
	# Windows removes an existing rename destination before promoting the source.
	# Move a valid primary aside first and keep the backup if promotion is interrupted.
	if rotate:
		var backup_error := DirAccess.rename_absolute(target, backup)
		if backup_error != OK:
			return backup_error
	var commit_error := DirAccess.rename_absolute(temporary, target)
	if commit_error != OK and rotate and not FileAccess.file_exists(target):
		DirAccess.rename_absolute(backup, target)
	return commit_error
