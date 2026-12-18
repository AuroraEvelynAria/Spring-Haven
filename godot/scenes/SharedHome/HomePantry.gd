extends Control

## 打开同一台实体冰箱。近景只换相机、暂停小家，退出后回到原先的视角。
const Paper := preload("res://scripts/ui/MorningPaper.gd")
const Fridge := preload("res://scenes/SharedHome/HomeFridge.gd")
var _home: Node3D
var _fridge: Fridge
var _camera := Camera3D.new()
var _back: Camera3D
var _resume := false
var _closing := false
var _panel := PanelContainer.new()
var _message: Label
var _bread: Label
var _eggs: Label
var _eat: Button
var _add: Button


func _label(parent: Control, words: String, size_pt: int, color: Color) -> Label:
	var l := Label.new()
	parent.add_child(l)
	l.text = words
	l.add_theme_font_override("font",Paper.HAND)
	l.add_theme_color_override("font_color",color)
	l.add_theme_font_size_override("font_size",size_pt)
	return l


func _button(parent: Control, words: String, callback: Callable, accent := false) -> Button:
	var b := Button.new()
	b.text = words
	b.focus_mode = FOCUS_NONE
	b.add_theme_font_override("font",Paper.HAND)
	b.add_theme_font_size_override("font_size",18)
	Paper.text_color(b,Paper.PAPER if accent else Paper.PINE)
	b.add_theme_color_override("font_disabled_color",Color("998f80"))
	b.add_theme_stylebox_override("normal",Paper.sheet(Paper.PINE if accent else Paper.KRAFT,14,11))
	b.add_theme_stylebox_override("hover",Paper.sheet(Paper.MOSS if accent else Color("f6d4a1"),14,11))
	b.add_theme_stylebox_override("pressed",Paper.sheet(Paper.MOSS,14,11))
	b.add_theme_stylebox_override("disabled",Paper.sheet(Color("f2ebdb"),14,11))
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func build(home: Node3D) -> void:
	_home = home
	_fridge = home.plan.fridge
	home.add_child(_camera)
	_camera.cull_mask = Fridge.INSIDE
	# 近景只显示真实冰箱，避免透过俯视裁墙看到卧室，或被路过的角色挡住。
	var backdrop := MeshInstance3D.new()
	var paper := QuadMesh.new()
	paper.size = Vector2(64,8)
	var wash := ShaderMaterial.new()
	wash.shader = Shader.new()
	wash.shader.code = """shader_type spatial;
render_mode unshaded, fog_disabled;
void fragment() {
	vec2 p = SCREEN_UV;
	vec3 cream = mix(vec3(0.90,0.835,0.694),vec3(0.708,0.803,0.71),p.y);
	float grain = fract(sin(dot(floor(FRAGCOORD.xy),vec2(12.9898,78.233))) * 43758.5453);
	float sun = smoothstep(0.22,0.24,p.x+p.y*0.74)-smoothstep(0.48,0.50,p.x+p.y*0.74);
	float shadow = 1.0-smoothstep(0.0,1.0,length((p-vec2(0.378,0.914))*vec2(5.7,24.0)));
	ALBEDO = cream+vec3(0.055,0.047,0.035)*sun + (grain-0.5)*0.021-vec3(0.23,0.22,0.20)*shadow;
}"""
	paper.material = wash
	backdrop.mesh = paper
	backdrop.layers = Fridge.INSIDE
	backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	backdrop.position.z = -4.0
	_camera.add_child(backdrop)
	var softbox := OmniLight3D.new()
	_camera.add_child(softbox)
	softbox.layers = Fridge.INSIDE
	softbox.light_cull_mask = Fridge.INSIDE
	softbox.position = Vector3(-0.68,0.72,-0.25)
	softbox.light_color = Color("ffe7cb")
	softbox.light_specular = 0.22
	softbox.omni_range = 3.1
	softbox.light_energy = 0.12
	softbox.shadow_enabled = true
	softbox.shadow_bias = 0.024
	softbox.shadow_normal_bias = 0.32
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 2.42
	_camera.near = 0.01
	hide()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_panel)
	_panel.add_theme_stylebox_override("panel",Paper.sheet(Paper.PAPER,23,23,true))
	_panel.custom_minimum_size.x = 300
	_panel.mouse_filter = MOUSE_FILTER_STOP
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",12)
	_panel.add_child(column)
	var title := HBoxContainer.new()
	title.add_child(Paper.Sprig.new())
	_label(title,"小家的冰箱",25,Paper.PINE)
	column.add_child(title)
	_label(column,"早饭用的食材",16,Paper.MOSS)
	_bread = _label(column,"",20,Paper.INK)
	_bread.add_theme_stylebox_override("normal",Paper.sheet(Color("fae3bc"),14,9))
	_eggs = _label(column,"",20,Paper.INK)
	_eggs.add_theme_stylebox_override("normal",Paper.sheet(Color("dcead6"),14,9))
	_message = _label(column,"",17,Paper.PINE)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(250,68)
	_add = _button(column,"补一份三人早餐    R",restock,true)
	_eat = _button(column,"吃片果酱吐司    E",eat)
	_button(column,"关上冰箱    Esc",close)
	resized.connect(_frame)
	_panel.resized.connect(_frame)


