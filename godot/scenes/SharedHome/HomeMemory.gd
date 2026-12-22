extends RefCounted

## 只保存完成的活动和有限的游戏状态，不存对话文本或用户输入。
const TASKS := ["tea","read","fold","water","visit","breakfast"]
const PARTNERS := [0,1,1,0,0,0]
const TASTES := ["原味红茶","蜂蜜红茶","柠檬红茶"]
const BOOK := "沿河的末班车"
const PAGES := [
	"车票背面，铅笔写着一行字：过了第三座桥，就能看见我家。",
	"第一座桥下，我看见一条小船。船上躺着一只熟睡的黄狗。",
	"第二座桥下，卖花的人正把最后一束雏菊送给卖鱼的人。",
	"第三座桥到了。我把脸贴在车窗上，却只看见一片黑。",
	"司机把车停了一会儿，说，这条街的路灯总要慢半拍。",
	"一盏，两盏。河那头的窗子亮起来，在水里轻轻地晃。",
	"靠窗的那个人正朝我挥手。她另一只手里还举着锅铲。",
	"我翻过车票，在那行字下面添了两个字。到家。",
]
const LIMIT := 12
const MAX_SAVE_BYTES := 96 * 1024 # 每类最多 64 个待同步日期，兼容原 v6 手记。
const Catalog := preload("res://scenes/SharedHome/HomeCatalog.gd")
const Away := preload("res://scenes/SharedHome/HomeAway.gd")
const Household := preload("res://scenes/SharedHome/HomeHousehold.gd")
const Habits := preload("res://scenes/SharedHome/HomeHabits.gd")
var habits := Habits.new()
var house := Household.new()
var away := Away.new()
var furniture := {}
var stories := preload("res://scenes/SharedHome/HomeStories.gd").new()
var day := 1
var photo_day := 0
var last_photographer := 1
var viewed_photos := [0,0]
var photo_history := [[],[]]
var hour := 17.4
var flavour := -1
var page := 0
var counts := [0,0,0,0,0,0]
var last_day := [0,0,0,0,0,0]
var bond := [0,0]
var entries: Array = []
var local_only := false
# 单向摘要用于跨次去重，不保存模型对白正文。
var spoken: Array = []
var angles := 0
const Phrases := preload("res://scenes/SharedHome/HomePhrases.gd")
# [片段编号，第一次说起的日期，再次提起的日期（0 为尚未提起）]
const ASIDE_LIMIT := 8
var asides: Array = []
var voices: Array = []
var aside: Array:
	get:
		return asides.front() if not asides.is_empty() else []
# [偏好编号，听见的日期，实际递过去的日期]。保留最近几次，不存原始台词。
const FAVORS := {
	"crisp":[1,"小玲把最脆的焦边留给了小奈。","焦边归我"],
	"toast":[0,"小奈挑了烤得最深的那一角，推到小玲手边。","焦边归我"],
	"split":[1,"小玲把碎点心也分成两份，给小奈的那份稍微多一点。","碎的也算"],
	"sugar":[0,"小奈给小玲留了半勺糖，没盖住茶香。","半勺就够"],
}
var favors: Array = []

# 已写入心织的最后一天。用户之后删除的记忆不会在下次回家时重新导入。
var synced_days := {}
var layout := 0
var breakfast_day := 0
var breakfast_stage := 0
var breakfast_help := 0
var cook := 0
var warning := ""
var _path := ""
var _protected := false
var _recovered := false


func open(path: String) -> void:
	_path = path
	if path.is_empty():
		return
	if _read(path):
		return
	if not _protected and _read(path+".bak"):
		_recovered = true
		warning = "已从备份找回小家手记"
		return
	if FileAccess.file_exists(path) or FileAccess.file_exists(path+".bak"):
		_protected = true
		warning = "手记无法读取，已保留原文件。本次进度仅在屋内有效。"


