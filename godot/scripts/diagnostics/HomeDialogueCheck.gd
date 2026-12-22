extends SceneTree

## 只用隔离的手记与内存里的服务替身。-- --shots 可另存一张本地对白的实机画面。
const Scene := preload("res://scenes/SharedHome/SharedHome.tscn")
const Home := preload("res://scenes/SharedHome/SharedHome.gd")
const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const Dialogue := preload("res://scenes/SharedHome/HomeDialogue.gd")
const Phrases := preload("res://scenes/SharedHome/HomePhrases.gd")
var checks := 0
var errors := 0
var path := "user://diagnostics/home_dialogue_%d_%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]


class FakeCore extends RefCounted:
	signal release
	var active := true
	var slot := "demo-A"
	var calls := []
	var writes := []
	var hold := false
	var accept := true
	var reply := {"reason":"ok","lines":["你听，茶壶在哼歌。","那我拿勺子给它打拍子。"],
		"sources":["primary","go"],"tokens":51,"attempts":3}

	func is_active() -> bool:
		return active

	func get_save_id() -> String:
		return slot

	func home_dialogue(body: Dictionary) -> Dictionary:
		calls.append(body)
		if hold:
			await release
		return reply.duplicate(true)

	func store_home_events(save: String, events: Array) -> bool:
		writes.append([save,events])
		if hold:
			await release
		return accept


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(label)


func _talk(d: Dialogue, reset := true) -> void:
	if reset:
		d._last = -d.COOLDOWN_MS
	d.prepare("tea","gold","tea",0,["自在","开心"])


func _unit() -> void:
	var m := Memory.new()
	m.open(path)
	var d := Dialogue.new()
	var core := FakeCore.new()
	d.setup(m,core,core.slot)
	var pairs := []
	for j in 5:
		_talk(d)
		var pair := d.resolve("tea")
		_check(pair not in pairs,"五次喝茶都换个话头")
		pairs.append(pair)
		for i in 2:
			d.mark(i)
			d.heard(i,pair[i])
	_check(core.calls.is_empty() and d.displayed==10 and d.model_lines==0,"本地不请求模型")
	_check(d.resolve("tea")==pairs[0],"用完后先选最早说过的")
	d.enabled = true
	_talk(d)
	var words := d.resolve("tea")
	_check(words==core.reply.lines and d.model_lines==0 and d.attempts==3,"上屏前只计请求")
	for i in 2:
		d.mark(i)
		d.heard(i,words[i])
		_check(d.last_source==["主模型","备用 Go"][i] and d.last_speaker==i,"逐句标明来源")
	_check(d.tokens==51 and d.model_lines==2,"用量和真正显示的句数")
	_talk(d,false)
	_check(d.reason=="cooldown" and core.calls.size()==1,"连续点击不重复收费")
	m.stories.complete("packed",1,8.0)
	_check(m.house.snack(1),"从冰箱拿吐司")
	m.day = 2
	_check(m.house.snack(2) and m.yesterday_plate()=="snack","今天再拿一次也记得昨天")
	_check(m.save() and not FileAccess.get_file_as_string(path).contains(words[0]),"存档不留模型正文")
	var loaded := Memory.new()
	loaded.open(path)
	_check(loaded.warning=="" and loaded.yesterday_plate()=="snack" and loaded.angles==m.angles,"重载保留冰箱与角度")
	d.setup(loaded,core,core.slot)
	core.reply.lines[0] = "你听，茶壶在哼歌！"
	_talk(d)
	_check(d.reason=="repeat" and d.resolve("tea")!=core.reply.lines,"重载后只换标点也算重复")
	core.hold = true
	_talk(d)
	var local := d.resolve("tea")
	core.release.emit()
	_check(d.discarded==1 and d.reason=="late" and local!=core.reply.lines,"迟到回复不覆盖")
	_talk(d)
	d.cancel()
	_talk(d)
	_check(d.reason=="busy","切换场景不并发")
	core.release.emit()
	_check(d.discarded==2 and d._ready_pair.is_empty(),"取消后的回复不能串场")
	core.hold = false
	core.reply = {"reason":"timeout"}
	_talk(d)
	_check(d.reason=="timeout" and d.resolve("tea").size()==2,"超时回本地")
	core.reply = {"reason":"ok","sources":[],"lines":[]}
	_talk(d)
	_check(d.reason=="format" and d.resolve("tea").size()==2,"格式错误回本地")
	core.active = false
	_talk(d)
	_check(d.reason=="offline","断线回本地")
	core.active = true
	d.enabled = false
	loaded.stories.complete("leafmark",2,9.0)
	core.slot = "demo-B"
	d.sync_memories()
	_check(core.writes.is_empty(),"切换旅程不串写")
	core.slot = "demo-A"
	d.sync_memories()
	d.sync_memories()
	_check(core.writes==[["demo-A",[[1,"packed"],[2,"leafmark"]]]] and d.synced,"留饭和书签按实际日期入档")
	var reopened := Memory.new()
	reopened.open(path)
	d.setup(reopened,core,core.slot)
	d.sync_memories()
	_check(reopened.synced_days.get("leafmark")==2 and core.writes.size()==1,"读档不重传已经同步的记忆")
	for j in 45:
		d.heard(0,"测试%d"%j)
	_check(reopened.spoken.size()==32,"去重记录限长")
	d.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path+".bak"))


