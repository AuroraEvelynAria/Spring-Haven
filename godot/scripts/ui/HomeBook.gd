extends Control

## 主菜单和设置共用居中书脊。旅程档案按侧栏宽度确定书脊位置。
const STOCK := preload("res://assets/shared_home/book.png")
const SKETCH := preload("res://assets/shared_home/afternoon.png")
const TURN_SHADER := preload("res://scripts/ui/BookTurn.gdshader")
const PAPER_SHADER := preload("res://scripts/ui/BookPaper.gdshader")
const PALETTES := ["morning","mist","journal"]
static var _paper_material: ShaderMaterial
const Paper := preload("res://scripts/ui/MorningPaper.gd")
const Ink := preload("res://scenes/SharedHome/HomeInk.gd")
const GREEN := Color("335f4b")
var cover: TextureRect
var page := 0:
	set(value):
		page = value
		if _window:
			_window.get_parent().visible = page==0
		queue_redraw()
var period := 0
var binding: Control
var _dark_paper := false
var _window: Control


static func enabled() -> bool:
	return Settings.settings.ui.get("book_mode",false)


static func palette_index() -> int:
	var index := PALETTES.find(Settings.settings.ui.get("book_palette","mist"))
	return index if index >= 0 else PALETTES.find("mist")


# 共用材质，设置页预览、返回主菜单和下次翻页都用同一份配色。
static func paper_material() -> ShaderMaterial:
	if not _paper_material:
		_paper_material = ShaderMaterial.new()
		_paper_material.shader = PAPER_SHADER
		_paper_material.set_shader_parameter("palette",palette_index())
	return _paper_material


static func set_palette(index: int) -> bool:
	var old := palette_index()
	Settings.settings.ui.book_palette = PALETTES[index]
	if not Settings.save():
		Settings.settings.ui.book_palette = PALETTES[old]
		return false
	paper_material().set_shader_parameter("palette",index)
	return true


static func toggle() -> bool:
	var old := enabled()
	Settings.settings.ui.book_mode = not old
	if Settings.save():
		return true
	Settings.settings.ui.book_mode = old
	return false


func _init() -> void:
	material = paper_material()
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	resized.connect(queue_redraw)


func bind_panel(panel: Control, tab: Control, scrim: ColorRect, centered := false) -> void:
	binding = null if centered else tab
	visible = enabled()
	scrim.color = Color.TRANSPARENT if visible else Color(Paper.INK,0.48)
	if visible:
		panel.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
		tab.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
		tab.clip_children = CLIP_CHILDREN_DISABLED
		_dark_paper = ThemeMgr.get_current_theme_data().is_dark
		modulate = Color("383639") if _dark_paper and not centered else Color.WHITE
		queue_redraw()
	else:
		tab.clip_children = CLIP_CHILDREN_AND_DRAW


func _draw() -> void:
	if binding:
		# 将纸面边缘留在可点击范围以外。
		var fold := binding.get_global_rect().end.x - global_position.x
		var tex := STOCK.get_size()
		var bounds := Rect2(-size.x*0.09,-size.y*0.074,size.x*1.18,size.y*1.18)
		draw_texture_rect_region(STOCK,Rect2(bounds.position,Vector2(fold-bounds.position.x,bounds.size.y)),Rect2(0,0,tex.x*0.5,tex.y))
		draw_texture_rect_region(STOCK,Rect2(fold,bounds.position.y,bounds.end.x-fold,bounds.size.y),Rect2(tex.x*0.5,0,tex.x*0.5,tex.y))
		return
	draw_texture_rect(STOCK,Rect2(Vector2.ZERO,size),false)
	if not cover:
		if _dark_paper:
			# 深色墨纸只铺在两张内页上，桌面、书边和丝带保留原色。
			var paper := Ink.paper(Color("201f24ed"),18)
			for x in [0.104,0.502]:
				draw_style_box(paper,Rect2(size*Vector2(x,0.1),size*Vector2(0.394,0.765)))
		return
	var unit := minf(size.x/1600.0,size.y/900.0)
	var origin := size*Vector2(0.305,0.485)-Vector2(300,350)*unit
	if page!=0:
		_insert(origin,unit)
	draw_set_transform(origin,0,Vector2.ONE*unit)
	_left_page()
	draw_set_transform(Vector2.ZERO)
	var anchor := size*Vector2(0.694,0.5)
	var w := 170.0
	draw_string(Paper.HAND,anchor+Vector2(-w+9,-166),["欢迎回家","我的旅程","工坊与实验室"][page],HORIZONTAL_ALIGNMENT_LEFT,280,34,GREEN)
	draw_texture_rect([Ink.SPROUT,Ink.POST,Ink.PENCILS][page],Rect2(anchor+Vector2(w-63,-218),Vector2(60,60)),false)
	for y in [-148,-65,0,65,137]:
		draw_line(anchor+Vector2(-w,y),anchor+Vector2(w,y+1),Color("94633755"),1.25,true)
	draw_string(Ink.Pen,anchor+Vector2(-w,179),"0%d    /    03" % (page+1),HORIZONTAL_ALIGNMENT_CENTER,w*2,16,Color("916c4a"))


