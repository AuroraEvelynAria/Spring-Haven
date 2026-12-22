extends RefCounted

## 两位住户自己推进家务。玩家可以接手当前的一件小事，离开时不阻塞下一步。
signal cue(id: String)
signal note_opened
const Plan := preload("res://scenes/SharedHome/HomePlan.gd")
const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const Stories := preload("res://scenes/SharedHome/HomeStories.gd")
enum Phase { OFF, COOK, CARRY, SERVE, WAIT, SIT, EAT, RISE, CLEAR, SINK, WASH, DRY }
const TITLES := ["","热锅煎蛋","端上早餐","摆好餐具","留一份早饭","拉椅子入座","一起吃早餐","吃饱啦","收拾餐桌","送去水槽","洗净碗碟","擦干归位"]
const HELP := ["打个鸡蛋","放上果汁","尝一口吐司","收起杯子","帮忙擦干"]
const REPLIES := ["这颗蛋就交给你啦。","谢谢，刚好想喝一口果汁。","慢慢吃。果酱还有呢。","谢谢，你拿杯子，我收盘子。","洗好一只给你一只，接着哦。"]
const CUES := ["pan","cup","bite","clear","dry"]
const SEAT_TIME := 1.3
const MEAL_TIME := 15.0
var phase := Phase.OFF
var joined := false
var spotted := false
var seated := [false,false]
var time := 0.0
var _life: Node
var _plan: Plan
var _memory: Memory
var _retry := 0.0
var _beat := -1
var _episode := ""
var _words: Array = []
var _flexible := false
var _plate_topic := ""
var _table_items: Array[Vector3] = []
var _tray := Node3D.new()
var _saucer := Node3D.new()
var _treat := Node3D.new()
var _crust := Node3D.new()
var _spoon := Node3D.new()
var _favor := ""
var _receiver := 0
var _left_on_table := false
const OFFER_TIME := 4.15
var _guest := false
var cook := 0
var other := 1
var _hands := [false,false]
var _clearing := false
var _invited := false
var _cooking := false


func setup(life: Node, plan: Plan, memory: Memory) -> void:
	_life = life
	_plan = plan
	_memory = memory
	for item in plan.place_settings:
		_table_items.append(item.position)
	plan.add_child(_tray)
	plan._panel(_tray,Vector3.ZERO,Vector3(0.73,0.036,0.43),"86513a")
	for x in [-0.34,0.34]:
		plan._panel(_tray,Vector3(x,0.056,0),Vector3(0.038,0.076,0.409),"c38a54")
	_tray.hide()
	_build_saucer()


# 和餐具挂在同一张桌上。杯碟之间的空隙只放一只小碟，不占玩家的位置。
func _build_saucer() -> void:
	_plan.breakfast.add_child(_saucer)
	_saucer.name = "LittleSaucer"
	_saucer.scale = Vector3.ONE*0.86
	_plan._disc(_saucer,Vector3.ZERO,0.104,0.016,"638982")
	_plan._disc(_saucer,Vector3.UP*0.011,0.099,0.012,"f9f0d6")
	_plan._disc(_saucer,Vector3.UP*0.018,0.085,0.005,"f0dcb8")
	_saucer.add_child(_treat)
	_treat.add_child(_crust)
	_treat.add_child(_spoon)
	for i in 2:
		var piece := Node3D.new()
		_crust.add_child(piece)
		piece.position = Vector3(0.031*(i*2-1),0.038,0)
		piece.rotation.y = -0.18 if i==0 else 0.08
		_plan._panel(piece,Vector3.ZERO,Vector3(0.052,0.033,0.113),"c47132")
		_plan._panel(piece,Vector3.UP*0.017,Vector3(0.048,0.009,0.106),"efac50")
		_plan._panel(piece,Vector3(0,0.02,0.044),Vector3(0.051,0.012,0.025),"874122")
		for j in 3:
			_plan._disc(piece,Vector3(-0.011+j*0.009,0.023,-0.033+j*0.022),0.005,0.003,"9c5127")
	_plan._panel(_spoon,Vector3(0,0.029,-0.036),Vector3(0.016,0.011,0.127),"aa7441")
	_plan._disc(_spoon,Vector3(0,0.032,0.035),0.039,0.012,"b98147")
	for i in 7:
		_plan._disc(_spoon,Vector3(0.016,0.042,0).rotated(Vector3.UP,i*0.51)+Vector3(0,0,0.04),0.01,0.01,"fffdf0")
	_saucer.hide()