func _offline_memory_check() -> void:
	var m := Memory.new()
	m.open(path)
	var core := FakeCore.new()
	var d := Dialogue.new()
	d.setup(m,core,core.slot)
	for day in range(1,41):
		m.day = day
		m.stories.complete("leafmark",day,9.0)
		m.stories.complete("leafmark",day,9.5)
		m.stories.complete("packed",day,10.0)
	_check(m.stories.history.size()==32 and m.save(),"手账翻篇不丢积压的心织记录")
	var old = JSON.parse_string(FileAccess.get_file_as_string(path))
	old.stories.erase("pending_days")
	var legacy := Memory.new()
	old.stories.history = [[40,600,"packed"]]
	_check(legacy.stories.restore(old.stories,40,legacy._integer) and legacy.stories.memory_batch().size()==2 and legacy.stories.memory_batch().has([40,"packed"]) and legacy.stories.memory_batch().has([40,"leafmark"]),"旧档缺少队列时只找回确切的最后一天")
	var reopened := Memory.new()
	reopened.open(path)
	d.setup(reopened,core,core.slot)
	core.accept = false
	d.sync_memories()
	_check(not d.synced and reopened.synced_days.is_empty() and core.writes[0][1].size()==32,"核心拒绝时保留整批")
	core.accept = true
	core.hold = true
	d.sync_memories()
	core.slot = "demo-B"
	d.setup(legacy,core,core.slot)
	core.release.emit()
	_check(legacy.synced_days.is_empty() and reopened.synced_days.is_empty(),"迟到的确认不写入另一段旅程")
	core.slot = "demo-A"
	d.setup(reopened,core,core.slot)
	core.hold = false
	d.sync_memories()
	_check(core.writes[0]==core.writes[-1] and not d.synced and reopened.synced_days.leafmark==16,"按日期从早到晚确认，不跳过旧日")
	var tail := Memory.new()
	tail.open(path)
	d.setup(tail,core,core.slot)
	d.sync_memories()
	_check(not d.synced and tail.synced_days.packed==32,"重启后从第十七天开始")
	d.sync_memories()
	_check(core.writes[-1][1].size()==16 and core.writes[-1][1][0][0]==33 and d.synced,"第三批只发送剩下的八天")
	core.hold = true
	tail.stories.complete("found",40,12.0)
	d.sync_memories()
	tail.stories.complete("jam",40,13.0)
	core.release.emit()
	_check(not d.synced and tail.stories.memory_batch()==[[40,"jam"]],"请求途中完成的新故事留到下一批")
	core.hold = false
	# 模拟存档写入被拒绝，核心的成功确认不能使本地提前丢掉事件。
	tail._path = path+"/blocked.json"
	d.sync_memories()
	_check(not d.synced and tail.stories.memory_batch()==[[40,"jam"]] and not tail.synced_days.has("jam"),"存档失败后回滚队列和日期")
	tail._path = path
	d.sync_memories()
	_check(d.synced and tail.stories.pending_days.is_empty(),"全部确认后才标已同步")
	for day in range(41,110):
		tail.day = day
		for id in tail.stories.BOOK:
			tail.stories.complete(id,day,9.0)
		for id in tail.stories.ACTIVITIES:
			tail.stories.activity(id,day)
	_check(tail.stories.pending_days.jam.size()==64 and tail.stories.pending_days.jam.front()==46 and tail.save(),"已同步首次经历，保留最近 64 天")
	_check(tail.stories.pending_days.bell.front()==41 and tail.stories.pending_days.bell[1]==47,"未同步的信物保留初次经历和最近 63 天")
	var bounded := Memory.new()
	bounded.open(path)
	_check(bounded.day==109 and bounded.stories.pending_days==tail.stories.pending_days,"满队列重载不丢日期")
	d.free()
	for suffix in ["",".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))


func _morning(plate: String, shots: bool) -> void:
	var h: Home = Scene.instantiate()
	h.online_dialogue = false
	h.memory_path = ":memory:"
	root.add_child(h)
	h.life._rng.seed = 824
	for i in 18:
		await process_frame
	var m := h.memory
	m.stories.complete("packed",1,8.6)
	if plate=="found":
		m.stories.complete("found",1,10.3)
	if plate=="snack":
		m.house.snack(1)
		m.stories.complete("breakfast",1,8.2)
		m.breakfast_day = 1
		m.breakfast_stage = 3
	var core := FakeCore.new()
	h.dialogue.core = core
	if plate=="found":
		core.reply.lines = ["昨天的盘子空了呢。","那今天再多烤一片。"]
		h.set_dialogue(true)
	h.breakfast_button()
	_check(m.day==2 and m.yesterday_plate()==plate and h.breakfast.topic()==plate,"第二天早餐分支 "+plate)
	_check(h.breakfast.cook==(1 if plate=="snack" else 0),"轮流做饭和回忆共存")
	var target := 3 if plate=="snack" else 1
	for i in 2900:
		if h.breakfast._beat==target:
			break
		await process_frame
	_check(h.breakfast._beat==target and h.breakfast.seated==[true,true],"落座后轮流开口 "+plate)
	if plate=="found":
		_check(core.calls.size()==1 and core.calls[0].memory_day==1 and core.calls[0].topic=="found","取走留饭只用昨天的事件")
		_check(h.dialogue.model_lines==2 and h.dialogue.last_source=="备用 Go","模型两句经真实气泡上屏")
	else:
		_check(core.calls.is_empty() and h.dialogue.model_lines==0,"本地模式早餐零生成")
		_check(h.breakfast._words.slice(target-1) in Phrases.PAIRS[plate] or h.breakfast._words==m.stories.BOOK[plate].lines,"本地台词符合餐盘状态")
	if plate=="snack":
		h.hud.toggle_dialogue_info()
		h.hud._toggle_drawer()
		for j in 6:
			await process_frame
		var panel := h.hud._dialogue_info
		_check(panel.visible and panel.text.contains("小奈") and panel.text.contains("本地闲聊"),"F8 实时来源")
		_check(h.hud._bar.get_global_rect().end.y<=root.get_visible_rect().size.y,"展开布置后按钮没有出界")
		if shots:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("user://home-dialogue.png")
	h.queue_free()
	for j in 5:
		await process_frame


func _aside_check() -> void:
	var m := Memory.new()
	m.open(path)
	var d := Dialogue.new()
	var core := FakeCore.new()
	d.setup(m,core,core.slot)
	var moods := ["自在","开心"]
	for key in Phrases.ASIDES:
		var data: Array = Phrases.ASIDES[key]
		var other_pair: Array = Phrases.OTHER_TAKES[key]
		_check(data[2] in other_pair[0][0] and data[2] in other_pair[1][0],"离线换说法也能记住 "+key)
		_check(data[2] in data[3][0] and data[2] in data[4][0],"原话一致 "+key)
	var key := d.plan_aside("cups")
	_check(key=="rinse" and d.opens_aside(key)==1,"小奈先抢着洗杯子")
	d.prepare("tea","gold","cups",1,moods,key)
	var pair := d.resolve("cups")
	d.mark(0)
	d.heard(1,pair[0])
	d.cancel()
	d.heard(0,pair[1])
	_check(m.aside.is_empty(),"话说到一半被打断不写回忆")
	d.enabled = true
	core.reply.lines = ["姐姐，收尾归我，茶留给你泡。","洗两只也不嫌累？"]
	d._last = -d.COOLDOWN_MS
	d.prepare("tea","gold","cups",1,moods,key)
	pair = d.resolve("cups")
	_check(m.aside.is_empty() and pair==core.reply.lines,"收到模型回复不等于说出口")
	for i in 2:
		d.mark(i)
		d.heard(1-i,pair[i])
	_check(m.aside==[key,1,0] and not FileAccess.get_file_as_string(path).contains(pair[0]),"存片段编号，不落整句")
	var loaded := Memory.new()
	loaded.open(path)
	d.setup(loaded,core,core.slot)
	loaded.day = 2
	_check(d.plan_aside("tea")=="","隔天先聊点别的")
	loaded.day = 4
	_check(d.plan_aside("meal")!=key and d.plan_aside("tea")==key and d.opens_aside(key)==0,"重载第三天后由听到的人开口")
	d._last = -d.COOLDOWN_MS
	core.reply = {"reason":"timeout"}
	d.prepare("tea","gold","tea",0,moods,key)
	pair = d.resolve("tea")
	_check(core.calls[-1].days_ago==3 and core.calls[-1].first=="ling" and "收尾归我" in pair[0],"请求换人，断网也能提起同一句话")
	for i in 2:
		d.mark(i)
		d.heard(i,pair[i])
	_check(loaded.aside==[key,1,4] and d.plan_aside("window")=="","说完后不连续重复")
	var other := Memory.new()
	d.setup(other,core,"another")
	_check(d.plan_aside("tea")!=key,"不同旅程隔离")
	other.day = 8
	other.asides = [[key,1,0]]
	_check(d.plan_aside("window")!=key,"旧话题过期")
	d.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path+".bak"))


