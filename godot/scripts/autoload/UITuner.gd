extends Node

## UI 调谐器(UITuner)——游戏内 UI 微调工具的引擎侧内核。
##
## 用途:
##   全游戏 UI 几乎 100% 代码构建(所有 UI tscn 都是桩),界面形态无法用
##   场景文件覆盖;本工具采用「覆盖层」方案:代码搭完树后,把
##   ui_overrides.json 里保存的属性在 deferred 时机套回去——代码在同一帧
##   _ready 里先 add_child 再设属性,deferred 保证我们在代码写完之后套覆盖。
##
## F12:
##   按 F12 召唤/收起 UiTunerOverlay 浮层(编辑面板)。监听走 _input
##   (不走 _unhandled_key_input):浮层里的 LineEdit 会吃掉按键,_input
##   才能保证「开着也能 F12 关」。三种情况下 F12 无效:
##   suppress=true(取证模式)、headless、设置关闭
##   (Settings.settings.ui.tuner_enabled == false,默认开)。
##
## store schema(ui_overrides.json):
##   {
##     "version": 1,
##     "updated_at": 1730000000,
##     "screens": {
##       "MainMenu": {                       # 屏幕根节点名(root 的直接子节点)
##         "RightColumn/SettingsButton": {   # 相对屏幕根的节点路径
##           "font_size": 18,
##           "modulate_alpha": 0.5
##         }
##       }
##     }
##   }
##   屏幕根 = 沿 parent 走到 get_tree().root 的直接子节点(其 name 即
##   screen_id);SettingsPanel 的双宿主(MainMenu/GameWorld)由此自然区分。
##
## suppress:
##   取证工具在 _run() 开头置 true。--script 入口脚本无法引用 autoload
##   全局标识符,请鸭子式访问:
##     var _tuner := get_tree().root.get_node_or_null("UITuner")
##     if _tuner:
##         _tuner.set("suppress", true)
##   生效范围:覆盖不应用、F12 无效、set_override 拒写。
##
## 白名单语义(EDITABLE_PROPS):
##   浮层 inspector 只生成这些键、set_override 只收这些键、应用也只认
##   这些键。值一律走「JSON 规范形」:bool / float / "#RRGGBBAA" 颜色
##   字符串 / {"x":..,"y":..} 向量 / int 枚举。Color/Vector2 会在
##   set_override 入口被规范化成规范形。
##
## 匿名节点:
##   Godot 对重名节点自动改名成 `@` 开头(聊天气泡等),这类寻址不可靠——
##   不写入覆盖表、不应用覆盖,只跳过并计数。
##
## 应用失败永不炸树:类型不符等一律 push_warning 一次 + 跳过该键,
## 绝不抛错中断界面代码。

signal overrides_changed

const STORE_PATH := "user://SpringHaven/ui_overrides.json"
const EXPORT_PATH := "user://SpringHaven/ui_overrides_export.json"
const SCHEMA_VERSION := 1
const OVERLAY_SCRIPT := preload("res://scripts/ui/UiTunerOverlay.gd")

## v1 可编辑白名单:顺序即应用顺序(anchor_preset 必须先于 offset_*)。
const EDITABLE_PROPS := [
	"visible",
	"modulate_alpha",
	"self_modulate",
	"custom_minimum_size",
	"size_flags_h",
	"size_flags_v",
	"font_size",
	"font_color",
	"tooltip_text",
	"anchor_preset",
	"offset_left",
	"offset_top",
	"offset_right",
	"offset_bottom",
]

## 取证工具置 true:覆盖不应用、F12 无效、set_override 拒写。
var suppress := false
## 测试隔离:非空时 store 读写全部改走该路径(UiTunerCheck 专用,
## 不碰主人真档 ui_overrides.json)。
var store_override_path := ""
## 测试专用:headless 下默认跳过应用(保持 CI 诊断确定性),
## UiTunerCheck 置 true 以在 headless 里验证应用链。
var apply_in_headless := false

var _store: Dictionary = {}
var _layer: CanvasLayer
var _overlay: Control
var _tree_root: Window
var _headless := false
var _anonymous_skipped := 0
var _apply_warned: Dictionary = {}
var _last_store_error := ""


