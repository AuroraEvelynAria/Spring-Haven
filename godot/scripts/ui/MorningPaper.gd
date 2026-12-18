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
static func wash(parent: Control) -> void:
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
