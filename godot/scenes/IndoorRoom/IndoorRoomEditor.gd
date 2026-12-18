extends Control

const RoomLayout := preload("res://scenes/IndoorRoom/IndoorRoomLayout.gd")
const Visit := preload("res://scenes/IndoorRoom/IndoorVisit.gd")
const PLAYER_SCENE := preload("res://scenes/Exploration/Player/Player3D.tscn")
const PlayerController := preload("res://scenes/Exploration/Player/Player3D.gd")
const MAIN_MENU_SCENE := "res://scenes/MainMenu/MainMenu.tscn"
const ERROR_COLOR := Color("#8e3d2a")
const OUTLINE_COLOR := Color("#49613b")
const REJECTED_COLOR := Color("#ad4836")
const GRID_STEP := 0.1
const GRID_MAJOR_EVERY := 5
const GRID_MINOR_COLOR := Color(1.0, 0.97, 0.88, 0.17)
const GRID_MAJOR_COLOR := Color(1.0, 0.97, 0.88, 0.39)
const PLAN_WALL_MARGIN := 0.24
const PREFERRED_SPAWN := Vector2(0.0, 1.35)
const SPAWN_STEP := 0.30
const FURNITURE_CATEGORIES := {
	"seating": "座椅",
	"tables": "桌几",
	"storage": "收纳",
	"bedroom": "卧室",
	"decor": "灯具与陈设",
}

@export var save_path := "user://indoor_room/layout_v1.json"
@export var home_memory_path := ""

@onready var _room: IndoorRoom = %Room
@onready var _plan_camera: Camera3D = _room.get_node("Cameras/Plan")
@onready var _hero_camera: Camera3D = _room.get_node("Cameras/Hero")
@onready var _viewport: SubViewport = %SubViewport
@onready var _room_view: SubViewportContainer = %RoomView
@onready var _overlay: Control = %FootprintOverlay
@onready var _editor_layout: VBoxContainer = $Layout
@onready var _dashboard_offsets := Vector4(
	_editor_layout.offset_left, _editor_layout.offset_top,
	_editor_layout.offset_right, _editor_layout.offset_bottom,
)
@onready var _view_frame: PanelContainer = %ViewFrame
@onready var _framed_style := _view_frame.get_theme_stylebox("panel")
@onready var _status: Label = %LayoutStatus
@onready var _selection: Label = %Selection

var _layout_state: RoomLayout
var _furniture: Array[Node3D] = []
var _saved_transforms: Array[Transform3D] = []
var _saved_placed: Dictionary[String, bool] = {}
var _room_bounds: Rect2
var _furniture_buttons: Dictionary[String, Button] = {}
var _furniture_actions: Dictionary[String, Button] = {}
var _rotation_buttons: Array[Button] = []
var _selected_id := ""
var _drag_id := ""
var _drag_offset := Vector2.ZERO
var _held_id := ""
var _held_preview: Node3D
var _held_material: StandardMaterial3D
var _held_yaw := 0.0
var _held_position: Variant = null
var _held_preview_valid := false
var _rejected_position: Variant = null
var _plan_mode := true
var _mode_before_preview := true
var _clean_preview := false
var _player: PlayerController
var _visit: Visit
var _home: Node3D
var _caption_tween: Tween


func _ready() -> void:
	_furniture = _room.call("get_furniture")
	_room_bounds = _room.call("get_room_bounds")
	_layout_state = RoomLayout.new(_furniture, _room_bounds)
	_remember_saved_layout()
	_build_furniture_controls(_furniture)
	%Save.pressed.connect(save_layout)
	%Reload.pressed.connect(load_layout)
	%Restore.pressed.connect(restore_default_layout)
	%Plan.pressed.connect(_set_plan_mode.bind(true))
	%Hero.pressed.connect(_set_plan_mode.bind(false))
	%Day.pressed.connect(_set_lighting.bind("day"))
	%Sunset.pressed.connect(_set_lighting.bind("sunset"))
	%Dusk.pressed.connect(_set_lighting.bind("dusk"))
	%Walk.pressed.connect(_start_walk)
	%SharedHome.pressed.connect(_enter_home)
	%Clean.pressed.connect(_set_clean_preview.bind(true))
	%CleanReturn.pressed.connect(_set_clean_preview.bind(false))
	%BackToMenu.pressed.connect(_on_back_to_menu_pressed)
	%Snap.toggled.connect(_on_snap_toggled)
	%DiscardLayoutDialog.confirmed.connect(_return_to_menu)
	_room_view.gui_input.connect(_on_view_input)
	_room_view.mouse_exited.connect(_hide_held_preview)
	_overlay.draw.connect(_draw_selection)
	_viewport.size_changed.connect(_fit_plan_view)
	_room.door_state_changed.connect(_refresh_walk_hint)
	get_window().focus_exited.connect(_on_window_focus_exited)
	_set_plan_mode(true)
	_set_lighting("sunset", false)
	_select_furniture(String(_furniture[0].name) if not _furniture.is_empty() else "")
	_load_saved_layout(true)