func _ready() -> void:
	_tree_root = get_tree().root
	_headless = DisplayServer.get_name() == "headless"
	# 与 ThemeMgr 同款挂钩机制:每个新节点进树时检查是否命中覆盖表。
	# GameWorld 侧栏 _refresh_sidebar 周期性 free+重建,node_added 会再次
	# 触发,正好自动把覆盖重新套上。
	get_tree().node_added.connect(_on_node_added)
	# 主题/字号切换时屏幕代码会把颜色字号写回去 → deferred 全量重套。
	Global.theme_changed.connect(_on_theme_changed)
	Global.font_size_changed.connect(_on_font_size_changed)
	_load_store()


# ── F12 开关 ──────────────────────────────────────────────────────────

func _input(event: InputEvent) -> void:
	# _input 而非 _unhandled_key_input:浮层里的 LineEdit 有焦点时按键
	# 被 GUI 吃掉,_input 是唯一保证「开着也能 F12 关」的层。
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo or key.keycode != KEY_F12:
		return
	if suppress or _headless:
		return
	var ui_variant: Variant = Settings.settings.get("ui", {})
	var ui: Dictionary = ui_variant if ui_variant is Dictionary else {}
	if not bool(ui.get("tuner_enabled", true)):
		return
	toggle_overlay()
	get_viewport().set_input_as_handled()


func is_overlay_open() -> bool:
	return _overlay != null and is_instance_valid(_overlay) and _overlay.visible


func open_overlay() -> void:
	if suppress:
		return
	_ensure_overlay()
	_overlay.call("open")


func close_overlay() -> void:
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.call("close")


func toggle_overlay() -> void:
	if is_overlay_open():
		close_overlay()
	else:
		open_overlay()


func _ensure_overlay() -> void:
	if _layer == null or not is_instance_valid(_layer):
		_layer = CanvasLayer.new()
		_layer.name = "UITunerLayer"
		_layer.layer = 100
		_tree_root.add_child(_layer)
	if _overlay == null or not is_instance_valid(_overlay):
		# 懒创建:浮层关闭状态下零存在感(不建树、不拦截鼠标、不绘制)。
		_overlay = OVERLAY_SCRIPT.new()
		_layer.add_child(_overlay)


# ── 覆盖表:读写与持久化 ──────────────────────────────────────────────

func _store_path() -> String:
	return store_override_path if not store_override_path.is_empty() else STORE_PATH


func _empty_store() -> Dictionary:
	return {"version": SCHEMA_VERSION, "updated_at": 0, "screens": {}}


func _load_store() -> void:
	_store = _empty_store()
	_last_store_error = ""
	# 主 + .bak 双候选,与 Global 存档同款纪律。
	var path := _store_path()
	var candidates := [path, path + ".bak"]
	var loaded := false
	for candidate in candidates:
		if not FileAccess.file_exists(candidate):
			continue
		var text := FileAccess.get_file_as_string(candidate)
		if text.is_empty():
			_last_store_error = "%s 为空" % candidate
			continue
		var parsed: Variant = JSON.parse_string(text)
		if parsed is Dictionary:
			_store = _normalize_store(parsed)
			loaded = true
			break
		_last_store_error = "%s 不是合法 JSON" % candidate
	if not loaded:
		if not _last_store_error.is_empty():
			push_warning("UI 调谐器覆盖表无法读取(%s),已按空表继续" % _last_store_error)
		_store = _empty_store()


func save_store() -> bool:
	_store["updated_at"] = int(Time.get_unix_time_from_system())
	var payload := JSON.stringify(_store, "  ")
	var ok := _atomic_write_json(payload, _store_path())
	if not ok:
		push_warning("UI 调谐器覆盖表保存失败:%s" % _last_store_error)
	return ok


