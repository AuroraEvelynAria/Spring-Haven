class_name UiTunerOverlay
extends Control

## UI 调谐器浮层——按 F12 召唤的右侧停靠编辑面板(纯代码构建,
## StartupStatusLine 同款风格;主题强调色取自 ThemeMgr.get_current_theme_data())。
##
## 打开方式: F12,由 UITuner autoload 托管开关(浮层只提供 open/close)。
##
## 鼠标穿透设计: 浮层根 Control mouse_filter=IGNORE,只有右侧面板自身
## 矩形 mouse_filter=STOP——面板外的像素全部穿透给游戏 UI,浮层开着
## 也能正常操作游戏。面板深色纸面自带独立 Theme,不随游戏主题翻转,
## 强调色(边框/选中/标题)跟随当前主题 primary。
##
## 快照/重置语义: 选中节点装载检查器的同时,快照全部白名单属性原值;
## 「重置节点」把快照原值写回节点并删除该条覆盖(会话内恢复);
## 「重置整屏」只清该屏覆盖表并提示——界面代码下次重建节点后自然回到默认。
##
## 编辑即时生效: 每次控件改动立刻写节点属性(UITuner.apply_prop_to_node,
## 与启动时套覆盖共用同一份映射)+ 记入 UITuner.set_override(仅内存,
## 不落盘);点「保存」才写 ui_overrides.json。
##
## 场景刷新: 树浏览器每 0.5s 轮询 current_scene 变化 + 挂接
## Global.scene_transition_finished,切换界面后自动重建;选中节点被
## 场景代码 free 掉时检查器清空并提示。

const PAPER_BG := Color(0.078, 0.086, 0.11, 0.97)
const PAPER_LINE := Color(1.0, 1.0, 1.0, 0.10)
const TEXT := Color("#EAE4D8")
const TEXT_DIM := Color("#B5AA9A")
const PANEL_WIDTH := 420.0
const PANEL_MARGIN := 12.0
const ROW_LABEL_WIDTH := 96.0
const SCENE_POLL_SECONDS := 0.5

const SIZE_FLAG_OPTIONS := [
	{"label": "填满", "value": Control.SIZE_FILL},
	{"label": "收缩居中", "value": Control.SIZE_SHRINK_CENTER},
	{"label": "收缩尾", "value": Control.SIZE_SHRINK_END},
	{"label": "扩展填充", "value": Control.SIZE_EXPAND_FILL},
]
const ANCHOR_PRESET_OPTIONS := [
	{"label": "满锚", "value": Control.PRESET_FULL_RECT},
	{"label": "顶宽", "value": Control.PRESET_TOP_WIDE},
	{"label": "左宽", "value": Control.PRESET_LEFT_WIDE},
	{"label": "右宽", "value": Control.PRESET_RIGHT_WIDE},
	{"label": "底宽", "value": Control.PRESET_BOTTOM_WIDE},
]

var _panel: PanelContainer
var _tree: Tree
var _filter: LineEdit
var _anon_toggle: CheckButton
var _inspector: VBoxContainer
var _status: Label
var _accent := Color("#E8935C")

var _selected: Control
var _selected_item: TreeItem
var _selected_address: Dictionary = {}
var _snapshot: Dictionary = {}
var _rebuilding := false

var _scene_poll := 0.0
var _last_scene: Node = null

# 拖拽移动(自由子节点)
var _drag_catcher: Control
var _drag_toggle: CheckButton
var _drag_pending := Vector2.ZERO


func _ready() -> void:
	# 面板外完全穿透:根层只做布局容器,不拦截任何鼠标事件。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_refresh_accent()
	_build_ui()
	Global.theme_changed.connect(_on_theme_changed)
	Global.scene_transition_finished.connect(_on_scene_transition_finished, CONNECT_DEFERRED)


func open() -> void:
	visible = true
	_last_scene = get_tree().current_scene
	rebuild_tree()
	_set_status("选中左侧节点编辑;改动即时生效,点「保存」写入 ui_overrides.json")


func close() -> void:
	visible = false
	_end_drag()
	_selected = null
	_selected_address = {}
	_clear_inspector()


# ── 构建 ─────────────────────────────────────────────────────────────

