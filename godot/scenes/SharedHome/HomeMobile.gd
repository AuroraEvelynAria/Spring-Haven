extends Control

## 旁观时小家继续运行。桌面、快门、相册都只在这层手机界面里接收输入。
const Ink := preload("res://scenes/SharedHome/HomeInk.gd")
const Phone := preload("res://scenes/SharedHome/HomePhone.gd")
const Plan := preload("res://scenes/SharedHome/HomePlan.gd")
const ART := preload("res://assets/shared_home/morning.png")
const PM := preload("res://assets/shared_home/afternoon.png")
const COLORS := [Color("356556"),Color("984e40")]
const CREAM := Color("fff7e7")
const NAMES := ["小玲","小奈"]
const PER_PAGE := 9
var device := Control.new()
var who := 0
var app := "home"
var page := 0
var selected := {}
var _home: Node
var _phone: Phone
var _clock: Label
var _live: TextureRect
var _hint: Label
var _capture_mouse := false
var _hud_visible := true
var _button: Button
var _transition: Tween


func build(home: Node) -> void:
	_home = home
	_phone = home.life.phone
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	var shade := ColorRect.new()
	shade.color = Color("251c203b")
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	device.size = Vector2(340,642)
	add_child(device)
	resized.connect(_fit)
	_phone.changed.connect(_update)
	_phone.saved.connect(_saved)
	_phone.preview.connect(_preview)


func _fit() -> void:
	var ratio := minf(1.0,minf((size.y-26.0)/642.0,(size.x-24.0)/340.0))
	device.scale = Vector2.ONE*maxf(0.1,ratio)
	var margin := minf(58.0,size.x*0.055)
	var right := size.x-device.size.x*ratio-margin
	var camera := get_viewport().get_camera_3d()
	var x := right
	if camera and _home and _home.life.ready_to_live and not _home.player:
		var at: Vector3 = _home.life.visuals[who].global_position
		if camera.unproject_position(at).x>size.x*0.64:
			x = margin
	device.position = Vector2(maxf(0.0,x),(size.y-device.size.y*ratio)*0.5).round()


func open() -> void:
	if visible:
		return
	_home.hud.drawer(false)
	_home._pan = false
	_hud_visible = _home.hud.visible
	_home.hud.hide()
	if _home.player:
		_capture_mouse = _home.player.is_mouse_captured()
		_home.player.set_input_enabled(false)
		_home.player.set_mouse_captured(false)
	if _home.follow>=0:
		who = _home.follow
	show()
	_fit()
	page = 0
	_show("home")
	modulate.a = 0.0
	if _transition:
		_transition.kill()
	_transition = create_tween().set_parallel()
	_transition.tween_property(self,"modulate:a",1.0,0.18)
	_transition.tween_property(device,"position:y",device.position.y,0.28).from(device.position.y+38).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)


func close() -> void:
	if not visible:
		return
	hide()
	_home.hud.visible = _hud_visible
	if _home.player:
		_home.player.set_mouse_captured(_capture_mouse)
		_home.player.set_input_enabled(_home.seat==null and not _home._at_breakfast)
	_clear()


func _clear() -> void:
	for item in device.get_children():
		device.remove_child(item)
		item.queue_free()
	_phone.watching = -1
	_live = null
	_clock = null
	_hint = null
	_button = null


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_RIGHT:
			_back()
		elif event.button_index==MOUSE_BUTTON_LEFT and not device.get_global_rect().has_point(get_global_mouse_position()):
			close()
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_step(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1)
		accept_event()


func handle(event: InputEventKey) -> void:
	if not event.pressed or event.echo:
		return
	match event.physical_keycode if event.physical_keycode else event.keycode:
		KEY_O: close()
		KEY_ESCAPE,KEY_BACKSPACE: _back()
		KEY_TAB: _swap()
		KEY_LEFT: _step(-1)
		KEY_RIGHT: _step(1)
		KEY_ENTER,KEY_SPACE:
			if app=="camera":
				_shutter()
			elif app=="home":
				_show("camera")


func _back() -> void:
	match app:
		"home": close()
		"photo": _show("album")
		_: _show("home")


func _swap() -> void:
	who = 1-who
	page = 0
	selected = {}
	_show("album" if app=="photo" else app)


func _minute() -> String:
	return _time(clampi(int(_home.memory.hour*60),0,1439))


func _time(minute: int) -> String:
	return "%02d:%02d"%[minute/60,minute%60]


func _process(_delta: float) -> void:
	if visible and _clock:
		_clock.text = _minute()


func _update(i: int) -> void:
	if visible and who==i and app=="camera":
		_message()


func _saved(i: int, manual: bool) -> void:
	if visible and who==i:
		if app=="camera":
			_selected(_phone.albums[i].front())
		elif app!="photo":
			page = 0
			_show(app)
	elif manual:
		_home.hud.notice(NAMES[i]+"拍好了，按 O 看照片")