func _integer(v: Variant, lo: int, hi: int) -> bool:
	return (v is float or v is int) and is_finite(v) and v>=lo and v<=hi and int(v)==v


func _read(path: String) -> bool:
	var f := FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()>MAX_SAVE_BYTES:
		return false
	var json := JSON.new()
	if json.parse(f.get_as_text())!=OK or not json.data is Dictionary:
		return false
	var data: Dictionary = json.data
	if not _integer(data.get("version"),1,6):
		_protected = _integer(data.get("version"),7,1000000)
		return false
	if not _integer(data.get("day"),1,1000000) or not _integer(data.get("minute"),0,1439):
		return false
	if not _integer(data.get("flavour"),-1,2) or not _integer(data.get("page"),0,PAGES.size()):
		return false
	var current := int(data.version)>=3
	if data.version>=4 and not _integer(data.get("cook"),0,1):
		return false
	var tasks := TASKS.size() if current else 5
	if current and (not _integer(data.get("layout"),0,2) or not _integer(data.get("breakfast_day"),0,int(data.day))
			or not _integer(data.get("breakfast_stage"),0,3) or not _integer(data.get("breakfast_help"),0,31)):
		return false
	for key in ["counts","last_day","bond"]:
		var values: Variant = data.get(key)
		if not values is Array or values.size()!=(2 if key=="bond" else tasks):
			return false
		for value in values:
			if not _integer(value,0,int(data.day) if key=="last_day" else 10000000):
				return false
	if not data.get("entries") is Array or data.entries.size()>LIMIT or not data.get("local_only") is bool:
		return false
	for row in data.entries:
		if not row is Array or row.size()!=4 or not _integer(row[0],1,int(data.day)) or not _integer(row[1],0,1439):
			return false
		if not _integer(row[2],0,tasks-1) or not _integer(row[3],0,31 if row[2]==5 else PAGES.size()):
			return false
		if (row[2]==0 and row[3]>=TASTES.size()) or (row[2]==1 and row[3]<1):
			return false
	var household := Household.new()
	var personal := Habits.new()
	if not personal.restore(data.get("habits",{}),int(data.day),_integer):
		return false
	if data.version>=6 and not household.restore(data.get("house"),int(data.day),_integer):
		return false
	var report := Away.new()
	if data.version>=5:
		if not data.get("furniture") is Dictionary or data.furniture.size()>Catalog.TITLES.size():
			return false
		for key in data.furniture:
			if not Catalog.valid(key,data.furniture[key],_integer):
				return false
		if not report.restore(data.get("away"),int(data.day),_integer):
			return false
	if data.version>=2 and not stories.restore(data.get("stories"),int(data.day),_integer):
		return false
	house = household
	habits = personal
	away = report
	furniture = data.get("furniture",{})
	for key in furniture:
		furniture[key] = furniture[key].map(func(n): return int(n))
	day = int(data.day)
	var shared = data.get("photo_moment",[])
	if shared is Array and shared.size()==4 and _integer(shared[0],1,day) and _integer(shared[1],0,1) \
			and _integer(shared[2],0,999999999) and _integer(shared[3],0,999999999):
		photo_day = int(shared[0])
		last_photographer = int(shared[1])
		viewed_photos = [int(shared[2]),int(shared[3])]
		var history = data.get("photo_history",[])
		photo_history = [[],[]]
		for i in 2:
			if history is Array and history.size()==2 and history[i] is Array:
				for id in history[i].slice(0,64):
					if _integer(id,1,999999999) and not photo_history[i].has(int(id)):
						photo_history[i].append(int(id))
			if viewed_photos[i]>0 and not photo_history[i].has(viewed_photos[i]):
				photo_history[i].push_front(viewed_photos[i])
	hour = float(data.minute)/60.0
	flavour = int(data.flavour)
	page = int(data.page)
	counts = data.counts.map(func(n): return int(n))
	last_day = data.last_day.map(func(n): return int(n))
	if current:
		cook = int(data.cook) if data.version>=4 else 0
		layout = int(data.layout)
		breakfast_day = int(data.breakfast_day)
		breakfast_stage = int(data.breakfast_stage)
		breakfast_help = int(data.breakfast_help)
	else:
		counts.append(0)
		last_day.append(0)
	bond = data.bond.map(func(n): return int(n))
	entries = data.entries
	local_only = data.local_only
	spoken = []
	var recent = data.get("spoken",[])
	if recent is Array and recent.size()<=32:
		for digest in recent:
			if digest is String and digest.length()==16 and digest.is_valid_hex_number():
				spoken.append(digest)
	angles = int(data.get("angles",0)) if _integer(data.get("angles"),0,3) else 0
	_restore_favors(data.get("favors",[]))
	_restore_asides(data)
	synced_days = {}
	if data.get("synced_days") is Dictionary:
		for id in data.synced_days:
			if id is String and _integer(data.synced_days[id],1,stories.latest(id)):
				synced_days[id] = int(data.synced_days[id])
	stories.discard_synced(synced_days)
	return true


