extends Node

## 晨光绘本主菜单评审取证，涵盖首屏和打开旧窗景后的布局
## + 四张实机截图(明昼 idle、悬停继续、设置面板、夜话 idle),
## 全部 print 结构化行 MENU_REVIEW assert/shot=...,仍落 user://menu_review。
## 注意:--script 入口脚本先于 autoload 全局标识符注册编译——ThemeMgr
## 必须走 /root 动态访问,且全文不许出现引用 ThemeMgr 的自定义类类型
## 标注(会连带编译其脚本),自定义类型一律用 has_method/get 鸭子判。

const OUT_DIR := "user://menu_review"
const VERSION_TEXT := "v0.6.0  ·  双团子生活实验室"
const CHARACTER_NAMES := ["小玲", "小奈", "汐汐"]
const NAI_TAG_COLOR := Color(0.78, 0.86, 1.0)
const XIXI_TAG_COLOR := Color(0.494, 0.784, 0.910)

var _failures: Array[String] = []


func _ready() -> void:
	_run.call_deferred()


func _theme_mgr() -> Node:
	return get_tree().root.get_node_or_null("ThemeMgr")


func _run() -> void:
	# UI 调谐器取证纪律:禁用覆盖应用与 F12(鸭子式,--script 入口不可引用 autoload 标识符)
	var _tuner := get_tree().root.get_node_or_null("UITuner")
	if _tuner:
		_tuner.set("suppress", true)
	if DisplayServer.get_name() == "headless":
		printerr("MENU_REVIEW headless unsupported")
		get_tree().quit(2)
		return
	var theme_mgr := _theme_mgr()
	if theme_mgr == null:
		printerr("MENU_REVIEW ThemeMgr autoload missing")
		get_tree().quit(2)
		return
	var dir := DirAccess.open("user://")
	dir.make_dir_recursive(OUT_DIR)
	# 评审口径钉死两套官方主题:明昼(haru,晨光)与夜话(haru_night,夜色)。
	theme_mgr.call("apply_theme", "haru")
	var main_menu: Node = load("res://scenes/MainMenu/MainMenu.tscn").instantiate()
	get_tree().root.add_child(main_menu)
	# 等入场动画完全落定
	await get_tree().create_timer(3.0).timeout
	await _shot("01-haru-idle")
	var art := main_menu.find_child("MorningIllustration",true,false) as TextureRect
	_expect(art!=null and art.texture!=null and art.is_visible_in_tree(),"Cover.art","绘本封面")
	_expect(main_menu.get("_window_viewport")==null,"Cover.lazy","展开前不加载 3D 窗景")
	main_menu.call("_toggle_window")
	await get_tree().create_timer(0.5).timeout
	_assert_structure(main_menu)
	main_menu.call("_toggle_window")
	_expect(not main_menu.get("_window_card").visible,"Cover.close","收起旧窗景")
	# 悬停观感取证:动效减法后悬停零几何,直接挂与真实悬停同款的 hover
	# stylebox(主档 TIER_MAIN=0)拍一张,再由换肤函数还原。
	var start_button: Button = main_menu.get("_start_button")
	start_button.add_theme_stylebox_override("normal", main_menu.call("_menu_style", 1, true))
	await get_tree().create_timer(0.3).timeout
	await _shot("02-haru-hover-continue")
	main_menu.call("_refresh_button_skin", start_button, 1)
	await get_tree().create_timer(0.3).timeout
	# 设置面板打开态(外测者第二个高频界面)
	var settings: Control = main_menu.get("_settings")
	settings.call("show_panel", "ai")
	await get_tree().create_timer(1.0).timeout
	await _shot("03-settings-open")
	settings.call("close_panel")
	await get_tree().create_timer(0.4).timeout
	# 夜话:切深色主题(灯光联动切夜色)再拍
	theme_mgr.call("apply_theme", "haru_night")
	await get_tree().create_timer(1.2).timeout
	await _shot("04-harunight-idle")
	print("MENU_REVIEW done failures=%d" % _failures.size())
	get_tree().quit(1 if _failures.size() > 0 else 0)


