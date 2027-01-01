extends RefCounted
## 神奇物品系统：非凡物品 / 非凡武器 / 灵性符咒 / 附魔。
## 原著规则（起点「神奇物品」手册）：
##  - 非凡武器是把非凡能力固化在物品上，不含非凡特性，因此**有一定使用期限**；
##  - 灵性符咒必须借助仪式铭刻，制作者自设开启咒文，念完咒文灌注灵性后**三秒内丢向目标**；
##  - 低品级符咒的灵性会不断衰退，**每两周必须重新制作**；阳炎符咒等较高级的可维持一年。

const ENCHANT_SLOTS := ["weapon", "armor", "hands", "cloak", "head", "feet", "accessory"]


# ------------------------------------------------------------------ 非凡物品 / 非凡武器

static func wonder_of(item_id: String) -> Dictionary:
	var it: Dictionary = GameData.item(item_id)
	return it.get("wonder", {})


static func is_wonder(item_id: String) -> bool:
	return not wonder_of(item_id).is_empty()


static func first_day(item_id: String) -> int:
	if not GameState.wonder_day.has(item_id):
		GameState.wonder_day[item_id] = WorldClock.day_index()
	return int(GameState.wonder_day[item_id])


static func days_left(item_id: String) -> int:
	var w: Dictionary = wonder_of(item_id)
	var exp_days: int = int(w.get("expire_days", 0) or 0)
	if exp_days <= 0:
		return -1
	return exp_days - (WorldClock.day_index() - first_day(item_id))


static func usable(item_id: String) -> bool:
	var left := days_left(item_id)
	return left == -1 or left > 0


static func abilities() -> Array:
	"""已装备且未失效的神奇物品主动能力 + 附魔能力。"""
	var out: Array = []
	for slot in GameState.equipment.keys():
		var iid := str(GameState.equipment[slot])
		if not is_wonder(iid) or not usable(iid):
			continue
		var ab: Dictionary = wonder_of(iid).get("ability", {})
		if not ab.is_empty():
			out.append(ab)
	out.append_array(enchant_abilities())
	return out


# ------------------------------------------------------------------ 附魔

static func enchant_abilities() -> Array:
	var out: Array = []
	for slot in GameState.enchants.keys():
		var e: Dictionary = GameState.enchants[slot]
		if int(WorldClock.day_index()) - int(e.get("day", 0)) >= int(e.get("days", 0)):
			continue
		var ab: Dictionary = e.get("ability", {})
		if not ab.is_empty():
			out.append(ab)
	return out


static func enchant_stats() -> Dictionary:
	var out := {"hp": 0.0, "spirit": 0.0, "atk": 0.0, "def": 0.0}
	for slot in GameState.enchants.keys():
		var e: Dictionary = GameState.enchants[slot]
		if int(WorldClock.day_index()) - int(e.get("day", 0)) >= int(e.get("days", 0)):
			continue
		var st: Dictionary = e.get("stats", {})
		for k in out.keys():
			out[k] += float(st.get(k, 0))
	return out


static func enchant_days_left(slot: String) -> int:
	if not GameState.enchants.has(slot):
		return 0
	var e: Dictionary = GameState.enchants[slot]
	return maxi(0, int(e.get("days", 0)) - (WorldClock.day_index() - int(e.get("day", 0))))


static func enchant_cost(ability: Dictionary) -> Dictionary:
	var seq: int = int(ability.get("seq", 9))
	var gap: int = 9 - seq
	return {"dust": 40 + gap * 30, "spirit": 20 + gap * 8, "days": mini(365, 30 + gap * 20)}


static func enchantable_abilities() -> Array:
	"""可用来附魔的能力：玩家已掌握的途径能力。"""
	var out: Array = []
	if not GameState.is_beyonder():
		return out
	for a in GameData.unlocked_active_skills(GameState.pathway_id, GameState.sequence):
		if str(a.get("type", "active")) == "passive":
			continue
		out.append(a)
	return out


