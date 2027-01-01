extends Node
## 组织聚会：线人、暗号入场、聚会内交易 / 还价 / 寄售 / 求购 / 现场竞拍、暴露度与伏击、塔罗会。
## 状态全部放在 GameState.flags["gatherings"]（随存档），每场聚会当天的成员与拍品由「聚会 id + 天数」确定性生成。

const WEEKDAYS := ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
const ALIASES := [
	"戴面具的绅士", "兜帽下的女人", "灰袍人", "戴单片眼镜的老人", "拄拐的先生",
	"提灯的女士", "戴面纱的姑娘", "驼背的学者", "穿雨衣的人", "戴手套的先生",
	"声音沙哑的人", "抱着木匣的妇人", "戴鸟嘴面具的人", "沉默的高个子",
]
const SPRITES := ["gather_mask_m", "gather_mask_f"]
const GAP_NAMES := {1: "长间隔", 2: "短间隔", 3: "双重短间隔"}
const DIARY_ID := "book_cc105db665"
const SESSION_HOURS := 3
const EXPOSURE_AMBUSH := 60.0

var defs: Array = []
var defs_by_id: Dictionary = {}
var informants: Array = []
var inf_by_id: Dictionary = {}
var tarot_members: Array = []
var _sessions: Dictionary = {}


func _ready() -> void:
	_load()
	EventBus.day_passed.connect(_on_day_passed)


func _load() -> void:
	defs.clear()
	defs_by_id.clear()
	informants.clear()
	inf_by_id.clear()
	tarot_members.clear()
	var path := "res://data/world/gatherings.json"
	if not FileAccess.file_exists(path):
		push_warning("找不到聚会数据：%s" % path)
		return
	var raw := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("聚会数据解析失败")
		return
	for d in parsed.get("gatherings", []):
		defs.append(d)
		defs_by_id[str(d.get("id", ""))] = d
	for d in parsed.get("informants", []):
		informants.append(d)
		inf_by_id[str(d.get("id", ""))] = d
	for d in parsed.get("tarot_members", []):
		tarot_members.append(d)


# ------------------------------------------------------------------ 查询

func def(gid: String) -> Dictionary:
	return defs_by_id.get(gid, {})


func informant(iid: String) -> Dictionary:
	return inf_by_id.get(iid, {})


func all() -> Array:
	return defs


func _root() -> Dictionary:
	if typeof(GameState.flags.get("gatherings", null)) != TYPE_DICTIONARY:
		GameState.flags["gatherings"] = {}
	return GameState.flags["gatherings"]


func st(gid: String) -> Dictionary:
	var r: Dictionary = _root()
	if not r.has(gid):
		r[gid] = {
			"known": false, "pass_day": -999, "attended_day": -999, "blocked_day": -999,
			"exposure": 0.0, "wrong": 0, "consign": [], "wanted": [], "pickup": [],
			"commissions": [], "loyalty": {}, "claimed": {},
		}
	return r[gid]


func inf_state(iid: String) -> Dictionary:
	var r = GameState.flags.get("informants", null)
	if typeof(r) != TYPE_DICTIONARY:
		r = {}
		GameState.flags["informants"] = r
	if not (r as Dictionary).has(iid):
		(r as Dictionary)[iid] = {"trust": 0, "tip_day": -999, "intro_day": -999, "tip_index": 0}
	return (r as Dictionary)[iid]


func region_of(gid: String) -> String:
	var d := def(gid)
	var map_id := str(d.get("map_id", ""))
	if map_id == "":
		return "loen"
	return str(GameData.fixed_maps.get(map_id, {}).get("region", "loen"))


func next_session_day(gid: String) -> int:
	var d := def(gid)
	if d.is_empty():
		return -1
	var wd := int(d.get("weekday", 0))
	var today := WorldClock.day_index()
	if today % 7 == wd and WorldClock.hour() < int(d.get("hour", 20)) + SESSION_HOURS:
		return today
	return today + ((wd - today % 7 + 7) % 7)


func is_open(gid: String) -> bool:
	var d := def(gid)
	if d.is_empty():
		return false
	return WorldClock.day_index() % 7 == int(d.get("weekday", 0)) \
		and WorldClock.hour() >= int(d.get("hour", 20)) \
		and WorldClock.hour() < int(d.get("hour", 20)) + SESSION_HOURS


func days_until(gid: String) -> int:
	return maxi(0, next_session_day(gid) - WorldClock.day_index())


func session_label(gid: String) -> String:
	var d := def(gid)
	if d.is_empty():
		return ""
	return "%s %02d:00 起，持续 %d 小时" % [WEEKDAYS[int(d.get("weekday", 0)) % 7], int(d.get("hour", 20)), SESSION_HOURS]


func has_sefirah_access() -> bool:
	if GameState.cheat_active:
		return true
	var owned: Dictionary = GameState.flags.get("sefirah_claimed", {})
	return typeof(owned) == TYPE_DICTIONARY and owned.has("castle")


