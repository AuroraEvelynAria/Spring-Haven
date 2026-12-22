extends RefCounted

## 只在两人都有空时，挑一张本次旅程拍过的照片。状态随 HomeLife 的暂停与中断走。
const JOBS := ["sofa_l","sofa_r"]
const CUSHION := 0.405
var owner := -1
var photo := {}
var viewing := -1.0
var guest := false
var screen: MeshInstance3D
var _life: Node
var _sofa: Node3D
var _stops := []
var _seat := [0.0,0.0]
var _side := [-1,1]
var _retry := 12.0
var _marked := false
var _finish_at := 10.0
var _spot := Transform3D.IDENTITY
var _image: Texture2D


func active() -> bool:
	return owner>=0


func _select() -> bool:
	var memory = _life.memory
	# 轮流翻相册，优先选没一起看过的抓拍。损坏的文件直接略过。
	for i in [1-memory.last_photographer,memory.last_photographer]:
		var album: Array = _life.phone.albums[i]
		for row in album.slice(0,6):
			if memory.photo_history[i].has(row.id) or row.day>memory.day:
				continue
			_image = _life.phone.texture(row)
			if _image:
				photo = row
				owner = i
				return true
	return false


func _approaches() -> bool:
	var nav: RID = _life._nav_map
	_stops.clear()
	var costs := []
	for n in 2:
		var desired := _sofa.to_global(Vector3((2*n-1)*0.82,0,0.84))
		var point := NavigationServer3D.map_get_closest_point(nav,desired)
		if desired.distance_to(point)>0.21:
			return false
		var length := []
		for actor in _life.agents:
			var path := NavigationServer3D.map_get_path(nav,actor.position,point,true)
			if path.is_empty() or path[-1].distance_to(point)>0.18:
				return false
			var distance := 0.0
			for j in range(1,path.size()):
				distance += path[j].distance_to(path[j-1])
			length.append(distance)
		costs.append(length)
		_stops.append(point)
	var reverse: bool = costs[0][1]+costs[1][0]<costs[0][0]+costs[1][1]
	for i in 2:
		var n := 1-i if reverse else i
		_side[i] = n*2-1
	return true


func consider(life: Node) -> bool:
	_life = life
	var memory = life.memory
	var phone = life.phone
	if active() or guest or life._clock<_retry or memory.photo_day==memory.day \
			or memory.hour<13.0 or memory.hour>20.85 or memory.stories.unsettled() \
			or life.offer!="" or life.sharing!="" or life._greet.max()>0 or life.sleeping.has(true) \
			or phone.active>=0 or phone._writing or phone.pending.has(true) or phone.bodies.size()!=2:
		return false
	if phone.albums[0].is_empty() and phone.albums[1].is_empty():
		return false
	_retry = life._clock+15.0
	_sofa = life._plan.movable.sofa.item
	if not _sofa.visible or not _approaches() or not _select():
		return false
	_spot = _sofa.global_transform
	_marked = false
	_finish_at = 9.7+0.61*(photo.id%3)
	life.dialogue.cancel()
	life.meeting = "album"
	life.quiet_title = ""
	for i in 2:
		var n := 0 if _side[i]<0 else 1
		life._plan.stations[JOBS[n]] = [_stops[n],_stops[n]+_sofa.global_basis.z*1.2+Vector3.UP]
		life._send(i,JOBS[n])
	return true


func tick(delta: float) -> void:
	if not _sofa.visible or not _sofa.global_transform.is_equal_approx(_spot):
		_life._finish()
		return
	for i in 2:
		if not _life.moving[i]:
			_seat[i] = minf(1.0,_seat[i]+delta*0.78)
	if viewing<0:
		if _seat.min()>=1.0:
			viewing = 0.0
		return
	viewing += delta
	if viewing>=5.6 and not _marked:
		_marked = true
		var memory = _life.memory
		memory.photo_day = memory.day
		memory.last_photographer = owner
		memory.stories.activity("album_ling" if owner==0 else "album_nai",memory.day)
		memory.viewed_photos[owner] = photo.id
		var history: Array = memory.photo_history[owner]
		history.push_front(photo.id)
		if history.size()>64:
			history.pop_back()
		if not memory.save():
			_life.together.feedback.emit(memory.warning)
	if viewing>_finish_at+1.95:
		_life.meetings_finished += 1
		_life._finish()