func _start_favor() -> void:
	_favor = _memory.next_favor() if _memory.breakfast_stage<2 and not _memory.stories.unsettled() else ""
	_left_on_table = false
	_saucer.hide()
	if _favor=="":
		return
	_receiver = Memory.FAVORS[_favor][0]
	_spoon.visible = _favor=="sugar"
	_crust.visible = not _spoon.visible
	_crust.get_child(0).scale.z = 0.56 if _favor=="split" else 1.0
	_crust.get_child(1).scale.z = 0.72 if _favor=="split" else 1.0
	_treat.scale = Vector3.ONE


func _give(seconds: float) -> void:
	# 先把小碟往身边挪一挪，再悄悄推给邻座。落定以后才记这次心意。
	var side := 1.0 if _receiver==cook else -1.0
	var slide := smoothstep(0.78,2.14,seconds)
	_saucer.visible = true
	_saucer.position = Plan.TABLE+Vector3(side*lerpf(-0.106,0.106,slide),0.793,-0.348-0.012*sin(PI*slide))
	_saucer.rotation.y = side*(0.18-0.48*slide)
	if seconds>=2.14 and not _left_on_table:
		_left_on_table = true
		cue.emit("plate")
		if _memory.leave_favor(_favor):
			_life.quiet_title = Memory.FAVORS[_favor][1]
			_life._title_until = _life._clock+4.2
			_save(1)


func _favor_pose(i: int, doll: Node3D, side: float) -> void:
	var seconds := time-SEAT_TIME
	if seconds<0:
		return
	if i!=_receiver:
		var reach := smoothstep(0.0,0.75,seconds)*(1.0-smoothstep(1.96,2.78,seconds))
		doll.global_position += Vector3(side*0.096,0,0.078)*reach
		doll.reach_to(0 if side<0 else 1,_saucer.global_position+Vector3(-side*0.078,0.04,-0.02),reach)
		doll.head.rotation.y = side*(0.23+0.38*reach-0.45*smoothstep(2.1,2.8,seconds))
		doll.head.rotation.x += 0.14*reach
	else:
		var notice := smoothstep(1.57,2.32,seconds)
		var look := smoothstep(2.4,3.16,seconds)
		doll.head.rotation.y = side*(0.08+0.57*look)
		doll.head.rotation.x += 0.24*notice*(1-look)+0.21*sin(PI*smoothstep(3.1,3.87,seconds))
		doll.head.rotation.z = side*0.14*sin(PI*look)


func active() -> bool:
	return phase!=Phase.OFF


func due() -> bool:
	if _life._clock<_retry or _life.together.active() or active():
		return false
	if _memory.day==_memory.breakfast_day:
		return _memory.breakfast_stage<3
	if _memory.stories.promised() and _memory.day>_memory.stories.seen.alarm and _memory.hour<10:
		return false
	return _memory.hour>=6.3 and _memory.hour<10.3


func _save(stage: int) -> void:
	_memory.breakfast_day = _memory.day
	_memory.breakfast_stage = stage
	if not _memory.save():
		_life.together.feedback.emit(_memory.warning)


func _change(next: Phase, sound := "") -> void:
	phase = next
	time = 0
	if sound!="":
		cue.emit(sound)


# 谁端菜就坐靠水槽的一侧，另一人从卧室过来不用从椅背和冰箱之间挤过去。
func _seat(i: int) -> int:
	return (i ^ cook) if i<2 else 2


