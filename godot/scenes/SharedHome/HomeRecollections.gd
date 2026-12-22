extends RefCounted

## 模型可从不同往事里选择。预设重温每件信物一次。只有双方都说完才记作聊过。
const MIN_AGE := 5
const OBJECTS := {"leafmark":"红叶书签","jam":"草莓书签","suncloth":"衣服","bell":"风铃",
	"mill":"纸风车","boat":"纸船","stars":"灯串","sign":"冰箱上的音符","daisy":"桌上的小花",
	"volume":"唱片","sofa":"沙发","quilt":"毯子","plate":"留饭的盘盖","cup":"茶杯","table":"餐桌"}
const PLACES := {"leafmark":"tea","suncloth":"bedroom","sign":"meal","daisy":"meal","volume":"tea",
	"sofa":"tea","quilt":"bedroom","plate":"meal","cup":"tea","table":"meal"}
var period: Callable
var cue := ""
var _request_day := 0
var _slot := ""
var _ticket := -1
var _proposal := {}
var _fallback := false
# 场景、聊完后行动的人与去处、小玲先开口 / 小奈先开口。
const CUES := {
	"leafmark":["tea",1,"book",
		["红叶旁边的小脚印，没褪色呢。","你替我记了页数，我给它画条回家的路。"],
		["你夹的那片红叶，我一直没舍得换。","换了，你画的两只脚丫去哪儿呀？"]],
	"jam":["window",1,"book",
		["那两张草莓书签，我都没舍得弄皱。","书角也没再折过。来，挑本书吧。"],
		["剪这两颗草莓的时候，我还在生你的气。","那你还剪了我那份呀。今晚还一起读吗？"]],
	"suncloth":["bedroom",0,"leaf",
		["一看见衬衫，就想起那两只连在一起的袖子。","你还套在手上，跑来敲我的门。"],
		["还记得那次，两件衬衫只用了一枚夹子吗？","记得，袖子里全是太阳的味道。"]],
	"bell":["window",0,"desk",
		["风铃头一回响，靠的是我那本书。","我还纳闷，怎么只刮了一下风。"],
		["那天等风铃响，等得我都快睡着了。","早知道，就早一点拿书扇啦。"]],
	"mill":["window",1,"desk",
		["你折的风车没动，我的刘海先飞了。","这次你站我身后嘛。"],
		["第一次吹这架风车，偏了一点。","一点？我头发都飞起来了。"]],
	"boat":["window",1,"desk",
		["一号码头的小船，还收车票吗？","它自己就是车票呀，船长。"],
		["那张过期车票，折成船以后倒一直能用。","下一站，窗台一号码头。"]],
	"stars":["window",1,"book",
		["那串小灯，本来只打算让你多读一章。","嗯。下一章也很短。"],
		["你找来这串灯那晚，我又多看了一章。","我就知道你会舍不得合上书。"]],
	"sign":["meal",0,"music",
		["冰箱上的音符，我每次放歌都先看一眼。","今天翻到有声音的那面吧。"],
		["画这张音符的时候，怕你看不懂休止符。","看懂啦。今天想听哪一张？"]],
	"daisy":["meal",0,"leaf",
		["你剪了枝花以后，餐桌才算摆齐了。","谁叫你一直空着那一块呢。"],
		["那天剪花，是看你总空着桌子中间。","被你发现了。去看看还有没有新开的吧。"]],
	"volume":["tea",0,"music",
		["那张唱片，差一点就让我关掉了。","小声一点就好。翻书的时候刚刚好。"],
		["那次读书，唱片声小得像隔了扇门。","还想听吗？我去放轻一点。"]],
	"album_ling":["tea",0,"desk",
		["坐这张沙发给你看照片那回，手都快举酸了。","下回我靠近一点。"],
		["沙发明明这么宽，那天却挤在一头。","怕你看不清我手机上的照片嘛。"]],
	"album_nai":["tea",1,"desk",
		["这沙发好像比看你照片那天宽了。","那天你都快钻进我手机里了。"],
		["想起那回，在沙发上给你看照片。","我凑那么近，是想看你拍的小细节。"]],
}

var id := ""
var day := 0
var first := 0
var _next := 0.0
var _checking := false
var _retry := {}
var _approved := []
var _until := 0.0


func pair() -> Array:
	return [] if id=="" or cue!="" else CUES[id][3+first]