func _enter_home() -> void:
	if _home or _player or _clean_preview:
		return
	_stop_editing()
	var scene := load("res://scenes/SharedHome/SharedHome.tscn") as PackedScene
	_home = scene.instantiate()
	_home.set("memory_path", home_memory_path)
	_home.connect("closed", _leave_home)
	set_process_input(false)
	hide()
	add_child(_home)


func _leave_home() -> void:
	_home = null
	show()
	set_process_input(true)
	%SharedHome.grab_focus()


func get_room() -> Node3D:
	return _room


func try_place(id: String, position_xz: Vector2, yaw_degrees: float) -> bool:
	var problem := _layout_state.try_place(id, position_xz, yaw_degrees)
	if not problem.is_empty():
		_set_status(problem, true)
		return false
	_refresh_selection()
	_set_status("布局有未保存的变更。" if _has_unsaved_changes() else "布局没有未保存的变更。")
	return true


func save_layout() -> bool:
	_stop_editing()
	var problem := _layout_state.save_to(save_path)
	if not problem.is_empty():
		_set_status(problem, true)
		return false
	_remember_saved_layout()
	_set_status("布局已保存。")
	return true


func load_layout() -> bool:
	return _load_saved_layout(false)


func restore_default_layout() -> bool:
	_stop_editing()
	var problem := _layout_state.restore_defaults()
	if not problem.is_empty():
		_set_status(problem, true)
		return false
	_refresh_selection()
	_set_status("已恢复默认布局，保存后写入存档。" if _has_unsaved_changes() else "已恢复默认布局。")
	return true


func _load_saved_layout(startup: bool) -> bool:
	_stop_editing()
	if not _layout_state.has_saved_layout(save_path):
		_set_status("正在使用默认布局。" if startup else "暂无已保存的布局。")
		return false
	var problem := _layout_state.load_from(save_path)
	if not problem.is_empty():
		var fallback := "正在使用默认布局。" if startup else "已保留当前布局。"
		_set_status(problem + fallback, true)
		return false
	_remember_saved_layout()
	_refresh_selection()
	_set_status("已加载保存的布局。")
	return true


func _remember_saved_layout() -> void:
	_saved_transforms.clear()
	_saved_placed.clear()
	for item in _furniture:
		_saved_transforms.append(item.transform)
		_saved_placed[String(item.name)] = _layout_state.is_placed(String(item.name))


func _has_unsaved_changes() -> bool:
	for index in _furniture.size():
		var item := _furniture[index]
		var id := String(item.name)
		if not item.transform.is_equal_approx(_saved_transforms[index]) or _layout_state.is_placed(id) != _saved_placed[id]:
			return true
	return false


func _on_back_to_menu_pressed() -> void:
	_stop_editing()
	if _has_unsaved_changes():
		var dialog := %DiscardLayoutDialog as ConfirmationDialog
		dialog.popup_centered()
		dialog.get_cancel_button().grab_focus()
		return
	_return_to_menu()


func _return_to_menu() -> void:
	var ui := get_node_or_null("/root/UI")
	if ui == null or not bool(ui.call("switch_scene", MAIN_MENU_SCENE)):
		_set_status("无法返回主菜单，请重试。", true)


