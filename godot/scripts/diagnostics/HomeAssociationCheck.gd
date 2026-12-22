extends SceneTree

## 单独旅程，模拟服务。给风铃放一段不在预设物件表中的往事，验证开口、改道和存档。
const Scene := preload("res://scenes/SharedHome/SharedHome.tscn")
const Home := preload("res://scenes/SharedHome/SharedHome.gd")
const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
var home: Home
var checks := 0
var failed := 0


class LocalCore:
	var slot := "test-A"
	var calls := []
	var delay := false
	signal release
	var reply := {"reason":"ok","lines":["这风铃听着像掰饼干呢。","这次兔子耳朵可别烤塌了。"],
		"sources":["primary","primary"],"topic":"moon","memory_day":11,"actions":["cook","cook"]}

	func get_save_id() -> String:
		return slot

	func is_active() -> bool:
		return true

	func home_dialogue(scene: Dictionary) -> Dictionary:
		calls.append(scene)
		if delay:
			await release
		return reply


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(label)


func _guard_cases(d, core) -> void:
	var args := ["开心","自在"]
	var options := [[11,"moon"]]
	core.delay = true
	d.prepare("associate","day","bell",0,args,"",0,options)
	core.slot = "test-B"
	core.release.emit()
	_check(d._ready_pair.is_empty(),"切档时不接纳旧旅程的决定")
	core.slot = "test-A"
	core.delay = false
	d._last = -d.COOLDOWN_MS
	d.prepare("associate","day","bell",0,args,"",0,[[10,"moon"]])
	_check(d._ready_pair.is_empty(),"同一事件也必须核对发生日")
	d._last = -d.COOLDOWN_MS
	core.reply.actions = ["cook","teleport"]
	d.prepare("associate","day","bell",0,args,"",0,options)
	_check(d._ready_pair.is_empty(),"不能执行未知动作")
	core.reply.actions = ["cook","cook"]
	d.cancel()
	d._last = -d.COOLDOWN_MS
	core.calls.clear()


func _run() -> void:
	root.get_node("UITuner").suppress = true
	home = Scene.instantiate()
	home.memory_path = "user://diagnostics/assoc-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	home.online_dialogue = false
	root.add_child(home)
	var life := home.life
	var m := home.memory
	var d := home.dialogue
	life._rng.seed = 91
	for f in 24:
		await physics_frame
	home.toggle_pause()
	life._finish()
	life._clock = 8
	life._offer_due = INF
	life._next_meeting = INF
	life.chores._next = INF
	life.moment._retry = INF
	m.day = 24
	m.hour = 13.0
	home.sun.hour = 13.0
	var events := [[2,"aloud"],[5,"duet"],[11,"moon"],[12,"bell"],[23,"pillow"]]
	for row in events:
		m.stories.complete(row[1],row[0],9)
		m.synced_days[row[1]] = row[0]
	m.stories.discard_synced(m.synced_days)
	home.plan.show_stories(m)
	d.set_process(false)
	var core := LocalCore.new()
	d.setup(m,core,"test-A")
	d.enabled = true
	_guard_cases(d,core)
	life.agents[1].position = Vector3(2.6,0,2.4)
	life.agents[0].position = Vector3(-2.49,0,-2.32)
	life.agents[0].get_node("VisualPivot").rotation = Vector3.ZERO
	life.visuals[0].head.rotation = Vector3.ZERO
	life.agents[0].call("look_toward",home.plan._chime.position,2.0)
	var said := []
	life.speech.connect(func(who,words): said.append([who,words]))
	await physics_frame
	_check(life.reminiscence.spotter(life,"bell")==0,"小玲看见风铃")
	home.toggle_pause()
	for f in 1100:
		await process_frame
		if not m.stories.associations.is_empty():
			break
	print("ASSOCIATION ",m.stories.associations," said=",said," actions=",life.action," source=",d.model_lines," paths=",life.failures," reason=",d.reason)
	_check(core.calls.size()==1 and core.calls[0].event=="associate" and core.calls[0].cue=="bell","一轮决定，不再请求预设对白")
	_check(not core.calls.is_empty() and not core.calls[0].options.has([23,"pillow"]),"昨天的经历暂时不取")
	_check(said.size()==2 and said[0][0]==0 and said[1][0]==1 and d.model_lines==2,"先看到的人开口，另一人回应")
	_check(life.action==["cook","dish"],"都想做点心时分工，不抢同一个站位")
	_check(m.stories.associations==[[24,11,"moon","bell"]] and m.stories.revisited.is_empty(),"记住物件和实际想起的事，不冒充风铃剧本")
	var fresh := Memory.new()
	fresh.open(home.memory_path)
	_check(fresh.stories.recalled_today(24) and fresh.stories.recently_discussed("moon",25),"重进不重复，隔天换话题")
	_check(fresh.stories.considered_day==24,"已请求的日期随旅程保存")
	for item in life.reminiscence.OBJECTS:
		_check(life.reminiscence.spotter(life,item) in [-1,0,1],"能对实际物件检查视线 "+item)
	_check("风铃" in fresh.stories.last_recollection() and "月亮" in fresh.stories.last_recollection(),"故事簿能看出联想的来由")
	_check(not FileAccess.get_file_as_string(home.memory_path).contains("掰饼干"),"存档不记逐字稿")
	for frame in 400:
		await process_frame
		if not life.moving.has(true):
			break
	_check(not life.moving.has(true) and life.failures==0,"两人走到各自的位置")
	home.queue_free()
	for f in 6:
		await process_frame
	print("HOME_ASSOCIATION_CHECK checks=",checks," failures=",failed)
	quit(int(failed>0))