func _assert_structure(main_menu: Node) -> void:
	var data: Dictionary = _theme_mgr().call("get_current_theme_data")
	# 布局骨架:窗卡 + 三签 + 窗内 3D 静景
	var card: Control = main_menu.find_child("HomeWindowCard", true, false)
	_expect(card != null, "HomeWindowCard", "窗卡存在")
	var tags_row: Control = main_menu.find_child("HomeTags", true, false)
	_expect(tags_row != null, "HomeTags", "在家签行存在")
	if tags_row:
		var tags := tags_row.get_children()
		_expect(tags.size() == 3, "HomeTags.count", "三枚在家签")
		var expected_dots := [Color(str(data.primary)), NAI_TAG_COLOR, XIXI_TAG_COLOR]
		for index in mini(tags.size(), 3):
			var tag := tags[index] as Control
			var labels := tag.find_children("*", "Label", true, false)
			_expect(
				not labels.is_empty() and str((labels[0] as Label).text) == CHARACTER_NAMES[index],
				"HomeTag.name.%d" % index,
				"签 %d 文案=%s" % [index, CHARACTER_NAMES[index]],
			)
			var dot := tag.find_child("HomeTagDot", true, false)
			_expect(dot is Panel, "HomeTag.dot.%d" % index, "签 %d 圆点" % index)
			if dot is Panel:
				var style := (dot as Panel).get_theme_stylebox("panel") as StyleBoxFlat
				var expected: Color = expected_dots[index]
				var dot_ok := (
					is_equal_approx(style.bg_color.r, expected.r)
					and is_equal_approx(style.bg_color.g, expected.g)
					and is_equal_approx(style.bg_color.b, expected.b)
				)
				_expect(dot_ok, "HomeTag.dotcolor.%d" % index, "签 %d 角色色圆点" % index)
	var viewport: SubViewport = main_menu.get("_window_viewport")
	_expect(is_instance_valid(viewport), "WindowViewport", "窗内 SubViewport 已创建(非 headless 不应降级)")
	if is_instance_valid(viewport):
		_expect(viewport.find_child("GrayboxRoom", true, false) != null, "WindowViewport.room", "GrayboxRoom 已实例化")
		_expect(viewport.find_child("WindowCamera", true, false) != null, "WindowViewport.camera", "窗内相机存在")
		_expect(viewport.find_child("LivingWarmLight", true, false) != null, "WindowViewport.living_light", "客厅暖灯存在")
		_expect(viewport.find_child("DiningWarmLight", true, false) != null, "WindowViewport.dining_light", "餐桌暖灯存在")
		# 渲染取证:视口画面有内容且有明暗层次(非黑块/非空帧),
		# 64 格采样按 32 级量化后 ≥12 种颜色才算真的渲染出了 3D 静景。
		var frame := viewport.get_texture().get_image()
		var distinct := {}
		for sample_y in 8:
			for sample_x in 8:
				var px := frame.get_pixel(
					int(frame.get_width() * (float(sample_x) + 0.5) / 8.0),
					int(frame.get_height() * (float(sample_y) + 0.5) / 8.0),
				)
				distinct["%d_%d_%d" % [
					int(px.r * 32.0), int(px.g * 32.0), int(px.b * 32.0),
				]] = true
		_expect(distinct.size() >= 12, "WindowViewport.rendered", "窗内画面有层次(64 格采样 ≥12 色)")
	# 标题 / 副标题
	var title: Label = main_menu.get("_title")
	_expect(title != null and title.text == "春日庭院", "Title.text", "标题文案")
	var subtitle: Label = main_menu.get("_subtitle")
	_expect(subtitle != null and subtitle.text == "絮语 · 陪伴 · 三个人的家", "Subtitle.text", "副标题文案")
	# 分组题
	var journey_header: Label = main_menu.find_child("JourneyGroupLabel", true, false)
	_expect(journey_header != null and journey_header.text == "旅 程", "GroupLabel.journey", "旅程分组题")
	var world_header: Label = main_menu.find_child("WorldGroupLabel", true, false)
	_expect(world_header != null and world_header.text == "她 们 的 世 界", "GroupLabel.world", "她们的世界分组题")
	# 六枚按钮:纯文字 Button(动效减法 2026-11-28:图标全退场),
	# 文案断言(继续旅程的文案随存档动态,两条合法路径都放行)
	var start_button: Button = main_menu.get("_start_button")
	_expect(start_button != null and not start_button.has_method("set_icon"), "Button.StartButton", "主按钮存在且为纯文字 Button")
	if start_button:
		var start_text := str(start_button.text)
		var start_ok := start_text.begins_with("继续「") or start_text == "开始你的旅程"
		print("MENU_REVIEW assert=Button.StartButton.text value=", start_text)
		_expect(start_ok, "Button.StartButton.text", "主按钮文案(继续「旅程名」或开始你的旅程)")
		_expect(
			start_button.find_children("*", "LineIcon", true, false).is_empty(),
			"Button.StartButton.noicon",
			"主按钮无图标",
		)
	var secondary_texts := {
		"NewGameButton": "新旅程",
		"JourneyLibraryButton": "旅程档案",
		"LifeLabButton": "团子生活实验室",
		"CharacterStudioButton": "角色工坊",
		"SettingsButton": "设置",
		"SharedHomeButton": "回到双人小家",
		"IndoorRoomButton": "室内工坊",
	}
	for button_name in secondary_texts:
		var button: Button = main_menu.find_child(str(button_name), true, false) as Button
		var is_plain := button != null and not button.has_method("set_icon")
		_expect(is_plain, "Button.%s.type" % button_name, "%s 是纯文字 Button" % button_name)
		if is_plain:
			_expect(
				str(button.text) == str(secondary_texts[button_name]),
				"Button.%s.text" % button_name,
				"%s 文案 %s" % [button_name, secondary_texts[button_name]],
			)
			_expect(
				button.find_children("*", "LineIcon", true, false).is_empty(),
				"Button.%s.noicon" % button_name,
				"%s 无图标" % button_name,
			)
	# 版本行:文案一字不动 + 右下角锚定
	var version: Label = main_menu.get("_version")
	_expect(version != null and version.text == VERSION_TEXT, "Version.text", "版本行文案一字不动")
	if version:
		_expect(
			version.anchor_right == 1.0 and version.anchor_bottom == 1.0,
			"Version.anchor",
			"版本行锚定右下角",
		)
	# 版面几何:目录在左，展开窗景后位于目录右侧(1280×720 基准,容差放宽)
	if card:
		var card_rect: Rect2 = card.get_global_rect()
		_expect(
			card_rect.position.x > 350.0 and card_rect.size.y > 500.0,
			"Layout.card",
			"窗景占据右侧画幅",
		)
		var column: Control = main_menu.find_child("MorningIndex", true, false)
		if column:
			var column_rect: Rect2 = column.get_global_rect()
			_expect(
				column_rect.end.x <= card_rect.position.x,
				"Layout.column",
				"目录不会遮挡窗景",
			)


func _expect(ok: bool, assert_id: String, detail: String) -> void:
	print("MENU_REVIEW assert=%s ok=%s" % [assert_id, str(ok)])
	if not ok:
		_failures.append("%s: %s" % [assert_id, detail])
		push_error("MENU_REVIEW FAIL %s: %s" % [assert_id, detail])


func _shot(caption: String) -> void:
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [OUT_DIR, caption]
	if image.save_png(path) == OK:
		print("MENU_REVIEW shot=", ProjectSettings.globalize_path(path))