## 原子写:tmp → 旧档转 .bak → rename,与 Global._atomic_write_save 同款。
func _atomic_write_json(payload: String, target_path: String) -> bool:
	var parent := target_path.get_base_dir()
	if not parent.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(parent))
	var temp_path := target_path + ".tmp"
	var backup_path := target_path + ".bak"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		_last_store_error = "无法创建临时文件 %s:%s" % [temp_path, error_string(FileAccess.get_open_error())]
		return false
	file.store_string(payload)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path))
		_last_store_error = "写入临时文件失败:%s" % error_string(write_error)
		return false
	var target_absolute := ProjectSettings.globalize_path(target_path)
	var temp_absolute := ProjectSettings.globalize_path(temp_path)
	var backup_absolute := ProjectSettings.globalize_path(backup_path)
	var had_existing := FileAccess.file_exists(target_path)
	if had_existing:
		if FileAccess.file_exists(backup_path):
			var remove_error := DirAccess.remove_absolute(backup_absolute)
			if remove_error != OK:
				DirAccess.remove_absolute(temp_absolute)
				_last_store_error = "无法轮换覆盖表备份:%s" % error_string(remove_error)
				return false
		var backup_error := DirAccess.rename_absolute(target_absolute, backup_absolute)
		if backup_error != OK:
			DirAccess.remove_absolute(temp_absolute)
			_last_store_error = "无法备份旧覆盖表:%s" % error_string(backup_error)
			return false
	var commit_error := DirAccess.rename_absolute(temp_absolute, target_absolute)
	if commit_error != OK:
		var restore_detail := ""
		if had_existing and FileAccess.file_exists(backup_path):
			if DirAccess.rename_absolute(backup_absolute, target_absolute) != OK:
				restore_detail = ";恢复旧表也失败"
		_last_store_error = "无法提交新覆盖表:%s%s" % [error_string(commit_error), restore_detail]
		return false
	_last_store_error = ""
	return true


func set_override(screen_id: String, rel_path: String, props: Dictionary) -> void:
	# merge 语义:同名条目逐键合并,只改传入的键。
	if suppress:
		return
	if not _address_is_writable(screen_id, rel_path):
		return
	var clean_props := _normalize_props(props)
	if clean_props.is_empty():
		return
	var screens: Dictionary = _store["screens"]
	var screen_variant: Variant = screens.get(screen_id, {})
	var screen_store: Dictionary = screen_variant if screen_variant is Dictionary else {}
	var entry_variant: Variant = screen_store.get(rel_path, {})
	var entry: Dictionary = entry_variant if entry_variant is Dictionary else {}
	for key in clean_props:
		entry[key] = clean_props[key]
	screen_store[rel_path] = entry
	screens[screen_id] = screen_store
	_store["updated_at"] = int(Time.get_unix_time_from_system())
	overrides_changed.emit()


func reset_node(screen_id: String, rel_path: String) -> bool:
	var screens: Dictionary = _store["screens"]
	var screen_variant: Variant = screens.get(screen_id, {})
	var screen_store: Dictionary = screen_variant if screen_variant is Dictionary else {}
	if not screen_store.has(rel_path):
		return false
	screen_store.erase(rel_path)
	if screen_store.is_empty():
		screens.erase(screen_id)
	else:
		screens[screen_id] = screen_store
	_store["updated_at"] = int(Time.get_unix_time_from_system())
	overrides_changed.emit()
	return true


func reset_screen(screen_id: String) -> bool:
	var screens: Dictionary = _store["screens"]
	if not screens.has(screen_id):
		return false
	screens.erase(screen_id)
	_store["updated_at"] = int(Time.get_unix_time_from_system())
	overrides_changed.emit()
	return true


## 清理解析不到的条目,返回删除数。
## 屏幕根不在场(如还没进 GameWorld)时无法判定其路径有效性 → 整屏保留。
func prune_invalid() -> int:
	var screens: Dictionary = _store["screens"]
	if screens.is_empty() or _tree_root == null:
		return 0
	var removed := 0
	for screen_id_variant in screens.keys().duplicate():
		var screen_id := str(screen_id_variant)
		var screen_root := _tree_root.get_node_or_null(NodePath(screen_id))
		if screen_root == null:
			continue
		var screen_variant: Variant = screens.get(screen_id_variant, {})
		var screen_store: Dictionary = screen_variant if screen_variant is Dictionary else {}
		for rel_variant in screen_store.keys().duplicate():
			var rel_path := str(rel_variant)
			if screen_root.get_node_or_null(NodePath(rel_path)) == null:
				screen_store.erase(rel_variant)
				removed += 1
		if screen_store.is_empty():
			screens.erase(screen_id_variant)
		else:
			screens[screen_id_variant] = screen_store
	if removed > 0:
		_store["updated_at"] = int(Time.get_unix_time_from_system())
		overrides_changed.emit()
	return removed


