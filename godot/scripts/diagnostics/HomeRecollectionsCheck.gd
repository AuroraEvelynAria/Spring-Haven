extends SceneTree

const Scene := preload("res://scenes/SharedHome/SharedHome.tscn")
const Home := preload("res://scenes/SharedHome/SharedHome.gd")
const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
var home: Home
var checks := 0
var failed := 0


class LocalCore:
	var allowed := false
	var slot := "test-A"
	var inquiries := []

	func get_save_id() -> String:
		return slot

	func is_active() -> bool:
		return true

	func home_recollection(save_id: String, day: int, topic: String) -> bool:
		inquiries.append([save_id,day,topic])
		return allowed


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(label)


func _look(at: Vector3, target: Vector3) -> void:
	var actor := home.life.agents[0]
	actor.position = at
	var d := target-at
	actor.get_node("VisualPivot").rotation = Vector3(0,atan2(-d.x,-d.z),0)
	home.life.visuals[0].head.rotation = Vector3.ZERO


func _run() -> void:
	root.get_node("UITuner").suppress = true
	home = Scene.instantiate()
	home.memory_path = "user://diagnostics/revisit-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	home.online_dialogue = false
	root.add_child(home)
	var life := home.life
	if "--observe" in OS.get_cmdline_user_args():
		life._rng.seed = 824
		var s := home.memory.stories
		for frame in 84000:
			await process_frame
			if home.memory.day>=9:
				break
		_check(home.memory.day>=9 and not s.revisited.is_empty(),"新旅程无人操作，自己留下物件、遇见物件、重提旧事")
		_check(life.failures==0 and not s.activities.is_empty(),"日常活动和重温均未卡住")
		_check(s.revisited.values().size()==_unique_dates(s.revisited),"每天至多聊一件旧事")
		print("AUTONOMOUS_RECOLLECTION days=",home.memory.day," first=",s.first_days," revisited=",s.revisited," routes_failed=",life.failures)
		await _finish()
		return
	life._rng.seed = 71
	for frame in 20:
		await physics_frame
	home.toggle_pause()
	life._finish()
	life._clock = 6.0
	life._offer_due = INF
	life._next_meeting = INF
	life.moment._retry = INF
	var m := home.memory
	var r := life.reminiscence
	var s := m.stories
	home.sun.hour = 13.0
	m.hour = home.sun.hour
	m.day = 4
	s.complete("jam",1,8.0)
	home.plan.show_stories(m)
	var marker: Node3D = home.plan.keepsakes.markers
	life.agents[1].position = Vector3(-1.4,0,-1.5)
	life.sleeping[1] = true
	_look(Vector3(-3.6,0,-2.2),marker.position)
	await physics_frame
	_check(r.spotter(life,"jam")==0,"书房里能看见草莓书签")
	marker.hide()
	_check(r.spotter(life,"jam")==-1,"隐藏的物件不触发回忆")
	marker.show()
	_look(Vector3(-3.6,0,-2.2),Vector3.ZERO)
	await physics_frame
	_check(r.spotter(life,"jam")==-1,"身后的物件不触发回忆")
	var old := marker.position
	marker.position = Vector3(-4.1,1.3,-1.0)
	_look(Vector3(-4.1,0,1.5),marker.position)
	await physics_frame
	_check(r.spotter(life,"jam")==-1,"近在咫尺也不能穿墙认出书签")
	marker.position = old
	_look(Vector3(-3.6,0,-2.2),marker.position)
	life.sleeping[1] = false
	await physics_frame
	_check(not r.consider(life),"还没过五天，不重复刚发生的事")
	for n in range(2,41):
		m.day = n
		s.complete("packed",n,8.0)
	s.complete("jam",39,9.0)
	m.synced_days.jam = 39
	s.discard_synced(m.synced_days)
	_check(m.save(),"第一次经历已翻出手账，最近一次发生在昨天")
	var reopened := Memory.new()
	reopened.open(home.memory_path)
	_check(reopened.stories.first_days.get("jam")==1 and reopened.stories.seen.jam==39,"存档区分很久以前和昨天")
	var core := LocalCore.new()
	home.dialogue.set_process(false)
	home.dialogue.setup(m,core,"test-A")
	life._clock += 1
	_check(not r.consider(life) and core.inquiries==[["test-A",1,"jam"]],"核对最初的经历，归档后不主动重提")
	life._clock += 31
	core.allowed = true
	_check(not r.consider(life) and core.inquiries.size()==2,"等待两份记忆确认")
	life._clock += 0.5
	core.slot = "test-B"
	_check(not r.consider(life),"切档后许可失效")
	core.slot = "test-A"
	life._clock += 4
	r.consider(life)
	life._clock += 0.5
	_check(r.consider(life) and r.first==0 and r.day==1,"亲眼看见的人先开口")
	life._finish()
	_check(s.revisited.is_empty(),"被打断不算聊完")
	life.chores._next = life._clock+32.0
	life._clock += 0.5
	_look(Vector3(-3.6,0,-2.2),marker.position)
	life.agents[0].call("look_toward",marker.position,2.0)
	var said := []
	life.speech.connect(func(i,words): said.append([i,words]))
	home.toggle_pause()
	for frame in 900:
		await process_frame
		if s.revisited.has("jam"):
			break
	_check(s.revisited.get("jam")==40 and said.size()==2,"无人点击，主动靠近对方并聊完")
	if said.size()==2:
		_check(said[0][0]!=said[1][0] and "草莓" in said[0][1] and "书" in said[1][1],"两个视角互相接话")
	_check(life.action[1]=="book" and life._personal[1],"聊完小奈去读书")
	for frame in 300:
		if not life.moving[1]:
			break
		await process_frame
	_check(life.action[1]=="book" and not life.moving[1] and not life.failures,"到达书房")
	reopened.open(home.memory_path)
	_check(reopened.stories.revisited.get("jam")==40,"重开后记得已经聊过")
	_check("第 1 天" in reopened.stories.last_recollection() and "第 40 天" in reopened.stories.last_recollection(),"故事簿注明发生日和重温日")
	print("RECOLLECTION day=",m.day," said=",said," routes_failed=",life.failures," queries=",core.inquiries.size())
	await _finish()


func _unique_dates(events: Dictionary) -> int:
	var days := {}
	for d in events.values():
		days[d] = true
	return days.size()


func _finish() -> void:
	home.queue_free()
	for frame in 4:
		await process_frame
	print("HOME_RECOLLECTIONS_CHECK checks=",checks," failures=",failed)
	quit(int(failed>0))