func _build_furniture_controls(furniture: Array[Node3D]) -> void:
	var groups := {}
	for item in furniture:
		var category := String(item.get_meta("category", "decor"))
		if not FURNITURE_CATEGORIES.has(category):
			category = "decor"
		groups.get_or_add(category, []).append(item)
	for category in FURNITURE_CATEGORIES:
		if not groups.has(category):
			continue
		var heading := Label.new()
		heading.text = FURNITURE_CATEGORIES[category]
		heading.theme_type_variation = &"MutedLabel"
		%FurnitureList.add_child(heading)
		for item: Node3D in groups[category]:
			_add_furniture_row(item)
	for step: int in [-15, 15, -90, 90]:
		var button := Button.new()
		button.text = "%+d°" % step
		button.tooltip_text = "旋转 %+d°" % step
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_rotate_selection.bind(step))
		%Rotation.add_child(button)
		_rotation_buttons.append(button)
	_refresh_furniture_actions()


func _add_furniture_row(item: Node3D) -> void:
	var id := String(item.name)
	var row := HBoxContainer.new()
	row.name = id
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 4)
	var button := Button.new()
	button.text = str(item.get_meta("label", id))
	button.tooltip_text = button.text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.toggle_mode = true
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(_select_furniture.bind(id))
	row.add_child(button)
	var action := Button.new()
	action.name = "Action"
	action.custom_minimum_size.x = 62.0
	action.pressed.connect(_on_furniture_action.bind(id))
	row.add_child(action)
	%FurnitureList.add_child(row)
	_furniture_buttons[id] = button
	_furniture_actions[id] = action


func _refresh_furniture_actions() -> void:
	for id in _furniture_actions:
		var holding_this := id == _held_id
		var action := _furniture_actions[id]
		action.text = "收回" if _layout_state.is_placed(id) else "取出"
		if holding_this:
			action.text = "取消"
		action.disabled = not _plan_mode or (not _held_id.is_empty() and not holding_this)
		_furniture_buttons[id].disabled = not _held_id.is_empty() and not holding_this


func _select_furniture(id: String) -> void:
	_selected_id = id
	for item_id in _furniture_buttons:
		_furniture_buttons[item_id].set_pressed_no_signal(item_id == id)
	_refresh_selection()


func _on_furniture_action(id: String) -> void:
	if not _plan_mode:
		return
	if id == _held_id:
		_cancel_held()
	elif _held_id.is_empty():
		if _layout_state.is_placed(id):
			var problem := _layout_state.set_placed(id, false)
			if not problem.is_empty():
				_set_status(problem, true)
				return
			_select_furniture(id)
			_set_status("家具已收回清单。")
		else:
			_begin_held(id)


func _begin_held(id: String) -> void:
	_end_drag()
	var item := _layout_state.get_item(id)
	_held_id = id
	_held_yaw = item.rotation_degrees.y
	# The preview contains only the model, leaving the stored furniture untouched.
	_held_preview = Node3D.new()
	_held_preview.name = "PlacementPreview"
	_held_preview.hide()
	_held_preview.add_child(item.get_node("Visual").duplicate(0))
	_held_material = StandardMaterial3D.new()
	_held_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_held_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for child in _held_preview.find_children("*", "GeometryInstance3D", true, false):
		var geometry := child as GeometryInstance3D
		geometry.material_override = _held_material
		geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		geometry.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_room.add_child(_held_preview)
	_select_furniture(id)
	_set_status("移动到房间内选择放置位置。")


func _refresh_selection() -> void:
	var item := _layout_state.get_item(_selected_id)
	var holding := not _held_id.is_empty()
	var placed := _layout_state.is_placed(_selected_id)
	for button in _rotation_buttons:
		button.disabled = item == null or not (holding or placed)
	if item == null:
		_selection.text = "选择家具以旋转"
	else:
		var state := "拿取中" if holding else ("已放置" if placed else "待放置")
		var yaw := _held_yaw if holding else item.rotation_degrees.y
		_selection.text = "%s · %s · %.1f°" % [item.get_meta("label", _selected_id), state, yaw]
	if holding:
		%ViewHint.text = "左键放置 · 右键或 Esc 取消"
	else:
		%ViewHint.text = "从清单取出家具，或拖动已摆放的家具。" if _plan_mode else "切换到俯视编辑可摆放家具。"
	_refresh_furniture_actions()
	_overlay.queue_redraw()


