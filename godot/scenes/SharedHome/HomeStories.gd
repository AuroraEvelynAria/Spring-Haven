extends RefCounted

## 每段故事只记编号和发生时间。台词、道具和后续条件都从本地剧本读取。
const LIMIT := 32
const MEMORY_TOPICS := ["found","leafmark","jam","suncloth"]
const PENDING_PER_TOPIC := 64
const Daily := preload("res://scenes/SharedHome/HomeRecollections.gd")
const ACTIVITIES := [
	"shared_tea","shared_window","shared_meal","album_ling","album_nai","guest_visit","guest_read",
	"guest_fold","guest_water","guest_breakfast","guest_tea0","guest_tea1","guest_tea2","dishes_ling",
	"dishes_nai","favor_crisp","favor_toast","favor_split","favor_sugar","care_quiet",
	"music_ling","music_nai","leaf_ling","leaf_nai","cook_ling","cook_nai","book_ling","book_nai",
	"desk_ling","desk_nai","photo_ling","photo_nai","plates_ling","plates_nai",
	"chore_rinse","chore_wash","chore_air","chore_gather","chore_sweep","chore_supply","chore_novel","chore_mark",
	"help_rinse","help_wash","help_air","help_gather","help_sweep","help_supply","help_novel","help_mark",
]
# 故事簿保留发生过的事。自由对白只在屏幕上出现，不归档逐字稿。
const BREAKFAST_NOTES := {
	"thanks":"两个人都注意到了昨天的空盘子。今天的吐司也烤好了。",
	"left":"昨天那份吐司一直没动。她们又聊起了那张写给你的便签。",
	"snack":"冰箱里少了一片吐司，昨天留在桌上的那份却还在。她们在早餐时聊起了这件事。",
	"turn":"这次是小奈先起的床。小玲到餐桌边的时候，煎蛋和吐司都已经摆好了。",
	"toast":"她们把果酱抹在热吐司上，趁着边儿还脆，一起吃了早饭。",
	"eggs":"两个人凑在一起，研究起盘子里那颗圆滚滚的煎蛋。",
	"berry":"她们边吃早餐边聊起了草莓果酱。",
	"crumbs":"两人吃着烤吐司，盘子里落了一圈面包屑。",
}
const PROPS := {"note":"sign","boat":"boat","garland":"stars","flowers":"daisy","markers":"jam"}
const BOOK := {
	"suncloth":{"title":"一袖子太阳","place":"bedroom","first":0,"tone":"quiet","lines":[
		"小奈把两件衬衫肩并肩晾在窗边。小玲收衣服的时候，发现两只袖口被同一枚衣夹夹住了。","她没急着分开，先把两只暖和的袖子套在手上，去敲小奈的门。"]},
	"leafmark":{"title":"书里落了一片秋天","place":"tea","first":0,"tone":"quiet","lines":[
		"小奈读到一半，把书摊在桌上就走了。小玲在那一页夹了一片小小的红叶，轻轻合上书。","再翻开的时候，小奈在叶柄旁画了两只脚印。"]},
	"bell":{"title":"窗边的第一声","place":"window","first":1,"tone":"quiet","lines":[
		"小奈把旧风铃挂在书房窗前。等了半天，下面的纸条纹丝不动。","小玲拿起一本书，在旁边扇了两下。叮。两个人都说，今天风真好。"]},
	"ribbons":{"title":"风也有名字","place":"window","first":0,"tone":"quiet","lines":[
		"小玲把风铃底下的纸条换成了两条。一张写着南风，另一张留白。","小奈找来笔，端端正正写下两个字。回家。"]},
	"mill":{"title":"一朵会转的花","place":"window","first":1,"tone":"quiet","lines":[
		"小奈用剩下的彩纸折了一架风车，插在书房窗台上。","她试着吹了吹。风车没转，小玲的刘海倒是翘了起来。"]},
	"fan":{"title":"借一页风","place":"window","first":0,"tone":"quiet","lines":[
		"小玲发现，只要翻书快一点，窗台上的风车就会转。","小奈在旁边数了半天。今天只读了两页，风车转了十一圈。"]},
	"apron":{"title":"围裙系了两次","place":"meal","first":1,"tone":"quiet","lines":[
		"昨天是小玲在厨房里忙。今天，小奈把闹钟拨到了她前头。","围裙带子系反了。解开，再系一遍，煎蛋还好好的。"]},
	"turn":{"title":"今天换我等你","place":"meal","first":0,"tone":"table","lines":[
		"小奈？我还以为是楼下的面包店开门了。","昨天你做早饭，今天轮到我。","那你多睡的那一个钟头呢？","吃完借你的肩膀补回来。"]},
	"crease":{"title":"折过的那一页","place":"window","first":1,"tone":"hush","lines":[
		"小玲……你把我的书角折了？","怕你找不到昨晚读到哪儿。","可我一直都舍不得折的。","……知道了。我先去把杯子洗了。"]},
	"secret":{"title":"把果酱往左推","place":"meal","first":0,"tone":"quiet","lines":[
		"小玲把果酱里最大的一颗草莓挑出来，放到小奈那一边。","她把果酱罐转了半圈，让标签朝外，悄悄收回了勺子。"]},
	"jam":{"title":"一张新的书签","place":"meal","first":1,"tone":"table","lines":[
		"……这一大颗，是给我的？","嗯。书角我压平了。对不起呀。","下次用这个吧。你那份我也剪好了。","两张草莓书签。那今晚还一起读吗？","嗯。等我把果酱舔干净。"]},
	"bookmark":{"title":"两颗草莓并排","place":"window","first":0,"tone":"give","after":"jam","once":true,"hours":[16,22],"lines":[
		"书签夹在哪里来着？","两颗草莓挨着的那一页。","那……今天我来念？","好。我靠着你听。"]},
	"packed":{"title":"给你留的那份","place":"meal","first":1,"tone":"quiet","lines":[
		"她们把没动过的那份吐司盖好，留在桌边。","小奈写了张小纸条。小玲在旁边画了一颗草莓。"]},
	"found":{"title":"纸条背面","place":"meal","first":1,"tone":"quiet","lines":[
		"你揭开盘盖，底下是给你留的草莓吐司。","翻过纸条，背面还有一行小字。睡得好吗？"]},
	"thanks":{"title":"空盘子里的回信","place":"meal","first":0,"tone":"table","lines":[
		"昨天留的那份吃掉了呢。","嗯，我去看了两次。","所以你又多烤了一片？","万一今天也起晚了呢。"]},
	"left":{"title":"给便签留个角","place":"meal","first":0,"tone":"table","lines":[
		"昨天那份吐司，到晚上还在盘子里。","今天把便签往外挪一点吧，进门就能看到。"]},
	"snack":{"title":"两个地方的吐司","place":"meal","first":0,"tone":"table","lines":[
		"冰箱少了片吐司，可昨天留在桌上的还在。","下次在冰箱门上写一句，餐桌上也有哦。"]},
	"eggs":{"title":"会笑的煎蛋","place":"meal","first":1,"tone":"table","lines":[
		"你那颗煎蛋在对我笑。","真的吗？我看看。","两粒胡椒当眼睛，这条边翘起来了。","那你也笑一下。嗯，一模一样。"]},
	"berry":{"title":"一颗小草莓","place":"meal","first":0,"tone":"table","lines":[
		"果酱里居然还有一颗完整的草莓。","是我昨晚特意挑出来的。","怎么不自己留着？","我想看你刚刚那个表情呀。"]},
	"crumbs":{"title":"面包屑的去处","place":"meal","first":1,"tone":"table","lines":[
		"窗台外头有只小雀，天天准时来。","跟你一样，都等着吃早饭。","那我今天不赖床了。","嗯，它来早了也有人陪。"]},
	"half":{"title":"最后一块饼干","place":"tea","first":0,"tone":"laugh","lines":[
		"只剩一块了。说好一人一半。","你先掰，我来挑。","……小奈，你怎么专挑小的？","大的那半沾着你喜欢的杏仁呀。"]},
	"volume":{"title":"只留一点点声音","place":"record","first":1,"tone":"nod","once":true,"after":"half","hours":[17.5,22.2],"lines":[
		"刚才那首怎么忽然变轻了？","这个点你常在看书。怕你分心。","留一点点，好吗？","好。你能听见，我也能听见。"]},
	"sign":{"title":"冰箱上的音符","place":"meal","first":1,"tone":"give","once":true,"after":"volume","tomorrow":true,"lines":[
		"小玲，我给你画了张小纸条。","一面是休止符，背面是……","音符。想一起听的时候，我就翻过来。","那我以后放唱片前，先来冰箱这儿看看。"]},
	"encore":{"title":"把纸条翻过来","place":"record","first":1,"tone":"laugh","after":"sign","hours":[16,21.9],"lines":[
		"去看冰箱，我翻面了。","是音符！你想听哪张？","你总是哼着洗碗的那张。","那我从头放。今天一起哼吧。"]},
	"nightlight":{"title":"替她留一盏灯","place":"bedroom","first":0,"tone":"quiet","lines":[
		"小玲先钻进了被窝。","床头那盏小灯还亮着，刚好照见小奈回来的路。"]},
	"breakfast":{"title":"趁她还没醒","place":"meal","first":0,"tone":"quiet","lines":[
		"小奈还在睡。小玲轻轻把早餐摆上餐桌。","一份煎蛋，一份铺满草莓果酱的吐司。小奈的那份最甜。"]},
	"warm":{"title":"茶放在左手边","place":"window","first":0,"tone":"give","bond":3,"hours":[10,20],"lines":[
		"茶在这儿。你接着读就好。","每次都放我左手边。","这样你右手就不用松开书页了。","那你坐近一点。我念给你听。"]},
	"ribbon":{"title":"丝带的另一半","place":"window","first":1,"tone":"give","hours":[9,20],"lines":[
		"伸手。给你一条书签。","这不是你扎头发的丝带吗？","剪了一半。你看，我那本里也有一条。"]},
	"sleeve":{"title":"围裙的口袋","place":"meal","first":1,"tone":"give","hours":[10,19],"lines":[
		"你把围裙穿上试试。","咦，口袋怎么到这边来了？","每次看你绕过去拿勺子，我都忍不住。","刚刚好。连小勺子也放进去了。"]},
	"wash":{"title":"水声停了","place":"meal","first":1,"tone":"nod","hours":[12,21],"lines":[
		"碗我洗过啦。你去听唱片吧。","难怪每次吃完饭，你总让我先挑歌。","那今天我点一首。慢一点的。"]},
	"heat":{"title":"两只手都要暖","place":"tea","first":1,"tone":"give","bond":5,"hours":[15,22],"lines":[
		"刚才碰到你的手，好凉。","所以你给我倒了两杯？","一只手捧一杯呀。","那你坐过来。一人捧一杯，空的手牵着。"]},
	"light":{"title":"不用摸黑了","place":"bedroom","first":1,"tone":"nod","after":"nightlight","tomorrow":true,"hours":[18,22],"lines":[
		"有一晚我回来，你好像已经睡熟了。","你怎么知道？","我把灯关掉的时候，你说了声晚安。","……原来你听见啦。"]},
	"duet":{"title":"漏掉的那一拍","place":"record","first":0,"tone":"nod","after":"encore","tomorrow":true,"bond":8,"lines":[
		"这张唱片每次到这里都要跳一下。","三，二，一……嗒！","怎么跟我拍得一模一样？","陪你听这么多遍，手自己就会了。"]},
	"boat":{"title":"一张过期车票","place":"window","first":1,"tone":"give","once":true,"hours":[9,17.4],"lines":[
		"书里掉出来一张旧车票。","末班车都走了，要不改坐船？","借我折两下……好啦。","船长，窗台一号码头到了。"]},
	"port":{"title":"窗台一号码头","place":"window","first":0,"tone":"laugh","after":"boat","tomorrow":true,"hours":[7.5,16],"lines":[
		"报告船长，昨晚起风，船搁浅了。","伤亡情况？","一粒面包屑失踪。","那是我给船员留的早饭！"]},
	"fare":{"title":"船票背面的地址","place":"window","first":1,"tone":"nod","after":"port","bond":10,"lines":[
		"假如这条船真的能开，你想去哪儿？","去河对岸。看看咱家从外面长什么样。","那回程的票呢？","不用买，窗边有人打着灯等你。"]},
	"stars":{"title":"借一小串星星","place":"window","first":0,"tone":"give","hours":[17.1,22.2],"bond":4,"once":true,"lines":[
		"你说天黑得太早，结局还没读到。","所以你把节日的小灯找出来了？","帮我扶一下这头。三、二、一……","哇。那今晚可以多读一章了。"]},
	"shore":{"title":"灯塔值班表","place":"window","first":1,"tone":"nod","after":"stars","also":"boat","tomorrow":true,"hours":[17,22.2],"lines":[
		"船在，灯也亮了，还缺个守灯的人。","我值上半夜。你呢？","我值……明天早上。","好嘛，原来是座会睡觉的灯塔。"]},
	"daisy":{"title":"多出来的那一枝","place":"meal","first":1,"tone":"give","once":true,"hours":[8,18],"bond":3,"lines":[
		"花盆里挤得很，剪了一小枝。","你怎么知道我想摆在餐桌上？","你每次端菜都把中间空着。","明天早上，我给它也倒杯水。"]},
	"thirst":{"title":"第三份早餐","place":"meal","first":0,"tone":"laugh","after":"daisy","tomorrow":true,"hours":[7.5,11.6],"lines":[
		"两份吐司，一杯清水。齐了。","花的待遇比我好，杯子里没浮着面包屑。","那是你刚才自己蘸进去的！"]},
	"toast":{"title":"果酱多的那一份","place":"meal","first":1,"tone":"give","after":"breakfast","hours":[7.4,10.4],"lines":[
		"怎么把这么多果酱都留给我了？","你喜欢甜的嘛。","那我把我的也切开，给你一半。","嗯。今天换你来掰。"]},
	"quiet":{"title":"轻手轻脚的早晨","place":"bedroom","first":1,"tone":"laugh","hours":[7.4,10.7],"lines":[
		"你今早出门真的好轻。","嘿嘿，我特地踮着脚。","嗯。然后拖鞋啪嗒掉了三次。"]},
	"alarm":{"title":"提前五分钟","place":"bedroom","first":1,"tone":"nod","hours":[19,22.2],"bond":5,"once":true,"lines":[
		"明早叫我一下吧。想看看你说的晨光。","叫了你又说，再睡五分钟。","那就提前五分钟叫我呀。","好。窗边的位子我给你占着。"]},
	"dawn":{"title":"第一次一起看清晨","place":"window","first":0,"tone":"give","after":"alarm","tomorrow":true,"once":true,"hours":[6,11],"lines":[
		"小奈，你真的起来啦。","嗯……原来早上窗户是蜜桃色的。","困的话，肩膀借你靠一下。","就五分钟。"]},
	"moon":{"title":"烤弯了的月亮","place":"meal","first":0,"tone":"laugh","hours":[12,21.8],"lines":[
		"说好做小兔子，耳朵全烤塌了。","把它转过来。看，月牙。","那另外这块像什么？","像一只正在偷吃月亮的小玲。"]},
	"crumb":{"title":"失踪的证物","place":"tea","first":1,"tone":"laugh","after":"moon","lines":[
		"茶几上那块月亮呢？","……它落山了。","嘴角还挂着一颗星星呢。"]},
	"nest":{"title":"被子里的秘密","place":"bedroom","first":0,"tone":"laugh","once":true,"lines":[
		"小奈，被子里怎么鼓起来一块？","你先保证不笑。","这是……我找了两天的书！","怕看到一半睡着，就藏在枕头旁边了。"]},
	"aloud":{"title":"借我一只耳朵","place":"window","first":1,"tone":"nod","after":"nest","tomorrow":true,"lines":[
		"上次那本书，我把最后一页留给你了。","就一页？我连主角是谁都不知道。","那我从头念。你有空吗？","嗯，我把今天下午都空出来了。"]},
	"leaves":{"title":"薄荷还是杂草","place":"tea","first":1,"tone":"laugh","hours":[10,19],"lines":[
		"这杯怎么有点像牙膏？","我摘了两片薄荷。","两片？","……每次路过都摘了两片。"]},
	"steam":{"title":"消失的眼镜","place":"meal","first":1,"tone":"laugh","lines":[
		"锅盖一掀，我什么都看不见了。","我也看不见你了。在吗？","在。手伸过来。","……怎么塞了我一把洗碗刷？"]},
	"echo":{"title":"隔墙点歌","place":"record","first":1,"tone":"nod","after":"encore","hours":[12,21.9],"lines":[
		"我在隔壁敲了两下，你就换歌了。","嗯，你每次跳过这首都敲两下桌子。","那敲三下呢？","那是喊我来洗碗。"]},
	"leaf":{"title":"窗前的身高线","place":"window","first":0,"tone":"give","hours":[8.0,18],"lines":[
		"看这里，我在纸上给小苗画了身高线。","也帮我量一下？","你已经不会再长啦。","谁说的？我换了双厚拖鞋。"]},
	"pillow":{"title":"把好梦分一半","place":"bedroom","first":1,"tone":"give","hours":[18.5,22.2],"lines":[
		"你的枕头拿去晒过了。","闻着像刚出炉的面包。","那今晚要是梦见面包店，记得带我去。"]},
	"bakery":{"title":"梦里的面包店","place":"meal","first":0,"tone":"laugh","after":"pillow","tomorrow":true,"hours":[7.4,12.5],"lines":[
		"梦见那家店了。你是老板娘。","卖什么？可颂？奶油卷？","你把我叫过去，说，人手不够。","然后呢？","我揉了一晚上面。"]},
	"wind":{"title":"风替谁翻了页","place":"window","first":1,"tone":"laugh","lines":[
		"刚才一阵风，把书吹到结尾了。","别告诉我谁是凶手！","好，只告诉你一件事。","……嗯？","这本是食谱。"]},
	"home":{"title":"听得出你的脚步","place":"tea","first":0,"tone":"nod","bond":12,"lines":[
		"刚才没回头，我就知道是你来了。","因为我拖着拖鞋走路？","因为你经过客厅，总会在我身后停一下。","……想看看你在忙什么嘛。"]},
}

