extends Node
## 世界时钟：游戏内时间、季节、天气的唯一来源。
## 其它系统只能读取本节点，不得自行累加时间。

const MINUTES_PER_DAY := 1440
const START_YEAR := 1349
const START_MONTH := 6
const START_DAY := 1
const START_HOUR := 7

const SEASONS := {
	3: "春", 4: "春", 5: "春",
	6: "夏", 7: "夏", 8: "夏",
	9: "秋", 10: "秋", 11: "秋",
	12: "冬", 1: "冬", 2: "冬",
}

const WEATHER_BY_SEASON := {
	"春": {"晴朗": 34, "多云": 26, "小雨": 22, "大雾": 10, "雷雨": 8},
	"夏": {"晴朗": 40, "多云": 20, "雷雨": 18, "暴雨": 12, "闷热": 10},
	"秋": {"晴朗": 28, "多云": 24, "小雨": 20, "大雾": 18, "阴冷": 10},
	"冬": {"阴冷": 30, "小雪": 22, "大雾": 20, "晴朗": 16, "暴雪": 12},
}

var total_minutes: int = 0
var time_scale: float = 2.0 ## 1 现实秒 = 2 游戏分钟（只改变游戏内时钟，与人物/怪物移动速度完全解耦）
var _frac_minutes: float = 0.0
var paused: bool = false
var weather: String = "多云"
var _weather_left: float = 240.0

signal minute_ticked(total: int)


func _ready() -> void:
	reset()


func reset() -> void:
	var days := _days_before_month(START_YEAR, START_MONTH) + (START_DAY - 1)
	total_minutes = days * MINUTES_PER_DAY + START_HOUR * 60
	weather = "多云"
	_weather_left = 180.0


func _process(delta: float) -> void:
	if paused:
		return
	advance_minutes(delta * time_scale / 60.0)


func advance_minutes(amount: float) -> void:
	if amount <= 0.0:
		return
	# 用浮点累加器积攒真实分钟，绝不用 maxi(1,...) 强制每帧加一分钟（否则低流速会失效）
	_frac_minutes += amount
	var whole: int = int(floor(_frac_minutes))
	_weather_left -= amount
	if _weather_left <= 0.0:
		_roll_weather()
	if whole <= 0:
		return
	_frac_minutes -= float(whole)
	var before_day := day_index()
	var before_minute := int(total_minutes / 60)
	total_minutes += whole
	if int(total_minutes / 60) == before_minute and day_index() == before_day:
		return
	minute_ticked.emit(total_minutes)
	EventBus.world_time_changed.emit(day_index(), hour(), minute())
	if day_index() != before_day:
		EventBus.day_passed.emit(day_index())


func fast_forward(minutes: int) -> void:
	advance_minutes(minutes)


func _roll_weather() -> void:
	var pool: Dictionary = WEATHER_BY_SEASON.get(season(), WEATHER_BY_SEASON["春"])
	var total := 0
	for k in pool.keys():
		total += int(pool[k])
	var r := randi() % total
	var chosen := "多云"
	for k in pool.keys():
		r -= int(pool[k])
		if r < 0:
			chosen = k
			break
	if chosen != weather:
		weather = chosen
		EventBus.weather_changed.emit(weather)
	_weather_left = 120.0 + randi() % 240


# ------------------------------------------------------------------ 换算

func _is_leap(y: int) -> bool:
	return (y % 4 == 0 and y % 100 != 0) or y % 400 == 0


func _days_before_month(y: int, mo: int) -> int:
	var cum := [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334]
	var extra := 1 if (_is_leap(y) and mo > 2) else 0
	return cum[mo - 1] + extra


func day_index() -> int:
	return int(total_minutes / MINUTES_PER_DAY)


func weekday() -> int:
	## 0 = 周一 … 6 = 周日。游戏第一天（1349 年 6 月 1 日）定为周一。
	return posmod(day_index(), 7)


func weekday_name() -> String:
	return ["周一", "周二", "周三", "周四", "周五", "周六", "周日"][weekday()]


func hour() -> int:
	return int(total_minutes % MINUTES_PER_DAY / 60)


func minute() -> int:
	return total_minutes % 60


func date_parts() -> Dictionary:
	var days := day_index()
	var year := START_YEAR
	while true:
		var ylen := 366 if _is_leap(year) else 365
		if days < ylen:
			break
		days -= ylen
		year += 1
	var mlen := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	if _is_leap(year):
		mlen[1] = 29
	var month := 1
	for i in range(12):
		if days < mlen[i]:
			month = i + 1
			break
		days -= mlen[i]
	return {"year": year, "month": month, "day": days + 1}


func season() -> String:
	return SEASONS.get(int(date_parts()["month"]), "春")


func is_night() -> bool:
	var h := hour()
	return h >= 20 or h < 6


func date_string() -> String:
	var p := date_parts()
	return "%d年%d月%d日" % [p["year"], p["month"], p["day"]]


func time_string() -> String:
	return "%02d:%02d" % [hour(), minute()]


func full_string() -> String:
	return "%s %s %s %s" % [date_string(), time_string(), season(), weather]


func to_dict() -> Dictionary:
	return {"total_minutes": total_minutes, "weather": weather, "weather_left": _weather_left}


func from_dict(d: Dictionary) -> void:
	total_minutes = int(d.get("total_minutes", 0))
	weather = str(d.get("weather", "多云"))
	_weather_left = float(d.get("weather_left", 240.0))
	EventBus.world_time_changed.emit(day_index(), hour(), minute())