func override_count() -> int:
	var count := 0
	var screens: Dictionary = _store["screens"]
	for screen_variant in screens.values():
		if screen_variant is Dictionary:
			count += (screen_variant as Dictionary).size()
	return count


func store_snapshot() -> Dictionary:
	return _store.duplicate(true)


func last_store_error() -> String:
	return _last_store_error


func export_store() -> bool:
	var ok := _atomic_write_json(JSON.stringify(_store, "  "), EXPORT_PATH)
	if ok:
		print("UITuner 覆盖表已导出: ", ProjectSettings.globalize_path(EXPORT_PATH))
	else:
		push_warning("UITuner 导出失败:%s" % _last_store_error)
	return ok


## 从 EXPORT_PATH 导入并整体替换当前会话表(不自动写盘,由用户按「保存」)。
## 返回导入的条目数;-1 找不到文件;-2 文件不是合法 JSON。
func import_store() -> int:
	if not FileAccess.file_exists(EXPORT_PATH):
		push_warning("UITuner 导入失败,找不到 %s" % EXPORT_PATH)
		return -1
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(EXPORT_PATH))
	if not (parsed is Dictionary):
		push_warning("UITuner 导入失败:导出文件不是合法 JSON")
		return -2
	var imported := _normalize_store(parsed)
	var count := 0
	var imported_screens: Dictionary = imported["screens"]
	for screen_variant in imported_screens.values():
		if screen_variant is Dictionary:
			count += (screen_variant as Dictionary).size()
	_store = imported
	_store["updated_at"] = int(Time.get_unix_time_from_system())
	overrides_changed.emit()
	reapply_all()
	print("UITuner 覆盖表已导入 %d 条: %s" % [count, ProjectSettings.globalize_path(EXPORT_PATH)])
	return count


# ── 归一化(JSON 规范形)───────────────────────────────────────────────

func _normalize_store(raw: Variant) -> Dictionary:
	var result := _empty_store()
	if not (raw is Dictionary):
		return result
	var version_value: Variant = (raw as Dictionary).get("version")
	var version: Variant = _as_int(version_value)
	if version == null or int(version) != SCHEMA_VERSION:
		push_warning("UI 调谐器覆盖表版本不兼容(%s),已按空表继续" % str(version_value))
		return result
	var screens_variant: Variant = (raw as Dictionary).get("screens", {})
	if not (screens_variant is Dictionary):
		return result
	var screens: Dictionary = screens_variant
	var clean_screens: Dictionary = {}
	for screen_id_variant in screens:
		var screen_id := str(screen_id_variant)
		var screen_raw_variant: Variant = screens[screen_id_variant]
		if not (screen_raw_variant is Dictionary):
			continue
		if not _screen_id_is_writable(screen_id):
			continue
		var screen_raw: Dictionary = screen_raw_variant
		var clean_screen: Dictionary = {}
		for rel_variant in screen_raw:
			var rel_path := str(rel_variant)
			if not _address_is_writable(screen_id, rel_path):
				continue
			var props_variant: Variant = screen_raw[rel_variant]
			if not (props_variant is Dictionary):
				continue
			var clean_props := _normalize_props(props_variant)
			if not clean_props.is_empty():
				clean_screen[rel_path] = clean_props
		if not clean_screen.is_empty():
			clean_screens[screen_id] = clean_screen
	result["screens"] = clean_screens
	var updated: Variant = _as_int((raw as Dictionary).get("updated_at", 0))
	result["updated_at"] = int(updated) if updated != null else 0
	return result


func _normalize_props(props: Dictionary) -> Dictionary:
	var result := {}
	for key_variant in props:
		var key := str(key_variant)
		if not EDITABLE_PROPS.has(key):
			continue
		var value: Variant = _normalize_prop_value(key, props[key_variant])
		if value != null:
			result[key] = value
	return result


