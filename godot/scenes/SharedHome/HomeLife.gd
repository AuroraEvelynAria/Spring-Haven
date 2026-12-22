extends Node

signal speech(who: int, words: String)
signal activity_changed
signal record_playing(value: bool)
signal small_sound(kind: String)
signal meeting_planned(event: String)
var dialogue
var moment := preload("res://scenes/SharedHome/HomePhotoMoment.gd").new()
var reminiscence := preload("res://scenes/SharedHome/HomeRecollections.gd").new()
var phone := preload("res://scenes/SharedHome/HomePhone.gd").new()
var _topic := ""
var chat_first := 0
var _reply_at := 4.70
var _meeting_spots: Array = []
var _ordinary_day := 0

const Plan := preload("res://scenes/SharedHome/HomePlan.gd")
const Walker := preload("res://scenes/SharedHome/HomeWalker.gd")
const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const Together := preload("res://scenes/SharedHome/HomeTogether.gd")
const Atmosphere := preload("res://scenes/IndoorRoom/IndoorAtmosphere.gd")
const Stories := preload("res://scenes/SharedHome/HomeStories.gd")
const BEDS := ["tuck","bed"]
const NAMES := ["小玲","小奈"]
const JOBS := {
	"sofa_l":"沙发旁","sofa_r":"沙发旁",
	"fridge":"冰箱旁","washer":"洗衣机旁","nook":"翻看书页",
	"seat0":"餐椅旁","seat1":"餐椅旁","serve":"摆餐具","wipe":"收好抹布","sink":"收好碗碟",
	"book":"读书", "shelf":"挑书", "desk":"写手记", "tuck":"整理床铺", "bed":"床边休息", "bloom":"看看新叶",
	"cook":"准备点心", "dish":"摆盘", "tea":"沏茶", "leaf":"照料盆栽", "music":"选唱片",
	"east":"送茶", "west":"赴茶约", "meal_l":"等开饭", "meal_r":"等开饭",
	"window_l":"看风景", "window_r":"看风景",
}
const MEETINGS := {
	"tea":["east","west"], "window":["window_r","window_l"], "meal":["meal_r","meal_l"],
	"record":["music","west"], "bedroom":["tuck","bed"]
}

var agents: Array[CharacterBody3D] = []
var memory := Memory.new()
var together := Together.new()
var energy := [0.81,0.72]
var appetite := [0.32,0.23]
var _greet_count := [0,0]
var offer := ""
var _offer_due := 5.0
var _offer_until := 0.0
var _last_offer := ""
var visuals: Array[Walker] = []
var ready_to_live := false
var action := ["tea","book"]
var moving := [false,false]
var visits := [0,0]
var rooms_visited := [0,0]
var meeting := ""
var meetings_finished := 0
var failures := 0
var night := false
var paused := false
var lines: Array = []
var _plan: Plan
var _wait := [0.0,0.0]
var _greet := [0.0,0.0]
var _travel := [0.0,0.0]
var _clock := 0.0
var _next_meeting := 0.0
var _shared := -1.0
var episode := ""
var sleeping := [false,false]
var _beat := -1
var _morning := false
var _spinning := false
var guest_record := false
var soft_music := false
const Sight := preload("res://scenes/SharedHome/HomeSight.gd")
var chores := preload("res://scenes/SharedHome/HomeChores.gd").new()
var breakfast := preload("res://scenes/SharedHome/HomeBreakfast.gd").new()
var _region: NavigationRegion3D
var _mesh: NavigationMesh
var _seen_player := [false,false]
var _sight_delay := 0.0
var _glance_after := [0.0,0.0]
var _stretch_after := [0.0,0.0]
var _personal := [false,false]
var _settled := [0.0,0.0]
var _detour := ["",""]
var _quiet_until := 0.0
var _wave := [0.0,0.0]
var _tea_time := 0.0
var quiet_title := ""
var _title_until := 0.0
var _declined := false
var _prep := ""
var _rng := RandomNumberGenerator.new()
var _cup_time := 0.0
var _route_failed := false
var _nav_map := RID()
var _seated := false
var _served := false
var _serving := 0.0
var sharing := ""
var _share_at := 1.1
var _share_beat := 0


const ResidentProfiles := preload("res://scripts/domain/ResidentProfiles.gd")
var _traits := [0,0]