static func enchant(slot: String, ability_id: String) -> Dictionary:
	if not (slot in ENCHANT_SLOTS):
		return {"ok": false, "message": "这个部位无法附魔。"}
	if not GameState.equipment.has(slot):
		return {"ok": false, "message": "该部位没有装备。"}
	var src: Dictionary = {}
	for a in enchantable_abilities():
		if str(a.get("id", "")) == ability_id:
			src = a
			break
	if src.is_empty():
		return {"ok": false, "message": "你还没有掌握这项非凡能力。"}
	var cost: Dictionary = enchant_cost(src)
	if GameState.dust < int(cost["dust"]):
		return {"ok": false, "message": "灵性粉尘不足（需要 %d）。" % int(cost["dust"])}
	if GameState.spirit < float(cost["spirit"]):
		return {"ok": false, "message": "灵性不足（需要 %d）。" % int(cost["spirit"])}
	GameState.dust -= int(cost["dust"])
	GameState.use_spirit(float(cost["spirit"]))
	var ab: Dictionary = src.duplicate(true)
	ab["id"] = "enc_%s_%s" % [slot, ability_id]
	ab["name"] = "附魔·" + str(src.get("name", ""))
	var power: float = float(src.get("power", 0.0))
	var stats := {"atk": 0.0, "def": 0.0, "hp": 0.0, "spirit": 0.0}
	if power > 0.0:
		stats["atk"] = round(power * 4.0)
	else:
		stats["spirit"] = 6.0
	GameState.enchants[slot] = {
		"name": str(src.get("name", "")), "ability": ab, "stats": stats,
		"day": WorldClock.day_index(), "days": int(cost["days"]),
	}
	GameState.recompute_derived()
	EventBus.notify("附魔完成：%s ←「%s」（维持 %d 天）" % [
		str(GameData.item(str(GameState.equipment[slot])).get("name", slot)),
		str(src.get("name", "")), int(cost["days"])], "ability")
	return {"ok": true, "message": "附魔完成，维持 %d 天。" % int(cost["days"])}


static func clear_enchant(slot: String) -> void:
	if GameState.enchants.has(slot):
		GameState.enchants.erase(slot)
		GameState.recompute_derived()


static func tick() -> void:
	"""每日检查：附魔到期、非凡武器到期、符咒灵性衰退。"""
	var today := WorldClock.day_index()
	for slot in GameState.enchants.keys().duplicate():
		var e: Dictionary = GameState.enchants[slot]
		if today - int(e.get("day", 0)) >= int(e.get("days", 0)):
			GameState.enchants.erase(slot)
			EventBus.notify("「%s」上的附魔已经消散。" % str(e.get("name", "")), "warn")
	for iid in GameState.wonder_day.keys().duplicate():
		if not is_wonder(iid):
			continue
		var left := days_left(str(iid))
		if left == 0:
			EventBus.notify("「%s」固化的非凡能力已经消退。" % str(GameData.item(str(iid)).get("name", iid)), "warn")
	for iid in GameState.talisman_made.keys().duplicate():
		if talisman_days_left(str(iid)) <= 0:
			EventBus.notify("「%s」的灵性已经衰退，需要重新制作。" % str(GameData.item(str(iid)).get("name", iid)), "warn")
	if not GameState.enchants.is_empty():
		GameState.recompute_derived()


# ------------------------------------------------------------------ 灵性符咒

static func talisman_recipes() -> Array:
	return GameData.items_with_tag("talisman")


static func talisman_of(item_id: String) -> Dictionary:
	return GameData.item(item_id).get("talisman", {})


static func talisman_days_left(item_id: String) -> int:
	var t: Dictionary = talisman_of(item_id)
	if t.is_empty():
		return 0
	if not GameState.talisman_made.has(item_id):
		return 0
	return int(t.get("life_days", 14)) - (WorldClock.day_index() - int(GameState.talisman_made[item_id]))


