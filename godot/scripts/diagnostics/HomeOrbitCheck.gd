extends SceneTree

## 在临时小家中发送真实鼠标事件，检查旋转、俯角、选取、遮挡和镜头交接。
const Home := preload("res://scenes/SharedHome/SharedHome.gd")
const Scene := preload("res://scenes/SharedHome/SharedHome.tscn")
const Plan := Home.Plan
var home: Home
var checks := 0
var failed := 0
var center := Vector2(640,360)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(detail)


func _frames(count: int) -> void:
	for n in count:
		await process_frame


func _button(key: MouseButton, down: bool, at: Vector2, twice := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = key
	event.pressed = down
	event.position = at
	event.global_position = at
	event.double_click = twice
	root.push_input(event,true)


func _move(at: Vector2, delta: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = delta
	event.position = at
	event.global_position = at
	root.push_input(event,true)


func _rotate(by: Vector2) -> void:
	_button(MOUSE_BUTTON_MIDDLE,true,center)
	_move(center+by,by)
	_button(MOUSE_BUTTON_MIDDLE,false,center+by)


func _fits() -> bool:
	var bounds := root.get_visible_rect()
	for x in [-6.36,6.36]:
		for z in [-4.56,4.56]:
			for y in [-0.44,2.9]:
				if not bounds.has_point(home.overview.unproject_position(Vector3(x,y,z))):
					return false
	return true


func _run() -> void:
	home = Scene.instantiate()
	home.memory_path = ":memory:"
	home.online_dialogue = false
	root.add_child(home)
	await _frames(16)
	# 默认 HUD、自动跟拍和工具栏都开启时，从界面上直接起拖。
	center = root.get_visible_rect().get_center()
	var from := home.hud._time_tab.get_global_rect().get_center()
	var yaw := home._yaw
	_button(MOUSE_BUTTON_MIDDLE,true,from)
	_move(from+Vector2(84,0),Vector2(84,0))
	_button(MOUSE_BUTTON_MIDDLE,false,from+Vector2(84,0))
	await _frames(16)
	_check(not home.auto_watch and absf(home._yaw-yaw)>0.55 and not home._orbiting,"HUD 按钮上中键拖动接管跟拍")
	home.hud.drawer(true)
	_rotate(Vector2(-64,0))
	await _frames(16)
	_check(not home.hud.drawer_open() and home._yaw>yaw-0.18,"从展开的菜单起拖仍能环绕")
	_button(MOUSE_BUTTON_MIDDLE,true,center,true)
	_button(MOUSE_BUTTON_MIDDLE,false,center)
	home.toggle_pause()
	home.watch(-1)
	home.hud.quiet_view(true)
	center = root.get_visible_rect().get_center()
	await _frames(40)
	var cam := home.overview
	var first := cam.basis
	var anchor := home._focus
	_check(_fits(),"默认全景完整")
	_rotate(Vector2(-PI/0.0075,40))
	var samples := []
	var crossfade := true
	var stationary := true
	var caps: Array[MeshInstance3D] = []
	for part: MeshInstance3D in home.plan.find_children("*","MeshInstance3D",true,false):
		if part.layers in Plan.SIDES and is_equal_approx(part.position.y,Plan.FULL_HEIGHT):
			caps.append(part)
	for frame in 26:
		await process_frame
		for cap in caps:
			stationary = stationary and is_equal_approx(cap.position.y,Plan.FULL_HEIGHT)
		var opacity: float = home.plan._wall_materials[Plan.NORTH].values()[0].get_shader_parameter("wall_opacity")
		samples.append(opacity)
		if opacity>0.0 and opacity<1.0:
			crossfade = crossfade and (cam.cull_mask & Plan.NORTH)==0 and (cam.cull_mask & (Plan.NORTH<<Plan.FADE_SHIFT))!=0
			for part in home.plan._facades[Plan.NORTH]:
				crossfade = crossfade and is_equal_approx(part.get_instance_shader_parameter("wall_opacity"),opacity)
	var intermediate := 0
	var step := 0.0
	for i in range(1,samples.size()):
		step = maxf(step,absf(samples[i]-samples[i-1]))
		if samples[i]>0.0 and samples[i]<1.0:
			intermediate += 1
	_check(intermediate>=5 and step<0.19,"快速转身时墙体逐渐淡出")
	_check(crossfade,"过渡期间使用半透明层，窗景和窗帘同步变化")
	_check(caps.size()==8 and stationary,"木压顶保持原高度")
	_check(first.z.dot(cam.basis.z)<0.32 and home._pitch>0.94,"绕到背面并抬高视角")
	_check(home._focus.is_equal_approx(anchor) and home.life.paused,"环绕不平移、不解除暂停")
	var rear := Plan.OVERVIEW | Plan.SOUTH | Plan.EAST
	_check(cam.cull_mask==rear,"从背面看时北墙和西墙完全淡出")
	_check(not home._orbiting and _fits(),"松开结束，房屋没有被裁掉")
	_check(home.plan._wall_progress[Plan.SOUTH]==1.0 and home.plan._wall_progress[Plan.EAST]==1.0,"背侧两面墙恢复不透明")
	for side in Plan.SIDES:
		var matched := true
		var opacity := 1.0 if side in [Plan.SOUTH,Plan.EAST] else 0.0
		for mat in home.plan._wall_materials[side].values():
			matched = matched and is_equal_approx(mat.get_shader_parameter("wall_opacity"),opacity)
		for part in home.plan._facades[side]:
			matched = matched and is_equal_approx(part.get_instance_shader_parameter("wall_opacity"),opacity)
		_check(matched,"墙与窗饰透明度同步 %d"%side)
	var fridge := cam.unproject_position(home.plan.fridge.global_position+Vector3.UP*1.12)
	_button(MOUSE_BUTTON_LEFT,true,fridge)
	_button(MOUSE_BUTTON_LEFT,false,fridge)
	await _frames(4)
	_check(home.pantry.visible and root.get_camera_3d()!=cam,"从背面点开冰箱")
	var back := cam.basis
	_rotate(Vector2(120,20))
	home.pantry.close()
	await _frames(30)
	_check(not home.pantry.visible and root.get_camera_3d()==cam and back.is_equal_approx(cam.basis),"冰箱近景期间不能转动房子")
	home.editor.begin()
	await _frames(6)
	_check(home.editor.visible and home.editor._pick(cam.unproject_position(home.plan.table_at()))=="table","布置模式保留正向平面选取")
	home.editor.cancel()
	await _frames(6)
	_check(back.is_equal_approx(cam.basis) and cam.cull_mask==rear,"布置结束恢复朝向与外墙")
	home.toggle_view()
	await _frames(3)
	_check(home.player!=null and root.get_camera_3d().cull_mask==(1|Plan.WALK),"进屋后四面外墙完整")
	_rotate(Vector2(101,0))
	home.toggle_view()
	await _frames(5)
	_check(back.is_equal_approx(cam.basis),"回到俯视仍为之前的角度")
	home.hud.quiet_view(true)
	_button(MOUSE_BUTTON_WHEEL_UP,true,center)
	await _frames(35)
	var zoom := home._scale
	_check(zoom<1.0,"旋转后仍可滚轮缩放")
	var pan := Vector2(38,-29)
	var at := center+Vector2(61,-11)
	var held: Vector3 = Plane(Vector3.UP,0).intersects_ray(cam.project_ray_origin(at),cam.project_ray_normal(at))
	_button(MOUSE_BUTTON_LEFT,true,at)
	_move(at+pan,pan)
	_button(MOUSE_BUTTON_LEFT,false,at+pan)
	await _frames(2)
	_check(cam.unproject_position(held).distance_to(at+pan)<1.0,"反向视角平移仍然跟手")
	var after := home._focus
	for click in 2:
		_button(MOUSE_BUTTON_MIDDLE,true,center)
		_button(MOUSE_BUTTON_MIDDLE,false,center)
	await _frames(35)
	_check(cam.basis.is_equal_approx(first) and home._focus.is_equal_approx(after) and home._scale==zoom,"双击回正保留焦点与缩放")
	home.watch(-1)
	await _frames(32)
	_rotate(Vector2(-60,-230))
	await _frames(25)
	_check(is_equal_approx(home._pitch,deg_to_rad(24)),"限制低角度")
	_rotate(Vector2(40,260))
	await _frames(25)
	_check(is_equal_approx(home._pitch,deg_to_rad(82)),"限制高角度")
	for i in 12:
		_rotate(Vector2(-TAU/12.0/0.0075,0))
		await _frames(16)
		_check(_fits() and cam.basis.is_finite(),"整圈旋转时轮廓完整 %d"%i)
	home.watch(0)
	_rotate(Vector2(92,-38))
	await _frames(35)
	_check(home.follow==0 and home._focus.distance_to(home.life.agents[0].position+Vector3.UP*0.72)<0.02,"跟随时可围绕角色旋转")
	_button(MOUSE_BUTTON_MIDDLE,true,center)
	home.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(not home._orbiting,"切出窗口后解除拖动")
	_button(MOUSE_BUTTON_MIDDLE,true,center,true)
	_button(MOUSE_BUTTON_MIDDLE,false,center)
	await _frames(36)
	_check(cam.basis.is_equal_approx(first) and home.follow==0,"原生中键双击保留跟随")
	home.queue_free()
	await _frames(3)
	print("HOME_ORBIT_CHECK checks=",checks," failures=",failed)
	quit(int(failed>0))
