extends "res://scripts/actors/actor.gd"
class_name NPCActor
## 有身份、日程、记忆与关系的 NPC。日程按小时切换目标地点，会走过去。

var npc_id: String = ""
var faction_id: String = ""
var role: String = ""
var personality: String = ""
var goal: String = ""
var knowledge: Array = []
var schedule: Array = []
var home_pos: Vector2 = Vector2.ZERO
var target_pos: Vector2 = Vector2.ZERO
var memory: Array = []
var shop_stock: Array = []
var seq_title: String = ""
var custom_lines: Array = []


func setup_from_data(d: Dictionary) -> void:
	npc_id = str(d.get("id", ""))
	display_name = str(d.get("name", npc_id))
	faction_id = str(d.get("faction", ""))
	role = str(d.get("role", ""))
	personality = str(d.get("personality", ""))
	goal = str(d.get("goal", ""))
	knowledge = d.get("knowledge", [])
	schedule = d.get("schedule", [])
	seq_title = str(d.get("seq", "凡人"))
	custom_lines = d.get("lines", [])
	team = Team.NEUTRAL
	creature_type = "human"
	visual_shape = "human"
	var base_col := Color(0.35, 0.4, 0.45)
	var fac: Dictionary = GameData.faction(faction_id)
	if not fac.is_empty():
		base_col = Color.html(str(fac.get("color", "#5a6a7a")))
	visual_color = base_col.lerp(Color(0.5, 0.45, 0.35), 0.35)
	configure(display_name, Team.NEUTRAL, 120.0, 12.0, 3.0, 60.0)
	sprite_key = Art.actor_key_for_npc(npc_id, role, display_name)
	sprite_height = 52.0
	refresh_sprite()
	_build_shop()


func _build_shop() -> void:
	shop_stock.clear()
	var pool: Array = []
	for id in GameData.items.keys():
		var it: Dictionary = GameData.items[id]
		var cat := str(it.get("category", ""))
		if cat in ["consumable", "material", "mystic_material"] and int(it.get("rarity", 1)) <= 2:
			pool.append(id)
	pool.sort()
	if pool.is_empty():
		return
	for aid in ["ammo_normal", "ammo_silver", "ammo_holy", "ammo_hunter"]:
		if GameData.items.has(aid):
			shop_stock.append(aid)
	var h: int = absi(npc_id.hash())
	for i in range(8):
		if pool.is_empty():
			break
		var idx: int = (h + i * 37) % pool.size()
		var picked := str(pool[idx])
		if picked not in shop_stock:
			shop_stock.append(picked)


func schedule_place(hour: int) -> String:
	for s in schedule:
		if hour >= int(s.get("start", 0)) and hour < int(s.get("end", 24)):
			return str(s.get("place", ""))
	if not schedule.is_empty():
		return str(schedule[0].get("place", ""))
	return ""


func ai_update(delta: float, hour: int, poi_positions: Dictionary) -> void:
	if is_dead:
		return
	var place := schedule_place(hour)
	var want := home_pos
	if poi_positions.has(place):
		want = poi_positions[place]
	target_pos = want
	if position.distance_to(target_pos) > 14.0:
		move_by((target_pos - position).normalized() * 46.0 * delta)
		facing = (target_pos - position).normalized()


func remember(text: String) -> void:
	memory.append({"text": text, "day": GameState.playtime})
	if memory.size() > 12:
		memory.pop_front()


func relation() -> float:
	return GameState.relationship(npc_id)


func greeting() -> String:
	var r := relation()
	if r >= 40.0:
		return "又是你。坐吧，我给你留了位置。"
	if r >= 10.0:
		return "你来了。最近城里不太平，小心点。"
	if r <= -20.0:
		return "……你还有脸来？"
	return "有事吗？我时间不多。"


func dialogue_lines() -> Array:
	var lines: Array = [greeting()]
	for ln in custom_lines:
		lines.append(str(ln))
	if randf() < 0.5:
		lines.append("「%s」——我干这行，靠的就是这个。" % role)
	else:
		var region := GameData.region(str(GameState.zone_region))
		lines.append("最近%s不太平。你自己也看见了。" % str(region.get("name", "城里")))
	if not knowledge.is_empty() and relation() >= 0.0:
		var lore_id := str(knowledge[randi() % knowledge.size()])
		var lore: Dictionary = GameData.lore_entry(lore_id)
		if not lore.is_empty():
			lines.append("说到这个……%s" % str(lore.get("summary", lore.get("title", ""))))
	return lines


func quest_offer() -> String:
	# 优先本职委托：任务 giver 指向这名 NPC 时，只有他能给出。
	for qid in GameData.quests.keys():
		var q: Dictionary = GameData.quests[qid]
		if str(q.get("type", "")) != "side" or str(q.get("giver", "")) != npc_id:
			continue
		if str(GameState.quest_state.get(qid, {}).get("status", "none")) == "none":
			return qid
	for qid in GameData.quests.keys():
		var q: Dictionary = GameData.quests[qid]
		if str(q.get("type", "")) != "side" or str(q.get("giver", "")) != "":
			continue
		if str(q.get("region", "")) != GameState.zone_region:
			continue
		var st := str(GameState.quest_state.get(qid, {}).get("status", "none"))
		if st == "none":
			return qid
	return ""


func on_stolen(caster) -> bool:
	var r := relation()
	if r >= 30.0:
		if world:
			world.notify("%s 看了你一眼，什么也没说。" % display_name, "warn")
		return false
	var loss := mini(GameState.money, randi_range(1, 5))
	if loss <= 0:
		return false
	GameState.money -= loss
	caster.money += loss
	GameState.add_relationship(npc_id, -25.0)
	if world:
		world.notify("%s 似乎察觉到了什么。" % display_name, "warn")
	return true
