extends Node3D

signal closed

const Plan := preload("res://scenes/SharedHome/HomePlan.gd")
const Life := preload("res://scenes/SharedHome/HomeLife.gd")
const Lighting := preload("res://scenes/SharedHome/HomeLight.gd")
const Dialogue := preload("res://scenes/SharedHome/HomeDialogue.gd")
const Player := preload("res://scenes/Exploration/Player/Player3D.gd")
const HUD := preload("res://scenes/SharedHome/HomeHUD.gd")
const Together := preload("res://scenes/SharedHome/HomeTogether.gd")
const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const PLAYER_SCENE := preload("res://scenes/Exploration/Player/Player3D.tscn")
const OVERHEAD := Vector3(4.2, 21, 20) * 0.48

@export var online_dialogue := true
@export var memory_path := ""

var plan := Plan.new()
var life := Life.new()
var memory: Memory = life.memory
var together: Together = life.together
const Breakfast := preload("res://scenes/SharedHome/HomeBreakfast.gd")
const Morning := Breakfast.Phase
var breakfast: Breakfast = life.breakfast
var vision_view := false
var _at_breakfast: Camera3D
var _meal_shot := -1
var _layout_due := -1
var sun := Lighting.new()
var sounds := preload("res://scenes/SharedHome/HomeSounds.gd").new()
var dialogue := Dialogue.new()
var hud := HUD.new()
var overview := Camera3D.new()
var player: Player
var seat: Camera3D
var follow := -1
var auto_watch := true
var _hold_shot := 0.0
var _shot_target := Vector3.ZERO
var _shot_zoom := 1.0
var _focus := Vector3(-0.85,0.87,0)
var _scale := 1.0
var _pan := false
var _saved_pose := Vector3(-1.06,0.04,3.42)
var _saved_yaw := 0.75
var _old_msaa: Viewport.MSAA
var _resume_on_close := false
var _save_timer := 0.0
var _opened := false


func _ready() -> void:
	var global := get_node_or_null("/root/Global")
	if memory_path.is_empty() and global and global.is_state_loaded():
		memory_path = "user://SpringHaven/shared_home/%s.json" % global.get_active_save_id()
	if memory_path.is_empty():
		memory.warning = "未载入旅程，本次手记不写入存档"
	elif memory_path!=":memory:":
		memory.open(memory_path)
	_opened = true
	sun.hour = memory.hour
	_old_msaa = get_viewport().msaa_3d
	get_viewport().msaa_3d = Viewport.MSAA_2X
	var region := NavigationRegion3D.new()
	add_child(region)
	region.add_child(plan)
	plan.set_layout(memory.layout)
	plan.apply_memory(memory)
	add_child(sun)
	sun.setup(plan)
	add_child(overview)
	overview.cull_mask = 1 | Plan.PLAN
	overview.projection = Camera3D.PROJECTION_ORTHOGONAL
	overview.size = 11.8
	overview.make_current()
	_position_camera()
	add_child(dialogue)
	dialogue.enabled = online_dialogue and not memory.local_only and DisplayServer.get_name()!="headless"
	add_child(life)
	life.meeting_planned.connect(_prepare_lines)
	dialogue.received.connect(_receive_lines)
	life.setup(plan,region)
	add_child(hud)
	hud.build(self)
	life.speech.connect(hud.speak)
	together.feedback.connect(hud.notice)
	add_child(sounds)
	life.record_playing.connect(sounds.record)
	life.small_sound.connect(sounds.play_detail)
	breakfast.cue.connect(sounds.breakfast_cue)
	together.changed.connect(sounds.follow.bind(together))
	together.changed.connect(hud.refresh_activity)
	if not memory.warning.is_empty():
		hud.notice(memory.warning)
	get_window().focus_exited.connect(_release_capture)


func _exit_tree() -> void:
	if _opened:
		memory.save()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().msaa_3d = _old_msaa


func _prepare_lines(event: String) -> void:
	dialogue.request(event,sun.period())


func _receive_lines(event: String, pair: Array) -> void:
	if event==life.meeting and life.episode.is_empty() and life.lines.is_empty():
		life.lines = pair


func set_dialogue(enabled: bool) -> void:
	dialogue.enabled = enabled
	memory.local_only = not enabled
	memory.save()
	if not enabled:
		dialogue.cancel()
		if life.episode.is_empty() and not life.meeting.is_empty():
			life.lines = [] if life.lines.is_empty() else Life.LINES[life.meeting].duplicate()
	hud.notice("优先使用已配置的对话服务" if enabled else "已切换至本地台词")
	if not memory.warning.is_empty():
		hud.notice(memory.warning)