func _build_ui() -> void:
	theme = _build_tool_theme()

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", _paper_style())
	add_child(_panel)
	# 右侧停靠:1280×720 基准,锚定右缘上下拉伸,窗口缩放时跟随。
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -PANEL_WIDTH - PANEL_MARGIN
	_panel.offset_right = -PANEL_MARGIN
	_panel.offset_top = PANEL_MARGIN
	_panel.offset_bottom = -PANEL_MARGIN

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)

	# ── 顶条工具按钮 ──
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 3)
	column.add_child(toolbar)
	_add_toolbar_button(toolbar, "保存", _on_save_pressed)
	_add_toolbar_button(toolbar, "重置节点", _on_reset_node_pressed)
	_add_toolbar_button(toolbar, "重置整屏", _on_reset_screen_pressed)
	_add_toolbar_button(toolbar, "清理失效", _on_prune_pressed)
	_add_toolbar_button(toolbar, "导出", _on_export_pressed)
	_add_toolbar_button(toolbar, "导入", _on_import_pressed)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(spacer)
	_add_toolbar_button(toolbar, "关闭", func() -> void: UITuner.close_overlay())

	# ── 过滤行 ──
	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 6)
	column.add_child(filter_row)
	_filter = LineEdit.new()
	_filter.placeholder_text = "按名字/类型过滤…"
	_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_filter.text_changed.connect(func(_text: String) -> void: rebuild_tree())
	filter_row.add_child(_filter)
	_anon_toggle = CheckButton.new()
	_anon_toggle.text = "匿名"
	_anon_toggle.tooltip_text = "显示 @ 匿名节点(默认折叠隐藏,且永不写入覆盖表)"
	_anon_toggle.toggled.connect(func(_on: bool) -> void: rebuild_tree())
	filter_row.add_child(_anon_toggle)

	# ── 主体两列:左树浏览器 / 右属性检查器 ──
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)
	_tree = Tree.new()
	_tree.hide_root = true
	_tree.custom_minimum_size = Vector2(168, 0)
	_tree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tree.item_selected.connect(_on_tree_selected)
	body.add_child(_tree)
	var inspector_scroll := ScrollContainer.new()
	inspector_scroll.custom_minimum_size = Vector2(212, 0)
	inspector_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(inspector_scroll)
	_inspector = VBoxContainer.new()
	_inspector.add_theme_constant_override("separation", 6)
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspector_scroll.add_child(_inspector)

	# ── 状态行 ──
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(0, 36)
	_status.add_theme_color_override("font_color", TEXT_DIM)
	_status.add_theme_font_size_override("font_size", 11)
	column.add_child(_status)


## 工具面板自带独立 Theme(固定深色),避免游戏主题浅色文字落在深纸面上。
func _build_tool_theme() -> Theme:
	var tool_theme := Theme.new()
	if ThemeMgr.default_font:
		tool_theme.default_font = ThemeMgr.default_font
	tool_theme.default_font_size = 12
	for type_name in ["Label", "Button", "CheckBox", "CheckButton", "LineEdit", "OptionButton", "SpinBox", "Tree"]:
		tool_theme.set_color("font_color", type_name, TEXT)
	tool_theme.set_color("font_hover_color", "Button", Color.WHITE)
	tool_theme.set_color("font_pressed_color", "Button", Color.WHITE)
	tool_theme.set_color("font_placeholder_color", "LineEdit", TEXT_DIM)
	tool_theme.set_color("font_uneditable_color", "LineEdit", TEXT_DIM)
	tool_theme.set_color("font_selected_color", "Tree", Color.WHITE)
	tool_theme.set_color("guide_color", "Tree", Color(1, 1, 1, 0.05))
	tool_theme.set_stylebox("panel", "Tree", _flat(Color(1, 1, 1, 0.04), PAPER_LINE, 8, 4, 4))
	var selected_style := _flat(Color(_accent, 0.35), Color(_accent, 0.6), 4, 2, 2)
	tool_theme.set_stylebox("selected", "Tree", selected_style)
	tool_theme.set_stylebox("selected_focus", "Tree", selected_style)
	tool_theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	tool_theme.set_stylebox("focus", "CheckBox", StyleBoxEmpty.new())
	tool_theme.set_stylebox("focus", "CheckButton", StyleBoxEmpty.new())
	var line := _flat(Color(1, 1, 1, 0.07), PAPER_LINE, 7, 8, 4)
	tool_theme.set_stylebox("normal", "LineEdit", line)
	tool_theme.set_stylebox("focus", "LineEdit", _flat(Color(1, 1, 1, 0.07), _accent, 7, 8, 4))
	tool_theme.set_stylebox("normal", "Button", _flat(Color(1, 1, 1, 0.08), PAPER_LINE, 7, 10, 4))
	tool_theme.set_stylebox("hover", "Button", _flat(Color(_accent, 0.25), Color(_accent, 0.5), 7, 10, 4))
	tool_theme.set_stylebox("pressed", "Button", _flat(Color(_accent, 0.4), _accent, 7, 10, 4))
	tool_theme.set_stylebox("disabled", "Button", _flat(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 7, 10, 4))
	tool_theme.set_stylebox("normal", "OptionButton", _flat(Color(1, 1, 1, 0.07), PAPER_LINE, 6, 8, 4))
	tool_theme.set_stylebox("hover", "OptionButton", _flat(Color(_accent, 0.25), Color(_accent, 0.5), 6, 8, 4))
	tool_theme.set_stylebox("pressed", "OptionButton", _flat(Color(_accent, 0.4), _accent, 6, 8, 4))
	tool_theme.set_stylebox("focus", "OptionButton", StyleBoxEmpty.new())
	return tool_theme


