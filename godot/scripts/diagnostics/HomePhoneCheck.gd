extends SceneTree

## 独立旅程。需要图形渲染器来验证真实照片，headless 仅验证相册、临时档与 UI。
const Scene := preload("res://scenes/SharedHome/SharedHome.tscn")
const Home := preload("res://scenes/SharedHome/SharedHome.gd")
const Phone := preload("res://scenes/SharedHome/HomePhone.gd")
var h: Home
var checks := 0
var failed := 0
var live := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	root.push_input(e)
	e = e.duplicate()
	e.pressed = false
	root.push_input(e)
	for frame in 3:
		await process_frame


func _tap(x: int, y: int) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = h.mobile.device.get_global_transform()*Vector2(x,y)
	e.global_position = e.position
	e.pressed = true
	root.push_input(e,true)
	e = e.duplicate()
	e.pressed = false
	root.push_input(e,true)
	for frame in 3:
		await process_frame


func _open(path: String) -> void:
	h = Scene.instantiate()
	h.memory_path = path
	h.online_dialogue = false
	h.memory.stories.complete("half",1,14)
	root.add_child(h)
	h.life._rng.seed = 824
	for j in 20:
		await process_frame


func _close() -> void:
	h.queue_free()
	for j in 5:
		await process_frame


func _run() -> void:
	root.get_node("UITuner").suppress = true
	var path := "user://diagnostics/phone-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	await _open(path)
	var p := h.life.phone
	var ui := h.mobile
	_check(p.albums==[[],[]] and not p.temporary,"两位住户的相册各自从空白开始")
	await _key(KEY_O)
	for n in 10:
		await process_frame
	_check(ui.visible and ui.app=="home" and not h.life.paused,"打开手机后住户继续活动")
	await _tap(116,518)
	_check(ui.app=="camera" and p.watching==0,"桌面进入小玲的相机")
	if DisplayServer.get_name()!="headless":
		await _tap(168,548)
		for n in 1950:
			await process_frame
			if p.active==0 and p._live:
				live = live or (ui._live.visible and p.bodies[0].visible and not p.bodies[1].visible)
			if not p.albums[0].is_empty():
				break
		_check(live,"手机举起时镜头实时取景")
		_check(not p.albums[0].is_empty() and ui.app=="photo" and ui.selected.manual,"经玩家请求实拍")
		if not p.albums[0].is_empty():
			var img := Image.load_from_file(p.albums[0][0].file)
			_check(img.get_size()==Vector2i(600,800) and img.get_pixel(75,600)!=img.get_pixel(329,185),"竖幅照片有画面")
			_check(p.lens.cull_mask==(1|h.plan.WALK) and p.view.find_world_3d()==h.get_world_3d(),"只使用住宅完整墙面、不含 HUD")
		await _key(KEY_ESCAPE)
		_check(ui.app=="album","从照片回相册")
		await _tap(95,52)
		_check(ui.who==1 and ui.app=="album","点击顶部切换小奈的手机")
		p.request(1)
		p.request(1)
		_check(not p.pending[1],"取消请求")
		await _key(KEY_O)
		for n in 4800:
			await process_frame
			if p._automatic.min()>0:
				break
		_check(p._automatic.min()>0,"无人操作，两人自行拍照")
		_check(not p.albums[0].is_empty() and not p.albums[1].is_empty() and not p.albums[0].front().manual and not p.albums[1].front().manual,"自主来源正确")
		_check(not p.albums[0].is_empty() and not p.albums[1].is_empty() and p.albums[0].front().file.get_base_dir()!=p.albums[1].front().file.get_base_dir(),"两人的文件夹隔离")
	else:
		await _key(KEY_SPACE)
		_check(not p.pending[0] and p.albums[0].is_empty(),"无渲染器时不伪造照片")
		ui.close()
	var sample := Image.create(24,32,false,Image.FORMAT_RGB8)
	sample.fill(Color("578852"))
	for i in 11:
		var id: int = p.albums[0].size()+1
		_check(p._store(0,p._row(id,h.memory.day,1080,1,"book",true),sample),"相册写入")
	var total: int = p.albums[0].size()
	var auto: Array = p._automatic.duplicate()
	await _close()
	await _open(path)
	p = h.life.phone
	ui = h.mobile
	_check(p.albums[0].size()==total and p.albums[0][0].id==total and p._automatic==auto,"读档恢复照片和当天已拍标记")
	h.toggle_pause()
	ui.open()
	ui.who = 0
	ui._show("album")
	await _key(KEY_RIGHT)
	_check(ui.page==1,"翻到第二页")
	await _tap(70,176)
	_check(ui.app=="photo" and ui.selected.id==total-9,"点击缩略图查看")
	await _key(KEY_LEFT)
	_check(ui.selected.id==total-8,"跨页回看")
	await _key(KEY_O)
	_check(h.life.paused and h.hud.visible,"收起后恢复原暂停状态")
	h.toggle_pause()
	h.toggle_view()
	await _key(KEY_O)
	_check(h.player and not h.player.input_enabled,"第一人称操作手机时不误触家具")
	await _key(KEY_O)
	_check(h.player and h.player.input_enabled,"关闭后恢复第一人称")
	_check(h.dialogue.requests==0,"不发出对话请求")
	await _close()
	await _open(path+".other")
	_check(h.life.phone.albums==[[],[]],"跨旅程隔离")
	await _close()
	await _open(":memory:")
	p = h.life.phone
	_check(p.temporary and p._store(0,p._row(1,1,300,0,"book",true),sample) and p.albums[0][0].file=="","临时参观不落盘")
	await _close()
	print("HOME_PHONE_CHECK checks=",checks," failures=",failed)
	quit(int(failed>0))
