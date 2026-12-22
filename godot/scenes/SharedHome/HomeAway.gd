extends RefCounted

## 只在进入住宅时结算。用绝对游戏分钟跨过日程节点，不启动后台进程。
const Stories := preload("res://scenes/SharedHome/HomeStories.gd")
const MAX_MINUTES := 7*1440
const LIMIT := 24
const SLOTS := [378,400,430,490,525,640,760,930,1090,1240,1365]
# 只讲确实发生过的事。第一个数字是开口的人，另一个人接话。
const SHARES := {
	"suncloth":[1,"小玲收衣服回来，手上套了两只暖乎乎的袖子。","谁让你把咱俩的衣袖夹到一块儿啦。"],
	"leafmark":[1,"我走开了一会儿，书里就多了一片红叶。","她还给叶子画了两只小脚印。"],
	"bell":[1,"回来啦！书房里那声叮，你听见了吗？","风铃是她挂的。第一阵风嘛……是我扇的。"],
	"ribbons":[0,"你看风铃底下，今天多了一张纸条。","我写的是「回家」。这样风也认得路。"],
	"mill":[1,"窗台上那朵花会转哦，我自己折的。","她试了三次，先吹乱了我的头发。"],
	"fan":[0,"今天我俩把同一页书翻了好多遍。","窗台上的风车，正好转了十一圈。"],
	"jam":[1,"小玲把最大那颗草莓留给我了。","嗯。现在看书，我们一人一张草莓书签。"],
	"secret":[0,"嘘，我把最大那颗草莓放到小奈那边了。"],
	"turn":[0,"我还没醒，小奈就把早饭做好了。","她还以为楼下开了家面包店呢。"],
	"nightlight":[1,"那天回卧室，床头居然还亮着。","给你留的呀。你总撞到床脚。"],
	"dawn":[1,"你不在的时候，我们一起看了日出。","她比闹钟醒得还早。"],
	"packed":[1,"回来啦！桌上那份吐司，我给你盖好了。","小奈还给你写了张纸条，记得翻过来看。"],
	"sign":[0,"我们有暗号了。去看看冰箱上的小纸条。","想听歌的时候，我就把音符那面翻出来。"],
	"boat":[1,"窗边停了一条小船，你看见了吗？","小奈用旧车票折的。"],
	"daisy":[1,"餐桌上多了一枝花，吃饭的时候也能看见。"],
	"half":[0,"最后一块饼干，小奈又挑了小的那半。","因为大半块上有她喜欢的杏仁呀。"],
	"apron":[1,"我起了个大早，想让小玲多睡一会儿。","结果有人紧张得把围裙带子系反了。"],
	"breakfast":[0,"我给小奈多抹了一层果酱，猜她发现了没？"],
	"crease":[1,"我舍不得折书角。刚才跟小玲说话，好像急了点。"],
	"bookmark":[0,"两张草莓书签夹在了一起。","因为昨天读到那儿，我俩都不想往下翻了。"],
	"thanks":[1,"你吃过那份吐司，我还特地去看了两次空盘子。"],
	"left":[1,"昨天那份吐司没动。今天我把便签往外挪了挪，进门就能看见。"],
	"snack":[0,"昨天冰箱里少了一片吐司，桌上那份还在。小奈说，下次画个箭头。"],
	"eggs":[1,"小玲只用了两粒胡椒，就让煎蛋冲我笑了。"],
	"berry":[0,"果酱里有颗完整的草莓。小奈特意给我挑的。"],
	"crumbs":[1,"窗外的小雀比我还准时，每天来等面包屑呢。"],
	"encore":[1,"我把冰箱上的纸条翻了面，她就知道我想听歌了。"],
	"warm":[1,"你猜小玲为什么老把茶搁我左边？","这样她的右手就能一直捧着书呀。"],
	"ribbon":[1,"我的丝带少了一半。另一半在小玲的书里。"],
	"sleeve":[1,"我给小玲的围裙换了个口袋。","现在一伸手就能摸到小勺子了。"],
	"wash":[0,"我刚挑好唱片，小奈连碗都洗完了。"],
	"heat":[1,"小玲怕我手凉，给我倒了两杯热茶。","你说得一只手捧一杯嘛。"],
	"light":[1,"原来那晚替我留灯的时候，小玲还醒着呢。"],
	"duet":[0,"唱片又跳了一拍。猜怎么着？","我们两个同时把那一拍补上了。"],
	"port":[0,"窗台上的小船搁浅了，船上少了粒面包屑。","那是船员的早饭。"],
	"fare":[1,"我想去河对岸，看看咱们家的窗子从外面看有多亮。"],
	"stars":[0,"天黑了也能再读一章了，去看看窗边那串小灯吧。"],
	"shore":[1,"我们给窗台上的船排了灯塔值班表。","光排了上半夜，后半夜灯塔要睡觉。"],
	"thirst":[0,"我们吃早饭的时候，也给餐桌上的花倒了杯水。"],
	"toast":[1,"我的吐司上果酱最多。我掰了一半给小玲。"],
	"quiet":[0,"小奈早上踮着脚走路，结果拖鞋掉了三回。"],
	"alarm":[1,"我跟小玲说好了，明早一起看晨光。","我会提前五分钟喊她。"],
	"moon":[0,"兔子饼干烤塌了。小奈把盘子一转，变成一弯月亮。"],
	"crumb":[1,"茶几上那块月亮饼干不见了。你看小玲的嘴角。"],
	"nest":[0,"找了两天的书，居然在小奈枕头边。"],
	"aloud":[1,"我本来只打算念最后一页给小玲听的。","结果从头念起，一下午过去了。"],
	"leaves":[1,"这回泡的茶像牙膏。","她每次路过花盆，都要摘两片薄荷。"],
	"steam":[1,"锅盖一掀全是雾。我伸手去拉她，摸到一把洗碗刷。"],
	"echo":[0,"隔着墙敲两下是换歌。你猜三下是什么？","该去洗碗啦。"],
	"leaf":[0,"我们量了小苗的身高，小奈也要量。","换上厚拖鞋，比上次高了一点。"],
	"pillow":[1,"我把小玲的枕头晒得香香的，闻着像刚烤好的面包。"],
	"bakery":[0,"我梦见小奈开面包店，拉我去帮忙。","她在梦里揉了一晚上的面。"],
	"wind":[1,"一阵风把书吹到了最后一页，我怕她告诉我结局。","那本是食谱。"],
	"home":[0,"你知道吗？我不回头也能听出小奈的脚步声。"],
	"volume":[0,"你不在时我才发现，小奈看书也喜欢听唱片。","她把声音调得好小，我还以为唱针坏了。"],
}
var rows: Array = []
var pending := ""
var minutes := 0
var saved_at := 0
var elapsed := 0
var capped := false