func setup(plan: Plan, region: NavigationRegion3D) -> void:
	_traits = [ResidentProfiles.profile("ling").trait,ResidentProfiles.profile("nai").trait]
	_plan = plan
	memory.habits.begin(memory.day)
	_region = region
	chores.setup(self,plan)
	chores.place_cups()
	breakfast.setup(self,plan,memory)
	together.setup(self,plan,memory)
	together.completed.connect(_helped)
	_rng.randomize()
	if memory.away.elapsed>0 or memory.away.pending!="":
		if memory.away.pending!="":
			action = MEETINGS[memory.stories.BOOK[memory.away.pending].place].duplicate()
		for i in 2:
			if bedtime(i):
				action[i] = BEDS[i]
			energy[i] = clampf(1.0-(memory.hour-7.0)*0.045,0.24,0.96)
			if memory.breakfast_day==memory.day and memory.breakfast_stage>=2 and memory.hour<11:
				appetite[i] = 0.1
	var scene := load("res://scenes/Exploration/Characters/LingAgent3D.tscn") as PackedScene
	for i in 2:
		var actor := scene.instantiate() as CharacterBody3D
		actor.name = "Ling" if i==0 else "Nai"
		actor.set("role_id","ling" if i==0 else "nai")
		actor.set("display_name",NAMES[i])
		actor.set("body_height",1.63)
		actor.set("body_radius",0.245)
		actor.set("load_local_placeholder_model",false)
		actor.set("enable_dynamic_avoidance",true)
		actor.set("avoidance_priority",0.6 if i==0 else 0.4)
		actor.set("move_speed",1.58 if i==0 else 1.42)
		actor.set("stopping_distance",0.22)
		actor.set("edge_probe_distance",0.33)
		actor.position = _plan.stations[action[i]][0]+Vector3.UP*0.04
		add_child(actor)
		actor.get_node("NameLabel").hide()
		var nav := actor.get_node("NavigationAgent3D") as NavigationAgent3D
		nav.path_desired_distance = 0.19
		nav.target_desired_distance = 0.12
		nav.time_horizon_agents = 0.74
		nav.neighbor_distance = 1.75
		var pivot := actor.get_node("VisualPivot") as Node3D
		for node in pivot.get_children():
			if node is MeshInstance3D:
				node.hide()
		var doll := Walker.new()
		pivot.add_child(doll)
		doll.setup(i==0)
		Atmosphere.add_contact(actor,Vector2(0.38,0.31))
		agents.append(actor)
		visuals.append(doll)
		actor.connect("destination_reached",_arrived.bind(i))
		actor.connect("movement_failed",_failed.bind(i))
	# 细网格只在小家内使用，不能改动探索场景的默认导航分辨率。
	_nav_map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_use_async_iterations(_nav_map,false)
	NavigationServer3D.region_set_use_async_iterations(region.get_rid(),false)
	NavigationServer3D.map_set_cell_size(_nav_map,0.05)
	NavigationServer3D.map_set_cell_height(_nav_map,0.05)
	NavigationServer3D.map_set_active(_nav_map,true)
	region.set_navigation_map(_nav_map)
	for actor in agents:
		actor.get_node("NavigationAgent3D").set_navigation_map(_nav_map)
	var mesh := new_mesh()
	_mesh = mesh
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh,source,region)
	NavigationServer3D.bake_from_source_geometry_data(mesh,source)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	if mesh.get_vertices().is_empty():
		push_error("没有生成室内导航网格")
		return
	region.navigation_mesh = mesh
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	ready_to_live = true
	var watching := not memory.stories.history.is_empty() and memory.entries.is_empty()
	if memory.away.pending!="":
		_next_meeting = 13.0
		_offer_due = 24.0
		for i in 2:
			if bedtime(i):
				_set_sleep(i,true)
			else:
				_wait[i] = 8.8
				agents[i].call("look_toward",_plan.stations[action[i]][1],7.0)
	elif breakfast.due() or bedtime(0) or bedtime(1) or watching or memory.stories.unsettled():
		_next_meeting = 7.0
		_offer_due = 32.0
		for i in 2:
			_solo(i)
	elif memory.entries.is_empty():
		_offer_due = 26.0
		_begin("tea","half")
	else:
		var last: int = int(memory.entries[0][2])
		var who: int = Memory.PARTNERS[last]
		var hint := memory.recall(who)
		if last==2:
			hint = "你叠的毯子还在床尾呢。" if memory.done("fold") else "今天也一起叠毯子吗？"
		elif last==5:
			hint = "早饭时的杯子都洗干净了，今天还来吗？"
		elif last==3:
			hint = "看，咱们一起浇的那盆花开了。"
		if memory.has_plate():
			hint = "回来啦。桌边那只盖着的盘子，是留给你的。"
		_send(who,Together.JOBS[last] if last<4 else "tea")
		_send(1-who,"book" if who==0 else "tea")
		speech.emit(who,hint)
		_next_meeting = 20.0


static func new_mesh() -> NavigationMesh:
	var mesh := NavigationMesh.new()
	mesh.agent_height = 1.7
	mesh.agent_radius = 0.35
	mesh.agent_max_climb = 0.10
	mesh.cell_size = 0.05
	mesh.cell_height = 0.05
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	return mesh


func rebuild_routes() -> void:
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(_mesh,source,_region)
	NavigationServer3D.bake_from_source_geometry_data(_mesh,source)
	_region.navigation_mesh = _mesh
	for i in 2:
		if i==chores.worker and action[i] in ["nook","wipe"]:
			chores.seconds = 0
			_plan.house.sync(memory.house)
			_send(i,action[i])
		elif moving[i] or action[i] in ["meal_l","meal_r","dish"]:
			_send(i,action[i])


func can_see(i: int, point: Vector3, subject: CollisionObject3D = null) -> bool:
	if not ready_to_live or sleeping[i] or visuals[i]._bed_time>0.1:
		return false
	var face := visuals[i].head
	var eye := face.to_global(Vector3(0,0,0.32))
	return Sight.sees(agents[i],eye,face.global_basis.z,point,subject)


func sees_friend(i: int) -> bool:
	return can_see(i,visuals[1-i].head.global_position,agents[1-i])


func observe(delta: float, player: CharacterBody3D) -> void:
	_sight_delay -= delta
	if _sight_delay>0 or not ready_to_live or paused:
		return
	_sight_delay = 0.19
	for i in 2:
		var spotted := player!=null and can_see(i,player.position+Vector3.UP*1.34,player)
		if spotted and not _seen_player[i] and _clock>_wave[i] and not moving[i] and meeting=="" and not together.active() and not breakfast.active():
			agents[i].call("look_toward",player.position,1.3)
			_greet[i] = 1.25
			_wave[i] = _clock+24.0
		_seen_player[i] = spotted
		if sleeping[i] or meeting!="" or together.active() or breakfast.active() or _greet[i]>0 or i==chores.worker:
			continue
		var other := 1-i
		if _reconsider(i,other):
			continue
		if moving[other] and _clock>=_glance_after[i] and not moving[i] and agents[i].position.distance_to(agents[other].position)<3.6 and sees_friend(i):
			visuals[i].glance_at(visuals[other].head.global_position)
			_glance_after[i] = _clock+13.0
		elif not moving[i] and _clock>=_stretch_after[i] and _wait[i]>2.8 and action[i] in [BEDS[i],"music","desk","leaf","bloom"]:
			if energy[i]<0.41 or memory.hour>20.7 or memory.hour<8.2:
				visuals[i].stretch()
				_stretch_after[i] = _clock+39.0+i*5.0


