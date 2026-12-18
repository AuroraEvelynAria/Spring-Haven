extends RefCounted

## 新手记使用固定编号，即使改名字或调整目录顺序，家具也能找回原来的位置。
const TITLES := {"table":"餐桌与藤椅","sofa":"双人沙发","armchair":"客厅扶手椅","reading":"阅读椅",
	"pouf":"小圆凳","cabinet":"矮边柜","fern":"书房盆栽","herb":"香草盆栽","lamp0":"书房落地灯","lamp2":"客厅落地灯",
	"endtable":"小圆几","shelf":"矮书架","stool":"软坐墩","sprout":"青瓷盆栽","drawer":"床头柜","seat":"棉麻椅"}
const STOCK := {
	"endtable":["round_side_table", Vector3(0.50,0.52,0.50),Vector3(-4.19,0,-0.58)],
	"shelf":["open_bookcase", Vector3(0.78,1.57,0.32),Vector3(-3.25,0,-0.34)],
	"stool":["round_pouf", Vector3(0.52,0.40,0.52),Vector3(2.72,0,-0.48)],
	"sprout":["ceramic_planter", Vector3(0.44,0.80,0.43),Vector3(-0.61,0,-3.88)],
	"drawer":["nightstand", Vector3(0.44,0.52,0.39),Vector3(5.73,0,-0.40)],
	"seat":["lounge_chair", Vector3(0.8,0.85,0.82),Vector3(-3.87,0,-0.83)]
}
const COLORS := ["fff1cf","d56d53","579d87","6689c1","ecae46","926892"]
const COLOR_NAMES := ["原色","柿子","青瓷","晴空","蜂蜜","紫藤"]
const FINISHES := {"round_side_table":"Ivory travertine","open_bookcase":"Clear-oiled white oak",
	"round_pouf":"Clay woven upholstery","ceramic_planter":"Blue-green satin glaze",
	"nightstand":"Sage painted wood","lounge_chair":"Sage woven upholstery",
	"sofa":"Oat woven upholstery","sideboard":"Clear-oiled white oak"}
const FIXED := ["table","lamp0","lamp2"]
const TURNABLE := ["armchair","reading","sofa","cabinet","shelf","drawer","seat"]


static func prepare(room: Node3D) -> void:
	for key in STOCK:
		var stock: Array = STOCK[key]
		var at: Vector3 = stock[2]
		room._item(stock[0],at.x,at.z,180 if key in ["shelf","seat"] else 0,stock[1],key)
	for key in room.movable:
		var entry: Dictionary = room.movable[key]
		entry.color = 0
		entry.surfaces = []
		if key in FIXED:
			continue
		var finish: String = FINISHES[entry.model]
		for part: MeshInstance3D in entry.item.find_children("*","MeshInstance3D",true,false):
			for surface in part.mesh.get_surface_count():
				var base := part.get_active_material(surface)
				if base and base.resource_name==finish:
					entry.surfaces.append([part,surface,base])
		set_out(entry,not STOCK.has(key))


static func set_out(entry: Dictionary, placed: bool) -> void:
	entry.item.visible = placed
	entry.body.collision_layer = 1 if placed else 0
	entry.body.collision_mask = 1 if placed else 0


static func dye(entry: Dictionary, shade: int) -> void:
	if entry.color==shade:
		return
	entry.color = shade
	# 只改当前实例的布面、釉面或柜板，保留原模型的法线、阴影和其余配件。
	var material: StandardMaterial3D
	for slot in entry.surfaces:
		if shade>0 and not material:
			material = slot[2].duplicate()
			material.albedo_texture = null
			material.albedo_color = Color(COLORS[shade])
		slot[0].set_surface_override_material(slot[1],material)


static func valid(key: String, pose: Variant, valid_int: Callable) -> bool:
	if key not in TITLES or not pose is Array or pose.size() not in [3,5]:
		return false
	if not valid_int.call(pose[0],-620,620) or not valid_int.call(pose[1],-440,440) or not valid_int.call(pose[2],0,3):
		return false
	if pose.size()==3:
		return true
	return key not in FIXED and valid_int.call(pose[3],0,COLORS.size()-1) and valid_int.call(pose[4],0,1)