func _frame() -> void:
	if not visible or size.y<1:
		return
	_panel.position = Vector2(size.x-_panel.size.x-48,(size.y-_panel.size.y)*0.5)
	var center := _fridge.global_position+Vector3(0.53,1.015,0.20)
	_camera.position = center+Vector3(0.0,0.235,1.63)
	_camera.look_at(center)
	_camera.size = maxf(2.39,4.1*size.y/size.x)


func in_reach() -> bool:
	if not _home.player:
		return true
	if _home.seat or _home._at_breakfast:
		return false
	var at: Vector3 = _home.player.position
	if at.z<1.0 or at.distance_to(Fridge.AT)>2.5:
		return false
	var eye: Vector3 = _home.get_viewport().get_camera_3d().global_position
	var ray := PhysicsRayQueryParameters3D.create(eye,Fridge.AT+Vector3(0,1.2,0.49),1)
	return _home.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func open() -> void:
	if visible or not _home.life.ready_to_live:
		return
	if _home.hud.journal.visible:
		_home.notebook(-1)
	if _home.life.chores.job=="supply":
		_home.hud.notice("小玲正在往冰箱里放东西，等她放好吧")
		return
	if not in_reach():
		_home.hud.notice("走到餐厨的冰箱门前，按 I 打开")
		return
	_home._pan = false
	_back = get_viewport().get_camera_3d()
	_resume = not _home.life.paused
	if _resume:
		_home.toggle_pause()
	if _home.player:
		_home.player.set_input_enabled(false)
		_home.player.set_mouse_captured(false)
	_closing = false
	_home.hud.hide()
	_camera.make_current()
	_home.plan.pendant_fixture.hide()
	_home.sounds.breakfast_cue("cup")
	show()
	_frame()
	_update("")


func _update(message: String) -> void:
	var house = _home.memory.house
	_bread.text = "厚切吐司                 %d 片" % house.bread
	_eggs.text = "新鲜鸡蛋                 %d 颗" % house.eggs
	_add.disabled = house.bread==house.CAPACITY and house.eggs==house.CAPACITY
	_eat.disabled = house.bread==0 or house.snack_day==_home.memory.day
	var meals := floori(mini(house.bread,house.eggs)/3.0)
	_message.text = "还够三个人吃 %d 顿早饭。\n小奈把草莓酱放在了下一层。" % meals if meals>0 else "早饭不够三人份了，\n要顺手添点食材吗？"
	if message!="":
		_message.text = message
	if _closing:
		_add.disabled = true
		_eat.disabled = true


func _changed(message: String, cue: String) -> void:
	_home.sounds.breakfast_cue(cue)
	_fridge.stock(_home.memory.house)
	_update(message if _home.memory.save() else _home.memory.warning)


func restock() -> void:
	if not _closing and _home.memory.house.restock():
		_changed("吐司放上层，鸡蛋排在下面。\n够明天三个人一起吃啦。","plate")


func eat() -> void:
	if not _closing and _home.memory.house.snack(_home.memory.day):
		_changed("抹上草莓酱，一片刚好。\n她们给你留的那份还在原处。" if _home.memory.has_plate() else "抹上草莓酱，一片刚好。\n嘴角好像还沾了一点。","bite")


func close() -> void:
	if _closing:
		return
	_closing = true
	_update("关好门，冷气就不会溜走了。")


func tick(delta: float) -> void:
	_fridge.step(delta,not _closing)
	if not _closing or _fridge.fraction>0:
		return
	hide()
	_back.make_current()
	_home.hud.show()
	_home.plan.pendant_fixture.visible = _home.player!=null or _home.overview.size>7.6
	if _resume:
		_home.toggle_pause()
	if _home.player:
		_home.player.set_input_enabled(true)
		_home.player.set_mouse_captured(true)
	_home.sounds.breakfast_cue("clear")


func handle(event: InputEventKey) -> void:
	if event.pressed and not event.echo:
		match event.physical_keycode if event.physical_keycode else event.keycode:
			KEY_ESCAPE,KEY_I: close()
			KEY_R: restock()
			KEY_E: eat()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
		close()