func _exit_tree() -> void:
	if _nav_map.is_valid():
		NavigationServer3D.free_rid(_nav_map)


func set_hold(value: bool) -> void:
	paused = value
	for actor in agents:
		actor.process_mode = Node.PROCESS_MODE_DISABLED if value else Node.PROCESS_MODE_INHERIT


func _send(i: int, job: String, personal := false, detour := "") -> void:
	_personal[i] = personal
	_detour[i] = detour
	_settled[i] = 0.0
	_set_sleep(i,false)
	action[i] = job
	moving[i] = true
	_travel[i] = 0.0
	agents[i].call("release_look")
	var start := agents[i].position
	# 沙发和茶几之间容不下两个人。另一位已经在桌东时，绕茶几南侧到西边。
	if job=="west" and action[1-i]=="east" and (start.x>-2.8 or start.z<1.35):
		agents[i].call("command_move_to",Vector3(-1.39,0,2.97),"past_sofa")
	else:
		agents[i].call("command_move_to",_plan.stations[job][0],job)
	activity_changed.emit()


func _arrived(label: String, _pos: Vector3, i: int) -> void:
	if label=="past_sofa" and action[i]=="west":
		agents[i].call("command_move_to",Vector3(-2.94,0,2.94),"around_table")
		return
	if label=="around_table" and action[i]=="west":
		agents[i].call("command_move_to",_plan.stations["west"][0],"west")
		return
	if label != action[i]:
		return
	moving[i] = false
	visits[i] += 1
	_wait[i] = _rng.randf_range(4.1,8.1)
	agents[i].call("look_toward",_plan.stations[label][1],7.0)
	if label=="east" and meeting=="tea":
		_cup_time = 23.0
		chores.place_cups(true)
		_plan.table_steam.position = _plan.cups[0].position+Vector3.UP*0.14
		_plan.table_steam.emitting = true
	activity_changed.emit()


func _failed(_reason: String, i: int) -> void:
	if moving[i]:
		if together.active() and i!=together.partner:
			agents[i].call("command_stop")
			moving[i] = false
			_wait[i] = 1.4
			return
		_route_failed = true


# 桌边碰面时按可走的距离分两侧。固定左右容易让先到的人堵住同伴的路。
func _meal_spots() -> Array:
	var costs := [0.0,0.0]
	for i in 2:
		for side in 2:
			var goal: Vector3 = _plan.stations[MEETINGS.meal[side]][0]
			var path := NavigationServer3D.map_get_path(_nav_map,agents[i].global_position,goal,true)
			if path.is_empty() or path[-1].distance_to(goal)>0.22:
				return MEETINGS.meal
			for step in range(1,path.size()):
				costs[i ^ side] += path[step].distance_to(path[step-1])
	return ["meal_l","meal_r"] if costs[1]+0.35<costs[0] else MEETINGS.meal


func _begin(event: String, id := "", topic_override := "", remembering := false) -> void:
	if not remembering:
		reminiscence.id = ""
		reminiscence.cue = ""
	moment.stop()
	if reminiscence.cue=="":
		dialogue.cancel()
	chat_first = 0
	_reply_at = 4.70
	_topic = ""
	offer = ""
	_serving = 0.0
	chores.cancel()
	meeting = event
	_meeting_spots = MEETINGS[event]
	# 已经一左一右站在窗边时，沿用各自的位置，避免迎面换位卡在对方和书桌之间。
	if event=="window" and (id!="" or remembering) and id!="warm" and agents[0].position.distance_to(_plan.stations.window_l[0])<1.1 and agents[1].position.distance_to(_plan.stations.window_r[0])<1.1:
		_meeting_spots = ["window_l","window_r"]
	_shared = -1.0
	episode = id
	soft_music = false
	quiet_title = ""
	_beat = -1
	lines = [] if id=="" else Stories.BOOK[id].lines
	_prep = ""
	if event=="tea":
		_served = false
		_clear_cups(true)
	if id in ["volume","warm"]:
		_prep = "music" if id=="volume" else "tea"
		_send(0,_prep)
		_send(1,"book")
		return
	if remembering or (id!="" and (id!="half" or memory.stories.seen.has(id))):
		if event=="meal":
			_meeting_spots = _meal_spots()
		for i in 2:
			_send(i,_meeting_spots[i])
		if remembering:
			_topic = topic_override
			meeting_planned.emit("reminisce")
		return
	_prep = {"tea":"tea","meal":"cook","window":"desk"}[event]
	_send(0,_prep)
	_send(1,"book" if event=="tea" else ("dish" if event=="meal" else "shelf"))
	if episode.is_empty():
		_topic = dialogue.recent_topic(event) if topic_override=="" else topic_override
		meeting_planned.emit(event)


func set_guest_seated(value: bool) -> void:
	_seated = value
	if value and meeting=="tea" and _shared>=0:
		_serve_guest()


