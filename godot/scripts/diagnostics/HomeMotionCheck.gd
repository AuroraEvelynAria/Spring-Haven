extends "res://scripts/diagnostics/HomeBreakfastCheck.gd"

## 默认使用布偶。可附加 -- --home-rigs=绝对目录，用同一标准检查本机人形。
const Human := preload("res://scenes/SharedHome/HomeRig.gd")


func _run() -> void:
	await _open(":memory:")
	var life := home.life
	for doll in life.visuals:
		_check((doll.human!=null)==(Human.directory()!=""),"模型选择与启动参数相符")
	# 第六天曾出现的相向抢道。还原两位住户在卧室和水槽的实际出发点。
	life.agents[0].position = Vector3(2.152,0.001,-3.232)
	life.agents[1].position = Vector3(4.938,0.001,2.33)
	life._begin("meal","moon")
	_check(life.action==["meal_l","meal_r"],"选择较短的两条路，不从对方和餐桌中间硬挤")
	var closest := INF
	for frame in 360:
		await process_frame
		closest = minf(closest,life.agents[0].position.distance_to(life.agents[1].position))
		if life._shared>=0:
			break
	_check(life._shared>=0 and closest>0.48 and life.failures==0,"两人绕桌到位且不重叠")
	life._finish()
	_press(KEY_B)
	await _measure(0)
	home.memory.stories.complete("nightlight",home.memory.day,22.8)
	home.memory.hour = 23.1
	home.sun.hour = 23.1
	_press(KEY_M)
	for n in 380:
		await process_frame
		if home.plan.layout==1:
			break
	_check(home.plan.layout==1,"餐桌已换到新位置")
	_press(KEY_B)
	await _measure(1)
	_check(life.failures==0 and home.dialogue.requests==0,"两次早餐均无寻路异常且未联网")
	await _close()
	print("HOME_MOTION_CHECK checks=",checks," failures=",errors)
	quit(int(errors>0))


func _hand(doll: Node3D, i: int) -> Vector3:
	var human: Human = doll.human
	if not human:
		return doll.palm(i)
	return human.rig.to_global(human._at(Human.SIDES[i]+"中指１"))


func _measure(who: int) -> void:
	if not await _until(P.COOK):
		return
	var meal := home.breakfast
	_check(meal.cook==who,"早餐轮值")
	var tray_gap := 0.0
	var bite_gap := 0.0
	var cloth_gap := 0.0
	var hip_gap := 0.0
	var samples := [0,0,0,0]
	var eating := [false,false]
	var finite := true
	for frame in 3300:
		await process_frame
		# 读取动画更新后的落点，避免把下一轮物理位移误当成托盘脱手。
		await physics_frame
		if not meal.active():
			break
		for i in 2:
			var doll := home.life.visuals[i]
			if not doll.global_transform.is_finite():
				finite = false
			if meal.phase in [P.CARRY,P.SINK] and i==who and meal.time>0.32:
				for j in 2:
					var palm := _hand(doll,j)
					var grip := meal._tray.to_global(Vector3(0.157*(2*j-1),-0.055,-0.131))
					tray_gap = maxf(tray_gap,palm.distance_to(grip))
					samples[0] += 1
			if meal.phase==P.EAT:
				var chair := home.plan.chairs[meal._seat(i)].global_position
				var hip := doll.to_global(Vector3.UP*0.495)
				if doll.human:
					var r: Human = doll.human
					hip = r.rig.to_global((r._at("左足")+r._at("右足"))*0.5)-Vector3.UP*0.11
				hip_gap = maxf(hip_gap,hip.distance_to(chair+Vector3.UP*0.481))
				samples[1] += 1
				if doll._bite.visible:
					eating[i] = true
					bite_gap = maxf(bite_gap,_hand(doll,i).distance_to(doll._bite.global_position))
					samples[2] += 1
			if meal.phase==P.WASH and i!=who and meal.time>0.65 and meal.time<5.4:
				cloth_gap = maxf(cloth_gap,_hand(doll,0).distance_to(home.plan.napkin.global_position))
				samples[3] += 1
	print("MOTION cook=",who," tray=",tray_gap," hip=",hip_gap," toast=",bite_gap," cloth=",cloth_gap," samples=",samples)
	_check(not meal.active() and finite and samples.min()>0,"观察到端盘、落座、吃饭、擦桌四个工序")
	_check(tray_gap<0.06,"两只手托住托盘")
	_check(hip_gap<0.09,"按身高和实际座位落座")
	_check(eating==[true,true] and bite_gap<0.065,"两人的吐司始终在各自手边")
	_check(cloth_gap<0.125,"抹布没有离开手边")