func start() -> void:
	_life.chores.cancel()
	_life.offer = ""
	_life._morning = false
	_life._greet = [0.0,0.0]
	_life._clear_cups()
	_plan.drying.hide()
	for dish in _plan.drying.get_children():
		dish.hide()
	_plan.juice.visible = _memory.breakfast_day==_memory.day and (_memory.breakfast_help & 2)!=0
	_guest = false
	_invited = false
	_cooking = false
	_clearing = false
	_episode = ""
	_words = []
	_flexible = false
	_plate_topic = ""
	_beat = -1
	_hands = [false,false]
	spotted = false
	seated = [false,false]
	if _memory.day!=_memory.breakfast_day or _memory.house.used_day!=_memory.day:
		_memory.start_breakfast()
		_plan.house.sync(_memory.house)
		_save(_memory.breakfast_stage)
	_plan.house.crumbs.hide()
	cook = _memory.cook
	other = 1-cook
	_start_favor()
	if _memory.breakfast_stage<2:
		_episode = _memory.breakfast_story()
		# 小奈早起的两句开场保留，接下来再谈昨天的盘子。
		if _episode=="turn":
			_plate_topic = _memory.yesterday_plate()
		_flexible = _episode in Stories.BREAKFAST_NOTES
		if _flexible:
			_life.meeting_planned.emit("breakfast")
	_guest = not _memory.has_plate()
	_plan.covered.visible = _memory.has_plate()
	_plan.strawberry.visible = _memory.stories.unsettled()
	_plan.jam_jar.visible = _plan.strawberry.visible and _memory.breakfast_stage==1
	_plan.jam_jar.position.x = Plan.TABLE.x-0.345
	_plan.jam_jar.rotation.y = 0
	_plan.breakfast.visible = _memory.breakfast_stage>0
	for i in 3:
		_plan.place_settings[i].position = _table_items[_seat(i)]
		_plan.place_settings[i].rotation = Vector3.ZERO
		_plan.place_settings[i].scale = Vector3.ONE
		_plan.place_settings[i].visible = i<2 or _guest
		_plan.place_settings[i].get_child(-1).visible = (_memory.breakfast_help&8)==0
		if i<2:
			_plan.place_settings[i].get_child(-1).position.x = 0.268 if i==cook else -0.268
		_plan.food[i].visible = _memory.breakfast_stage<2
		var taken := i==2 and (_memory.breakfast_help&4)!=0
		_plan.food[i].scale = Vector3.ONE*(0.42 if taken else 1.0)
		_plan.crumbs[i].visible = _memory.breakfast_stage==2 or taken
	if _memory.breakfast_stage==2:
		_life._send(cook,"serve")
		_life._send(other,"wipe")
		_change(Phase.CLEAR)
	elif _memory.breakfast_stage==1:
		_life._send(cook,"seat0")
		_change(Phase.WAIT)
	else:
		_change(Phase.COOK)
		_life._send(cook,"cook")


func status(i: int) -> String:
	if phase==Phase.SIT and _favor!="" and time>=SEAT_TIME:
		return "悄悄推过小碟" if i!=_receiver else ("发现了小碟" if _left_on_table else "等早餐")
	if phase<Phase.SIT and i==other:
		return "去吃早餐" if _invited else "慢慢醒来"
	if i==cook and cook==1 and phase==Phase.COOK:
		return "早起煎蛋"
	if i==cook and phase==Phase.SERVE and _plan.strawberry.visible:
		return "偷偷添果酱"
	if phase>=Phase.CLEAR and i==other:
		return "擦餐桌" if phase<Phase.DRY else "收好抹布"
	return TITLES[phase]


func help_index() -> int:
	if phase==Phase.COOK:
		return 0
	if phase<=Phase.SIT:
		return 1
	if phase==Phase.EAT:
		return 2
	if phase<=Phase.SINK:
		return 3
	return 4


func helped() -> bool:
	return (_memory.breakfast_help & (1<<help_index()))!=0


func toggle_join() -> void:
	if not active() or _life.paused:
		return
	joined = not joined
	if joined:
		if phase<=Phase.EAT:
			_guest = true
			_plan.place_settings[2].show()
		_life.together.feedback.emit("给你留了位子，按 E 一起动手" if phase<=Phase.EAT else "正好，我们一起收拾吧")
	else:
		_life.together.feedback.emit("你先忙，剩下的交给我们。")