func _flat(bg: Color, border: Color, radius: int, margin_x: int, margin_y: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = margin_x
	style.content_margin_right = margin_x
	style.content_margin_top = margin_y
	style.content_margin_bottom = margin_y
	return style


func _paper_style() -> StyleBoxFlat:
	# 深色纸面 + 左缘 1px 主题强调色描边 + 圆角 12。
	var style := StyleBoxFlat.new()
	style.bg_color = PAPER_BG
	style.border_color = _accent
	style.border_width_left = 1
	style.set_corner_radius_all(12)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style


func _add_toolbar_button(parent: Control, text: String, handler: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 12)
	button.pressed.connect(handler, CONNECT_DEFERRED)
	parent.add_child(button)


func _refresh_accent() -> void:
	var data := ThemeMgr.get_current_theme_data()
	var primary: Variant = data.get("primary", "#E8935C")
	_accent = Color(str(primary))


# ── 树浏览器 ─────────────────────────────────────────────────────────

## 根 = 当前场景根,递归列 Control 子树;@ 匿名节点默认折叠隐藏。
func rebuild_tree() -> void:
	_rebuilding = true
	_tree.clear()
	_selected_item = null
	var scene := get_tree().current_scene
	_last_scene = scene
	if scene == null:
		_rebuilding = false
		_set_status("当前场景为空,没有可浏览的节点")
		return
	var filter := _filter.text.strip_edges().to_lower()
	var root_item := _tree.create_item()
	root_item.set_text(0, "%s (%s)" % [String(scene.name), _short_class(scene)])
	root_item.set_metadata(0, scene)
	if scene is Control and scene == _selected:
		_selected_item = root_item
	_fill_tree(root_item, scene, filter)
	if _selected_item != null and is_instance_valid(_selected_item):
		# 只恢复高亮,不重触发装载(检查器保持原快照)。
		_selected_item.select(0)
	_rebuilding = false


func _fill_tree(parent_item: TreeItem, parent_node: Node, filter: String) -> void:
	for child in parent_node.get_children():
		if not (child is Control):
			continue
		var node_name := String(child.name)
		var is_anon := node_name.begins_with("@")
		if is_anon and not _anon_toggle.button_pressed:
			continue
		if not filter.is_empty() and not _subtree_matches(child, filter):
			continue
		var item := parent_item.create_child()
		item.set_text(0, "%s (%s)" % [node_name, _short_class(child)])
		item.set_metadata(0, child)
		# 匿名节点默认折叠;过滤搜索时展开便于定位。
		item.collapsed = is_anon and filter.is_empty()
		if child == _selected:
			_selected_item = item
		_fill_tree(item, child, filter)


func _subtree_matches(node: Node, filter: String) -> bool:
	var node_name := String(node.name).to_lower()
	var type_name := _short_class(node).to_lower()
	if node_name.contains(filter) or type_name.contains(filter):
		return true
	for child in node.get_children():
		if child is Control and _subtree_matches(child, filter):
			return true
	return false


func _short_class(node: Node) -> String:
	var type_name := node.get_class()
	# 常见容器短名,让树行更紧凑。
	return type_name.trim_suffix("Container") if type_name.ends_with("Container") else type_name


func _on_tree_selected() -> void:
	if _rebuilding:
		return
	var item := _tree.get_selected()
	if item == null:
		return
	var node_variant: Variant = item.get_metadata(0)
	if not (node_variant is Control):
		return
	_load_inspector(node_variant)


# ── 属性检查器 ───────────────────────────────────────────────────────

func _load_inspector(node: Control) -> void:
	_selected = node
	_selected_address = UITuner.address_of(node)
	# 选中快照:装载时先记录全部适用白名单属性的原值(重置节点用)。
	_snapshot.clear()
	for prop in _applicable_props(node):
		_snapshot[prop] = UITuner.read_prop(node, prop)
	_clear_inspector()
	var title := Label.new()
	title.text = "%s — %s" % [String(node.name), _short_class(node)]
	title.add_theme_color_override("font_color", _accent)
	title.add_theme_font_size_override("font_size", 13)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_inspector.add_child(title)
	if _selected_address.is_empty():
		_set_status("该节点寻址不稳定(匿名/游离):编辑仅本次会话生效,不会写入覆盖表")
	else:
		_set_status("编辑 %s(%s/%s)" % [String(node.name), str(_selected_address["screen"]), str(_selected_address["path"])])

	_add_visible_row(node)
	_add_alpha_row(node)
	_add_self_modulate_row(node)
	_add_min_size_row(node)
	if node.get_parent() is Container:
		_add_flag_row("size_flags_h", node.size_flags_horizontal)
		_add_flag_row("size_flags_v", node.size_flags_vertical)
	if _supports_font_size(node):
		_add_font_size_row(node)
	if node is Label or node is Button:
		_add_font_color_row(node)
	_add_tooltip_row(node)
	if not (node.get_parent() is Container):
		_add_anchor_row(node)
		_add_offset_rows(node)
		_add_step_buttons(node)
		_add_drag_row()


## 该节点适用的白名单属性(检查器行集合 = 快照集合,共用一份)。
func _applicable_props(node: Control) -> Array[String]:
	var props: Array[String] = [
		"visible", "modulate_alpha", "self_modulate", "custom_minimum_size",
	]
	if node.get_parent() is Container:
		props.append("size_flags_h")
		props.append("size_flags_v")
	if _supports_font_size(node):
		props.append("font_size")
	if node is Label or node is Button:
		props.append("font_color")
	props.append("tooltip_text")
	if not (node.get_parent() is Container):
		props.append("anchor_preset")
		props.append("offset_left")
		props.append("offset_top")
		props.append("offset_right")
		props.append("offset_bottom")
	return props


func _supports_font_size(node: Control) -> bool:
	return node is Label or node is Button or node is LineEdit or node.has_theme_font_size_override("font_size")


## 编辑统一入口:立刻写节点 + 记入覆盖表(不落盘)。
func _edit(prop: String, value: Variant) -> void:
	if _selected == null or not is_instance_valid(_selected):
		return
	if not UITuner.apply_prop_to_node(_selected, prop, value):
		_set_status("%s 写入失败(该键不适用于此节点类型)" % prop)
		return
	if _selected_address.is_empty():
		return
	UITuner.set_override(str(_selected_address["screen"]), str(_selected_address["path"]), {prop: value})


func _add_row(label_text: String, editor: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(ROW_LABEL_WIDTH, 0)
	label.add_theme_color_override("font_color", TEXT_DIM)
	row.add_child(label)
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(editor)
	_inspector.add_child(row)


func _add_visible_row(node: Control) -> void:
	var check := CheckBox.new()
	check.text = "显示"
	check.button_pressed = node.visible
	check.toggled.connect(func(on: bool) -> void: _edit("visible", on))
	_add_row("visible", check)


func _add_alpha_row(node: Control) -> void:
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = node.modulate.a
	slider.custom_minimum_size = Vector2(0, 20)
	slider.value_changed.connect(func(value: float) -> void: _edit("modulate_alpha", value))
	_add_row("modulate_alpha", slider)


func _add_self_modulate_row(node: Control) -> void:
	var picker := ColorPickerButton.new()
	picker.custom_minimum_size = Vector2(0, 24)
	picker.color = node.self_modulate
	picker.color_changed.connect(func(color: Color) -> void: _edit("self_modulate", "#" + color.to_html(true)))
	_add_row("self_modulate", picker)


func _add_min_size_row(node: Control) -> void:
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 4)
	var x_spin := _make_spin(0.0, 2000.0, 1.0, node.custom_minimum_size.x, 62)
	var y_spin := _make_spin(0.0, 2000.0, 1.0, node.custom_minimum_size.y, 62)
	pair.add_child(_make_tiny_label("宽"))
	pair.add_child(x_spin)
	pair.add_child(_make_tiny_label("高"))
	pair.add_child(y_spin)
	var commit := func(_value: float) -> void:
		_edit("custom_minimum_size", {"x": x_spin.value, "y": y_spin.value})
	x_spin.value_changed.connect(commit)
	y_spin.value_changed.connect(commit)
	_add_row("min_size", pair)


func _add_flag_row(prop: String, current_flags: int) -> void:
	var option := OptionButton.new()
	var selected_index := 0
	for index in SIZE_FLAG_OPTIONS.size():
		var entry: Dictionary = SIZE_FLAG_OPTIONS[index]
		option.add_item(str(entry["label"]))
		if int(entry["value"]) == current_flags:
			selected_index = index
	option.select(selected_index)
	option.item_selected.connect(func(index: int) -> void:
		_edit(prop, int(SIZE_FLAG_OPTIONS[index]["value"]))
	)
	_add_row(prop, option)


func _add_font_size_row(node: Control) -> void:
	var spin := _make_spin(8.0, 72.0, 1.0, float(node.get_theme_font_size("font_size")), 70)
	spin.value_changed.connect(func(value: float) -> void: _edit("font_size", int(value)))
	_add_row("font_size", spin)


func _add_font_color_row(node: Control) -> void:
	var picker := ColorPickerButton.new()
	picker.custom_minimum_size = Vector2(0, 24)
	picker.color = node.get_theme_color("font_color")
	picker.color_changed.connect(func(color: Color) -> void: _edit("font_color", "#" + color.to_html(true)))
	_add_row("font_color", picker)


func _add_tooltip_row(node: Control) -> void:
	var line := LineEdit.new()
	line.placeholder_text = "悬停提示文本"
	line.text = node.tooltip_text
	line.text_changed.connect(func(text: String) -> void: _edit("tooltip_text", text))
	_add_row("tooltip_text", line)


func _add_anchor_row(node: Control) -> void:
	var option := OptionButton.new()
	var current_preset: int = UITuner.read_prop(node, "anchor_preset")
	var selected_index := ANCHOR_PRESET_OPTIONS.size()  # 默认「自定义」
	for index in ANCHOR_PRESET_OPTIONS.size():
		var entry: Dictionary = ANCHOR_PRESET_OPTIONS[index]
		option.add_item(str(entry["label"]))
		if int(entry["value"]) == current_preset:
			selected_index = index
	option.add_item("自定义")
	option.select(selected_index)
	option.item_selected.connect(func(index: int) -> void:
		# 「自定义」= 不写锚点,只保留 offset 微调。
		if index < ANCHOR_PRESET_OPTIONS.size():
			_edit("anchor_preset", int(ANCHOR_PRESET_OPTIONS[index]["value"]))
	)
	_add_row("anchor_preset", option)


func _add_offset_rows(node: Control) -> void:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	_add_offset_spin(grid, node, "offset_left", "左")
	_add_offset_spin(grid, node, "offset_top", "上")
	_add_offset_spin(grid, node, "offset_right", "右")
	_add_offset_spin(grid, node, "offset_bottom", "下")
	_add_row("offsets", grid)


func _add_offset_spin(parent: Control, node: Control, prop: String, axis_label: String) -> void:
	var spin := _make_spin(-2000.0, 2000.0, 1.0, node.get(prop), 64)
	spin.value_changed.connect(func(value: float) -> void: _edit(prop, value))
	parent.add_child(_make_tiny_label(axis_label))
	parent.add_child(spin)


func _add_step_buttons(node: Control) -> void:
	# ←→↑↓ 平移步进:单击 ±1,按住 Shift 单击 ±10(平移同时动两条边,保持尺寸)。
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.add_child(_make_tiny_label("步进"))
	var step_specs := [
		{"label": "←", "dx": -1.0, "dy": 0.0},
		{"label": "→", "dx": 1.0, "dy": 0.0},
		{"label": "↑", "dx": 0.0, "dy": -1.0},
		{"label": "↓", "dx": 0.0, "dy": 1.0},
	]
	for spec_variant in step_specs:
		var spec: Dictionary = spec_variant
		var button := Button.new()
		button.text = str(spec["label"])
		button.custom_minimum_size = Vector2(30, 0)
		button.pressed.connect(func() -> void:
			var step := 10.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0
			_step_offsets(float(spec["dx"]) * step, float(spec["dy"]) * step)
		, CONNECT_DEFERRED)
		row.add_child(button)
	_add_row("move", row)


func _step_offsets(dx: float, dy: float) -> void:
	if _selected == null or not is_instance_valid(_selected):
		return
	if dx != 0.0:
		_edit("offset_left", _selected.offset_left + dx)
		_edit("offset_right", _selected.offset_right + dx)
	if dy != 0.0:
		_edit("offset_top", _selected.offset_top + dy)
		_edit("offset_bottom", _selected.offset_bottom + dy)


func _add_drag_row() -> void:
	_drag_toggle = CheckButton.new()
	_drag_toggle.text = "拖拽移动(在节点矩形上按住拖动)"
	_drag_toggle.toggled.connect(func(on: bool) -> void: _set_drag_enabled(on))
	_add_row("drag", _drag_toggle)


# ── 拖拽移动(自由子节点)──────────────────────────────────────────────

func _set_drag_enabled(enabled: bool) -> void:
	if not enabled:
		_end_drag()
		return
	if _selected == null or not is_instance_valid(_selected):
		_set_status("先在左侧选中一个节点")
		_uncheck_drag_toggle()
		return
	if _selected.get_parent() is Container:
		_set_status("容器子节点由布局控制,不支持拖拽移动")
		_uncheck_drag_toggle()
		return
	_end_drag()
	_drag_catcher = Control.new()
	_drag_catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	_drag_catcher.gui_input.connect(_on_drag_input)
	add_child(_drag_catcher)
	_update_drag_catcher_rect()


func _uncheck_drag_toggle() -> void:
	if _drag_toggle != null and is_instance_valid(_drag_toggle):
		_drag_toggle.set_pressed_no_signal(false)


func _end_drag() -> void:
	if _drag_catcher != null and is_instance_valid(_drag_catcher):
		_drag_catcher.queue_free()
	_drag_catcher = null
	_drag_pending = Vector2.ZERO
	_uncheck_drag_toggle()


func _update_drag_catcher_rect() -> void:
	if _selected == null or not is_instance_valid(_selected):
		_end_drag()
		return
	if _drag_catcher == null or not is_instance_valid(_drag_catcher):
		return
	# CanvasLayer(层 100)恒等变换下,层内坐标 = 视口坐标 = 游戏 UI 全局坐标。
	var rect := _selected.get_global_rect()
	_drag_catcher.global_position = rect.position
	_drag_catcher.size = rect.size


func _on_drag_input(event: InputEvent) -> void:
	# 只累积增量;写属性统一在 _process 每帧一次(防抖:拖拽中每帧只写一次)。
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_drag_pending += (event as InputEventMouseMotion).relative


func _apply_drag_delta(delta_pos: Vector2) -> void:
	if _selected == null or not is_instance_valid(_selected):
		return
	# 锚点保持,拖动增量写 offset_left/top(规范约定)。
	if delta_pos.x != 0.0:
		_edit("offset_left", _selected.offset_left + delta_pos.x)
	if delta_pos.y != 0.0:
		_edit("offset_top", _selected.offset_top + delta_pos.y)


# ── 每帧维护 ─────────────────────────────────────────────────────────

func _process(delta: float) -> void:
	if not visible:
		return
	# 拖拽:捕捉矩形每帧跟随节点;累积增量每帧只写一次。
	if _drag_catcher != null and is_instance_valid(_drag_catcher):
		_update_drag_catcher_rect()
		if _drag_pending != Vector2.ZERO:
			var delta_pos := _drag_pending
			_drag_pending = Vector2.ZERO
			_apply_drag_delta(delta_pos)
	# 选中节点被场景代码 free 掉 → 清空检查器并提示。
	if _selected != null and not is_instance_valid(_selected):
		_selected = null
		_selected_address = {}
		_clear_inspector()
		_set_status("选中节点已被场景重建,请重新在左侧选择")
	# 场景切换轮询(兜底 scene_transition_finished 之外的换景路径)。
	_scene_poll += delta
	if _scene_poll >= SCENE_POLL_SECONDS:
		_scene_poll = 0.0
		if get_tree().current_scene != _last_scene:
			rebuild_tree()


# ── 顶条动作 ─────────────────────────────────────────────────────────

func _on_save_pressed() -> void:
	if UITuner.save_store():
		_set_status("已保存 %d 条覆盖到 ui_overrides.json" % UITuner.override_count())
	else:
		_set_status("保存失败:%s" % UITuner.last_store_error())


func _on_reset_node_pressed() -> void:
	if _selected == null or not is_instance_valid(_selected):
		_set_status("先在左侧选中一个节点")
		return
	# 会话快照原值写回;快照值为 null 表示该属性原本没有 override → 移除。
	for prop in _snapshot:
		UITuner.apply_prop_to_node(_selected, prop, _snapshot[prop])
	if not _selected_address.is_empty():
		UITuner.reset_node(str(_selected_address["screen"]), str(_selected_address["path"]))
	_set_status("已恢复该节点的会话快照,覆盖条目已删除")
	_load_inspector(_selected)


func _on_reset_screen_pressed() -> void:
	var screen_id := ""
	if _selected != null and is_instance_valid(_selected) and not _selected_address.is_empty():
		screen_id = str(_selected_address["screen"])
	elif get_tree().current_scene != null:
		screen_id = String(get_tree().current_scene.name)
	if screen_id.is_empty():
		_set_status("当前没有可重置的屏幕")
		return
	UITuner.reset_screen(screen_id)
	_set_status("已清空「%s」的全部覆盖;重新进入该界面后恢复默认" % screen_id)


func _on_prune_pressed() -> void:
	var removed: int = UITuner.prune_invalid()
	_set_status("清理了 %d 条失效覆盖" % removed)


func _on_export_pressed() -> void:
	if UITuner.export_store():
		_set_status("已导出(路径见控制台): ui_overrides_export.json")
	else:
		_set_status("导出失败:%s" % UITuner.last_store_error())


func _on_import_pressed() -> void:
	var count: int = UITuner.import_store()
	if count >= 0:
		_set_status("已导入 %d 条覆盖(会话内生效;点「保存」写盘)" % count)
		rebuild_tree()
	else:
		_set_status("导入失败:%s" % UITuner.last_store_error())


# ── 小工具 ───────────────────────────────────────────────────────────

func _make_spin(minimum: float, maximum: float, step: float, value: float, width: float) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = step
	spin.value = value
	spin.custom_minimum_size = Vector2(width, 0)
	return spin


func _make_tiny_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", TEXT_DIM)
	return label


func _clear_inspector() -> void:
	for child in _inspector.get_children():
		_inspector.remove_child(child)
		child.queue_free()
	_end_drag()


func _set_status(text: String) -> void:
	if _status != null and is_instance_valid(_status):
		_status.text = text


# ── 外部事件 ─────────────────────────────────────────────────────────

func _on_theme_changed(_theme_data: Dictionary) -> void:
	_refresh_accent()
	if _panel != null and is_instance_valid(_panel):
		var style := _panel.get_theme_stylebox("panel") as StyleBoxFlat
		if style != null:
			style.border_color = _accent


func _on_scene_transition_finished() -> void:
	if visible:
		rebuild_tree()