var history: Array = []
var seen := {}
var pending_days := {}
var activities := {}
# 保留与实物有关的第一次，不因后来又做过同一件事而把日期推到昨天。
var first_days := {}
var revisited := {}
var associations := [] # [重提日，发生日，经历，看到的物件]，不保留模型台词
var considered_day := 0
# 两个方向分开记录。只有真正回应过对方，才会开放更亲密的习惯。
var care := [0,0]


func unsettled() -> bool:
	return seen.get("crease",0)>seen.get("jam",0)


func quiet_music() -> bool:
	return seen.has("volume") and not seen.has("sign")


func promised() -> bool:
	return seen.has("alarm") and not seen.has("dawn")


func closeness() -> int:
	return 2*mini(care[0],care[1])+int(care[0]!=care[1])


func stage() -> String:
	if closeness()>=26:
		return "像家人一样"
	if closeness()>=14:
		return "熟悉彼此的习惯"
	if closeness()>=6:
		return "越来越合拍"
	return "慢慢熟悉中"


func detail() -> String:
	if unsettled():
		return "书角折了一下。两个人都想开口，又都等着对方先说。"
	if seen.has("jam") and not seen.has("bookmark"):
		return "折起的书角已经压平了。她们有了一对草莓书签。"
	if not history.is_empty() and history[0][2]=="found":
		return "盘子空了。她们明早会记得，你回来吃过那份吐司。"
	if quiet_music():
		return "小玲发现，小奈读书时也喜欢听一点轻轻的音乐。"
	if promised():
		return "她们约好了，明早要一起去看窗外的晨光。"
	if seen.has("encore"):
		return "小奈想一起听歌时，就把冰箱上的纸条翻个面。"
	if seen.has("sign"):
		return "冰箱上多了张纸条。一面是休止符，另一面是音符。"
	if seen.has("half"):
		return "小玲发现，小奈总把有杏仁的那一半留给她。"
	return "住在同一屋檐下，她们还在摸索彼此的习惯。"


