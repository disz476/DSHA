extends Node
## 邪神组织：信众、影响力与仪式进度是真实运转的世界状态。
## 玩家可以收集线索、突袭祭坛、击杀大主教，从而压下仪式；放任不管，仪式会完成并引发地区失控。

const CLUE_ID := "mat_cult_clue"
const RITUAL_MAP := "cult_ritual"
const CLUE_COST := 3
const RITUAL_MAX := 100.0

var _initialized := false


func _ready() -> void:
	EventBus.day_passed.connect(_on_day_passed)


func all() -> Array:
	var out: Array = []
	for id in GameData.cults.keys():
		out.append(GameData.cults[id])
	out.sort_custom(func(a, b): return int(a.get("rank", 3)) < int(b.get("rank", 3)))
	return out


func get_cult(id: String) -> Dictionary:
	return GameData.cults.get(id, {})


func _state_dict() -> Dictionary:
	if not GameState.flags.has("cults") or typeof(GameState.flags["cults"]) != TYPE_DICTIONARY:
		GameState.flags["cults"] = {}
	return GameState.flags["cults"]


func ensure_state() -> void:
	if _initialized:
		return
	var states := _state_dict()
	var day := WorldClock.day_index()
	for c in all():
		var id := str(c.get("id", ""))
		if not states.has(id):
			states[id] = {
				"influence": 10 + int(c.get("rank", 3)) * 4,
				"ritual": 12 + int(c.get("rank", 3)) * 3,
				"raids": 0,
				"completed": 0,
				"last_day": day,
				"leader_alive": true,
			}
	_initialized = true


func state(id: String) -> Dictionary:
	ensure_state()
	var states := _state_dict()
	if not states.has(id):
		states[id] = {"influence": 12, "ritual": 10, "raids": 0, "completed": 0, "last_day": WorldClock.day_index(), "leader_alive": true}
	return states[id]


func clue_count() -> int:
	return GameState.count_item(CLUE_ID)


func can_raid(id: String) -> bool:
	return clue_count() >= CLUE_COST and str(GameState.flags.get("active_cult_raid", "")).is_empty()


func ritual_stage(id: String) -> String:
	var st := state(id)
	var r := float(st.get("ritual", 0.0))
	if r >= 100.0:
		return "仪式即将完成"
	if r >= 75.0:
		return "血祭高潮"
	if r >= 50.0:
		return "祭坛共鸣"
	if r >= 25.0:
		return "信徒聚集"
	return "暗中传教"


func threat_text(id: String) -> String:
	var st := state(id)
	var c := get_cult(id)
	var r := float(st.get("ritual", 0.0))
	var eff := "每完成一次仪式，%s 在地区的影响力 +12，并制造一次失控事件。" % str(c.get("deity", "邪神"))
	if r >= 75.0:
		eff += " 当前已接近完成，必须尽快突袭。"
	return eff


func add_clue(n: int = 1) -> void:
	GameState.add_item(CLUE_ID, n)


func _on_day_passed(day: int) -> void:
	if not _initialized:
		ensure_state()
		for c in all():
			state(str(c.get("id", "")))["last_day"] = day
		return
	for c in all():
		var id := str(c.get("id", ""))
		var st := state(id)
		var last := int(st.get("last_day", day))
		if last >= day:
			continue
		var steps := mini(day - last, 3)
		for i in range(steps):
			_advance_one(id, st)


func _advance_one(id: String, st: Dictionary) -> void:
	var c := get_cult(id)
	var rank := int(c.get("rank", 3))
	st["ritual"] = minf(RITUAL_MAX + 20.0, float(st.get("ritual", 0.0)) + 1.5 + float(rank) * 0.7)
	st["influence"] = minf(100.0, float(st.get("influence", 10.0)) + 0.8)
	if float(st["ritual"]) >= RITUAL_MAX:
		st["ritual"] = 32.0
		st["completed"] = int(st.get("completed", 0)) + 1
		st["influence"] = minf(100.0, float(st["influence"]) + 12.0)
		_incite(id, c)


func _incite(id: String, c: Dictionary) -> void:
	var region := _pick_region(c)
	GameState.flags["cult_incursion"] = {
		"cult": id,
		"cult_name": str(c.get("name", "邪教")),
		"region": region,
		"power": 1.0 + float(state(id).get("completed", 1)) * 0.35,
	}
	EventBus.notify("%s 的「%s」完成了。%s 一带出现失控者聚集。" % [
		str(c.get("name", "邪教")), str(c.get("ritual", "仪式")), _region_name(region)
	], "bad")
	EventBus.world_event.emit({
		"id": "cult_ritual_complete",
		"title": "%s 仪式完成" % str(c.get("name", "邪教")),
		"text": "%s 的「%s」在%s完成，地区陷入混乱。" % [str(c.get("name", "邪教")), str(c.get("ritual", "仪式")), _region_name(region)],
		"region": region,
	})


func _pick_region(c: Dictionary) -> String:
	var preferred := str(c.get("region", ""))
	if preferred != "" and GameData.regions.has(preferred):
		return preferred
	var keys := GameData.regions.keys()
	keys.sort()
	if keys.is_empty():
		return "loen"
	return str(keys[absi(str(c.get("id", "")).hash()) % keys.size()])


func _region_name(id: String) -> String:
	return str(GameData.regions.get(id, {}).get("name", id))