func stop() -> void:
	if not active():
		return
	_life.phone.bodies[owner].hide()
	if screen:
		screen.hide()
		screen.queue_free()
		screen = null
	for i in 2:
		_life.agents[i].call("command_stop")
		_life.moving[i] = false
		_life.agents[i].call("release_look")
		_life._plan.stations.erase(JOBS[i])
	_seat.fill(0.0)
	viewing = -1.0
	owner = -1
	_image = null
	photo = {}
	_retry = _life._clock+28.0


func _show_photo(body: Node3D) -> void:
	if screen:
		return
	var surface := StandardMaterial3D.new()
	surface.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.albedo_texture = _image
	var quad := QuadMesh.new()
	quad.size = Vector2(0.082,0.1093)
	quad.material = surface
	screen = MeshInstance3D.new()
	screen.mesh = quad
	screen.position.z = 0.0105
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(screen)


func _pulse(at: float, duration: float) -> float:
	return smoothstep(at,at+0.47,viewing)*(1.0-smoothstep(at+duration,at+duration+0.52,viewing))


func animate() -> void:
	var guests: Array = _life.visuals
	var close := smoothstep(0.0,1.6,viewing)*(1.0-smoothstep(_finish_at-1.0,_finish_at,viewing))
	for i in 2:
		if _seat[i]<=0:
			continue
		var doll = guests[i]
		var side: int = _side[i]
		var t: float = _seat[i]*(1.0-smoothstep(_finish_at+0.36*i,_finish_at+1.36+0.36*i,viewing))
		var x := lerpf(0.49,0.277 if doll.human else 0.34,close)
		var at := _sofa.to_global(Vector3(side*x,0,0.219))
		var facing := _sofa.global_basis*Basis(Vector3.UP,-side*(0.08+0.21*close))
		doll.settle(at,facing,CUSHION,t)
		if viewing<0:
			doll.focus_on(guests[1-i].face_anchor(),doll.seat_weight*0.75)
	if viewing<0:
		return
	var body: Node3D = _life.phone.bodies[owner]
	var lift := smoothstep(0.42,1.58,viewing)*(1.0-smoothstep(_finish_at-1.65,_finish_at-0.62,viewing))
	body.visible = lift>0.0
	if not body.visible:
		return
	_show_photo(body)
	var sign_x: int = _side[owner]
	var offer := _pulse(2.1,2.1)+_pulse(6.1,0.86)
	var local := Vector3(sign_x*(0.27-0.18*lift-0.07*offer),0.598+0.256*lift+0.018*offer,0.48+0.085*lift)
	if not guests[owner].human:
		local += Vector3(0.0,0.31,0.146)
	local.y += 0.006*sin(viewing*2.8)
	var normal := Vector3(sign_x*(0.12-0.38*offer),0.64,-1.0).normalized()
	body.global_transform = Transform3D(_sofa.global_basis*Basis.looking_at(-normal,Vector3.UP),_sofa.to_global(local))
	var palm := 0 if sign_x==1 else 1
	guests[owner].grasp(palm,body.to_global(Vector3(-sign_x*0.045,-0.031,0.003)),minf(1.0,lift*4.0))
	for i in 2:
		var doll = guests[i]
		if i!=owner:
			var touch := _pulse(2.26,0.56)
			if touch>0:
				doll.pointing = 1-palm
				doll.grasp(1-palm,body.to_global(Vector3(sign_x*0.022,0.014,0.018)),touch)
		var reply := _pulse(3.18 if i==owner else 3.85,1.12)
		var target := body.global_position.lerp(guests[1-i].face_anchor(),reply)
		doll.focus_on(target,smoothstep(0.0,0.6,lift))
		doll.head.rotation.z += _side[i]*(0.09*close+0.085*reply)
		if i!=owner:
			doll.head.rotation.x += 0.085*sin(viewing*10.0)*_pulse(4.86,0.62)


# 抬起和放回腿上时，以求解后的手掌为准，避免道具先于手指到位。
func attach() -> void:
	var body: Node3D = _life.phone.bodies[owner]
	if not body.visible:
		return
	var holder = _life.visuals[owner]
	var palm := 0 if _side[owner]==1 else 1
	body.global_position += holder.contact_point(palm)-holder.hand_goals[palm]