func _serve_guest() -> void:
	if _served:
		return
	_served = true
	_plan.guest_cup.show()
	_plan.table_steam.position = _plan.guest_cup.position+Vector3.UP*0.14
	_plan.table_steam.emitting = true
	_serving = 3.4
	for actor in agents:
		actor.call("look_toward",Plan.TEA_SEAT,3.4)
	var words := "这杯是给你的。小心，还有点烫。"
	if memory.flavour>=0:
		words = "我记得，给你的是%s。" % Memory.TASTES[memory.flavour]
	elif memory.counts[4]>0:
		words = "老位置，杯子也给你留好啦。"
	if memory.bond[0]>=2:
		_plan.biscuits.show()
		if memory.flavour>=0:
			words = "你的%s，还给你留了两块饼干。" % Memory.TASTES[memory.flavour]
		else:
			words = "今天辛苦啦。两块小饼干都是你的。"
	speech.emit(0,words)
	if memory.record("visit"):
		together.feedback.emit("三个人的茶歇已写进手记" if memory.warning.is_empty() else memory.warning)


func invite() -> void:
	if not ready_to_live or paused:
		return
	if breakfast.active():
		together.feedback.emit("早饭还没收好，按 B 一起吧")
		return
	if together.active():
		if together.task=="tea" and together.phase==Together.Phase.FINISHED:
			together.finish()
		else:
			together.feedback.emit("先做完手里的事，或按 X 结束")
		return
	if meeting=="tea":
		speech.emit(0,"正好，一起喝一杯吧！")
		return
	_begin("tea")
	speech.emit(0,dialogue.cue("invite"))


func greet(i: int, eye: Vector3) -> void:
	if paused or not ready_to_live or sleeping[i] or breakfast.active() or _greet[i]>1.4:
		return
	if moment.active():
		speech.emit(i,"你也来看看？" if i==moment.owner else "我们在翻相册呢。")
		_greet[i] = 2.1
		return
	_greet[i] = 2.1
	agents[i].call("look_toward",eye,1.7)
	var words := "等我一下，茶马上就好。" if action[i]=="tea" else "回来啦，要不要一起坐会儿？"
	if i==1:
		words = "刚读到好玩的地方，待会儿讲给你听。" if action[i]=="book" else "你来得正好，陪我一会儿吧。"
	var memory_line := memory.recall(i)
	if _greet_count[i]%2==0 and not memory_line.is_empty():
		words = memory_line
	elif memory.bond[i]>=2:
		words = "我刚听见你的脚步声，就多拿了只杯子。" if i==0 else "读到好玩的地方，下意识就想念给你听。"
	_greet_count[i] += 1
	speech.emit(i,words)


func status(i: int) -> String:
	if not ready_to_live:
		return "安顿中"
	if sleeping[i]:
		return "睡着了"
	if moment.active():
		if moving[i]:
			return "去沙发旁"
		if moment.viewing<0:
			return "等"+NAMES[1-i]
		return "分享照片" if i==moment.owner else "一起看照片"
	if i==0 and episode=="volume" and _prep!="" and soft_music:
		return "调低音量"
	if breakfast.active():
		return breakfast.status(i)
	if i==chores.worker:
		return ("去" if moving[i] else "")+chores.label()
	if episode=="warm" and moving[i] and i==0 and _prep=="":
		return "去送热茶"
	if together.partner==i:
		if moving[i]:
			return "去"+Plan.ROOMS[Together.ROOMS[together.index]]+"找你"
		if together.phase==Together.Phase.READY:
			return "等你一起"
		return Together.TITLES[together.index]
	if _greet[i] > 0:
		return "和你打招呼"
	if _personal[i] and _detour[i]!="":
		return memory.habits.CARE[_detour[i]]
	if reminiscence.id!="":
		return "聊起旧事" if _shared>=0 else "去找"+NAMES[1-i]+"说说话"
	if _personal[i] and action[i]=="west":
		return "去听唱片" if moving[i] else "一起听唱片"
	if _shared >= 0:
		return {"tea":"一起喝茶","window":"一起看窗外","meal":"一起用餐","record":"聊唱片","bedroom":"床边说话"}[meeting]
	if action[i]==BEDS[i] and bedtime(i):
		return "准备睡觉"
	if moving[i]:
		var destination: Vector3 = _plan.stations[action[i]][0]
		return "去"+Plan.ROOMS[Plan.room_at(destination)]+" · "+JOBS[action[i]]
	if action[i] in ["west","east","meal_l","meal_r","window_l","window_r"]:
		return "歇一会儿" if meeting.is_empty() else "等"+NAMES[1-i]
	return JOBS[action[i]]


func _clear_cups(serving := false) -> void:
	_cup_time = 0.0
	_plan.biscuits.hide()
	_plan.guest_cup.hide()
	if serving:
		for cup in _plan.cups:
			cup.hide()
	else:
		chores.place_cups()
	_plan.table_steam.emitting = false


func _finish() -> void:
	reminiscence.id = ""
	reminiscence.cue = ""
	moment.stop()
	dialogue.cancel()
	chores.cancel()
	_personal = [false,false]
	if meeting=="tea" and _shared>=0:
		_plan.biscuits.hide()
		_plan.table_steam.emitting = false
		_cup_time = 3.0
	chores.place_cups()
	for half in _plan.cookie_halves:
		half.hide()
	episode = ""
	_beat = -1
	meeting = ""
	_prep = ""
	_shared = -1.0
	_next_meeting = _clock+_rng.randf_range(15.0,22.0)
	_wait = [1.4,3.6]
	activity_changed.emit()


