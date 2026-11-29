extends Node

## 主菜单按钮动画验收 v3(动效减法契约,2026-11-28):
## 待机零几何(缩放恒 1.0)→ 按压果冻(压扁→回正)。
## 旧版驱动 _scale_button 悬停缩放——该函数已随「悬停零几何」退役。

const OUT_DIR := "user://menu_anim_verify"

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	# UI 调谐器取证纪律:禁用覆盖应用与 F12(鸭子式,不依赖 autoload 标识符)
	var _tuner := get_tree().root.get_node_or_null("UITuner")
	if _tuner:
		_tuner.set("suppress", true)
	if DisplayServer.get_name() == "headless":
		printerr("MENU_ANIM_VERIFY headless unsupported")
		get_tree().quit(2)
		return
	var dir := DirAccess.open("user://")
	dir.make_dir_recursive(OUT_DIR)
	var main_menu: Node = load("res://scenes/MainMenu/MainMenu.tscn").instantiate()
	get_tree().root.add_child(main_menu)
	await get_tree().create_timer(2.2).timeout
	var new_game_button: Button = main_menu.get("_new_game_button")
	# 契约①:待机零几何——按钮缩放必须恒 1.0,跨时间窗复采。
	print("MENU_ANIM_VERIFY idle-a=", new_game_button.scale)
	await _shot("03-idle-a")
	await get_tree().create_timer(0.6).timeout
	print("MENU_ANIM_VERIFY idle-b=", new_game_button.scale)
	await _shot("04-idle-b")
	var idle_ok: bool = (
		new_game_button.scale == Vector2.ONE
	)
	print("MENU_ANIM_VERIFY idle-zero-geometry=", idle_ok)
	# 契约②:按压果冻仍活——压扁 → 弹性回正。
	main_menu.call("_press_bounce", new_game_button)
	await get_tree().create_timer(0.06).timeout
	print("MENU_ANIM_VERIFY mid-press=", new_game_button.scale)
	await _shot("06-press-squash")
	await get_tree().create_timer(0.4).timeout
	print("MENU_ANIM_VERIFY recovered=", new_game_button.scale)
	await _shot("07-press-recovered")
	var recovered_ok: bool = new_game_button.scale == Vector2.ONE
	print("MENU_ANIM_VERIFY done idle_ok=", idle_ok, " recovered_ok=", recovered_ok)
	get_tree().quit(0 if (idle_ok and recovered_ok) else 1)


func _shot(caption: String) -> void:
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [OUT_DIR, caption]
	if image.save_png(path) == OK:
		print("MENU_ANIM_VERIFY shot=", ProjectSettings.globalize_path(path))