func _target(plan, topic: String) -> Array:
	match topic:
		"leafmark": return [plan.house.closed_book,Vector3(0.045,0.04,0.13)]
		"jam": return [plan.keepsakes.markers,Vector3(0.077,0.016,0.076)]
		"suncloth":
			if plan.house.linen.is_visible_in_tree():
				return [plan.house.linen,Vector3(0.38,-0.3,0)]
			return [plan.house.folded,Vector3.UP*0.08]
		"bell": return [plan._chime,Vector3.DOWN*0.30]
		"mill": return [plan._rotor,Vector3.ZERO]
		"boat": return [plan.keepsakes.boat,Vector3.UP*0.08]
		"stars": return [plan.keepsakes.garland,Vector3.DOWN*0.27]
		"sign": return [plan.keepsakes.note,Vector3.BACK*0.035]
		"daisy": return [plan.keepsakes.flowers,Vector3.UP*0.32]
		"volume": return [plan.vinyl,Vector3.UP*0.03]
		"table": return [plan.dining,plan.TABLE+Vector3.UP*0.82]
		"quilt": return [plan._quilt,Vector3.UP*0.06]
		"cup": return [plan.cups[0],Vector3.UP*0.08]
		"plate": return [plan.covered,Vector3.UP*0.12]
		_: return [plan.movable.sofa.item,Vector3(0,0.72,0.12)]


func spotter(life: Node, topic: String) -> int:
	var target := _target(life._plan,topic)
	var item: Node3D = target[0]
	if not item.is_visible_in_tree():
		return -1
	var point := item.to_global(target[1])
	for i in [life.memory.day%2,1-life.memory.day%2]:
		if life.agents[i].position.distance_to(point)<=3.6 and life.can_see(i,point):
			return i
	return -1


func _verify(life: Node, key: Array) -> void:
	_checking = true
	var allowed: bool = await life.dialogue.core.home_recollection(key[0],key[1],key[2])
	_checking = false
	if allowed and is_instance_valid(life) and life.is_inside_tree():
		_approved = key
		_until = life._clock+3.0
		_next = life._clock
		_retry.erase(key[2])


func _options(m) -> Array:
	# 游戏只提供有据可查的日期和编号。心织再核对两份原始经历，不传手写内容。
	var candidates := []
	for topic in m.synced_days:
		if m.stories.recently_discussed(topic,m.day):
			continue
		var at: int = m.stories.first_days.get(topic,m.synced_days[topic])
		if at>m.day-2 or at>m.synced_days[topic]:
			continue
		if not m.stories.BOOK.has(topic) and not topic.begins_with("album_") and not topic.begins_with("shared_") \
				and not topic.begins_with("favor_") and not topic.begins_with("dishes_") and topic not in ["guest_visit","guest_breakfast"]:
			continue
		candidates.append([at,topic])
	# 不消耗住宅作息的随机数，每天轮换长短不同的经历。
	var seed_day: int = m.day
	candidates.sort_custom(func(a,b): return hash([seed_day,a])<hash([seed_day,b]))
	return candidates.slice(0,32)


func _ask(life: Node, item: String, who: int, options: Array) -> void:
	_checking = true
	var d = life.dialogue
	_slot = d.journey
	_request_day = life.memory.day
	# 不因重开游戏而再次计费，模型选择沉默时也不追问。
	life.memory.stories.considered_day = _request_day
	if not life.memory.save():
		_checking = false
		life.together.feedback.emit(life.memory.warning)
		return
	_ticket = d._serial+1
	var node: Node3D = _target(life._plan,item)[0]
	var at := node.global_position
	await d.prepare("associate",period.call(),item,who,[life.mood(0),life.mood(1)],"",0,options)
	_checking = false
	if not is_instance_valid(life) or not life.is_inside_tree() or not still_valid(life,false):
		return
	_fallback = d.reason in ["timeout","service","format","offline"]
	if d.reason=="ready":
		_proposal = {"item":item,"who":who,"position":at,"until":life._clock+6.0}
	_next = life._clock


func still_valid(life: Node, ready := true) -> bool:
	var d = life.dialogue
	return d.enabled and d._serial==_ticket and d.journey==_slot and d.core and d.core.get_save_id()==_slot \
		and life.memory.day==_request_day and (not ready or not d._ready_pair.is_empty())


