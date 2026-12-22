extends RefCounted

## 小家里的相机。两部手机共用一个按需渲染的取景器，绝不读取桌面或主视口。
signal changed(who: int)
signal saved(who: int, manual: bool)
signal preview(who: int, picture: Texture2D)
const Plan := preload("res://scenes/SharedHome/HomePlan.gd")
const Sight := preload("res://scenes/SharedHome/HomeSight.gd")
const TITLES := {"friend":"刚好看见你","leaf":"窗下的绿意","music":"唱片角落","dish":"餐桌一角",
	"desk":"窗边的光","shelf":"书架一角","book":"窗外的天","tea":"热茶","cook":"灶台边",
	"bloom":"窗台上的花","west":"茶几旁","east":"茶几旁","room":"家里的光"}
const FAVORITES := [["music","leaf","tea","cook","dish","friend"],["book","desk","shelf","bloom","friend"]]
const FOLDERS := ["ling","nai"]
const SHUTTER := 1.02
var albums := [[],[]]
var pending := [false,false]
var status := ["",""]
var active := -1
var elapsed := 0.0
var temporary := true
var directory := ""
var bodies: Array[Node3D] = []
var view: SubViewport
var lens: Camera3D
var _life: Node
var _source := ""
var _topic := ""
var _point := Vector3.ZERO
var _requested := false
var _taken := false
var _writing := false
var _automatic := [-1,-1]
var _next_try := [0.0,0.0]
var _blocked := [false,false]
var watching := -1
var _live := false
var _recent_aim := -1.0


func setup(life: Node, path: String) -> void:
	_life = life
	temporary = path.is_empty() or path==":memory:" or life.memory._protected
	if not temporary:
		directory = ProjectSettings.globalize_path(path)+".photos"
	for i in 2:
		if not temporary:
			_load_album(i)
		var body := Node3D.new()
		body.name = "PocketCamera"
		life.visuals[i].add_child(body)
		body.hide()
		bodies.append(body)
		var plan: Plan = life._plan
		plan._panel(body,Vector3.ZERO,Vector3(0.094,0.174,0.015),"598e80" if i==0 else "c57860")
		plan._panel(body,Vector3(0,0,0.008),Vector3(0.084,0.157,0.003),"d7ebde")
		plan._panel(body,Vector3(0.024,0.061,-0.009),Vector3(0.032,0.032,0.009),"283d43")
		plan._panel(body,Vector3(-0.003,0.061,-0.009),Vector3(0.01,0.01,0.004),"fff3bd")


func folder(i: int) -> String:
	return directory.path_join(FOLDERS[i])


# 一张照片就是一条记录。文件名只含序号、游戏日期、分钟、房间、主题和快门来源。
func _load_album(i: int) -> void:
	if not DirAccess.dir_exists_absolute(folder(i)):
		return
	var names := DirAccess.get_files_at(folder(i))
	names.sort()
	names.reverse()
	for file in names:
		if not file.ends_with(".jpg"):
			continue
		var fields := file.trim_suffix(".jpg").split("-")
		if fields.size()!=6 or fields[0].length()!=9 or fields[5] not in ["a","m"] or not TITLES.has(fields[4]):
			continue
		if not (fields[0].is_valid_int() and fields[1].is_valid_int() and fields[2].is_valid_int() and fields[3].is_valid_int()):
			continue
		var row := _row(int(fields[0]),int(fields[1]),int(fields[2]),int(fields[3]),fields[4],fields[5]=="m")
		if row.room not in range(4) or row.minute not in range(1440) or row.day<1 or row.id<1:
			continue
		row.file = folder(i).path_join(file)
		albums[i].append(row)
		if not row.manual:
			_automatic[i] = maxi(_automatic[i],row.day)


func _row(id: int, day: int, minute: int, room: int, topic: String, manual: bool) -> Dictionary:
	return {"id":id,"day":day,"minute":minute,"room":room,"topic":topic,"manual":manual,"file":"","jpeg":PackedByteArray()}


func texture(row: Dictionary, small := false) -> Texture2D:
	var data: PackedByteArray = row.jpeg
	if data.is_empty():
		var f := FileAccess.open(row.file,FileAccess.READ)
		if not f or f.get_length()>3000000:
			return null
		data = f.get_buffer(f.get_length())
	var img := Image.new()
	if img.load_jpg_from_buffer(data)!=OK:
		return null
	if small:
		img.resize(174,232,Image.INTERPOLATE_BILINEAR)
	return ImageTexture.create_from_image(img)


