extends SceneTree

## 个人兴趣、临时改计划、隔墙和读档检查。使用独立手记及本地对白。
const Scene := preload("res://scenes/SharedHome/SharedHome.tscn")
const Home := preload("res://scenes/SharedHome/SharedHome.gd")
const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const Habits := preload("res://scenes/SharedHome/HomeHabits.gd")
var errors := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, title: String) -> void:
	checks += 1
	if not value:
		errors += 1
		push_error(title)


func _memory() -> void:
	var h := Habits.new()
	h.begin(1)
	_check(h.intention(0,15.0)=="" and h.intention(0,17.0)=="music","计划等到合适时段")
	var initial := h.affinity(1,"desk")
	h.practice(1,"desk",12)
	var score: int = h.interests[1][4]
	h.practice(1,"desk",12.2)
	_check(h.interests[1][4]==score,"同日练习不刷偏好")
	h.helped(0,"quiet")
	h.begin(2)
	_check(h.affinity(1,"desk")>initial,"真正做过的事提高次日偏好")
	_check(h.plans[0]==0 and h.yesterday[0]=="quiet","为同伴让出的时间次日补上")
	_check(h.topic(2)=="quiet","隔天可以提起照顾对方的事")
	h.told = true
	_check(h.topic(2)=="","聊过的临时安排不重复")
	h.practice(0,"music",18)
	_check(h.finished[0],"完成保留的计划")
	h.begin(3)
	_check(h.plans[0]!=0 and h.plans[0]!=h.plans[1],"轮换活动，避免争抢同一站位")
	var m := Memory.new()
	var path := "user://habits_%d_%d.json" % [OS.get_process_id(),Time.get_ticks_usec()]
	m.open(path)
	m.day = 3
	m.habits = h
	_check(m.save(),"手记可写")
	var copy := Memory.new()
	copy.open(path)
	_check(copy.habits.snapshot()==h.snapshot(),"存读档不重抽偏好与计划")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var bad := h.snapshot().duplicate(true)
	bad.plans[0] = 99
	_check(not copy.habits.restore(bad,3,copy._integer),"越界计划无效")
	_check(Habits.new().restore({},3,m._integer),"老手记初始化偏好")
	copy.away.saved_at = 1700000000
	copy.away.resume(copy,1700000000+24*3600)
	_check(copy.habits.day==copy.day and copy.habits.finished.has(true),"离线推进当天的安排")


func _run() -> void:
	_memory()
	var home: Home = Scene.instantiate()
	home.online_dialogue = false
	home.memory_path = ":memory:"
	root.add_child(home)
	var life := home.life
	for n in 24:
		await physics_frame
	home.toggle_pause()
	life._finish()
	for i in 2:
		life.agents[i].call("command_stop")
		life.moving[i] = false
	life._personal = [true,true]
	life.action = ["music","book"]
	life.visuals[1].pose(0.05,0.0,"book")
	var face := life.agents[0].get_node("VisualPivot") as Node3D
	face.rotation = Vector3.ZERO
	life.visuals[0].head.rotation = Vector3.ZERO
	life.agents[0].position = Vector3(-4.1,0,1.65)
	life.agents[1].position = Vector3(-4.1,0,-2.3)
	await physics_frame
	_check(not life._reconsider(0,1) and life.action[0]=="music","看不到墙后的读者，照旧选唱片")
	life.agents[0].position.x = -1.43
	life.agents[1].position.x = -1.43
	await physics_frame
	_check(life._reconsider(0,1) and life.action[0]=="leaf","透过敞开的门看见读者，改看新叶")
	life._practice(0,3)
	_check(home.memory.habits.changed[0]=="","路上不记完成")
	life._send(0,"music",true)
	_check(life._detour[0]=="" and home.memory.habits.changed[0]=="","被打断不捏造经历")
	life.moving[0] = false
	life.action[1] = "cook"
	life.visuals[1].pose(0.05,0.0,"cook")
	_check(life._reconsider(0,1) and life.action[0]=="dish","看见做点心时主动摆盘")
	life.moving[0] = false
	life._practice(0,2.2)
	_check(home.memory.habits.changed[0]=="plates" and home.dialogue.recent_topic("meal")=="plates","到达做完后才成为谈资")
	_check(not home.memory.habits.finished[0],"临时帮忙不替代原来的计划")
	home.toggle_pause()
	home.notebook(1)
	for n in 4:
		await process_frame
	_check(root.get_visible_rect().encloses(home.hud.journal._frame.get_global_rect()),"手记不超出画面")
	if "--shots" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://habits.png")
	var journal = home.hud.journal
	var hour: float = home.memory.hour
	for n in 12:
		home.memory.record("read",-1,false)
	for tab in [2,3,4,0,1]:
		home.notebook(tab)
		for n in 5:
			await process_frame
		_check(journal.visible and life.paused and journal.tab==tab and home.memory.hour==hour,"切换书签时暂停生活")
		var left: Rect2 = journal._left.get_parent().get_global_rect()
		var right: Rect2 = journal._right.get_parent().get_global_rect()
		_check(left.end.x<right.position.x and journal._frame.get_global_rect().encloses(left.merge(right)),"左右页分开且不溢出")
	_check(journal._right.size.y>journal._right.get_parent().size.y,"满页记录可以滚动")
	journal._right.get_parent().scroll_vertical = 1000
	_check(journal._right.get_parent().scroll_vertical>0,"可以翻到旧记录")
	home.notebook(-1)
	_check(not journal.visible and not life.paused,"合上手账恢复生活")
	home.queue_free()
	await process_frame
	print("HOME_HABITS_CHECK checks=",checks," failures=",errors)
	quit(int(errors>0))
