extends SceneTree

## 真实点击导航和主题，只在显式指定的独立空白配置中运行。
var menu
var panel
var checks := 0
var errors := 0
var closed_count := 0


func _initialize() -> void:
	if not "--isolated-menu-check" in OS.get_cmdline_user_args() or FileAccess.file_exists("user://settings.cfg"):
		printerr("Use an empty test profile and -- --isolated-menu-check")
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


func _run() -> void:
	await _frames()
	root.get_node("UITuner").suppress = true
	menu = load("res://scenes/MainMenu/MainMenu.tscn").instantiate()
	root.add_child(menu)
	panel = menu._settings
	panel.closed.connect(func(): closed_count += 1)
	await _frames(12)
	var book := "--book" in OS.get_cmdline_user_args()
	if book:
		await _click(menu._book_button)
		_check(menu._book.visible and menu._book_button.text=="全屏封面","切换绘本")
		var cfg := ConfigFile.new()
		_check(cfg.load("user://settings.cfg")==OK and cfg.get_value("ui","book_mode",false),"记住绘本选项")
	_check(menu._home_button.is_visible_in_tree() and not menu._home_button.disabled,"离线仍能回家")
	await _click(menu._page_buttons[0])
	_check(menu._page==1 and menu._journey_library_button.is_visible_in_tree(),"进入旅程")
	await _click(menu._journey_library_button)
	_check(menu._journey_library.visible,"打开旅程档案")
	_check(menu._journey_library._book.visible==book,"档案沿用封面装帧")
	await _exercise_library()
	menu._journey_library.close_panel()
	await _frames()
	await _escape()
	_check(menu._page==0,"Esc 回到主目录")
	await _click(menu._page_buttons[1])
	_check(menu._page==2 and menu._studio_button.is_visible_in_tree() and menu._life_lab_button.visible,"工坊与实验室")
	await _click(menu._pages[2].get_node("BackButton"))
	_check(menu._page==0,"从工坊返回主目录")
	await _click(menu._settings_button)
	await _frames(8)
	_check(panel.visible and panel._settings_category=="general","设置默认进入体验")
	_check(panel._book.visible==book,"设置沿用封面装帧")
	if book:
		_check(panel._book.binding==null and panel._book.get_global_rect()==menu._book.get_global_rect(),"设置与主菜单沿用同一书本尺寸")
		_check(absf(panel._binding.get_global_rect().end.x-menu._book.get_global_rect().get_center().x)<1.0,"设置书脊保持居中")
		_check(panel._book.material.get_shader_parameter("palette")==1,"绘本默认使用春日薄雾")
		var saved := ConfigFile.new()
		for tone in ["morning","journal","mist"]:
			var option := panel.find_child("BookPalette_"+tone,true,false) as Button
			await _click(option)
			var palette_id: int = panel._book.PALETTES.find(tone)
			_check(option.button_pressed and panel._book.material.get_shader_parameter("palette")==palette_id,"即时预览 "+tone)
			_check(menu._book.material==panel._book.material and menu._journey_library._book.material==panel._book.material,"封面、档案和设置配色一致 "+tone)
			_check(saved.load("user://settings.cfg")==OK and saved.get_value("ui","book_palette")==tone,"记住绘本配色 "+tone)
	else:
		_check(not panel.find_child("BookPalette_mist",true,false),"全屏封面隐藏绘本配色")
	await _click(panel._subcategory_buttons.window_audio)
	var reduce := panel.find_child("ReduceMotion",true,false) as CheckBox
	await _click(reduce)
	var frozen_at: float = menu._petal_layer._time
	await _frames()
	_check(reduce.button_pressed and menu._petal_layer._time==frozen_at,"减少动效会静止封面")
	await _click(reduce)
	_check(not reduce.button_pressed and menu._petal_layer._time>frozen_at,"恢复封面光影")
	await _click(panel._subcategory_buttons.appearance)
	var themes := root.get_node("ThemeMgr")
	var keys: Array = themes.get_theme_keys()
	_check(keys.size()==14,"14 套预设")
	for key in keys:
		var b: Button = panel.find_child("Palette_"+str(key),true,false)
		_check(panel._scroll.get_global_rect().encloses(b.get_global_rect()),"色样完整显示 "+str(key))
		await _click(b)
		_check(themes.current_theme_name==key and panel.find_child("Palette_"+str(key),true,false).get_child(0).selected,"主题生效 "+str(key))
	for id in panel.SETTINGS_SUBCATEGORIES:
		await _click(panel._category_buttons[id])
		_check(panel._settings_category==id,"分类 "+id)
		if panel._settings_category != id:
			continue
		for item in panel.SETTINGS_SUBCATEGORIES[id]:
			await _click(panel._subcategory_buttons[item.id])
			_check(panel._settings_subcategory==item.id,"小节 "+item.id)
			_check(root.get_visible_rect().encloses(panel._panel.get_global_rect()),"目录不出界 "+item.id)
			if book:
				_check(not panel._scroll.get_h_scroll_bar().visible,"设置右页无需横向滚动 "+item.id)
			elif panel._scroll.get_h_scroll_bar().visible:
				print("HORIZONTAL_SCROLL ",item.id)
	# 翻页期间，后台生活可能刚好改变了角色数值。只读浏览不应产生草稿。
	if panel._settings_category != "advanced":
		_check(false, "高级设置不可用")
		quit(1)
		return
	var section = panel._advanced
	var stats: Dictionary = root.get_node("Global").get_role_stats(section._stat_role)
	var before: float = stats.mood
	stats.mood = 42.04 if before != 42.04 else 64.08
	await _click(panel._subcategory_buttons.state)
	_check(not section.has_unsaved_changes(), "后台生活变化不应触发未保存提示")
	_check(is_equal_approx(section._stat_controls.mood.value, snappedf(stats.mood, 0.1)), "属性页显示最新心情")
	section._stat_controls.mood.value = 39.0
	var stamina_before: float = stats.stamina
	stats.stamina = 28.6
	await _click(panel._subcategory_buttons.runtime)
	await _click(panel._subcategory_buttons.state)
	_check(section.has_unsaved_changes() and is_equal_approx(section._stat_controls.mood.value,39.0), "手动编辑的心情跨页保留")
	_check(is_equal_approx(section._stat_controls.stamina.value,28.6), "保留心情草稿时体力仍能更新")
	await _escape()
	_check(panel._developer_discard_dialog.visible, "真实草稿仍受关闭确认保护")
	panel._developer_discard_dialog.hide()
	stats.mood = before
	stats.stamina = stamina_before
	section._build_stat_controls_values(stats)
	await _click(panel._category_buttons.general)
	if panel._settings_category != "general":
		_check(false, "返回体验页")
		quit(1)
		return
	await _click(panel._subcategory_buttons.appearance)
	await _click(panel.find_child("Palette_haru",true,false))
	_check(not panel._developer_discard_dialog.visible, "切换主题没有待丢弃的草稿")
	await _click(panel.find_child("CloseSettings",true,false))
	await _frames(10)
	_check(not panel.visible and closed_count == 1,"关闭设置")
	await _click(menu._settings_button)
	await _frames(8)
	await _escape()
	_check(not panel.visible and closed_count == 2,"Esc 关设置")
	panel.show_panel()
	await _frames(2)
	panel.close_panel()
	await _frames(2)
	panel.show_panel()
	await _frames(12)
	_check(panel.visible and is_equal_approx(panel.modulate.a, 1.0) and closed_count == 2, "重新打开时取消旧的关闭动画")
	panel.close_panel()
	panel.close_panel()
	await _frames(12)
	_check(not panel.visible and closed_count == 3, "重复关闭只发送一次信号")
	if book:
		await _click(menu._book_button)
		_check(not menu._book.visible and menu._background.get_parent()==menu,"切回全屏并恢复天气层")
	menu.queue_free()
	await _frames()
	print("MORNING_MENU_CHECK checks=%d failures=%d"%[checks,errors])
	quit(int(errors>0))