func _together(delta: float) -> void:
	if reminiscence.cue!="" and not reminiscence.still_valid(self):
		_finish()
		return
	if _prep!="" and episode in ["volume","warm"]:
		if moving[0] or moving[1]:
			return
		if episode=="volume" and _wait[0]<3.3:
			soft_music = true
		if _wait[0]>1.0:
			return
		_prep = ""
		if episode=="warm":
			_send(0,"window_r")
		_send(1,_meeting_spots[1])
		return
	if not _prep.is_empty():
		if moving[0] or moving[1]:
			return
		if _wait[0] > 1.6:
			return
		_prep = ""
		speech.emit(0,dialogue.cue(meeting))
		if meeting=="meal":
			_meeting_spots = _meal_spots()
		_send(0,_meeting_spots[0])
		_wait[1] = 2.3
		return
	if action[1] != _meeting_spots[1]:
		if _wait[1] <= 0:
			speech.emit(1,dialogue.cue("reading" if meeting=="tea" else "coming"))
			_send(1,_meeting_spots[1])
		return
	if moving[0] or moving[1]:
		return
	if _shared < 0:
		_shared = 0.0
		if meeting=="tea":
			_clear_cups(true)
			if episode=="half":
				for half in _plan.cookie_halves:
					half.show()
				small_sound.emit("tea")
		for i in 2:
			agents[i].call("look_toward",agents[1-i].position,_duration())
		if _seated and meeting=="tea":
			_serve_guest()
		activity_changed.emit()
	if _serving>0.0:
		_serving -= delta
		if _serving<=0:
			for i in 2:
				agents[i].call("look_toward",agents[1-i].position,_duration()-_shared)
		return
	_shared += delta
	var beat := floori((_shared-0.72)/3.15)
	if beat>=0 and episode.is_empty():
		if lines.is_empty():
			lines = dialogue.resolve(_topic,[],reminiscence.pair())
			_reply_at = 0.72+reply_delay(lines[0],1-chat_first)
		beat = 1 if _shared>=_reply_at else 0
	if beat>_beat and beat<lines.size():
		_beat = beat
		if episode.is_empty():
			dialogue.mark(beat)
		speech.emit(_speaker(),lines[beat])
		if episode=="warm" and _beat==0:
			_plan.desk_tea.show()
			_tea_time = 38
		if episode in ["boat","sign","nest","wind","aloud"] and _beat==2:
			small_sound.emit("read")
	if _shared > _duration():
		var remembered := reminiscence.id
		var finished := remembered!="" and _beat>=1
		var decisions: Array = []
		if finished:
			decisions = reminiscence.record(self)
		elif episode=="" and remembered=="":
			memory.stories.activity("shared_"+meeting,memory.day)
		if episode=="" and _topic!="" and _topic==memory.habits.last_care:
			memory.habits.told = true
		if meeting=="tea":
			memory.house.cups_at = memory.house.stamp(memory.day,memory.hour)
		if episode!="":
			memory.stories.complete(episode,memory.day,memory.hour)
			_plan.show_stories(memory)
		if not memory.save():
			together.feedback.emit(memory.warning)
		if meeting=="meal" and remembered=="":
			appetite = [0.0,0.0]
		elif meeting=="tea":
			for i in 2:
				energy[i] = minf(1.0,energy[i]+0.16)
		meetings_finished += 1
		_finish()
		if finished:
			reminiscence.follow_up(self,remembered,decisions)


# 短问句可以很快接话，长句留够阅读时间。小玲比小奈慢半拍。
static func reply_delay(line: String, listener: int) -> float:
	var pause := 0.32 if listener==0 else 0.0
	if "…" in line:
		pause += 0.26
	elif line.ends_with("？"):
		pause -= 0.15
	return clampf(1.95+0.104*line.length()+pause,2.3,3.98)


func _duration() -> float:
	return 8.6 if episode.is_empty() else 0.72+lines.size()*3.15


func _speaker() -> int:
	var first: int = chat_first if episode.is_empty() else Stories.BOOK[episode].first
	return (first+maxi(0,_beat))%2


func _reaction(i: int) -> String:
	if _serving>0:
		return "give" if i==0 else "idle"
	if episode.is_empty():
		if meeting=="tea":
			return "hold_cup" if _beat>=0 and _speaker()==i else "sip"
		return "talk" if _beat>=0 and _speaker()==i else "idle"
	var tone: String = Stories.BOOK[episode].tone
	if episode=="warm" and i==0 and _beat<0:
		return "sip"
	if _beat<0:
		return "idle"
	if tone=="laugh" and _beat==lines.size()-1:
		return "laugh"
	if _speaker()==i:
		return "give" if tone=="give" and _beat==2 else "talk"
	if meeting=="tea":
		return "sip"
	return "nod" if _beat>0 else "idle"


func reserve_partner(i: int, job: String) -> void:
	offer = ""
	_declined = false
	_offer_due = _clock+42
	quiet_title = ""
	# 主动邀约时结束原计划，避免两个动作同时控制同一角色。
	_route_failed = false
	_finish()
	_serving = 0
	_clear_cups()
	for actor in agents:
		actor.call("command_stop")
	moving = [false,false]
	_greet[i] = 0.0
	_send(i,job)
	_solo(1-i)


func release_partner(i: int, serve: bool) -> void:
	agents[i].call("command_stop")
	moving[i] = false
	_wait[i] = 2.2
	_next_meeting = _clock+15.0
	if serve:
		_begin("tea")


func _helped(task: String) -> void:
	var i := together.partner
	energy[i] = minf(1.0,energy[i]+0.19)
	if task=="read":
		agents[i].call("look_toward",_plan.stations["desk"][0],2.4)