func choose(day: int, hour: float, jobs: Array, hunger: float, rng: RandomNumberGenerator) -> String:
	if unsettled():
		return ""
	if quiet_music():
		return "sign" if day>seen.volume else ""
	if promised() and day>seen.alarm and hour<11.0:
		return "dawn"
	# 先经历和书或枕头有关的小事。只在晚间有机会拌嘴，给下一顿早餐留出空间。
	if hour>=16.5 and hour<21.7 and not promised() and closeness()>=6 \
			and day>=3 and day-int(seen.get("crease",-4))>=7 and seen.has("nightlight") \
			and (seen.has("boat") or seen.has("pillow") or seen.has("ribbon") or seen.has("nest")):
		return "crease"
	var best := -INF
	var pick := ""
	for id in BOOK:
		var data: Dictionary = BOOK[id]
		if data.tone in ["quiet","table","hush"] or id=="toast":
			continue
		var hours: Array = data.get("hours",[7.5,22.2])
		if hour<hours[0] or hour>=hours[1] or data.get("bond",0)>closeness():
			continue
		if seen.has(id) and (data.get("once",false) or day-seen[id]<2):
			continue
		var after: String = data.get("after","")
		if after!="" and (not seen.has(after) or (data.get("tomorrow",false) and day<=seen[after])):
			continue
		if data.has("also") and not seen.has(data.also):
			continue
		var score := rng.randf_range(0,2)
		if not seen.has(id):
			score += 7
			if after!="":
				score += 2
			if data.tone=="give" or id in ["warm","wash","light","alarm"]:
				score += 1.45
			if id=="half" and hour>=16.5:
				score += 6
			if id=="volume" or id=="encore":
				score += 7
		if data.place=="meal" and (hunger>0.68 or hour<9.8):
			score += 2.8
		if (data.place=="window" and "book" in jobs) or (data.place=="record" and "music" in jobs):
			score += 1.2
		if not history.is_empty() and BOOK[history[0][2]].place==data.place:
			score -= 1.6
		if score>best:
			best = score
			pick = id
	return pick