func _exercise_library() -> void:
	var library = menu._journey_library
	var state := root.get_node("Global")
	var first: String = state.get_active_save_id()
	var created: Dictionary = state.reset_default_state("窗边的早餐")
	_check(created.ok and library._rows.get_child_count()==2,"新旅程出现")
	_check(library._rows.get_child(0).find_children("*","Label",true,false)[0].text=="窗边的早餐","当前旅程排在最前")
	library._request_rename(first,"旅程 1")
	library._rename_input.text = "隔着窗的信"
	library._rename_dialog.hide()
	library._confirm_rename()
	library._search_input.text = "窗的信"
	library._search_input.text_changed.emit("窗的信")
	_check(library._rows.get_child_count()==1 and library._status.text.begins_with("1 "),"改名后搜索与计数")
	library._request_archive(first)
	library._archive_dialog.hide()
	library._confirm_archive()
	_check(state.list_save_slots().size()==1 and state.list_save_slots(true).size()==2,"归档保留文件")
	library._show_archived.button_pressed = true
	_check(library._rows.get_child(0) is PanelContainer,"显示已归档")
	library._restore_slot(first)
	_check(state.list_save_slots().size()==2 and state.get_active_save_id()==created.save_id,"恢复不切换旅程")
	library._search_input.clear()
	library._show_archived.button_pressed = false
	await _frames()
