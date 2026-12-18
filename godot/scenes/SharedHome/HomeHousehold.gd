extends RefCounted

## 只记录已经做完的事。晾晒从真正挂起的那一分钟开始，期间可以离开、换日、读档。
const JOBS := {
	"rinse":["收洗茶杯","east",1,"递干布","我来冲一冲，你帮我把杯底擦干吧。"],
	"wash":["洗衣服","washer",0,"分好深浅色","把浅色的放一起吧，橘色那件会掉一点色。"],
	"air":["晾衣服","bloom",1,"递衣夹","太阳刚照到这儿。帮我捏住这一角？"],
	"gather":["收衣服","bloom",0,"一起叠好","摸摸看，袖口都晒得暖烘烘的。"],
	"sweep":["扫面包屑","wipe",1,"扶好簸箕","原来面包屑全跑到椅子底下了。"],
	"supply":["补充食材","fridge",0,"把鸡蛋放好","新买的鸡蛋放里边，先吃前面那一排。"],
	"novel":["找个地方读书","nook",1,"帮忙翻页","念到下一座桥就好，真的。"],
	"mark":["收好读到的那页","nook",0,"夹上书签","她总说再读一页。我先替她夹好。"]
}
const DRY_TIME := 135
const CAPACITY := 9
var eggs := 6
var bread := 6
var used_day := 0
var snack_day := 0
var previous_snack := 0
var last := {}
var helped := {}
var recent: Array = []
var cups_at := 0
# 小奈自己读的小说和玩家共读的书分别记页码。
var novel_page := 0
var marked_page := 0


static func stamp(day: int, hour: float) -> int:
	return day*1440+clampi(floori(hour*60.0+0.000001),0,1439)


func snapshot() -> Dictionary:
	return {"eggs":eggs,"bread":bread,"used":used_day,"snack":snack_day,"previous_snack":previous_snack,
		"last":last,"helped":helped,"recent":recent,"cups_at":cups_at,"novel_page":novel_page,"marked_page":marked_page}


func restore(data: Variant, day: int, valid: Callable) -> bool:
	if not data is Dictionary or not valid.call(data.get("used"),0,day):
		return false
	if not valid.call(data.get("snack",0),0,day):
		return false
	if not valid.call(data.get("previous_snack",0),0,data.get("snack",0)):
		return false
	if data.get("cups_at",0)!=0 and not valid.call(data.get("cups_at"),1440,day*1440+1439):
		return false
	if not valid.call(data.get("novel_page",0),0,day*8) or not valid.call(data.get("marked_page",0),0,data.get("novel_page",0)):
		return false
	for key in ["bread","eggs"]:
		if not valid.call(data.get(key),0,CAPACITY):
			return false
	for key in ["last","helped"]:
		if not data.get(key) is Dictionary or data[key].size()>JOBS.size():
			return false
		for job in data[key]:
			if not JOBS.has(job) or not valid.call(data[key][job],1440,day*1440+1439):
				return false
	if not data.get("recent") is Array or data.recent.size()>8:
		return false
	for row in data.recent:
		if not row is Array or row.size()!=3 or not JOBS.has(row[0]) or not row[2] is bool or not valid.call(row[1],1440,day*1440+1439):
			return false
	eggs = int(data.eggs)
	bread = int(data.bread)
	used_day = int(data.used)
	snack_day = int(data.get("snack",0))
	previous_snack = int(data.get("previous_snack",0))
	last = data.last
	helped = data.helped
	recent = data.recent
	cups_at = int(data.get("cups_at",0))
	novel_page = int(data.get("novel_page",0))
	marked_page = int(data.get("marked_page",0))
	return true


func snack(day: int) -> bool:
	if snack_day==day or bread<=0:
		return false
	bread -= 1
	previous_snack = snack_day
	snack_day = day
	return true


func restock() -> bool:
	if eggs==CAPACITY and bread==CAPACITY:
		return false
	eggs = mini(eggs+3,CAPACITY)
	bread = mini(bread+3,CAPACITY)
	return true


func cook(day: int) -> void:
	if used_day==day:
		return
	# 连续快进早餐可能跳过采购时间，缺货时先拆备用包。
	if eggs<3 or bread<3:
		eggs = CAPACITY
		bread = CAPACITY
	used_day = day
	eggs -= 3
	bread -= 3


func washed() -> bool:
	return last.get("wash",0)>last.get("air",0)


func hanging() -> bool:
	return last.get("air",0)>last.get("gather",0)


func dry_in(at: int) -> int:
	return maxi(0,int(last.get("air",0))+DRY_TIME-at) if hanging() else 0


func reading() -> bool:
	return last.get("novel",0)>last.get("mark",0)


func crumbs() -> bool:
	return used_day>0 and last.get("sweep",0)<used_day*1440


func next_job(day: int, hour: float) -> String:
	if hour<8.6 or hour>=21.8:
		return ""
	var at := stamp(day,hour)
	if cups_at>0 and at-cups_at>=20:
		return "rinse"
	if washed():
		return "air"
	if hanging() and dry_in(at)==0:
		return "gather"
	if crumbs():
		return "sweep"
	if not hanging() and hour<15.5 and last.get("wash",0)<day*1440 and last.get("air",0)<day*1440:
		return "wash"
	if mini(eggs,bread)<=3 and hour>=11 and last.get("supply",0)<day*1440:
		return "supply"
	if reading() and ((hour>=18.3 and at-last.novel>=27) or last.novel<day*1440):
		return "mark"
	if not reading() and hour>=14.0 and hour<20.15 and last.get("novel",0)<day*1440 and last.get("mark",0)<day*1440:
		return "novel"
	return ""


func finish(job: String, day: int, hour: float, joined: bool) -> String:
	var at := stamp(day,hour)
	if job=="rinse":
		if cups_at==0:
			return ""
		cups_at = 0
	elif last.get(job,0)>=day*1440:
		return ""
	if job=="novel":
		novel_page = maxi(novel_page,marked_page)+3+at%4
	elif job=="mark":
		marked_page = novel_page
	last[job] = at
	if joined:
		helped[job] = at
	recent.push_front([job,at,joined])
	if recent.size()>8:
		recent.pop_back()
	if job=="supply":
		bread = CAPACITY
		eggs = CAPACITY
	if job=="gather":
		return "suncloth"
	if job=="mark":
		return "leafmark"
	return ""