func _box(x: int, y: int, w: int, h: int, color: Color, r: int) -> Panel:
	var panel := Panel.new()
	panel.position = Vector2(x,y)
	panel.size = Vector2(w,h)
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",Ink.paper(color,r))
	device.add_child(panel)
	return panel


func _text(words: String, y: int, pt: int, color := Ink.INK, x := 20, w := 300, height := 30) -> Label:
	var label := Ink.caption(device,Vector2(x,y),w,height,pt,color)
	label.text = words
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _hit(x: int, y: int, w: int, h: int, title: String, action: Callable) -> Button:
	var b := Ink.hit(device,Vector2(w,h),title,action)
	b.position = Vector2(x,y)
	b.size = Vector2(w,h)
	return b


func _icon(glyph: String, x: int, y: int, pt: int, color: Color) -> void:
	var icon := Ink.detail(device,glyph,Vector2(x-pt*0.5-2,y-pt*0.5-2),color)
	icon.icon_size = pt
	icon.size = Vector2.ONE*(pt+4)
	icon.mouse_filter = MOUSE_FILTER_IGNORE


func _image(tex: Texture2D, x: int, y: int, w: int, h: int) -> void:
	if not tex:
		_text("照片无法读取",y+h/2-14,13,Ink.SOFT,x,w)
		return
	var rect := Ink.picture(device,tex,Vector2(x,y),w)
	rect.size = Vector2(w,h)
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED


func _show(next: String) -> void:
	_clear()
	app = next
	var accent: Color = COLORS[who]
	var rim := _box(0,0,340,642,accent,41)
	var style := rim.get_theme_stylebox("panel") as StyleBoxFlat
	style.shadow_color = Color("231b2166")
	style.shadow_offset = Vector2(-2,9)
	style.shadow_size = 18
	_box(4,4,332,634,Color("2f302b"),38)
	_box(10,10,320,622,CREAM,34)
	_box(138,19,64,7,Color("393e38"),4)
	_box(207,19,7,7,Color("393e38"),4)
	_box(338,107,5,58,accent,2)
	_box(-3,132,5,82,accent,2)
	_hit(22,33,177,45,"切换手机   Tab",_swap)
	Ink.picture(device,Ink.PORTRAITS[who],Vector2(30,35),37)
	_text(NAMES[who]+"的手机",39,18,accent,66,99)
	_icon("chevrons-up-down",178,55,16,accent)
	if app!="home":
		_clock = _text(_minute(),40,16,Ink.SOFT,202,63)
	_icon("x",292,55,21,Ink.SOFT)
	_hit(269,32,45,45,"收起手机   O",close)
	match app:
		"home": _desktop()
		"camera": _camera()
		"album": _album()
		"photo": _photo()
	_box(118,610,104,5,accent,3)
	_hit(95,591,150,36,"回到桌面",_show.bind("home"))
	if app!="home":
		_icon("chevron-left",46,606,21,accent)
		_hit(21,585,51,40,"返回   Esc",_back)


func _desktop() -> void:
	var accent: Color = COLORS[who]
	var crop := AtlasTexture.new()
	crop.atlas = PM if who==0 else ART
	var s := crop.atlas.get_size()
	crop.region = Rect2(s.x*0.34,0,s.y*0.815,s.y)
	_image(crop,10,82,320,393)
	_box(93,104,154,99,Color("fff9ebeb"),23)
	_clock = _text(_minute(),105,46,accent,31,278,62)
	_text("第 %d 天  ·  %s"%[_home.memory.day,Plan.ROOMS[Plan.room_at(_home.life.agents[who].position)]],165,16,accent)
	for i in 2:
		var x := 111+i*118
		var title: String = ["相机","相册"][i]
		_box(x-29,489,58,58,accent if i==0 else Color("d89b52"),17)
		_icon(["camera","images"][i],x,518,30,CREAM)
		_text(title,549,17,Ink.INK,x-44,88)
		_hit(x-44,483,88,95,title,_show.bind(["camera","album"][i]))
	var total: int = _phone.albums[who].size()
	if total:
		_box(242,481,33,23,Color("ad5344"),11)
		_text(str(total),479,13,Color.WHITE,242,33,26)
	if _phone.pending[who]:
		_text("等待拍摄",571,13,accent,66,90)


func _preview(i: int, tex: Texture2D) -> void:
	if i!=who or not _live:
		return
	_live.texture = tex
	_live.visible = tex!=null