## 把任意输入规范化成 JSON 规范形;不适用返回 null(丢弃该键)。
func _normalize_prop_value(key: String, value: Variant) -> Variant:
	match key:
		"visible":
			return value if value is bool else null
		"modulate_alpha":
			var number: Variant = _as_number(value)
			return clampf(float(number), 0.0, 1.0) if number != null else null
		"self_modulate", "font_color":
			return _as_color_string(value)
		"custom_minimum_size":
			return _as_vector2(value)
		"size_flags_h", "size_flags_v", "size_flags":
			var flags: Variant = _as_int(value)
			return flags
		"font_size":
			var size_value: Variant = _as_int(value)
			if size_value == null:
				return null
			return clampi(int(size_value), 1, 999)
		"tooltip_text":
			return value if value is String else null
		"anchor_preset":
			var preset: Variant = _as_int(value)
			if preset == null:
				return null
			var preset_int := int(preset)
			return preset_int if preset_int >= -1 and preset_int <= 15 else null
		"offset_left", "offset_top", "offset_right", "offset_bottom":
			var offset: Variant = _as_number(value)
			if offset == null:
				return null
			return clampf(float(offset), -10000.0, 10000.0)
	return null


func _as_number(value: Variant) -> Variant:
	if value is int or value is float:
		return float(value) if is_finite(float(value)) else null
	return null


func _as_int(value: Variant) -> Variant:
	if value is int:
		return value
	if value is float and is_finite(value):
		return int(value)
	return null


func _as_color_string(value: Variant) -> Variant:
	if value is Color:
		return "#" + (value as Color).to_html(true)
	if value is String:
		var text := (value as String).strip_edges()
		if Color.html_is_valid(text):
			return "#" + Color(text).to_html(true)
	return null


func _as_vector2(value: Variant) -> Variant:
	if value is Vector2:
		var vector := value as Vector2
		return {"x": vector.x, "y": vector.y}
	if value is Dictionary:
		var dict := value as Dictionary
		var x: Variant = _as_number(dict.get("x"))
		var y: Variant = _as_number(dict.get("y"))
		if x != null and y != null:
			return {"x": float(x), "y": float(y)}
		return null
	if value is Array and (value as Array).size() == 2:
		var x2: Variant = _as_number((value as Array)[0])
		var y2: Variant = _as_number((value as Array)[1])
		if x2 != null and y2 != null:
			return {"x": float(x2), "y": float(y2)}
	return null


# ── 寻址 ─────────────────────────────────────────────────────────────

## screen_id / rel_path 是否可入表:非空、非匿名(任何路径段不以 @ 开头)。
func _screen_id_is_writable(screen_id: String) -> bool:
	return not screen_id.is_empty() and not screen_id.begins_with("@")


func _address_is_writable(screen_id: String, rel_path: String) -> bool:
	if not _screen_id_is_writable(screen_id):
		return false
	if rel_path.is_empty():
		return false
	for segment in rel_path.split("/"):
		if segment.is_empty() or segment.begins_with("@"):
			return false
	return true


## 沿 parent 走到 root 的直接子节点;不在 root 之下返回 null。
func _screen_root_of(node: Node) -> Node:
	if _tree_root == null:
		return null
	var current := node
	while current != null and current.get_parent() != null and current.get_parent() != _tree_root:
		current = current.get_parent()
	if current != null and current.get_parent() == _tree_root:
		return current
	return null


## 节点相对 screen_root 的路径;不属于该子树返回空串。
func _rel_path_of(screen_root: Node, node: Node) -> String:
	var parts := PackedStringArray()
	var current := node
	while current != null:
		if current == screen_root:
			return "/".join(parts)
		parts.insert(0, String(current.name))
		current = current.get_parent()
	return ""


## 覆盖表寻址(screen + path);节点游离/匿名时返回空 Dictionary。
func address_of(node: Node) -> Dictionary:
	var screen_root := _screen_root_of(node)
	if screen_root == null:
		return {}
	var rel_path := _rel_path_of(screen_root, node)
	if rel_path.is_empty() or not _address_is_writable(String(screen_root.name), rel_path):
		return {}
	return {"screen": String(screen_root.name), "path": rel_path}


# ── 应用机制 ──────────────────────────────────────────────────────────