func _rotate_selection(step: int) -> void:
	var item := _layout_state.get_item(_selected_id)
	if item == null:
		return
	if not _held_id.is_empty():
		_held_yaw = wrapf(_held_yaw + step, -180.0, 180.0)
		if _held_position != null:
			_update_held_preview(_room_view.get_local_mouse_position())
		_refresh_selection()
	elif _layout_state.is_placed(_selected_id):
		try_place(_selected_id, Vector2(item.position.x, item.position.z), item.rotation_degrees.y + step)


func _on_snap_toggled(enabled: bool) -> void:
	_set_status("网格吸附已开启。" if enabled else "网格吸附已关闭。")


func _snap_position(position_xz: Vector2) -> Vector2:
	if not %Snap.button_pressed:
		return position_xz
	return position_xz.snapped(Vector2.ONE * GRID_STEP)


func _update_held_preview(screen_position: Vector2) -> void:
	var floor_point: Variant = _project_to_floor(screen_position)
	if floor_point == null:
		_hide_held_preview()
		return
	var position_xz := _snap_position(floor_point)
	var problem := _layout_state.get_placement_problem(_held_id, position_xz, _held_yaw)
	_held_position = position_xz
	_held_preview_valid = problem.is_empty()
	var color := OUTLINE_COLOR if _held_preview_valid else REJECTED_COLOR
	_held_material.albedo_color = Color(color.lightened(0.32), 0.64)
	_held_preview.position = Vector3(position_xz.x, 0.0, position_xz.y)
	_held_preview.rotation_degrees.y = _held_yaw
	_held_preview.show()
	_set_status("左键放置家具。" if _held_preview_valid else problem, not _held_preview_valid)
	_overlay.queue_redraw()


func _hide_held_preview() -> void:
	if _held_preview != null:
		_held_preview.hide()
		_held_position = null
		_overlay.queue_redraw()


func _commit_held() -> void:
	if _held_position == null or not _held_preview_valid:
		return
	var problem := _layout_state.try_place(_held_id, _held_position, _held_yaw)
	if not problem.is_empty():
		_set_status(problem, true)
		return
	_finish_held()
	_set_status("家具已放置。")


func _finish_held() -> void:
	_hide_held_preview()
	_held_preview.queue_free()
	_held_preview = null
	_held_material = null
	_held_id = ""
	_refresh_selection()


func _cancel_held() -> void:
	if not _held_id.is_empty():
		_finish_held()
		_set_status("已取消摆放。")


func _set_lighting(preset: String, animated := true) -> void:
	_room.call("set_lighting_preset", preset, animated)
	%Day.set_pressed_no_signal(preset == "day")
	%Sunset.set_pressed_no_signal(preset == "sunset")
	%Dusk.set_pressed_no_signal(preset == "dusk")
	_refresh_render_status()


func _refresh_render_status() -> void:
	var method := RenderingServer.get_current_rendering_method()
	var renderers := {"forward_plus": "Forward+", "mobile": "Mobile", "gl_compatibility": "Compatibility"}
	var renderer := str(renderers.get(method, method))
	var gi_summary: String = _room.call("get_gi_summary")
	%RendererStatus.text = "渲染 %s  ·  %s" % [renderer, gi_summary]
	%RendererStatus.tooltip_text = %RendererStatus.text


func _set_plan_mode(active: bool) -> void:
	_stop_editing()
	_plan_mode = active
	# Hide the panorama around the floor plan while keeping its sky lighting.
	_viewport.transparent_bg = active
	if active:
		_fit_plan_view()
		_plan_camera.make_current()
	else:
		_hero_camera.make_current()
	%Plan.set_pressed_no_signal(active)
	%Hero.set_pressed_no_signal(not active)
	_refresh_selection()


func _set_clean_preview(active: bool) -> void:
	if active == _clean_preview:
		return
	_clean_preview = active
	if active:
		_mode_before_preview = _plan_mode
	_set_plan_mode(false if active else _mode_before_preview)
	_set_preview_expanded(active)
	%CleanReturn.visible = active
	if active:
		%CleanReturn.grab_focus()
	else:
		%Clean.grab_focus()
		_refresh_render_status()


