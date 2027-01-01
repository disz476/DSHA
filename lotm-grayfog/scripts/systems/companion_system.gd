class_name CompanionSystem
extends RefCounted
## 同伴：招募、好感、赠礼、切磋、编队。数据在 data/world/companions.json。

const DATA_PATH := "res://data/world/companions.json"
const MAX_ACTIVE := 3
static var _cache: Array = []


static func all() -> Array:
	if _cache.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Array:
				_cache = parsed
	return _cache


static func def(cid: String) -> Dictionary:
	for c in all():
		if str(c.get("id", "")) == cid:
			return c
	return {}


static var order: String = "follow"


static func set_order(o: String) -> void:
	if o in ["follow", "focus", "hold", "retreat"]:
		order = o


static func order_name() -> String:
	match order:
		"focus": return "集火"
		"hold": return "固守"
		"retreat": return "撤退"
		_: return "跟随"


static func ensure_state() -> void:
	if typeof(GameState.companions) != TYPE_DICTIONARY:
		GameState.companions = {}
	if typeof(GameState.party) != TYPE_ARRAY:
		GameState.party = []


static func state(cid: String) -> Dictionary:
	ensure_state()
	if not GameState.companions.has(cid):
		GameState.companions[cid] = {"affinity": int(def(cid).get("affinity", 0)), "recruited": false}
	return GameState.companions[cid]


static func is_recruited(cid: String) -> bool:
	return bool(state(cid).get("recruited", false))


static func affinity(cid: String) -> int:
	return int(state(cid).get("affinity", 0))


static func add_affinity(cid: String, amount: int) -> void:
	var st := state(cid)
	st["affinity"] = clampi(int(st.get("affinity", 0)) + amount, -100, 100)
	GameState.companions[cid] = st


static func recruit(cid: String) -> Dictionary:
	var d := def(cid)
	if d.is_empty():
		return {"ok": false, "message": "没有这个人。"}
	if is_recruited(cid):
		return {"ok": false, "message": "他/她已经在你队伍里了。"}
	var cost := int(d.get("hire", 100))
	if GameState.money < cost:
		return {"ok": false, "message": "招募需要 %d 便士。" % cost}
	GameState.money -= cost
	var st := state(cid)
	st["recruited"] = true
	GameState.companions[cid] = st
	if GameState.party.size() < MAX_ACTIVE:
		GameState.party.append(cid)
	EventBus.notify("%s 加入了队伍。" % str(d.get("name", cid)), "good")
	return {"ok": true}


static func dismiss(cid: String) -> void:
	ensure_state()
	GameState.party.erase(cid)


static func toggle_active(cid: String) -> Dictionary:
	ensure_state()
	if not is_recruited(cid):
		return {"ok": false, "message": "尚未招募。"}
	if cid in GameState.party:
		GameState.party.erase(cid)
		return {"ok": true, "message": "已留在驻地。"}
	if GameState.party.size() >= MAX_ACTIVE:
		return {"ok": false, "message": "队伍已满（%d 人）。" % MAX_ACTIVE}
	GameState.party.append(cid)
	return {"ok": true, "message": "已加入随行队伍。"}


static func gift(cid: String, item_id: String) -> Dictionary:
	if not GameState.has_item(item_id, 1):
		return {"ok": false, "message": "背包里没有这件东西。"}
	var d := def(cid)
	var liked: Array = d.get("likes", [])
	GameState.remove_item(item_id, 1)
	var gain := 12 if item_id in liked else 3
	add_affinity(cid, gain)
	EventBus.notify("%s 收下了礼物，好感 +%d。" % [str(d.get("name", cid)), gain], "social")
	return {"ok": true, "gain": gain}


static func spar(cid: String) -> Dictionary:
	"""切磋：按属性与一点运气判定，不伤性命，胜者得经验与好感。"""
	var d := def(cid)
	if d.is_empty():
		return {"ok": false, "message": "找不到切磋对象。"}
	var my := float(GameState.level) * 8.0 + float(10 - GameState.sequence) * 3.0 + randf() * 25.0
	var his := float(d.get("seq", 9)) * -2.0 + float(d.get("atk", 10)) * 1.5 + float(d.get("hp", 100)) * 0.08 + randf() * 25.0
	if my >= his:
		add_affinity(cid, 3)
		GameState.gain_xp(15 + int(d.get("seq", 9)))
		return {"ok": true, "win": true, "message": "你赢了切磋。%s 心服口服，好感 +3。" % str(d.get("name", cid))}
	add_affinity(cid, 1)
	return {"ok": true, "win": false, "message": "你输给了%s，但对方指点了几句，好感 +1。" % str(d.get("name", cid))}


static func affinity_title(cid: String) -> String:
	var a := affinity(cid)
	if a >= 70: return "生死之交"
	if a >= 40: return "信赖"
	if a >= 15: return "熟络"
	if a >= 0: return "点头之交"
	if a >= -20: return "冷淡"
	return "敌视"
