extends Node
## 数据注册中心（Data Registry）
## 职责：加载 data/ 下的全部静态数据并建立索引，向系统提供只读查询。
## 约束：本文件不包含任何玩法逻辑，不做数值计算，只负责“读进来 + 建索引 + 校验”。

const PATHWAY_DIR := "res://data/pathways/"

## 简单数据集合：数据集名 -> 文件列表（文件内容为 [{"id": ...}, ...]）
const DATA_SETS := {
	"items": ["res://data/items/items.json"],
	"loot": ["res://data/items/loot_tables.json"],
	"recipes": ["res://data/items/recipes.json"],
	"lore": ["res://data/lore/lore.json"],
	"regions": ["res://data/world/regions.json"],
	"factions": ["res://data/world/factions.json"],
	"npcs": ["res://data/world/npcs.json"],
	"quests": ["res://data/world/quests.json"],
	"events": ["res://data/events/world_events.json"],
	"enemies": ["res://data/world/enemies.json"],
	"churches": ["res://data/world/churches.json"],
	"deities": ["res://data/world/deities.json"],
	"cults": ["res://data/world/cults.json"],
}

var pathways: Dictionary = {}        # pathway_id -> 途径定义
var sequence_index: Dictionary = {}  # "pid|seq" -> 序列定义
var ability_index: Dictionary = {}   # ability_id -> {ability, pathway, seq}
var items: Dictionary = {}
var loot: Dictionary = {}
var recipes: Dictionary = {}
var lore: Dictionary = {}
var regions: Dictionary = {}
var factions: Dictionary = {}
var npcs: Dictionary = {}
var quests: Dictionary = {}
var fixed_maps: Dictionary = {}
var world_events: Dictionary = {}
var enemies: Dictionary = {}
var churches: Dictionary = {}
var deities: Dictionary = {}
var cults: Dictionary = {}
var load_errors: PackedStringArray = []
var loaded := false


func _ready() -> void:
	load_all()


func load_all() -> void:
	pathways.clear()
	sequence_index.clear()
	ability_index.clear()
	load_errors.clear()
	_load_pathways()
	for set_name in DATA_SETS.keys():
		var target: Dictionary = _dict_for(set_name)
		for path in DATA_SETS[set_name]:
			_merge_list_file(path, target, set_name)
	_load_fixed_maps()
	_validate()
	loaded = true
	if load_errors.size() > 0:
		for e in load_errors:
			push_warning("[GameData] " + e)
	print("[GameData] 途径=%d 序列=%d 能力=%d 物品=%d 区域=%d 势力=%d NPC=%d 任务=%d 事件=%d 文献=%d" % [
		pathways.size(), sequence_index.size(), ability_index.size(), items.size(),
		regions.size(), factions.size(), npcs.size(), quests.size(), world_events.size(), lore.size()
	])


func _dict_for(set_name: String) -> Dictionary:
	match set_name:
		"items": return items
		"loot": return loot
		"recipes": return recipes
		"lore": return lore
		"regions": return regions
		"factions": return factions
		"npcs": return npcs
		"quests": return quests
		"events": return world_events
		"enemies": return enemies
		"churches": return churches
		"deities": return deities
		"cults": return cults
	return {}


# ------------------------------------------------------------------ 加载

func _read_json(path: String):
	if not FileAccess.file_exists(path):
		load_errors.append("缺失数据文件: %s" % path)
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		load_errors.append("无法打开: %s" % path)
		return null
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	if parsed == null:
		load_errors.append("JSON 解析失败: %s" % path)
	return parsed


func _merge_list_file(path: String, target: Dictionary, set_name: String) -> void:
	var parsed = _read_json(path)
	if parsed == null:
		return
	if typeof(parsed) != TYPE_ARRAY:
		load_errors.append("%s 应为数组" % path)
		return
	for entry in parsed:
		if typeof(entry) != TYPE_DICTIONARY or not entry.has("id"):
			load_errors.append("%s 中存在缺少 id 的条目" % path)
			continue
		target[entry["id"]] = entry
	if set_name == "recipes":
		for r in parsed:
			if typeof(r) == TYPE_DICTIONARY and r.has("id"):
				recipes[r["id"]] = r


func _load_pathways() -> void:
	var files: PackedStringArray = []
	var dir := DirAccess.open(PATHWAY_DIR)
	if dir:
		for f in dir.get_files():
			if f.ends_with(".json"):
				files.append(PATHWAY_DIR + f)
	files.sort()
	if files.is_empty():
		load_errors.append("没有找到任何途径数据文件")
	for path in files:
		var data = _read_json(path)
		if typeof(data) != TYPE_DICTIONARY:
			load_errors.append("途径文件格式错误: %s" % path)
			continue
		if not data.has("id"):
			load_errors.append("途径缺少 id: %s" % path)
			continue
		pathways[data["id"]] = data
		for seq_def in data.get("sequences", []):
			var key := "%s|%d" % [data["id"], int(seq_def.get("seq", -1))]
			sequence_index[key] = seq_def
			for ab in seq_def.get("abilities", []):
				if ab.has("id"):
					ability_index[ab["id"]] = {
						"ability": ab,
						"pathway": data["id"],
						"seq": int(seq_def.get("seq", -1)),
					}


func _load_fixed_maps() -> void:
	var dir := DirAccess.open("res://data/fixed_maps/")
	if dir == null:
		return
	for f in dir.get_files():
		if not f.ends_with(".json"):
			continue
		var path := "res://data/fixed_maps/" + f
		var data = _read_json(path)
		if typeof(data) == TYPE_DICTIONARY and data.has("id"):
			fixed_maps[data["id"]] = data