func _camera() -> void:
	_phone.watching = who
	var rows: Array = _phone.albums[who]
	_box(10,83,320,391,Color("273e37"),0)
	if rows.is_empty():
		_icon("scan",170,247,48,Color("d0dbbc"))
		_text("让"+NAMES[who]+"拍下眼前的小家",290,17,CREAM)
		_text("她会在空闲时举起手机",319,15,Color("d0dbbc"))
	else:
		_image(_phone.texture(rows.front()),23,83,294,391)
		_box(38,97,93,28,Color("25372cce"),13)
		_text("上次拍摄",96,14,CREAM,38,93)
		_hit(24,85,290,385,"查看上一张照片",_selected.bind(rows.front()))
	_live = Ink.picture(device,null,Vector2(23,83),294)
	_live.size.y = 391
	_live.hide()
	if _phone.active==who and _phone._live:
		_preview(who,_phone.view.get_texture())
	_hint = _text("",479,15,Ink.SOFT)
	_box(135,517,70,70,COLORS[who],35)
	_box(138,520,64,64,CREAM,32)
	_box(142,524,56,56,COLORS[who],28)
	_button = _hit(132,513,76,76,"请她拍一张   空格",_shutter)
	_icon("camera",170,552,27,CREAM)
	_icon("images",268,551,25,COLORS[who])
	_hit(241,525,54,54,"打开相册",_show.bind("album"))
	_message()


func _message() -> void:
	var text: String = _phone.status[who]
	if _home.life.paused:
		text = "小家已暂停，继续后才能拍照"
	elif text.is_empty():
		text = "按下快门，请"+NAMES[who]+"拍一张"
	elif _phone.pending[who] and _phone.active!=who:
		text = ("醒来后再拍" if _home.life.sleeping[who] else "等她空下来就拍")+"  ·  再按取消"
	_hint.text = text
	_button.disabled = _home.life.paused or _phone.active==who
	_button.add_theme_stylebox_override("disabled",Ink.paper(Color.TRANSPARENT,35))
	_button.tooltip_text = "取消拍摄请求" if _phone.pending[who] else "请她拍一张   空格"


func _shutter() -> void:
	if not _home.life.paused and _phone.active!=who:
		_phone.request(who)


func _album() -> void:
	var rows: Array = _phone.albums[who]
	var accent: Color = COLORS[who]
	page = clampi(page,0,maxi(0,(rows.size()-1)/PER_PAGE))
	_text("相册",84,25,accent,26,62,39)
	_text("临时相册 · 离开清空" if _phone.temporary else "这段旅程  ·  %d 张"%rows.size(),91,14,Ink.SOFT,90,167)
	_icon("camera",289,105,21,accent)
	_hit(265,82,48,44,"请她拍照",_show.bind("camera"))
	if rows.is_empty():
		Ink.picture(device,Ink.GARDEN,Vector2(78,190),184)
		_text("还没有照片",382,21,accent)
		_text("等她随手拍，或点相机请她拍一张",418,15,Ink.SOFT)
		return
	for j in mini(rows.size()-page*PER_PAGE,PER_PAGE):
		var row: Dictionary = rows[page*PER_PAGE+j]
		var x := 26+(j%3)*98
		var y := 137+(j/3)*136
		_box(x-3,y-3,100,131,Color.WHITE,3)
		_image(_phone.texture(row,true),x,y,94,125)
		_hit(x,y,94,125,"第 %d 天  %s"%[row.day,_time(row.minute)],_selected.bind(row))
	_pager(page,(rows.size()-1)/PER_PAGE+1)


func _selected(row: Dictionary) -> void:
	selected = row
	page = _phone.albums[who].find(row)/PER_PAGE
	_show("photo")


func _photo() -> void:
	_image(_phone.texture(selected),17,85,306,408)
	_text("第 %d 天   %s   ·   %s"%[selected.day,_time(selected.minute),Plan.ROOMS[selected.room]],500,16,COLORS[who])
	var note := "应邀拍摄" if selected.manual else "随手拍"
	if _home.memory.photo_history[who].has(selected.id):
		note = "在沙发上一起看过"
	_text(Phone.TITLES[selected.topic]+"  ·  "+note,527,15,Ink.SOFT)
	_pager(_phone.albums[who].find(selected),_phone.albums[who].size())


func _pager(index: int, total: int) -> void:
	_text("%d  /  %d"%[index+1,total],555,16,Ink.SOFT)
	for i in 2:
		var x := 89+i*162
		var dir := 2*i-1
		if index+dir in range(total):
			_icon("chevron-left" if i==0 else "chevron-right",x,570,19,COLORS[who])
			_hit(x-23,549,46,41,"翻动相册",_step.bind(dir))


func _step(dir: int) -> void:
	var rows: Array = _phone.albums[who]
	if app=="photo":
		var next := rows.find(selected)+dir
		if next>=0 and next<rows.size():
			_selected(rows[next])
	elif app=="album" and page+dir>=0 and (page+dir)*PER_PAGE<rows.size():
		page += dir
		_show("album")
