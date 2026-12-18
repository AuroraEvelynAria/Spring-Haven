extends SceneTree

## 在独立的 APPDATA 下运行。缺少显式测试开关时不写玩家的设置或手记。
const INTRO := "res://scenes/MainMenu/Opening.tscn"
var failures := 0
var checks := 0


func _initialize() -> void:
	if not "--isolated-opening-check" in OS.get_cmdline_user_args() or FileAccess.file_exists("user://settings.cfg"):
		printerr("Use an empty test profile and -- --isolated-opening-check")
		quit(2)
		return
	_run.call_deferred()


func _check(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		push_error(title)
		failures += 1


func _frames(n := 4) -> void:
	for i in n:
		await process_frame


func _click(id: String) -> void:
	var button := current_scene.find_child(id,true,false) as Button
	if not is_instance_valid(button) or not button.is_visible_in_tree():
		_check(false,"找不到按钮 "+id)
		return
	_check(root.get_visible_rect().encloses(button.get_global_rect()),"按钮在窗口内 "+id)
	for pressed in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = button.get_global_rect().get_center()
		root.push_input(click,true)
		await process_frame
	await _frames()


func _run() -> void:
	await _frames()
	root.get_node("UITuner").suppress = true
	var prefs := root.get_node("Settings")
	_check(not prefs.settings.welcome.completed,"新档应显示引导")
	change_scene_to_file(INTRO)
	await scene_changed
	await _frames()
	var intro = current_scene
	_check(intro.art.emblem,"初始图标")
	intro._elapsed = 2.0
	await _frames()
	_check(intro.art.page==0 and not intro.art.emblem,"自动进入第一页")
	if "--book" in OS.get_cmdline_user_args():
		await _click("Edition")
		_check(prefs.settings.ui.book_mode and intro.sheet.global_position.x>intro.size.x*0.5,"初见时切换绘本")
		_check(intro.art.material!=null and intro.art.material.get_shader_parameter("palette")==1,"初见绘本默认使用春日薄雾")
	await _click("Next")
	_check(intro.art.page==1,"翻页")
	await _click("Previous")
	_check(intro.art.page==0,"回看")
	for i in 3:
		intro._elapsed = 5
		await _frames()
	_check(intro.stage==intro.Stage.SOUND,"完整播放后进入引导")
	await _click("Read")
	await _click("Skip")
	_check(intro.stage==intro.Stage.SOUND,"跳过故事仍进入设置")
	var mode := intro.find_child("DisplayMode",true,false) as OptionButton
	mode.item_selected.emit(0)
	_check(intro._display.fullscreen and not prefs.settings.display.fullscreen,"全屏只修改草稿")
	mode.item_selected.emit(1)
	intro.find_child("MasterLevel",true,false).value = 34
	intro.find_child("MusicLevel",true,false).value = 0
	await _click("Listen")
	_check(intro._preview.stream!=null,"本地试听")
	await _click("ShortIntro")
	await _click("Continue")
	_check(intro._welcome.local_lines,"新旅程默认本地")
	await _click("Provider")
	_check(not intro._welcome.local_lines,"可选模型")
	await _click("Back")
	_check(intro.find_child("MasterLevel",true,false).value==34,"往返保留草稿")
	await _click("Continue")
	await _click("Local")
	await _click("GoHome")
	await _frames(12)
	_check(current_scene.name=="SharedHome","引导后直接进屋")
	if current_scene.name!="SharedHome":
		quit(1)
		return
	_check(current_scene.memory.local_only and not current_scene.dialogue.enabled,"本地不请求小家台词")
	var saved := ConfigFile.new()
	_check(saved.load("user://settings.cfg")==OK,"设置写入")
	_check(saved.get_value("welcome","completed",false) and not saved.get_value("welcome","short_intro",true),"记住引导完成与开屏开关")
	_check(is_equal_approx(saved.get_value("audio","master",1.0),0.34) and saved.get_value("audio","music",1.0)==0.0,"保存音量")
	current_scene.leave()
	await scene_changed
	await _frames()
	_check(current_scene.name=="MainMenu","退出不重复播放")
	await _click("WelcomeButton")
	_check(current_scene.name=="Opening" and current_scene._replay,"菜单可重看")
	await _click("Skip")
	await _click("Cancel")
	_check(current_scene.name=="MainMenu","取消回到菜单")
	change_scene_to_file(INTRO)
	await _frames(12)
	_check(current_scene.name=="MainMenu","关闭短片直接进菜单")
	prefs.settings.welcome.short_intro = true
	change_scene_to_file(INTRO)
	await scene_changed
	await _frames()
	_check(current_scene.art.emblem,"再次启动短开屏")
	await _click("Skip")
	_check(current_scene.name=="MainMenu","跳过短开屏，无需再次设置")
	print("OPENING_CHECK checks=",checks," failures=",failures)
	quit(1 if failures else 0)