func night_skip() -> bool:
	return not player and life.sleeping==[true,true]


func _process(delta: float) -> void:
	if not life.paused:
		life.observe(delta,player if not _at_breakfast else null)
		if _layout_due>=0 and _can_move_table(_layout_due):
			_apply_layout(_layout_due)
		var occupants := []
		for i in 2:
			if not life.sleeping[i]:
				occupants.append(life.agents[i])
		var dozing := life.sleeping.has(true)
		plan.sleep_light = 0.16 if dozing and (not player or Plan.room_at(player.position)!=1) else 1.0
		if player:
			occupants.append(_at_breakfast if _at_breakfast else player)
		plan.leave_light = life.sleeping[0] and not life.sleeping[1] and life.bedtime(0)
		var rate := 7.0 if night_skip() else 1.0
		if breakfast.active():
			rate = 1.85 if breakfast.phase==Morning.WAIT and life.sleeping[breakfast.other] else 0.52
		sun.tick(delta,occupants,rate)
		if plan.leave_light and sun.energy[1]>0.22 and sun.lamp_modes[1]>=0:
			life.kept_lamp()
		if life.episode=="volume" and life.soft_music:
			sounds.soften_record(delta)
		if memory.advance(sun.hour):
			plan.apply_memory(memory)
			hud.notice("第 %d 天  ·  新的一天开始了" % memory.day)
		_save_timer += delta
		if _save_timer>30:
			_save_timer = 0
			if not memory.save():
				hud.notice(memory.warning)
		life.night = sun.darkness>0.54
	_sync_meal_camera()
	together.update_player(player,seat!=null)
	if not player:
		if follow>=0:
			_focus = _focus.lerp(life.agents[follow].position+Vector3.UP*0.72,1-exp(-delta*6.0))
		var aspect := get_viewport().get_visible_rect().size.aspect()
		var fit := maxf(11.8,18.1/aspect)
		var zoom := _scale
		if auto_watch and not life.paused:
			var target := Vector3(-0.85,0.87,0)
			if breakfast.active():
				target = plan.table_at()+Vector3(-0.46,0.93,-0.22)
				zoom = 0.346
				if breakfast.phase<=Morning.SERVE or breakfast.phase>=Morning.CLEAR:
					target = target.lerp(Vector3(4.79,0.98,1.97),0.47)
					zoom = 0.46
				elif breakfast.phase==Morning.WAIT:
					zoom = 0.52
				_hold_shot = 0.0
			elif life._shared>=0 or night_skip():
				target = (life.agents[0].position+life.agents[1].position)*0.5+Vector3.UP*1.03
				zoom = 0.43
				if night_skip():
					target = Vector3(4.02,0.82,-3.12)
					zoom = 0.4
				# 给左侧的状态栏和人物头顶的对话框留白。
				target -= overview.basis.x*0.52
				_hold_shot = 1.55
				_shot_target = target
				_shot_zoom = zoom
			elif _hold_shot>0.0:
				target = _shot_target
				zoom = _shot_zoom
				_hold_shot -= delta
			elif life.episode=="volume" and not life.moving[0]:
				target = Vector3(-3.75,0.82,0)
				zoom = 0.78
			elif life.sleeping==[false,true] and memory.hour<7.6 and not memory.stories.promised():
				target = Vector3(3.14,0.94,1.75)
				zoom = 0.56
			elif life.sleeping==[true,false]:
				target = Vector3(2.9,0.88,-2.34)
				zoom = 0.63
			_focus = _focus.lerp(target,1-exp(-delta*2.1))
		elif auto_watch:
			zoom = overview.size/fit
		overview.size = lerpf(overview.size,fit*zoom,1-exp(-delta*(1.55 if auto_watch else 8.5)))
		_position_camera()
	plan.pendant_fixture.visible = player!=null or overview.size>7.6
	hud.refresh(delta)


func _position_camera() -> void:
	overview.position = _focus+OVERHEAD
	overview.look_at(_focus)


func toggle_watch() -> void:
	if auto_watch:
		watch(-1)
	else:
		if player:
			toggle_view()
		follow = -1
		_scale = 1.0
		auto_watch = true


func watch(index: int) -> void:
	_hold_shot = 0.0
	auto_watch = false
	if player:
		toggle_view()
	follow = index
	_scale = 0.52 if index>=0 else 1.0
	if index<0:
		_focus = Vector3(-0.85,0.87,0)


