extends RefCounted

## 晨光篇的纸张、手绘枝叶和印章。标题用随游戏分发的霞鹜文楷，正文跟随玩家字体。
const ART := preload("res://assets/shared_home/morning.png")
const HAND := preload("res://assets/fonts/LXGWWenKai-Medium.ttf")
const PAPER := Color("fff8e7")
const KRAFT := Color("f2ead9")
const INK := Color("1f1b16")
const MOSS := Color("6b8f71")
const SEAL := Color("c8553d")
const PINE := Color("465645")


static func sheet(fill: Color, x := 12, y := 6, shadow := false) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.content_margin_left = x
	box.content_margin_right = x
	box.content_margin_top = y
	box.content_margin_bottom = y
	box.corner_radius_top_left = 5
	box.corner_radius_top_right = 2
	box.corner_radius_bottom_left = 3
	box.corner_radius_bottom_right = 6
	if shadow:
		box.shadow_color = Color(INK,0.18)
		box.shadow_offset = Vector2(2,3)
		box.shadow_size = 1
	return box


static func text_color(b: Button, ink: Color) -> void:
	for state in ["font_color","font_focus_color","font_hover_color","font_pressed_color","font_hover_pressed_color"]:
		b.add_theme_color_override(state,ink)
	b.add_theme_color_override("font_disabled_color",Color(ink,0.7))


static func illustration(parent: Control) -> TextureRect:
	var image := TextureRect.new()
	image.name = "MorningIllustration"
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.texture = ART
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(image)
	return image


# 窄窗口里给文字挪出安静的底色，宽屏继续露出原画的纸纹。
static func wash(parent: Control) -> TextureRect:
	var tint := TextureRect.new()
	var texture := GradientTexture2D.new()
	texture.gradient = Gradient.new()
	texture.gradient.colors = PackedColorArray([Color(PAPER,0.65),Color(PAPER,0.55),Color(PAPER,0)])
	texture.gradient.offsets = PackedFloat32Array([0,0.61,1])
	tint.texture = texture
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tint.anchor_bottom = 1
	tint.offset_right = 560
	parent.add_child(tint)
	return tint


class Sprig extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(62,34)

	func _draw() -> void:
		var points := PackedVector2Array([Vector2(0,28),Vector2(10,23),Vector2(21,20),Vector2(33,16),Vector2(45,15),Vector2(57,9)])
		draw_polyline(points,PINE,1.4,true)
		for leaf in [[10,23,-1.72],[18,21,0.65],[23,19,-1.0],[33,16,0.57],[45,15,-0.96]]:
			draw_set_transform(Vector2(leaf[0],leaf[1]),leaf[2],Vector2.ONE)
			draw_colored_polygon(PackedVector2Array([Vector2.ZERO,Vector2(3,-3),Vector2(9,-4),Vector2(16,-1),Vector2(12,2),Vector2(6,3)]),MOSS)
			draw_line(Vector2.ZERO,Vector2(11,-1),PINE,0.8,true)
		draw_set_transform(Vector2.ZERO)
		for p in [Vector2(39,10),Vector2(52,19),Vector2(58,13)]:
			draw_circle(p,4.0,SEAL,true,-1,true)
			draw_circle(p+Vector2(-1,-1),0.9,PAPER)


class Rule extends Control:
	var tint := Color(PINE,0.6)
	var progress := -1.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size.y = 8
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _draw() -> void:
		var points := PackedVector2Array()
		for i in 29:
			points.append(Vector2(size.x*i/28,4+sin(i*0.82)*0.55+cos(i*0.47)*0.75))
		draw_polyline(points,tint,1.4,true)
		if progress>=0:
			var at := clampf(progress,0.0,1.0)*28
			var stop := mini(27,int(at))
			var head := points[stop].lerp(points[stop+1],at-stop)
			var line := points.slice(0,stop+1)
			line.append(head)
			draw_polyline(line,MOSS,1.9,true)
			draw_circle(head,3.6,SEAL,true,-1,true)


static func still() -> bool:
	# 独立 SceneTree 检查会先预载小家，再启动自动加载节点。
	var tree := Engine.get_main_loop() as SceneTree
	var prefs := tree.root.get_node_or_null("Settings")
	return prefs!=null and bool(prefs.settings.ui.get("reduce_motion",false))


# 封面与初见场景交接时，上一帧只留在内存中，且不拦截输入。
static func dissolve(page: Control) -> void:
	if still() or DisplayServer.get_name()=="headless" or not page.is_visible_in_tree():
		return
	var viewport := page.get_viewport()
	var frame := viewport.get_texture().get_image()
	if frame==null or frame.is_empty():
		return
	var layer := CanvasLayer.new()
	layer.layer = 40
	viewport.add_child(layer)
	var last := TextureRect.new()
	last.texture = ImageTexture.create_from_image(frame)
	last.mouse_filter = Control.MOUSE_FILTER_IGNORE
	last.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	last.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(last)
	var fade := layer.create_tween()
	fade.tween_property(last,"modulate:a",0.0,0.36).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_callback(layer.queue_free)


# 淡入只改变透明度，不移动正在等待点击的按钮。
static func reveal(item: Control, delay := 0.0, duration := 0.23) -> void:
	var old = item.get_meta("paper_reveal",false)
	if old is Tween and old.is_valid():
		old.kill()
	if still():
		item.modulate.a = 1
		return
	item.modulate.a = 0.0
	var tween := item.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	item.set_meta("paper_reveal",tween)
	tween.tween_property(item,"modulate:a",1.0,duration).set_delay(delay)


static func unfold(column: Container) -> void:
	var i := 0
	for item in column.get_children():
		if item is Control and item.visible:
			reveal(item,minf(0.16,i*0.032))
			i += 1


static func pill(button: Button, selected := false, compact := false, dark := false) -> void:
	var ink := Color("f5ead6") if dark else Color("403a2d")
	var green := Color("416555")
	var fill := Color("ffffff",0.09) if dark else Color("756343",0.075)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font",HAND)
	button.add_theme_font_size_override("font_size",16 if compact else 18)
	button.custom_minimum_size.y = 38 if compact else 44
	text_color(button,PAPER if selected else ink)
	for state in ["normal","hover","pressed","hover_pressed","focus","disabled"]:
		var c := green if selected else fill
		if state in ["hover","hover_pressed","pressed"]:
			c = green.lightened(0.1) if selected else Color(ink,0.14)
		var box := sheet(c,13 if compact else 17,5)
		box.set_corner_radius_all(24)
		if state=="focus":
			box.draw_center = false
			box.set_border_width_all(2)
			box.border_color = Color("ce8552")
		button.add_theme_stylebox_override(state,box)
	if not button.has_meta("paper_responds"):
		button.set_meta("paper_responds",true)
		button.mouse_entered.connect(_warm.bind(button,true))
		button.mouse_exited.connect(_warm.bind(button,false))


static func _warm(button: Button, over: bool) -> void:
	var prior = button.get_meta("paper_warmth",false)
	if prior is Tween and prior.is_valid():
		prior.kill()
	if still() or button.disabled:
		button.self_modulate = Color.WHITE
		return
	var tween := button.create_tween()
	button.set_meta("paper_warmth",tween)
	tween.tween_property(button,"self_modulate",Color(1.08,1.04,0.95) if over else Color.WHITE,0.16)