func _on_node_added(node: Node) -> void:
	if suppress or _store.is_empty():
		return
	if _headless and not apply_in_headless:
		return
	if not (node is Control):
		return
	if String(node.name).begins_with("@"):
		_anonymous_skipped += 1
		return
	var screen_root := _screen_root_of(node)
	if screen_root == null:
		return
	var screen_id := String(screen_root.name)
	var screens: Dictionary = _store["screens"]
	var screen_variant: Variant = screens.get(screen_id)
	if not (screen_variant is Dictionary) or (screen_variant as Dictionary).is_empty():
		return
	var screen_store: Dictionary = screen_variant
	var rel_path := _rel_path_of(screen_root, node)
	if rel_path.is_empty():
		return
	var props_variant: Variant = screen_store.get(rel_path)
	if not (props_variant is Dictionary) or (props_variant as Dictionary).is_empty():
		return
	# deferred 是关键:代码搭树在同一帧 _ready 里先 add_child 再设属性,
	# deferred 保证我们在代码写完之后套覆盖。
	_apply_props.call_deferred(node, props_variant)


## 全量重套当前树里所有命中节点(主题/字号切换后调用)。
func reapply_all() -> void:
	if suppress or _store.is_empty():
		return
	if _headless and not apply_in_headless:
		return
	var screens: Dictionary = _store["screens"]
	for screen_id_variant in screens.keys():
		var screen_id := str(screen_id_variant)
		var screen_root := _tree_root.get_node_or_null(NodePath(screen_id)) if _tree_root != null else null
		if screen_root == null:
			continue
		var screen_variant: Variant = screens[screen_id_variant]
		var screen_store: Dictionary = screen_variant if screen_variant is Dictionary else {}
		for rel_variant in screen_store.keys():
			var node := screen_root.get_node_or_null(NodePath(str(rel_variant)))
			if node == null or not (node is Control):
				continue
			_apply_props.call_deferred(node, screen_store[rel_variant])


func _apply_props(node: Node, props: Dictionary) -> void:
	# deferred 到达时节点可能已被场景切换 free 掉:守卫后安静退出。
	if suppress or not is_instance_valid(node) or not (node is Control):
		return
	# 固定按白名单顺序应用:anchor_preset 先于 offset_*。
	for prop in EDITABLE_PROPS:
		if not props.has(prop):
			continue
		if not apply_prop_to_node(node, prop, props[prop]):
			_warn_apply_once(node, prop, props[prop])


## 单键写入(浮层编辑与应用共用同一份映射)。
## value 必须是 JSON 规范形;font_size / font_color 传 null 表示移除 override。
## 返回 false = 该键对该节点不适用(调用方决定如何提示),绝不抛错。
func apply_prop_to_node(node: Node, prop: String, value: Variant) -> bool:
	if node == null or not is_instance_valid(node) or not (node is Control):
		return false
	if not EDITABLE_PROPS.has(prop):
		return false
	var control := node as Control
	match prop:
		"visible":
			if not (value is bool):
				return false
			control.visible = value
		"modulate_alpha":
			var alpha: Variant = _as_number(value)
			if alpha == null:
				return false
			var mod := control.modulate
			mod.a = clampf(float(alpha), 0.0, 1.0)
			control.modulate = mod
		"self_modulate":
			var color: Variant = _as_color_string(value)
			if color == null:
				return false
			control.self_modulate = Color(str(color))
		"custom_minimum_size":
			var size_value: Variant = _as_vector2(value)
			if size_value == null:
				return false
			control.custom_minimum_size = Vector2(
				float((size_value as Dictionary)["x"]),
				float((size_value as Dictionary)["y"])
			)
		"size_flags_h":
			var flags_h: Variant = _as_int(value)
			if flags_h == null:
				return false
			control.size_flags_horizontal = int(flags_h)
		"size_flags_v":
			var flags_v: Variant = _as_int(value)
			if flags_v == null:
				return false
			control.size_flags_vertical = int(flags_v)
		"font_size":
			# 仅 Label/Button/LineEdit 有意义,其他类型跳过。
			if not (node is Label or node is Button or node is LineEdit):
				return false
			if value == null:
				control.remove_theme_font_size_override("font_size")
				return true
			var size: Variant = _as_int(value)
			if size == null:
				return false
			control.add_theme_font_size_override("font_size", int(size))
		"font_color":
			if not (node is Label or node is Button):
				return false
			if value == null:
				control.remove_theme_color_override("font_color")
				return true
			var color: Variant = _as_color_string(value)
			if color == null:
				return false
			control.add_theme_color_override("font_color", Color(str(color)))
		"tooltip_text":
			if not (value is String):
				return false
			control.tooltip_text = value
		"anchor_preset":
			# 锚点/偏移仅自由子节点(parent 非 Container)有意义。
			if control.get_parent() is Container:
				return false
			var preset: Variant = _as_int(value)
			if preset == null or int(preset) < 0:
				return false
			control.set_anchors_preset(int(preset) as Control.LayoutPreset)
		"offset_left", "offset_top", "offset_right", "offset_bottom":
			if control.get_parent() is Container:
				return false
			var offset: Variant = _as_number(value)
			if offset == null:
				return false
			control.set(prop, clampf(float(offset), -10000.0, 10000.0))
	return true