func snapshot() -> Dictionary:
	return {"saved":maxi(saved_at,int(Time.get_unix_time_from_system())),
		"rows":rows,"pending":pending,"minutes":minutes,"capped":capped}


func restore(data: Variant, day: int, valid: Callable) -> bool:
	if not data is Dictionary or not valid.call(data.get("saved"),0,253402300799) \
			or not valid.call(data.get("minutes"),0,MAX_MINUTES) or not data.get("capped") is bool:
		return false
	if not data.get("rows") is Array or data.rows.size()>LIMIT or not data.get("pending") is String:
		return false
	var found: bool = data.pending==""
	for row in data.rows:
		if not row is Array or row.size()!=3 or not valid.call(row[0],1,day) or not valid.call(row[1],0,1439):
			return false
		if not row[2] is String or not row[2] in Stories.BOOK:
			return false
		if row[2]==data.pending:
			found = true
	if not found:
		return false
	saved_at = int(data.saved)
	rows = data.rows
	pending = data.pending
	minutes = int(data.minutes)
	capped = data.capped
	return true


func summary() -> String:
	var period := "%d 分钟" % minutes
	if minutes>=60:
		period = "%d 小时 %02d 分钟" % [floori(minutes/60.0),minutes%60]
	if minutes>=1440:
		period = "%d 天" % floori(minutes/1440.0)
		if minutes%1440>=60:
			period += " %d 小时" % floori(minutes%1440/60.0)
	if capped:
		period = "前 7 天"
	return "你不在的这段时间   ·   "+period


