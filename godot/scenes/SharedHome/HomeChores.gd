extends RefCounted

## 每次只占用一个人。外部邀约、就寝和早餐可以打断，真正做完后才改变手记。
signal kitchen_cue(id: String)

const House := preload("res://scenes/SharedHome/HomeHousehold.gd")
const Plan := preload("res://scenes/SharedHome/HomePlan.gd")
var job := ""
var worker := -1
var helped := false
var seconds := 0.0
var _leg := ""
var _next := 1.0
var _life: Node
var _plan: Plan


func setup(life: Node, room: Plan) -> void:
	_life = life
	_plan = room


func active() -> bool:
	return worker>=0


func start() -> bool:
	if _life._clock<_next or _life._next_meeting-_life._clock<3 or _life.sharing!="" or _life.offer!="" or _life._greet.max()>0:
		return false
	var m = _life.memory
	var id: String = m.house.next_job(m.day,m.hour)
	if id=="":
		return false
	job = id
	worker = House.JOBS[job][2]
	seconds = 0
	helped = false
	_leg = "washer" if job=="air" else House.JOBS[job][1]
	if _life.action[1-worker]==_leg:
		_life._send(1-worker,"book" if _leg!="book" else "music")
	_life._send(worker,_leg)
	if job=="rinse" and not m.habits.finished[worker] and m.habits.changed[worker]=="":
		var wish: String = m.habits.NAMES[m.habits.plans[worker]]
		_life.speech.emit(worker,"本来想"+wish+"的……先把小玲的杯子也洗了吧。")
	return true


func label() -> String:
	if job=="rinse":
		return "收茶杯" if _leg=="east" else ("把杯子送去厨房" if _life.moving[worker] else "冲洗茶杯")
	if job=="novel" and _life.memory.house.marked_page>0:
		return "从第 %d 页接着读" % _life.memory.house.marked_page
	return House.JOBS[job][0] if active() else ""


func assist() -> void:
	if not active() or helped or _life.paused:
		return
	helped = true
	_life.speech.emit(worker,House.JOBS[job][4])


func cancel() -> void:
	if not active():
		return
	if job=="rinse":
		if _leg=="sink" and seconds>0:
			_plan.faucet.hide()
		place_cups()
	_plan.house.bundle.hide()
	_plan.house.broom.hide()
	_plan.house.sync(_life.memory.house)
	worker = -1
	job = ""
	helped = false
	seconds = 0
	_next = _life._clock+1.5


func tick(delta: float) -> void:
	if _life.action[worker]!=_leg or _life.bedtime(worker):
		cancel()
		return
	_life._solo(1-worker)
	if _life.moving[worker]:
		return
	var m = _life.memory
	var before := seconds
	seconds += delta*(1.35 if helped else 1.0)
	if job=="rinse":
		if _leg=="east":
			if seconds>=1.65:
				_leg = "sink"
				seconds = 0.0
				_plan.table_steam.emitting = false
				kitchen_cue.emit("cup")
				_life._send(worker,"sink")
			return
		if before<0.55 and seconds>=0.55:
			_plan.faucet.show()
			kitchen_cue.emit("wash")
		if before<3.2 and seconds>=3.2:
			_plan.faucet.hide()
	elif job=="novel" and before<0.7 and seconds>=0.7 and m.house.marked_page>0:
		_life.small_sound.emit("read")
		var page: int = m.house.marked_page
		var thoughts := ["第 %d 页。还好，没把这一段翻过去。" % page,"她把叶尖对准了我读到的那一行。","咦，这片叶子都快压透明了。"]
		_life.speech.emit(worker,thoughts[floori(page/3.0)%thoughts.size()])
	if job=="air" and _leg=="washer":
		if seconds>1.0:
			_leg = "bloom"
			seconds = 0
			if _life.action[1-worker]==_leg:
				_life._send(1-worker,"music")
			_life._send(worker,_leg)
		return
	_life.agents[worker].call("look_toward",_plan.stations[_leg][1],0.8)
	if seconds< (5.3 if job in ["wash","novel"] else 4.0):
		return
	var story: String = m.house.finish(job,m.day,m.hour,helped)
	m.stories.activity(("help_" if helped else "chore_")+job,m.day)
	m.habits.after_chore(job,m.hour)
	_plan.house.sync(m.house)
	if story!="" and not m.stories.seen.has(story):
		_life._quiet(story)
	elif not m.save():
		_life.together.feedback.emit(m.warning)
	if job=="rinse":
		kitchen_cue.emit("dry")
	else:
		_life.small_sound.emit("read" if job in ["novel","mark"] else "fold")
	if helped and m.warning=="":
		_life.together.feedback.emit("和"+_life.NAMES[worker]+"一起"+label()+"  ·  已记在家务簿里")
	_life._wait[worker] = 1.2
	cancel()


