extends Node
## 世界模拟（WorldSim）：即使玩家不在场，地区、势力、经济与历史也继续演化。
## 它是「抽象层」——不生成实体、不渲染，只用数值与事件推动世界。

var regions: Dictionary = {}     # region_id -> 状态
var factions: Dictionary = {}    # faction_id -> 状态
var active_events: Array = []    # 正在发生的世界事件
var history: Array = []          # 编年史
var pending_notices: Array = []
var last_hour_processed: int = -1
var last_day_processed: int = -1

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	reset()


func reset() -> void:
	regions.clear()
	factions.clear()
	active_events.clear()
	history.clear()
	pending_notices.clear()
	last_hour_processed = -1
	last_day_processed = -1
	for rid in GameData.regions.keys():
		var r: Dictionary = GameData.regions[rid]
		regions[rid] = {
			"id": rid,
			"name": str(r.get("name", rid)),
			"prosperity": 50 + _rng.randi_range(-8, 8),
			"security": 60 - int(r.get("danger", 1)) * 8,
			"tension": 20 + int(r.get("danger", 1)) * 5,
			"unrest": 0,
			"prices": {"material": 1.0, "mystic_material": 1.0, "consumable": 1.0, "equipment": 1.0},
		}
	for fid in GameData.factions.keys():
		var f: Dictionary = GameData.factions[fid]
		factions[fid] = {
			"id": fid,
			"name": str(f.get("name", fid)),
			"power": float(f.get("influence", 40)),
			"stance": "中立",
			"player_rep": 0.0,
			"last_move": "",
		}
	history.append({"day": 0, "text": "你在廷根醒来。灰雾很低，钟声很远。"})


# ------------------------------------------------------------------ 时间推进

func tick_minute(total: int) -> void:
	var hour := int(total / 60)
	var day := int(total / 1440)
	if last_hour_processed < 0:
		last_hour_processed = hour
		last_day_processed = day
	if hour != last_hour_processed:
		last_hour_processed = hour
		_hourly(hour)
	if day != last_day_processed:
		last_day_processed = day
		_daily(day)


func _hourly(hour: int) -> void:
	Finance.hourly()
	_expire_events()
	# 每小时小幅度漂移
	for rid in regions.keys():
		var st: Dictionary = regions[rid]
		st["prosperity"] = clampi(int(st["prosperity"]) + _rng.randi_range(-1, 1), 0, 100)
		st["security"] = clampi(int(st["security"]) + _rng.randi_range(-1, 1), 0, 100)
		st["tension"] = clampi(int(st["tension"]) + _rng.randi_range(-1, 1), 0, 100)
		st["unrest"] = clampi(int(st["unrest"]) + (-1 if _rng.randf() < 0.6 else 1), 0, 100)
	# 每 3 小时尝试触发一个世界事件
	if hour % 3 == 0 and active_events.size() < 4:
		_try_trigger_event()
	# 势力动作
	if hour % 6 == 0:
		_faction_move()


func _daily(day: int) -> void:
	Finance.daily()
	for rid in regions.keys():
		var st: Dictionary = regions[rid]
		var prosperity := int(st["prosperity"])
		var security := int(st["security"])
		st["prosperity"] = clampi(prosperity + (1 if security > 55 else -1), 0, 100)
		for cat in st["prices"].keys():
			var base: float = 1.0 + (60.0 - float(prosperity)) / 200.0
			st["prices"][cat] = clampf(base + _rng.randf_range(-0.05, 0.05), 0.6, 2.2)
	# 记录一条历史
	var rid_pick := _pick(regions.keys())
	if rid_pick != "":
		var st2: Dictionary = regions[rid_pick]
		var line := ""
		var roll := _rng.randf()
		if roll < 0.3:
			line = "%s的治安%s，市民议论纷纷。" % [st2["name"], "有所好转" if int(st2["security"]) > 55 else "继续恶化"]
		elif roll < 0.6:
			line = "%s的集市价格上涨，面包与蜡烛都贵了。" % st2["name"]
		else:
			line = "%s的教堂钟声响了一整夜，没人说清为什么。" % st2["name"]
		push_history(day, line)


func push_history(day: int, text: String) -> void:
	history.append({"day": day, "text": text})
	if history.size() > 200:
		history.pop_front()
	if GameState:
		var arr: Array = GameState.flags_world.get("history", [])
		arr.append({"day": day, "text": text})
		while arr.size() > 200:
			arr.pop_front()
		GameState.flags_world["history"] = arr


# ------------------------------------------------------------------ 事件