func _validate() -> void:
	for pid in pathways.keys():
		var p: Dictionary = pathways[pid]
		var seqs: Array = p.get("sequences", [])
		if seqs.size() != 10:
			load_errors.append("途径 %s 序列数量为 %d（应为 10）" % [pid, seqs.size()])
		var seen := {}
		for s in seqs:
			var n := int(s.get("seq", -1))
			if seen.has(n):
				load_errors.append("途径 %s 序列 %d 重复" % [pid, n])
			seen[n] = true
			if int(s.get("seq", -1)) < 0 or int(s.get("seq", -1)) > 9:
				load_errors.append("途径 %s 存在非法序列号 %s" % [pid, str(s.get("seq"))])
			for ab in s.get("abilities", []):
				if not ab.has("id"):
					load_errors.append("途径 %s 序列 %s 存在无 id 能力" % [pid, str(n)])
		for need in ["name", "group", "adjacent", "sequences"]:
			if not p.has(need):
				load_errors.append("途径 %s 缺少字段 %s" % [pid, need])


# ------------------------------------------------------------------ 查询

func pathway_ids() -> Array:
	var ids := pathways.keys()
	ids.sort()
	return ids


func pathway(pid: String) -> Dictionary:
	return pathways.get(pid, {})


func sequence(pid: String, seq: int) -> Dictionary:
	return sequence_index.get("%s|%d" % [pid, seq], {})


func sequence_name(pid: String, seq: int) -> String:
	var s := sequence(pid, seq)
	return s.get("name", "未知")


func ability(ability_id: String) -> Dictionary:
	var e: Dictionary = ability_index.get(ability_id, {})
	return e.get("ability", {})


func ability_owner(ability_id: String) -> Dictionary:
	return ability_index.get(ability_id, {})


func abilities_of(pid: String, seq: int) -> Array:
	var s := sequence(pid, seq)
	return s.get("abilities", [])


func sequence_abilities_upto(pid: String, seq: int) -> Array:
	## 玩家实际可用技能：当前序列及此前所有序列的能力（低序列能力在高序列依然保留）
	var out: Array = []
	for s in range(seq, 10):
		out.append_array(abilities_of(pid, s))
	return out



func unlocked_active_skills(pid: String, seq: int) -> Array:
	## 玩家在当前序列已解锁的主动技能：origin_seq >= 当前序列（绝不提前给高序列技能），
	## 同名能力只保留当前已掌握的最高层面版本（seq 最小且 >= 当前序列），不重复。
	## 排序：本序列层面最新能力排最前，随后按序列从近到远。
	var pool := sequence_abilities_upto(pid, seq)
	var best: Dictionary = {}
	for a in pool:
		if str(a.get("type", "active")) == "passive":
			continue
		var tier := int(a.get("seq", 9))
		var origin := int(a.get("origin_seq", tier))
		if origin < seq or tier < seq:
			continue
		var nm := str(a.get("name", ""))
		if nm == "":
			continue
		if not best.has(nm) or tier < int(best[nm].get("seq", 9)):
			best[nm] = a
	var out: Array = best.values()
	out.sort_custom(func(a, b):
		var sa := int(a.get("seq", 9))
		var sb := int(b.get("seq", 9))
		if sa != sb:
			return sa < sb
		return float(a.get("power", 1.0)) > float(b.get("power", 1.0)))
	return out


func item(item_id: String) -> Dictionary:
	return items.get(item_id, {})


func lore_entry(lore_id: String) -> Dictionary:
	return lore.get(lore_id, {})


func region(region_id: String) -> Dictionary:
	return regions.get(region_id, {})


func faction(faction_id: String) -> Dictionary:
	return factions.get(faction_id, {})


func npc(npc_id: String) -> Dictionary:
	return npcs.get(npc_id, {})


func enemy(enemy_id: String) -> Dictionary:
	return enemies.get(enemy_id, {})


func deity(deity_id: String) -> Dictionary:
	return deities.get(deity_id, {})


func deity_by_name(deity_name: String) -> Dictionary:
	for d in deities.values():
		if str(d.get("name", "")) == deity_name:
			return d
	return {}


func quest(quest_id: String) -> Dictionary:
	return quests.get(quest_id, {})


func world_event(event_id: String) -> Dictionary:
	return world_events.get(event_id, {})


func adjacent_pathways(pid: String) -> Array:
	return pathways.get(pid, {}).get("adjacent", [])


func pathways_in_group(group_id: String) -> Array:
	var out: Array = []
	for pid in pathways.keys():
		if pathways[pid].get("group", "") == group_id:
			out.append(pid)
	return out


func items_with_tag(tag: String) -> Array:
	var out: Array = []
	for id in items.keys():
		var it: Dictionary = items[id]
		if tag in it.get("tags", []) or it.get("category", "") == tag:
			out.append(it)
	return out


func loot_table(table_id: String) -> Dictionary:
	return loot.get(table_id, {})


func stats_summary() -> Dictionary:
	return {
		"pathways": pathways.size(),
		"sequences": sequence_index.size(),
		"abilities": ability_index.size(),
		"items": items.size(),
		"lore": lore.size(),
		"regions": regions.size(),
		"factions": factions.size(),
		"npcs": npcs.size(),
		"quests": quests.size(),
		"events": world_events.size(),
		"fixed_maps": fixed_maps.size(),
		"errors": load_errors.size(),
	}
