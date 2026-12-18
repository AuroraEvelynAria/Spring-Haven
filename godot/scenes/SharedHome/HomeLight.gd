extends Node3D

const Plan := preload("res://scenes/SharedHome/HomePlan.gd")
const BACKDROP := preload("res://scenes/SharedHome/home_backdrop.gdshader")
const SKY := preload("res://scenes/SharedHome/home_sky.gdshader")
const PERIODS := [9.0,17.4,21.0]

var hour := 17.4
var darkness := 0.0
var golden := 1.0
var lamp_modes := [0,0,0,0]
var energy := [0.0,0.0,0.0,0.0]
var _occupied := [0.0,0.0,0.0,0.0]
var _env := Environment.new()
var _sun := DirectionalLight3D.new()
var _window := SpotLight3D.new()
var _sky := ShaderMaterial.new()
var _back := ShaderMaterial.new()
var _fill: Array[OmniLight3D] = []
var _plan: Plan
var _jump: Tween


func setup(plan: Plan) -> void:
	_plan = plan
	var world := WorldEnvironment.new()
	world.environment = _env
	_env.background_mode = Environment.BG_SKY
	_env.sky = Sky.new()
	_sky.shader = SKY
	_env.sky.sky_material = _sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.ssao_enabled = RenderingServer.get_current_rendering_method()=="forward_plus"
	add_child(world)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 25.0
	_sun.light_angular_distance = 0.72
	_sun.shadow_bias = 0.028
	add_child(_sun)
	# 让侧窗的实际墙洞和窗框裁出光束。只启用朝阳一侧，压低补光避免冲白。
	_window.light_color = Color("ffcb8c")
	_window.light_specular = 0.07
	_window.spot_range = 13.2
	_window.spot_attenuation = 0.26
	_window.spot_angle = 22
	_window.spot_angle_attenuation = 0.7
	_window.shadow_enabled = true
	_window.shadow_bias = 0.105
	_window.shadow_normal_bias = 1.75
	_window.shadow_blur = 0.8
	add_child(_window)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(90,90)
	var backdrop := MeshInstance3D.new()
	backdrop.mesh = floor_mesh
	backdrop.position.y = -0.51
	backdrop.layers = Plan.PLAN
	_back.shader = BACKDROP
	_back.render_priority = -10
	floor_mesh.material = _back
	backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(backdrop)
	for p in Plan.CENTERS:
		var bounce := OmniLight3D.new()
		bounce.position = p+Vector3.UP*2.12
		bounce.omni_range = 2.18 # 房间中央的柔光不到隔墙，主灯保留实体阴影。
		bounce.omni_attenuation = 0.85
		bounce.light_specular = 0.08
		add_child(bounce)
		_fill.append(bounce)
	tick(0.0,[])


func jump_period() -> void:
	var target: float = PERIODS[0]
	if hour>=6.0 and hour<16.5:
		target = PERIODS[1]
	elif hour>=16.5 and hour<19.25:
		target = PERIODS[2]
	if _jump:
		_jump.kill()
	_jump = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var end := target+24.0 if target<hour else target
	_jump.tween_method(_set_hour,hour,end,1.6)


func _set_hour(value: float) -> void:
	hour = fposmod(value,24.0)


func toggle(i: int) -> String:
	# 再按一次反转灯态，第三次交回自动控制。
	if lamp_modes[i]==0:
		lamp_modes[i] = -1 if energy[i]>0.2 else 1
	elif abs(lamp_modes[i])==1:
		lamp_modes[i] *= -2
	else:
		lamp_modes[i] = 0
	return Plan.ROOMS[i] + [" · 自动照明"," · 已开灯"," · 已关灯"][int(lamp_modes[i]!=0)+int(lamp_modes[i]<0)]


func period() -> String:
	return "night" if darkness>0.54 else ("gold" if golden>0.50 else "day")


func clock_text() -> String:
	return "%02d:%02d" % [floori(hour),floori(fposmod(hour,1.0)*60.0)]


func tick(delta: float, occupants: Array, rate := 1.0) -> void:
	if not _jump or not _jump.is_running():
		_set_hour(hour + delta*rate/13.0)
	var solar := sin((hour-6.0)*TAU/24.0)
	darkness = 1.0-smoothstep(-0.39,0.095,solar)
	golden = 1.0-smoothstep(0.10,0.66,absf(solar))
	# 清晨从餐厨东窗进入，傍晚转到西窗，夜里的方位连续绕回。
	var azimuth := 90.0+(hour-6.0)*15.0
	_sun.rotation_degrees = Vector3(-lerpf(15,58,clampf(solar,0,1)),azimuth,0)
	_sun.light_color = Color("fff2d8").lerp(Color("ffae65"),golden).lerp(Color("929ee6"),darkness)
	var camera := get_viewport().get_camera_3d()
	var overhead := camera != null and camera.projection==Camera3D.PROJECTION_ORTHOGONAL
	var side := 1.0 if hour<12 else -1.0
	var angle := smoothstep(6,12,hour if side>0 else 24-hour)
	var sunbeam := (1.0-smoothstep(0.13,0.88,angle))*(1.0-darkness)
	_window.visible = sunbeam>0.001
	if _window.visible:
		_window.position = Vector3(12.3*side,3.56+angle*3.8,1.14+angle*3.0)
		_window.look_at(Vector3(6.28*side,1.67,2.2))
		_window.light_energy = sunbeam*0.78
		_window.light_color = Color("ffd393") if side>0 else Color("ffa563")
	_sun.light_energy = lerpf(lerpf(0.18,0.225,golden) if overhead else 0.94,0.11,darkness)*(1-0.43*sunbeam)
	_env.ambient_light_energy = lerpf(0.485+0.078*golden,0.41,darkness)
	_env.ambient_light_color = Color("f9f5ff").lerp(Color("edccff"),golden).lerp(Color("929bd8"),darkness)
	for mat in [_back,_sky]:
		mat.set_shader_parameter("night",darkness)
		mat.set_shader_parameter("golden",golden)
	_plan.cloth.set_shader_parameter("evening",golden)
	_plan.cloth.set_shader_parameter("blue_hour",darkness)
	_plan.horizon.set_shader_parameter("opacity",maxf(golden,darkness))
	_plan.horizon.set_shader_parameter("blue_hour",darkness)
	for actor in occupants:
		_occupied[Plan.room_at(actor.position)] = 5.4
	for i in 4:
		_occupied[i] -= delta
		var wanted := (0.16*golden + darkness) * (1.0 if _occupied[i]>0 else 0.0)
		if i==1:
			wanted *= _plan.sleep_light
			if _plan.leave_light:
				wanted = maxf(wanted,darkness*0.42)
		if lamp_modes[i]!=0:
			wanted = 1.0 if lamp_modes[i]>0 else 0.0
		energy[i] = move_toward(energy[i],minf(1,wanted),delta*1.65)
		_plan.lamps[i].light_energy = energy[i]*[0.69,0.48,0.79,0.94][i]
		_plan.shades[i].emission_energy_multiplier = energy[i] * 1.54
		_fill[i].light_color = Color("ffdec0").lerp(Color("ffb578"),golden).lerp(Color("aab3ff"),darkness)
		_fill[i].light_energy = lerpf(0.22+0.08*golden,0.16,darkness) + energy[i]*0.105