## 由 HUD 调用：消耗线索，突袭祭坛。
func raid(id: String, world: Node) -> bool:
	ensure_state()
	if not str(GameState.flags.get("active_cult_raid", "")).is_empty():
		EventBus.notify("你已经在一处祭坛里了。", "warn")
		return false
	if clue_count() < CLUE_COST:
		EventBus.notify("线索不足：需要 %d 份「邪教仪式线索」，当前 %d。" % [CLUE_COST, clue_count()], "warn")
		return false
	var c := get_cult(id)
	if c.is_empty():
		return false
	GameState.remove_item(CLUE_ID, CLUE_COST)
	GameState.flags["active_cult_raid"] = id
	GameState.flags["cult_return_map"] = str(world.map_id) if world != null else "tingen"
	GameState.flags["cult_raid_start_day"] = WorldClock.day_index()
	EventBus.notify("你循着线索找到%s的祭坛入口。祭坛里有人在唱诵。" % str(c.get("name", "邪教")), "mystic")
	if world != null and world.has_method("enter_fixed"):
		world.enter_fixed(RITUAL_MAP)
	return true


func active_cult_id() -> String:
	return str(GameState.flags.get("active_cult_raid", ""))


func return_map() -> String:
	return str(GameState.flags.get("cult_return_map", "tingen"))


## 进入祭坛后强化主持者：按教派替换名字、配色与技能元素。
func empower_boss(enemy: Node, cult_id: String) -> void:
	var c := get_cult(cult_id)
	if c.is_empty() or enemy == null:
		return
	var st := state(cult_id)
	var mult := 1.15 + float(st.get("completed", 0)) * 0.12
	enemy.display_name = "%s · %s" % [str(c.get("name", "邪教")), str(enemy.display_name)]
	enemy.hp_max = float(enemy.hp_max) * mult
	enemy.hp = enemy.hp_max
	enemy.base_atk = float(enemy.base_atk) * (1.0 + float(st.get("influence", 0.0)) / 260.0)
	var col: Array = c.get("color", [0.6, 0.2, 0.2])
	enemy.modulate = Color(float(col[0]), float(col[1]), float(col[2]))
	enemy.set_meta("cult_id", cult_id)
	var sig := _signature(cult_id)
	if not sig.is_empty():
		var ab: Dictionary = AbilityEngine.flatten(sig)
		ab["id"] = "cult_%s_sig" % cult_id
		ab["cooldown"] = float(ab.get("cooldown", 9.0))
		ab["cost"] = 0.0
		enemy.abilities.append(ab)
		enemy.cooldowns[str(ab["id"])] = 0.0


func _signature(cult_id: String) -> Dictionary:
	match cult_id:
		"aurora_order":
			return {"name": "血肉圣餐·极光", "kind": "drain", "type": "active", "params": {"power": 2.1, "radius": 3.2, "range": 5.0}, "element": "blood", "cooldown": 10.0}
		"witch_coven":
			return {"name": "灾厄之吻", "kind": "curse", "type": "active", "params": {"power": 1.5, "duration": 7, "radius": 4.0}, "element": "curse", "cooldown": 12.0}
		"rose_school":
			return {"name": "欲望枷锁", "kind": "control", "type": "active", "params": {"effect": "root", "duration": 2.5, "radius": 3.5}, "element": "shadow", "cooldown": 13.0}
		"demon_family":
			return {"name": "深渊契约", "kind": "summon", "type": "active", "params": {"template": "hellhound", "count": 1, "duration": 18}, "element": "fire", "cooldown": 18.0}
		"desire_cult":
			return {"name": "万欲绽放", "kind": "mind", "type": "active", "params": {"effect": "charm", "duration": 3.0, "radius": 4.0}, "element": "corruption", "cooldown": 15.0}
		"decay_church":
			return {"name": "腐朽圣餐", "kind": "dot", "type": "active", "params": {"power": 0.9, "duration": 8, "radius": 4.0}, "element": "death", "cooldown": 11.0}
	return {}


## BOSS 死亡：仪式被砸断，影响力下降，发放真实奖励。
func complete_raid(world: Node) -> void:
	var id := active_cult_id()
	if id.is_empty():
		return
	var c := get_cult(id)
	var st := state(id)
	st["ritual"] = maxf(0.0, float(st.get("ritual", 0.0)) - 55.0)
	st["influence"] = maxf(0.0, float(st.get("influence", 10.0)) - 24.0)
	st["raids"] = int(st.get("raids", 0)) + 1
	GameState.stats_counters["cult_raids"] = int(GameState.stats_counters.get("cult_raids", 0)) + 1
	st["leader_alive"] = false
	var money := 260 + GameState.sequence * 40
	GameState.money += money
	GameState.add_item(str(c.get("reward", "mat_divinity_shard")), 1)
	if int(c.get("rank", 3)) >= 5:
		GameState.add_item("mat_source_key", 1)
	GameState.change_sanity(-6.0)
	GameState.flags.erase("active_cult_raid")
	EventBus.notify("祭坛被砸毁。%s 的仪式进度倒退，影响力下降。获得 %d 镑与一枚神性碎片。" % [str(c.get("name", "邪教")), money], "good")
	Progression.register_acting("ritual", 4.0)
	EventBus.world_event.emit({
		"id": "cult_raid_success",
		"title": "祭坛突袭成功",
		"text": "你摧毁了%s的一处祭坛。" % str(c.get("name", "邪教")),
		"region": str(GameState.zone_region),
	})
	if world != null and world.has_method("enter_fixed"):
		world.enter_fixed(return_map())


func fail_raid() -> void:
	GameState.flags.erase("active_cult_raid")


## 野外遭遇：仪式完成后，进入受影响地区会撞上搜寻祭品的信徒。
func incursion_for(region: String) -> Dictionary:
	var inc = GameState.flags.get("cult_incursion", {})
	if typeof(inc) != TYPE_DICTIONARY:
		return {}
	if str(inc.get("region", "")) != region:
		return {}
	return inc


func clear_incursion() -> void:
	GameState.flags.erase("cult_incursion")