func _set_preview_expanded(expanded: bool) -> void:
	for chrome in [%Header, %Sidebar, %PreviewBar, %ViewHint]:
		chrome.visible = not expanded
	var offsets := Vector4.ZERO if expanded else _dashboard_offsets
	_editor_layout.offset_left = offsets.x
	_editor_layout.offset_top = offsets.y
	_editor_layout.offset_right = offsets.z
	_editor_layout.offset_bottom = offsets.w
	_view_frame.add_theme_stylebox_override("panel", StyleBoxEmpty.new() if expanded else _framed_style)


func _start_walk() -> void:
	if _player != null or _clean_preview:
		return
	_stop_editing()
	var player := PLAYER_SCENE.instantiate() as PlayerController
	var shape := player.get_node("CollisionShape3D") as CollisionShape3D
	var spawn: Variant = _find_walk_spawn(shape, player.collision_mask)
	if spawn == null:
		player.free()
		_set_status("没有足够的空间进入房间，请挪开一些家具。", true)
		return
	player.position = spawn
	player.capture_mouse_on_ready = false
	player.handle_escape = false
	player.first_person = true
	player.interpolate_first_person_position = true
	player.walk_speed = 2.2
	player.sprint_speed = 3.5
	player.jump_velocity = 3.2
	player.interact_target_changed.connect(_update_walk_hint)
	player.interact_requested.connect(_on_walk_interact)
	_player = player
	_room.add_child(player)
	player.make_camera_current()
	_visit = Visit.new()
	_visit.name = "Visit"
	_room.add_child(_visit)
	_visit.spoken.connect(_show_caption)
	_visit.seat_changed.connect(_show_seat_controls)
	_visit.begin(_room, player)
	_viewport.transparent_bg = false
	_set_preview_expanded(true)
	%WalkOverlay.show()
	_show_seat_controls(false)
	if _visit.reader:
		%WalkHelp.text = "WASD 移动    ·    看向小奈或藤椅，按 E 互动    ·    Esc 返回工坊"
	_update_walk_hint({})
	player.set_mouse_captured(true)
	_overlay.queue_redraw()


func _find_walk_spawn(collision: CollisionShape3D, collision_mask: int) -> Variant:
	var capsule := collision.shape as CapsuleShape3D
	var bounds := _room_bounds.grow(-capsule.radius - 0.10)
	var space := _room.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = collision_mask
	query.margin = 0.04
	var closest: Variant = null
	var closest_distance := INF
	var steps := ceili(_room_bounds.size.length() / SPAWN_STEP)
	for z in range(-steps, steps + 1):
		for x in range(-steps, steps + 1):
			var offset := Vector2(x, z) * SPAWN_STEP
			var point := PREFERRED_SPAWN + offset
			var distance := offset.length_squared()
			if distance >= closest_distance or not bounds.has_point(point):
				continue
			var position := Vector3(point.x, 0.07, point.y)
			query.transform = _room.global_transform * Transform3D(Basis.IDENTITY, position) * collision.transform
			if space.intersect_shape(query, 1).is_empty():
				closest = position
				closest_distance = distance
	return closest


func _stop_walk() -> void:
	if _player == null:
		return
	var player := _player
	_player = null
	player.set_input_enabled(false)
	player.set_mouse_captured(false)
	_visit.finish()
	_room.remove_child(_visit)
	_visit.queue_free()
	_visit = null
	%Caption.hide()
	_room.remove_child(player)
	player.queue_free()
	_room.reset_walk_doors()
	%WalkOverlay.hide()
	_set_preview_expanded(false)
	_set_plan_mode(_plan_mode)
	%Walk.grab_focus()


func _update_walk_hint(target: Dictionary) -> void:
	if _visit == null or _visit.seated:
		%WalkTarget.hide()
		return
	var snapshot: Dictionary = target.get("snapshot", {})
	var hint := str(snapshot.get("name", ""))
	var id := str(target.get("entity_id", ""))
	var action := _visit.action_hint(id, snapshot.get("available_actions", []))
	if not action.is_empty():
		hint = "%s  ·  %s" % [hint, action]
	%WalkTarget.text = hint
	%WalkTarget.visible = not action.is_empty()


func _show_caption(line: String) -> void:
	if _caption_tween != null:
		_caption_tween.kill()
	%Line.text = line
	%Caption.show()
	%Caption.modulate.a = 0.0
	_caption_tween = create_tween()
	_caption_tween.tween_property(%Caption, "modulate:a", 1.0, 0.16)
	_caption_tween.tween_interval(3.6)
	_caption_tween.tween_property(%Caption, "modulate:a", 0.0, 0.42)
	_caption_tween.tween_callback(%Caption.hide)


