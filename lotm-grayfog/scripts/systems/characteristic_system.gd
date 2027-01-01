extends Node
## 非凡特性三定律的可玩化：
## 不灭：被杀死的非凡生物不会凭空消失，它的特性会进入你的库存。
## 守恒：每条途径每个序列的可用特性有上限；打空之后，这一档敌人真的会变少。
## 聚合：携带的高序列特性越多，同途径的非凡者越容易找上门。

const MAX_BY_SEQ := {1: 1, 2: 3, 3: 6, 4: 10, 5: 15, 6: 21, 7: 28, 8: 36, 9: 45}


func _harvested() -> Dictionary:
	if not GameState.flags.has("char_harvested"):
		GameState.flags["char_harvested"] = {}
	return GameState.flags["char_harvested"]


func _held() -> Dictionary:
	if not GameState.flags.has("characteristics"):
		GameState.flags["characteristics"] = {}
	return GameState.flags["characteristics"]


func _key(pid: String, tier: int) -> String:
	return "%s:%d" % [pid, tier]


func pathway_for_template(tid: String) -> String:
	var t: Dictionary = GameData.enemy(tid)
	if t.is_empty():
		return ""
	if str(t.get("pathway", "")) != "":
		return str(t.get("pathway"))
	var ids: Array = GameData.pathway_ids()
	ids.sort()
	if ids.is_empty():
		return ""
	var pid := str(ids[absi(hash(tid)) % ids.size()])
	t["pathway"] = pid
	GameData.enemies[tid] = t
	return pid


func tier_for_template(tid: String) -> int:
	var t: Dictionary = GameData.enemy(tid)
	return int(t.get("tier", 9))


func max_pool(_pid: String, tier: int) -> int:
	return int(MAX_BY_SEQ.get(clampi(tier, 1, 9), 1))


func available(pid: String, tier: int) -> int:
	if pid == "":
		return 0
	var h: Dictionary = _harvested()
	var used := int(h.get(_key(pid, tier), 0))
	return maxi(0, max_pool(pid, tier) - used)


func held(pid: String, tier: int) -> int:
	return int(_held().get(_key(pid, tier), 0))


func total_held() -> int:
	var n := 0
	for v in _held().values():
		n += int(v)
	return n


func pressure() -> int:
	var p := 0
	for k in _held().keys():
		var parts := str(k).split(":")
		if parts.size() != 2:
			continue
		var tier := int(parts[1])
		p += int(_held()[k]) * maxi(1, 10 - tier)
	return p


func highest_pathway() -> String:
	var best := ""
	var best_p := 0
	for k in _held().keys():
		var parts := str(k).split(":")
		if parts.size() != 2:
			continue
		var p := int(_held()[k]) * maxi(1, 10 - int(parts[1]))
		if p > best_p:
			best_p = p
			best = str(parts[0])
	return best


func aggregate_spawn(region: String) -> String:
	if pressure() < 12:
		return ""
	var pid := highest_pathway()
	if pid == "":
		return ""
	var best := ""
	var best_tier := 99
	for tid in GameData.enemies.keys():
		var t: Dictionary = GameData.enemies[tid]
		if bool(t.get("boss", false)):
			continue
		if pathway_for_template(str(tid)) != pid:
			continue
		var regs: Array = t.get("regions", [])
		if not regs.is_empty() and region not in regs:
			continue
		var tier := int(t.get("tier", 9))
		if available(pid, tier) <= 0:
			continue
		if tier < best_tier:
			best_tier = tier
			best = str(tid)
	return best


func can_spawn(tid: String) -> bool:
	var t: Dictionary = GameData.enemy(tid)
	if t.is_empty():
		return false
	if bool(t.get("boss", false)):
		return true
	var pid := pathway_for_template(tid)
	var tier := int(t.get("tier", 9))
	return available(pid, tier) > 0


