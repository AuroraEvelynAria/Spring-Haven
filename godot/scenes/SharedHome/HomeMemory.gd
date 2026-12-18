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
var stories := preload("res://scenes/SharedHome/HomeStories.gd").new()
var day := 1
var hour := 17.4
var flavour := -1
var page := 0
var counts := [0,0,0,0,0,0]
var last_day := [0,0,0,0,0,0]
var bond := [0,0]
var entries: Array = []
var local_only := false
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
	if not f or f.get_length()>16384:
		return false
	var json := JSON.new()
	if json.parse(f.get_as_text())!=OK or not json.data is Dictionary:
		return false
	var data: Dictionary = json.data
	if not _integer(data.get("version"),1,4):
		_protected = _integer(data.get("version"),5,1000000)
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
	if data.version>=2 and not stories.restore(data.get("stories"),int(data.day),_integer):
		return false
	day = int(data.day)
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
	return true


func save() -> bool:
	if _protected or _path.is_empty():
		return not _protected
	var data := {"version":4,"cook":cook,"layout":layout,"breakfast_day":breakfast_day,
		"breakfast_stage":breakfast_stage,"breakfast_help":breakfast_help,"stories":stories.snapshot(),"day":day,"minute":floori(hour*60.0),"flavour":flavour,
		"page":page,"counts":counts,"last_day":last_day,"bond":bond,"entries":entries,
		"local_only":local_only}
	var target := ProjectSettings.globalize_path(_path)
	var tmp := target+".%d.tmp" % OS.get_process_id()
	var payload := JSON.stringify(data)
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


func has_plate() -> bool:
	return stories.seen.get("packed",0)==day and stories.seen.get("found",0)!=day


func advance(value: float) -> bool:
	var tomorrow := value<hour-12.0
	hour = value
	if tomorrow:
		day += 1
		save()
	return tomorrow


func stage(i: int) -> String:
	return "心有灵犀" if bond[i]>=6 else ("渐有默契" if bond[i]>=2 else "初识日常")


func next_page() -> int:
	return page%PAGES.size()+1


func record(task: String, taste := -1) -> bool:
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
		bond[PARTNERS[index]] += 1
		if task in ["visit","breakfast"]:
			bond[1] += 1
	counts[index] += 1
	last_day[index] = day
	entries.push_front([day,floori(hour*60.0),index,detail])
	if entries.size()>LIMIT:
		entries.pop_back()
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
