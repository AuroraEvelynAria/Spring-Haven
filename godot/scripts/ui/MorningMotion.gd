extends Control

## 封面所有坐标都以原画为准，与 TextureRect 的等比裁切保持一致。
const Clock := preload("res://scripts/ui/CoverClock.gd")
const SUNLIGHT := preload("res://scripts/ui/MorningLight.gdshader")
const PAGE := Vector2(1672,941)
var _blossom := PackedVector2Array([Vector2(-8,1), Vector2(-6,-3), Vector2(-2,-5),
	Vector2(3,-5), Vector2(6,-3), Vector2(4,-1), Vector2(8,0), Vector2(7,3),
	Vector2(3,5), Vector2(-3,4)])
var _light := ShaderMaterial.new()
var _painting: TextureRect
var _time := 0.0
var _paused := false
var _sky := Vector2i.ZERO


func setup(painting: TextureRect) -> void:
	_painting = painting
	_light.shader = SUNLIGHT
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_painting.material = _light
	_process(0.0)


func set_sky(value: Vector2i) -> void:
	_sky = value
	_light.set_shader_parameter("period",value.x)
	_light.set_shader_parameter("rain",value.y==1)
	queue_redraw()


func _process(delta: float) -> void:
	var pause := bool(Settings.settings.ui.get("reduce_motion",false))
	if pause != _paused:
		_paused = pause
		queue_redraw()
	if _paused or not is_visible_in_tree():
		return
	_time += minf(delta,0.08)
	_light.set_shader_parameter("seconds",_time)
	queue_redraw()


func _draw() -> void:
	var zoom := maxf(size.x/PAGE.x,size.y/PAGE.y)
	var origin := (size-PAGE*zoom)*0.5
	draw_set_transform(origin,0,Vector2.ONE*zoom)
	if _sky.y==1:
		_rain()
		return
	if _paused:
		return
	match _sky.x:
		Clock.Period.NIGHT:
			_night()
			return
		Clock.Period.AFTERNOON:
			_butterflies()
		Clock.Period.DUSK:
			_birds()
			_fireflies(8,0.65)
		_:
			_birds()
	# 窗边悬浮的细小花粉。
	for i in 54:
		var t := fposmod(_time*(0.043+0.007*(i%4))+i*0.618,1.0)
		var p := Vector2(454+fmod(117.0*i,937.0)+sin(t*7+i)*38,835-658*t)
		var alpha := sin(t*PI)*(0.45+0.33*sin(0.93*_time+i*5))
		draw_circle(p,1.2+i%3*0.55,Color(1,0.97,0.81,alpha),true,-1,true)
	# 玻璃、茶匙和杯沿上的反光，彼此错开。
	var points := [Vector2(737,620),Vector2(966,514),Vector2(1342,426)]
	if _sky.x==Clock.Period.MORNING:
		points.append_array([Vector2(775,713),Vector2(1232,532),Vector2(1490,552),Vector2(1284,674)])
	for i in points.size():
		var glow := pow(maxf(0.0,cos(_time*1.18+i*2.39)),18.0)
		if glow<0.05:
			continue
		var p: Vector2 = points[i]
		var ink := Color(1,0.99,0.82,glow*0.88)
		draw_circle(p,7.0*glow,Color(1,0.91,0.55,glow*0.19),true,-1,true)
		for dir in [Vector2(1,0.08),Vector2(-0.1,1.42)]:
			draw_line(p-dir*7*glow,p+dir*7*glow,ink,1.5,true)
	# 远处的花瓣止于窗台。近处的花瓣随一阵风飞过桌子。
	var count: int = [20,7,10,0][_sky.x]
	for i in count:
		var near := i%3==0
		var t := fposmod(i*0.38197+_time/(10.0+i%7),1.0)
		var wind := sin(t*11+i*8.1)
		var center := Vector2(911+fmod(i*83.0,325.0),-30)
		var point := center+Vector2(wind*36-t*42,t*437)
		if near:
			point = center+Vector2(104*wind-352*t,820*t+21*cos(t*14+i))
		var angle := 1.5*wind+_time*(0.46+i%3*0.2)
		var s := zoom*(1.14 if near else 0.65)
		var alpha := (0.92 if near else 0.77)*smoothstep(0,0.09,t)*(1-smoothstep(0.79,1,t))
		var shade := Color("ffaebe").lerp(Color("fff0ed"),0.52+0.44*wind)
		draw_set_transform(origin+point*zoom,angle,Vector2(s,s*(0.2+0.8*absf(cos(angle*1.6)))))
		draw_colored_polygon(_blossom,Color(shade,alpha))
		draw_polyline(_blossom,Color("fff4e7",alpha*0.55),0.8,true)
		draw_line(Vector2(-7,0),Vector2(3,-1),Color("d76b7d",alpha*0.54),0.94,true)
	draw_set_transform(Vector2.ZERO)


