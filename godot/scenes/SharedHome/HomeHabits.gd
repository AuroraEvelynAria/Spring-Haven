extends RefCounted

## 每人每天留一件想做的事。计划与偏好分开，只有实际停留过才算做完。
const JOBS := ["music","leaf","cook","book","desk"]
const NAMES := ["听唱片","看新叶","做点心","读小说","写手记"]
const CARE := {"cups":"先帮小玲洗茶杯","quiet":"让小奈安静读书","plates":"先去帮忙摆盘"}
const HOURS := [16.5,10.0,11.5,14.0,15.5]
var day := 0
var interests := [[5,4,3,1,2],[1,2,3,5,4]]
var plans := [0,3]
var finished := [false,false]
var tried := [0,0]
var changed := ["",""]
var yesterday := ["",""]
var last_care := ""
var care_day := 0
var told := false


func snapshot() -> Dictionary:
	return {"day":day,"interests":interests,"plans":plans,"finished":finished,"tried":tried,
		"changed":changed,"yesterday":yesterday,"last_care":last_care,"care_day":care_day,"told":told}


func restore(data: Variant, today: int, valid: Callable) -> bool:
	if not data is Dictionary:
		return false
	if data.is_empty():
		begin(today)
		return true
	if not valid.call(data.get("day"),0,today) or not valid.call(data.get("care_day"),0,data.day):
		return false
	if not data.get("told") is bool or not _valid_care(data.get("last_care")):
		return false
	for key in ["plans","interests","finished","tried","changed","yesterday"]:
		if not data.get(key) is Array or data[key].size()!=2:
			return false
	for i in 2:
		if not valid.call(data.plans[i],0,JOBS.size()-1) or not valid.call(data.tried[i],0,(1<<JOBS.size())-1):
			return false
		if not data.finished[i] is bool or not _valid_care(data.changed[i]) or not _valid_care(data.yesterday[i]):
			return false
		if not data.interests[i] is Array or data.interests[i].size()!=JOBS.size():
			return false
		for score in data.interests[i]:
			if not valid.call(score,0,12):
				return false
	day = int(data.day)
	care_day = int(data.care_day)
	told = data.told
	last_care = data.last_care
	for i in 2:
		interests[i] = data.interests[i].map(func(n): return int(n))
		plans[i] = int(data.plans[i])
		tried[i] = int(data.tried[i])
		finished[i] = data.finished[i]
		changed[i] = data.changed[i]
		yesterday[i] = data.yesterday[i]
	begin(today)
	return true


func _valid_care(key: Variant) -> bool:
	return key is String and (key=="" or CARE.has(key))


func begin(today: int) -> void:
	if day==today:
		return
	var keep_nai: bool = day==today-1 and changed[1]!="" and not finished[1]
	for i in 2:
		yesterday[i] = changed[i] if day==today-1 else ""
		# 昨天给对方让过时间，没做完的那件事今天再试。平常轮换兴趣，避免每日重复。
		if day>0 and (finished[i] or yesterday[i]==""):
			var previous: int = plans[i]
			var best := -1.0
			for j in JOBS.size():
				if j==previous or (i==1 and j==plans[0]) or (i==0 and keep_nai and j==plans[1]):
					continue
				var score: float = interests[i][j]+((today*3+j*7+i*2)%11)*0.46
				if score>best:
					best = score
					plans[i] = j
		if day>0:
			for j in JOBS.size():
				interests[i][j] = maxi(0,interests[i][j]-1)
		changed[i] = ""
		finished[i] = false
		tried[i] = 0
	day = today


func intention(i: int, hour: float) -> String:
	if finished[i] or hour<HOURS[plans[i]] or hour>=22.25:
		return ""
	return JOBS[plans[i]]


func affinity(i: int, job: String) -> float:
	var j := JOBS.find(job)
	return 0.0 if j<0 else 0.045*interests[i][j] - (0.31 if tried[i] & (1<<j) else 0.0)


func practice(i: int, job: String, hour: float) -> void:
	if job=="bloom":
		job = "leaf"
	var j := JOBS.find(job)
	if j<0:
		return
	if (tried[i] & (1<<j))==0:
		tried[i] |= 1<<j
		interests[i][j] = mini(12,interests[i][j]+2)
	if intention(i,hour)==job:
		finished[i] = true


func helped(i: int, reason: String) -> void:
	if changed[i]!="":
		return
	changed[i] = reason
	care_day = day
	last_care = reason
	told = false


func after_chore(job: String, hour: float) -> void:
	if job=="novel":
		practice(1,"book",hour)
	elif job=="rinse" and not finished[1]:
		helped(1,"cups")


func topic(today: int) -> String:
	return last_care if not told and today-care_day in [0,1] else ""


func describe(i: int) -> String:
	var fav: int = interests[i].find(interests[i].max())
	var when: String = ["傍晚","上午","午前","午后","下午"][plans[i]]
	var plan: String = when+"想"+NAMES[plans[i]] if not finished[i] else "已完成 · "+NAMES[plans[i]]
	if fav==plans[i]:
		var familiar: String = ["那张常听的唱片","窗边的新叶","烤箱里的点心","没读完的那本书","手记里空着的半页"][fav]
		return familiar+"　·　"+plan
	return "最近喜欢"+NAMES[fav]+"　·　"+plan


func note(i: int) -> String:
	if changed[i]!="":
		return CARE[changed[i]]+("，后来也做完了自己的事" if finished[i] else "，自己的事晚些再做")
	if yesterday[i]!="":
		return "昨天"+CARE[yesterday[i]]
	return ["想听听唱针刚落下的声音。","看看最小的叶子长大了没有。","想试试烤得再脆一点。","留一点时间给下一章。","把今天的一件小事写下来。"][plans[i]]
