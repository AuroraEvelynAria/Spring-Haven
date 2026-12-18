extends Button

const Catalog := preload("res://scenes/SharedHome/HomeCatalog.gd")
const Paper := preload("res://scripts/ui/MorningPaper.gd")
const OAK := Color("bc8056")
const LINE := Color("76523e")
var key := ""
var fabric := Color.WHITE
var model := ""


func show_item(id: String, entry: Dictionary) -> void:
	key = id
	model = entry.model
	fabric = Color(Catalog.COLORS[entry.color])
	tooltip_text = "取出"+Catalog.TITLES[id]
	queue_redraw()


func _wood(a: Vector2, b: Vector2, weight := 3.5) -> void:
	draw_line(a,b,LINE,weight+1,true)
	draw_line(a,b,OAK,weight,true)


func _block(x: float, y: float, w: float, h: float, fill: Color, radius := 3) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(radius)
	style.set_border_width_all(1)
	style.border_color = LINE
	draw_style_box(style,Rect2(x,y,w,h))


func _draw() -> void:
	if key=="":
		return
	var dye := fabric
	var plain := fabric==Color(Catalog.COLORS[0])
	draw_set_transform(Vector2(size.x*0.5,25))
	_block(-20,12,40,4,Color("ebd8b9"),2)
	match model:
		"round_side_table":
			_wood(Vector2(-6,-1),Vector2(-10,13))
			_wood(Vector2(6,-1),Vector2(10,13))
			_block(-18,-7,36,8,OAK)
			_block(-19,-11,38,9,dye,5)
		"open_bookcase","sideboard","nightstand":
			var tall := model=="open_bookcase"
			var w := 20 if model=="sideboard" else 14
			_block(-w,-17 if tall else -9,w*2,30 if tall else 22,OAK if plain else dye)
			if tall:
				for j in 2:
					_block(-11,-14+j*13,22,11,LINE,1)
					for n in 4:
						_block(-10+n*5,-13+j*13+(n+j)%3,5,10-(n+j)%3,[Paper.KRAFT,Paper.MOSS,Paper.SEAL,Color("ffc26a")][(n+j)%4],1)
			else:
				for i in 2:
					_block(-w+2,-7+i*9,w*2-4,8,Color("b8bf90") if plain else dye.lightened(0.24),1)
					draw_circle(Vector2(0,-3+i*9),1.5,LINE)
		"ceramic_planter":
			_block(-10,-1,20,14,Color("54938d") if plain else dye,6)
			for i in 5:
				var tip := Vector2((i-2)*6,-15+abs(i-2)*3)
				draw_line(Vector2(0,1),tip,Paper.PINE,1.5,true)
				draw_circle(tip,5,[Paper.MOSS,Color("a7b965")][i%2])
		"round_pouf":
			_block(-15,-5,30,16,Color("c76f4a") if plain else dye,7)
			_block(-15,-9,30,10,Color("de916b") if plain else dye.lightened(0.17),5)
		_:
			var w := 22 if model=="sofa" else 14
			for side in [-1,1]:
				_wood(Vector2((w-3)*side,4),Vector2(w*side,13))
			if plain:
				dye = Color("9aaa87") if model!="sofa" else Color("f4d6aa")
			_block(-w,-13,w*2,18,dye,5)
			_block(-w,0,w*2,8,dye.lightened(0.22),4)
			for side in [-1,1]:
				_block(w*side-3,-5,6,14,OAK)
	draw_set_transform(Vector2.ZERO)
	draw_string(Paper.HAND,Vector2(0,60),Catalog.TITLES[key],HORIZONTAL_ALIGNMENT_CENTER,size.x,14,Paper.INK)