func access_state(gid: String) -> Dictionary:
	var d := def(gid)
	if d.is_empty():
		return {"ok": false, "reason": "没有这场聚会。"}
	var s := st(gid)
	var access := str(d.get("access", "intro"))
	if access == "sefirah":
		if not has_sefirah_access():
			return {"ok": false, "reason": "你需要源堡的印记（或金手指）才能踏上灰雾。"}
		if not is_open(gid):
			return {"ok": false, "reason": "塔罗会只在每周一下午三点召开。"}
		return {"ok": true, "reason": ""}
	if not bool(s.get("known", false)):
		return {"ok": false, "reason": "你还不知道这场聚会的存在。去找线人打听。"}
	if int(s.get("blocked_day", -999)) == WorldClock.day_index():
		return {"ok": false, "reason": "你今天敲门的方式太可疑，聚会已经改了地方。"}
	if not is_open(gid):
		var nd := next_session_day(gid)
		var when := "今天" if nd == WorldClock.day_index() else "%d 天后（%s）" % [nd - WorldClock.day_index(), WEEKDAYS[nd % 7]]
		return {"ok": false, "reason": "聚会时间未到：%s，%s。" % [when, session_label(gid)]}
	if int(s.get("pass_day", -999)) != WorldClock.day_index():
		if access == "cipher":
			return {"ok": false, "reason": "你还没有解读今天的暗号。", "need": "cipher"}
		return {"ok": false, "reason": "你还没有拿到引荐。", "need": "intro"}
	if GameState.money < int(d.get("fee", 0)):
		return {"ok": false, "reason": "入场费 %d 便士，你带的不够。" % int(d.get("fee", 0))}
	return {"ok": true, "reason": ""}


# ------------------------------------------------------------------ 线人

func buy_tip(iid: String) -> Dictionary:
	var inf := informant(iid)
	if inf.is_empty():
		return {"ok": false, "message": "找不到这个线人。"}
	var fee := int(inf.get("fee", 50))
	if GameState.money < fee:
		return {"ok": false, "message": "线人开价 %d 便士，你给不起。" % fee}
	var s := inf_state(iid)
	if int(s.get("tip_day", -999)) == WorldClock.day_index():
		return {"ok": false, "message": "他今天已经把话说完了，明天再来。"}
	GameState.money -= fee
	s["tip_day"] = WorldClock.day_index()
	s["trust"] = int(s.get("trust", 0)) + 1
	var tips: Array = inf.get("tips", [])
	var idx := int(s.get("tip_index", 0)) % maxi(1, tips.size())
	s["tip_index"] = idx + 1
	var text := str(tips[idx]) if not tips.is_empty() else "这两天没什么新鲜事。"
	# 首次打听会揭开聚会的存在
	var revealed: Array = []
	for gid in inf.get("knows", []):
		var g := def(str(gid))
		if g.is_empty():
			continue
		var gs := st(str(gid))
		if not bool(gs.get("known", false)):
			gs["known"] = true
			revealed.append(str(g.get("name", gid)))
	var extra := ""
	if not revealed.is_empty():
		extra = "\n\n他顺口提到：%s。" % "、".join(revealed)
	EventBus.notify("%s：%s%s" % [str(inf.get("name", "")), text, extra], "info")
	return {"ok": true, "message": text + extra, "revealed": revealed}


func ask_intro(iid: String, gid: String) -> Dictionary:
	var inf := informant(iid)
	var d := def(gid)
	if inf.is_empty() or d.is_empty():
		return {"ok": false, "message": "没有这条门路。"}
	var s := inf_state(iid)
	var gs := st(gid)
	if not bool(gs.get("known", false)):
		gs["known"] = true
	var fee := int(inf.get("fee", 50)) * 2
	if int(s.get("trust", 0)) < 2:
		return {"ok": false, "message": "他还不信任你。先多买几次情报（信任 %d/2）。" % int(s.get("trust", 0))}
	if GameState.money < fee:
		return {"ok": false, "message": "引荐要 %d 便士，你给不起。" % fee}
	GameState.money -= fee
	gs["pass_day"] = next_session_day(gid)
	s["intro_day"] = WorldClock.day_index()
	EventBus.notify("%s 替你写了引荐条：%s（%s）。" % [str(inf.get("name", "")), str(d.get("name", "")), session_label(gid)], "good")
	return {"ok": true, "message": "引荐到手。"}


# ------------------------------------------------------------------ 暗号