func pose() -> String:
	if job=="rinse":
		if _leg=="east":
			return "idle" if _life.moving[worker] else "collect"
		return "collect" if _life.moving[worker] or seconds<0.4 else "wash"
	if job=="air" and _leg=="bloom":
		return "tray" if _life.moving[worker] else "hang"
	if job=="supply":
		return "tray" if seconds<3.45 else "cook"
	if _life.moving[worker]:
		return "idle"
	return {"wash":"wash","sweep":"sweep","air":"wash","gather":"hang","novel":"book","mark":"desk","supply":"cook"}[job]


func animate(delta: float) -> void:
	_plan.house.animate(delta,job=="wash" and seconds>0)
	_plan.fridge.step(delta,job=="supply" and seconds>0.0 and seconds<3.45)
	if not active():
		return
	var doll: Node3D = _life.visuals[worker]
	var props := _plan.house
	if job=="rinse":
		_move_cups(doll)
		return
	if job=="novel" and seconds>0.0:
		props.pages.hide()
		if _life.memory.house.marked_page>0:
			doll.find_bookmark(seconds)
	if job!="air" or _leg=="bloom":
		props.working(job,seconds,helped,doll)
	props.bundle.visible = (job=="air" and _leg=="bloom" and seconds<2.8) or (job=="gather" and seconds>1.8)
	if props.bundle.visible:
		props.bundle.global_transform = Transform3D(doll.global_basis.orthonormalized(),doll.to_global(Vector3(0,1.15,0.483)))
		doll.support(props.bundle,Vector3(0.172,-0.074,-0.074))
	props.broom.visible = job=="sweep" and not _life.moving[worker]
	if props.broom.visible:
		var angle := sin(seconds*6.0)
		var at := doll.to_global(Vector3(0.182*angle,0,0.31))
		at.y = 0.012
		props.broom.global_transform = Transform3D(doll.global_basis.orthonormalized()*Basis(Vector3.BACK,angle*0.16),at)
		for i in 2:
			var grip: Vector3 = props.broom.to_global(Vector3(0,0.846+i*0.171,0))
			doll.reach_to(i,grip,1.0)


# 收杯途中中断，恢复到最后一个已完成的状态。杯子始终只有同一对。
func place_cups(serving := false) -> void:
	var house: House = _life.memory.house
	for i in 2:
		var cup := _plan.cups[i]
		cup.rotation = Vector3.ZERO
		cup.position = _plan.cup_spots[i]
		cup.get_child(1).visible = serving
		cup.visible = serving or house.cups_at>0
		if not cup.visible and house.last.has("rinse"):
			cup.show()
			cup.position = _dry_spot(i)
			cup.rotation.x = PI


func _dry_spot(i: int) -> Vector3:
	return Vector3(5.62+0.21*i,1.075,2.64)


func _move_cups(doll: Node3D) -> void:
	if _leg=="east":
		var bend := smoothstep(0.0,0.57,seconds)*(1.0-smoothstep(1.04,1.65,seconds))
		doll.work_at(Vector3(-2.666,0,2.10),Vector3(-3.33,0.5,2.10),bend,0.85)
	else:
		var lean := smoothstep(0.0,0.6,seconds)*(1.0-smoothstep(3.46,4.0,seconds))
		doll.work_at(Vector3(5.27,0.0,2.23),Vector3(5.92,1.0,2.23),lean)
	for i in 2:
		var cup := _plan.cups[i]
		var hand: Vector3 = doll.cup_grip(i)
		if _leg=="east":
			var lift := smoothstep(0.51+0.31*i,1.12+0.37*i,seconds)
			var slide := _plan.cup_spots[i]
			if i==0:
				slide += Vector3(0.26,0,-0.09)*smoothstep(0.38,0.68,seconds)
			cup.position = slide.lerp(hand,lift)
			cup.position.y += 0.09*sin(lift*PI)
			var grip := cup.position+Vector3(0.086,0.066,0)
			doll.reach_to(i,grip,smoothstep(0.08,0.52,seconds)*(1.0-smoothstep(0.73,1.0,lift)))
			continue
		var rinse := smoothstep(0.08,0.67,seconds)
		var t := seconds-1.18*i
		var under := smoothstep(0.45,0.89,t)*(1.0-smoothstep(1.55,1.96,t))
		var at := Vector3(5.66,1.02,2.07+0.31*i).lerp(Vector3(5.91,1.00,2.23),under)
		var dry := smoothstep(1.55,2.37,t)
		cup.position = hand.lerp(at,rinse).lerp(_dry_spot(i),dry)
		cup.position.y += 0.16*sin(dry*PI)
		cup.rotation.x = PI*dry+under*sin(t*7.5)*0.29
		var grip := cup.to_global(Vector3(-0.095,0.07,0))
		doll.reach_to(i,grip,rinse*(1.0-smoothstep(0.82,1.0,dry)))