## 读取节点的白名单属性(JSON 规范形);不适用返回 null。
## font_size / font_color 返回 null 还表示「该节点原本没有 override」,
## 重置时据此移除 override 而不是写入主题默认值。
func read_prop(node: Node, prop: String) -> Variant:
	if node == null or not is_instance_valid(node) or not (node is Control):
		return null
	var control := node as Control
	match prop:
		"visible":
			return control.visible
		"modulate_alpha":
			return control.modulate.a
		"self_modulate":
			return "#" + control.self_modulate.to_html(true)
		"custom_minimum_size":
			return {
				"x": control.custom_minimum_size.x,
				"y": control.custom_minimum_size.y,
			}
		"size_flags_h":
			return control.size_flags_horizontal
		"size_flags_v":
			return control.size_flags_vertical
		"font_size":
			if not (node is Label or node is Button or node is LineEdit):
				return null
			if control.has_theme_font_size_override("font_size"):
				return control.get_theme_font_size("font_size")
			return null
		"font_color":
			if not (node is Label or node is Button):
				return null
			if control.has_theme_color_override("font_color"):
				return "#" + control.get_theme_color("font_color").to_html(true)
			return null
		"tooltip_text":
			return control.tooltip_text
		"anchor_preset":
			return _detect_anchor_preset(control)
		"offset_left":
			return control.offset_left
		"offset_top":
			return control.offset_top
		"offset_right":
			return control.offset_right
		"offset_bottom":
			return control.offset_bottom
	return null


## 按当前 anchors 匹配浮层支持的五个预设;都不匹配返回 -1(自定义)。
func _detect_anchor_preset(control: Control) -> int:
	var candidates := {
		Control.PRESET_FULL_RECT: [0.0, 1.0, 0.0, 1.0],
		Control.PRESET_TOP_WIDE: [0.0, 1.0, 0.0, 0.0],
		Control.PRESET_LEFT_WIDE: [0.0, 0.0, 0.0, 1.0],
		Control.PRESET_RIGHT_WIDE: [1.0, 1.0, 0.0, 1.0],
		Control.PRESET_BOTTOM_WIDE: [0.0, 1.0, 1.0, 1.0],
	}
	var anchors := [control.anchor_left, control.anchor_right, control.anchor_top, control.anchor_bottom]
	for preset_variant in candidates:
		var expected: Array = candidates[preset_variant]
		var matched := true
		for index in 4:
			if not is_equal_approx(float(anchors[index]), float(expected[index])):
				matched = false
				break
		if matched:
			return int(preset_variant)
	return -1


func _warn_apply_once(node: Node, prop: String, value: Variant) -> void:
	var key := "%s|%s" % [node.get_class(), prop]
	if _apply_warned.has(key):
		return
	_apply_warned[key] = true
	push_warning("UITuner 跳过覆盖:%s 的 %s(值 %s 类型不适用)" % [node.get_class(), prop, str(value)])


# ── 主题/字号切换重套 ─────────────────────────────────────────────────

func _on_theme_changed(_theme_data: Dictionary) -> void:
	# 屏幕代码在主题切换时会把颜色/字号写回去,deferred 到帧尾再套覆盖。
	reapply_all.call_deferred()


func _on_font_size_changed(_new_size: int) -> void:
	reapply_all.call_deferred()
