extends Node3D

signal closed

const Focus := preload("res://scenes/SharedHome/HomeFocus.gd")
var _seat_yaw := 0.0
var _tap_left := 0.0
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
var layout := preload("res://scenes/SharedHome/HomeLayout.gd").new()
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
var mobile := preload("res://scenes/SharedHome/HomeMobile.gd").new()
var pantry := preload("res://scenes/SharedHome/HomePantry.gd").new()
var editor := preload("res://scenes/SharedHome/HomeEditor.gd").new()
var overview := Camera3D.new()
var player: Player
var seat: Camera3D
var follow := -1
var auto_watch := true
var _hold_shot := 0.0
var _shot_target := Vector3.ZERO
var _shot_zoom := 1.0
var _focus := Vector3(0,1.12,0)
var _scale := 1.0
var _shown_zoom := 1.0
var _pan := false
var _orbiting := false
var _yaw := atan2(OVERHEAD.x,OVERHEAD.z)
var _pitch := asin(OVERHEAD.normalized().y)
var _wanted_yaw := _yaw
var _wanted_pitch := _pitch
var _returning := false
var _last_middle := -1
var _press_at := Vector2.ZERO
var _saved_pose := Vector3(-1.06,0.04,3.42)
var _saved_yaw := 0.75
var _old_msaa: Viewport.MSAA
var _resume_on_close := false
var _save_timer := 0.0
var _opened := false


func _ready() -> void:
	var global := get_node_or_null("/root/Global")
	var preferences := get_node_or_null("/root/Settings")
	if preferences:
		memory.local_only = bool(preferences.settings.welcome.local_lines)
	if get_tree().has_meta("welcome_visit"):
		get_tree().remove_meta("welcome_visit")
		memory_path = ":memory:"
		memory.local_only = true
		memory.warning = "临时参观，本次手记不写入存档"
	if memory_path.is_empty() and global and global.is_state_loaded():
		memory_path = "user://SpringHaven/shared_home/%s.json" % global.get_active_save_id()
	if memory_path.is_empty():
		memory.warning = "未载入旅程，本次手记不写入存档"
	elif memory_path!=":memory:":
		memory.open(memory_path)
		if memory.away.resume(memory,int(Time.get_unix_time_from_system())):
			memory.save()
	# 引导只覆盖这一次进入的旅程。其他手记沿用自己保存的开关。
	if get_tree().has_meta("welcome_local_lines"):
		memory.local_only = bool(get_tree().get_meta("welcome_local_lines"))
		get_tree().remove_meta("welcome_local_lines")
		memory.save()
	_opened = true
	sun.hour = memory.hour
	_old_msaa = get_viewport().msaa_3d
	get_viewport().msaa_3d = Viewport.MSAA_2X
	var region := NavigationRegion3D.new()
	add_child(region)
	region.add_child(plan)
	Focus.setup(plan)
	plan.set_layout(memory.layout)
	layout.setup(plan)
	if not memory.furniture.is_empty():
		layout.apply(memory.furniture)
		if layout.validate(memory.furniture,[])!="" or not layout.reachable(Life.new_mesh(),[]):
			layout.apply({})
			memory.warning = "之前的布置会挡路，暂时使用原来的摆法"
	plan.apply_memory(memory)
	add_child(sun)
	sun.setup(plan)
	add_child(overview)
	overview.cull_mask = Plan.OVERVIEW
	overview.projection = Camera3D.PROJECTION_ORTHOGONAL
	overview.size = 11.8
	overview.make_current()
	_position_camera()
	add_child(dialogue)
	var journey := ""
	if global and global.is_state_loaded() and memory_path=="user://SpringHaven/shared_home/%s.json"%global.get_active_save_id():
		journey = global.get_active_save_id()
	dialogue.setup(memory,get_node_or_null("/root/CompanionCore"),journey)
	life.dialogue = dialogue
	life.reminiscence.period = sun.period
	dialogue.enabled = online_dialogue and not memory.local_only and DisplayServer.get_name()!="headless"
	add_child(life)
	life.meeting_planned.connect(_prepare_lines)
	life.setup(plan,region)
	life.phone.setup(life,memory_path)
	add_child(hud)
	hud.build(self)
	var overlay := CanvasLayer.new()
	overlay.layer = hud.layer+1
	add_child(overlay)
	overlay.add_child(editor)
	editor.build(self)
	overlay.add_child(pantry)
	pantry.build(self)
	overlay.add_child(mobile)
	mobile.build(self)
	life.speech.connect(dialogue.heard)
	life.speech.connect(hud.speak)
	together.feedback.connect(hud.notice)
	add_child(sounds)
	life.record_playing.connect(sounds.record)
	life.small_sound.connect(sounds.play_detail)
	breakfast.cue.connect(sounds.breakfast_cue)
	life.chores.kitchen_cue.connect(sounds.breakfast_cue)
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
	if event=="reminisce":
		life.chat_first = life.reminiscence.first
		if life.reminiscence.cue!="":
			return # 自由联想已拿到两次独立决策
		dialogue.prepare(event,sun.period(),life._topic,life.chat_first,[life.mood(0),life.mood(1)],"",life.reminiscence.day)
		return
	var breakfast_scene := event=="breakfast"
	var topic: String = breakfast.topic() if breakfast_scene else life._topic
	var aside := "" if breakfast_scene else dialogue.plan_aside(topic)
	var first: int = breakfast.speaker() if breakfast_scene else dialogue.opens_aside(aside)
	if not breakfast_scene:
		life.chat_first = first
	dialogue.prepare(event,sun.period(),topic,first,[life.mood(0),life.mood(1)],aside)