func help() -> void:
	if not joined or not active() or helped() or _life.paused:
		return
	var index := help_index()
	_memory.breakfast_help |= 1<<index
	cue.emit(CUES[index])
	_life.together.feedback.emit(REPLIES[index])
	match index:
		0:
			_plan.egg.show()
			_plan.stove_mist.emitting = true
		1:
			_plan.juice.show()
		2:
			_plan.food[2].scale = Vector3.ONE*0.42
			_plan.crumbs[2].show()
		3:
			for item in _plan.place_settings:
				item.get_child(-1).hide()
		4:
			_plan.drying.show()
			_plan.drying.get_child(0).show()
	_save(_memory.breakfast_stage)


func _arrived(i: int, job: String) -> bool:
	return not _life.moving[i] and _life.action[i]==job and _life.agents[i].position.distance_to(_plan.stations[job][0])<0.39


func _invite() -> void:
	if _invited or _life.bedtime(other):
		return
	_invited = true
	_life._send(other,"seat1")


func topic() -> String:
	if not _plate_topic.is_empty():
		return _plate_topic
	return "found" if _episode=="thanks" else _episode


func speaker() -> int:
	return Stories.BOOK[_episode].first


func local_only() -> void:
	if not _flexible or _words.is_empty():
		return
	var offset := 0 if _plate_topic.is_empty() else 2
	if _beat<offset:
		_words = []
	elif _beat==offset:
		_words = _words.slice(0,offset+1)+["嗯，先趁热吃吧。"]


func _play_line() -> void:
	if _episode=="":
		return
	var data: Dictionary = Stories.BOOK[_episode]
	var n := floori((time-0.8)/3.32)
	var offset := 0 if _plate_topic.is_empty() else 2
	if n>=0 and _words.is_empty():
		if offset>0:
			_words = data.lines.slice(0,offset)+_life.dialogue.resolve(topic())
		else:
			_words = _life.dialogue.resolve(topic(),data.lines) if _flexible else data.lines
	if n>_beat and n<_words.size():
		_beat = n
		if _flexible and n>=offset:
			_life.dialogue.mark(n-offset)
		_life.speech.emit((int(data.first)+n)%2,_words[n])


