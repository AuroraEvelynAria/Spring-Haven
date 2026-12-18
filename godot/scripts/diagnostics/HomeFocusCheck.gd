extends SceneTree

## 在独立小家里测试真实碰撞体、提示与动作，不读写玩家手记。
const Focus := preload("res://scenes/SharedHome/HomeFocus.gd")
const Home := preload("res://scenes/SharedHome/SharedHome.gd")
const Scene := preload("res://scenes/SharedHome/SharedHome.tscn")
var h: Home
var camera: Camera3D
var checks := 0
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(note)


func aim(x: float,z: float,p: Vector3,kind: String) -> void:
	h.player.position = Vector3(x,0.02,z)
	camera.global_position = Vector3(x,1.55,z)
	camera.look_at(p)
	var hit := Focus.pick(h)
	check(hit.get("action","")==kind,"%s -> %s 预期 %s，得到 %s" % [camera.global_position,p,kind,hit])
	h.hud.refresh(0)
	if not hit.is_empty():
		check(h.hud._tip.visible and h.hud._tip.text=="E   ·   "+hit.hint,"提示匹配 "+kind)
	var n := 0
	for control in [h.hud._tip,h.hud._plate,h.hud._breakfast_action,h.hud._activity,h.hud._offer,h.hud._story]:
		if control.visible:
			n += 1
	check(n<=1,"第一人称只能有一个操作提示")


func press() -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_E
	e.pressed = true
	root.push_input(e,true)
	e.pressed = false
	root.push_input(e,true)


func _run() -> void:
	h = Scene.instantiate()
	h.memory_path = ":memory:"
	h.online_dialogue = false
	root.add_child(h)
	for n in 24:
		await physics_frame
	h.toggle_view()
	await physics_frame
	camera = root.get_camera_3d()
	h.player.set_process(false)
	h.player.set_physics_process(false)
	h.life.set_process(false)
	h.life.sleeping = [true,true]
	h.life.offer = "read"
	h.life.quiet_title = "留着灯"
	aim(-4.2,-2.92,Vector3(-3.49,0.62,-4),"read")
	aim(-4.2,-2.92,Vector3(-3.1,1.01,-4),"read")
	aim(-4.51,-2.1,Vector3(-5.98,1.2,-2.3),"read")
	aim(-4.26,-2.6,Vector3(-3.13,0.5,-3.11),"sit")
	aim(-4.02,-1.11,Vector3(-5.3,0.42,-0.71),"sit")
	aim(-4.44,-3.25,Vector3(-5.64,0.48,-3.87),"water")
	aim(-1.5,-2.4,Vector3(-1.68,1.28,-3.86),"light")
	press()
	check(h.sun.lamp_modes[0]!=0,"书房灯")
	aim(1.9,-3.3,Vector3(0.48,1.1,-3.55),"diary")
	press()
	check(h.hud.journal.visible and h.hud.journal.tab==4 and Focus.pick(h).is_empty(),"衣柜打开家务簿")
	h.notebook(-1)
	aim(3.19,-1.36,Vector3(3.19,0.65,-2.8),"fold")
	aim(4.22,-2.45,Vector3(5.29,0.61,-3.16),"fold")
	aim(4.26,-2.9,Vector3(4.42,1,-4.03),"light")
	aim(4.26,-1.62,Vector3(4.34,0.5,-0.36),"diary")
	aim(4.26,-1.62,Vector3(5.52,0.31,-1.27),"sit")
	aim(-2.1,2.05,Vector3(-3.38,0.6,0.66),"sit")
	press()
	check(h.seat!=null and h.seat.global_position.distance_to(Vector3(-3.38,1.16,0.66))<0.04,"坐到沙发上")
	press()
	check(h.seat==null and root.get_camera_3d()==camera,"起身")
	aim(-4.12,2.04,Vector3(-5.5,0.58,2),"sit")
	aim(-4.21,3.11,Vector3(-3.33,0.35,2.1),"sit")
	aim(-4.31,3.14,Vector3(-5.66,0.62,3.89),"water")
	aim(-2.13,2.89,Vector3(-2.96,0.83,4.06),"record")
	press()
	check(h.life.guest_record,"放唱片")
	press()
	check(not h.life.guest_record,"收唱片")
	aim(-4.81,1.67,Vector3(-4.95,1.23,0.58),"light")
	aim(4.74,1.93,Vector3(5.8,0.86,1.12),"diary")
	aim(4.74,2.45,Vector3(5.9,1.1,2.23),"tap")
	press()
	check(h.plan.faucet.visible,"开水")
	press()
	check(not h.plan.faucet.visible,"关水")
	aim(4.61,2.98,Vector3(5.8,1.1,2.97),"tea")
	aim(4.54,3.84,Vector3(5.52,0.42,3.87),"diary")
	aim(4.4,2.04,Vector3(4.39,1,0.56),"fridge")
	press()
	check(h.pantry.visible and Focus.pick(h).is_empty(),"冰箱内禁用室内交互")
	h.pantry.close()
	h.pantry.tick(1)
	aim(4.4,-0.85,Vector3(4.39,1,0.56),"")
	for layout in 3:
		h.plan.set_layout(layout)
		await physics_frame
		var p := h.plan.table_at()
		aim(p.x,p.z+1.47,p+Vector3.UP*0.77,"diary")
		aim(p.x,p.z+1.47,p+Vector3.UP*2.1,"light")
		for i in 2:
			var seat := p+h.plan.seat_offset(i)
			aim(seat.x,seat.z-0.88,seat+Vector3.UP*0.63,"sit")
	h.layout.move("sofa",[-326,65,2])
	await physics_frame
	aim(-2.1,2.05,Vector3(-3.26,0.6,0.65),"sit")
	press()
	check(h.seat!=null and cos(h.seat.rotation.y)>0.98,"旋转后坐向跟随沙发")
	press()
	var shelf: Dictionary = h.plan.movable.shelf
	h.layout.Catalog.set_out(shelf,true)
	await physics_frame
	aim(-3.26,-1.6,Vector3(-3.25,1.1,-0.34),"read")
	h.layout.Catalog.set_out(shelf,false)
	await physics_frame
	aim(-3.26,-1.6,Vector3(-3.25,1.1,-0.34),"")
	h.toggle_pause()
	check(Focus.pick(h).is_empty(),"暂停禁止交互")
	h.toggle_pause()
	h.life.sleeping = [false,false]
	aim(-4.51,-2.1,Vector3(-5.98,1.2,-2.3),"read")
	press()
	check(h.together.task=="read","从书架发起共读")
	h.hud.refresh(0)
	check(h.hud._activity.visible and not h.hud._tip.visible,"邀约期间只留活动提示")
	h.queue_free()
	await process_frame
	print("HOME_FOCUS_CHECK checks=%d failures=%d" % [checks,errors])
	quit(1 if errors else 0)
