extends Node
## 房产与交通工具。原著时代（第五纪 1349 年前后）城市里是出租马车、私人马车为主，
## 蒸汽汽车是罗塞尔时代留下的稀罕物，只有富豪买得起；这里不做任何现代品牌。

const PROPERTIES := [
	{"id": "prop_tingen_flat", "name": "提根区老公寓", "region": "tingen", "city": "提根",
		"price": 6000, "rent": 25, "rest": 0.15,
		"desc": "两室一厅，壁炉老是冒烟，但好歹是自己的屋顶。"},
	{"id": "prop_backlund_town", "name": "贝克兰德联排住宅", "region": "backlund", "city": "贝克兰德",
		"price": 24000, "rent": 90, "rest": 0.3,
		"desc": "乔治式联排，铸铁栏杆，隔壁住着一位总在下午弹钢琴的女士。"},
	{"id": "prop_backlund_manor", "name": "贝克兰德皇后区宅邸", "region": "backlund", "city": "贝克兰德",
		"price": 96000, "rent": 400, "rest": 0.5,
		"desc": "三层石砌宅邸，带马厩与小花园，门房认得每一位访客的面孔。"},
	{"id": "prop_bayam_villa", "name": "拜亚姆海崖别墅", "region": "bayam", "city": "拜亚姆",
		"price": 18000, "rent": 60, "rest": 0.35,
		"desc": "海风带着咸味，露台正对风暴之海的落日。"},
	{"id": "prop_trier_flat", "name": "特里尔旧城公寓", "region": "trier", "city": "特里尔",
		"price": 14000, "rent": 50, "rest": 0.25,
		"desc": "楼下是面包房，清晨五点就有黄油味飘上来。"},
	{"id": "prop_constantin_house", "name": "康斯坦丁宅邸", "region": "constantin", "city": "康斯坦丁",
		"price": 40000, "rent": 150, "rest": 0.4,
		"desc": "内陆庄园，葡萄架下摆着长桌，佣人不多但都可靠。"},
]

const CARRIAGES := [
	{"id": "car_bicycle", "name": "自行车", "price": 800, "hours": 0.9, "cost": 0.85,
		"desc": "两个轮子一副链条。省鞋，但下雨天很狼狈。"},
	{"id": "car_private_hansom", "name": "私人双轮马车", "price": 4500, "hours": 0.7, "cost": 0.4,
		"desc": "自备车夫与马匹，出门不必再招手叫车。"},
	{"id": "car_steam_car", "name": "蒸汽汽车", "price": 42000, "hours": 0.45, "cost": 0.2,
		"desc": "罗塞尔时代留下的怪物，烧煤冒白汽，全城没几个人养得起。"},
]


func _ready() -> void:
	EventBus.day_passed.connect(func(_d): daily_tick())


func _owned() -> Array:
	if not GameState.flags.has("estate_owned"):
		GameState.flags["estate_owned"] = []
	return GameState.flags["estate_owned"]


func _cars() -> Array:
	if not GameState.flags.has("estate_cars"):
		GameState.flags["estate_cars"] = []
	return GameState.flags["estate_cars"]


func property_def(pid: String) -> Dictionary:
	for p in PROPERTIES:
		if str(p["id"]) == pid:
			return p
	return {}


func carriage_def(cid: String) -> Dictionary:
	for c in CARRIAGES:
		if str(c["id"]) == cid:
			return c
	return {}


func owns_property(pid: String) -> bool:
	return pid in _owned()


func owns_carriage(cid: String) -> bool:
	return cid in _cars()


func buy_property(pid: String) -> Dictionary:
	var d := property_def(pid)
	if d.is_empty():
		return {"ok": false, "message": "没有这处房产。"}
	if owns_property(pid):
		return {"ok": false, "message": "这处房产已经在你名下。"}
	var price := int(d["price"])
	if GameState.money < price:
		return {"ok": false, "message": "钱不够：需要 %d 便士。" % price}
	GameState.money -= price
	_owned().append(pid)
	EventBus.notify("你在%s买下了%s。" % [str(d["city"]), str(d["name"])], "loot")
	return {"ok": true, "message": "成交。钥匙在经纪人手里交到了你手上。"}


func sell_property(pid: String) -> Dictionary:
	if not owns_property(pid):
		return {"ok": false, "message": "你没有这处房产。"}
	var d := property_def(pid)
	_owned().erase(pid)
	GameState.money += int(int(d["price"]) * 0.75)
	return {"ok": true, "message": "房产出手，钱货两清（折价七五成）。"}


func buy_carriage(cid: String) -> Dictionary:
	var d := carriage_def(cid)
	if d.is_empty():
		return {"ok": false, "message": "车行没有这辆车。"}
	if owns_carriage(cid):
		return {"ok": false, "message": "你已经有这一辆了。"}
	var price := int(d["price"])
	if GameState.money < price:
		return {"ok": false, "message": "钱不够：需要 %d 便士。" % price}
	GameState.money -= price
	_cars().append(cid)
	EventBus.notify("你买下了%s。" % str(d["name"]), "loot")
	return {"ok": true, "message": "车行老板把缰绳（或摇柄）递给了你。"}


func best_carriage() -> Dictionary:
	var best := {}
	for cid in _cars():
		var d := carriage_def(str(cid))
		if d.is_empty():
			continue
		if best.is_empty() or float(d["hours"]) < float(best["hours"]):
			best = d
	return best


func travel_hours_mult() -> float:
	var d := best_carriage()
	return float(d.get("hours", 1.0))


func travel_cost_mult() -> float:
	var d := best_carriage()
	return float(d.get("cost", 1.0))


func owned_in_region(region: String) -> bool:
	for pid in _owned():
		var d := property_def(str(pid))
		if str(d.get("region", "")) == region:
			return true
	return false


## 每天结算：出租收益；若你正住在自己名下的城市，歇息效果加成记在 flags 里
func daily_tick() -> void:
	var income := 0
	var rest := 0.0
	for pid in _owned():
		var d := property_def(str(pid))
		if d.is_empty():
			continue
		income += int(d["rent"])
		if str(d["region"]) == str(GameState.zone_region):
			rest = maxf(rest, float(d["rest"]))
	if income > 0:
		GameState.money += income
	if rest > 0.0:
		GameState.flags["rest_bonus"] = rest


func rest_bonus() -> float:
	return float(GameState.flags.get("rest_bonus", 0.0))


func consume_rest_bonus() -> float:
	var b := rest_bonus()
	if b > 0.0:
		GameState.flags["rest_bonus"] = 0.0
	return b
