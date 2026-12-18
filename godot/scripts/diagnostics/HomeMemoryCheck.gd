extends SceneTree

## Run with --fixed-fps 60. Isolated save names even when run from the editor.
const HOME := preload("res://scenes/SharedHome/SharedHome.tscn")
const Home := preload("res://scenes/SharedHome/SharedHome.gd")
const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const Together := preload("res://scenes/SharedHome/HomeTogether.gd")
const Phase := Together.Phase
var _checks := 0
var _errors := 0
var _home: Home
var _test_path := "user://diagnostics/home_memory_%d_%d.json" % [OS.get_process_id(),Time.get_ticks_usec()]


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	_checks += 1
	if not ok:
		_errors += 1
		push_error(detail)


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event)


func _open() -> void:
	_home = HOME.instantiate()
	_home.memory_path = _test_path
	_home.online_dialogue = false
	root.add_child(_home)
	_home.life._rng.seed = 151
	for i in 20:
		await physics_frame


func _until(phase: int) -> bool:
	for i in 1200:
		if _home.together.phase==phase:
			return true
		await physics_frame
	_check(false,"等待协作阶段超时 %d，当前活动 %s" % [phase,_home.together.task])
	return false


func _select(n: int) -> void:
	_press(KEY_Q)
	await process_frame
	_check(_home.hud.journal.visible and _home.life.paused,"打开邀约时暂停")
	_press(KEY_1+n)
	_check(_home.together.task==Memory.TASKS[n] and not _home.life.paused,"进入合作 "+Memory.TASKS[n])
	await _until(Phase.READY)
	for i in 10:
		await physics_frame


func _run() -> void:
	await _open()
	var memory := _home.memory
	_check(memory.page==0 and memory.entries.is_empty(),"初次回家没有伪造记忆")
	_press(KEY_P)
	_press(KEY_J)
	_press(KEY_ESCAPE)
	_check(_home.life.paused and not _home.hud.journal.visible,"关闭手记时保持原暂停状态")
	_press(KEY_P)
	await _select(1)
	_press(KEY_E)
	for i in 30:
		await physics_frame
	_press(KEY_X)
	_check(memory.page==0 and not _home.together.active(),"取消不应写进度")
	await _select(1)
	_press(KEY_E)
	_press(KEY_E)
	_press(KEY_J)
	var before := _home.together.progress
	for i in 40:
		await physics_frame
	_check(_home.together.progress==before,"翻手记不应消耗动作时间")
	_press(KEY_J)
	await _until(Phase.FINISHED)
	_check(memory.page==1 and memory.bond==[0,1] and _home.plan._bookmark.visible,"翻到第一页")
	_press(KEY_E)
	await _until(Phase.FINISHED)
	_check(memory.page==2 and memory.bond==[0,1],"连读只增加一次默契")
	_press(KEY_X)
	await _select(2)
	_press(KEY_E)
	await _until(Phase.FINISHED)
	_check(memory.done("fold") and _home.plan._quilt.scale.z<0.5,"叠毯子")
	_press(KEY_X)
	_home.start_activity("fold")
	_check(not _home.together.active() and memory.counts[2]==1,"同日不能反复叠毯")
	await _select(3)
	_press(KEY_E)
	await _until(Phase.FINISHED)
	_check(memory.done("water") and _home.plan._blooms[0].visible,"浇花后开花")
	_press(KEY_X)
	await _select(0)
	_press(KEY_2)
	await _until(Phase.FINISHED)
	_check(memory.flavour==1 and memory.bond==[2,2],"记住蜂蜜口味和两人各自默契")
	_press(KEY_X)
	_check(_home.life.meeting=="tea","泡茶后赴约")
	_press(KEY_TAB)
	_press(KEY_F)
	for i in 1700:
		if _home.plan.guest_cup.visible:
			break
		await physics_frame
	_check(memory.counts[4]==1 and memory.bond==[3,3],"给同桌的玩家留一杯")
	_check("蜂蜜" in _home.hud._bubble.text,"端茶时认出口味")
	_check(_home.plan.biscuits.visible,"有默契后主动留点心")
	_press(KEY_F)
	_press(KEY_TAB)
	_press(KEY_J)
	await process_frame
	_check(_home.hud.journal.visible and memory.entries.size()==6,"显示六条真实经历")
	_press(KEY_ESCAPE)
	_check(_home.dialogue._child.is_empty(),"不应接触真实对话服务")
	var clock := memory.hour
	_home.queue_free()
	await process_frame
	await process_frame
	await _open()
	memory = _home.memory
	_check(absf(memory.hour-clock)<0.05,"时钟续接")
	_check(memory.entries.size()==6 and memory.bond==[3,3],"重新进入后保留事件和默契")
	_check(memory.page==2 and memory.next_page()==3 and "第 2 页" in memory.recall(1),"接上书签")
	_check(memory.flavour==1 and "蜂蜜" in memory.recall(0),"记得你的饮品")
	_check(_home.plan._blooms[0].visible and _home.plan._quilt.scale.z<0.5,"重建家务后的房间")
	for i in 320:
		await physics_frame
	_check(_home.life.offer=="read" and "第 3 页" in _home.hud._bubble.text,"主动邀请玩家续读")
	_press(KEY_G)
	_check(_home.together.task=="read" and _home.life.offer.is_empty(),"接受邀约")
	_press(KEY_X)
	_press(KEY_TAB)
	_home.player.position = Vector3(-3.77,0.05,-2.0)
	await process_frame
	await process_frame
	_press(KEY_R)
	_check(_home.together.task=="read","走到书桌边就近共读")
	_press(KEY_TAB)
	await _until(Phase.READY)
	_press(KEY_E)
	await _until(Phase.FINISHED)
	_check(memory.page==3,"离开后继续下一页")
	_press(KEY_X)
	_home.sun.hour = 23.9999
	memory.hour = _home.sun.hour
	for i in 5:
		await physics_frame
	_check(memory.day==2 and not memory.done("fold") and not memory.done("water"),"跨日更新家务")
	_check(_home.plan._quilt.scale.z>0.9 and _home.plan._blooms[0].visible,"毯子重新铺开，花继续生长")
	_check(_home.life.failures==0,"协作中的寻路")
	_home.queue_free()
	await process_frame
	await process_frame
	_test_files()
	for suffix in ["",".bak",".bad",".bad.bak"]:
		if FileAccess.file_exists(_test_path+suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(_test_path+suffix))
	print("HOME_MEMORY_CHECK checks=%d failures=%d" % [_checks,_errors])
	quit(int(_errors>0))


func _test_files() -> void:
	var bad := FileAccess.open(_test_path,FileAccess.WRITE)
	bad.store_string("{")
	bad.close()
	var copy := Memory.new()
	copy.open(_test_path)
	_check(copy.page==3 and not copy.warning.is_empty(),"主文件受损，从备份找回手记")
	_check(copy.save(),"恢复后可写")
	var blank := Memory.new()
	blank.open(_test_path+".bad")
	for i in 19:
		blank.record("read")
	_check(blank.entries.size()==Memory.LIMIT and blank.page==3,"限长并支持重读")
	_check(not blank.record("tea",50) and not blank.record("unknown"),"拒绝无效活动")
	for suffix in [".bad",".bad.bak"]:
		bad = FileAccess.open(_test_path+suffix,FileAccess.WRITE)
		bad.store_string("{}")
		bad.close()
	var broken := Memory.new()
	broken.open(_test_path+".bad")
	_check(not broken.save() and FileAccess.get_file_as_string(_test_path+".bad")=="{}","坏存档保留原样")