func set_dialogue(enabled: bool) -> void:
	dialogue.enabled = enabled
	memory.local_only = not enabled
	memory.save()
	if not enabled:
		dialogue.cancel()
		if life.reminiscence.cue!="":
			life._finish()
		if life.episode.is_empty() and not life.meeting.is_empty():
			if life._beat<0:
				life.chat_first = life.reminiscence.first if life.reminiscence.id!="" else 0
				life.lines = []
			elif life._beat==0:
				life.lines = [life.lines[0],"嗯，我在听呢。"]
		breakfast.local_only()
	hud.notice("优先使用已配置的对话服务" if enabled else "已切换至本地台词")
	if not memory.warning.is_empty():
		hud.notice(memory.warning)


func night_skip() -> bool:
	return not player and life.sleeping==[true,true]


func _process(delta: float) -> void:
	if pantry.visible:
		pantry.tick(delta)
		return
	if editor.visible:
		return
	if not life.paused:
		if life.chores.job=="rinse" and life.chores._leg=="sink" and _tap_left>0:
			# 等冲洗动作接手水龙头，避免手动开水的计时器中途关水。
			_tap_left = 0
			plan.faucet.hide()
		if _tap_left>0:
			_tap_left = maxf(0,_tap_left-delta)
			if _tap_left==0 or breakfast.active():
				plan.faucet.hide()
				_tap_left = 0
		plan.breeze(delta)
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
		elif life.chores.active():
			rate = 0.61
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
		_advance_orbit(delta)
		var zoom := _scale
		if auto_watch and not life.paused:
			var target := Vector3(0,1.12,0)
			if breakfast.active():
				target = plan.table_at()+Vector3(-0.46,0.93,-0.22)
				zoom = 0.346
				if breakfast.phase<=Morning.SERVE or breakfast.phase>=Morning.CLEAR:
					target = target.lerp(Vector3(4.79,0.98,1.97),0.47)
					zoom = 0.46
				elif breakfast.phase==Morning.WAIT:
					zoom = 0.52
				_hold_shot = 0.0
			elif life.moment.active() and not life.moving.has(true):
				target = plan.movable.sofa.item.to_global(Vector3(0,0.90,0.38))
				zoom = 0.23
				_hold_shot = 0.95
				_shot_target = target
				_shot_zoom = zoom
			elif life.chores.active():
				var worker := life.chores.worker
				target = life.agents[worker].position+Vector3.UP*0.92
				if not life.moving[worker]:
					var look: Vector3 = plan.stations[life.action[worker]][1]
					target = target.lerp(look,0.35)
				target -= overview.basis.x*0.51
				zoom = 0.46 if life.moving[worker] else 0.335
				_hold_shot = 1.55
				_shot_target = target
				_shot_zoom = zoom
			elif life.sharing!="" and life._clock<10.0:
				target = (life.agents[0].position+life.agents[1].position)*0.5+Vector3.UP*1.02
				if memory.stories.BOOK[life.sharing].place=="window":
					target.z -= 0.54
				target -= overview.basis.x*0.56
				zoom = 0.35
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
		if not auto_watch or not life.paused:
			_shown_zoom = lerpf(_shown_zoom,zoom,1-exp(-delta*(1.55 if auto_watch else 8.5)))
		overview.size = _overview_height(aspect,_shown_zoom)
		_position_camera(delta)
	plan.pendant_fixture.visible = player!=null or overview.size>7.6
	hud.refresh(delta)


