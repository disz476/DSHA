extends Node
## 神明与祈祷：七位正神的恩赐、注视与疯狂。
## 设计原则：祈祷是低成本的日常行为，但“看见神”不是。神性注视会直接把玩家推到死亡边缘，
## 死亡是否删档交给 World 的复活计数处理，避免这里绕过难度规则。

const PRAY_COST := 10.0
const PRAY_SANITY := 6.0
const PRAY_MINUTES := 15


func all() -> Array:
	var out: Array = []
	for id in GameData.deities.keys():
		out.append(GameData.deities[id])
	out.sort_custom(func(a, b): return str(a.get("id", "")) < str(b.get("id", "")))
	return out


func god(god_id: String) -> Dictionary:
	return GameData.deity(god_id)


func god_by_name(deity_name: String) -> Dictionary:
	return GameData.deity_by_name(deity_name)


func favor(god_id: String) -> int:
	var f: Dictionary = GameState.flags.get("deity_favor", {})
	return int(f.get(god_id, 0))


func vision_count() -> int:
	return int(GameState.flags.get("deity_visions", 0))


func vision_chance(god_id: String) -> float:
	var base := 0.055
	var f := favor(god_id)
	var chance := base + minf(0.055, float(f) * 0.012) + clampf(GameState.madness / 600.0, 0.0, 0.06)
	if GameState.sanity < 40.0:
		chance += 0.04
	return clampf(chance, 0.02, 0.22)


func can_pray(god_id: String) -> Dictionary:
	if god(god_id).is_empty():
		return {"ok": false, "message": "没有这位神明的记载。"}
	if GameState.spirit < PRAY_COST:
		return {"ok": false, "message": "灵性不足，无法完成祈祷。"}
	var last: Dictionary = GameState.flags.get("deity_last_pray", {})
	var today := int(WorldClock.total_minutes / 1440.0)
	if int(last.get(god_id, -1)) == today:
		return {"ok": false, "message": "你今天已经向祂祈祷过了。重复的祷词只会显得可疑。"}
	return {"ok": true}


func pray(god_id: String) -> Dictionary:
	var check := can_pray(god_id)
	if not bool(check.get("ok", false)):
		return check
	var g := god(god_id)
	GameState.use_spirit(PRAY_COST)
	GameState.change_sanity(PRAY_SANITY)
	GameState.reduce_madness(3.0)
	WorldClock.fast_forward(PRAY_MINUTES)
	var last: Dictionary = GameState.flags.get("deity_last_pray", {})
	last[god_id] = int(WorldClock.total_minutes / 1440.0)
	GameState.flags["deity_last_pray"] = last
	var f: Dictionary = GameState.flags.get("deity_favor", {})
	f[god_id] = int(f.get(god_id, 0)) + 1
	GameState.flags["deity_favor"] = f
	GameState.blessing_id = god_id
	GameState.blessing_day = int(WorldClock.total_minutes / 1440.0)
	GameState.recompute_derived()
	QuestSystem.on_action("pray")
	EventBus.notify("你在%s的祭坛前低声祈祷。某种极轻的东西落在肩上。" % str(g.get("name", "神明")), "mystic")
	var vision := randf() < vision_chance(god_id)
	if vision:
		GameState.flags["deity_visions"] = vision_count() + 1
	return {
		"ok": true,
		"vision": vision,
		"god": g,
		"message": "祈祷被听见了。恩赐：%s" % str(g.get("boon_desc", "")),
	}


func resolve_vision(god_id: String, stare: bool, world) -> Dictionary:
	var g := god(god_id)
	if g.is_empty():
		return {"ok": false, "message": "你看不清那是什么。"}
	var name := str(g.get("name", "祂"))
	if stare:
		GameState.stats_counters["deity_gazed"] = int(GameState.stats_counters.get("deity_gazed", 0)) + 1
		GameState.change_sanity(-160.0)
		GameState.add_madness(70.0)
		GameState.flags["last_vision"] = "%s·直视" % name
		EventBus.notify("你直视了%s。你的眼睛还在，但里面已经没有属于人的东西了。" % name, "bad")
		if world and is_instance_valid(world.player):
			world.player.hp = 0.0
			world.player.die()
		return {"ok": true, "died": true, "stare": true}
	GameState.change_sanity(-48.0)
	GameState.add_madness(26.0)
	GameState.flags["last_vision"] = "%s·闭眼" % name
	EventBus.notify("你低下头，闭上眼。%s的轮廓仍留在眼皮内侧。" % name, "warn")
	if GameState.sanity <= 0.0 and world and is_instance_valid(world.player):
		world.player.hp = 0.0
		world.player.die()
		return {"ok": true, "died": true, "stare": false}
	QuestSystem.on_action("survive_vision")
	return {"ok": true, "died": false, "stare": false}


func blessing_line() -> String:
	var nm := GameState.blessing_name()
	if nm == "":
		return "无"
	return "%s（剩余 %d 天）" % [nm, maxi(0, GameState.blessing_day + 2 - int(WorldClock.total_minutes / 1440.0))]
