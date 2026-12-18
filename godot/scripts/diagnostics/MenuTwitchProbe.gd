extends Node

## 主菜单按钮「抽动」取证探针 v2(动效减法契约,2026-11-28):
## 三段采样按钮 scale/布局 rect 的时间序列,用数据说话,不靠肉眼。
##   ①待机:scale 必须恒 1.0(悬停零几何+待机脉动退役后的硬契约),
##     布局 rect 纹丝不动;
##   ②按压果冻:压扁→回正曲线平滑,单帧跳变超果冻速率判 SNAP;
##   ③信号时间线:主题/存档/字号事件若在采样期触发,记入。
## 跑法(须带窗口,autoload 全载):
##   Godot_v4.7-stable_win64_console.exe --path godot --log-file <路径> res://scripts/diagnostics/MenuTwitchProbe.tscn
## 坑备忘:①量 position 而非 global_position(scale 绕 pivot 会污染后者);
## ②类型化变量接 get() 不能写 "or null";③grep 管道会缓冲到退出才吐。

const MENU_SCENE := preload("res://scenes/MainMenu/MainMenu.tscn")
const SETTLE_SECONDS := 2.8
const IDLE_SECONDS := 3.0
const PRESS_SECONDS := 1.0
## 阈值口径:待机零几何=scale 恒 1.0,任何偏离都算违约;
## 按压合法速率:1.0→0.95 走 0.07s ≈0.011/帧(60fps),单帧 >0.02 只可能是 tween 抢写。
const PRESS_SNAP_DELTA := 0.02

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
	var column_variant = _menu.get("_index")
	var column: Control = column_variant if column_variant is Control else null
	if column == null:
		printerr("MENU_TWITCH_PROBE 找不到菜单目录")
		get_tree().quit(2)
		return
	for child in column.find_children("*","Button",true,false):
		if child is Button and child.is_visible_in_tree():
			_buttons.append(child)
	if _buttons.is_empty():
		printerr("MENU_TWITCH_PROBE 菜单目录无按钮")
		get_tree().quit(2)
		return
	print("MENU_TWITCH probe start buttons=", _buttons.size())
	var idle := await _sample(IDLE_SECONDS)
	_analyze_idle(idle)
	# 取一枚次按钮验按压果冻(主按钮还有 UIBREATH 参与,先验最纯粹的路径)。
	var target: Button = _buttons[_buttons.size() - 2] if _buttons.size() >= 2 else _buttons[0]
	print("MENU_TWITCH press target=", target.name)
	_menu.call("_press_bounce", target)
	var press := await _sample(PRESS_SECONDS)
	_analyze_press(target, press)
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
	for index in range(records.size()):
		var curr: Dictionary = records[index]
		for button in _buttons:
			var key := button.name
			# 动效减法契约:待机 scale 恒 1.0——任何呼吸/脉动残留都算违约。
			if absf(float(curr["scale"][key]) - 1.0) > 0.0005:
				anomalies += 1
				print(
					"MENU_TWITCH idle-scale ", key, " t=", curr["t"],
					" scale=", curr["scale"][key], "(应为 1.0)"
				)
			# 布局 rect 纹丝不动。
			if index > 0:
				var prev: Dictionary = records[index - 1]
				var rect_prev: Array = prev["rect"][key]
				var rect_curr: Array = curr["rect"][key]
				for slot in 3:
					if absf(float(rect_curr[slot]) - float(rect_prev[slot])) > 0.005:
						anomalies += 1
						print("MENU_TWITCH idle-rect ", key, " slot=", slot, " t=", curr["t"])
	print("MENU_TWITCH idle frames=", records.size(), " anomalies=", anomalies)


func _analyze_press(target: Button, records: Array[Dictionary]) -> void:
	var key := target.name
	var snaps := 0
	var previous := 1.0
	var line := ""
	var count := 0
	for frame in records:
		var value := float(frame["scale"][key])
		var delta := absf(value - previous)
		if delta > PRESS_SNAP_DELTA:
			snaps += 1
			print(
				"MENU_TWITCH SNAP t=", frame["t"], " scale=", value,
				" dScale=", snappedf(delta, 0.0001)
			)
		previous = value
		if count % 4 == 0:
			line += "(%s:%s) " % [str(frame["t"]), str(frame["scale"][key])]
		count += 1
	var settled := absf(float(records[records.size() - 1]["scale"][key]) - 1.0) < 0.0005
	print("MENU_TWITCH press curve=", line)
	print(
		"MENU_TWITCH press snaps=", snaps,
		" settled=", settled, "(阈值单帧 dScale>", PRESS_SNAP_DELTA, ")"
	)
