extends SceneTree

## 只使用独立测试手记。先连续旁观，再在每个工序介入，覆盖移桌与中途重载。
const Scene := preload("res://scenes/SharedHome/SharedHome.tscn")
const Home := preload("res://scenes/SharedHome/SharedHome.gd")
const Meal := preload("res://scenes/SharedHome/HomeBreakfast.gd")
const P := Meal.Phase
const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const Plan := preload("res://scenes/SharedHome/HomePlan.gd")
var path := "user://diagnostics/home_breakfast_%d_%d.json" % [OS.get_process_id(),Time.get_ticks_usec()]
var home: Home
var checks := 0
var errors := 0
var sounds := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(message)


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event)


func _open(save: String) -> void:
	home = Scene.instantiate()
	home.online_dialogue = false
	home.memory_path = save
	root.add_child(home)
	home.life._rng.seed = 824
	home.breakfast.cue.connect(func(kind: String): sounds[kind] = true)
	for i in 18:
		await process_frame


func _close() -> void:
	home.queue_free()
	for i in 6:
		await process_frame


func _until(target: int, seconds := 87.0) -> bool:
	var timeout := create_timer(seconds)
	while timeout.time_left>0:
		if home.breakfast.phase==target:
			return true
		await process_frame
	_check(false,"早餐等待超时 %d，当前 %d，位置 %s" % [target,home.breakfast.phase,home.plan.table_at()])
	return false


func _routes() -> bool:
	var map := home.life._nav_map
	for id in home.plan.stations:
		var goal: Vector3 = home.plan.stations[id][0]
		var route := NavigationServer3D.map_get_path(map,home.plan.stations.bed[0],goal,true)
		if route.is_empty() or route[-1].distance_to(goal)>0.125:
			printerr(id, " 不可达 ", goal)
			return false
	return true


func _favor_memory() -> void:
	var m := Memory.new()
	m.open(path)
	m.notice_taste("corner","你吃吧，我不喜欢。")
	_check(m.next_favor()=="","当天不抢着兑现")
	m.day = 2
	_check(m.next_favor()=="toast","对方没说喜欢时，留给最先说喜欢的人")
	_check(m.save(),"待送的小碟能存档")
	var after := Memory.new()
	after.open(path)
	_check(after.next_favor()=="toast" and after.leave_favor("toast"),"重新开游戏后还记得口味")
	_check(not after.leave_favor("toast") and after.save(),"同一天不重复送")
	m = Memory.new()
	m.open(path)
	_check(m.next_favor()=="" and m.favors[0][2]==2,"重载已送出的记录")
	m.notice_taste("broken","好")
	m.day = 3
	_check(m.next_favor()=="split","记得碎点心也要分")
	m.day = 8
	_check(m.next_favor()=="","过期不再重演")
	m._restore_favors([["unknown",1,2],["crisp",4,3],["split",9,0],null])
	_check(m.favors.is_empty(),"坏数据不生成新的礼物")
	for suffix in ["",".bak"]:
		if FileAccess.file_exists(path+suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))