func cipher(gid: String) -> Dictionary:
	var d := def(gid)
	var day := WorldClock.day_index()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(gid) + day * 7919
	var heavy := rng.randi_range(3, 7)
	var light := rng.randi_range(1, 4)
	var gap := rng.randi_range(1, 3)
	var price_pound := rng.randi_range(2, 9)
	var shilling := rng.randi_range(1, 19)
	var ad := "%s · %s\n「%s」\n货物编号：%d - %d - %d\n报价：%d 镑 %d 先令，概不还价。\n落款：恩斯特商行（%s）" % [
		str(d.get("paper", "报纸")), WEEKDAYS[day % 7], str(d.get("ad_title", "收购货物")),
		heavy, light, gap, price_pound, shilling, str(d.get("place", ""))]
	var rule := "卡斯帕斯教你的规矩：广告「货物编号」的三段数字，依次是 重敲次数、轻敲次数、间隔方式（1 长 / 2 短 / 3 双重短）。"
	var answer := "重敲 %d 下，轻敲 %d 下，%s" % [heavy, light, str(GAP_NAMES.get(gap, "长间隔"))]
	var options: Array = [answer]
	var guard := 0
	while options.size() < 4 and guard < 40:
		guard += 1
		var h2 := heavy + rng.randi_range(-2, 2)
		var l2 := light + rng.randi_range(-1, 2)
		var g2 := rng.randi_range(1, 3)
		if h2 < 1 or l2 < 1:
			continue
		var text := "重敲 %d 下，轻敲 %d 下，%s" % [h2, l2, str(GAP_NAMES.get(g2, "长间隔"))]
		if text in options:
			continue
		options.append(text)
	# 确定性洗牌
	for i in range(options.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = options[i]
		options[i] = options[j]
		options[j] = tmp
	return {"ad": ad, "rule": rule, "options": options, "answer": options.find(answer), "day": day}


func solve_cipher(gid: String, idx: int) -> Dictionary:
	var c := cipher(gid)
	var s := st(gid)
	if int(c.get("answer", -1)) == idx:
		s["pass_day"] = WorldClock.day_index()
		s["wrong"] = 0
		EventBus.notify("门开了一条缝。暗号正确。", "good")
		return {"ok": true, "message": "暗号正确，你拿到了今晚的入场资格。"}
	s["wrong"] = int(s.get("wrong", 0)) + 1
	s["exposure"] = float(s.get("exposure", 0.0)) + 6.0
	WorldClock.fast_forward(40)
	if int(s.get("wrong", 0)) >= 3:
		s["blocked_day"] = WorldClock.day_index()
		s["wrong"] = 0
		EventBus.notify("你敲得太乱，里面的人直接从后门散了。今晚的聚会没了。", "bad")
		return {"ok": false, "message": "第三次敲错——里面的人散了，今晚的聚会取消。"}
	EventBus.notify("门后传来警惕的脚步声。你敲错了（%d/3），还白白耗掉 40 分钟。" % int(s.get("wrong", 0)), "warn")
	return {"ok": false, "message": "敲错了（%d/3）。" % int(s.get("wrong", 0))}


# ------------------------------------------------------------------ 当期聚会内容

func session(gid: String) -> Dictionary:
	var key := "%s:%d" % [gid, WorldClock.day_index()]
	if _sessions.has(key):
		return _sessions[key]
	var d := def(gid)
	var s := st(gid)
	var region := region_of(gid)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(gid) * 31 + WorldClock.day_index() * 7919
	var tier := int(d.get("tier", 0))
	var members: Array = []
	var lots: Array = []
	var tributes: Array = []
	if str(d.get("access", "")) == "sefirah":
		for i in range(tarot_members.size()):
			var tm: Dictionary = tarot_members[i]
			var wish := _pick_item(rng, tier, ["material", "mystic_material"])
			var reward := int(round(Economy.buy_price(wish, region) * 2.2)) + 40
			var trib: Dictionary = {"kind": "money", "amount": rng.randi_range(40, 180)}
			if rng.randf() < 0.3:
				trib = {"kind": "diary", "count": 1}
			elif rng.randf() < 0.3:
				trib = {"kind": "item", "id": _pick_item(rng, tier, ["mystic_material", "material"]), "count": 1}
			members.append({
				"slot": i, "alias": str(tm.get("name", "")), "real": str(tm.get("real", "")),
				"sprite": str(tm.get("sprite", "gather_mask_m")),
				"tribute": trib, "tribute_claimed": false,
				"wish": wish, "reward": reward, "wish_done": false,
			})
	else:
		var count := int(d.get("members", 4))
		var used: Array = []
		for i in range(count):
			var alias := str(ALIASES[rng.randi_range(0, ALIASES.size() - 1)])
			var guard := 0
			while alias in used and guard < 20:
				alias = str(ALIASES[rng.randi_range(0, ALIASES.size() - 1)])
				guard += 1
			used.append(alias)
			var offers: Array = []
			for k in range(rng.randi_range(2, 4)):
				if rng.randf() < 0.22:
					var rid := _pick_recipe(rng, tier)
					if rid != "":
						offers.append(_recipe_offer(rid, region, rng))
						continue
				var iid := _pick_item(rng, tier, [])
				if iid == "":
					continue
				var cnt := 1 if int(GameData.item(iid).get("rarity", 1)) >= 3 else rng.randi_range(1, 3)
				var price := int(round(Economy.buy_price(iid, region) * rng.randf_range(0.8, 1.3))) * cnt
				offers.append({"kind": "item", "id": iid, "count": cnt, "price": maxi(1, price),
					"name": str(GameData.item(iid).get("name", iid)), "sold": false})
			var wants: Array = []
			for k in range(rng.randi_range(1, 2)):
				var wid := _pick_item(rng, tier, ["material", "mystic_material"])
				if wid == "":
					continue
				var wp := int(round(Economy.buy_price(wid, region) * rng.randf_range(1.1, 1.45)))
				wants.append({"id": wid, "price": maxi(1, wp), "name": str(GameData.item(wid).get("name", wid)), "done": false})
			members.append({
				"slot": i, "alias": alias, "sprite": str(SPRITES[rng.randi_range(0, SPRITES.size() - 1)]),
				"offers": offers, "wants": wants, "haggled": false, "price_mul": 1.0, "buy_mul": 1.0,
				"refuse": false,
			})
		for i in range(3):
			var lid := _pick_item(rng, mini(2, tier + 1), ["artifact", "mystic_material", "material", "relic"])
			if lid == "":
				lid = _pick_item(rng, tier, [])
			if lid == "":
				continue
			var base := maxi(5, int(round(Economy.buy_price(lid, region) * 0.55)))
			lots.append({
				"idx": i, "id": lid, "name": str(GameData.item(lid).get("name", lid)),
				"base": base, "price": base, "leader": "", "calls": 3,
				"rival": str(ALIASES[rng.randi_range(0, ALIASES.size() - 1)]),
				"rival_max": int(round(base * rng.randf_range(1.5, 2.9))), "done": false, "log": [],
			})
	var out := {"gid": gid, "day": WorldClock.day_index(), "members": members, "lots": lots,
		"tributes": tributes, "attended": int(s.get("attended_day", -999)) == WorldClock.day_index()}
	_sessions[key] = out
	return out


func _pick_item(rng: RandomNumberGenerator, tier: int, categories: Array) -> String:
	var max_rarity := 2 + mini(2, tier)
	var allowed := ["material", "mystic_material", "consumable", "document", "equipment", "relic", "artifact"]
	if not categories.is_empty():
		allowed = categories
	var pool: Array = []
	for id in GameData.items.keys():
		var it: Dictionary = GameData.items[id]
		if str(it.get("category", "")) in allowed and int(it.get("rarity", 1)) <= max_rarity \
				and int(it.get("price", 0)) > 0:
			pool.append(str(id))
	if pool.is_empty():
		return ""
	return str(pool[rng.randi_range(0, pool.size() - 1)])


func _pick_recipe(rng: RandomNumberGenerator, tier: int) -> String:
	var pool: Array = []
	for rid in GameData.recipes.keys():
		var r: Dictionary = GameData.recipes[rid]
		var seq := int(r.get("seq", 9))
		if tier == 0 and seq < 8:
			continue
		if tier == 1 and seq < 6:
			continue
		pool.append(str(rid))
	if pool.is_empty():
		return ""
	return str(pool[rng.randi_range(0, pool.size() - 1)])


func _recipe_offer(rid: String, region: String, rng: RandomNumberGenerator) -> Dictionary:
	var r: Dictionary = GameData.recipes.get(rid, {})
	var out_id := str(r.get("output", ""))
	var base := int(Economy.buy_price(out_id, region)) if out_id != "" else 120
	var price := maxi(30, int(round(base * rng.randf_range(0.75, 1.15))) + 60)
	return {"kind": "recipe", "id": rid, "count": 1, "price": price,
		"name": str(r.get("name", rid)), "sold": false}


func member(gid: String, slot: int) -> Dictionary:
	var ses := session(gid)
	for m in ses["members"]:
		if int(m.get("slot", -1)) == slot:
			return m
	return {}


func offer_price(m: Dictionary, offer: Dictionary) -> int:
	return maxi(1, int(round(float(offer.get("price", 1)) * float(m.get("price_mul", 1.0)))))


func want_price(m: Dictionary, want: Dictionary) -> int:
	return maxi(1, int(round(float(want.get("price", 1)) * float(m.get("buy_mul", 1.0)))))


# ------------------------------------------------------------------ 交易

func buy_offer(gid: String, slot: int, idx: int) -> Dictionary:
	var m := member(gid, slot)
	if m.is_empty():
		return {"ok": false, "message": "人已经走了。"}
	if bool(m.get("refuse", false)):
		return {"ok": false, "message": "对方不想再和你说话。"}
	var offers: Array = m.get("offers", [])
	if idx < 0 or idx >= offers.size():
		return {"ok": false, "message": "没有这件货。"}
	var o: Dictionary = offers[idx]
	if bool(o.get("sold", false)):
		return {"ok": false, "message": "已经卖掉了。"}
	var price := offer_price(m, o)
	if GameState.money < price:
		return {"ok": false, "message": "钱不够（需要 %d 便士）。" % price}
	if str(o.get("kind", "item")) == "recipe":
		if str(o.get("id", "")) in GameState.known_recipes:
			return {"ok": false, "message": "你已经掌握这份配方了。"}
		GameState.money -= price
		GameState.learn_recipe(str(o.get("id", "")))
		o["sold"] = true
		EventBus.notify("从%s手里买下配方「%s」，花费 %d 便士。" % [str(m.get("alias", "")), str(o.get("name", "")), price], "trade")
		return {"ok": true, "message": "配方到手。", "price": price}
	var want_count := int(o.get("count", 1))
	var added := GameState.add_item(str(o.get("id", "")), want_count)
	if added < want_count:
		if added > 0:
			GameState.remove_item(str(o.get("id", "")), added)
		return {"ok": false, "message": "背包放不下了。"}
	GameState.money -= price
	o["sold"] = true
	EventBus.notify("从%s手里买下 %s ×%d，花费 %d 便士。" % [
		str(m.get("alias", "")), str(o.get("name", "")), int(o.get("count", 1)), price], "trade")
	EventBus.inventory_changed.emit()
	return {"ok": true, "message": "成交。", "price": price}


func sell_to(gid: String, slot: int, idx: int) -> Dictionary:
	var m := member(gid, slot)
	if m.is_empty():
		return {"ok": false, "message": "人已经走了。"}
	if bool(m.get("refuse", false)):
		return {"ok": false, "message": "对方不想再和你说话。"}
	var wants: Array = m.get("wants", [])
	if idx < 0 or idx >= wants.size():
		return {"ok": false, "message": "对方没有这个需求。"}
	var w: Dictionary = wants[idx]
	if bool(w.get("done", false)):
		return {"ok": false, "message": "已经收够了。"}
	if not GameState.has_item(str(w.get("id", "")), 1):
		return {"ok": false, "message": "你没有 %s。" % str(w.get("name", ""))}
	var price := want_price(m, w)
	GameState.remove_item(str(w.get("id", "")), 1)
	GameState.money += price
	w["done"] = true
	EventBus.notify("把 %s 卖给%s，得到 %d 便士。" % [str(w.get("name", "")), str(m.get("alias", "")), price], "trade")
	EventBus.inventory_changed.emit()
	return {"ok": true, "message": "成交。", "price": price}


func haggle(gid: String, slot: int, mode: String) -> Dictionary:
	## mode: "press" 压价（买更便宜）/ "raise" 抬价（卖更贵）。每场聚会每人只能还一次价。
	var m := member(gid, slot)
	if m.is_empty():
		return {"ok": false, "message": "人已经走了。"}
	if bool(m.get("haggled", false)):
		return {"ok": false, "message": "对方不会让你还第二次价。"}
	if bool(m.get("refuse", false)):
		return {"ok": false, "message": "对方不想再和你说话。"}
	m["haggled"] = true
	var s := st(gid)
	var d := def(gid)
	var chance := 0.32 + float(GameState.attrs.get("luck", 5)) * 0.02 \
		+ float(GameState.attrs.get("will", 5)) * 0.01 - 0.1 * float(d.get("tier", 0))
	chance = clampf(chance, 0.15, 0.9)
	if randf() <= chance:
		if mode == "press":
			m["price_mul"] = 0.8
			EventBus.notify("%s 松了口：「行，算你便宜点。」（买入价 -20%%）" % str(m.get("alias", "")), "good")
			return {"ok": true, "message": "压价成功，买入价 -20%。"}
		m["buy_mul"] = 1.25
		EventBus.notify("%s 咬牙点头：「……再加一点。」（收购价 +25%%）" % str(m.get("alias", "")), "good")
		return {"ok": true, "message": "抬价成功，收购价 +25%。"}
	m["refuse"] = true
	s["exposure"] = float(s.get("exposure", 0.0)) + 8.0
	EventBus.notify("%s 冷冷地转过身去，不再理你。周围有人开始打量你（暴露度 +8）。" % str(m.get("alias", "")), "bad")
	return {"ok": false, "message": "谈崩了，对方拒绝再交易。"}


# ------------------------------------------------------------------ 现场竞拍

func lot(gid: String, idx: int) -> Dictionary:
	var ses := session(gid)
	var lots: Array = ses.get("lots", [])
	if idx < 0 or idx >= lots.size():
		return {}
	return lots[idx]


func player_bid(gid: String, idx: int) -> Dictionary:
	var l := lot(gid, idx)
	if l.is_empty() or bool(l.get("done", false)):
		return {"ok": false, "message": "这件已经落槌。"}
	var price := int(l.get("price", 0))
	var next := price + maxi(2, int(round(price * 0.1)))
	if str(l.get("leader", "")) == "player":
		return {"ok": false, "message": "现在最高价就是你。"}
	if GameState.money < next:
		return {"ok": false, "message": "钱不够（加价后 %d 便士）。" % next}
	l["price"] = next
	l["leader"] = "player"
	(l["log"] as Array).append("你出价 %d" % next)
	var rival_max := int(l.get("rival_max", 0))
	var s := st(gid)
	if next < rival_max and randf() < 0.72:
		var up := next + maxi(2, int(round(next * randf_range(0.05, 0.14))))
		if up > rival_max:
			up = rival_max
		if up > next:
			l["price"] = up
			l["leader"] = "rival"
			(l["log"] as Array).append("%s 出价 %d" % [str(l.get("rival", "")), up])
			EventBus.notify("%s 举牌：%d 便士。" % [str(l.get("rival", "")), up], "info")
			return {"ok": true, "message": "你出价 %d，被%s以 %d 压过。" % [next, str(l.get("rival", "")), up]}
	l["calls"] = int(l.get("calls", 3)) - 1
	if int(l.get("calls", 0)) <= 0:
		return settle_lot(gid, idx)
	s["exposure"] = float(s.get("exposure", 0.0)) + 1.5
	return {"ok": true, "message": "你举牌 %d 便士，暂时领先（还剩 %d 次喊价）。" % [next, int(l.get("calls", 0))]}


func pass_lot(gid: String, idx: int) -> Dictionary:
	var l := lot(gid, idx)
	if l.is_empty() or bool(l.get("done", false)):
		return {"ok": false, "message": "这件已经落槌。"}
	if str(l.get("leader", "")) == "":
		l["leader"] = "rival"
		l["price"] = int(l.get("base", 1))
		(l["log"] as Array).append("%s 以起拍价 %d 拿下" % [str(l.get("rival", "")), int(l.get("price", 0))])
	l["calls"] = int(l.get("calls", 3)) - 1
	if int(l.get("calls", 0)) <= 0:
		return settle_lot(gid, idx)
	return {"ok": true, "message": "你放弃加价（还剩 %d 次喊价）。" % int(l.get("calls", 0))}


func settle_lot(gid: String, idx: int) -> Dictionary:
	var l := lot(gid, idx)
	if l.is_empty():
		return {"ok": false, "message": "没有这件拍品。"}
	l["done"] = true
	var price := int(l.get("price", 0))
	if str(l.get("leader", "")) == "player":
		if GameState.money < price:
			l["leader"] = "rival"
			EventBus.notify("你举了牌却掏不出钱，主持人冷冷地把货给了别人。", "bad")
			return {"ok": false, "message": "落槌时你付不起，货被%s拿走了。" % str(l.get("rival", ""))}
		var added_lot := GameState.add_item(str(l.get("id", "")), 1)
		if added_lot < 1:
			l["leader"] = "rival"
			EventBus.notify("你的背包塞满了，拍品归了别人。", "bad")
			return {"ok": false, "message": "背包满了，货被%s拿走了。" % str(l.get("rival", ""))}
		GameState.money -= price
		EventBus.notify("落槌！%s 归你了，花费 %d 便士。" % [str(l.get("name", "")), price], "trade")
		EventBus.inventory_changed.emit()
		return {"ok": true, "message": "落槌成交：%s（%d 便士）。" % [str(l.get("name", "")), price]}
	EventBus.notify("落槌：%s 被%s以 %d 便士买走。" % [str(l.get("name", "")), str(l.get("rival", "")), price], "info")
	return {"ok": true, "message": "流拍：%s 归了%s。" % [str(l.get("name", "")), str(l.get("rival", ""))]}


# ------------------------------------------------------------------ 寄售与求购

func consign(gid: String, item_id: String, count: int = 1) -> Dictionary:
	var s := st(gid)
	if not GameState.has_item(item_id, count):
		return {"ok": false, "message": "你没有这么多。"}
	var it: Dictionary = GameData.item(item_id)
	if str(it.get("category", "")) in ["quest", "uniqueness"]:
		return {"ok": false, "message": "这种东西没人敢收。"}
	var price := maxi(2, int(round(Economy.buy_price(item_id, region_of(gid)) * 1.1)))
	GameState.remove_item(item_id, count)
	var arr: Array = s.get("consign", [])
	arr.append({"id": item_id, "count": count, "price": price, "day": WorldClock.day_index(),
		"name": str(it.get("name", item_id))})
	s["consign"] = arr
	EventBus.notify("把 %s ×%d 寄售给主持人，要价 %d 便士/件，下一场聚会结算。" % [str(it.get("name", item_id)), count, price], "trade")
	EventBus.inventory_changed.emit()
	return {"ok": true, "message": "已寄售。"}


func post_wanted(gid: String, item_id: String) -> Dictionary:
	var s := st(gid)
	var it: Dictionary = GameData.item(item_id)
	if it.is_empty():
		return {"ok": false, "message": "没有这件东西。"}
	var price := maxi(3, int(round(Economy.buy_price(item_id, region_of(gid)) * 1.5)))
	if GameState.money < price:
		return {"ok": false, "message": "登记求购要预付 %d 便士的定金，你给不起。" % price}
	GameState.money -= price
	var arr: Array = s.get("wanted", [])
	arr.append({"id": item_id, "price": price, "day": WorldClock.day_index(), "name": str(it.get("name", item_id))})
	s["wanted"] = arr
	EventBus.notify("向主持人登记求购 %s（预付 %d 便士），下一场聚会有人带来就能取货。" % [str(it.get("name", item_id)), price], "trade")
	return {"ok": true, "message": "已登记求购。"}


func collect_pickup(gid: String, idx: int) -> Dictionary:
	var s := st(gid)
	var arr: Array = s.get("pickup", [])
	if idx < 0 or idx >= arr.size():
		return {"ok": false, "message": "没有这件货。"}
	var e: Dictionary = arr[idx]
	var want_pick := int(e.get("count", 1))
	var added_pick := GameState.add_item(str(e.get("id", "")), want_pick)
	if added_pick < want_pick:
		if added_pick > 0:
			GameState.remove_item(str(e.get("id", "")), added_pick)
		return {"ok": false, "message": "背包放不下了。"}
	arr.remove_at(idx)
	s["pickup"] = arr
	EventBus.notify("取走了 %s ×%d。" % [str(e.get("name", "")), int(e.get("count", 1))], "trade")
	EventBus.inventory_changed.emit()
	return {"ok": true, "message": "已取货。"}


func host_appraise(gid: String, item_id: String) -> Dictionary:
	## 主持人鉴定：智慧之眼的戒指「真实，有效！」——花钱保证一次成功。
	var it: Dictionary = GameData.item(item_id)
	if it.is_empty():
		return {"ok": false, "message": "没有这种材料。"}
	if not bool(it.get("identifiable", false)):
		return {"ok": false, "message": "「%s」不需要鉴定。" % str(it.get("name", item_id))}
	if GameState.is_identified(item_id):
		return {"ok": false, "message": "你早就认得「%s」了。" % str(it.get("name", item_id))}
	if not GameState.has_item(item_id, 1):
		return {"ok": false, "message": "背包里没有这种材料。"}
	var cost := 40 + int(it.get("rarity", 1)) * 25
	if str(def(gid).get("id", "")) != "backlund_wise_eye":
		cost = int(cost * 1.4)
	if GameState.money < cost:
		return {"ok": false, "message": "鉴定费 %d 便士，你给不起。" % cost}
	GameState.money -= cost
	GameState.mark_identified(item_id)
	EventBus.notify("主持人举起戒指：「真实，有效。」——%s（花费 %d 便士）" % [str(it.get("name", item_id)), cost], "good")
	return {"ok": true, "message": "鉴定完成：%s。%s" % [str(it.get("name", item_id)), str(it.get("desc", ""))]}


# ------------------------------------------------------------------ 塔罗会

func claim_tribute(gid: String, slot: int) -> Dictionary:
	var m := member(gid, slot)
	if m.is_empty():
		return {"ok": false, "message": "没有这位成员。"}
	if bool(m.get("tribute_claimed", false)):
		return {"ok": false, "message": "这份献祭已经收过了。"}
	var t: Dictionary = m.get("tribute", {})
	var kind := str(t.get("kind", "money"))
	if kind == "money":
		var amt := int(t.get("amount", 0))
		GameState.money += amt
		m["tribute_claimed"] = true
		EventBus.notify("%s 献上 %d 便士。" % [str(m.get("alias", "")), amt], "trade")
		return {"ok": true, "message": "收下 %d 便士。" % amt}
	if kind == "diary":
		var want_diary := int(t.get("count", 1))
		var added_diary := GameState.add_item(DIARY_ID, want_diary)
		if added_diary < want_diary:
			if added_diary > 0:
				GameState.remove_item(DIARY_ID, added_diary)
			return {"ok": false, "message": "背包放不下了。"}
		m["tribute_claimed"] = true
		EventBus.notify("%s 献上一页罗塞尔日记。" % str(m.get("alias", "")), "mystic")
		EventBus.inventory_changed.emit()
		return {"ok": true, "message": "收下罗塞尔日记残页。"}
	var iid := str(t.get("id", ""))
	var want_trib := int(t.get("count", 1))
	var added_trib := GameState.add_item(iid, want_trib)
	if added_trib < want_trib:
		if added_trib > 0:
			GameState.remove_item(iid, added_trib)
		return {"ok": false, "message": "背包放不下了。"}
	m["tribute_claimed"] = true
	EventBus.notify("%s 献上 %s。" % [str(m.get("alias", "")), str(GameData.item(iid).get("name", iid))], "mystic")
	EventBus.inventory_changed.emit()
	return {"ok": true, "message": "已收下。"}


func grant_wish(gid: String, slot: int) -> Dictionary:
	var m := member(gid, slot)
	if m.is_empty():
		return {"ok": false, "message": "没有这位成员。"}
	if bool(m.get("wish_done", false)):
		return {"ok": false, "message": "已经赐予过了。"}
	var iid := str(m.get("wish", ""))
	if not GameState.has_item(iid, 1):
		return {"ok": false, "message": "你没有 %s。" % str(GameData.item(iid).get("name", iid))}
	GameState.remove_item(iid, 1)
	var reward := int(m.get("reward", 0))
	GameState.money += reward
	m["wish_done"] = true
	var s := st(gid)
	var loy: Dictionary = s.get("loyalty", {})
	loy[str(m.get("alias", ""))] = int(loy.get(str(m.get("alias", "")), 0)) + 1
	s["loyalty"] = loy
	EventBus.notify("你将 %s 赐予%s，对方回赠 %d 便士（忠诚 +1）。" % [
		str(GameData.item(iid).get("name", iid)), str(m.get("alias", "")), reward], "good")
	EventBus.inventory_changed.emit()
	return {"ok": true, "message": "赐予成功。"}


func post_commission(gid: String, kind: String) -> Dictionary:
	var s := st(gid)
	var cost := 25.0
	if GameState.spirit < cost:
		return {"ok": false, "message": "灵性不足（需要 %d）。" % int(cost)}
	GameState.spirit -= cost
	var arr: Array = s.get("commissions", [])
	arr.append({"kind": kind, "day": WorldClock.day_index(), "done": false})
	s["commissions"] = arr
	var label: String = str({"material": "搜集材料", "intel": "打探情报", "hunt": "猎杀邪教徒"}.get(kind, kind))
	EventBus.notify("你在灰雾之上发布委托：%s（消耗 %d 灵性），两天后有结果。" % [label, int(cost)], "mystic")
	return {"ok": true, "message": "委托已发布。"}


# ------------------------------------------------------------------ 结算与每日推进

func _on_day_passed(day: int) -> void:
	for d in defs:
		var gid := str(d.get("id", ""))
		var s := st(gid)
		s["exposure"] = maxf(0.0, float(s.get("exposure", 0.0)) - 4.0)
		var is_session_day := day % 7 == int(d.get("weekday", 0))
		if str(d.get("access", "")) == "sefirah":
			_settle_commissions(gid, s, day)
			continue
		if not is_session_day:
			continue
		# 寄售结算
		var cons: Array = s.get("consign", [])
		var left: Array = []
		for e in cons:
			if int(e.get("day", 0)) >= day:
				left.append(e)
				continue
			if randf() < 0.8:
				var gain := int(round(float(e.get("price", 1)) * float(e.get("count", 1)) * 0.9))
				GameState.money += gain
				EventBus.notify("聚会寄售成交：%s ×%d，扣除一成佣金后到手 %d 便士。" % [
					str(e.get("name", "")), int(e.get("count", 1)), gain], "trade")
			else:
				left.append(e)
		s["consign"] = left
		# 求购结算
		var wants: Array = s.get("wanted", [])
		var wleft: Array = []
		var pickup: Array = s.get("pickup", [])
		for w in wants:
			if int(w.get("day", 0)) >= day:
				wleft.append(w)
				continue
			if randf() < 0.55:
				pickup.append({"id": str(w.get("id", "")), "count": 1, "price": int(w.get("price", 0)),
					"name": str(w.get("name", ""))})
				EventBus.notify("有人带来了你求购的 %s，去聚会主持人那里取货。" % str(w.get("name", "")), "good")
			else:
				EventBus.notify("没人带来你求购的 %s，定金不退。" % str(w.get("name", "")), "warn")
		s["wanted"] = wleft
		s["pickup"] = pickup
		# 高信任线人直接把暗号告诉你
		var introducer := str(d.get("introducer", ""))
		if introducer != "":
			var ist := inf_state(introducer)
			if int(ist.get("trust", 0)) >= 3 and bool(s.get("known", false)) \
					and int(s.get("pass_day", -999)) != day:
				s["pass_day"] = day
				EventBus.notify("%s 托人带话：今晚的暗号是「%s」，直接去就行。" % [
					str(informant(introducer).get("name", "线人")), str(d.get("place", ""))], "good")
	# 线人主动通报：明天有聚会
	for inf in informants:
		var iid2 := str(inf.get("id", ""))
		var ist2 := inf_state(iid2)
		if int(ist2.get("trust", 0)) < 2:
			continue
		for gid2 in inf.get("knows", []):
			var d2 := def(str(gid2))
			if d2.is_empty():
				continue
			if (day + 1) % 7 == int(d2.get("weekday", 0)):
				EventBus.notify("%s 托人带话：明晚 %02d:00，%s，别迟到。" % [
					str(inf.get("name", "")), int(d2.get("hour", 20)), str(d2.get("place", ""))], "info")


func _settle_commissions(gid: String, s: Dictionary, day: int) -> void:
	var arr: Array = s.get("commissions", [])
	var left: Array = []
	for c in arr:
		if bool(c.get("done", false)) or int(c.get("day", 0)) + 2 > day:
			left.append(c)
			continue
		c["done"] = true
		var kind := str(c.get("kind", "material"))
		if kind == "material":
			var rng := RandomNumberGenerator.new()
			rng.seed = day * 131 + arr.size()
			var iid := _pick_item(rng, 2, ["material", "mystic_material"])
			if iid != "" and GameState.add_item(iid, 2) < 2:
				EventBus.notify("塔罗会委托完成：成员们献上 %s ×2。" % str(GameData.item(iid).get("name", iid)), "good")
			else:
				GameState.money += 120
				EventBus.notify("塔罗会委托完成：成员们凑了 120 便士献上。", "trade")
		elif kind == "intel":
			GameState.change_sanity(6.0)
			EventBus.notify("塔罗会委托完成：成员们带回几份情报，你的理智 +6。", "mystic")
		else:
			GameState.money += 160
			GameState.dust += 6
			EventBus.notify("塔罗会委托完成：邪教徒被清理，成员献上 160 便士与 6 粉尘。", "good")
	s["commissions"] = left


func mark_attended(gid: String) -> void:
	var s := st(gid)
	s["attended_day"] = WorldClock.day_index()
	s["exposure"] = float(s.get("exposure", 0.0)) + 10.0 + 20.0 * float(def(gid).get("danger", 0.0))
	if GameState.stats_counters.has("gatherings"):
		GameState.stats_counters["gatherings"] = int(GameState.stats_counters["gatherings"]) + 1
	else:
		GameState.stats_counters["gatherings"] = 1


func exposure(gid: String) -> float:
	return float(st(gid).get("exposure", 0.0))


func ambush_expected(gid: String) -> bool:
	return exposure(gid) >= EXPOSURE_AMBUSH


func reset_sessions() -> void:
	_sessions.clear()