func toggle_pause() -> void:
	life.set_hold(not life.paused)
	sounds.stream_paused = life.paused
	sounds.pause_meal(life.paused)
	sun.process_mode = Node.PROCESS_MODE_DISABLED if life.paused else Node.PROCESS_MODE_INHERIT
	plan.steam.speed_scale = 0.0 if life.paused else 1.0
	plan.table_steam.speed_scale = plan.steam.speed_scale
	plan.breakfast_mist.speed_scale = plan.steam.speed_scale
	plan.stove_mist.speed_scale = plan.steam.speed_scale


func toggle_view() -> void:
	_pan = false
	if player:
		if _at_breakfast:
			_close_meal_camera()
		if seat:
			toggle_seat()
		_saved_pose = player.position
		_saved_pose.y = 0.04
		_saved_yaw = player.get_node("CameraRig").rotation.y
		player.set_mouse_captured(false)
		remove_child(player)
		player.queue_free()
		player = null
		overview.make_current()
	else:
		var body := PLAYER_SCENE.instantiate() as Player
		body.first_person = true
		body.handle_escape = false
		body.interpolate_first_person_position = true
		body.capture_mouse_on_ready = false
		body.walk_speed = 2.35
		body.sprint_speed = 3.6
		body.jump_velocity = 0.0
		body.collision_layer = 4
		body.collision_mask = 3
		body.interact_collision_mask = 0
		var shape := body.get_node("CollisionShape3D") as CollisionShape3D
		body.position = _spawn(shape)
		if body.position == Vector3.INF:
			body.free()
			hud.notice("身边没有落脚的位置")
			return
		player = body
		add_child(player)
		player.get_node("CameraRig").rotation.y = _saved_yaw
		player.make_camera_current()
		var camera := get_viewport().get_camera_3d()
		camera.cull_mask = 1 | Plan.WALK
		player.set_mouse_captured(true)
	hud.view_changed()
	together.update_player(player,false)


func can_sit() -> bool:
	return player!=null and not _at_breakfast and Plan.room_at(player.position)==2 and player.position.distance_to(Plan.TEA_SEAT)<2.52


func toggle_seat() -> void:
	if seat:
		player.make_camera_current()
		player.set_input_enabled(true)
		life.set_guest_seated(false)
		seat.queue_free()
		seat = null
	elif can_sit() and not life.paused:
		player.set_input_enabled(false)
		seat = Camera3D.new()
		seat.cull_mask = 1 | Plan.WALK
		seat.position = Plan.TEA_SEAT+Vector3(0,1.16,0.14)
		seat.rotation.x = -0.12
		seat.fov = 74
		add_child(seat)
		seat.make_current()
		life.set_guest_seated(true)


func _spawn(shape: CollisionShape3D) -> Vector3:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape.shape
	query.collision_mask = 3
	var space := get_world_3d().direct_space_state
	for r in 8:
		for i in 12:
			var p := _saved_pose+Vector3.RIGHT.rotated(Vector3.UP,TAU*i/12)*r*0.32
			if absf(p.x)>5.85 or absf(p.z)>4.05:
				continue
			query.transform = Transform3D(Basis.IDENTITY,p)*shape.transform
			if space.intersect_shape(query,1).is_empty():
				return p
	return Vector3.INF


func _release_capture() -> void:
	if hud.journal.visible:
		return
	if player:
		toggle_view()


func notebook(tab: int) -> void:
	if tab<0 or (hud.journal.visible and hud.journal.tab==tab):
		hud.journal.hide()
		if _resume_on_close and life.paused:
			toggle_pause()
		if player:
			player.set_mouse_captured(true)
			player.set_input_enabled(seat==null and not _at_breakfast)
		return
	if not hud.journal.visible:
		_pan = false
		_resume_on_close = not life.paused
		if _resume_on_close:
			toggle_pause()
		if player:
			player.set_mouse_captured(false)
			player.set_input_enabled(false)
	hud.journal.open(self,tab)


func start_activity(id: String) -> void:
	if hud.journal.visible:
		notebook(-1)
	if breakfast.active():
		hud.notice("先把早饭收拾好吧，按 B 可以加入")
		return
	if together.active():
		hud.notice("按 X 结束当前活动，再发起新邀约")
		return
	if life.paused:
		hud.notice("按 P 继续生活，再发出邀请")
		return
	if together.disabled(id):
		hud.notice("今天已经做过啦，明天再来吧")
		return
	if seat:
		toggle_seat()
	if together.start(id):
		dialogue.cancel()
		together.update_player(player,false)
		if not player:
			watch(together.partner)
			_scale = 0.46
	else:
		hud.notice("稍等一下，她们还在安顿")


