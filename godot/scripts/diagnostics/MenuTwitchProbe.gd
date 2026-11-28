extends Node

## 主菜单按钮「抽动」取证探针:采样按钮 scale/rect 的时间序列,
## 用数据逮同属性双 tween 打架,不依赖截图与肉眼。
## 三段式:①待机采样(规则脉动应平滑、rect 应纹丝不动)
##        ②悬停进入采样 ③悬停退出采样(重点:恢复浮动与回位 tween 是否互殴)
## 跑法(须带窗口,autoload 全载):
##   Godot_v4.7-stable_win64_console.exe --path godot res://scripts/diagnostics/MenuTwitchProbe.tscn

const MENU_SCENE := preload("res://scenes/MainMenu/MainMenu.tscn")
const SETTLE_SECONDS := 2.8
const IDLE_SECONDS := 3.0
const HOVER_SECONDS := 0.4
const EXIT_SECONDS := 1.6
## 阈值口径:待机脉动理论速率 ≈0.0001/帧;悬停回位 0.24s 走 0.05 ≈0.004/帧。
## 单帧跳变超过 0.006 只可能是 tween 抢写,不是任何一段合法曲线。
const SNAP_SCALE_DELTA := 0.006
const IDLE_SCALE_DELTA := 0.0025

var _menu: Node
var _buttons: Array[Button] = []
var _events: Array[String] = []


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("MENU_TWITCH probe boot")
	# 看门狗:32 秒无论如何强制退场,不留挂死窗口。
	# 用 SceneTree 计时器而非 tween——协程若中途报错,tween 可能陪葬,计时器不会。
	get_tree().create_timer(32.0).timeout.connect(func():
		print("MENU_TWITCH watchdog forced quit(探针未在时限内走完)")
		get_tree().quit(3)
	)
	if DisplayServer.get_name() == "headless":
		printerr("MENU_TWITCH_PROBE headless unsupported(需要完整输入区域)")
		get_tree().quit(2)
		return
	_menu = MENU_SCENE.instantiate()
	get_tree().root.add_child(_menu)
	print("MENU_TWITCH menu added")
	# 信号时间线:主题/存档/字号事件若在采样期触发,记入 _events。
	Global.theme_changed.connect(func(_data): _events.append("theme_changed"))
	Global.save_catalog_changed.connect(func(): _events.append("save_catalog_changed"))
	Global.font_size_changed.connect(func(_size): _events.append("font_size_changed"))
	await get_tree().create_timer(SETTLE_SECONDS).timeout
	print("MENU_TWITCH settle done")
	# 坑备忘:类型化变量接 get() 不能写 "or null"——GDScript 的 or 在类型化
	# 赋值下按 bool 求值;必须显式判型。
	var column_variant = _menu.get("_right_column")
	var column: Control = column_variant if column_variant is Control else null
	if column == null:
		printerr("MENU_TWITCH_PROBE 找不到右列")
		get_tree().quit(2)
		return
	for child in column.get_children():
		if child is Button:
			_buttons.append(child)
	if _buttons.is_empty():
		printerr("MENU_TWITCH_PROBE 右列无按钮")
		get_tree().quit(2)
		return
	print("MENU_TWITCH probe start buttons=", _buttons.size())
	var idle := await _sample(IDLE_SECONDS)
	_analyze_idle(idle)
	# 取一枚次按钮(不是主按钮——主按钮还有 UIBREATH 参与,先验最纯粹的路径)。
	var target: Button = _buttons[_buttons.size() - 2] if _buttons.size() >= 2 else _buttons[0]
	print("MENU_TWITCH hover target=", target.name)
	_menu.call("_scale_button", target, 1.05)
	var hover := await _sample(HOVER_SECONDS)
	_menu.call("_scale_button", target, 1.0)
	var exit_samples := await _sample(EXIT_SECONDS)
	_analyze_exit(target, hover, exit_samples)
	var event_line := "none" if _events.is_empty() else "|".join(_events)
	print("MENU_TWITCH events=", event_line)
	print("MENU_TWITCH_PROBE done")
	get_tree().quit(0)


func _sample(seconds: float) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	var elapsed := 0.0
	while elapsed < seconds:
		await get_tree().process_frame
		elapsed += get_process_delta_time()
		var frame: Dictionary = {"t": snappedf(elapsed, 0.001), "scale": {}, "rect": {}}
		for button in _buttons:
			frame["scale"][button.name] = snappedf(button.scale.x, 0.0001)
			# 量 position(父容器内的布局真值)而非 global_position——后者会被
			# scale 绕 pivot 的视觉位移污染,脉动时每帧漂 ±2px,全是假警报。
			frame["rect"][button.name] = [
				snappedf(button.position.x, 0.01),
				snappedf(button.position.y, 0.01),
				snappedf(button.size.x, 0.01),
			]
		records.append(frame)
	return records


func _analyze_idle(records: Array[Dictionary]) -> void:
	var anomalies := 0
	for index in range(1, records.size()):
		var prev: Dictionary = records[index - 1]
		var curr: Dictionary = records[index]
		for button in _buttons:
			var key := button.name
			var delta_scale := absf(
				float(curr["scale"][key]) - float(prev["scale"][key])
			)
			if delta_scale > IDLE_SCALE_DELTA:
				anomalies += 1
				print(
					"MENU_TWITCH idle-snap ", key, " t=", curr["t"],
					" dScale=", snappedf(delta_scale, 0.0001)
				)
			var rect_prev: Array = prev["rect"][key]
			var rect_curr: Array = curr["rect"][key]
			for slot in 3:
				if absf(float(rect_curr[slot]) - float(rect_prev[slot])) > 0.005:
					anomalies += 1
					print("MENU_TWITCH idle-rect ", key, " slot=", slot, " t=", curr["t"])
	print("MENU_TWITCH idle frames=", records.size(), " anomalies=", anomalies)


func _analyze_exit(target: Button, hover: Array[Dictionary], exit_samples: Array[Dictionary]) -> void:
	var key := target.name
	var snaps := 0
	var previous := 1.05
	if not hover.is_empty():
		previous = float(hover[hover.size() - 1]["scale"][key])
	print("MENU_TWITCH exit curve(t:scale) 每4帧一点:")
	var line := ""
	var count := 0
	for frame in exit_samples:
		var value := float(frame["scale"][key])
		var delta := absf(value - previous)
		if delta > SNAP_SCALE_DELTA:
			snaps += 1
			print(
				"MENU_TWITCH SNAP t=", frame["t"], " scale=", value,
				" dScale=", snappedf(delta, 0.0001)
			)
		previous = value
		if count % 4 == 0:
			line += "(%s:%s) " % [str(frame["t"]), str(frame["scale"][key])]
		count += 1
	print("MENU_TWITCH exit sampled=", line)
	print("MENU_TWITCH exit snaps=", snaps, " 阈值=单帧 dScale>", SNAP_SCALE_DELTA)
