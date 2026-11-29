extends Node

## UI 调谐器自检:store 往返 / 损坏兜底 / 应用链 / suppress / 浮层冒烟 / prune。
## 跑法(必须带 full boot 的 autoload):
##   Godot_v4.7-stable_win64_console.exe --headless --path godot res://scripts/diagnostics/UiTunerCheck.tscn
## 测试 store 隔离:全程走 UITuner.store_override_path =
## user://SpringHaven/ui_tuner_check_test.json,测完删除,不碰主人真档
## ui_overrides.json;headless 应用链通过 UITuner.apply_in_headless = true 放行。

const TEST_STORE := "user://SpringHaven/ui_tuner_check_test.json"

var _passed := 0
var _failed := 0
var _test_screen: Control
var _test_screen2: Control


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var tuner := get_node_or_null("/root/UITuner") as Node
	if tuner == null:
		printerr("FAIL UITuner autoload 未注册")
		print("UI_TUNER_CHECK passed=0 failed=1")
		get_tree().quit(1)
		return
	# 隔离:换测试 store 路径并重载(headless 下放行应用链,仅本进程)。
	tuner.set("store_override_path", TEST_STORE)
	tuner.set("apply_in_headless", true)
	tuner.call("_load_store")

	await _check_store_roundtrip(tuner)
	await _check_corrupt_fallback(tuner)
	await _check_apply_chain(tuner)
	await _check_suppress(tuner)
	await _check_overlay_smoke(tuner)
	await _check_prune_invalid(tuner)

	_cleanup(tuner)
	var total := _passed + _failed
	print("UI_TUNER_CHECK passed=%d failed=%d total=%d" % [_passed, _failed, total])
	get_tree().quit(1 if _failed > 0 else 0)


# ── 1. store 往返:set_override + save_store → 文件存在且带 schema;重读一致 ──
func _check_store_roundtrip(tuner: Node) -> void:
	tuner.call("set_override", "TestScreen", "TestButton", {"font_size": 33})
	var saved: bool = tuner.call("save_store")
	_ok(saved, "store.save")
	_ok(FileAccess.file_exists(TEST_STORE), "store.file_exists")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEST_STORE))
	var has_schema: bool = parsed is Dictionary and int((parsed as Dictionary).get("version", 0)) == 1
	_ok(has_schema, "store.schema_version")
	tuner.call("_load_store")
	var snapshot: Dictionary = tuner.call("store_snapshot")
	var stored_size: Variant = _lookup(snapshot, ["screens", "TestScreen", "TestButton", "font_size"])
	_ok(stored_size is int and int(stored_size) == 33, "store.reload_roundtrip")


# ── 2. 损坏兜底:store 写成垃圾 → 重载得空表,无崩溃 ──
func _check_corrupt_fallback(tuner: Node) -> void:
	var file := FileAccess.open(TEST_STORE, FileAccess.WRITE)
	file.store_string("{{{ 这不是 JSON !!!")
	file.close()
	tuner.call("_load_store")
	var snapshot: Dictionary = tuner.call("store_snapshot")
	var screens: Dictionary = snapshot.get("screens", {})
	_ok(screens is Dictionary and (screens as Dictionary).is_empty(), "corrupt.empty_store")


# ── 3. 应用链:TestScreen/TestButton 进树 → deferred 应用;改 store 重套;@ 匿名拒写 ──
func _check_apply_chain(tuner: Node) -> void:
	# 损坏兜底测试后内存是空表,重建条目。
	tuner.call("set_override", "TestScreen", "TestButton", {"font_size": 33})
	_test_screen = Control.new()
	_test_screen.name = "TestScreen"
	var button := Button.new()
	button.name = "TestButton"
	_test_screen.add_child(button)
	get_tree().root.add_child(_test_screen)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(button.get_theme_font_size("font_size") == 33, "apply.deferred_font_size")
	# 改 store 重套生效。
	tuner.call("set_override", "TestScreen", "TestButton", {"font_size": 41})
	tuner.call("reapply_all")
	await get_tree().process_frame
	_ok(button.get_theme_font_size("font_size") == 41, "apply.reapply")
	# @ 匿名路径永不入 store。
	tuner.call("set_override", "TestScreen", "@Bubble", {"visible": false})
	var snapshot: Dictionary = tuner.call("store_snapshot")
	var screen_store: Dictionary = _lookup(snapshot, ["screens", "TestScreen"])
	_ok(
		screen_store is Dictionary and not (screen_store as Dictionary).has("@Bubble"),
		"apply.anonymous_rejected",
	)