func sprig(x: float,y: float,dir: float) -> void:
	var base := Vector2(x,y)
	for k in 6:
		var a := base+Vector2(dir*k*10,-k*3.0)
		var z := a+Vector2(dir*10,-3)
		draw_line(a,z,GREEN,1.6,true)
		var point := a+Vector2(5*dir,13.0 if k%2==1 else -14.0)
		var mid := (point+a)*0.5
		draw_colored_polygon(PackedVector2Array([a,mid+Vector2(4,0),point,mid-Vector2(4,0)]),Paper.MOSS)
	draw_circle(base+Vector2(52*dir,-23),4.8,Paper.SEAL,true,-1,true)
	draw_circle(base+Vector2(66*dir,-15),4.5,Paper.SEAL,true,-1,true)



func _path() -> PackedVector2Array:
	var path := PackedVector2Array()
	for i in 97:
		path.append(Vector2(300,274)+Vector2.from_angle(PI+(i*PI/96.0))*201)
	path.append(Vector2(501,432))
	path.append(Vector2(99,432))
	return path


# 全屏和小窗共用同一张画、天气粒子和时钟，切换时保留雨滴和蒸汽的相位。
func frame_cover(motion: Control) -> void:
	if not _window:
		var mask := Polygon2D.new()
		mask.polygon = _path()
		mask.clip_children = CLIP_CHILDREN_ONLY
		add_child(mask)
		_window = Control.new()
		_window.mouse_filter = MOUSE_FILTER_IGNORE
		mask.add_child(_window)
		_window.size = Vector2(826,465)
		_window.position = Vector2(300,250)-_window.size*Vector2(0.624,0.5)
	var unit := minf(size.x/1600.0,size.y/900.0)
	var frame := _window.get_parent() as Polygon2D
	frame.scale = Vector2.ONE*unit
	frame.position = size*Vector2(0.305,0.485)-Vector2(300,350)*unit
	if visible and cover.get_parent()!=_window:
		cover.reparent(_window,false)
		motion.reparent(_window,false)
	elif not visible and cover.get_parent()==_window:
		cover.reparent(get_parent(),false)
		motion.reparent(get_parent(),false)
		get_parent().move_child(cover,0)
		get_parent().move_child(motion,2)


# 旅程夹一张窗外小镇的明信片，工坊夹一张花卉写生。翻到背面时就能看见。
func _insert(origin: Vector2, unit: float) -> void:
	var journey := page==1
	var art := cover.texture if journey else SKETCH
	var crop := Rect2(665,40,588,361) if journey else Rect2(838,497,704,432)
	var ratio := art.get_size()/Vector2(1672,941)
	draw_set_transform(origin+Vector2(300,260)*unit,-0.064 if journey else 0.058,Vector2.ONE*unit)
	var card := Rect2(-233,-158,466,316)
	draw_style_box(Paper.sheet(Color("fffbed"),0,0,true),card)
	draw_texture_rect_region(art,Rect2(-220,-145,440,270),Rect2(crop.position*ratio,crop.size*ratio))
	draw_line(Vector2(-214,142),Vector2(-106,142),Color("b36c4777"),1.5)
	for i in 3:
		draw_circle(Vector2(179+16*i,142),4.0,[Paper.SEAL,Paper.MOSS,Color("eab255")][i])
	draw_rect(Rect2(-68,-172,136,29),Color("e9c780bc"))