func _restore_asides(data: Dictionary) -> void:
	asides = []
	voices = []
	var samples = data.get("voices",[])
	if samples is Array and samples.size()<=16:
		for key in samples:
			if key is String and key.length()==16 and key.is_valid_hex_number():
				voices.append(key)
	var rows = data.get("asides",[data.get("aside",[])])
	if not rows is Array or rows.size()>ASIDE_LIMIT:
		return
	for row in rows:
		if not row is Array or row.size()!=3 or not row[0] is String or not Phrases.ASIDES.has(row[0]):
			continue
		if not _integer(row[1],1,day) or not _integer(row[2],0,day):
			continue
		if row[2]!=0 and int(row[2])-int(row[1]) not in [2,3,4,5]:
			continue
		if aside_row(row[0]).is_empty():
			asides.append([row[0],int(row[1]),int(row[2])])


func aside_row(key: String) -> Array:
	for row in asides:
		if row[0]==key:
			return row
	return []


func remember_aside(key: String) -> bool:
	if not Phrases.ASIDES.has(key):
		return false
	var existing := aside_row(key)
	if not existing.is_empty():
		# 重复一句也不能把最初的那天往后推。
		if day-maxi(existing[1],existing[2])<=5:
			return false
		asides.erase(existing)
	asides.push_front([key,day,0])
	if asides.size()>ASIDE_LIMIT:
		asides.pop_back()
	return true


func _restore_favors(value: Variant) -> void:
	favors.clear()
	if not value is Array or value.size()>6:
		return
	for item in value:
		if not item is Array or item.size()!=3 or not item[0] is String or not FAVORS.has(item[0]):
			continue
		if not _integer(item[1],1,day) or not _integer(item[2],0,day):
			continue
		if item[2]!=0 and (item[2]<=item[1] or item[2]>item[1]+5):
			continue
		if favors.is_empty() or int(item[1])<int(favors.back()[1]):
			favors.append([item[0],int(item[1]),int(item[2])])


func notice_taste(key: String, response: String) -> void:
	var choice := ""
	match key:
		"corner":
			# 小玲先认领了焦边。小奈也开口讨过，才轮到小玲让给她。
			choice = "toast"
			for clue in ["我也喜欢","我也想","分我","给我留","也想吃","我也要","我也爱","我也馋","我要一半"]:
				if clue in response and not ("不喜欢" in response or "不用" in response or "不要" in response):
					choice = "crisp"
					break
		"broken": choice = "split"
		"sugar": choice = "sugar"
	if choice=="" or (not favors.is_empty() and favors[0][1]>=day):
		return
	favors.push_front([choice,day,0])
	if favors.size()>6:
		favors.pop_back()


