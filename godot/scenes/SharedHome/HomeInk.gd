extends RefCounted

## 小家四角的纸片与图画。容器只负责排版，子图和文字不截获点击。
const Paper := preload("res://scripts/ui/MorningPaper.gd")
const Pen := preload("res://assets/fonts/LXGWWenKai-Regular.ttf")
const Digits := preload("res://assets/fonts/LXGWWenKaiMono-Regular.ttf")
const Mark := preload("res://scripts/ui/LucideIcon.gd")
const RADIO := preload("res://assets/shared_home/hud/radio.svg")
const SPROUT := preload("res://assets/shared_home/hud/sprout.svg")
const PENCILS := preload("res://assets/shared_home/hud/pencils.svg")
const POST := preload("res://assets/shared_home/hud/post.svg")
const GARDEN_NIGHT := preload("res://assets/shared_home/hud/garden_night.svg")
const GARDEN := preload("res://assets/shared_home/hud/garden.svg")
const INK := Color("403a2d")
const SOFT := Color("70624e")
const SHEET := Color("fff9eefa")
const FOCUS := Color("416555")
const PORTRAITS := [preload("res://assets/shared_home/hud/ling.svg"),preload("res://assets/shared_home/hud/nai.svg")]
const SUN := preload("res://assets/shared_home/hud/morning.svg")
const MOON := preload("res://assets/shared_home/hud/evening.svg")
const DUSK := preload("res://assets/shared_home/hud/sunset.svg")
const ACTIONS := [preload("res://assets/shared_home/hud/tea.svg"),preload("res://assets/shared_home/hud/journal.svg"),
	preload("res://assets/shared_home/hud/chair.svg"),preload("res://assets/shared_home/hud/door.svg")]


static func paper(color: Color, radius: int, x := 0, y := 0, lift := false) -> StyleBoxFlat:
	var box := Paper.sheet(color,x,y)
	box.set_corner_radius_all(radius)
	if lift:
		box.shadow_size = 5
		box.shadow_offset = Vector2(0,2)
		box.shadow_color = Color("6e41291c")
		box.set_border_width_all(1)
		box.border_color = Color("fffdf2d0")
	return box


static func picture(parent: Control, art: Texture2D, at: Vector2, width: float) -> TextureRect:
	var image := TextureRect.new()
	image.texture = art
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.size = Vector2.ONE*width
	image.position = at
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)
	return image


static func caption(parent: Control, at: Vector2, width: float, height: int, pt: int, tint := INK) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_override("font",Pen)
	label.add_theme_font_size_override("font_size",pt)
	label.add_theme_color_override("font_color",tint)
	label.position = at
	label.size = Vector2(width,height)
	parent.add_child(label)
	return label


static func hit(parent: Node, area: Vector2, title: String, action: Callable, filled := false) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = area
	b.tooltip_text = title
	var radius := 22 if filled else 14
	b.add_theme_stylebox_override("normal",paper(SHEET if filled else Color.TRANSPARENT,radius,0,0,filled))
	b.add_theme_stylebox_override("hover",paper(Color("fff1ce") if filled else Color("efd9ae87"),radius))
	b.add_theme_stylebox_override("pressed",paper(Color("e5d2a9"),radius))
	b.pressed.connect(action)
	parent.add_child(b)
	return b


static func strip(parent: Node, content: HBoxContainer, radius: int, padding: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",paper(SHEET,radius,padding,4,true))
	content.add_theme_constant_override("separation",2)
	panel.add_child(content)
	parent.add_child(panel)
	return panel


static func icon(parent: Control, glyph: String, hint: String, action: Callable) -> Mark:
	var b := hit(parent,Vector2(42,38),hint,action)
	var ink := Mark.new()
	ink.icon_name = glyph
	ink.icon_size = 20
	ink.tint = INK
	b.add_child(ink)
	ink.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return ink


# 画在原头像上，沿用游戏里人物眨眼和入睡的节奏。
class Face extends Control:
	var asleep := false
	var speaking := false
	var closed := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(72,72)
		scale = Vector2.ONE*66.0/72.0

	func update_face(sleep: bool, blink: bool, talking: bool) -> void:
		if asleep==sleep and closed==blink and speaking==talking:
			return
		asleep = sleep
		closed = blink
		speaking = talking
		queue_redraw()

	func _draw() -> void:
		if closed or asleep:
			for x in [26,46]:
				draw_circle(Vector2(x,41.5),4.8,Color("ffe6c8"),true,-1,true)
				draw_arc(Vector2(x,40),4,0.55,PI-0.55,12,Color("583537"),1.8,true)
		if speaking or asleep:
			draw_circle(Vector2(36,50),5,Color("ffe6c8"),true,-1,true)
			if asleep:
				draw_line(Vector2(34,49),Vector2(38,49),Color("804b39"),1.6,true)
			else:
				draw_circle(Vector2(36,49),3.3,Color("824435"),true,-1,true)
				draw_circle(Vector2(36,50),1.65,Color("f49a7d"),true,-1,true)


static func detail(parent: Control, glyph: String, at: Vector2, tint := SOFT) -> Mark:
	var mark := Mark.new()
	mark.icon_name = glyph
	mark.icon_size = 16
	mark.tint = tint
	mark.position = at
	mark.size = Vector2(19,20)
	parent.add_child(mark)
	return mark
