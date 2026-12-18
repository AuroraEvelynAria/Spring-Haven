extends Control

## 开场小绘本。窗框保持不动，太阳、树梢、杯子和纸条分层绘制。
const Book := preload("res://scripts/ui/HomeBook.gd")
const Paper := preload("res://scripts/ui/MorningPaper.gd")
const PARCHMENT := Paper.PAPER
const INK := Paper.INK
const MOSS := Paper.MOSS
const PINE := Paper.PINE
const RED := Paper.SEAL
const SPLASH := preload("res://assets/boot_splash.png")
const HONEY := Color("ffe291")
const WOOD := Color("8e5635")
const SKY := Color("ffb568")

var seconds := 0.0
var emblem := true
var dawn := 0.0
var page := 0
var turned_at := 0.0
var _grain: Texture2D
var _illustration: Texture2D


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	var clock := preload("res://scripts/ui/CoverClock.gd")
	_illustration = clock.painting(Vector2i(clock.period_at(Time.get_time_dict_from_system().hour),0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1208
	var tile := Image.create(160,160,false,Image.FORMAT_RGBA8)
	for i in 2100:
		tile.set_pixel(rng.randi_range(0,159),rng.randi_range(0,159),Color(WOOD,rng.randf_range(0.02,0.075)))
	_grain = ImageTexture.create_from_image(tile)
	texture_repeat = TEXTURE_REPEAT_ENABLED


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Paper.KRAFT)
	var unit := minf(size.x / 1280.0, size.y / 720.0)
	if emblem:
		var j := size * 0.5
		var fade := smoothstep(0.1,0.95,seconds)
		var mid := j - Vector2(0,44*unit*fade)
		draw_texture_rect(SPLASH,Rect2(mid-Vector2(80,80),Vector2(160,160)),false)
		for i in 6:
			var v := Vector2.from_angle(-2.7+0.45*i + (0.12 if i>=3 else 0.0))
			draw_line(mid+v*98,mid+v*(98+14*fade),Color(RED,fade*0.6),2.2,true)
		draw_string(Paper.HAND,j+Vector2(-210,94*unit), "春日庭院",HORIZONTAL_ALIGNMENT_CENTER,420,roundi(38*unit),Color(INK,fade))
		draw_string(Paper.HAND,j+Vector2(-210,126*unit),"S P R I N G   H A V E N",HORIZONTAL_ALIGNMENT_CENTER,420,roundi(15*unit),Color(PINE,fade))
	else:
		var center := Vector2(size.x*0.265,size.y*0.50)
		if Book.enabled():
			draw_texture_rect(Book.STOCK,Rect2(Vector2.ZERO,size),false)
			center = size*Vector2(0.304,0.485)
			unit *= 0.73
		else:
			draw_texture_rect(_illustration,Rect2(Vector2.ZERO,size),false,Color(1,1,1,0.085))
		draw_set_transform(center,-0.012,Vector2.ONE*unit)
		_window()
		draw_set_transform(Vector2.ZERO)
	if _grain:
		draw_texture_rect(_grain,Rect2(Vector2.ZERO,size),true)


func _arch(r: float, foot: float) -> PackedVector2Array:
	var p := PackedVector2Array([Vector2(-r,foot)])
	for i in 65:
		p.append(Vector2(0,-44)+Vector2.from_angle(PI+i*PI/64.0)*r)
	p.append(Vector2(r,foot))
	return p


func _paint(points: Array, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array(points),color)


func _stroke(points: Array, color: Color, weight: float) -> void:
	draw_polyline(PackedVector2Array(points),color,weight,true)


func _window() -> void:
	var arch := _arch(206,208)
	draw_colored_polygon(_arch(222,225),Color(WOOD,0.10))
	draw_colored_polygon(arch,PINE)
	draw_colored_polygon(_arch(196,198),PARCHMENT)
	draw_colored_polygon(_arch(183,195),WOOD)
	var pane := _arch(176,192)
	var colors := PackedColorArray()
	var top := Color("484e70").lerp(Color("82c8db"),dawn)
	var bottom := Color("eaa38d").lerp(Color("ffedbe"),dawn)
	for p in pane:
		colors.append(top.lerp(bottom,clampf((p.y+218)/310.0,0.0,1.0)))
	draw_polygon(pane,colors)
	for at in [Vector2(-93,-111),Vector2(-52,-152),Vector2(69,-146),Vector2(129,-74),Vector2(52,-96)]:
		_star(at,5.0+sin(seconds*2+at.x)*1.4,Color(PARCHMENT,1.0-dawn*0.75))
	var sun := Vector2(78,89-160*dawn)
	draw_circle(sun,48,Color(HONEY,0.36),true,-1,true)
	draw_circle(sun,38,PARCHMENT,true,-1,true)
	for k in 3:
		var p := Vector2([-93,70,-54][k]+sin(seconds*0.26+k)*12,[-50,1,24][k])
		for n in 4:
			draw_circle(p+Vector2(n*16,0),[9,17,13,7][n],Color(PARCHMENT,0.54),true,-1,true)
		draw_line(p+Vector2(-16,6),p+Vector2(64,6),PARCHMENT,2,true)
	for i in 3:
		var points := [Vector2(-176,183)]
		for k in 45:
			var x := k*8.0-176
			points.append(Vector2(x,64+i*26+sin(x*0.018+i*2)*22+sin(x*0.037)*7))
		points.append(Vector2(176,183))
		_paint(points,MOSS.lerp(PINE,float(i)/2.0).lerp(HONEY,0.52-i*0.19))
	_house(Vector2(-102,97),0.98)
	_house(Vector2(112,116),0.67)
	for i in 28:
		var x := -155.0+fmod(i*73.0,312.0)
		var p := Vector2(x,147-0.27*absf(x)+sin(i*2.6+seconds*0.3)*6)
		draw_circle(p,17+i%4,MOSS.lerp(PINE,0.18*(i%6)),true,-1,true)
	draw_line(Vector2(0,-220),Vector2(0,181),WOOD,14,true)
	draw_line(Vector2(0,-215),Vector2(0,179),PARCHMENT,7,true)
	for i in [-1,1]:
		draw_line(Vector2(0,-28),Vector2(i*179,-28),WOOD,13,true)
		draw_line(Vector2(0,-30),Vector2(i*179,-30),PARCHMENT,6,true)
	_paint([Vector2(-174,-24),Vector2(-71,-24),Vector2(110,194),Vector2(-61,194)],Color(PARCHMENT,0.26*dawn))
	_paint([Vector2(6,-24),Vector2(32,-24),Vector2(171,124),Vector2(171,163)],Color(PARCHMENT,0.22*dawn))
	for i in 23:
		var p := Vector2(-140+fmod(137.0*i+seconds*3,275),146-fmod(35*i+seconds*(4+i%3),171))
		draw_circle(p,1+i%3,Color(PARCHMENT,dawn*0.68))
	draw_rect(Rect2(-236,190,472,30),PINE)
	draw_rect(Rect2(-244,177,488,27),WOOD)
	draw_rect(Rect2(-242,178,484,19),PARCHMENT)
	draw_line(Vector2(-223,208),Vector2(194,208),Color(PARCHMENT,0.3),1.5)
	_sprout()
	_cup(Vector2(57,179),PARCHMENT)
	var progress := 1.0 if Paper.still() else smoothstep(0,0.48,seconds-turned_at)
	if page>=1:
		_cup(Vector2(148,186-(1.0-progress)*39 if page==1 else 186.0),RED)
	if page>=2:
		_letter(progress)
	for i in 3:
		_star(Vector2(-222-i*11,-93+i*28),6+i%2*3,Color(RED,0.65))


func _house(base: Vector2, s: float) -> void:
	draw_rect(Rect2(base+Vector2(-35,-28)*s,Vector2(70,43)*s),Paper.KRAFT)
	draw_rect(Rect2(base+Vector2(14,-58)*s,Vector2(10,34)*s),WOOD)
	_paint([base+Vector2(-45,-24)*s,base+Vector2(-11,-58)*s,base+Vector2(16,-58)*s,base+Vector2(44,-24)*s],RED)
	for i in [-1,1]:
		draw_rect(Rect2(base+Vector2(i*16-6,-16)*s,Vector2(12,20)*s),HONEY.lerp(WOOD,dawn*0.7))


func _star(c: Vector2, r: float, ink: Color) -> void:
	var p := PackedVector2Array()
	for i in 8:
		p.append(c+Vector2.from_angle(i*PI/4)*(r if i%2==0 else r*0.34))
	draw_colored_polygon(p,ink)


func _sprout() -> void:
	var root := Vector2(-86,118)
	var tip := root+Vector2(3.8*sin(seconds*1.8),-56-10*dawn)
	_stroke([root,root+Vector2(3,-28),tip],PINE,6)
	for sign_x in [-1,1]:
		var end := tip+Vector2(67*sign_x,-43-14*sign_x+sin(seconds*1.8)*sign_x*4)
		var edge := (end-tip).orthogonal().normalized()*25
		var leaf := PackedVector2Array()
		for i in 32:
			var t := (1.0-cos(i*PI/16))/2.0
			leaf.append(tip.lerp(end,t)+edge*sin(i*PI/16))
		draw_colored_polygon(leaf,PINE if sign_x<0 else MOSS)
		draw_line(tip,tip.lerp(end,0.76),Color(PARCHMENT,0.62),2,true)
	_paint([Vector2(-138,108),Vector2(-35,108),Vector2(-49,181),Vector2(-124,181)],RED)
	draw_rect(Rect2(-144,99,115,22),WOOD)
	draw_rect(Rect2(-143,98,114,17),RED.lightened(0.15))
	var h := Vector2(-87,144)
	for i in [-1,1]:
		draw_circle(h+Vector2(i*6,0),7,PARCHMENT,true,-1,true)
	_paint([h+Vector2(-12,3),h+Vector2(12,3),h+Vector2(0,16)],PARCHMENT)


func _cup(base: Vector2, tint: Color) -> void:
	draw_arc(base+Vector2(32,-28),15,-1.7,1.7,24,WOOD,9,true)
	draw_arc(base+Vector2(32,-28),15,-1.7,1.7,24,tint,5,true)
	for c in [WOOD,tint]:
		var w := 33 if c==WOOD else 31
		var offset := 0 if c==WOOD else 2
		_paint([base+Vector2(-w,-53+offset),base+Vector2(w,-53+offset),base+Vector2(w-3,-11),base+Vector2(w-10,-offset),base+Vector2(10-w,-offset),base+Vector2(3-w,-11)],c)
	draw_line(base+Vector2(-31,-44),base+Vector2(31,-44),WOOD,2)
	_star(base+Vector2(0,-24),10,PARCHMENT if tint==RED else RED)
	for j in 2:
		var steam := PackedVector2Array()
		for i in 14:
			steam.append(base+Vector2(j*18-10+sin(seconds*1.8+i*0.53+j)*4,-60-i*3))
		draw_polyline(steam,Color(PARCHMENT,0.68),2.4,true)


func _letter(progress: float) -> void:
	var a := Vector2(42*(1-progress),219-36*(1-progress))
	_paint([a+Vector2(-78,-21),a+Vector2(68,-38),a+Vector2(80,34),a+Vector2(-68,53)],Color(INK,0.16))
	_paint([a+Vector2(-80,-26),a+Vector2(66,-43),a+Vector2(78,29),a+Vector2(-70,48)],PARCHMENT)
	_stroke([a+Vector2(-80,-26),a+Vector2(0,10),a+Vector2(66,-43)],Color(WOOD,0.5),1.4)
	draw_circle(a+Vector2(0,8),13,RED,true,-1,true)
	_star(a+Vector2(0,8),7,PARCHMENT)
