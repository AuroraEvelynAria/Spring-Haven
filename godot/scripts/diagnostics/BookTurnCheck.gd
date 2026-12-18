extends SceneTree

## 需要真实渲染器。用四色跨页检查纸的正反面、底页、书脊和落页，不保存截图。
var book
var sheet := Control.new()
var checks := 0
var failed := 0
const OLD := [Color.RED,Color.YELLOW]
const NEW := [Color.BLUE,Color.GREEN]


func _initialize() -> void:
	if DisplayServer.get_name()=="headless" or not "--isolated-book-check" in OS.get_cmdline_user_args() or FileAccess.file_exists("user://settings.cfg"):
		printerr("Use a renderer, empty test profile and -- --isolated-book-check")
		quit(2)
		return
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)


func _spread(fold: float, palette: Array) -> void:
	for i in 2:
		var half := sheet.get_child(i) as ColorRect
		half.color = palette[i]
		half.anchor_left = 0.0 if i==0 else fold
		half.anchor_right = fold if i==0 else 1.0


func _pixel(image: Image, x: float, expected: Color, label: String) -> void:
	var pixel := image.get_pixel(int(x*image.get_width()),int(0.48*image.get_height()))
	var rgb := Vector3(pixel.r,pixel.g,pixel.b)
	_check(rgb.length()>0.35 and rgb.normalized().dot(Vector3(expected.r,expected.g,expected.b).normalized())>0.98,label+" "+str(pixel))


func _flip(fold: float, reverse: bool) -> void:
	_spread(fold,OLD)
	await RenderingServer.frame_post_draw
	var tab := sheet.get_child(0) if fold!=0.5 else null
	book.turn(sheet,reverse,tab,tab)
	_spread(fold,NEW)
	var first := false
	var second := false
	for i in 100:
		await RenderingServer.frame_post_draw
		var leaf := root.get_node_or_null("TurningLeaf")
		if not leaf:
			break
		var t: float = leaf.fx.get_shader_parameter("progress")
		var near := 0 if reverse else 1
		var far := 1-near
		var side := -1.0 if reverse else 1.0
		var span := (fold if reverse else 1.0-fold)-(0.099 if fold==0.5 else (0.0 if reverse else 0.076))
		if not first and t>=0.24 and t<0.34:
			first = true
			var image := root.get_texture().get_image()
			_pixel(image,fold+side*0.055,OLD[near],"原正面")
			_pixel(image,fold-side*0.055,OLD[far],"未翻动的旧页")
			_pixel(image,fold+side*span*0.87,NEW[near],"露出的下一页")
		if not second and t>=0.69 and t<0.79:
			second = true
			var image := root.get_texture().get_image()
			_pixel(image,fold-side*0.055,NEW[far],"纸背必须是目标内容")
			_pixel(image,fold+side*0.055,NEW[near],"新底页")
	_check(first and second,"翻页两面的取样窗口")
	_check(not root.has_node("TurningLeaf"),"落页后释放快照")
	var final := root.get_texture().get_image()
	_pixel(final,fold-0.1,NEW[0],"落页左")
	_pixel(final,fold+0.1,NEW[1],"落页右")


func _run() -> void:
	book = load("res://scripts/ui/HomeBook.gd")
	var prefs := root.get_node("Settings")
	prefs.settings.ui.book_mode = true
	prefs.settings.ui.reduce_motion = false
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(sheet)
	for i in 2:
		var half := ColorRect.new()
		half.anchor_bottom = 1.0
		sheet.add_child(half)
	for fold in [0.5,0.25]:
		await _flip(fold,false)
		await _flip(fold,true)
	prefs.settings.ui.reduce_motion = true
	book.turn(sheet)
	_check(not root.has_node("TurningLeaf"),"减少动效")
	prefs.settings.ui.reduce_motion = false
	book.turn(sheet)
	book.turn(sheet,true)
	await process_frame
	await process_frame
	_check(not root.has_node("TurningLeaf"),"连续点击清除过渡")
	sheet.queue_free()
	await process_frame
	print("BOOK_TURN_CHECK checks=%d failures=%d" % [checks,failed])
	quit(int(failed>0))