func _birds() -> void:
	for i in 3:
		var t := fposmod(_time-0.56*i+1.4,21.0)/7.4
		if _sky.x==Clock.Period.DUSK:
			t = 1.0-t
		if t<0.0 or t>1.0:
			continue
		var p := Vector2(840+415*t,183-50*sin(PI*t)+i*19+sin(9*t+i)*3)
		var wing := -5.5+5.0*sin(_time*7+i)*maxf(0.0,sin(t*18+i))
		var ink := Color("485769",0.78*sin(t*PI))
		for sign_x in [-1,1]:
			var path := PackedVector2Array([p,p+Vector2(sign_x*4,wing*0.85),p+Vector2(sign_x*10,wing)])
			draw_polyline(path,ink,1.8,true)


func _butterflies() -> void:
	for i in 2:
		var t := _time*0.8+i*4
		var pos := Vector2(1021+148*sin(t*0.51)+18*sin(3*t),333+41*sin(0.9*t)+6*cos(t*6))
		var wing := 1.2+6.8*absf(sin(t*10))
		for side in [-1,1]:
			var edge := pos+Vector2(wing*side,-4)
			draw_colored_polygon(PackedVector2Array([pos,edge+Vector2(0,-5),edge+Vector2(side*1.0,2),pos+Vector2(0,3)]),Color("fff4bc"))
			draw_circle(pos+Vector2(side*wing*0.55,1),2.4,Color("ffd17d"),true,-1,true)


func _fireflies(count: int, intensity: float) -> void:
	for i in count:
		var t := _time*(0.68+i%3*0.19)+float(i)*2.61
		var pos := Vector2(849+fmod(i*153.0,367)+11*sin(t),376+fmod(i*41.0,58)+18*cos(t*0.6))
		var strength := intensity*pow(0.5+0.5*sin(t*1.5),2)
		for j in 4:
			draw_circle(pos,1.3+j*2.3,Color(1.0,0.9,0.45,strength*(0.91 if j==0 else 0.09)),true,-1,true)


func _night() -> void:
	_fireflies(14,1.0)
	for i in 24:
		var p := Vector2(844+fmod(71.0*i,363),28+fmod(39.0*i,179))
		var shimmer := pow(maxf(0.0,sin(_time*0.91+i*1.64)),6)
		var ink := Color(1,0.96,0.76,0.92*shimmer)
		draw_line(p-Vector2(0,4),p+Vector2(0,4),ink,1.3,true)
		draw_line(p-Vector2(2.5,0),p+Vector2(2.5,0),ink,1.2,true)


func _rain() -> void:
	# 雨丝只落在打开的窗框里，近层更快，碰到窗台时散开。
	var night := _sky.x==Clock.Period.NIGHT
	for i in 164:
		var t := fposmod(i*0.618034+_time*(0.76+(i%5)*0.26),1.0)
		var near := i%4==0
		var px := 829+fposmod(31.847*i*i+91.31*i,377.0)+41*(1.0-t)
		var py := minf(415.0,430*t)
		if t>0.966 or (py>402 and absf(px-984)<94):
			continue
		var p := Vector2(px,py)
		var tail := Vector2(0.105,-1.0)*(23.0 if near else 13.0)
		draw_line(p,p+tail,Color(0.84,0.94,1.0,0.52 if near else 0.27),1.34 if near else 0.9,true)
	for i in 13:
		var t := fposmod(1.4*_time+0.761*i,1.0)
		var p := Vector2(842+fmod(i*97.4,393.0),421+i%3*4)
		if absf(p.x-984)<86:
			continue
		for side in [-1,1]:
			draw_circle(p+Vector2(8*t*side,-25*t*(1.0-t)),1.35,Color(0.9,0.97,1.0,0.69*(1-t)),true,-1,true)
		draw_line(p-Vector2(10*t,0),p+Vector2(10*t,0),Color(0.7,0.92,1.0,0.78*(1-t)),1.3,true)
	if night:
		for p in [Vector2(1033,338),Vector2(1063,344),Vector2(1091,334),Vector2(1121,318),Vector2(1153,328)]:
			draw_circle(p,4.5,Color(1,0.71,0.23,0.18),true,-1,true)
			draw_circle(p,1.6,Color(1,0.83,0.46,0.85),true,-1,true)