func _position_camera(delta := 0.0) -> void:
	var flat := Vector3(sin(_yaw),0,cos(_yaw))
	var offset := (flat*cos(_pitch)+Vector3.UP*sin(_pitch))*OVERHEAD.length()
	overview.position = _focus+offset
	overview.look_at(_focus)
	overview.cull_mask = plan.fade_walls(flat,delta)


func _advance_orbit(delta: float) -> void:
	var weight := 1.0-exp(-delta*(12.0 if _returning else 25.0))
	_yaw = lerp_angle(_yaw,_wanted_yaw,weight)
	_pitch = lerpf(_pitch,_wanted_pitch,weight)
	if absf(angle_difference(_yaw,_wanted_yaw))<0.0002 and absf(_pitch-_wanted_pitch)<0.0002:
		_yaw = _wanted_yaw
		_pitch = _wanted_pitch
		_returning = false


# 按当前方向投影房屋的长宽和墙高。近景保持用户选好的倍率，不随方位来回推拉。
func _overview_height(aspect: float, zoom: float) -> float:
	var base := maxf(11.8,18.1/aspect)
	var x := absf(sin(_yaw))
	var z := absf(cos(_yaw))
	var height := (12.72*x+9.12*z)*sin(_pitch)+3.38*cos(_pitch)
	var width := 12.72*z+9.12*x
	var fit := maxf(base,maxf(height+0.84,(width+1.15)/aspect))
	return lerpf(base,fit,smoothstep(0.67,1.0,zoom))*zoom


func _manual_zoom() -> void:
	if auto_watch:
		auto_watch = false
		_scale = _shown_zoom


func _stop_drag() -> void:
	_pan = false
	_orbiting = false


func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_stop_drag()
		_last_middle = -1


func _middle_press(event: InputEventMouseButton) -> void:
	_pan = false
	var now := Time.get_ticks_msec()
	var twice := _last_middle>=0 and now-_last_middle<360 and _press_at.distance_to(event.position)<8.0
	_press_at = event.position
	if twice or event.double_click:
		_orbiting = false
		_last_middle = -1
		_wanted_yaw = atan2(OVERHEAD.x,OVERHEAD.z)
		_wanted_pitch = asin(OVERHEAD.normalized().y)
		_returning = true
	else:
		_last_middle = now
		_orbiting = true


func _drag_camera(event: InputEventMouseMotion) -> void:
	if event.relative.is_zero_approx():
		return
	_manual_zoom()
	if _orbiting:
		if event.position.distance_to(_press_at)>5.0 or event.relative.length()>5.0:
			_last_middle = -1
		if _returning:
			_wanted_yaw = _yaw
			_wanted_pitch = _pitch
			_returning = false
		_wanted_yaw = wrapf(_wanted_yaw-event.relative.x*0.0075,-PI,PI)
		_wanted_pitch = clampf(_wanted_pitch+event.relative.y*0.005,deg_to_rad(24),deg_to_rad(82))
		return
	follow = -1
	var factor := overview.size/get_viewport().get_visible_rect().size.y
	var right := overview.basis.x
	var south := right.cross(Vector3.UP)
	_focus -= (right*event.relative.x+south*event.relative.y/sin(_pitch))*factor
	_focus.x = clampf(_focus.x,-6.1,6.1)
	_focus.z = clampf(_focus.z,-4.4,4.4)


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
		_focus = Vector3(0,1.12,0)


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
	_stop_drag()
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