func _consider_invitation() -> void:
	if not offer.is_empty():
		if _clock>=_offer_until:
			offer = ""
			_declined = true
		return
	if _declined or memory.stories.unsettled() or memory.stories.quiet_music() or _clock<_offer_due or _next_meeting-_clock<8.0 or _greet.max()>0:
		return
	_offer_due = _clock+53.0
	var options := []
	if memory.page>0 and memory.page<Memory.PAGES.size():
		options.append("read")
	if memory.flavour>=0 and not memory.done("visit"):
		options.append("tea")
	if not memory.done("water"):
		options.append("water")
	if not memory.done("fold"):
		options.append("fold")
	if options.size()>1:
		options.erase(_last_offer)
	if options.is_empty():
		return
	offer = options.front()
	_last_offer = offer
	_offer_until = minf(_next_meeting-0.5,_clock+12.0)
	var who: int = Memory.PARTNERS[Memory.TASKS.find(offer)]
	var job: String = Together.JOBS[Memory.TASKS.find(offer)]
	if action[1-who]==job:
		offer = ""
		_offer_due = _clock+8.0
		return
	if action[who]!=job:
		_send(who,job)
	var question := ""
	match offer:
		"read": question = "我留着第 %d 页等你呢。要接着读吗？" % memory.next_page()
		"tea": question = "想喝%s吗？咱们一起泡一壶吧。" % Memory.TASTES[memory.flavour]
		"fold": question = "晒好的毯子有点长。能帮我拉住那头吗？"
		"water": question = "有个小花苞躲在叶子下面，要一起浇水吗？"
	speech.emit(who,question)


func mood(i: int) -> String:
	if sleeping[i]:
		return "好梦"
	if memory.stories.unsettled():
		return "想说点什么" if i==0 else "有点在意"
	if episode in ["volume","warm","sign"] and _shared>=0:
		return "心里暖暖的"
	if breakfast.active() and breakfast.phase>=breakfast.Phase.RISE:
		return "吃饱了"
	if energy[i]<0.31:
		return "有点困"
	if appetite[i]>0.7:
		return "肚子饿"
	if together.partner==i or _shared>=0:
		return "开心"
	return "自在" if energy[i]<0.72 else "精神好"


func bedtime(i: int) -> bool:
	var hour := memory.hour
	if hour<10 and memory.morning_cook()==1:
		return hour<(7.48 if i==0 else 6.3)
	if i==0:
		return hour>=22.6 or hour<6.3
	var early: bool = memory.stories.promised() and memory.day>memory.stories.seen.alarm
	return hour>=23.65 or hour<(6.55 if early else 7.6)


func _set_sleep(i: int, value: bool) -> void:
	if sleeping[i]==value:
		return
	sleeping[i] = value
	agents[i].get_node("Contact").visible = not value
	agents[i].collision_layer = 0 if value else 2
	agents[i].get_node("NavigationAgent3D").avoidance_enabled = not value
	if value:
		agents[i].call("release_look")
		_plan.set_sleeping(i,true)
	else:
		_plan.set_sleeping(i,false)
		energy[i] = maxf(energy[i],0.82)
		_wait[i] = 1.25
		if memory.hour<10:
			_morning = true



func _needs(i: int, delta: float) -> void:
	var resting: bool = not moving[i] and action[i]==BEDS[i] and i!=together.partner
	var rate := -0.005 if night else -0.003
	if sleeping[i]:
		rate = 0.072
	elif resting:
		rate = 0.025
	energy[i] = clampf(energy[i]+delta*rate,0.0,1.0)
	appetite[i] = minf(1.0,appetite[i]+delta*(0.023 if sleeping[i] else 0.006))
	if not moving[i] and i!=together.partner and action[i]=="cook" and meeting=="":
		appetite[i] = maxf(0.0,appetite[i]-delta*0.086)


# 每人独立收尾。玩家预约优先，空闲的同伴仍可先睡。
func _solo(i: int) -> void:
	if bedtime(i):
		if sleeping[i]:
			return
		if action[i]!=BEDS[i]:
			_send(i,BEDS[i])
		elif not moving[i]:
			_set_sleep(i,true)
		return
	_set_sleep(i,false)
	if not moving[i] and _wait[i]<=0 and _greet[i]<=0:
		_choose(i)


func _quiet(id: String) -> void:
	if memory.stories.seen.get(id,0)==memory.day:
		return
	quiet_title = Stories.BOOK[id].title
	_title_until = _clock+4.2
	memory.stories.complete(id,memory.day,memory.hour)
	if not memory.save():
		together.feedback.emit(memory.warning)


func kept_lamp() -> void:
	if memory.hour>21.0 and not together.active():
		_quiet("nightlight")


# 一次只分享一段。两个人都醒着、手里没有忙别的事，才来和玩家说话。
func _share() -> void:
	if _clock<_share_at:
		return
	var away := memory.away
	var id := away.pending
	var data: Dictionary = Stories.BOOK[id]
	var pair: Array = away.SHARES.get(id,[data.first,"你回来啦。我们把「"+data.title+"」写在手记里了，一起看看？"])
	if id=="packed" and not memory.has_plate():
		pair = [1,"之前留给你的那份吐司底下，小玲画了一颗草莓。","我画在小奈写的便签上啦。"]
	if id in ["secret","crease"] and not memory.stories.unsettled():
		pair = away.SHARES.jam
	if id=="alarm" and not memory.stories.promised():
		pair = away.SHARES.dawn
	var who := (int(pair[0])+_share_beat)%2
	var camera := get_viewport().get_camera_3d()
	if camera and camera.projection==Camera3D.PROJECTION_PERSPECTIVE and not _seen_player[who]:
		return
	sharing = id
	_greet[who] = 2.25
	if _share_beat==0 and id in ["bell","ribbons"]:
		small_sound.emit("chime")
	if camera and camera.projection==Camera3D.PROJECTION_ORTHOGONAL:
		agents[who].call("look_toward",camera.global_position,3.9)
		if sees_friend(1-who):
			agents[1-who].call("look_toward",agents[who].position,3.5)
	speech.emit(who,pair[_share_beat+1])
	_share_at = _clock+4.1
	_next_meeting = _clock+7.0
	_offer_due = _clock+17.0
	_share_beat += 1
	if _share_beat>=pair.size()-1:
		away.pending = ""
		memory.save()