static func can_craft(item_id: String, world) -> Dictionary:
	var t: Dictionary = talisman_of(item_id)
	if t.is_empty():
		return {"ok": false, "reason": "这不是符咒配方。"}
	var need: int = int(t.get("seq_need", 0) or 0)
	if need > 0:
		if not GameState.is_beyonder() or GameState.sequence > need:
			return {"ok": false, "reason": "需要序列 %d 及以上才能铭刻（半神级符咒）" % need}
	if GameState.dust < int(t.get("dust", 20)):
		return {"ok": false, "reason": "灵性粉尘不足（需要 %d）" % int(t.get("dust", 20))}
	if GameState.spirit < float(t.get("spirit", 15)):
		return {"ok": false, "reason": "灵性不足（需要 %d）" % int(t.get("spirit", 15))}
	if world and not _safe(world):
		return {"ok": false, "reason": "铭刻符咒需要仪式辅助：周围有敌意目标时无法进行"}
	return {"ok": true}


static func _safe(world) -> bool:
	if world == null or world.player == null:
		return true
	for a in world.actors:
		if a.is_dead or a.is_player:
			continue
		if a.team != world.player.team and a.position.distance_to(world.player.position) < 320.0:
			return false
	return true


static func craft(item_id: String, world) -> Dictionary:
	var chk: Dictionary = can_craft(item_id, world)
	if not bool(chk.get("ok", false)):
		return {"ok": false, "message": str(chk.get("reason", ""))}
	var t: Dictionary = talisman_of(item_id)
	GameState.dust -= int(t.get("dust", 20))
	GameState.use_spirit(float(t.get("spirit", 15)))
	GameState.add_item(item_id, 1)
	GameState.talisman_made[item_id] = WorldClock.day_index()
	GameState.stats_counters["rituals"] = int(GameState.stats_counters.get("rituals", 0)) + 1
	var msg := "铭刻完成：「%s」（灵性可维持 %d 天，开启咒文：%s）" % [
		str(GameData.item(item_id).get("name", item_id)), int(t.get("life_days", 14)),
		str(t.get("incantation", ""))]
	EventBus.notify(msg, "ability")
	return {"ok": true, "message": msg}


static func can_use(item_id: String, world) -> Dictionary:
	var t: Dictionary = talisman_of(item_id)
	if t.is_empty():
		return {"ok": false, "reason": "这不是符咒。"}
	if GameState.inventory.count_of(item_id) <= 0:
		return {"ok": false, "reason": "你没有这枚符咒。"}
	if talisman_days_left(item_id) <= 0:
		return {"ok": false, "reason": "符咒的灵性已经衰退，必须重新制作。"}
	if world and not _safe(world):
		return {"ok": false, "reason": "念咒需要一瞬的专注：周围有敌意目标时无法进行"}
	return {"ok": true}


static func use(item_id: String, world) -> Dictionary:
	var chk: Dictionary = can_use(item_id, world)
	if not bool(chk.get("ok", false)):
		return {"ok": false, "message": str(chk.get("reason", ""))}
	var t: Dictionary = talisman_of(item_id)
	var ab: Dictionary = t.get("ability", {})
	if ab.is_empty():
		return {"ok": false, "message": "这枚符咒没有可用的能力。"}
	var p = world.player if world else null
	if p == null:
		return {"ok": false, "message": "不在世界中。"}
	# 念完咒文，灌注灵性，三秒内丢向目标
	var target: Vector2 = p.aim_of_mouse()
	var best = null
	var best_d := 1e9
	for a in world.actors:
		if a.is_dead or a.team == p.team:
			continue
		var d: float = a.position.distance_to(p.position)
		if d < best_d and d <= 420.0:
			best = a
			best_d = d
	if best != null:
		target = best.position
	GameState.remove_item(item_id, 1)
	EventBus.notify("念出咒文「%s」，把「%s」丢了出去。" % [
		str(t.get("incantation", "")), str(GameData.item(item_id).get("name", item_id))], "ability")
	var res: Dictionary = AbilityEngine.execute(p, ab, target, world)
	return {"ok": bool(res.get("ok", false)), "message": "符咒生效。", "result": res}