func tick(delta: float) -> void:
	time += delta
	if phase<=Phase.WAIT and not _invited:
		if _life.bedtime(other):
			_life._solo(other)
		else:
			_invite()
	if _invited and not spotted and _plan.breakfast.visible and phase>=Phase.WAIT and phase<=Phase.SIT:
		spotted = _life.can_see(other,_plan.place_settings[other].global_position+Vector3.UP*0.14)
		if spotted:
			if cook==1:
				_life.speech.emit(0,"咦，煎蛋已经摆好了？")
			elif _plan.strawberry.visible:
				_life.speech.emit(1,"……草莓。")
			else:
				_life.speech.emit(1,_life.dialogue.cue("spot"))
	match phase:
		Phase.COOK:
			if not _arrived(cook,"cook"):
				time = 0
				return
			if not _cooking:
				_cooking = true
				cue.emit("pan")
				_plan.stove_mist.emitting = true
			_plan.pan.rotation.y = sin(time*5)*0.14
			_plan.egg.visible = time>=1.9 or (_memory.breakfast_help&1)!=0
			if time>=6.2:
				_plan.pan.rotation.y = 0
				_plan.egg.hide()
				_plan.stove_mist.emitting = false
				_plan.breakfast.show()
				_life._send(cook,"serve")
				_change(Phase.CARRY,"cup")
		Phase.CARRY:
			if _arrived(cook,"serve"):
				_change(Phase.SERVE)
		Phase.SERVE:
			if time>=1.55:
				_plan.breakfast_mist.emitting = true
				if _plan.strawberry.visible:
					_plan.jam_jar.show()
					_life._quiet("secret")
				elif cook==1:
					_life._quiet("apron")
				elif _life.sleeping[1]:
					_life._quiet("breakfast")
				_save(1)
				_change(Phase.WAIT,"plate")
				_life._send(cook,"seat0")
		Phase.WAIT:
			if _plan.jam_jar.visible and _cooking:
				_plan.jam_jar.position.x = Plan.TABLE.x-0.055-0.29*smoothstep(0.05,1.38,time)
				_plan.jam_jar.rotation.y = (1-smoothstep(0.46,1.55,time))*PI
			if _arrived(cook,"seat0") and _arrived(other,"seat1"):
				_change(Phase.SIT,"chair")
		Phase.SIT:
			if _favor!="" and time>=SEAT_TIME:
				_give(time-SEAT_TIME)
			if time>=SEAT_TIME+(OFFER_TIME if _favor!="" else 0.0):
				_change(Phase.EAT)
		Phase.EAT:
			if _left_on_table:
				var eaten := smoothstep(2.48+_receiver*0.71,3.62+_receiver*0.71,time)
				_treat.scale = Vector3.ONE*maxf(0.001,1.0-eaten)
			_play_line()
			for i in 2:
				var bites := clampi(floori((time+0.55-i*0.71)/4.1),0,3)
				var amount := 1.0-0.31*bites
				_plan.food[i].scale = Vector3(amount,1,amount)
				_plan.food[i].visible = bites<3
				_plan.crumbs[i].visible = bites>0
				_life.appetite[i] = maxf(0,_life.appetite[i]-delta*0.11)
			if time>7:
				_plan.breakfast_mist.emitting = false
			if time>=maxf(MEAL_TIME,Stories.BOOK[_episode].lines.size()*3.32):
				_memory.finish_eating(_episode)
				_plan.show_stories(_memory)
				_life.meetings_finished += 1
				# 只认实际吃过的那一口。帮忙做饭或洗碗不应让玩家错过留饭。
				if _memory.has_plate():
					_plan.place_settings[2].hide()
					_plan.covered.show()
					_guest = false
				_save(2)
				_change(Phase.RISE,"chair")
		Phase.RISE:
			if time>=SEAT_TIME:
				_life._send(cook,"serve")
				_life._send(other,"wipe")
				_change(Phase.CLEAR)
		Phase.CLEAR:
			if not (_arrived(cook,"serve") and _arrived(other,"wipe")):
				time = 0
				return
			if not _clearing:
				_plan.juice.hide()
				_saucer.hide()
				_plan.jam_jar.hide()
				_clearing = true
				cue.emit("clear")
			if time>=2.1:
				_life._send(cook,"sink")
				_change(Phase.SINK)
		Phase.SINK:
			if _arrived(cook,"sink"):
				_plan.faucet.show()
				_change(Phase.WASH,"wash")
		Phase.WASH:
			if time>6.0:
				_plan.drying.show()
				_plan.faucet.hide()
				_plan.breakfast.hide()
				_plan.napkin.hide()
				_change(Phase.DRY,"dry")
				_life.speech.emit(other,_life.dialogue.cue("washed"))
		Phase.DRY:
			if time>2.7:
				_finish()


func _finish() -> void:
	_memory.breakfast_stage = 3
	_memory.stories.activity("dishes_ling" if cook==0 else "dishes_nai",_memory.day)
	_plan.house.sync(_memory.house)
	if _memory.breakfast_help!=0:
		_memory.record("breakfast")
		_life.together.feedback.emit("一起忙活的早晨，已写进小家手记" if _memory.warning=="" else _memory.warning)
	else:
		_save(3)
	if _memory.has_plate() and _memory.warning=="":
		_life.together.feedback.emit("给你留了一份，在餐桌上。")
	interrupt()
	_life._wait = [2.8,1.4]
	_life._next_meeting = _life._clock+14.0
	_life._offer_due = _life._clock+32.0


func take_plate() -> void:
	if not _memory.has_plate() or _life.paused or active() or _life.together.active():
		return
	_plan.covered.hide()
	cue.emit("bite")
	_life._quiet("found")
	if _memory.warning=="":
		note_opened.emit()