func end_activity() -> void:
	if together.active() and not life.paused:
		var done := together.phase==Together.Phase.FINISHED
		together.finish()
		if not done:
			hud.notice("先放一放，手记里的进度会保留")


func accept_offer() -> void:
	if not life.offer.is_empty():
		start_activity(life.offer)


func nearby() -> int:
	if not player or _at_breakfast:
		return -1
	var cam := get_viewport().get_camera_3d()
	var best := 2.65
	var who := -1
	for i in 2:
		if life.sleeping[i]:
			continue
		var target := life.agents[i].position+Vector3.UP*1.12
		var offset := target-cam.global_position
		if offset.length()>best or -cam.global_basis.z.dot(offset.normalized())<0.78:
			continue
		var ray := PhysicsRayQueryParameters3D.create(cam.global_position,target,1)
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			who = i
			best = offset.length()
	return who


func toggle_light(index := -1) -> void:
	if index<0:
		index = Plan.room_at(player.position if player else _focus)
	hud.notice(sun.toggle(index))


func leave() -> void:
	_release_capture()
	if closed.get_connections().is_empty():
		get_tree().change_scene_to_file("res://scenes/MainMenu/MainMenu.tscn")
	else:
		closed.emit()
		queue_free()


func _input(event: InputEvent) -> void:
	if hud.journal.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
			match code:
				KEY_ESCAPE: notebook(-1)
				KEY_Q: notebook(0)
				KEY_J: notebook(1)
				KEY_K: notebook(2)
				KEY_1,KEY_2,KEY_3,KEY_4:
					if hud.journal.tab==0:
						start_activity(Memory.TASKS[code-KEY_1])
			get_viewport().set_input_as_handled()
		return
	if seat and event is InputEventMouseMotion:
		seat.rotation.y = clampf(seat.rotation.y-event.relative.x*player.mouse_sensitivity,-1.55,1.55)
		seat.rotation.x = clampf(seat.rotation.x-event.relative.y*player.mouse_sensitivity,-1.0,0.8)
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or event.echo or not event.pressed:
		return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if together.task=="tea" and together.phase==Together.Phase.READY and together.nearby and key in [KEY_1,KEY_2,KEY_3]:
		together.act(key-KEY_1)
		get_viewport().set_input_as_handled()
		return
	match key:
		KEY_B: breakfast_button()
		KEY_Y: breakfast.take_plate()
		KEY_M: change_layout()
		KEY_V: vision_view = not vision_view
		KEY_G: accept_offer()
		KEY_Q: notebook(0)
		KEY_J: notebook(1)
		KEY_K: notebook(2)
		KEY_C: toggle_watch()
		KEY_X:
			if breakfast.joined:
				breakfast_button()
			else:
				end_activity()
		KEY_R:
			var station := together.current_station()
			if station>=0:
				start_activity(Memory.TASKS[station])
			else:
				notebook(0)
		KEY_TAB: toggle_view()
		KEY_ESCAPE:
			if _at_breakfast:
				breakfast_button()
			elif seat:
				toggle_seat()
			elif player:
				toggle_view()
			elif follow>=0 or _scale!=1.0:
				watch(-1)
			else:
				leave()
		KEY_0: watch(-1)
		KEY_1: watch(0)
		KEY_2: watch(1)
		KEY_L: toggle_light()
		KEY_T: life.invite()
		KEY_H: jump_period()
		KEY_P: toggle_pause()
		KEY_F: toggle_seat()
		KEY_E:
			if breakfast.joined:
				breakfast.help()
			elif together.active():
				together.act()
			else:
				var i := nearby()
				if i>=0:
					life.greet(i,Plan.TEA_SEAT if seat else player.position)
		_: return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if player or hud.journal.visible:
		return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT or event.button_index==MOUSE_BUTTON_MIDDLE:
			_pan = event.pressed
			if event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
				for i in 2:
					if overview.unproject_position(life.agents[i].position+Vector3.UP*0.9).distance_to(event.position)<40:
						watch(i)
						return
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			if auto_watch:
				auto_watch = false
				_scale = overview.size/maxf(11.8,18.1/get_viewport().get_visible_rect().size.aspect())
			_scale = clampf(_scale * (0.87 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.15),0.29,1.25)
		elif event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
			watch(-1)
	elif event is InputEventMouseMotion and _pan:
		auto_watch = false
		follow = -1
		var factor := overview.size/get_viewport().get_visible_rect().size.y
		var right := overview.basis.x
		var south := right.cross(Vector3.UP)
		_focus -= (right*event.relative.x+south*event.relative.y*1.39)*factor
		_focus.x = clampf(_focus.x,-6.1,6.1)
		_focus.z = clampf(_focus.z,-4.4,4.4)