func _store(i: int, row: Dictionary, img: Image) -> bool:
	var jpeg := img.save_jpg_to_buffer(0.92)
	if jpeg.is_empty():
		return false
	if temporary:
		row.jpeg = jpeg
		if albums[i].size()>=24:
			albums[i].pop_back()
	else:
		if DirAccess.make_dir_recursive_absolute(folder(i))!=OK:
			return false
		var file := "%09d-%d-%04d-%d-%s-%s.jpg"%[row.id,row.day,row.minute,row.room,row.topic,"m" if row.manual else "a"]
		row.file = folder(i).path_join(file)
		var tmp: String = row.file+".tmp"
		var f := FileAccess.open(tmp,FileAccess.WRITE)
		if not f:
			return false
		var ok := f.store_buffer(jpeg)
		f.flush()
		ok = ok and f.get_error()==OK and f.get_length()==jpeg.size()
		f.close()
		if not ok or FileAccess.file_exists(row.file) or DirAccess.rename_absolute(tmp,row.file)!=OK:
			DirAccess.remove_absolute(tmp)
			return false
	albums[i].push_front(row)
	if not row.manual:
		_automatic[i] = row.day
	return true


func request(i: int) -> void:
	if not i in [0,1] or _writing:
		return
	if DisplayServer.get_name()=="headless":
		status[i] = "当前没有画面，无法拍照"
	elif active==i and not _taken:
		_requested = true
		pending[i] = true
	elif pending[i]:
		pending[i] = false
		status[i] = "已取消"
	else:
		pending[i] = true
		_next_try[i] = 0.0
		status[i] = "等她空下来就拍"
	changed.emit(i)


func _available(i: int) -> bool:
	return not (_life.moving[i] or _life.sleeping[i] or _life.bedtime(i) or _life.visuals[i]._bed_time>0.0 \
		or _life.breakfast.active() or _life.together.active() or _life.chores.worker==i \
		or _life.meeting!="" or _life._greet[i]>0 or _life.offer!="" or _life.sharing!="")


func _friend(i: int) -> Vector3:
	var friend: Node3D = _life.visuals[1-i]
	var friend_at: Vector3 = friend.head.global_position
	if friend.human:
		friend_at = friend.human.rig.to_global(friend.human._at("頭"))
	var dist: float = friend_at.distance_to(_life.visuals[i].head.global_position)
	if not _life.sleeping[1-i] and dist>1.18 and dist<4.7 and _life.can_see(i,friend_at,_life.agents[1-i]):
		return friend_at-Vector3.UP*0.23
	return Vector3.INF


func _target(i: int) -> void:
	_point = _friend(i)
	if _point.is_finite():
		_topic = "friend"
		return
	_scenery()


func _scenery() -> void:
	_topic = _source if TITLES.has(_source) else "room"
	_point = _life._plan.stations[_source][1]
	if _source in ["dish","wipe","serve","seat0","seat1","meal_l","meal_r"]:
		_topic = "dish"
		_point = _life._plan.table_at()+Vector3.UP*0.82
	elif _source in ["west","east","nook"]:
		_point = _life._plan.house.pages.global_position if _source=="nook" else Vector3(-3.33,0.49,2.10)
	elif _source=="music":
		_point = Vector3(-2.96,0.94,4.05)


func tick(delta: float) -> void:
	if not _life or _life.paused or DisplayServer.get_name()=="headless" or not _life.ready_to_live:
		return
	if active>=0:
		if not _available(active) or _source!=_life.action[active] or elapsed>=1.78:
			var i := active
			bodies[i].hide()
			_end_live(i)
			active = -1
			if pending[i] and not _writing:
				status[i] = "稍等，找个合适的位置"
			changed.emit(i)
		else:
			elapsed += delta
		return
	if _writing:
		return
	for manual in [true,false]:
		for i in 2:
			if pending[i]!=manual or _life._clock<_next_try[i] or not _available(i):
				continue
			if not manual and (_automatic[i]>=_life.memory.day or _blocked[i] or _life._clock<10 \
				or not _life._personal[i] or _life._settled[i]<0.45 or _life._wait[i]<2.05):
				continue
			_source = _life.action[i]
			if not _life._plan.stations.has(_source):
				continue
			_target(i)
			if not manual and _topic not in FAVORITES[i] and _life.memory.hour<17:
				continue
			if not manual and not albums[i].is_empty() and albums[i][0].topic==_topic and _life.memory.hour<19:
				continue
			active = i
			elapsed = 0.0
			_recent_aim = -1.0
			_requested = manual
			_taken = false
			_life._wait[i] = maxf(_life._wait[i],2.0)
			_life.agents[i].call("look_toward",_point,1.9)
			bodies[i].show()
			status[i] = "正在取景…"
			changed.emit(i)
			return