func _routine(delta: float) -> void:
	var awake := not bedtime(0) and not bedtime(1)
	for i in 2:
		if sleeping[i] and not bedtime(i):
			_set_sleep(i,false)
	if not awake:
		offer = ""
	elif _morning:
		_morning = false
		_next_meeting = _clock+2.2
		_offer_due = _clock+28
	var hour := memory.hour
	if breakfast.due():
		breakfast.start()
		return
	if chores.active():
		chores.tick(delta)
		return
	if awake and memory.away.pending!="" and _greet.max()<=0 and offer.is_empty():
		_share()
		if sharing!="" or _clock<_share_at:
			return
	if awake and moment.consider(self):
		return
	if awake and reminiscence.consider(self):
		return
	if awake and hour<22.2 and _clock>=_next_meeting and _greet.max()<=0:
		var id := memory.stories.choose(memory.day,hour,action,appetite.max(),_rng)
		# 剧本库总有可重播的故事。给两个人留一次主动闲聊的机会，避开和解和约定。
		if hour>=14 and hour<21 and _ordinary_day!=memory.day and not memory.stories.unsettled() and id not in ["crease","sign","volume","alarm","dawn","encore"]:
			# 给第一次分点心留出一个下午。还没说出口时不会提前写入任何偏好。
			if memory.day>=2 and memory.aside.is_empty() and memory.favors.is_empty():
				_ordinary_day = memory.day
				_begin("meal","","meal")
				return
			var event: String = ["tea","window","meal"][memory.day%3]
			var recall: String = dialogue.recall_key()
			if recall!="":
				event = dialogue.Phrases.occasion(recall)
			var topic: String = dialogue.recent_topic(event)
			var key: String = dialogue.plan_aside(topic)
			if key!="" or (id=="" and hour>=16):
				_ordinary_day = memory.day
				if key!="":
					event = dialogue.Phrases.occasion(key)
				_begin(event)
				return
		if id!="":
			_begin(Stories.BOOK[id].place,id)
			return
		_next_meeting = _clock+9.0
	if awake and hour<21.9:
		_consider_invitation()
		if chores.start():
			return
	for i in 2:
		if not offer.is_empty() and Memory.PARTNERS[Memory.TASKS.find(offer)]==i:
			continue
		_solo(i)


# 临时改主意前要亲眼看到同伴在做什么。预约、就寝与已开始的家务优先。
func _reconsider(i: int, other: int) -> bool:
	if not _personal[i] or _detour[i]!="" or moving[other] or sleeping[other] or not offer.is_empty() or _settled[i]>=2.1:
		return false
	if memory.habits.changed[i]!="" or memory.habits.finished[i] or bedtime(i) or sharing!="":
		return false
	var why := ""
	if i==0 and action[i]=="music" and visuals[other].book.visible and not memory.done("water"):
		why = "quiet"
	elif action[other]=="cook" and action[i] not in ["dish","cook"] and other!=chores.worker:
		why = "plates"
	if why=="" or not sees_friend(i):
		return false
	if why=="quiet":
		_quiet_until = _clock+14.0
	_send(i,"leaf" if why=="quiet" else "dish",true,why)
	return true


func _practice(i: int, delta: float) -> void:
	if not _personal[i] or moving[i] or sleeping[i] or _greet[i]>0 or _settled[i]>=2.1:
		return
	_settled[i] += delta
	if _settled[i]<2.1:
		return
	var habits := memory.habits
	var finished_before: bool = habits.finished[i]
	habits.practice(i,action[i],memory.hour)
	var suffix := "_ling" if i==0 else "_nai"
	if _detour[i]!="":
		habits.helped(i,_detour[i])
		memory.stories.activity("care_quiet" if _detour[i]=="quiet" else "plates"+suffix,memory.day)
		quiet_title = NAMES[i]+" · "+habits.CARE[_detour[i]]
		_title_until = _clock+3.4
	else:
		var job: String = "leaf" if action[i]=="bloom" else action[i]
		if job not in habits.JOBS or (finished_before==habits.finished[i] and memory.stories.latest(job+suffix)==memory.day):
			return
		memory.stories.activity(job+suffix,memory.day)
	if not memory.save():
		together.feedback.emit(memory.warning)


func _choose(i: int) -> void:
	var options := [BEDS[i],"bloom","music","leaf","dish","desk","shelf","cook","book"]
	var hour := memory.hour
	if i==1 and hour>=22.6:
		# 小玲已经休息，小奈在书房读完最后一章。
		_send(i,"book" if action[i]!="book" else "desk")
		return
	var room := Plan.room_at(agents[i].position)
	var intent := memory.habits.intention(i,hour)
	# 茶杯留在客厅时，先帮泡茶的小玲收拾，再回到自己的计划。
	if i==1 and memory.house.cups_at>0 and hour>=8.6 and hour<21.8:
		intent = ""
	if intent!="" and intent!=action[1-i] and energy[i]>=0.31 and appetite[i]<=0.7:
		if intent=="music" and (sleeping[1-i] or memory.stories.quiet_music() or _clock<_quiet_until):
			intent = ""
		if intent=="leaf" and memory.done("water"):
			intent = "bloom"
		if intent!="" and intent!=action[1-i]:
			_send(i,intent,true)
			return
	var best := -1.0
	var pick := "desk"
	for job in options:
		if job==action[i] or job==action[1-i] or Plan.room_at(_plan.stations[job][0])==room:
			continue
		if job=="music" and (memory.stories.quiet_music() or sleeping[1-i] or hour<8 or _clock<_quiet_until):
			continue
		var score := _rng.randf()+memory.habits.affinity(i,job)+ResidentProfiles.interest(_traits[i],job)
		if hour<9.5 and job in (["cook","tea","leaf"] if i==0 else ["dish","bloom"]):
			score += 0.64
		if hour>=11.4 and hour<13 and job==("cook" if i==0 else "dish"):
			score += 0.92
		if hour>=14 and hour<17 and job in (["bloom","desk"] if i==0 else ["book","shelf"]):
			score += 0.4
		if hour>=17 and hour<21 and i==0 and job=="music":
			score += 0.44
		if (i==1 and job in ["book","shelf","desk"]) or (i==0 and job in ["cook","leaf","music"]):
			score += 0.21
		if night and job in ["bed","music","book"]:
			score += 0.32
		if job==BEDS[i] and energy[i]<0.31:
			score += 2.0
		elif job=="cook" and appetite[i]>0.7:
			score += 1.4
		elif job=="book" and i==1 and memory.page>0:
			score += 0.18
		elif job=="leaf" and memory.done("water"):
			continue
		if Plan.room_at(_plan.stations[job][0]) == Plan.room_at(agents[1-i].position if action[1-i] in moment.JOBS else _plan.stations[action[1-i]][0]):
			score *= lerpf(0.24,1.32,minf(memory.stories.closeness()/12.0,1))
		if score>best:
			best = score
			pick = job
	_send(i,pick,true)


