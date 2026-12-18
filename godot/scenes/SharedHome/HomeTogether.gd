extends RefCounted

## 一位同伴赴约，另一位继续在家里活动。只在动作完成时写手记。
signal changed
signal completed(task: String)
signal feedback(message: String)

const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const Plan := preload("res://scenes/SharedHome/HomePlan.gd")
const JOBS := ["tea","book","bed","leaf"]
const TITLES := ["一起泡茶","窗边共读","叠晒好的毯子","照料小花"]
const ROOMS := [3,0,1,2]
const PROMPTS := ["挑一种茶味","一起翻页","拉平毯角","浇一点水"]
const OPENING := [
	"我把水烧好了。今天想在茶里加点什么？",
	"你靠近些，我翻给你看。",
	"你拉住那两个角，我来对齐这边。",
	"你来浇水，我把叶子扶起来。",
]
const DURATIONS := [2.65,3.95,2.65,2.8]

enum Phase { FREE, TRAVEL, READY, WORK, FINISHED }

var phase := Phase.FREE
var task := ""
var index := -1
var partner := -1
var progress := 0.0
var nearby := true
var _life: Node
var _plan: Plan
var _memory: Memory
var _time := 0.0
var _taste := -1
var _player: CharacterBody3D
var _seated := false
var _prompted := false


func setup(life: Node, plan: Plan, memory: Memory) -> void:
	_life = life
	_plan = plan
	_memory = memory


func active() -> bool:
	return phase!=Phase.FREE


func disabled(id: String) -> bool:
	return id in ["fold","water"] and _memory.done(id)


func start(id: String) -> bool:
	var n := Memory.TASKS.find(id)
	if n<0 or n>=JOBS.size() or active() or disabled(id) or _life.paused or not _life.ready_to_live:
		return false
	index = n
	task = id
	phase = Phase.TRAVEL
	partner = Memory.PARTNERS[n]
	_time = 0
	progress = 0
	_prompted = false
	_taste = -1
	_life.reserve_partner(partner,JOBS[n])
	_life.speech.emit(partner,"先去%s吧，我就来。" % Plan.ROOMS[ROOMS[n]])
	changed.emit()
	return true


func update_player(player: CharacterBody3D, seated: bool) -> void:
	_player = player
	_seated = seated
	nearby = not active() or not player or in_reach(index)


func in_reach(n: int) -> bool:
	if not _player or _seated or Plan.room_at(_player.position)!=ROOMS[n]:
		return false
	var at: Vector3 = Plan.STATIONS[JOBS[n]][0]
	return at.distance_to(_player.position)<2.55


func current_station() -> int:
	for n in JOBS.size():
		if in_reach(n):
			return n
	return -1


func _ready_line() -> String:
	if task=="tea" and _memory.flavour>=0:
		return "还是%s吗？我把你的杯子拿出来了。" % Memory.TASTES[_memory.flavour]
	if task=="read" and _memory.page>0:
		return "上次读到第 %d 页。接着读吧。" % _memory.page if _memory.page<Memory.PAGES.size() else "又回到第一座桥之前了。"
	if task=="fold" and _memory.counts[2]>0:
		return "像上次一样，一人拎一头。准备好了吗？"
	if task=="water" and _memory.counts[3]>0:
		return "还记得上次的小花苞吗？它已经开了。"
	return OPENING[index]


func action_label() -> String:
	if task=="read":
		if _memory.page==Memory.PAGES.size():
			return "再读一遍"
		return "翻开第 %d 页" % _memory.next_page()
	return PROMPTS[index]


func act(choice := -1) -> void:
	if not active() or _life.paused or not nearby:
		return
	if phase==Phase.FINISHED and task=="read":
		phase = Phase.READY
	if phase!=Phase.READY:
		return
	if task=="tea":
		if choice<0:
			choice = maxi(0,_memory.flavour)
		if choice>=Memory.TASTES.size():
			return
		_taste = choice
	phase = Phase.WORK
	progress = 0.0
	_time = 0.0
	var line := ""
	match task:
		"read": line = Memory.PAGES[_memory.next_page()-1]
		"tea": line = ["慢慢注水，听，茶叶舒展开了。","你来搅一搅，我再添半勺蜂蜜。","你挤点柠檬汁，我来滤掉籽。"][_taste]
		"fold": line = "一、二、三，往我这边折！"
		"water": line = "沿着盆边浇，慢一点就好。"
	_life.speech.emit(partner,line)
	_plan.work_on(task,0.0,_life.visuals[partner].watering_grip(),_taste)
	changed.emit()


func _complete() -> void:
	var before := _memory.stage(partner)
	_memory.record(task,_taste)
	phase = Phase.FINISHED
	_time = 0
	progress = 1
	_plan.apply_memory(_memory)
	var message := ""
	match task:
		"read":
			message = "书签夹在第 %d 页。下次从这里继续。" % _memory.page
			if _memory.page==Memory.PAGES.size():
				message = "读完啦。我最喜欢她举着锅铲挥手那一段。"
		"tea": message = "记住了，你喜欢%s。去客厅等我吧！" % Memory.TASTES[_taste]
		"water": message = "看，叶子后面还藏着一朵！"
		"fold": message = "这么整齐！今晚就盖这条毯子吧。"
	_life.speech.emit(partner,message)
	var note: String = "已写入手记  ·  J 查看"
	if _memory.stage(partner)!=before:
		note = _life.NAMES[partner]+"  ·  "+_memory.stage(partner)
	feedback.emit(note if _memory.warning.is_empty() else _memory.warning)
	completed.emit(task)
	changed.emit()


func finish(interrupted := false) -> void:
	if not active():
		return
	var serve := phase==Phase.FINISHED and task=="tea" and not interrupted
	var who := partner
	phase = Phase.FREE
	task = ""
	partner = -1
	index = -1
	_time = 0.0
	progress = 0.0
	_plan.apply_memory(_memory)
	_life.release_partner(who,serve)
	changed.emit()


func tick(delta: float) -> void:
	if not active():
		return
	_time += delta
	match phase:
		Phase.TRAVEL:
			if not _life.moving[partner]:
				phase = Phase.READY
				_time = 0
				changed.emit()
		Phase.READY:
			if nearby and not _prompted:
				_prompted = true
				_life.speech.emit(partner,_ready_line())
			if _time>48.0:
				_life.speech.emit(partner,"你先忙，我们一会儿再继续。")
				finish(true)
		Phase.WORK:
			if not nearby:
				phase = Phase.READY
				_time = 0
				_prompted = false
				_plan.apply_memory(_memory)
				changed.emit()
				return
			progress = minf(1.0,_time/DURATIONS[index])
			_plan.work_on(task,progress,_life.visuals[partner].watering_grip(),_taste)
			if progress>=1.0:
				_complete()
		Phase.FINISHED:
			if _time>(12.0 if task=="read" else 3.3):
				finish()