func jump_period() -> void:
	if breakfast.active():
		hud.notice("等收好餐具再换时段吧")
		return
	if not life.paused:
		sun.jump_period()


func breakfast_button() -> void:
	if life.paused or not life.ready_to_live or together.active():
		hud.notice("先结束手里的活动或恢复生活")
		return
	if seat:
		toggle_seat()
	if breakfast.active():
		breakfast.toggle_join()
		if breakfast.joined and not player:
			auto_watch = true
			follow = -1
			_scale = 1.0
		_sync_meal_camera()
		return
	# 明确标为跳到早晨。中断中的故事不结算，已有早餐进度不被清除。
	if sun._jump:
		sun._jump.kill()
	if memory.breakfast_day!=memory.day or memory.breakfast_stage==3:
		if memory.hour>=6.3 or memory.breakfast_day==memory.day:
			memory.day += 1
		memory.hour = 6.31
		sun.hour = memory.hour
		plan.apply_memory(memory)
		memory.save()
	dialogue.cancel()
	life._finish()
	life._clear_cups()
	life.offer = ""
	life._next_meeting = life._clock+1.5
	life._offer_due = life._clock+25
	for i in 2:
		life.agents[i].call("command_stop")
		life.moving[i] = false
		life._wait[i] = 0
	if breakfast.due():
		breakfast.start()
	elif memory.stories.promised():
		hud.notice("她们约好先去看晨光，回来再一起吃早饭")
	if not player:
		auto_watch = true
		follow = -1
		_scale = 1.0


func _sync_meal_camera() -> void:
	if not player or not breakfast.joined:
		if _at_breakfast:
			_close_meal_camera()
		return
	if not _at_breakfast:
		_at_breakfast = Camera3D.new()
		_at_breakfast.cull_mask = 1 | Plan.WALK
		add_child(_at_breakfast)
		_at_breakfast.make_current()
		player.set_input_enabled(false)
		player.collision_layer = 0
	var shot := 0 if breakfast.phase<=Morning.SERVE else (2 if breakfast.phase>=Morning.SINK else 1)
	if _meal_shot==shot:
		return
	_meal_shot = shot
	var table := plan.table_at()
	_at_breakfast.fov = 75
	if shot==1:
		_at_breakfast.position = table+Vector3(0,1.32,1.09)
		_at_breakfast.look_at(table+Vector3(0,1.115,-0.39))
	else:
		_at_breakfast.position = Vector3(3.83,1.59,3.89)
		_at_breakfast.look_at(Vector3(5.18,1.12,1.56 if shot==0 else 2.23))


func _close_meal_camera() -> void:
	_meal_shot = -1
	_at_breakfast.queue_free()
	_at_breakfast = null
	if player:
		player.collision_layer = 4
		player.set_input_enabled(not hud.journal.visible)
		player.make_camera_current()


func _can_move_table(index: int) -> bool:
	if not life.ready_to_live or breakfast.active() or life.meeting=="meal" or together.active():
		return false
	var center: Vector3 = Plan.TABLE+Plan.OFFSETS[index]
	var people := life.agents.duplicate()
	if player:
		people.append(player)
	for actor in people:
		var offset: Vector3 = actor.position-center
		if absf(offset.x)<1.06 and offset.z>-1.43 and offset.z<0.8:
			return false
	return true


func change_layout() -> void:
	var index := ((_layout_due if _layout_due>=0 else plan.layout)+1)%Plan.ARRANGEMENTS.size()
	if index==plan.layout:
		_layout_due = -1
		hud.notice("保留现在的餐桌位置")
	elif _can_move_table(index):
		_apply_layout(index)
	else:
		_layout_due = index
		hud.notice("等位置空出来再搬到"+Plan.ARRANGEMENTS[index]+"，按 M 可更改")


func _apply_layout(index: int) -> void:
	_layout_due = -1
	plan.set_layout(index)
	life.rebuild_routes()
	memory.layout = index
	if memory.save():
		hud.notice("餐桌和椅子已移至"+Plan.ARRANGEMENTS[index])
	else:
		hud.notice(memory.warning)
