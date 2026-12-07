extends SceneTree

## 角色工坊回归检查：所有已注册角色都可选择，实际立绘与选择一致，
## 换角色后保留表情，非法角色不改变预览。通过按钮触发完整切换链路。
## headless 下 Live2D 不可用，覆盖无本地模型时的 PortraitRig2D 回退路径。

var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var model := root.get_node_or_null("Global")
	_expect(model != null, "Global autoload 未注册")
	if model == null:
		_finish()
		return
	var constants: Dictionary = (model.get_script() as GDScript).get_script_constant_map()
	var role_data: Dictionary = constants.get("ROLES", {})
	_expect(role_data.has("xixi"), "角色表应包含汐汐")
	var tuner := root.get_node_or_null("UITuner")
	if tuner != null:
		tuner.set("suppress", true)

	var scene := load("res://scenes/CharacterStudio/CharacterStudio.tscn") as PackedScene
	_expect(scene != null, "CharacterStudio 场景无法加载")
	if scene == null:
		_finish()
		return
	var studio := scene.instantiate() as Control
	_expect(studio != null, "CharacterStudio 根节点应为 Control")
	if studio == null:
		_finish()
		return
	root.add_child(studio)
	await process_frame
	await process_frame

	var swatch_map: Dictionary = studio.get("_swatch_buttons")
	_expect(swatch_map.size() == 7, "表情盘应有 7 个语义表情")
	var role_map: Dictionary = studio.get("_role_buttons")
	_expect(role_map.size() == role_data.size(), "角色按钮应覆盖完整角色表")
	var rig_holder: Control = studio.get("_rig_holder")
	_expect(
		rig_holder != null and rig_holder.get_child_count() == 1,
		"预览台挂架应有且只有一个立绘"
	)
	var rig: Control = studio.get("_rig")
	_expect(is_instance_valid(rig) and rig.is_inside_tree(), "立绘未入树")
	if not is_instance_valid(rig):
		_finish(studio)
		return
	_expect(str(rig.get("role_id")) == str(studio.get("_current_role")), "初始立绘角色不匹配")

	# 七个语义表情通过工坊入口应用，验证实际立绘表现。
	for expression in ["neutral", "happy", "worried", "angry", "shy", "tired", "thinking"]:
		studio.call("_apply_expression", expression)
		_expect(str(rig.call("get_expression")) == expression, "表情 %s 未生效" % expression)
	studio.call("_apply_expression", "happy")

	for role_variant in role_data:
		var role_id := str(role_variant)
		var role_definition: Dictionary = role_data[role_id]
		var button: Button = role_map.get(role_id)
		_expect(button != null, "角色 %s 缺少选择按钮" % role_id)
		if button == null:
			continue
		_expect(button.text == str(role_definition.get("name", role_id)), "角色 %s 名称不匹配" % role_id)
		var previous_rig_id := rig.get_instance_id()
		button.pressed.emit()
		await process_frame
		await process_frame
		rig = studio.get("_rig")
		_expect(is_instance_valid(rig) and rig.is_inside_tree(), "角色 %s 的立绘未入树" % role_id)
		if not is_instance_valid(rig):
			_finish(studio)
			return
		_expect(rig.get_instance_id() != previous_rig_id, "角色 %s 切换后立绘未重建" % role_id)
		_expect(rig_holder.get_child_count() == 1, "角色 %s 切换后旧立绘未释放" % role_id)
		_expect(str(studio.get("_current_role")) == role_id, "角色 %s 的选择状态未更新" % role_id)
		_expect(str(rig.get("role_id")) == role_id, "角色 %s 未绑定到实际立绘" % role_id)
		var summary: Dictionary = rig.call("get_manifest_summary")
		_expect(str(summary.get("role_id", "")) == role_id, "角色 %s 的立绘清单不匹配" % role_id)
		_expect(str(rig.call("get_expression")) == "happy", "角色 %s 切换后表情未保留" % role_id)
		for other_variant in role_map:
			var other_role := str(other_variant)
			var other_button: Button = role_map[other_role]
			_expect(other_button.button_pressed == (other_role == role_id), "角色 %s 的按钮选中状态错误" % other_role)

	# 无效角色不能替换当前立绘或清空当前选择。
	var current_role := str(studio.get("_current_role"))
	var current_rig_id := rig.get_instance_id()
	studio.call("_set_role", "unknown-role")
	_expect(str(studio.get("_current_role")) == current_role, "非法角色改变了当前选择")
	var unchanged_rig: Control = studio.get("_rig")
	_expect(unchanged_rig.get_instance_id() == current_rig_id, "非法角色重建了立绘")

	rig.call("speak", "测试一句话。", 2.0)
	rig.call("set_thinking", true)
	await process_frame
	rig.call("set_thinking", false)
	var info: Label = studio.get("_info_label")
	_expect(info != null and not info.text.is_empty(), "后端信息面板为空")
	_finish(studio)


func _finish(studio: Node = null) -> void:
	if is_instance_valid(studio):
		studio.queue_free()
	if _failures.is_empty():
		print("CHARACTER_STUDIO_CHECK=PASS")
		quit(0)
		return
	for failure in _failures:
		printerr("CHARACTER_STUDIO_CHECK failure=", failure)
	quit(1)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failures.append(message)