func _show_seat_controls(active: bool) -> void:
	%WalkOverlay.get_node("Aim").visible = not active
	%WalkTarget.hide()
	if active:
		%WalkHelp.text = _visit.seat_hint()
	else:
		%WalkHelp.text = "WASD 移动    ·    鼠标观察    ·    E 互动    ·    Esc 返回工坊"


func _refresh_walk_hint() -> void:
	if _player != null:
		_update_walk_hint(_player.get_interact_target())


func _on_walk_interact(target: Dictionary) -> void:
	if _player == null or _visit.seated:
		return
	var snapshot: Dictionary = target.get("snapshot", {})
	var id := str(target.get("entity_id", ""))
	_visit.interact(id, snapshot.get("available_actions", []))
	_update_walk_hint(target)


func _on_window_focus_exited() -> void:
	_stop_editing()
	_stop_walk()


func _input(event: InputEvent) -> void:
	if _visit != null and _visit.handle_seat_input(event):
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode != KEY_ESCAPE and event.physical_keycode != KEY_ESCAPE:
		return
	if not _held_id.is_empty():
		get_viewport().set_input_as_handled()
		_cancel_held()
	elif _player != null:
		get_viewport().set_input_as_handled()
		_stop_walk()
	elif _clean_preview:
		get_viewport().set_input_as_handled()
		_set_clean_preview(false)


func _on_view_input(event: InputEvent) -> void:
	if not _plan_mode or _clean_preview or _player != null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if not _held_id.is_empty():
				_update_held_preview(event.position)
				_commit_held()
			else:
				_begin_drag(event.position)
			_room_view.accept_event()
		else:
			_end_drag()
			_room_view.accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if not _held_id.is_empty():
			_cancel_held()
		_room_view.accept_event()
	elif event is InputEventMouseMotion:
		if not _held_id.is_empty():
			_update_held_preview(event.position)
		elif not _drag_id.is_empty():
			_update_drag(event.position)
		_room_view.accept_event()


func _begin_drag(screen_position: Vector2) -> void:
	var floor_point: Variant = _project_to_floor(screen_position)
	if floor_point == null:
		return
	var id := _layout_state.pick_at(floor_point)
	_select_furniture(id)
	var item := _layout_state.get_item(id)
	if item == null:
		return
	_drag_id = id
	_drag_offset = Vector2(item.position.x, item.position.z) - floor_point
	_room_view.mouse_default_cursor_shape = Control.CURSOR_DRAG


func _update_drag(screen_position: Vector2) -> void:
	var floor_point: Variant = _project_to_floor(screen_position)
	if floor_point == null:
		return
	var position_xz: Vector2 = _snap_position(floor_point + _drag_offset)
	var item := _layout_state.get_item(_drag_id)
	var accepted := try_place(_drag_id, position_xz, item.rotation_degrees.y)
	_rejected_position = null if accepted else position_xz
	_overlay.queue_redraw()


func _stop_editing() -> void:
	_cancel_held()
	_end_drag()


func _end_drag() -> void:
	_drag_id = ""
	_rejected_position = null
	_room_view.mouse_default_cursor_shape = Control.CURSOR_ARROW
	_overlay.queue_redraw()


func _project_to_floor(screen_position: Vector2) -> Variant:
	if _room_view.size.x <= 0.0 or _room_view.size.y <= 0.0:
		return null
	var viewport_point := screen_position * _viewport.get_visible_rect().size / _room_view.size
	var floor_plane := Plane(_room.global_basis.y.normalized(), _room.global_position)
	var intersection: Variant = floor_plane.intersects_ray(
		_plan_camera.project_ray_origin(viewport_point), _plan_camera.project_ray_normal(viewport_point),
	)
	if intersection == null:
		return null
	var local := _room.to_local(intersection)
	return Vector2(local.x, local.z)


