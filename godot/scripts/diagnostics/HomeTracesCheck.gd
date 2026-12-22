extends SceneTree

## --headless --fixed-fps 30 --script res://scripts/diagnostics/HomeTracesCheck.gd
## 无输入观察，随后用独立的住宅检查中途暂停、打断和读档。全程使用离线对白。
const HOME := preload("res://scenes/SharedHome/SharedHome.tscn")
const Home := preload("res://scenes/SharedHome/SharedHome.gd")
const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const House := preload("res://scenes/SharedHome/HomeHousehold.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _new_home() -> Home:
	var h: Home = HOME.instantiate()
	h.memory_path = ":memory:"
	h.online_dialogue = false
	return h


func _run() -> void:
	_persistence()
	await _interrupt()
	var h := _new_home()
	root.add_child(h)
	var life := h.life
	var seed_value := 824
	var days := 4
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed_value = int(arg.get_slice("=",1))
		if arg.begins_with("--days="):
			days = clampi(int(arg.get_slice("=",1)),4,14)
	life._rng.seed = seed_value
	var house := h.memory.house
	var c := life.chores
	var saw := {}
	var day := 1
	var heard_aside := false
	var saw_favor := false
	var water := 0.0
	var initial_nodes := get_node_count()
	var invalid := false
	var plans_seen := [{},{}]
	var changed := false
	for frame in range(days*11000):
		await process_frame
		for i in 2:
			var habits := h.memory.habits
			if habits.finished[i]:
				plans_seen[i][habits.plans[i]] = true
			if habits.changed[i]!="":
				changed = true
		if house.cups_at>0 and h.plan.cups[0].visible and not c.active():
			saw.left = true
		if c.job=="rinse" and c._leg=="sink":
			if life.moving[1] and life.agents[1].position.x>0 and h.plan.cups[0].position.distance_to(life.agents[1].position)<1.4:
				saw.carry = true
			if h.plan.faucet.visible:
				saw.rinse = true
		if house.last.has("rinse") and house.cups_at==0 and h.plan.cups[0].visible and h.plan.cups[0].rotation.x>3.0:
			saw.dry = true
		if c.job=="mark" and h.plan.house._leaf.visible:
			saw.mark = true
		if c.job=="novel" and house.marked_page>0 and c.seconds>0.8 and life.visuals[1].book.visible and not h.plan.house.pages.visible:
			saw.resume = true
		for doll in life.visuals:
			if doll._glance>0.4:
				saw.look = true
			if doll._tired>0.6:
				saw.stretch = true
			if not doll.global_transform.is_finite() or not doll.arms[0].transform.is_finite():
				invalid = true
		water = water+1.0/30.0 if h.plan.faucet.visible else 0.0
		if water>16.0:
			invalid = true
		if h.memory.asides.any(func(row):return row[2]>0):
			heard_aside = true
		if h.breakfast._left_on_table and h.breakfast._saucer.visible and h.breakfast.seated==[true,true]:
			saw_favor = true
		if h.memory.day!=day:
			day = h.memory.day
			print("DAY ",day," asides=",h.memory.asides," pages=",house.novel_page," meetings=",life.meetings_finished," routes=",life.failures," nodes=",get_node_count()-initial_nodes," seen=",saw.keys())
			if day>=days+1:
				break
	_check(day==days+1 and life.meetings_finished>=10,"连续无人旁观跨天")
	if seed_value==824:
		_check(saw_favor,"没有邀请也能记住口味、给对方留一小碟")
		print("FAVORS ",h.memory.favors)
		_check(h.memory.asides.size()>=2,"无人旁观也能同时记得不同场合的事")
		_check(heard_aside,"没有玩家邀请也能聊到几天前的原话")
	print("PERSONAL_PLANS ",plans_seen," helped=",changed," preferences=",h.memory.habits.interests)
	_check(not plans_seen[0].is_empty() and not plans_seen[1].is_empty(),"两人都实际完成过个人计划")
	_check(changed,"自主调整过个人安排")
	_check(life.failures==0 and life.rooms_visited==[15,15],"四室行走无失败")
	_check(not invalid and get_node_count()-initial_nodes<100,"动作数值有限、水龙头正常关闭、节点数稳定")
	for event in ["left","carry","rinse","dry","mark","resume","look","stretch"]:
		_check(saw.has(event),"旁观能看见 "+event)
	_check(h.memory.entries.is_empty() and house.helped.is_empty() and h.dialogue.requests==0,"旁观未冒记玩家行为、未联网")
	_check(house.recent.size()<=8 and house.novel_page>=house.marked_page and h.memory.page==0,"手记有界且共读页码独立")
	h.queue_free()
	await process_frame
	print("HOME_TRACES_CHECK seed=",seed_value," checks=",checks," failures=",failures)
	quit(int(failures>0))


func _persistence() -> void:
	var data := Memory.new()
	var path := "user://traces-%d-%d.json" % [OS.get_process_id(),Time.get_ticks_usec()]
	data.open(path)
	var h := data.house
	h.finish("novel",1,15.0,false)
	h.finish("mark",1,17.0,false)
	h.cups_at = House.stamp(1,17.4)
	_check(h.next_job(1,17.5)!="rinse" and h.next_job(1,18.0)=="rinse","留杯后稍等")
	_check(data.save(),"保存红叶和待洗的茶杯")
	var next := Memory.new()
	next.open(path)
	_check(next.house.marked_page==h.novel_page and next.house.cups_at==h.cups_at,"从磁盘读回同一页和茶杯")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	next.away.saved_at = 1700000000
	next.away.resume(next,1700000000+24*3600)
	_check(next.house.cups_at==0 and next.house.last.has("rinse") and next.house.novel_page>h.novel_page,"离线接手清洗和续读")
	var old := h.snapshot()
	for key in ["cups_at","novel_page","marked_page"]:
		old.erase(key)
	_check(next.house.restore(old,1,next._integer) and next.house.cups_at==0,"兼容旧版手记")
	old.marked_page = 99
	_check(not next.house.restore(old,1,next._integer),"拒绝超前页码")


func _interrupt() -> void:
	var h := _new_home()
	h.memory.hour = 13.2
	h.memory.stories.complete("half",1,12)
	h.memory.house.cups_at = House.stamp(1,12.5)
	root.add_child(h)
	h.life._rng.seed = 234
	var c := h.life.chores
	for frame in 1000:
		await process_frame
		if c.job=="rinse" and h.plan.faucet.visible:
			break
	_check(c.job=="rinse" and h.plan.faucet.visible,"恢复待洗茶杯并到达水槽")
	h.toggle_pause()
	var at := h.plan.cups[0].position
	for frame in 6:
		await process_frame
	_check(h.plan.cups[0].position==at,"暂停冻结杯子")
	h.toggle_pause()
	h.start_activity("read")
	_check(not c.active() and not h.plan.faucet.visible and h.memory.house.cups_at>0 and not h.memory.house.last.has("rinse"),"打断后关水且不冒记完成")
	_check(h.plan.cups[0].position==h.plan.cup_spots[0] and h.plan.cups[0].visible,"茶杯回到可重试的位置")
	h.queue_free()
	await process_frame
