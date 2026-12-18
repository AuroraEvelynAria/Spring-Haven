extends SceneTree

const Clock := preload("res://scripts/ui/CoverClock.gd")
var checks := 0
var errors := 0
var menu
var date := {"year":2026,"month":12,"day":18,"hour":7}


func _initialize() -> void:
	if not "--isolated-cover-check" in OS.get_cmdline_user_args() or FileAccess.file_exists("user://settings.cfg"):
		printerr("Use an empty test profile and -- --isolated-cover-check")
		quit(2)
		return
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(label)


func _frames(n := 5) -> void:
	for i in n:
		await process_frame


func _click(b: Control) -> void:
	if not is_instance_valid(b) or not b.is_visible_in_tree():
		_check(false,"入口不可用")
		return
	var at := b.get_global_rect().get_center()
	# 在同一帧送入完整点击，避免系统光标在两次模拟事件之间移出按钮。
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion,true)
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.pressed = down
		click.position = at
		click.global_position = at
		root.push_input(click,true)
	await _frames(7)


func _escape() -> void:
	for down in [true,false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.pressed = down
		root.push_input(key)
	await _frames(9)


func _start() -> void:
	menu = load("res://scenes/MainMenu/MainMenu.tscn").instantiate()
	menu.local_clock = func(_utc): return date
	root.add_child(menu)
	await _frames(10)


func _run() -> void:
	await _frames()
	root.get_node("UITuner").suppress = true
	var prefs := root.get_node("Settings")
	prefs.settings.ui.cover_weather = "clear"
	var original_theme: String = prefs.settings.ui.theme
	for hour in 24:
		var expected := 3
		if hour>=5 and hour<12:
			expected = 0
		elif hour>=12 and hour<17:
			expected = 1
		elif hour>=17 and hour<20:
			expected = 2
		_check(Clock.period_at(hour)==expected,"时段边界 "+str(hour))
	for i in 4:
		date.hour = [5,12,17,20][i]
		await _start()
		_check(menu._sky==Vector2i(i,0),"启动时段 "+Clock.NAMES[i])
		_check(menu._background.texture.resource_path.ends_with(Clock.ART[i]+".png"),"封面插画 "+Clock.NAMES[i])
		_check(menu._settings._cover.texture==menu._background.texture,"设置背景跟随")
		if i!=3:
			menu.queue_free()
			await _frames(2)
	date.hour = 5
	menu._process(6)
	_check(menu._sky==Vector2i(0,0),"跨清晨边界")
	await _click(menu._clock_button)
	var picker = menu._picker
	_check(picker.visible and root.get_visible_rect().encloses(picker._panel.get_global_rect()),"时光菜单打开")
	for i in 4:
		await _click(picker._periods[i])
		_check(menu._sky.x==i,"切换到"+Clock.NAMES[i])
	await _click(picker._weather[2])
	_check(menu._sky==Vector2i(3,1),"深夜下雨")
	_check(menu._background.texture.resource_path.ends_with("/night.png") and menu._background.material.get_shader_parameter("rain"),"雨夜灯光")
	var saved := ConfigFile.new()
	_check(saved.load("user://settings.cfg")==OK and saved.get_value("ui","cover_weather")=="rain","记住雨天")
	_check(prefs.settings.ui.theme==original_theme,"配色主题独立")
	await _escape()
	_check(not picker.visible and menu._page==0,"关闭预览面板")
	menu.queue_free()
	await _frames(2)
	await _start()
	_check(menu._sky==Vector2i(0,1),"重开回到本地时间，保留雨天")
	await _click(menu._clock_button)
	await _click(menu._picker._weather[0])
	var today: int = menu._sky.y
	date.hour = 23
	menu._process(6)
	_check(menu._sky==Vector2i(3,today),"同一天晴雨不变")
	for day in range(19,32):
		date.day = day
		if int(Clock.rains_today(date,"daily"))!=today:
			break
	date.hour = 0
	menu._process(6)
	_check(menu._sky==Vector2i(3,1-today),"午夜后刷新每日天气")
	await _click(menu._picker._periods[2])
	await _click(menu._picker._periods[4])
	_check(menu._sky.x==3,"恢复本机时间")
	await _click(menu._picker._weather[1])
	_check(menu._sky.y==0,"手动放晴")
	await _frames(28)
	_check(not is_instance_valid(menu._veil),"快速切换不残留画面")
	menu.queue_free()
	await _frames()
	print("COVER_CLOCK_CHECK checks=%d failures=%d"%[checks,errors])
	quit(int(errors>0))