func toggle_seat(body: Node3D = null) -> void:
	if seat:
		player.make_camera_current()
		player.set_input_enabled(true)
		life.moment.guest = false
		life.set_guest_seated(false)
		seat.queue_free()
		seat = null
	elif player and (body or can_sit()) and not life.paused and not _at_breakfast:
		var sofa: bool = body!=null and body==plan.movable.sofa.body
		if sofa and life.moment.active():
			return
		life.moment.guest = sofa
		player.set_input_enabled(false)
		seat = Camera3D.new()
		seat.cull_mask = 1 | Plan.WALK
		var tea: bool = not body or body.get_meta("home_target")=="coffee_table" or body.global_position.distance_to(Plan.TEA_SEAT)<0.30
		_seat_yaw = 0.0
		seat.position = Plan.TEA_SEAT+Vector3(0,1.16,0.14)
		if not tea:
			seat.position = body.global_position
			seat.position.y = 1.16
			_seat_yaw = body.global_rotation.y+PI
			if body.get_meta("home_target")=="round_pouf":
				_seat_yaw = player.get_node("CameraRig").rotation.y
			seat.rotation.y = _seat_yaw
		seat.rotation.x = -0.12
		seat.fov = 74
		add_child(seat)
		seat.make_current()
		life.set_guest_seated(tea)
		sounds.breakfast_cue("chair")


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
	if hud.journal.visible or pantry.visible or mobile.visible:
		return
	if player:
		toggle_view()


func notebook(tab: int) -> void:
	if tab<0 or (hud.journal.visible and hud.journal.tab==tab):
		hud.journal.close()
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
	if life.chores.active():
		if player and player.position.distance_to(life.agents[life.chores.worker].position)>2.6:
			hud.notice("走到她身边，再按 G 搭把手吧")
			return
		life.chores.assist()
		return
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


func interact() -> void:
	if life.paused:
		return
	if breakfast.joined:
		breakfast.help()
		return
	if together.active():
		together.act()
		return
	var target := Focus.pick(self)
	match target.get("action",""):
		"greet": life.greet(target.index,player.position)
		"rise": toggle_seat()
		"sit": toggle_seat(target.body)
		"fridge": pantry.open()
		"plate": breakfast.take_plate()
		"join": breakfast_button()
		"help": accept_offer()
		"diary": notebook(target.index)
		"light": toggle_light(target.index)
		"record":
			life.guest_record = not life.guest_record
			hud.notice("唱针落了下去" if life.guest_record else "收起了你的唱片")
		"tap":
			plan.faucet.visible = not plan.faucet.visible
			_tap_left = 6.0 if plan.faucet.visible else 0.0
			if _tap_left>0:
				sounds.breakfast_cue("wash")
		"water","fold","tea","read": start_activity(target.action)


