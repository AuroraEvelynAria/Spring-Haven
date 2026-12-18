extends Node

## 每次相聚只接纳一次答复。真正开口才记入去重与显示计数。
const Phrases := preload("res://scenes/SharedHome/HomePhrases.gd")
const MEMORY_TOPICS := ["found","leafmark","jam","suncloth"]
const SOURCE := {"primary":"主模型","fallback":"备用模型","go":"备用 Go","local":"本地闲聊","story":"本地剧情"}
const REASONS := {"off":"本地模式","offline":"核心未连接","service":"服务不可用","timeout":"等待超时",
	"repeat":"最近说过","format":"格式不符","cooldown":"冷却中","late":"回复迟到","cancel":"相聚已结束",
	"waiting":"等候模型","ready":"回复就绪","ok":"已采用","busy":"上轮未结束","fact":"和昨天的记录不符"}
const COOLDOWN_MS := 45000
var enabled := false
var journey := ""
var memory
var core
var requests := 0
var attempts := 0
var displayed := 0
var model_lines := 0
var discarded := 0
var tokens := 0
var elapsed_ms := 0
var last_source := ""
var last_speaker := -1
var reason := ""
var synced := false
var _syncing := false
var _sync_timer := 0.0
var _last := -COOLDOWN_MS
var _serial := 0
var _ready_pair := {}
var _pending := false
var _locked := false
var _topic := ""
var _origins: Array = []
var _next_origin := "story"
var _waiting := false
var _aside := ""
var _age := 0
var _first := 0
var _marked := -1
var _started := false


func setup(home, service, save_id: String) -> void:
	memory = home
	core = service
	journey = save_id


func _process(delta: float) -> void:
	if journey.is_empty() or _syncing:
		return
	_sync_timer -= delta
	if _sync_timer<=0:
		_sync_timer = 3.0
		sync_memories()


# Only the real active journey can write to its own local Heartloom. No generation here.
func sync_memories() -> void:
	if _syncing:
		return
	if journey.is_empty() or not core or not core.is_active() or core.get_save_id()!=journey:
		synced = false
		return
	if not memory.warning.is_empty() or memory._protected:
		return
	var events: Array = []
	for row in memory.stories.history:
		if row[2] in MEMORY_TOPICS and int(row[0])>memory.synced_days.get(row[2],0):
			events.append([int(row[0]),row[2]])
	if events.is_empty():
		synced = not memory.synced_days.is_empty()
		return
	_syncing = true
	synced = false
	synced = await core.store_home_events(journey,events)
	if synced:
		for row in events:
			memory.synced_days[row[1]] = maxi(row[0],memory.synced_days.get(row[1],0))
		memory.save()
	else:
		_sync_timer = 30
	_syncing = false


func _recall_due() -> bool:
	var saved: Array = memory.aside
	return not saved.is_empty() and saved[2]==0 and memory.day-saved[1] in [2,3,4,5]


func plan_aside(topic: String) -> String:
	var saved: Array = memory.aside
	if _recall_due():
		return saved[0]
	if not saved.is_empty():
		var last := maxi(saved[1],saved[2])
		if memory.day-last<2:
			return ""
	var choices := []
	for key in Phrases.ASIDES:
		var data: Array = Phrases.ASIDES[key]
		if data[0]==topic and (saved.is_empty() or key!=saved[0]):
			choices.append(key)
	if choices.is_empty():
		return ""
	# Alternate between different preferences instead of repeating one winning argument.
	for key in choices:
		if Phrases.digest(Phrases.ASIDES[key][3][0]) not in memory.spoken:
			return key
	return choices[memory.day%choices.size()]


func opens_aside(key: String) -> int:
	if key=="":
		return 0
	var author: int = Phrases.ASIDES[key][1]
	return 1-author if _recall_due() else author


func _remember_line(who: int, words: String) -> void:
	if _aside=="" or _marked<0:
		return
	var fragment: String = Phrases.ASIDES[_aside][2]
	if _marked==0:
		_started = who==_first and fragment in words
	elif _marked==1 and _started and who==1-_first:
		if _age==0:
			memory.aside = [_aside,memory.day,0]
			memory.notice_taste(_aside,words)
		elif _recall_due() and memory.aside[0]==_aside:
			memory.aside[2] = memory.day
		memory.save()
		_started = false


func recent_topic(event: String) -> String:
	if _recall_due():
		return event
	var recent: String = memory.habits.topic(memory.day)
	if recent!="":
		return recent
	for row in memory.stories.history:
		if memory.day-int(row[0])>1:
			break
		if row[2] in ["leafmark","suncloth","jam"] and memory.angles%2==1:
			return row[2]
	return event