func _run() -> void:
	_favor_memory()
	_check_audio()
	_check_older_versions()
	for layout in 3:
		await _open(":memory:")
		for j in layout:
			_press(KEY_M)
			for i in 6:
				await physics_frame
		_check(home.plan.layout==layout and home.memory.layout==layout,"换位置后记忆同步")
		_check(_routes(),"读入的站位都能从卧室到达")
		var center := home.plan.table_at()
		var blocked := NavigationServer3D.map_get_closest_point(home.life._nav_map,center)
		_check(blocked.distance_to(center)>0.52,"导航网格已排除新餐桌的占地")
		if layout!=0:
			var free := Plan.TABLE+Vector3(0.85 if layout==1 else -0.85,0,0)
			_check(NavigationServer3D.map_get_closest_point(home.life._nav_map,free).distance_to(free)<0.12,"移走餐桌后旧位置可通行")
		# 中央布局从前夜自然睡到早晨，另外两种从早餐快捷键进入。
		if layout!=0:
			home.memory.notice_taste("corner" if layout==1 else "sugar","我也喜欢这口！")
			_press(KEY_B)
		if not await _until(P.COOK,180.0):
			await _close()
			continue
		var meal := home.breakfast
		var seen := {}
		var witnessed := false
		var ate := false
		var washed := false
		var on_table := true
		var sent := false
		var before := false
		var timeout := create_timer(110.0)
		while timeout.time_left>0:
			await process_frame
			seen[meal.phase] = true
			if meal.phase==P.SIT and meal._saucer.visible and not meal._left_on_table:
				before = home.memory.favors[0][2]==0
			if meal.phase==P.EAT and meal._left_on_table:
				var target := home.plan.place_settings[meal._receiver].global_position
				var offset := meal._saucer.global_position-home.plan.table_at()
				sent = meal._saucer.visible and absf(offset.z)<0.37 and offset.x*(target.x-home.plan.table_at().x)>0 and home.memory.favors[0][2]==home.memory.day
			if meal.phase==P.EAT:
				var aligned := true
				for n in 2:
					aligned = aligned and home.life.visuals[n].global_position.distance_to(home.plan.chairs[n].global_position)<0.14
				ate = ate or (aligned and meal.seated==[true,true] and home.plan.crumbs[0].visible)
				witnessed = witnessed or meal.spotted
			if meal.phase==P.WASH:
				var cloth := home.plan.napkin.global_position-home.plan.table_at()
				on_table = on_table and absf(cloth.x)<0.64 and absf(cloth.z)<0.38 and absf(cloth.y-0.8)<0.02
				washed = washed or (home.plan.faucet.visible and home.plan.napkin.visible and home.life.action==["sink","wipe"])
			if not meal.active():
				break
		if layout!=0:
			_check(before and sent and not meal._saucer.visible,"小碟跟着餐桌走，送到对方手边再记录，吃完收回")
		_check(seen.size()==P.size(),"所有早餐工序")
		_check(ate and witnessed,"在椅子落座、看见早餐、吃掉吐司")
		_check(washed,"一人擦桌一人洗碗")
		_check(on_table,"抹布应在移动后的桌面范围内")
		_check(home.memory.breakfast_stage==3 and not home.plan.breakfast.visible and not home.plan.faucet.visible,"收好餐桌关水")
		_check(home.memory.entries.is_empty() and home.memory.bond==[0,0],"旁观不冒记")
		_check(home.life.failures==0,"布局 %d 无寻路失败" % layout)
		print("LAYOUT ",layout," seen=",witnessed," seated=",ate," washed=",washed," routes_failed=",home.life.failures)
		await _close()
	_check(sounds.size()==8,"八项音效回调")
	await _participate()
	await _next_mornings()
	for suffix in ["",".bak"]:
		if FileAccess.file_exists(path+suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("HOME_BREAKFAST_CHECK checks=",checks," failures=",errors)
	quit(int(errors>0))


func _participate() -> void:
	await _open(path)
	_press(KEY_M)
	for i in 6:
		await process_frame
	_press(KEY_B)
	_check(await _until(P.COOK),"进入早餐")
	_press(KEY_B)
	_press(KEY_E)
	_press(KEY_E)
	_check(home.memory.breakfast_help==1 and home.breakfast.joined,"打蛋，重复不叠加")
	_press(KEY_X)
	_check(not home.breakfast.joined and home.breakfast.active(),"玩家离开后继续")
	if not await _until(P.WAIT):
		await _close()
		return
	_press(KEY_B)
	_press(KEY_E)
	_check(home.plan.juice.visible and home.memory.breakfast_help==3,"帮忙摆饮料")
	await _close()
	await _open(path)
	_check(home.plan.layout==1 and home.plan.table_at().is_equal_approx(Plan.TABLE+Plan.OFFSETS[1]),"记住搬动后的餐桌")
	_check(home.memory.breakfast_stage==1 and home.memory.breakfast_help==3,"恢复已摆好的早餐")
	if not await _until(P.EAT):
		await _close()
		return
	_press(KEY_B)
	_press(KEY_TAB)
	await process_frame
	_check(home.player!=null and home._at_breakfast!=null and home.plan.place_settings[2].visible,"第一人称同桌")
	_press(KEY_P)
	var frozen := home.breakfast.time
	_press(KEY_E)
	await process_frame
	_check(home.memory.breakfast_help==3 and home.breakfast.time==frozen,"暂停不消耗时间或响应动作")
	_press(KEY_P)
	_press(KEY_E)
	_check(home.memory.breakfast_help==7,"玩家吃吐司")
	_press(KEY_X)
	_check(not home.breakfast.joined and home._at_breakfast==null and home.player.input_enabled,"中途退出恢复走动")
	_press(KEY_TAB)
	await _until(P.CLEAR)
	_press(KEY_B)
	_press(KEY_E)
	_check(home.memory.breakfast_help==15 and home.memory.breakfast_stage==2,"帮忙收桌")
	await _close()
	await _open(path)
	_check(home.memory.breakfast_stage==2 and home.breakfast.phase==P.CLEAR,"读档接着收拾，不能再吃一顿")
	if not await _until(P.WASH):
		await _close()
		return
	_press(KEY_M)
	_check(home.plan.layout==1 and home._layout_due==2,"吃饭期间不挪走餐桌")
	_press(KEY_B)
	_press(KEY_E)
	_check(home.memory.breakfast_help==31,"帮忙擦干")
	await _until(P.OFF)
	for i in 15:
		await process_frame
	_check(home.plan.layout==2 and _routes(),"收拾后自动搬桌并重建路线")
	_check(home.memory.counts[5]==1 and home.memory.bond==[1,1] and home.memory.entries.size()==1,"合作只记一次")
	_check(home.dialogue.requests==0,"未调用外部服务")
	await _close()
	await _open(path)
	_check(not home.breakfast.active() and home.memory.counts[5]==1 and home.plan.layout==2,"完餐读档不重播")
	await _close()


func _next_mornings() -> void:
	await _open(path)
	var day := home.memory.day
	_check(not home.memory.has_plate() and not home.plan.covered.visible,"已同桌吃过，不能再领")
	home.memory.stories.complete("nightlight",day,22.8)
	home.memory.hour = 23.1
	home.sun.hour = home.memory.hour
	_press(KEY_B)
	_check(await _until(P.COOK) and home.breakfast.cook==1 and home.life.action[1]=="cook","昨日由小玲做饭留灯，今天换小奈")
	_check(home.life.bedtime(0) and not home.life.bedtime(1),"两人交换起床时间")
	await _until(P.WAIT)
	await _close()
	await _open(path)
	_check(home.memory.day==day+1 and home.memory.cook==1 and home.breakfast.cook==1,"读档不重新分工")
	await _until(P.EAT)
	_check(home.breakfast._episode=="turn" and home.plan.place_settings[2].visible,"轮班对白与第三份早餐")
	_check(home.life.visuals[1].global_position.distance_to(home.plan.chairs[0].global_position)<0.15,"端盘的人坐近侧")
	await _until(P.OFF)
	_check(home.memory.has_plate() and home.plan.covered.visible and home.life.failures==0,"无人参加，留下盖好的早餐")
	await _close()
	await _open(path)
	_check(home.memory.has_plate() and home.plan.covered.is_visible_in_tree(),"重开仍有留饭")
	_press(KEY_M)
	for i in 8:
		await process_frame
	_check(home.plan.covered.global_position.is_equal_approx(home.plan.table_at()+Vector3(0,0.8,0.225)),"餐桌搬动后便签仍在")
	_press(KEY_P)
	_press(KEY_Y)
	_check(home.memory.has_plate(),"暂停不会误领")
	_press(KEY_P)
	_press(KEY_Y)
	_press(KEY_Y)
	await process_frame
	_check(not home.plan.covered.visible and not home.memory.has_plate(),"领走后不再显示")
	_check(home.hud._note.visible,"领走后能看到手写纸条")
	_check(home.memory.stories.history.filter(func(row): return row[2]=="found").size()==1 and home.memory.counts[5]==1,"不能二次领取或冒记同桌")
	await _close()
	await _open(path)
	_check(not home.memory.has_plate() and not home.plan.covered.visible,"重开不会再次发放")
	_press(KEY_B)
	await _until(P.EAT)
	_check(home.breakfast.cook==0 and home.breakfast._episode=="thanks","昨天拿了吐司，今天记得空盘子")
	await _until(P.OFF)
	var stories := home.memory.stories
	stories.complete("crease",home.memory.day,19.8)
	home.memory.hour = 21.0
	home.sun.hour = home.memory.hour
	_check(stories.unsettled() and stories.choose(home.memory.day,21,[],0,home.life._rng)=="","有点别扭时先独处")
	_press(KEY_B)
	await _until(P.WAIT)
	_check(home.plan.jam_jar.is_visible_in_tree() and home.plan.strawberry.is_visible_in_tree(),"果酱和大草莓已摆好")
	await _close()
	await _open(path)
	await _until(P.EAT)
	_check(home.memory.stories.unsettled() and home.breakfast._episode=="jam","和好前重开保留心情")
	_check(home.plan.jam_jar.is_visible_in_tree() and not home.plan.keepsakes.markers.visible,"没有提前拿到书签")
	await _until(P.OFF)
	_check(not home.memory.stories.unsettled() and home.plan.keepsakes.markers.visible and home.life.failures==0,"聊完才和好，书签出现在书桌")
	await _close()


func _check_audio() -> void:
	var audio := preload("res://scenes/SharedHome/HomeSounds.gd").new()
	var clip := AudioStreamWAV.new()
	clip.mix_rate = 16000
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.data = PackedByteArray([0,0,1,0,0,0,2,0])
	var folder := path+"_sounds/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	_check(clip.save_to_wav(folder+"pan.wav")==OK,"建立临时音效")
	var read := audio.breakfast_clip("pan",folder) as AudioStreamWAV
	_check(read!=null and read.mix_rate==16000 and read.data.size()==clip.data.size(),"用户音效优先于合成音效")
	_check(audio.breakfast_clip("chair",folder)!=null,"缺少单条替换时仍有声音")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(folder+"pan.wav"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
	audio.free()


func _check_older_versions() -> void:
	var legacy := {"version":2,"day":3,"minute":752,"flavour":1,"page":2,"bond":[1,2],
		"counts":[1,2,0,0,0],"last_day":[2,3,0,0,0],"entries":[[3,740,1,2]],"local_only":true,
		"stories":{"history":[[2,620,"boat"]],"seen":{"boat":2},"care":[1,1]}}
	var old := path+".v2"
	var f := FileAccess.open(old,FileAccess.WRITE)
	f.store_string(JSON.stringify(legacy))
	f.close()
	var memory := preload("res://scenes/SharedHome/HomeMemory.gd").new()
	memory.open(old)
	_check(memory.stories.seen.has("boat") and memory.counts==[1,2,0,0,0,0] and memory.page==2 and memory.bond==[1,2] and memory.local_only,"第 2 版手记迁移保留故事、偏好与原有默契")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(old))
	legacy.merge({"version":3,"breakfast_stage":1,"breakfast_day":3,"breakfast_help":1,"layout":2},true)
	legacy.counts.append(0)
	legacy.last_day.append(0)
	old = path+".v3"
	f = FileAccess.open(old,FileAccess.WRITE)
	f.store_string(JSON.stringify(legacy))
	f.close()
	memory = preload("res://scenes/SharedHome/HomeMemory.gd").new()
	memory.open(old)
	_check(memory.morning_cook()==0 and memory.layout==2 and memory.breakfast_help==1 and memory.breakfast_stage==1,"第 3 版早餐和布局可直接续接")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(old))