func complete(id: String, day: int, hour: float) -> void:
	var data: Dictionary = BOOK[id]
	if not seen.has(id) and data.tone!="hush" and id not in ["found","packed","suncloth","leafmark"]:
		care[data.first] += 1
		if data.tone=="give" or id=="half":
			care[1-data.first] += 1
	if seen.get(id,0)!=day:
		_queue_memory("secret_ling" if id=="secret" else id,day)
	seen[id] = day
	history.push_front([day,floori(hour*60.0),id])
	if history.size()>LIMIT:
		history.pop_back()


# 手账只显示最近 32 件事。给心织的记录按事件和日期合并，离线时也能跨过手账翻篇。
func activity(id: String, day: int) -> void:
	if id not in ACTIVITIES or day<=activities.get(id,0):
		return
	activities[id] = day
	_queue_memory(id,day)


func latest(id: String) -> int:
	if id=="secret_ling":
		return int(seen.get("secret",0))
	return int(seen.get(id,activities.get(id,0)))


func _queue_memory(id: String, day: int) -> void:
	if Daily.CUES.has(id):
		first_days[id] = mini(day,first_days.get(id,day))
	if not pending_days.has(id):
		pending_days[id] = []
	var days: Array = pending_days[id]
	if day not in days:
		days.insert(days.bsearch(day),day)
		if days.size()>PENDING_PER_TOPIC:
			# 若初次经历尚未送达，保留这一天，否则多年后会找不到物件的来历。
			days.remove_at(1 if first_days.get(id,0)==days[0] else 0)