func _process(delta: float) -> void:
	if paused or not ready_to_live:
		return
	_clock += delta
	if sharing!="" and (_clock>=_share_at or breakfast.active() or meeting!="" or together.active()):
		sharing = ""
	if _clock>_title_until:
		quiet_title = ""
	_tea_time -= delta
	if _tea_time<=0:
		_plan.desk_tea.hide()
	for i in 2:
		_needs(i,delta)
		_practice(i,delta)
		rooms_visited[i] |= 1 << Plan.room_at(agents[i].position)
		_wait[i] -= delta
		_greet[i] -= delta
		if moving[i]:
			_travel[i] += delta
			if _travel[i] > 18.0:
				_route_failed = true
	if _route_failed:
		failures += 1
		_route_failed = false
		if breakfast.active():
			breakfast.interrupt()
		if together.active():
			together.finish(true)
			together.feedback.emit("路被挡住了。换个位置再一起试试吧。")
		for i in 2:
			agents[i].call("command_stop")
			moving[i] = false
		_finish()
	if together.active():
		var other := 1-together.partner
		_solo(other)
		together.tick(delta)
	elif breakfast.active():
		breakfast.tick(delta)
	elif moment.active():
		moment.tick(delta)
	elif meeting != "":
		_together(delta)
	else:
		_routine(delta)
	phone.tick(delta)
	var playing := meeting=="record" and _shared>=0.0
	for i in 2:
		if _personal[i] and action[i]=="music" and not moving[i] and not sleeping.has(true) and not memory.stories.quiet_music():
			playing = true
	if episode=="volume" and not moving[0]:
		playing = true
	if episode=="encore" and _beat<3:
		playing = false
	playing = playing or guest_record
	if playing!=_spinning:
		_spinning = playing
		record_playing.emit(playing)
	if playing:
		_plan.vinyl.rotation.y -= delta*3.49
	if episode=="half" and _shared>=0:
		var split := smoothstep(6.98,7.72,_shared)
		for i in 2:
			_plan.cookie_halves[i].position.x = -3.33+(i*2-1)*(0.054+split*0.099)
			_plan.cookie_halves[i].rotation.y = (i*2-1)*split*0.31
	_plan.steam.emitting = not moving[0] and action[0]=="tea"
	if _cup_time>0:
		_cup_time -= delta
		if _cup_time<=0:
			_clear_cups()
	for i in 2:
		var actor := agents[i]
		var velocity := Vector2(actor.velocity.x,actor.velocity.z).length()
		var pose: String = "idle" if moving[i] else action[i]
		if pose==BEDS[i] and together.partner!=i:
			pose = "rest"
		if i==together.partner and together.phase==Together.Phase.WORK and together.task=="water":
			pose = "water"
		if moving[i] and action[i]=="east":
			pose = "carry"
		if episode=="warm" and i==0 and _prep=="":
			pose = "sip"
		if episode=="volume" and i==0 and soft_music and _shared<0:
			pose = "give"
		if _shared>=0:
			pose = _reaction(i)
			if meeting=="window" and _shared>6.5:
				actor.call("look_toward",_plan.stations[action[i]][1],1.0)
		if _greet[i]>0:
			pose = "greet"
		if i==chores.worker:
			pose = chores.pose()
		if breakfast.active():
			pose = breakfast.pose(i)
		if moment.active() and not moving[i]:
			pose = "album"
		if phone.active==i:
			pose = "photo"
		visuals[i].pose(delta,velocity,"sleep" if sleeping[i] else pose)
		if _shared>=0 and episode.is_empty() and _beat>=0 and _serving<=0 and i!=_speaker():
			var elapsed := _shared-(0.72 if _beat==0 else _reply_at)
			var listen := smoothstep(0.34,0.83,elapsed)*(1.0-smoothstep(0.93,1.47,elapsed))
			if lines[_beat].ends_with("？"):
				visuals[i].head.rotation.z += listen*(0.16 if i==1 else -0.12)
			else:
				visuals[i].head.rotation.x += listen*0.14
		if breakfast.active():
			breakfast.animate(i)
		if sleeping[i]:
			_plan.covers[i].scale.z = 0.04+0.96*smoothstep(0.68,1.0,visuals[i]._bed_time)
			_plan.covers[i].scale.y = 1.0+0.012*sin(_clock*2.14+i)
	chores.animate(delta)
	phone.pose()
	if moment.active():
		moment.animate()
	for doll in visuals:
		if doll.human:
			doll.human.follow(doll,delta)
	if moment.active():
		moment.attach()