func interrupt() -> void:
	_life.dialogue.cancel()
	_saucer.hide()
	_favor = ""
	_left_on_table = false
	_retry = _life._clock+3.5
	joined = false
	phase = Phase.OFF
	_plan.faucet.hide()
	_plan.napkin.hide()
	_plan.egg.hide()
	_plan.stove_mist.emitting = false
	_plan.breakfast_mist.emitting = false
	_plan.breakfast.hide()
	_tray.hide()
	for i in 2:
		_life.agents[i].get_node("Contact").visible = not _life.sleeping[i]
		_life.agents[i].get_node("Contact").position = Vector3.UP*0.002
		_life.agents[i].collision_layer = 0 if _life.sleeping[i] else 2
		_life.visuals[i].stand()
		seated[i] = false


func pose(i: int) -> String:
	if phase==Phase.WAIT and i==cook and not _life.moving[i]:
		return "rest"
	if phase==Phase.COOK and i==cook and not _life.moving[i]:
		return "cook"
	if i==cook and phase in [Phase.CARRY,Phase.SERVE,Phase.CLEAR,Phase.SINK]:
		return "tray"
	if (i==cook and phase==Phase.WASH) or (i==other and phase in [Phase.CLEAR,Phase.SINK,Phase.WASH]):
		return "wash"
	if not _life.moving[i] and phase==Phase.WAIT:
		return "nod" if spotted else "idle"
	return "idle"


func _cloth_position() -> Vector3:
	var clock: float = _life._clock
	return _plan.table_at()+Vector3(-0.533+sin(clock*5)*0.078,0.802,0.079+0.069*cos(clock*3))


func _move_dishes() -> void:
	var hand: Node3D = _life.visuals[cook]
	var weight := 0.0
	if phase in [Phase.CARRY,Phase.SINK]:
		weight = 1.0
	elif phase==Phase.SERVE:
		weight = 1.0-smoothstep(0.15,1.52,time)
	elif phase==Phase.CLEAR:
		weight = smoothstep(0.28,1.98,time)
	elif phase==Phase.WASH:
		weight = 1
	var to_sink := smoothstep(0.05,1,time) if phase==Phase.WASH else 0.0
	_tray.visible = weight>0.1 and to_sink<0.88
	_tray.global_position = hand.to_global(Vector3(0,1.268,0.548)).lerp(Vector3(5.8,0.98,2.23),to_sink)
	_tray.rotation.y = hand.global_rotation.y
	_tray.scale = Vector3.ONE*clampf(weight*1.4,0.01,1)
	if _tray.visible:
		hand.support(_tray,Vector3(0.157,-0.055,-0.131),smoothstep(0.1,0.69,weight)*(1.0-smoothstep(0.12,0.8,to_sink)))
	var at_sink := Vector3(5.81,0.967,2.23)
	for i in 3:
		var item := _plan.place_settings[i]
		var home := _plan.dining.to_global(_table_items[_seat(i)])
		var pos := _tray.to_global(Vector3((i-1)*0.212,0.03,0))
		if phase>=Phase.CLEAR:
			pos = _tray.to_global(Vector3(0,0.035+i*0.027,0))
			_plan.food[i].hide()
		pos = pos.lerp(at_sink+Vector3.UP*(0.022*i+0.03*sin(time*6)),to_sink)
		item.global_position = home.lerp(pos,weight)+Vector3.UP*(sin(weight*PI)*0.19)
		var ratio := 0.53 if phase<Phase.CLEAR else 0.86
		item.scale = Vector3.ONE*lerpf(1,ratio,weight)
		item.get_child(-1).visible = phase<Phase.CLEAR or (weight<0.38 and (_memory.breakfast_help&8)==0)
		if phase==Phase.WASH:
			item.rotation = Vector3.ZERO
			item.visible = (i<2 or _guest) and time<5.5-i*1.57
	if phase==Phase.SINK or phase==Phase.WASH:
		_plan.napkin.show()
		_plan.napkin.global_position = _cloth_position()
		_plan.napkin.rotation.y = 0.22*sin(_life._clock*6)
	if phase==Phase.WASH:
		for j in 3:
			var dry_at := 2.8+j*1.29-(0.87 if (_memory.breakfast_help&16)!=0 else 0.0)
			_plan.drying.get_child(j).visible = (j<2 or _guest) and time>dry_at
		_plan.drying.show()
		_plan.faucet.scale.y = 1.0+0.009*sin(time*32)
		var scrubbing := clampi(2-floori((time-0.72)/1.57),0,2 if _guest else 1)
		var plate := _plan.place_settings[scrubbing]
		var lift := smoothstep(0.84,1.7,time)
		plate.position += Vector3(-0.272,0.075,0.014)*lift
		plate.rotation.z = (0.5+0.13*sin(time*7))*lift