func _many_memories() -> void:
	_check(Home.Life.reply_delay("要吗？",1)<Home.Life.reply_delay("要吗？",0),"小奈接短问句更快")
	_check(Home.Life.reply_delay("你把那一整块都留给我啦？",0)>Home.Life.reply_delay("要吗？",0),"长句多留些阅读时间")
	var m := Memory.new()
	m.open(path)
	var d := Dialogue.new()
	var core := FakeCore.new()
	d.setup(m,core,core.slot)
	d.enabled = true
	# No directed aside. The opening and the reply each contain one detail.
	core.reply.lines = ["借我这杯茶暖手。","你闻闻，好像烤栗子呀。"]
	_talk(d)
	var pair := d.resolve("tea")
	d.mark(0)
	d.heard(0,pair[0])
	_check(m.asides.is_empty(),"半句不存")
	d.mark(1)
	d.heard(1,pair[1])
	_check(m.aside_row("palms")==["palms",1,0] and m.aside_row("chestnut")==["chestnut",1,0],"普通闲聊和接话都能带来回忆")
	_check(not m.remember_aside("palms") and not m.remember_aside("foreign"),"不重复登记，不接收自定义文本")
	var saved := FileAccess.get_file_as_string(path)
	_check(not saved.contains("暖手") and not saved.contains("烤栗子"),"不写聊天内容")
	var old := Memory.new()
	old.open(path)
	_check(old.asides==m.asides and old.voices==m.voices,"记住多件事和说法摘要")
	d.setup(old,core,core.slot)
	core.reply.lines = ["小奈，借我这杯茶暖手呀！","那我给你换一杯热的。"]
	_talk(d)
	_check(d.reason=="repeat","加称呼和语气词也识别为重复")
	old.day = 2
	_check(old.remember_aside("boat"),"可以接着记住另一个场景")
	old.day = 3
	_check(d.recall_key("meal")=="" and d.recall_key("window")=="","场景不合适或还太早")
	var key := d.recall_key("tea")
	_check(key=="chestnut" and d.opens_aside(key)==0,"轮到听到栗子比喻的小玲开口")
	d._last = -d.COOLDOWN_MS
	core.reply.lines = ["今天你还能闻见烤栗子吗？","得让我再闻一下。"]
	d.prepare("tea","gold","tea",0,["自在","开心"],key)
	pair = d.resolve("tea")
	_check(core.calls[-1].days_ago==2 and core.calls[-1].aside==key and not JSON.stringify(core.calls[-1]).contains("暖手"),"只带选中的旧事")
	for i in 2:
		d.mark(i)
		d.heard(i,pair[i])
	_check(old.aside_row("chestnut")[2]==3 and old.aside_row("palms")[2]==0 and d.recall_key()=="","只结算本次，今天不再翻旧账")
	old.day = 4
	_check(d.recall_key("window")=="boat" and d.recall_key("tea")=="palms" and d.recall_key()=="palms","按场合挑选，自主相聚先顾旧话")
	old.day = 9
	_check(d.recall_key()=="","过期不追问")
	old._restore_asides({"aside":["corner",6,0]})
	_check(old.asides==[["corner",6,0]],"旧版单条自动转入")
	old._restore_asides({"asides":[["corner",6,8],["corner",7,0],["bad",7,0],["lamp",9,7],["rain",10,0],false]})
	_check(old.asides==[["corner",6,8]],"逐条过滤未来、重复、非法日期和未知编号")
	for id in Phrases.ASIDES:
		old.remember_aside(id)
	_check(old.asides.size()==Memory.ASIDE_LIMIT,"记录条数有上限")
	_check(Phrases.overheard("tea",0,"我说，烤栗子。")=="" and Phrases.overheard("tea",1,"你说烤栗子？")=="","不把对方的比喻据为己有")
	d.free()
	for suffix in ["",".bak"]:
		if FileAccess.file_exists(path+suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))


func _run() -> void:
	_unit()
	_offline_memory_check()
	_aside_check()
	_many_memories()
	for plate in ["found","left","snack"]:
		await _morning(plate,"--shots" in OS.get_cmdline_user_args())
	print("HOME_DIALOGUE_CHECK checks=%d failures=%d"%[checks,errors])
	quit(int(errors>0))