func next_favor() -> String:
	for item in favors:
		if item[2]==day:
			return ""
	for item in favors:
		if item[2]==0 and day-item[1] in [1,2,3,4,5]:
			return item[0]
	return ""


func leave_favor(kind: String) -> bool:
	if kind=="" or kind!=next_favor():
		return false
	for item in favors:
		if item[0]==kind and item[2]==0 and day>item[1]:
			item[2] = day
			stories.activity("favor_"+kind,day)
			return true
	return false


func save() -> bool:
	if _protected or _path.is_empty():
		return not _protected
	var data := {"version":6,"habits":habits.snapshot(),"house":house.snapshot(),"away":away.snapshot(),"furniture":furniture,
		"synced_days":synced_days,
		"photo_moment":[photo_day,last_photographer,viewed_photos[0],viewed_photos[1]],"photo_history":photo_history,
		"cook":cook,"layout":layout,"breakfast_day":breakfast_day,
		"breakfast_stage":breakfast_stage,"breakfast_help":breakfast_help,"stories":stories.snapshot(),"day":day,"minute":clampi(floori(hour*60.0+0.000001),0,1439),"flavour":flavour,
		"page":page,"counts":counts,"last_day":last_day,"bond":bond,"entries":entries,
		"local_only":local_only,"spoken":spoken,"angles":angles,"aside":aside,"asides":asides,"voices":voices,"favors":favors}
	var target := ProjectSettings.globalize_path(_path)
	var tmp := target+".%d.tmp" % OS.get_process_id()
	var payload := JSON.stringify(data)
	if payload.to_utf8_buffer().size()>MAX_SAVE_BYTES:
		warning = "手记超出存档容量，已保留上次进度"
		return false
	var ok := _commit(target,tmp,payload)
	if not ok:
		if FileAccess.file_exists(tmp):
			DirAccess.remove_absolute(tmp)
		warning = "手记暂时无法保存，请检查存储空间"
	else:
		warning = ""
		_recovered = false
	return ok