func _spontaneous(life: Node) -> bool:
	var d = life.dialogue
	if not _proposal.is_empty():
		var p := _proposal
		_proposal = {}
		if not still_valid(life):
			return false
		# 看见后可以走开几步，但物件被收起或移动、玩家打断、换档时放弃这次联想。
		var node: Node3D = _target(life._plan,p.item)[0]
		if life._clock>p.until or not node.is_visible_in_tree() or node.global_position.distance_to(p.position)>0.1:
			d.cancel()
			return false
		id = d._ready_pair.topic
		day = int(d._ready_pair.memory_day)
		first = p.who
		cue = p.item
		life._begin(PLACES.get(cue,"window"),"",id,true)
		return true
	if life.memory.stories.considered_day==life.memory.day or not d.can_associate() or life._next_meeting-life._clock<6 or not period.is_valid():
		return false
	var options := _options(life.memory)
	if options.is_empty():
		return false
	for item in OBJECTS:
		var who := spotter(life,item)
		if who>=0:
			_fallback = false
			_ask(life,item,who,options)
			break
	return false


func consider(life: Node) -> bool:
	if _checking or life._clock<_next:
		return false
	_next = life._clock+0.35
	var m = life.memory
	var stories = m.stories
	var phone = life.phone
	if m.hour<9 or m.hour>21 or stories.recalled_today(m.day) or life._clock<4.0 \
			or life.offer!="" or life.sharing!="" or m.away.pending!="" or life.sleeping.has(true) \
			or life._greet.max()>0 or stories.unsettled() or stories.promised() or stories.quiet_music() \
			or phone.active>=0 or phone._writing or phone.pending.has(true):
		return false
	var slot: String = life.dialogue.journey
	if life.dialogue.enabled and slot!="" and not m._protected:
		if _spontaneous(life):
			return true
		if _checking or (stories.considered_day==m.day and not _fallback):
			return false
	for topic in stories.first_days:
		var when: int = stories.first_days[topic]
		if m.day-when<MIN_AGE or stories.revisited.has(topic) or stories.recently_discussed(topic,m.day) or life._clock<_retry.get(topic,0.0):
			continue
		var who := spotter(life,topic)
		if who<0:
			continue
		# 正式旅程由心织核对两条原始记忆，读档、切档或等待期间不会沿用旧许可。
		if slot!="":
			var core = life.dialogue.core
			if not core or not core.is_active() or core.get_save_id()!=slot or m.synced_days.get(topic,0)<when:
				continue
			var key := [slot,when,topic,m.day]
			if key!=_approved or life._clock>_until:
				_retry[topic] = life._clock+30.0
				_verify(life,key)
				return false
		_approved = []
		id = topic
		day = when
		first = who
		life._begin(CUES[id][0],"",id,true)
		return true
	return false


func record(life: Node) -> Array:
	var m = life.memory
	if cue=="":
		m.stories.revisited[id] = m.day
		return []
	m.stories.associations.push_front([m.day,day,id,cue])
	if m.stories.associations.size()>12:
		m.stories.associations.pop_back()
	return life.dialogue._ready_pair.actions.duplicate()


func follow_up(life: Node, topic: String, decisions: Array) -> void:
	if decisions.is_empty():
		var default_action: Array = CUES[topic]
		decisions = ["none","none"]
		decisions[default_action[1]] = default_action[2]
	if decisions==["none","none"]:
		return
	if decisions[0]==decisions[1]:
		decisions[1-first] = {"cook":"dish","book":"shelf","leaf":"bloom","music":"west","desk":"book"}[decisions[first]]
	life._offer_due = maxf(life._offer_due,life._clock+14.0)
	life.chores._next = maxf(life.chores._next,life._clock+9.0)
	life.moment._retry = maxf(life.moment._retry,life._clock+9.0)
	for i in 2:
		var job: String = decisions[i]
		if job=="none" or life.bedtime(i) or not life._plan.stations.has(job):
			continue
		if job=="music" and (life._clock<life._quiet_until or life.memory.stories.quiet_music()):
			continue
		var goal: Vector3 = life._plan.stations[job][0]
		var path := NavigationServer3D.map_get_path(life._nav_map,life.agents[i].global_position,goal,true)
		if not path.is_empty() and path[-1].distance_to(goal)<0.22:
			life._send(i,job,true)