func recollection_title(id: String) -> String:
	if BOOK.has(id):
		return BOOK[id].title
	if id.begins_with("album_"):
		return "沙发上的照片"
	return {"shared_tea":"一起喝茶","shared_window":"窗边的闲话","shared_meal":"餐桌闲谈",
		"guest_visit":"三个人的茶","guest_breakfast":"一起忙早饭","dishes_ling":"厨房的水声",
		"dishes_nai":"厨房的水声"}.get(id,"留给对方的小心意")


func recently_discussed(topic: String, today: int) -> bool:
	if today-revisited.get(topic,-10)<8:
		return true
	for row in associations:
		if row[2]==topic and today-row[0]<8:
			return true
	return false


func recalled_today(today: int) -> bool:
	return today in revisited.values() or (not associations.is_empty() and associations[0][0]==today)


func last_recollection() -> String:
	if not associations.is_empty() and (revisited.is_empty() or associations[0][0]>revisited.values().max()):
		var row: Array = associations[0]
		return "第 %d 天，看到%s，想起第 %d 天的「%s」"%[row[0],Daily.OBJECTS[row[3]],row[1],recollection_title(row[2])]
	if revisited.is_empty():
		return ""
	var told: int = revisited.values().max()
	var id: String = revisited.find_key(told)
	return "第 %d 天，聊起第 %d 天的「%s」"%[told,first_days[id],recollection_title(id)]


