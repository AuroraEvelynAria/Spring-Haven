extends RefCounted

## 只读本地日历。与小家的模拟时钟、角色随机数和旅程存档互相独立。
enum Period { MORNING, AFTERNOON, DUSK, NIGHT }
const NAMES := ["清晨","午后","黄昏","深夜"]
const WEATHER := ["daily","clear","rain"]
const ART := ["morning","afternoon","dusk","night"]


static func period_at(hour: int) -> int:
	if hour<5 or hour>=20:
		return Period.NIGHT
	if hour<12:
		return Period.MORNING
	return Period.AFTERNOON if hour<17 else Period.DUSK


static func rains_today(date: Dictionary, preference: String) -> bool:
	if preference=="rain" or preference=="clear":
		return preference=="rain"
	# 按日期散列，约四分之一的日子下雨。跨月、跨年时也会更新。
	var day := "spring-haven/%04d-%02d-%02d" % [date.year,date.month,date.day]
	return day.sha256_text().left(2).hex_to_int()<64


static func resolve(date: Dictionary, preview: int, weather: String) -> Vector2i:
	var period := preview if preview>=0 and preview<NAMES.size() else period_at(int(date.hour))
	return Vector2i(period,int(rains_today(date,weather)))


static func painting(sky: Vector2i) -> Texture2D:
	var variant := str(ART[sky.x])
	return load("res://assets/shared_home/%s.png" % variant) as Texture2D