func _fit_plan_view() -> void:
	var viewport_size := _viewport.get_visible_rect().size
	if _plan_camera.projection == Camera3D.PROJECTION_ORTHOGONAL and viewport_size.y > 0.0 and viewport_size.x > 0.0:
		var half_extent := Vector2.ZERO
		var outer_bounds := _room_bounds.grow(PLAN_WALL_MARGIN)
		for x in [outer_bounds.position.x, outer_bounds.end.x]:
			for z in [outer_bounds.position.y, outer_bounds.end.y]:
				var corner := _plan_camera.to_local(_room.to_global(Vector3(x, 0.0, z)))
				half_extent = half_extent.max(Vector2(absf(corner.x), absf(corner.y)))
		var aspect := viewport_size.aspect()
		var framed_height := maxf(half_extent.y, half_extent.x / aspect) * 2.0
		_plan_camera.size = framed_height * aspect if _plan_camera.keep_aspect == Camera3D.KEEP_WIDTH else framed_height
	_overlay.queue_redraw()


func _draw_selection() -> void:
	if not _plan_mode or _clean_preview or _player != null:
		return
	_draw_grid()
	if not _held_id.is_empty():
		if _held_position != null:
			var color := OUTLINE_COLOR if _held_preview_valid else REJECTED_COLOR
			_draw_footprint(_held_position, _held_yaw, color, _held_id)
		return
	if _selected_id.is_empty() or not _layout_state.is_placed(_selected_id):
		return
	var item := _layout_state.get_item(_selected_id)
	_draw_footprint(Vector2(item.position.x, item.position.z), item.rotation_degrees.y, OUTLINE_COLOR, _selected_id)
	if _rejected_position != null:
		_draw_footprint(_rejected_position, item.rotation_degrees.y, REJECTED_COLOR, _selected_id)


func _draw_grid() -> void:
	var viewport_size := _viewport.get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var min_x := floorf(_room_bounds.position.x / GRID_STEP) * GRID_STEP
	var max_x := ceilf(_room_bounds.end.x / GRID_STEP) * GRID_STEP
	var min_z := floorf(_room_bounds.position.y / GRID_STEP) * GRID_STEP
	var max_z := ceilf(_room_bounds.end.y / GRID_STEP) * GRID_STEP
	var x_count := int(round((max_x - min_x) / GRID_STEP))
	var z_count := int(round((max_z - min_z) / GRID_STEP))
	for index in x_count + 1:
		var x := min_x + index * GRID_STEP
		var color := GRID_MAJOR_COLOR if index % GRID_MAJOR_EVERY == 0 else GRID_MINOR_COLOR
		_draw_grid_line(Vector2(x, min_z), Vector2(x, max_z), color)
	for index in z_count + 1:
		var z := min_z + index * GRID_STEP
		var color := GRID_MAJOR_COLOR if index % GRID_MAJOR_EVERY == 0 else GRID_MINOR_COLOR
		_draw_grid_line(Vector2(min_x, z), Vector2(max_x, z), color)


func _draw_grid_line(start_xz: Vector2, end_xz: Vector2, color: Color) -> void:
	var viewport_size := _viewport.get_visible_rect().size
	var start := _plan_camera.unproject_position(_room.to_global(Vector3(start_xz.x, 0.006, start_xz.y))) * _overlay.size / viewport_size
	var end := _plan_camera.unproject_position(_room.to_global(Vector3(end_xz.x, 0.006, end_xz.y))) * _overlay.size / viewport_size
	_overlay.draw_line(start, end, color, 1.0, true)


func _draw_footprint(position_xz: Vector2, yaw_degrees: float, color: Color, id := "") -> void:
	var footprint_id := _selected_id if id.is_empty() else id
	var viewport_size := _viewport.get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var path := PackedVector2Array()
	for corner in _layout_state.footprint_corners(footprint_id, position_xz, yaw_degrees):
		var world := _room.to_global(Vector3(corner.x, 0.01, corner.y))
		path.append(_plan_camera.unproject_position(world) * _overlay.size / viewport_size)
	path.append(path[0])
	_overlay.draw_polyline(path, Color(1.0, 0.98, 0.93, 0.92), 4.0, true)
	_overlay.draw_polyline(path, color, 2.0, true)


func _set_status(message: String, is_error := false) -> void:
	_status.text = message
	_status.add_theme_color_override(
		"font_color", ERROR_COLOR if is_error else get_theme_color("font_color", &"MutedLabel"),
	)
