extends SceneTree

## 模拟时间只写进独立诊断存档。真实经过一次保存、重新进入、听故事、改布局和吃早饭。
const Scene := preload("res://scenes/SharedHome/SharedHome.tscn")
const Home := preload("res://scenes/SharedHome/SharedHome.gd")
const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const Phase := preload("res://scenes/SharedHome/HomeBreakfast.gd").Phase
const BASE := 1700000000
var path := "user://diagnostics/home_away_%d_%d.json" % [OS.get_process_id(),Time.get_ticks_usec()]
var home: Home
var checks := 0
var failures := 0
var voices := []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(title)


func _key(key: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.pressed = true
	root.push_input(e,true)
	e = e.duplicate()
	e.pressed = false
	root.push_input(e,true)


func _open() -> void:
	home = Scene.instantiate()
	home.online_dialogue = false
	home.memory_path = path
	voices.clear()
	home.life.speech.connect(func(who, words): voices.append([who,words]))
	root.add_child(home)
	home.life._rng.seed = 824
	for i in 18:
		await process_frame


func _close() -> void:
	home.queue_free()
	for i in 5:
		await process_frame


func _rewrite(data: Dictionary) -> void:
	var f := FileAccess.open(path,FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()


func _skip(seconds: int) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	data.away.saved = int(Time.get_unix_time_from_system())-seconds
	_rewrite(data)


func _clock_tests() -> void:
	var m := Memory.new()
	for id in m.stories.BOOK:
		if id!="found":
			_check(m.away.SHARES.has(id) and m.away.SHARES[id].size()>=2,"离线故事都有分享台词 "+id)
	_check(not m.away.resume(m,BASE),"旧手记没有时间戳时不补算")
	m.away.saved_at = BASE
	_check(not m.away.resume(m,BASE-120) and m.day==1,"系统时间倒退")
	m.hour = 19
	m.stories.complete("crease",1,18.0)
	_check(m.away.resume(m,BASE+14*3600),"跨夜")
	_check(m.day==2 and is_equal_approx(m.hour,9.0),"现实时间流速")
	_check(m.breakfast_stage==3 and m.has_plate(),"早餐收好但留一份")
	_check(m.stories.seen.get("secret")==2 and m.stories.seen.get("jam")==2 and not m.stories.unsettled(),"悄悄留果酱，和好")
	_check(m.bond==[0,0] and m.entries.is_empty(),"没有玩家贡献")
	var size := m.away.rows.size()
	_check(not m.away.resume(m,BASE+14*3600) and m.away.rows.size()==size,"重复读入不重复结算")
	m = Memory.new()
	m.hour = 22
	m.stories.complete("alarm",1,21.1)
	m.away.saved_at = BASE
	m.away.resume(m,BASE+12*3600)
	_check(m.stories.seen.get("dawn")==2 and not m.stories.promised() and m.has_plate(),"践约看晨光，之后吃早餐")
	m = Memory.new()
	m.hour = 20
	m.breakfast_day = 1
	m.breakfast_stage = 3
	m.away.saved_at = BASE
	m.away.resume(m,BASE+13*3600)
	_check(m.cook==1 and m.stories.seen.get("turn")==2 and m.stories.seen.get("apron")==2,"昨天留灯，今天小奈做饭")
	for stage in 3:
		m = Memory.new()
		m.hour = [6.83,7.5,8.33][stage]
		m.breakfast_day = m.day
		m.breakfast_stage = stage
		m.breakfast_help = 1 if stage==0 else 5
		m.away.saved_at = BASE
		m.away.resume(m,BASE+3*3600)
		_check(m.breakfast_stage==3 and m.entries.size()==1 and m.entries[0][3]==m.breakfast_help,"只结算真正参与的步骤 %d" % stage)
		_check(m.has_plate()==(stage==0),"吃过的不留，未吃的留 %d" % stage)
	m = Memory.new()
	m.hour = 9.6
	m.breakfast_stage = 1
	m.breakfast_day = 1
	m.breakfast_help = 3
	m.away.saved_at = BASE
	m.away.resume(m,BASE+1200)
	_check(m.entries.size()==1 and m.has_plate() and m.breakfast_stage==3,"错过固定早餐时刻时仍收尾")
	m = Memory.new()
	m.hour = 11.3
	m.away.saved_at = BASE
	m.away.resume(m,BASE+740)
	_check(m.away.pending=="bell" and m.day==1,"短暂离开")
	m.away.resume(m,BASE+86400*500)
	_check(m.day==8 and m.away.capped and m.away.rows.size()<=24 and m.stories.history.size()<=32,"长时间离开有上限")
	_check(m.stories.seen.has("mill") and m.stories.seen.has("ribbons"),"小物件跨日延续")
	m = Memory.new()
	m.open(path)
	m.hour = 16.0
	_check(m.save(),"全新存档")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	data.version = 4
	data.erase("away")
	data.erase("furniture")
	_rewrite(data)
	m = Memory.new()
	m.open(path)
	_check(m.hour==16.0 and m.away.saved_at==0 and m.save(),"第 4 版手记迁移")
	_skip(86400)


func _drag(key: String, shift: Vector3) -> void:
	var start := home.layout.center(key)
	var mouse := InputEventMouseButton.new()
	mouse.position = home.overview.unproject_position(start)
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	root.push_input(mouse,true)
	await process_frame
	var motion := InputEventMouseMotion.new()
	motion.position = home.overview.unproject_position(start+shift)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion,true)
	await process_frame
	mouse = mouse.duplicate()
	mouse.pressed = false
	mouse.position = motion.position
	root.push_input(mouse,true)
	await process_frame


func _run() -> void:
	_clock_tests()
	await _open()
	var m := home.memory
	_check(m.day==2 and m.has_plate() and home.plan.covered.visible,"重进时，餐桌留有吐司")
	_check(home.plan._chime.visible and not home.plan._pinwheel.visible,"风铃与进度一致")
	_check(home.plan.keepsakes.flowers.visible==m.stories.seen.has("daisy"),"花瓶与故事一致")
	for i in 185:
		await process_frame
	_check(voices.size()>=2 and voices[0][0]==1 and voices[1][0]==0 and "风铃" in voices[1][1],"主动分享、轮流接话")
	_check(m.away.pending.is_empty(),"讲完标记已读")
	_key(KEY_N)
	_check(home.hud.journal.visible and home.hud.journal.tab==3 and home.hud.journal._story_rows.size()==m.away.rows.size(),"N 只看这次离家发生的事")
	for i in m.away.rows.size():
		home.hud.journal._read_story(i)
	_key(KEY_ESCAPE)
	_key(KEY_Z)
	await process_frame
	_check(home.editor.visible and home.life.paused,"Z 布置，暂停走动")
	var old := home.plan.table_at()
	await _drag("table",Vector3(-3.8,0,-2.4))
	_check(home.plan.table_at().is_equal_approx(old),"拒绝把餐桌摆到门口")
	var shift := Vector3(-0.4,0,0.4)
	await _drag("table",shift)
	_check(home.plan.table_at().is_equal_approx(old+shift),"鼠标拖动桌椅")
	_key(KEY_U)
	_check(home.plan.table_at().is_equal_approx(old),"撤销")
	await _drag("table",shift)
	var stool := home.layout.center("pouf")
	await _drag("pouf",Vector3(-1.4,0,1.3))
	_check(home.layout.center("pouf").is_equal_approx(stool),"不能穿墙")
	await _drag("pouf",Vector3(-2.6,0,0.0))
	_check(not home.layout.center("pouf").is_equal_approx(stool),"移动卧室圆凳")
	_key(KEY_ENTER)
	_check(home.editor.visible and home.editor._blocked.is_equal_approx(home.plan.stations.bed[0]),"圆凳堵住床边通路时标出不可达位置")
	_key(KEY_U)
	await _drag("pouf",Vector3(-2.6,0,0.8))
	await _drag("lamp0",Vector3(0.6,0,0.1))
	_check(is_equal_approx(home.plan.lamps[0].position.x,-1.08),"落地灯光跟着走")
	await _drag("reading",Vector3(1.5,0,-0.2))
	_key(KEY_R)
	_check(home.layout.pose("reading")[2]==1,"旋转阅读椅")
	_key(KEY_ENTER)
	_check(not home.editor.visible and not home.life.paused and m.furniture.size()==4,"保存四件摆设并继续")
	_check(home.plan.covered.global_position.distance_to(home.plan.table_at())<1.25,"盖着的盘子跟桌子一起移动")
	var poses := home.layout.snapshot()
	var total := m.away.rows.size()
	await _close()
	await _open()
	_check(home.memory.away.rows.size()==total and home.memory.away.pending=="" and home.memory.day==2,"重进保留手记，不重播")
	_check(home.layout.snapshot()==poses and home.plan.table_at().is_equal_approx(old+shift),"自定义布局跨重启")
	_key(KEY_P)
	_key(KEY_Z)
	home.editor.reset()
	_key(KEY_ESCAPE)
	_check(home.life.paused and home.layout.snapshot()==poses,"放弃修改，恢复先前暂停状态")
	_key(KEY_P)
	_key(KEY_Y)
	_check(not home.memory.has_plate() and not home.plan.covered.visible,"吃掉留饭")
	_key(KEY_B)
	_key(KEY_Z)
	_check(home.breakfast.active() and not home.editor.visible,"早餐中保护餐桌")
	var seated := false
	var washed := false
	for i in 3900:
		await process_frame
		var b := home.breakfast
		if b.phase==Phase.EAT:
			var aligned := b.seated==[true,true]
			for n in 2:
				aligned = aligned and home.life.visuals[n].global_position.distance_to(home.plan.chairs[n ^ b.cook].global_position)<0.14
			seated = seated or aligned
		if b.phase==Phase.WASH:
			washed = washed or (home.plan.faucet.visible and home.plan.napkin.visible)
		if not b.active():
			break
	_check(seated and washed and home.memory.breakfast_stage==3 and home.life.failures==0,"新位置入座、洗碗、无寻路失败")
	_check(home.memory.stories.seen.get("thanks")==3,"记得玩家吃过留饭")
	print("AWAY furniture=",poses," seated=",seated," washed=",washed," failures=",home.life.failures)
	home.memory.hour = 22.5
	home.sun.hour = 22.5
	await _close()
	_skip(3600*3)
	await _open()
	_check(voices.is_empty() and home.life.sleeping==[true,true] and home.memory.away.pending=="nightlight","深夜回家，不吵醒她们")
	await _close()
	for suffix in ["",".bak"]:
		if FileAccess.file_exists(path+suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("HOME_AWAY_CHECK checks=",checks," failures=",failures)
	quit(int(failures>0))
