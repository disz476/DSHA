class_name LifeSim
extends RefCounted
## 生活系统：钓鱼、烹饪、种植、住宅与家具、阅读、收藏。
## 全部返回结构化结果，UI 负责展示；产出通过 GameState 持久化。

static func near_water(world) -> bool:
	if world == null:
		return false
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			var t: Vector2i = world.chunks.world_to_tile(world.player.position + Vector2(dx, dy) * 32)
			if world.chunks.tile_at(t.x, t.y) == TerrainGen.T_WATER:
				return true
	return false


static func fish(world) -> Dictionary:
	if not near_water(world):
		return {"ok": false, "message": "这里没有水。得找条河或者码头。"}
	var chance := 0.55 + float(GameState.attrs.get("agi", 5)) * 0.02
	if randf() > chance:
		Progression.register_acting("fish", 0.5)
		return {"ok": false, "message": "浮标动了一下，又不动了。"}
	var fishes: Array = []
	for id in GameData.items.keys():
		var it: Dictionary = GameData.items[id]
		if "fish" in str(it.get("name", "")) or "鱼" in str(it.get("name", "")):
			fishes.append(id)
	var item_id := ""
	if fishes.is_empty():
		# 没有鱼物品时，退回常见材料
		for id in GameData.items.keys():
			if str(GameData.items[id].get("category", "")) == "material":
				fishes.append(id)
		fishes.sort()
	if fishes.is_empty():
		return {"ok": false, "message": "水里什么都没有。"}
	item_id = str(fishes[absi(int(GameState.playtime) * 7 + randi()) % fishes.size()])
	GameState.add_item(item_id, 1)
	Progression.register_acting("fish", 1.0)
	EventBus.notify("钓到了 %s。" % str(GameData.item(item_id).get("name", "东西")), "loot")
	return {"ok": true, "item": item_id}


static func cook(recipe_id: String) -> Dictionary:
	var r: Dictionary = GameData.recipes.get(recipe_id, {})
	if r.is_empty() or str(r.get("type", "")) != "cook":
		return {"ok": false, "message": "这不是能下锅的东西。"}
	for ing in r.get("ingredients", []):
		if not GameState.has_item(str(ing.get("id", "")), int(ing.get("count", 1))):
			return {"ok": false, "message": "食材不够。"}
	for ing in r.get("ingredients", []):
		GameState.remove_item(str(ing.get("id", "")), int(ing.get("count", 1)))
	GameState.add_item(str(r.get("output", "")), int(r.get("output_count", 1)))
	Progression.register_acting("cook", 1.0)
	EventBus.notify("做好了 %s。" % str(GameData.item(str(r.get("output", ""))).get("name", "食物")), "good")
	return {"ok": true, "output": str(r.get("output", ""))}


static func cookable_recipes() -> Array:
	var out: Array = []
	for rid in GameData.recipes.keys():
		var r: Dictionary = GameData.recipes[rid]
		if str(r.get("type", "")) in ["cook", "craft"]:
			out.append(r)
	return out


static func plant(herb_id: String) -> Dictionary:
	var farm: Array = GameState.flags.get("farm", [])
	farm.append({"seed": herb_id, "planted_day": int(WorldClock.total_minutes / 1440)})
	GameState.flags["farm"] = farm
	Progression.register_acting("farm", 1.0)
	return {"ok": true, "message": "你把它种下了。等一天再来。"}


static func harvest() -> Dictionary:
	var farm: Array = GameState.flags.get("farm", [])
	if farm.is_empty():
		return {"ok": false, "message": "没有种东西。"}
	var today := int(WorldClock.total_minutes / 1440)
	var out: Array = []
	var keep: Array = []
	for p in farm:
		if today - int(p.get("planted_day", today)) >= 1:
			var count := randi_range(1, 3)
			GameState.add_item(str(p.get("seed", "")), count)
			out.append("%s ×%d" % [str(GameData.item(str(p.get("seed", ""))).get("name", "作物")), count])
		else:
			keep.append(p)
	GameState.flags["farm"] = keep
	if out.is_empty():
		return {"ok": false, "message": "还没长好。"}
	Progression.register_acting("gather", 1.0)
	EventBus.notify("收获：" + ", ".join(out), "loot")
	return {"ok": true, "harvest": out}


static func place_furniture(item_id: String) -> Dictionary:
	var it: Dictionary = GameData.item(item_id)
	if it.is_empty() or str(it.get("category", "")) != "furniture":
		return {"ok": false, "message": "这不是家具。"}
	if not GameState.has_item(item_id, 1):
		return {"ok": false, "message": "你没有这件家具。"}
	GameState.remove_item(item_id, 1)
	var home: Array = GameState.flags.get("home", [])
	home.append(item_id)
	GameState.flags["home"] = home
	EventBus.notify("你把 %s 摆好了。" % str(it.get("name", "家具")), "good")
	return {"ok": true}


static func home_bonus() -> float:
	var home: Array = GameState.flags.get("home", [])
	return minf(0.5, float(home.size()) * 0.08)


static func rest_at_home() -> Dictionary:
	var bonus := home_bonus()
	var hq: bool = not (GameState.flags.get("home", []) as Array).is_empty()
	WorldClock.fast_forward(480)
	GameState.hp = GameState.hp_max
	GameState.spirit = GameState.spirit_max
	GameState.change_sanity(20.0 + bonus * 40.0)
	GameState.reduce_madness(10.0 + bonus * 20.0)
	EventBus.notify("你在自己的房间里睡了一觉。%s" % ("家具让这里像个家。" if hq else "床板很硬。"), "heal")
	return {"ok": true, "sanity": GameState.sanity}


static func read_book(item_id: String) -> Dictionary:
	var it: Dictionary = GameData.item(item_id)
	if it.is_empty():
		return {"ok": false, "message": "没有这本书。"}
	var lore_id := str(it.get("lore_id", it.get("tags", ["", ""])[0] if it.has("tags") else ""))
	if lore_id != "" and GameData.lore_entry(lore_id).is_empty():
		lore_id = ""
	var gained := ""
	if lore_id != "" and lore_id not in GameState.known_lore:
		GameState.learn_lore(lore_id)
		gained = str(GameData.lore_entry(lore_id).get("title", lore_id))
	WorldClock.fast_forward(60)
	GameState.change_sanity(4.0)
	Progression.register_acting("read", 1.0)
	return {"ok": true, "lore": gained, "message": ("你读完了《%s》。" % gained) if gained != "" else "你翻了翻，没什么新东西。"}


static func collection_status() -> Dictionary:
	var owned := {}
	for slot in GameState.inventory.list():
		owned[str(slot.get("id", ""))] = int(slot.get("count", 0))
	return {
		"items_known": owned.size(),
		"items_total": GameData.items.size(),
		"lore_known": GameState.known_lore.size(),
		"lore_total": GameData.lore.size(),
		"pathways_seen": GameState.stats_counters.get("pathways_seen", 0),
	}