func discard_synced(through: Dictionary) -> void:
	for id in pending_days.keys():
		var days: Array = pending_days[id]
		while not days.is_empty() and days[0]<=through.get(id,0):
			days.pop_front()
		if days.is_empty():
			pending_days.erase(id)


func memory_batch() -> Array:
	var events := []
	for id in pending_days:
		for day in pending_days[id]:
			events.append([day,id])
	# 从最早的开始，避免一批的最新日期盖掉下一批里尚未投递的旧事。
	events.sort_custom(func(a,b): return a[0]<b[0])
	return events.slice(0,32)


func snapshot() -> Dictionary:
	return {"seen":seen,"history":history,"care":care,"pending_days":pending_days,
		"activities":activities,"first_days":first_days,"revisited":revisited,"associations":associations,
		"considered_day":considered_day}


func restore(data: Variant, day: int, valid: Callable) -> bool:
	if not data is Dictionary or not data.get("seen") is Dictionary or not data.get("history") is Array:
		return false
	if data.history.size()>LIMIT or not data.get("care") is Array or data.care.size()!=2:
		return false
	for value in data.care:
		if not valid.call(value,0,10000):
			return false
	for id in data.seen:
		if not id in BOOK or not valid.call(data.seen[id],1,day):
			return false
	for row in data.history:
		if not row is Array or row.size()!=3 or not valid.call(row[0],1,day) or not valid.call(row[1],0,1439):
			return false
		if not row[2] is String or not data.seen.has(row[2]):
			return false
	seen = data.seen
	history = data.history
	activities = {}
	first_days = {}
	revisited = {}
	pending_days = {}
	var extra = data.get("activities",{})
	if extra is Dictionary:
		for id in ACTIVITIES:
			if valid.call(extra.get(id),1,day):
				activities[id] = int(extra[id])
	var pending = data.get("pending_days",{})
	for key in seen.keys()+activities.keys():
		var id: String = "secret_ling" if key=="secret" else key
		var last := latest(id)
		if pending is Dictionary and pending.get(id) is Array:
			for at in pending[id].slice(0,PENDING_PER_TOPIC):
				if valid.call(at,1,last):
					_queue_memory(id,int(at))
		# 老存档能从最近记录和每种事件的最后发生日恢复，不推断中间日期。
		_queue_memory(id,last)
	for row in history:
		if row[0]<=seen[row[2]]:
			_queue_memory("secret_ling" if row[2]=="secret" else row[2],int(row[0]))
	var first = data.get("first_days",{})
	var told = data.get("revisited",{})
	for id in first_days:
		if first is Dictionary and valid.call(first.get(id),1,first_days[id]):
			first_days[id] = int(first[id])
		if told is Dictionary and valid.call(told.get(id),first_days[id]+Daily.MIN_AGE,day):
			revisited[id] = int(told[id])
	care = [int(data.care[0]),int(data.care[1])]
	associations = []
	considered_day = int(data.considered_day) if valid.call(data.get("considered_day"),1,day) else 0
	var rows = data.get("associations",[])
	var before := day+1
	if rows is Array:
		for row in rows.slice(0,12):
			if not row is Array or row.size()!=4 or not row[2] is String or not row[3] is String:
				continue
			if not valid.call(row[0],3,before-1) or not valid.call(row[1],1,mini(latest(row[2]),int(row[0])-2)):
				continue
			if Daily.OBJECTS.has(row[3]) and int(row[0]) not in revisited.values():
				before = int(row[0])
				associations.append([before,int(row[1]),row[2],row[3]])
	return true