# ── 4. suppress:置 true → 新节点不被应用 ──
func _check_suppress(tuner: Node) -> void:
	tuner.call("set_override", "TestScreen2", "TestButton", {"visible": false})
	_test_screen2 = Control.new()
	_test_screen2.name = "TestScreen2"
	var button := Button.new()
	button.name = "TestButton"
	button.text = "should stay visible"
	_test_screen2.add_child(button)
	tuner.set("suppress", true)
	get_tree().root.add_child(_test_screen2)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(button.visible, "suppress.skips_apply")
	tuner.set("suppress", false)


# ── 5. 浮层冒烟:实例化、open、重建树浏览器,无崩溃,close ──
func _check_overlay_smoke(tuner: Node) -> void:
	tuner.call("open_overlay")
	await get_tree().process_frame
	var layer := get_tree().root.get_node_or_null("UITunerLayer") as CanvasLayer
	_ok(layer != null and layer.get_child_count() > 0, "overlay.instanced")
	if layer != null and layer.get_child_count() > 0:
		var overlay: Control = layer.get_child(0) as Control
		overlay.call("rebuild_tree")
		await get_tree().process_frame
		await get_tree().process_frame
		_ok(overlay.get("visible") == true, "overlay.open")
	tuner.call("close_overlay")
	await get_tree().process_frame
	var overlay_after: Control = (layer.get_child(0) as Control) if layer != null and layer.get_child_count() > 0 else null
	_ok(overlay_after == null or overlay_after.get("visible") == false, "overlay.close")
	_ok(tuner.call("is_overlay_open") == false, "overlay.state_synced")


# ── 6. prune_invalid:塞一条坏路径 → 清理返回 1,有效条目保留 ──
func _check_prune_invalid(tuner: Node) -> void:
	tuner.call("set_override", "TestScreen", "GhostNode", {"visible": false})
	tuner.call("set_override", "TestScreen", "TestButton", {"tooltip_text": "still here"})
	var removed: int = tuner.call("prune_invalid")
	_ok(removed == 1, "prune.count")
	var snapshot: Dictionary = tuner.call("store_snapshot")
	var screen_store: Dictionary = _lookup(snapshot, ["screens", "TestScreen"])
	var kept: Variant = _lookup(snapshot, ["screens", "TestScreen", "TestButton"])
	_ok(
		screen_store is Dictionary and not (screen_store as Dictionary).has("GhostNode") and kept is Dictionary,
		"prune.keeps_valid",
	)


func _cleanup(tuner: Node) -> void:
	if _test_screen != null and is_instance_valid(_test_screen):
		_test_screen.free()
	if _test_screen2 != null and is_instance_valid(_test_screen2):
		_test_screen2.free()
	# 恢复生产状态并删除测试档。
	tuner.set("store_override_path", "")
	tuner.set("apply_in_headless", false)
	tuner.call("_load_store")
	for path in [TEST_STORE, TEST_STORE + ".bak", TEST_STORE + ".tmp"]:
		if FileAccess.file_exists(path):
			var error := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			if error != OK:
				printerr("FAIL cleanup remove=", path, " error=", error)


func _lookup(data: Dictionary, keys: Array) -> Variant:
	var current: Variant = data
	for key in keys:
		if not (current is Dictionary) or not (current as Dictionary).has(key):
			return null
		current = (current as Dictionary)[key]
	return current


func _ok(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("UI_TUNER_CHECK ok=", label)
		return
	_failed += 1
	printerr("FAIL ", label)
