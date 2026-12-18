extends SceneTree

## 用真实小家的物理空间测射线。在非 headless 下还对拍点灯、关灯和禁用投影的差异。
const Home := preload("res://scenes/SharedHome/SharedHome.gd")
const Scene := preload("res://scenes/SharedHome/SharedHome.tscn")
const Plan := preload("res://scenes/SharedHome/HomePlan.gd")
var home: Home
var checks := 0
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		push_error(message)
		errors += 1


func _look(at: Vector3, target: Vector3) -> void:
	var actor := home.life.agents[0]
	actor.position = at
	var pivot := actor.get_node("VisualPivot") as Node3D
	var d := target-at
	pivot.rotation = Vector3(0,atan2(-d.x,-d.z),0)
	home.life.visuals[0].head.rotation = Vector3.ZERO


func _run() -> void:
	home = Scene.instantiate()
	home.online_dialogue = false
	home.memory_path = ":memory:"
	root.add_child(home)
	for i in 22:
		await physics_frame
	home.toggle_pause()
	var life := home.life
	var eye := Vector3.UP*1.35
	life.agents[1].position = Vector3(-4.1,0,-2.85)
	var friend := life.visuals[1].head.global_position
	_look(Vector3(-4.1,0,1.65),friend)
	await physics_frame
	_check(not life.sees_friend(0),"书房实墙后不能看见同伴")
	_check(not life.can_see(0,friend),"切墙俯视不能影响物理遮挡")
	_look(Vector3(-1.43,0,1.67),Vector3(-1.43,0,-2.3))
	life.agents[1].position = Vector3(-1.43,0,-2.3)
	await physics_frame
	_check(life.sees_friend(0),"敞开的门可以看见同伴")
	_check(life.can_see(0,Vector3(-1.43,0,-1.5)+eye),"前方空地可见")
	_check(not life.can_see(0,Vector3(-1.43,0,3.5)+eye),"背后不可见")
	_check(not life.can_see(0,Vector3(-1.43,0,-8.2)+eye),"视距以外不可见")
	life.sleeping[0] = true
	_check(not life.sees_friend(0),"睡着时不观察")
	life.sleeping[0] = false
	_look(Vector3(4.4,0,1.72),Vector3(4.4,0,0.1))
	_check(not life.can_see(0,Vector3(4.4,1.32,0.105)),"冰箱遮挡住背后的物件")
	_look(Vector3(2.75,0,3.64),home.plan.table_at())
	_check(life.can_see(0,home.plan.table_at()+Vector3.UP*0.87),"看得见桌上食物")
	_check(not life.can_see(0,home.plan.table_at()+Vector3.UP*0.08),"桌板下的东西不可见")
	_look(Vector3(3.65,0,-1.42),home.plan.table_at())
	_check(not life.can_see(0,home.plan.table_at()+Vector3.UP*0.87),"不能从卧室隔墙看见早餐")
	home.toggle_view()
	home.player.position = Vector3(3.7,0,2.56)
	await physics_frame
	_check(not life.can_see(0,home.player.position+eye,home.player),"不能隔墙看玩家")
	_look(Vector3(4.5,0,3.65),home.player.position)
	await physics_frame
	_check(life.can_see(0,home.player.position+eye,home.player),"能看见面前的玩家")
	home.toggle_view()
	life.agents[0].position = Vector3(4.08,0,2.37)
	life.agents[1].position = Vector3(1.58,0,2.37)
	var sun := home.sun
	var lamps := home.plan.lamps
	sun.hour = 22
	sun.tick(0.9,life.agents,0)
	_check(sun.energy[0]>0.1,"离开后短暂留灯")
	for i in 6:
		sun.tick(1.0,life.agents,0)
	_check(sun.energy[3]>0.91 and sun.energy[0]<0.1,"只有餐厨点灯")
	sun.tick(6,[],0)
	_check(sun.energy[3]==0,"无人后自动熄灯")
	sun.lamp_modes[3] = 1
	sun.tick(1,[],0)
	_check(sun.energy[3]==1 and lamps[3].shadow_enabled,"手动灯与投影")
	sun.hour = 12
	sun.tick(1,[],0)
	var noon := sun._sun.rotation
	sun.hour = 17.5
	sun.tick(1,[],0)
	_check(sun._sun.shadow_enabled and not noon.is_equal_approx(sun._sun.rotation),"太阳角度随时间变化")
	if DisplayServer.get_name()!="headless":
		home.hud.hide()
		home.watch(-1)
		home._focus = Vector3(2.3,0.88,1.55)
		home._scale = 0.56
		for i in 45:
			await process_frame
		sun.lamp_modes = [-1,-1,-1,-1]
		var morning := await _picture("morning",7.25)
		sun._window.shadow_enabled = false
		var flat := await _picture("morning_flat",7.25)
		sun._window.shadow_enabled = true
		var day := await _picture("noon",12)
		var sunset := await _picture("sunset",17.55)
		sun._sun.shadow_enabled = false
		var unshaded := await _picture("no_sun_shadow",17.55)
		sun._sun.shadow_enabled = true
		var dark := await _picture("dark",22)
		sun.lamp_modes[3] = 1
		var lamp := await _picture("lamp",22)
		lamps[3].shadow_enabled = false
		var no_shadow := await _picture("no_lamp_shadow",22)
		var sun_diff := _changed(sunset,unshaded)
		var lamp_diff := _changed(lamp,no_shadow)
		print("Changed samples at 4px stride: sun=",sun_diff," lamp=",lamp_diff," lights=",_changed(dark,lamp))
		_check(_changed(morning,flat)>100,"早餐窗光有可见投影")
		_check(sun_diff>100,"实机日光投影有可见像素差")
		_check(lamp_diff>100,"实机吊灯投影有可见像素差")
		_check(_changed(morning,day)>1000 and _changed(lamp,dark)>1000,"晨光日间与灯光变化")
	home.queue_free()
	for i in 6:
		await process_frame
	print("HOME_LIGHT_SIGHT_CHECK checks=",checks," failures=",errors)
	quit(int(errors>0))


func _picture(tag: String, hour: float) -> Image:
	home.sun.hour = hour
	home.sun.tick(1,[],0)
	for i in 5:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var folder := OS.get_environment("HAVEN_SHOTS")
	if folder!="":
		image.save_png(folder+"/lamp_"+tag+".png")
	return image


func _changed(a: Image, b: Image) -> int:
	var count := 0
	for y in range(0,a.get_height(),4):
		for x in range(0,a.get_width(),4):
			if absf(a.get_pixel(x,y).get_luminance()-b.get_pixel(x,y).get_luminance())>0.035:
				count += 1
	return count