func _commit(target: String, tmp: String, payload: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(target.get_base_dir())!=OK:
		return false
	var f := FileAccess.open(tmp,FileAccess.WRITE)
	if not f:
		return false
	f.store_string(payload)
	f.close()
	if FileAccess.get_file_as_string(tmp)!=payload:
		return false
	var rotate := not _recovered and FileAccess.file_exists(target)
	if rotate and DirAccess.rename_absolute(target,target+".bak")!=OK:
		return false
	if DirAccess.rename_absolute(tmp,target)==OK:
		return true
	if rotate:
		DirAccess.rename_absolute(target+".bak",target)
	return false


func done(task: String) -> bool:
	return last_day[TASKS.find(task)]==day


# 起床前就能确定当天分工。开火后锁定，存档、重新寻路都不会重新抽签。
func morning_cook() -> int:
	if breakfast_day==day:
		return cook
	if stories.unsettled() or stories.promised() or stories.quiet_music():
		return 0
	if day-int(stories.seen.get("apron",-4))<3:
		return 0
	var yesterday := day-1
	if breakfast_day==yesterday and breakfast_stage==3 and cook==0:
		for event in ["nightlight","breakfast","toast","warm","pillow","berry"]:
			if stories.seen.get(event,0)==yesterday:
				return 1
	return 0


func start_breakfast() -> void:
	if breakfast_day!=day:
		cook = morning_cook()
		breakfast_day = day
		breakfast_help = 0
		breakfast_stage = 0
	house.cook(day)


func yesterday_plate() -> String:
	var yesterday := day-1
	if yesterday<1 or stories.seen.get("packed",0)!=yesterday:
		return ""
	if stories.seen.get("found",0)==yesterday:
		return "found"
	if yesterday in [house.snack_day,house.previous_snack]:
		return "snack"
	return "left"


func breakfast_story() -> String:
	var s := stories
	if s.unsettled():
		return "jam"
	if s.quiet_music() and day>s.seen.volume:
		return "sign"
	if s.seen.get("found",-1)==day-1:
		return "thanks"
	if cook==1:
		return "turn"
	if s.seen.has("daisy") and s.seen.daisy<day and not s.seen.has("thirst"):
		return "thirst"
	if s.seen.has("pillow") and s.seen.pillow<day and not s.seen.has("bakery"):
		return "bakery"
	var plate := yesterday_plate()
	if plate in ["left","snack"] and s.seen.get(plate,-1)!=day-1:
		return plate
	if s.seen.has("breakfast") and not s.seen.has("toast"):
		return "toast"
	return ["eggs","toast","berry","crumbs"][day%4]


func finish_eating(story: String) -> void:
	stories.complete(story,day,hour)
	if (breakfast_help & 4)==0:
		stories.complete("packed",day,hour)
	breakfast_stage = 2


func has_plate() -> bool:
	return stories.seen.get("packed",0)==day and stories.seen.get("found",0)!=day


func advance(value: float) -> bool:
	var tomorrow := value<hour-12.0
	hour = value
	if tomorrow:
		day += 1
		habits.begin(day)
		save()
	return tomorrow


func stage(i: int) -> String:
	return "心有灵犀" if bond[i]>=6 else ("渐有默契" if bond[i]>=2 else "初识日常")


func next_page() -> int:
	return page%PAGES.size()+1


func record(task: String, taste := -1, persist := true) -> bool:
	var index := TASKS.find(task)
	if index<0 or (task=="tea" and (taste<0 or taste>=TASTES.size())):
		return false
	if task in ["fold","water","visit","breakfast"] and done(task):
		return false
	var detail := 0
	if task=="tea":
		flavour = taste
		detail = taste
	elif task=="breakfast":
		detail = breakfast_help
	elif task=="read":
		page = next_page()
		detail = page
	# 每项合作每天只增进一次默契。围坐喝茶同时记在两个人的手记里。
	if not done(task):
		habits.begin(day)
		if task in ["water","read"]:
			habits.practice(PARTNERS[index],"leaf" if task=="water" else "book",hour)
		bond[PARTNERS[index]] += 1
		if task in ["visit","breakfast"]:
			bond[1] += 1
	counts[index] += 1
	stories.activity("guest_tea%d"%taste if task=="tea" else "guest_"+task,day)
	last_day[index] = day
	entries.push_front([day,floori(hour*60.0),index,detail])
	if entries.size()>LIMIT:
		entries.pop_back()
	if persist:
		save()
	return true


func entry_text(row: Array) -> String:
	match TASKS[int(row[2])]:
		"tea": return "和小玲一起泡了"+TASTES[int(row[3])]
		"read": return "和小奈读到《%s》第 %d 页" % [BOOK,int(row[3])]
		"fold": return "和小奈叠好了晒过太阳的毯子"
		"breakfast":
			var work := PackedStringArray()
			for i in 5:
				if (int(row[3]) & (1<<i))!=0:
					work.append(["打蛋","摆果汁","吃吐司","收杯","擦碗"][i])
			return "和她们一起  ·  "+"、".join(work)
		"water": return "和小玲浇了客厅的花，长出了新花苞"
	return "三个人围在茶几边，分了一壶热茶"


func recall(i: int) -> String:
	if i==0:
		if flavour>=0:
			return "你的%s，今天也用那只小杯子，好吗？" % TASTES[flavour]
		if counts[3]>0:
			return "上次一起浇的那盆花，今天又开了。"
	elif page>0:
		if page==PAGES.size():
			return "那本书读完了。要再搭一次末班车吗？"
		return "书签还在第 %d 页呢，接着读吗？" % page
	elif counts[2]>0:
		return "上次你帮我叠的毯子，还有太阳的味道。"
	if counts[4]>0:
		return "上回我们仨一起喝茶，你坐的圆凳还在那里。"
	return ""