func resume(memory, now: int) -> bool:
	elapsed = 0
	if saved_at<=0 or now-saved_at<60:
		return false
	var gap := floori((now-saved_at)/60.0)
	elapsed = mini(gap,MAX_MINUTES)
	saved_at = now
	var start: int = memory.day*1440+roundi(memory.hour*60.0)
	var end := mini(start+elapsed,1000000*1440+1439)
	var previous := rows
	rows = []
	var rng := RandomNumberGenerator.new()
	# 同一份手记在同一节点得到相同结果，拆开几次短暂离开也不重复同一次早餐。
	for day in range(memory.day,floori(end/1440.0)+1):
		memory.day = day
		memory.habits.begin(day)
		var slots := SLOTS.duplicate()
		# 在线早餐可能晚于固定时刻。离开时还没收好就补上剩余工序。
		if day==memory.breakfast_day and memory.breakfast_stage<3 and start%1440>=525:
			var cleanup := mini(start%1440+15,1439)
			if cleanup not in SLOTS:
				slots.append(cleanup)
				slots.sort()
		for slot in slots:
			var stamp: int = day*1440+slot
			if stamp<=start or stamp>end:
				continue
			memory.hour = slot/60.0
			rng.seed = stamp
			if slot>525 and memory.breakfast_day==day and memory.breakfast_stage<3:
				_step(memory,525,rng)
			if slot in SLOTS:
				_step(memory,slot,rng)
				if slot in [930,1090,1240]:
					for i in 2:
						var plan: String = memory.habits.intention(i,memory.hour)
						if plan!="" and not (plan=="music" and memory.stories.quiet_music()):
							memory.habits.practice(i,plan,memory.hour)
							memory.stories.activity(plan+("_ling" if i==0 else "_nai"),day)
			if slot in [525,640,760,930,1090,1240]:
				for count in 2:
					var job: String = memory.house.next_job(day,memory.hour)
					if job=="":
						break
					var id: String = memory.house.finish(job,day,memory.hour,false)
					memory.stories.activity("chore_"+job,day)
					memory.habits.after_chore(job,memory.hour)
					if id!="" and not memory.stories.seen.has(id):
						_note(memory,id)
					if job=="wash":
						break
	memory.hour = (end%1440)/60.0
	if rows.is_empty() and elapsed>=10 and memory.hour>=10.5 and memory.hour<21.6 and not memory.stories.unsettled():
		_window(memory)
	if rows.is_empty():
		# 短暂切回菜单、整夜熟睡都不应抹掉上次的故事。
		rows = previous
	else:
		capped = gap>MAX_MINUTES
		minutes = elapsed
		pending = _highlight(memory)
	return true


func _step(m, slot: int, rng: RandomNumberGenerator) -> void:
	var s = m.stories
	if slot>=400 and slot<=525 and s.promised() and m.day>s.seen.alarm:
		_note(m,"dawn")
	if slot<=525:
		if m.breakfast_day!=m.day:
			if s.promised() and m.day>s.seen.alarm:
				return
			m.start_breakfast()
		if slot>=430 and m.breakfast_stage==0:
			if s.unsettled():
				_note(m,"secret")
			elif m.cook==1:
				_note(m,"apron")
			elif s.seen.get("dawn",0)!=m.day:
				_note(m,"breakfast")
			m.breakfast_stage = 1
		if slot>=490 and m.breakfast_stage==1:
			var story: String = m.breakfast_story()
			m.finish_eating(story)
			_append(m,story)
			if m.has_plate():
				_append(m,"packed")
		if slot>=525 and m.breakfast_stage==2:
			m.breakfast_stage = 3
			s.activity("dishes_ling" if m.cook==0 else "dishes_nai",m.day)
			if m.breakfast_help!=0:
				m.record("breakfast",-1,false)
	elif slot==1365:
		_note(m,"nightlight")
	elif slot==930 and not s.unsettled() and not s.seen.has("fan"):
		_window(m)
	else:
		var id: String = s.choose(m.day,m.hour,["tea","book"],0.74 if slot==760 else 0.3,rng)
		if id!="":
			_note(m,id)


func _window(m) -> void:
	for id in ["bell","ribbons","mill","fan"]:
		if m.stories.seen.get(id,0)==m.day:
			return
	for id in ["bell","ribbons","mill","fan"]:
		if not m.stories.seen.has(id):
			_note(m,id)
			return
	var rng := RandomNumberGenerator.new()
	rng.seed = m.day*1440+roundi(m.hour*60.0)
	var next: String = m.stories.choose(m.day,m.hour,["desk","book"],0.3,rng)
	if next!="":
		_note(m,next)


func _note(m, id: String) -> void:
	if m.stories.seen.get(id,0)==m.day:
		return
	m.stories.complete(id,m.day,m.hour)
	_append(m,id)


func _append(m, id: String) -> void:
	rows.push_front([m.day,roundi(m.hour*60),id])
	if rows.size()>LIMIT:
		rows.pop_back()


func _highlight(m) -> String:
	for id in ["jam","turn","dawn","mill","ribbons","bell","fan","sign","boat","daisy","stars","crease"]:
		for row in rows:
			if row[2]==id and row[0]>=m.day-1:
				return id
	for row in rows:
		if SHARES.has(row[2]) and (row[2]!="packed" or m.has_plate()):
			return row[2]
	return rows[0][2]