func _try_trigger_event() -> void:
	var ids: Array = GameData.world_events.keys()
	if ids.is_empty():
		return
	var total := 0
	for id in ids:
		total += int(GameData.world_events[id].get("weight", 10))
	var pick := _rng.randi_range(0, maxi(total - 1, 0))
	var acc := 0
	var chosen := ""
	for id in ids:
		acc += int(GameData.world_events[id].get("weight", 10))
		if pick < acc:
			chosen = id
			break
	if chosen == "":
		return
	# 只在该事件允许的地区发生
	var ev: Dictionary = GameData.world_events[chosen]
	var allowed: Array = ev.get("regions", [])
	var rid := ""
	if allowed.is_empty():
		rid = str(GameState.zone_region)
	else:
		var candidates: Array = []
		for r in allowed:
			if regions.has(r):
				candidates.append(r)
			elif str(GameState.zone_region) == str(r):
				candidates.append(str(GameState.zone_region))
		if candidates.is_empty():
			return
		rid = str(candidates[_rng.randi() % candidates.size()])
	var dur := int(ev.get("duration_hours", 6))
	active_events.append({
		"id": chosen,
		"name": str(ev.get("name", chosen)),
		"region": rid,
		"ends_at": WorldClock.total_minutes + dur * 60,
		"effects": ev.get("effects", {}),
		"desc": str(ev.get("desc", "")),
	})
	_apply_event_effects(rid, ev.get("effects", {}), 1)
	pending_notices.append("世界事件：%s —— %s" % [str(ev.get("name", chosen)), str(ev.get("desc", ""))])
	EventBus.world_event.emit(ev)
	push_history(int(WorldClock.total_minutes / 1440), "%s：%s" % [regions.get(rid, {}).get("name", rid), str(ev.get("name", chosen))])


func _apply_event_effects(rid: String, effects: Dictionary, sign: int) -> void:
	if not regions.has(rid):
		return
	var st: Dictionary = regions[rid]
	if effects.has("madness_per_hour"):
		pass
	if effects.has("encounter_rate"):
		st["unrest"] = clampi(int(st["unrest"]) + sign * 6, 0, 100)
	if effects.has("visibility"):
		st["security"] = clampi(int(st["security"]) + sign * 2, 0, 100)
	if effects.has("sailing_risk"):
		st["prosperity"] = clampi(int(st["prosperity"]) - sign * 3, 0, 100)
	st["tension"] = clampi(int(st["tension"]) + sign * 4, 0, 100)


func _expire_events() -> void:
	var now := WorldClock.total_minutes
	for i in range(active_events.size() - 1, -1, -1):
		var e: Dictionary = active_events[i]
		if int(e.get("ends_at", 0)) <= now:
			_apply_event_effects(str(e.get("region", "")), e.get("effects", {}), -1)
			pending_notices.append("「%s」结束了。" % str(e.get("name", "")))
			active_events.remove_at(i)


func _faction_move() -> void:
	if factions.is_empty():
		return
	var fids: Array = factions.keys()
	var fid: String = str(fids[_rng.randi() % fids.size()])
	var f: Dictionary = factions[fid]
	var roll := _rng.randf()
	if roll < 0.4:
		f["power"] = clampf(float(f["power"]) + _rng.randf_range(-2.0, 2.0), 0.0, 100.0)
		f["last_move"] = "扩张影响力"
	elif roll < 0.7:
		f["last_move"] = "收缩、观望"
	else:
		f["last_move"] = "与对手发生摩擦"
		var others: Array = []
		for other in fids:
			if other != fid:
				others.append(other)
		if not others.is_empty():
			var foe := str(others[_rng.randi() % others.size()])
			factions[foe]["power"] = clampf(float(factions[foe]["power"]) - _rng.randf_range(0.0, 1.5), 0.0, 100.0)


func consume_pending_notice() -> String:
	if pending_notices.is_empty():
		return ""
	return str(pending_notices.pop_front())


# ------------------------------------------------------------------ 查询

func region_state(rid: String) -> Dictionary:
	return regions.get(rid, {})


func danger_modifier(rid: String) -> float:
	var st: Dictionary = regions.get(rid, {})
	if st.is_empty():
		return 1.0
	return clampf(1.0 + (50.0 - float(st.get("security", 50))) / 100.0, 0.6, 1.8)


func price_modifier(rid: String, category: String) -> float:
	var st: Dictionary = regions.get(rid, {})
	if st.is_empty():
		return 1.0
	return float(st.get("prices", {}).get(category, 1.0))


func faction_power(fid: String) -> float:
	return float(factions.get(fid, {}).get("power", 0.0))


func add_player_rep(fid: String, value: float) -> void:
	if factions.has(fid):
		factions[fid]["player_rep"] = float(factions[fid].get("player_rep", 0.0)) + value
		GameState.add_reputation(fid, value)


func recent_history(n: int = 8) -> Array:
	var out: Array = []
	for i in range(maxi(0, history.size() - n), history.size()):
		out.append(history[i])
	return out


# ------------------------------------------------------------------ 存档

func export_state() -> Dictionary:
	return {
		"regions": regions.duplicate(true),
		"factions": factions.duplicate(true),
		"active_events": active_events.duplicate(true),
		"history": history.duplicate(true),
		"last_hour": last_hour_processed,
		"last_day": last_day_processed,
	}


func import_state(d: Dictionary) -> void:
	if d.is_empty():
		return
	regions = d.get("regions", regions)
	factions = d.get("factions", factions)
	active_events = d.get("active_events", active_events)
	history = d.get("history", history)
	last_hour_processed = int(d.get("last_hour", -1))
	last_day_processed = int(d.get("last_day", -1))


# ------------------------------------------------------------------ 工具

func _pick(arr: Array) -> String:
	if arr.is_empty():
		return ""
	return str(arr[_rng.randi() % arr.size()])