func _input(event: InputEvent) -> void:
	# 拖到按钮上方松开时，GUI 可能吃掉 release，先解除拖动再交给界面。
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index==MOUSE_BUTTON_MIDDLE:
			_orbiting = false
		elif event.button_index==MOUSE_BUTTON_LEFT:
			_pan = false
	if player or hud.journal.visible or editor.visible or pantry.visible or mobile.visible:
		_stop_drag()
		_last_middle = -1
	# 中键属于住宅镜头，先于 HUD 接收，避免从按钮或提示区起拖时丢掉按下事件。
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_MIDDLE:
		if event.pressed:
			if hud.drawer_open():
				hud.drawer(false)
			_middle_press(event)
		get_viewport().set_input_as_handled()
		return
	elif event is InputEventMouseMotion and (_orbiting or _pan):
		_drag_camera(event)
		get_viewport().set_input_as_handled()
		return
	if mobile.visible:
		if event is InputEventKey:
			mobile.handle(event)
			get_viewport().set_input_as_handled()
		return
	if hud.quiet and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
		hud.quiet_view(false)
		get_viewport().set_input_as_handled()
		return
	if pantry.visible:
		if event is InputEventKey:
			pantry.handle(event)
			get_viewport().set_input_as_handled()
		return
	if editor.visible:
		if event is InputEventKey:
			editor.handle(event)
			get_viewport().set_input_as_handled()
		return
	if hud.journal.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
			match code:
				KEY_ESCAPE: notebook(-1)
				KEY_Q: notebook(0)
				KEY_J: notebook(1)
				KEY_K: notebook(2)
				KEY_N: notebook(3)
				KEY_U: notebook(4)
				KEY_I: pantry.open()
				KEY_1,KEY_2,KEY_3,KEY_4:
					if hud.journal.tab==0:
						start_activity(Memory.TASKS[code-KEY_1])
			get_viewport().set_input_as_handled()
		return
	if player and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and player.is_mouse_captured():
		interact()
		get_viewport().set_input_as_handled()
		return
	if seat and event is InputEventMouseMotion:
		seat.rotation.y = clampf(seat.rotation.y-event.relative.x*player.mouse_sensitivity,_seat_yaw-1.55,_seat_yaw+1.55)
		seat.rotation.x = clampf(seat.rotation.x-event.relative.y*player.mouse_sensitivity,-1.0,0.8)
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or event.echo or not event.pressed:
		return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if key==KEY_F9 or (hud.quiet and key==KEY_ESCAPE):
		hud.quiet_view(not hud.quiet)
		get_viewport().set_input_as_handled()
		return
	if hud.quiet and key in [KEY_O,KEY_Q,KEY_J,KEY_K,KEY_N,KEY_U,KEY_I,KEY_Z,KEY_B,KEY_Y,KEY_R,KEY_G,KEY_F8,KEY_V,KEY_P]:
		hud.quiet_view(false)
	if hud.drawer_open():
		hud.drawer(false)
		if key==KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			return
	if together.task=="tea" and together.phase==Together.Phase.READY and together.nearby and key in [KEY_1,KEY_2,KEY_3]:
		together.act(key-KEY_1)
		get_viewport().set_input_as_handled()
		return
	match key:
		KEY_O: mobile.open()
		KEY_B: breakfast_button()
		KEY_Y: breakfast.take_plate()
		KEY_M: change_layout()
		KEY_Z: editor.begin()
		KEY_I: pantry.open()
		KEY_V: vision_view = not vision_view
		KEY_F8: hud.toggle_dialogue_info()
		KEY_G: accept_offer()
		KEY_Q: notebook(0)
		KEY_J: notebook(1)
		KEY_K: notebook(2)
		KEY_N: notebook(3)
		KEY_U: notebook(4)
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
		KEY_E: interact()
		_: return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if player or hud.journal.visible or editor.visible or pantry.visible or mobile.visible:
		return
	if event is InputEventMouseButton:
		if event.pressed and hud.drawer_open():
			hud.drawer(false)
			get_viewport().set_input_as_handled()
			return
		if event.pressed and not _orbiting and event.button_index==MOUSE_BUTTON_LEFT and plan.fridge.picked(overview,event.position):
			pantry.open()
			get_viewport().set_input_as_handled()
			return
		if event.button_index==MOUSE_BUTTON_LEFT and event.pressed and not _orbiting:
			for i in 2:
				if overview.unproject_position(life.agents[i].position+Vector3.UP*0.9).distance_to(event.position)<40:
					watch(i)
					return
			_pan = true
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_manual_zoom()
			_scale = clampf(_scale * (0.87 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.15),0.29,1.25)
		elif event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
			_stop_drag()
			watch(-1)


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
		player.set_input_enabled(not hud.journal.visible and not mobile.visible)
		player.make_camera_current()


func _can_move_table(index: int) -> bool:
	if seat:
		return false
	if not life.ready_to_live or breakfast.active() or life.meeting in ["meal","album"] or together.active() or life.chores.job=="sweep":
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
	var previous := plan.layout
	var offset := plan.dining.position
	plan.set_layout(index)
	layout.update_nook()
	if not memory.furniture.is_empty() and (layout.validate(layout.snapshot(),life.agents)!="" or not layout.reachable(Life.new_mesh(),life.agents)):
		plan.set_layout(previous,offset)
		layout.update_nook()
		hud.notice("桌边过道太窄了，按 Z 调整家具")
		return
	memory.furniture.erase("table")
	life.rebuild_routes()
	memory.layout = index
	if memory.save():
		hud.notice("餐桌和椅子已移至"+Plan.ARRANGEMENTS[index])
	else:
		hud.notice(memory.warning)