func pose() -> void:
	if active<0:
		return
	var doll: Node3D = _life.visuals[active]
	var weight := smoothstep(0.0,0.64,elapsed)*(1.0-smoothstep(1.28,1.78,elapsed))
	var body := bodies[active]
	if _topic=="friend" and not _taken and (elapsed-_recent_aim>0.08 or elapsed>=SHUTTER):
		_recent_aim = elapsed
		var person := _friend(active)
		if person.is_finite():
			_point = person
		else:
			_scenery()
			_life.agents[active].call("look_toward",_point,1.0)
	var shoulder := doll.to_global(Vector3(0,1.34,0))
	var forward := (_point-shoulder).normalized()
	var at := doll.to_global(Vector3(-0.22,0.85,0.19)).lerp(shoulder+Vector3.UP*0.204+forward*0.306,weight)
	var face := (_point-at).normalized()
	if absf(face.y)>0.98:
		face = doll.global_basis.z.normalized()
	body.global_transform = Transform3D(Basis.looking_at(face,Vector3.UP),at)
	doll.head.rotation.x = lerpf(doll.head.rotation.x,0.23,weight)
	for j in 2:
		var touch := body.to_global(Vector3(0.056*(1-2*j),-0.028,0.005))
		doll.grasp(j,touch,smoothstep(0,0.25,elapsed)*(1.0-smoothstep(1.55,1.78,elapsed)))
	if _taken or elapsed<0.53:
		return
	var shutter := elapsed>=SHUTTER
	if not shutter and watching!=active:
		_end_live(active)
		return
	var origin := body.to_global(Vector3(0.024,0.061,-0.018))
	var actor: CharacterBody3D = _life.agents[active]
	var eye := doll.to_global(Vector3(0,1.77,0.05))
	if not Sight.sees(actor,eye,(origin-eye).normalized(),origin):
		_end_live(active)
		if shutter:
			_taken = true
			status[active] = "前面有遮挡，换个角度再拍"
			_next_try[active] = _life._clock+5.0
			changed.emit(active)
		return
	_frame(origin)
	if shutter:
		_taken = true
		_life.small_sound.emit("shutter")
		_capture(active)
	elif not _live:
		_live = true
		preview.emit(active,view.get_texture())


func _end_live(i: int) -> void:
	if _live:
		_live = false
		preview.emit(i,null)


func _frame(origin: Vector3) -> void:
	if not view:
		view = SubViewport.new()
		view.size = Vector2i(600,800)
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		view.msaa_3d = Viewport.MSAA_2X
		_life.add_child(view)
		lens = Camera3D.new()
		lens.cull_mask = 1 | Plan.WALK
		lens.near = 0.036
		lens.fov = 72.0
		view.add_child(lens)
		lens.current = true
	var aim := _point-origin
	var face := aim.normalized()
	if absf(face.y)>0.98 or aim.length()<0.18:
		face = -bodies[active].global_basis.z
	lens.global_transform = Transform3D(Basis.looking_at(face,Vector3.UP),origin)
	lens.fov = clampf(rad_to_deg(2.0*atan(0.97/aim.length())),35,72) if _topic=="friend" else 72.0
	view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _capture(i: int) -> void:
	var id: int = 1 if albums[i].is_empty() else albums[i][0].id+1
	var row := _row(id,_life.memory.day,clampi(int(_life.memory.hour*60),0,1439),Plan.room_at(lens.global_position),_topic,_requested)
	_writing = true
	await RenderingServer.frame_post_draw
	if not is_instance_valid(view) or not view.is_inside_tree():
		return
	var image := view.get_texture().get_image()
	var ok := image!=null and not image.is_empty() and _store(i,row,image)
	_writing = false
	_end_live(i)
	pending[i] = false
	_blocked[i] = not ok
	status[i] = ("已存入临时相册" if temporary else "已存入相册") if ok else "照片未保存，请检查可用空间"
	changed.emit(i)
	if ok:
		_life.memory.stories.activity("photo_ling" if i==0 else "photo_nai",row.day)
		if not _life.memory.save():
			_life.together.feedback.emit(_life.memory.warning)
		saved.emit(i,row.manual)