func animate(i: int) -> void:
	var doll: Node3D = _life.visuals[i]
	var sitting := phase in [Phase.SIT,Phase.EAT,Phase.RISE]
	if not _life.moving[i] and not _life.sleeping[i]:
		var tempo := smoothstep(0,0.65,time)
		if phase==Phase.COOK and i==cook:
			doll.work_at(Vector3(5.25,0,1.28),Vector3(5.79,1.0,1.05),tempo*(1.0-smoothstep(5.63,6.18,time)))
		elif phase==Phase.WASH and i==cook:
			doll.work_at(Vector3(5.25,0,2.23),Vector3(5.81,0.95,2.23),tempo*(1.0-smoothstep(5.59,6.0,time)))
		elif phase in [Phase.CLEAR,Phase.SINK,Phase.WASH] and i==other:
			var weight := tempo if phase==Phase.CLEAR else 1.0
			if phase==Phase.WASH:
				weight *= 1.0-smoothstep(5.5,6,time)
			doll.work_at(_plan.table_at()+Vector3(-0.988,0,0.019),_plan.table_at(),weight)
			doll.activity = "wipe"
			if phase in [Phase.SINK,Phase.WASH]:
				var cloth := _cloth_position()
				var grip := cloth+Vector3(-0.062,0.056,0)
				doll.reach_to(0,grip,weight)
	if not _life.sleeping[i]:
		var contact := _life.agents[i].get_node("Contact") as Node3D
		contact.global_position = Vector3(doll.global_position.x,0.002,doll.global_position.z)
	if sitting:
		var t := clampf(time/SEAT_TIME,0,1)
		if phase==Phase.EAT:
			t = 1.0
		elif phase==Phase.RISE:
			t = 1.0-t
		seated[i] = t>0.5
		_life.agents[i].get_node("Contact").visible = not seated[i]
		_life.agents[i].collision_layer = 0 if seated[i] else 2
		var toward := -1.0 if i==cook else 1.0
		var beat := fmod(time+0.55-i*0.71,4.1)
		var bite := 0.0
		var pickup := 0.0
		var holding := false
		if phase==Phase.EAT and time<12.9:
			pickup = smoothstep(1.22,1.84,beat)*(1.0-smoothstep(3.18,4.04,beat))
			bite = smoothstep(1.87,2.92,beat)*(1.0-smoothstep(3.21,4.04,beat))
			holding = beat>=1.87 and beat<3.18
		if bite>0.85 and not _hands[i]:
			cue.emit("bite")
		_hands[i] = bite>0.85
		doll.sit(_plan.chairs[_seat(i)].global_position,t,toward,bite,time,
			_plan.place_settings[i].global_position,pickup,holding)
		if phase==Phase.SIT and _favor!="":
			_favor_pose(i,doll,toward)
		if phase==Phase.EAT and _episode=="jam":
			# 起先各自盯着盘子。等小玲说完抱歉，再慢慢抬头对视。
			var thaw := smoothstep(5.5+i*0.6,8.0+i*0.6,time)
			doll.head.rotation.y = lerpf(-toward*0.23,toward*0.58,thaw)*(1-bite)
			doll.head.rotation.x += (1-thaw)*0.22
			doll.head.rotation.z += toward*sin(PI*thaw)*0.19
	if i==cook and phase>=Phase.CARRY and phase<Phase.DRY:
		_move_dishes()