func _left_page() -> void:
	if page==0:
		var path := _path()
		path.append(path[0])
		draw_polyline(path,Color("82673b"),2.2,true)
	sprig(184,489,-1)
	sprig(416,489,1)
	var caption := ["S P R I N G   H A V E N","J O U R N E Y","S T U D I O"]
	draw_string(Ink.Pen,Vector2(0,489),caption[page],HORIZONTAL_ALIGNMENT_CENTER,600,18,GREEN)
	draw_string(Paper.HAND,Vector2(0,572),"春 日 庭 院",HORIZONTAL_ALIGNMENT_CENTER,600,63,GREEN)
	var note := ["窗台上的花，又开了一朵。","风吹过，画纸翻了一页。","晚霞落在了桌角。","留一盏灯，等你回家。"]
	var line := [note[period],"沿着小路，就能走回家。","今天画了窗台上的小花。"]
	draw_string(Ink.Pen,Vector2(0,626),line[page],HORIZONTAL_ALIGNMENT_CENTER,600,22,Color("916c4a"))


# 传入两侧目录的实际宽度。主菜单和故事页的书脊居中，内页以侧栏右缘为准。
static func turn(host: Control, backward := false, from_tab: Control = null, to_tab: Control = null) -> void:
	if not enabled() or Paper.still() or DisplayServer.get_name()=="headless" or not host.is_inside_tree():
		return
	var viewport := host.get_viewport()
	var existing := viewport.get_node_or_null("TurningLeaf")
	if existing:
		# 快速连续操作时直接落到最新一页，不把上一张卷曲的纸再印上去。
		existing.hide()
		existing.queue_free()
		return
	var frame := viewport.get_texture().get_image()
	if not frame or frame.is_empty():
		return
	var leaf := Leaf.new()
	leaf.name = "TurningLeaf"
	leaf.texture = ImageTexture.create_from_image(frame)
	leaf.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	leaf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	leaf.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	leaf.process_mode = Node.PROCESS_MODE_ALWAYS
	leaf.z_index = 100
	leaf.fx.shader = TURN_SHADER
	leaf.fx.set_shader_parameter("progress",0.0)
	leaf.material = leaf.fx
	leaf.fx.set_shader_parameter("direction",-1.0 if backward else 1.0)
	leaf.fx.set_shader_parameter("origin_page",Leaf.bounds(from_tab))
	leaf.fx.set_shader_parameter("bottoms",Vector2(0.952 if from_tab else 0.87,0.952 if to_tab else 0.87))
	viewport.add_child(leaf)
	host.tree_exiting.connect(leaf.queue_free,CONNECT_ONE_SHOT)
	leaf.start(to_tab)


class Leaf extends TextureRect:
	var fx := ShaderMaterial.new()

	static func bounds(tab: Control) -> Vector4:
		if not tab:
			return Vector4(0.5,0.099,0.901,0.096)
		var fold := tab.get_global_rect().end.x/tab.get_viewport_rect().size.x
		# 与 _draw 的扩幅一致，左右纸边分别位于半幅的 19.8% 和 80.2%。
		return Vector4(fold,maxf(0.0,lerpf(-0.09,fold,0.198)),minf(1.0,lerpf(fold,1.09,0.802)),0.039)

	func start(tab: Control) -> void:
		# 保持旧画面直到新控件完成首次排版，再读取新书脊。目标纹理由 GPU 实时采样。
		fx.set_shader_parameter("target_page",fx.get_shader_parameter("origin_page"))
		await RenderingServer.frame_post_draw
		if not is_inside_tree() or is_queued_for_deletion():
			return
		fx.set_shader_parameter("target_page",bounds(tab))
		var tween := create_tween()
		tween.tween_property(fx,"shader_parameter/progress",1.0,0.62).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_callback(queue_free)
