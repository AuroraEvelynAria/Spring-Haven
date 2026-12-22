extends SceneTree

## 独立旅程。默认、转向沙发，两套角色。另用 -- --observe 从空相册等到她们自己拍照、分享。
const Scene := preload("res://scenes/SharedHome/SharedHome.tscn")
const Home := preload("res://scenes/SharedHome/SharedHome.gd")
var home: Home
var checks := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(label)


func _frames(count: int) -> void:
	for f in count:
		await process_frame


func _run() -> void:
	root.get_node("UITuner").suppress = true
	home = Scene.instantiate()
	home.memory_path = "user://diagnostics/moment-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	home.online_dialogue = false
	root.add_child(home)
	home.life._rng.seed = 89
	await _frames(16)
	if "--observe" in OS.get_cmdline_user_args():
		await _observe()
	else:
		await _exercise()
	home.queue_free()
	await _frames(5)
	print("HOME_PHOTO_MOMENT_CHECK checks=",checks," failures=",failed)
	quit(int(failed>0))


func _observe() -> void:
	var life := home.life
	_check(life.phone.albums==[[],[]],"初次回家，相册为空")
	var saw := false
	for frame in 8200:
		await process_frame
		if life.moment.viewing>1.8 and life.moment.screen:
			saw = true
		if saw and not life.moment.active():
			break
	_check(saw and not life.moment.active(),"无人操作，自行入座、出示照片、起身")
	_check(home.memory.viewed_photos.max()>0 and life.failures==0,"看过真实相片且寻路成功")


func _exercise() -> void:
	var life := home.life
	var moment := life.moment
	var phone := life.phone
	life._finish()
	life._next_meeting = 1000.0
	life._offer_due = 1000.0
	home.sun.hour = 15.0
	home.memory.hour = 15.0
	moment._retry = 0.0
	_check(not moment.consider(life),"空相册不生成虚构照片")
	for i in 2:
		var picture := Image.create_empty(90,120,false,Image.FORMAT_RGB8)
		picture.fill(Color.CORAL if i==0 else Color.SEA_GREEN)
		_check(phone._store(i,phone._row(1,1,823,2,"friend",false),picture),"测试照片存入独立相册")
	var sofa: Node3D = home.plan.movable.sofa.item
	sofa.hide()
	moment._retry = 0.0
	_check(not moment.consider(life),"收纳沙发后不触发")
	sofa.show()
	moment.guest = true
	moment._retry = 0.0
	_check(not moment.consider(life),"不给已入座的玩家重叠分配坐位")
	moment.guest = false
	home.layout.move("sofa",[-338,66,2])
	life.rebuild_routes()
	moment._retry = INF
	await _frames(8)
	moment._retry = 0.0
	_check(not moment.consider(life),"朝墙的沙发没有入座通道，跳过这次邀约")
	home.layout.move("sofa",[-338,66,0])
	life.rebuild_routes()
	await _frames(8)
	for i in 2:
		if i==1:
			home.memory.day += 1
			home.sun.hour = 14.0
			home.memory.hour = 14.0
			home.layout.move("sofa",[100,-180,1])
			life.rebuild_routes()
			await _frames(10)
		moment._retry = 0.0
		_check((moment.active() or moment.consider(life)) and moment.owner==i,"两人轮流从各自的相册选照片")
		if not moment.active():
			return
		var tested := false
		var contact := 0.0
		var turns := 0.0
		for frame in 1100:
			await process_frame
			if not moment.active():
				break
			if moment.viewing<1.7 or moment.viewing>7.7:
				continue
			var holder := life.visuals[i]
			var side: int = moment._side[i]
			var hand := 0 if side==1 else 1
			var anchor := phone.bodies[i].to_global(Vector3(-side*0.045,-0.031,0.003))
			contact = maxf(contact,holder.contact_point(hand).distance_to(anchor))
			turns = maxf(turns,absf(holder.torso_turn))
			if tested:
				continue
			tested = true
			var texture: Texture2D = moment.screen.mesh.material.albedo_texture
			_check(texture.get_image().get_pixel(10,10)==phone.texture(phone.albums[i][0]).get_image().get_pixel(10,10),"屏幕使用本人的原始相片")
			_check(phone.bodies[i].visible and not phone.bodies[1-i].visible,"只有分享者举起一台手机")
			for doll in life.visuals:
				var pos := sofa.to_local(doll.global_position)
				_check(doll.seat_weight>0.99 and absf(pos.x)<0.40 and absf(pos.z-0.219)<0.01,"坐垫与朝向跟随实际家具")
				if doll.human:
					var rig := doll.human
					var hip := rig.rig.to_global(rig._at("左足"))
					_check(absf(hip.y-moment.CUSHION-0.10)<0.04,"髋部落在坐面上方")
			var before := moment.viewing
			home.toggle_pause()
			await _frames(5)
			_check(moment.viewing==before,"暂停冻结照片和动作")
			home.toggle_pause()
		print("ALBUM owner=",i," contact=",contact," turn=",turns," routes=",life.failures)
		_check(tested and contact<0.007 and turns>0.10,"握持误差小于七毫米且转身看同伴")
		_check(not moment.active() and not phone.bodies[i].visible and life.failures==0,"起身后恢复日程")
		_check(not home.plan.stations.has("sofa_l") and not home.plan.stations.has("sofa_r"),"撤销临时站点")
		var memory := Home.Memory.new()
		memory.open(home.memory_path)
		_check(memory.photo_day==home.memory.day and memory.viewed_photos[i]==1,"读档还记得一起看过的照片")
		_check(memory.photo_history[i]==[1],"看过的照片保留相册标记")
		moment._retry = 0.0
		_check(not moment.consider(life),"同天不会重复")
	home.memory.day += 1
	_check(not moment.consider(life),"跨天也不重播旧照片")
	moment._retry = 0.0
	var extra := Image.create_empty(90,120,false,Image.FORMAT_RGB8)
	phone._store(0,phone._row(2,home.memory.day,850,0,"book",true),extra)
	_check(moment.consider(life),"新照片可以再分享")
	life.invite()
	_check(not moment.active() and life.meeting=="tea" and home.memory.viewed_photos[0]==1,"邀约打断时不误记完成")
	_check(home.memory.photo_history[0]==[1],"提前结束不标记新照片")