func substitute(tid: String, region: String) -> String:
	## 当某一档的特性被猎空，世界会用更低序列的非凡者补位。
	var base: Dictionary = GameData.enemy(tid)
	if base.is_empty():
		return tid
	var base_tier := int(base.get("tier", 9))
	var candidates: Array = []
	for other in GameData.enemies.keys():
		var t: Dictionary = GameData.enemies[other]
		if bool(t.get("boss", false)) or str(other) == tid:
			continue
		var regs: Array = t.get("regions", [])
		if not regs.is_empty() and region not in regs:
			continue
		var tier := int(t.get("tier", 9))
		if tier < base_tier:
			continue
		if available(pathway_for_template(str(other)), tier) <= 0:
			continue
		candidates.append({"id": str(other), "tier": tier})
	candidates.sort_custom(func(a, b): return int(a["tier"]) < int(b["tier"]))
	return str(candidates[0]["id"]) if not candidates.is_empty() else ""


func record_kill(e) -> Dictionary:
	if e == null or not is_instance_valid(e):
		return {"ok": false}
	var tid := str(e.template_id)
	var t: Dictionary = GameData.enemy(tid)
	if t.is_empty():
		return {"ok": false}
	var tier := int(t.get("tier", 9))
	var pid := pathway_for_template(tid)
	if tier < 1 or tier > 9 or pid == "":
		return {"ok": false}
	var amount := 2 if bool(e.is_boss) else 1
	if available(pid, tier) <= 0:
		return {"ok": false, "reason": "这一档的特性已经被猎空"}
	var key := _key(pid, tier)
	var h: Dictionary = _harvested()
	h[key] = int(h.get(key, 0)) + amount
	GameState.flags["char_harvested"] = h
	var held_d: Dictionary = _held()
	held_d[key] = int(held_d.get(key, 0)) + amount
	GameState.flags["characteristics"] = held_d
	e.set_meta("char_taken", true)
	if bool(e.is_boss) or randf() < 0.28:
		EventBus.notify("非凡特性：%s · 序列 %d（获得 %d）" % [
			str(GameData.pathway(pid).get("name", pid)), tier, amount], "mystic")
	if pressure() >= 12 and not bool(GameState.flags.get("aggregation_warned", false)):
		GameState.flags["aggregation_warned"] = true
		EventBus.notify("非凡特性聚合：你身上的高序列特性开始互相呼唤。有什么东西会循着味道找过来。", "warn")
	return {"ok": true, "pathway": pid, "tier": tier, "amount": amount}


func release(pid: String, tier: int, count: int = 1) -> Dictionary:
	var key := _key(pid, tier)
	var held_d: Dictionary = _held()
	var have := int(held_d.get(key, 0))
	if have < count:
		return {"ok": false, "message": "你身上没有足够的这份特性。"}
	held_d[key] = have - count
	var h: Dictionary = _harvested()
	h[key] = maxi(0, int(h.get(key, 0)) - count)
	GameState.flags["characteristics"] = held_d
	GameState.flags["char_harvested"] = h
	GameState.church_contribution += 8 * count
	return {"ok": true, "message": "你把特性交给教堂封存。世界重新拿回了它。"}


func absorb(pid: String, tier: int, count: int = 1) -> Dictionary:
	var key := _key(pid, tier)
	var held_d: Dictionary = _held()
	var have := int(held_d.get(key, 0))
	if have < count:
		return {"ok": false, "message": "没有可吸收的特性。"}
	held_d[key] = have - count
	GameState.flags["characteristics"] = held_d
	GameState.gain_xp(maxi(12, (10 - tier) * 18) * count)
	GameState.add_madness(3.0 * count)
	GameState.digestion = minf(100.0, GameState.digestion + 1.5 * count)
	return {"ok": true, "message": "你吞下了那份特性。它在胃里翻动，像一条还没死透的虫。"}


func summary_line() -> String:
	return "持有 %d 份 ｜ 聚合压力 %d" % [total_held(), pressure()]
