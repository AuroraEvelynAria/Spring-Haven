extends SceneTree

## --headless --fixed-fps 30. 先完整旁观，再测试干预，不接入真实旅程或聊天服务。
const HOME := preload("res://scenes/SharedHome/SharedHome.tscn")
const Home := preload("res://scenes/SharedHome/SharedHome.gd")
const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const Stories := preload("res://scenes/SharedHome/HomeStories.gd")
var _checks := 0
var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	_checks += 1
	if not ok:
		_errors += 1
		push_error(detail)


func _open() -> Home:
	var home: Home = HOME.instantiate()
	home.online_dialogue = false
	home.memory_path = ":memory:"
	root.add_child(home)
	home.life._rng.seed = 824
	return home


func _run() -> void:
	_files()
	var home := _open()
	var life := home.life
	var memory := home.memory
	var stories := memory.stories
	var slept := false
	var lamp := false
	var toast := false
	var softened := false
	var wake := false
	var zoom := false
	var full_size := maxf(11.8,18.1/root.get_visible_rect().size.aspect())
	for i in 30000:
		await process_frame
		if home.night_skip() and home.sun.hour<6:
			slept = home.plan.covers[0].visible and home.plan.covers[1].visible
		if life.sleeping==[true,false] and home.plan.leave_light and home.sun.energy[1]>0.25:
			lamp = true
		if life.sleeping==[false,true] and memory.hour<8:
			wake = true
			if home.plan.breakfast.visible:
				toast = true
		if life.soft_music and life._spinning:
			softened = true
		if life._shared>3.0 and home.overview.size<full_size*0.55:
			zoom = true
		if memory.day>=5:
			break
	_check(memory.day>=5 and life.meetings_finished>=13,"无人操作时跨日生活")
	_check(lamp and slept and wake and toast,"错峰睡眠、留灯、夜间加速与早餐")
	_check(softened,"调低唱片音量")
	_check(zoom,"自动跟拍")
	_check(stories.seen.has("volume") and stories.seen.has("sign") and stories.seen.sign>stories.seen.volume,"音乐纸条跨天")
	_check(home.plan.keepsakes.note.visible and stories.seen.has("encore"),"纸条保留并触发点歌")
	_check(stories.seen.get("apron",0)==3 and stories.seen.get("turn",0)==3,"昨天受过照顾，小奈在第三天接手做饭")
	_check(not memory.has_plate() and not home.plan.covered.visible,"第二天不再提供昨晚的留饭")
	_check(stories.seen.size()>=16 and stories.closeness()>=8,"双向关心与不重复的日常")
	_check(memory.entries.is_empty() and memory.bond==[0,0],"旁观不冒记为玩家经历")
	_check(life.rooms_visited==[15,15] and life.failures==0,"四个房间之间行走")
	_check(home.dialogue.requests==0,"未启动外部对话")
	# 走到餐桌的用时会影响当天赶上的故事。首次折书角最迟第四晚，必须在紧接的早餐和好。
	var crease_day: int = stories.seen.get("crease",0)
	if crease_day==4:
		_check(stories.unsettled() and not home.plan.keepsakes.markers.visible,"和好前不能提前出现书签")
		for frame in 3600:
			if stories.seen.has("jam") or memory.day>5:
				break
			await process_frame
	_check(crease_day in [3,4] and stories.seen.get("secret",0)==crease_day+1 and stories.seen.get("jam",0)==crease_day+1,"书角的小别扭隔夜才和好")
	_check(home.plan.keepsakes.markers.visible and not stories.unsettled(),"和好后留下书签")
	print("AUTONOMY days=",memory.day," meetings=",life.meetings_finished," stories=",stories.seen.size()," routes_failed=",life.failures)
	home.notebook(2)
	var hour := memory.hour
	for i in 5:
		await process_frame
	_check(home.hud.journal.visible and home.hud.journal.tab==2 and life.paused and memory.hour==hour,"故事簿暂停时间")
	_check(home.hud.journal._story_rows.size()==stories.history.size(),"逐条回看")
	if stories.history.size()>1:
		home.hud.journal._read_story(1)
	home.notebook(-1)
	home.watch(-1)
	_check(not life.paused and not home.auto_watch,"全屋视角退出跟拍")
	home.toggle_watch()
	_check(home.auto_watch,"恢复跟拍")
	home.queue_free()
	await process_frame
	home = _open()
	for i in 800:
		await process_frame
		if home.life._shared>1:
			break
	_check(home.life.episode=="half" and home.life._shared>=1,"开场茶会")
	home.set_dialogue(false)
	_check(home.life.lines.size()==4,"离线切换不中断故事")
	home.start_activity("read")
	_check(home.together.active() and home.life.episode.is_empty() and home.memory.stories.history.is_empty(),"未完成故事不入册")
	home.queue_free()
	await process_frame
	print("HOME_STORIES_CHECK checks=%d failures=%d" % [_checks,_errors])
	quit(int(_errors>0))


func _files() -> void:
	var path := "user://diagnostics/home_stories_%d_%d.json" % [OS.get_process_id(),Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var legacy := {"version":1,"day":5,"minute":1110,"flavour":1,"page":3,
		"counts":[1,3,0,0,0],"last_day":[3,5,0,0,0],"bond":[1,2],"entries":[[5,1100,1,3]],"local_only":true}
	var f := FileAccess.open(path,FileAccess.WRITE)
	f.store_string(JSON.stringify(legacy))
	f.close()
	var memory := Memory.new()
	memory.open(path)
	_check(memory.day==5 and memory.page==3 and memory.local_only and memory.stories.history.is_empty(),"兼容旧手记")
	for id in ["half","volume","alarm","boat"]:
		memory.stories.complete(id,5,18.5)
	_check(memory.save(),"写入新手记")
	var copy := Memory.new()
	copy.open(path)
	var stories := copy.stories
	_check(copy.bond==[1,2] and copy.flavour==1 and stories.care==memory.stories.care and stories.history.size()==4,"两套关系分别保留")
	var rng := RandomNumberGenerator.new()
	rng.seed = 123
	_check(stories.choose(5,20,[],0,rng)=="","当天不提前触发次日纸条")
	_check(stories.choose(6,8,[],0,rng)=="sign","读档后履行约定")
	stories.complete("sign",6,8.5)
	_check(stories.choose(6,9,[],0,rng)=="dawn","晨光约定保留")
	for i in 43:
		stories.complete("steam",7+i,12)
	_check(stories.history.size()==Stories.LIMIT and stories.seen.has("boat"),"历史限长，纪念物保留")
	var invalid := stories.snapshot().duplicate(true)
	invalid.history[0][2] = "no_such_event"
	_check(not Stories.new().restore(invalid,52,copy._integer),"拒绝非法故事")
	for suffix in ["",".bak"]:
		if FileAccess.file_exists(path+suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