func prepare(event: String, period: String, topic: String, first: int, moods: Array, aside := "") -> void:
	cancel()
	_first = first
	_aside = aside
	if aside!="" and _recall_due():
		_age = memory.day-memory.aside[1]
	_topic = topic
	_locked = false
	var now := Time.get_ticks_msec()
	if not enabled:
		reason = "off"
		return
	if not core or not core.is_active() or (journey!="" and core.get_save_id()!=journey):
		reason = "offline"
		return
	if _waiting:
		reason = "busy"
		return
	if now-_last<COOLDOWN_MS:
		reason = "cooldown"
		return
	_last = now
	_pending = true
	_waiting = true
	requests += 1
	reason = "waiting"
	var ticket := _serial
	var scene := {"event":event,"period":period,"first":["ling","nai"][first],
		"topic":topic,"moods":moods,"bond":memory.stories.stage(),"angle":memory.angles,
		"save_id":journey,"memory_day":int(memory.stories.seen.get(topic,0)) if topic in MEMORY_TOPICS else 0}
	if _aside!="":
		scene.aside = _aside
		scene.days_ago = _age
	var reply: Dictionary = await core.home_dialogue(scene)
	_waiting = false
	attempts += int(reply.get("attempts",0))
	tokens += int(reply.get("tokens",0))
	elapsed_ms = Time.get_ticks_msec()-now
	if ticket!=_serial or not enabled or _locked or (journey!="" and core.get_save_id()!=journey):
		discarded += 1
		if ticket==_serial:
			reason = "late"
		return
	_pending = false
	reason = str(reply.get("reason","format"))
	if reason!="ok":
		if not REASONS.has(reason):
			reason = "service"
		return
	var pair = reply.get("lines")
	var origins = reply.get("sources")
	if not pair is Array or pair.size()!=2 or not origins is Array or origins.size()!=2:
		reason = "format"
		return
	var previous := ""
	for i in 2:
		if not pair[i] is String or pair[i].length()>30 or pair[i].strip_edges().is_empty() or origins[i] not in ["primary","fallback","go"]:
			reason = "format"
			return
		var digest := Phrases.digest(pair[i])
		if previous==digest or digest in memory.spoken:
			reason = "repeat"
			return
		previous = digest
	if _aside!="" and Phrases.ASIDES[_aside][2] not in pair[0]:
		reason = "fact"
		return
	_ready_pair = reply
	reason = "ready"


func resolve(topic: String, original: Array = []) -> Array:
	_locked = true
	if not _ready_pair.is_empty() and journey!="" and core.get_save_id()!=journey:
		cancel()
		discarded += 1
		reason = "cancel"
	if _pending:
		reason = "late"
	_pending = false
	if enabled and topic==_topic and not _ready_pair.is_empty():
		_origins = _ready_pair.sources
		reason = "ok"
		return _ready_pair.lines
	if _aside!="" and topic==_topic:
		_origins = []
		return Phrases.ASIDES[_aside][4 if _age>0 else 3]
	var choices: Array = Phrases.PAIRS[topic].duplicate()
	if not original.is_empty():
		choices.push_front(original)
	_origins = []
	return Phrases.choose(choices,memory.spoken)


func cue(id: String) -> String:
	return Phrases.choose(Phrases.CUES[id],memory.spoken)


func mark(index: int) -> void:
	_marked = index
	_next_origin = _origins[index] if index>=0 and index<_origins.size() else "local"
	if index==0:
		memory.angles = (memory.angles+1)%4


func heard(who: int, words: String) -> void:
	displayed += 1
	last_source = SOURCE[_next_origin]
	last_speaker = who
	if _next_origin not in ["story","local"]:
		model_lines += 1
	_next_origin = "story"
	var key := Phrases.digest(words)
	memory.spoken.erase(key)
	memory.spoken.push_front(key)
	if memory.spoken.size()>32:
		memory.spoken.pop_back()
	_remember_line(who,words)
	_marked = -1


func cancel() -> void:
	if _pending or reason=="ready":
		reason = "cancel"
	_serial += 1
	_aside = ""
	_age = 0
	_started = false
	_marked = -1
	_topic = ""
	_ready_pair = {}
	_locked = true
	_origins = []
	_pending = false
	_next_origin = "story"


func summary() -> String:
	var label: String = "还没开口" if last_speaker<0 else ["小玲","小奈"][last_speaker]+"  ·  "+last_source
	var status: String = REASONS.get(reason,"等待相聚") if enabled else REASONS.off
	var sync_status := "已同步" if synced else "待同步"
	if journey.is_empty():
		sync_status = "临时参观"
	elif not core or not core.is_active():
		sync_status = "核心未连接"
	elif not synced and not _syncing and not memory.stories.history.any(func(row): return row[2] in MEMORY_TOPICS):
		sync_status = "暂无新故事"
	return "对白来源   F8     /     "+label+"\n"+status+"    最近往返 %d ms"%elapsed_ms+ \
		"\n生成 %d 轮   服务请求 %d 次   丢弃 %d 轮"%[requests,attempts,discarded]+ \
		"\n模型上屏 %d 句   本地 %d 句"%[model_lines,displayed-model_lines]+ \
		"\n已报告 %d tokens   心织 %s"%[tokens,sync_status]
