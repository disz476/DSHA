extends Node
## 玩家与局内世界状态（唯一数据源）
## 只保存状态 + 提供原子修改方法；具体规则计算在 systems/ 中实现，避免本文件膨胀。

const SAVE_VERSION := 1
const MORTAL_SEQ := 10          ## 10 表示尚未服食魔药的凡人
const MONEY_UNIT := "镑"

# ---------------- 身份 ----------------
var player_name: String = "无面之人"
var pathway_id: String = ""
var sequence: int = MORTAL_SEQ
var sequence_history: Array = []   ## [{pathway, seq, day, note}]
var birth_region: String = "loen"
var age: int = 22
var gender: String = "男"
var portrait_id: String = "p_m_gent"
var appearance: Dictionary = {"hair": 0, "hair_color": 0, "coat": 0, "skin": 0, "hat": 0, "sprite_key": "player", "portrait_texture": "player"}
var difficulty_id: String = "normal"
var talent_id: String = ""
var background_id: String = "bg_clerk"
var solo_mode: bool = false
var free_points: int = 0
var level: int = 1
var xp: int = 0
var xp_next: int = 100
var meta_bonus: Dictionary = {"hp": 0.0, "spirit": 0.0, "sanity": 0.0, "spirit_regen": 0.0}
var cheat_active: bool = false
var revives_left: int = 3
var revives_max: int = 3
var blessing_id: String = ""
var blessing_day: int = -999
var bank: Dictionary = {}
var stocks: Dictionary = {}
var stock_prices: Dictionary = {}
var auction: Dictionary = {}
var transport_log: Array = []
var companions: Dictionary = {}
var party: Array = []
var church_id: String = ""
var church_dept: String = ""
var church_rank: int = 0
var church_contribution: int = 0
var church_joined_day: int = 0
var church_salary_day: int = 0

# ---------------- 生命与灵性 ----------------
var hp: float = 100.0
var hp_max: float = 100.0
var spirit: float = 100.0
var spirit_max: float = 100.0
var sanity: float = 100.0
var sanity_max: float = 100.0
var madness: float = 0.0
var digestion: float = 0.0
## 饱食度 0~100（100=饱足，0=饿殍）。由 SurvivalSystem 随游戏分钟流逝。
var hunger: float = 100.0
var hunger_enabled: bool = false

# ---------------- 属性 ----------------
var attrs: Dictionary = {"str": 5, "agi": 5, "int": 5, "will": 5, "luck": 5}
var move_speed: float = 160.0
var attack: float = 10.0
var defense: float = 3.0
var crit: float = 0.05

# ---------------- 资源 ----------------
var money: int = 12
var dust: int = 0                  ## 灵性粉尘（Roguelike 局外成长货币）
var inventory: Inventory
var equipment: Dictionary = {}     ## slot -> item_id
var enchants: Dictionary = {}      ## slot -> {name, ability, stats, day, days} 附魔（非凡能力固化，有期限）
var talisman_made: Dictionary = {}  ## item_id -> 制作日（符咒灵性每两周衰退）
var wonder_day: Dictionary = {}     ## item_id -> 首次得到日（非凡武器有使用期限）
var ammo_mode: String = "auto"      ## auto / normal / silver / holy / hunter
var known_recipes: Array = []
var known_lore: Array = []
var identified: Dictionary = {}     ## item_id -> true，材料鉴定结果（跨存档保留的是"已知"）
var uniqueness: Array = []          ## 已掌握的唯一性途径 id 列表

# ---------------- 关系与进度 ----------------
var faction_rep: Dictionary = {}
var npc_rel: Dictionary = {}
var quest_state: Dictionary = {}
var flags: Dictionary = {}
var stats_counters: Dictionary = {"kills": 0, "deaths": 0, "potions": 0, "rituals": 0, "days_survived": 0}

# ---------------- 地理 ----------------
var mode: String = "overworld"      ## overworld / fixed / roguelike
var active_zone: String = ""
var zone_region: String = ""
var player_pos: Vector2 = Vector2(512, 512)
var discovered: Dictionary = {}     ## "x,y" -> kind
var markers: Array = []             ## [{id, name, pos:[x,y], kind}]
var fast_travel_points: Array = []

# ---------------- 元信息 ----------------
var playtime: float = 0.0
var world_seed: int = 20261219
var run_seed: int = 0
var flags_world: Dictionary = {}
var pending_acting: Array = []


func _ready() -> void:
	if inventory == null:
		inventory = Inventory.new(48)


func _process(delta: float) -> void:
	playtime += delta


# ------------------------------------------------------------------ 初始化

func new_game(name_input: String, region: String = "loen") -> void:
	player_name = name_input
	pathway_id = ""
	sequence = MORTAL_SEQ
	sequence_history.clear()
	hp_max = 100.0
	hp = hp_max
	spirit_max = 100.0
	spirit = spirit_max
	sanity = 100.0
	sanity_max = 100.0
	madness = 0.0
	digestion = 0.0
	hunger = 100.0
	TransitSystem.reset_state()
	flags["in_transit"] = false
	hunger_enabled = true
	attrs = {"str": 5, "agi": 5, "int": 5, "will": 5, "luck": 5}
	difficulty_id = "normal"
	revives_max = 3
	revives_left = 3
	blessing_id = ""
	blessing_day = -999
	talent_id = ""
	background_id = "bg_clerk"
	solo_mode = false
	free_points = 0
	level = 1
	xp = 0
	xp_next = 100
	meta_bonus = {"hp": 0.0, "spirit": 0.0, "sanity": 0.0, "spirit_regen": 0.0}
	cheat_active = false
	bank.clear()
	stocks.clear()
	stock_prices.clear()
	auction.clear()
	transport_log.clear()
	companions.clear()
	party.clear()
	church_id = ""
	church_dept = ""
	church_rank = 0
	church_contribution = 0
	church_joined_day = 0
	church_salary_day = 0
	money = 12
	dust = 0
	inventory = Inventory.new(48)
	for pair in [["ammo_normal", 24], ["ammo_silver", 12], ["ammo_holy", 6], ["ammo_hunter", 6]]:
		inventory.add(str(pair[0]), int(pair[1]))
	equipment.clear()
	enchants.clear()
	talisman_made.clear()
	wonder_day.clear()
	known_recipes.clear()
	known_lore.clear()
	identified.clear()
	uniqueness.clear()
	faction_rep.clear()
	npc_rel.clear()
	quest_state.clear()
	flags.clear()
	stats_counters = {"kills": 0, "deaths": 0, "potions": 0, "rituals": 0, "days_survived": 0}
	mode = "overworld"
	active_zone = ""
	zone_region = region
	birth_region = region
	player_pos = Vector2(512, 512)
	discovered.clear()
	markers.clear()
	fast_travel_points.clear()
	playtime = 0.0
	run_seed = 0
	pending_acting.clear()
	if WorldClock.has_method("reset"):
		WorldClock.reset()
	recompute_derived()
	hp = hp_max
	spirit = spirit_max


# ------------------------------------------------------------------ 衍生数值

func tier_of(seq: int = -1) -> String:
	var s := sequence if seq < 0 else seq
	if s >= 8:
		return "low"
	elif s >= 5:
		return "mid"
	elif s >= 3:
		return "saint"
	elif s >= 1:
		return "angel"
	elif s == 0:
		return "god"
	return "mortal"


func sequence_profile() -> Dictionary:
	if sequence > 9:
		return {}
	var seq_def := GameData.sequence(pathway_id, sequence)
	return seq_def.get("combat_profile", {})


func recompute_derived() -> void:
	var prof := sequence_profile()
	var equip_bonus := _equipment_bonus()
	var bm := blessing_mods()
	var ds = get_node_or_null("/root/DivinitySystem")
	var dm: Dictionary = ds.player_mods() if ds != null else {}
	var rb = get_node_or_null("/root/RogueBoon")
	var rm: Dictionary = rb.mods() if rb != null else {}
	var cm: Dictionary = ChurchSystem.player_mods()
	var som: Dictionary = SecretOrgSystem.player_mods()
	var hp_pct: float = float(rm.get("hp_pct", 0.0)) + float(dm.get("hp_pct", 0.0)) + float(cm.get("hp_pct", 0.0)) + float(som.get("hp_pct", 0.0))
	var spirit_pct: float = float(rm.get("spirit_pct", 0.0)) + float(dm.get("spirit_pct", 0.0)) + float(cm.get("spirit_pct", 0.0)) + float(som.get("spirit_pct", 0.0))
	var sanity_pct: float = float(rm.get("sanity_pct", 0.0)) + float(cm.get("sanity_pct", 0.0)) + float(som.get("sanity_pct", 0.0))
	var base_hp: float = 70.0 + attrs["will"] * 4.0 + float(prof.get("hp", 0)) + float(equip_bonus.get("hp", 0)) + float(meta_bonus.get("hp", 0)) + float(bm.get("hp", 0.0)) + float(dm.get("hp", 0.0))
	var base_spirit: float = 40.0 + attrs["int"] * 3.0 + float(prof.get("spirit", 0)) + float(equip_bonus.get("spirit", 0)) + float(meta_bonus.get("spirit", 0)) + float(bm.get("spirit", 0.0)) + float(dm.get("spirit", 0.0))
	var base_sanity: float = 100.0 + float(prof.get("sanity", 0)) + float(meta_bonus.get("sanity", 0)) + float(bm.get("sanity", 0.0)) + float(dm.get("sanity", 0.0))
	hp_max = base_hp * (1.0 + hp_pct)
	spirit_max = base_spirit * (1.0 + spirit_pct)
	sanity_max = base_sanity * (1.0 + sanity_pct)
	move_speed = (118.0 + attrs["agi"] * 2.2 + float(prof.get("speed", 0))) * (1.0 + float(bm.get("speed_pct", 0.0)) + float(rm.get("speed_pct", 0.0)) + float(cm.get("speed_pct", 0.0)) + float(som.get("speed_pct", 0.0)))
	move_speed = clampf(move_speed, 96.0, 185.0)
	attack = (8.0 + attrs["str"] * 1.6 + float(prof.get("atk", 0)) + float(equip_bonus.get("atk", 0))) * (1.0 + float(bm.get("atk_pct", 0.0)) + float(dm.get("atk_pct", 0.0)) + float(rm.get("atk_pct", 0.0)) + float(cm.get("atk_pct", 0.0)) + float(som.get("atk_pct", 0.0)))
	defense = (2.0 + attrs["will"] * 0.9 + float(prof.get("def", 0)) + float(equip_bonus.get("def", 0))) * (1.0 + float(bm.get("def_pct", 0.0)) + float(dm.get("def_pct", 0.0)) + float(rm.get("def_pct", 0.0)) + float(cm.get("def_pct", 0.0)) + float(som.get("def_pct", 0.0)))
	crit = 0.04 + attrs["luck"] * 0.004 + float(bm.get("crit", 0.0)) + float(dm.get("crit", 0.0)) + float(rm.get("crit", 0.0)) + float(som.get("crit", 0.0))
	hp = minf(hp, hp_max)
	spirit = minf(spirit, spirit_max)
	sanity = minf(sanity, sanity_max)
	EventBus.stats_changed.emit()


func _equipment_bonus() -> Dictionary:
	var bonus := {"hp": 0.0, "spirit": 0.0, "atk": 0.0, "def": 0.0}
	for slot in equipment.keys():
		var item_id: String = equipment[slot]
		var it: Dictionary = GameData.item(item_id)
		for k in bonus.keys():
			bonus[k] += float(it.get("stats", {}).get(k, 0))
	var ws = load("res://scripts/systems/wonder_system.gd")
	var es: Dictionary = ws.enchant_stats()
	for k in bonus.keys():
		bonus[k] += float(es.get(k, 0))
	return bonus


func blessing_mods() -> Dictionary:
	if blessing_id == "":
		return {}
	var day := int(WorldClock.total_minutes / 1440.0) if WorldClock != null else 0
	if day > blessing_day + 2:
		blessing_id = ""
		return {}
	var god: Dictionary = GameData.deity(blessing_id)
	return god.get("mods", {})


func blessing_name() -> String:
	if blessing_id == "":
		return ""
	var day := int(WorldClock.total_minutes / 1440.0) if WorldClock != null else 0
	if day > blessing_day + 2:
		return ""
	return str(GameData.deity(blessing_id).get("name", ""))


func consume_revive() -> int:
	revives_left = maxi(0, revives_left - 1)
	return revives_left


func difficulty_def() -> Dictionary:
	if MetaProgress == null:
		return {}
	return MetaProgress.difficulty(difficulty_id)


func difficulty_mod(key: String, default_value: float = 1.0) -> float:
	var d := difficulty_def()
	return float(d.get(key, default_value))


func damage_dealt_mod() -> float:
	return difficulty_mod("dealt", 1.0) * SurvivalSystem.dealt_mod()


func damage_taken_mod() -> float:
	return difficulty_mod("taken", 1.0) * SurvivalSystem.taken_mod()


func apply_creation(opts: Dictionary) -> void:
	age = int(opts.get("age", 22))
	gender = str(opts.get("gender", "男"))
	portrait_id = str(opts.get("portrait", "p_m_gent"))
	difficulty_id = str(opts.get("difficulty", "normal"))
	var diff_def: Dictionary = MetaProgress.difficulty(difficulty_id)
	revives_max = int(diff_def.get("revives", 3))
	revives_left = revives_max
	talent_id = str(opts.get("talent", ""))
	background_id = str(opts.get("background", "bg_clerk"))
	solo_mode = bool(opts.get("solo", false))
	cheat_active = bool(opts.get("cheat", false))
	portrait_id = str(opts.get("portrait", portrait_id))
	appearance["portrait_texture"] = str(opts.get("portrait_texture", "player"))
	appearance["sprite_key"] = str(opts.get("portrait_texture", "player"))
	var bg := MetaProgress.background(background_id)
	birth_region = str(bg.get("region", birth_region))
	money = 12 + int(bg.get("money", 0))
	for k in (bg.get("attrs", {}) as Dictionary).keys():
		attrs[k] = int(attrs.get(k, 5)) + int(bg["attrs"][k])
	var t := MetaProgress.talent(talent_id)
	var mods: Dictionary = t.get("mods", {})
	for k in ["str", "agi", "int", "will", "luck"]:
		if mods.has(k):
			attrs[k] = int(attrs.get(k, 5)) + int(mods[k])
	money += int(mods.get("money", 0))
	meta_bonus = {
		"hp": float(mods.get("hp", 0.0)),
		"spirit": float(mods.get("spirit", 0.0)),
		"sanity": float(mods.get("sanity", 0.0)),
		"spirit_regen": float(mods.get("spirit_regen", 0.0)),
	}
	var diff := difficulty_def()
	if bool(diff.get("all_recipes", false)) or cheat_active:
		known_recipes.clear()
		for rid in GameData.recipes.keys():
			known_recipes.append(str(rid))
	if bool(diff.get("spirit_bonus", 0.0)):
		meta_bonus["spirit"] = float(meta_bonus["spirit"]) + 40.0 * float(diff.get("spirit_bonus", 0.0))
	if int(mods.get("recipes", 0)) > 0:
		var all: Array = GameData.recipes.keys()
		for i in range(mini(int(mods["recipes"]), all.size())):
			if not str(all[i]) in known_recipes:
				known_recipes.append(str(all[i]))
	if int(mods.get("artifact", 0)) > 0:
		var pool := []
		for iid in GameData.items.keys():
			if str(GameData.items[iid].get("category", "")) == "artifact":
				pool.append(iid)
		if not pool.is_empty():
			add_item(str(pool[absi(hash(player_name)) % pool.size()]), 1)
	if int(mods.get("lore", 0)) > 0:
		var lr := GameData.lore.keys()
		for i in range(mini(int(mods["lore"]), lr.size())):
			if not str(lr[i]) in known_lore:
				known_lore.append(str(lr[i]))
	if solo_mode:
		free_points = 3 + int(diff.get("free_points", 0))
	if int(mods.get("noble_rep", 0)) > 0:
		faction_rep["church_night"] = int(faction_rep.get("church_night", 0)) + int(mods["noble_rep"])
	recompute_derived()
	hp = hp_max
	spirit = spirit_max


func gain_free_points(amount: int) -> void:
	if not solo_mode:
		return
	free_points += amount


func spend_free_point(attr: String) -> bool:
	if free_points <= 0 or not attrs.has(attr):
		return false
	free_points -= 1
	attrs[attr] = int(attrs[attr]) + 1
	recompute_derived()
	EventBus.stats_changed.emit()
	return true


func is_beyonder() -> bool:
	return sequence <= 9 and pathway_id != ""


func sequence_title() -> String:
	if not is_beyonder():
		return "凡人"
	return "%s·%s" % [GameData.pathway(pathway_id).get("name", "未知途径"), GameData.sequence_name(pathway_id, sequence)]


func available_abilities() -> Array:
	if not is_beyonder():
		return []
	return GameData.sequence_abilities_upto(pathway_id, sequence)


# ------------------------------------------------------------------ 生命值 / 灵性 / 精神

func heal(amount: float) -> void:
	var before := hp
	hp = minf(hp_max, hp + amount)
	if hp != before:
		EventBus.hp_changed.emit(int(hp), int(hp_max))


func take_damage(amount: float, damage_type: String = "physical") -> void:
	var reduced: float = maxf(1.0, amount - defense * 0.5)
	hp -= reduced
	EventBus.hp_changed.emit(int(maxf(hp, 0.0)), int(hp_max))
	if hp <= 0.0:
		hp = 0.0
		EventBus.player_died.emit("生命耗尽")


func use_spirit(amount: float) -> bool:
	if spirit < amount:
		return false
	spirit -= amount
	EventBus.spirit_changed.emit(spirit, spirit_max)
	return true


func restore_spirit(amount: float) -> void:
	spirit = minf(spirit_max, spirit + amount)
	EventBus.spirit_changed.emit(spirit, spirit_max)


func change_sanity(amount: float) -> void:
	sanity = clampf(sanity + amount, 0.0, sanity_max)
	EventBus.sanity_changed.emit(sanity)
	if sanity <= 0.0:
		EventBus.notify("你的理智彻底崩塌，世界在你眼中扭曲成另一种形状。", "bad")


func add_madness(amount: float) -> void:
	madness = clampf(madness + amount, 0.0, 120.0)
	if madness >= 100.0:
		EventBus.notify("疯狂已经填满你的意识——你正在失控。", "bad")
		EventBus.lost_control.emit("疯狂失控")


func reduce_madness(amount: float) -> void:
	madness = clampf(madness - amount, 0.0, 120.0)


# ------------------------------------------------------------------ 序列与消化

func set_sequence(pid: String, seq: int) -> void:
	if pathway_id != "" and seq != sequence and digestion >= 99.5:
		var ds: Dictionary = flags.get("digested_seq", {})
		ds[str(sequence)] = true
		flags["digested_seq"] = ds
	pathway_id = pid
	sequence = seq
	digestion = 0.0
	recompute_derived()
	EventBus.sequence_changed.emit(pid, seq)
	EventBus.stats_changed.emit()


func add_digestion(amount: float) -> void:
	var before := digestion
	digestion = clampf(digestion + amount * SurvivalSystem.digestion_mod(), 0.0, 100.0)
	if before < 100.0 and digestion >= 100.0:
		var ds: Dictionary = flags.get("digested_seq", {})
		ds[str(sequence)] = true
		flags["digested_seq"] = ds
		EventBus.notify("魔药「%s」已完全消化！本序列能力获得完全消化加持，晋升后将永久保留这份精通。" % sequence_title(), "good")
		Sfx.play("levelup", 0.7)
	EventBus.digestion_changed.emit(digestion)


# ------------------------------------------------------------------ 物品

func add_item(item_id: String, count: int = 1) -> int:
	var added := inventory.add(item_id, count)
	if added > 0:
		var it: Dictionary = GameData.item(item_id)
		if str(it.get("category", "")) == "uniqueness":
			claim_uniqueness(str(it.get("pathway", "")))
	return added


func remove_item(item_id: String, count: int = 1) -> bool:
	return inventory.remove(item_id, count)


func has_item(item_id: String, count: int = 1) -> bool:
	return inventory.has(item_id, count)


func count_item(item_id: String) -> int:
	return inventory.count_of(item_id)


func is_identified(item_id: String) -> bool:
	var it: Dictionary = GameData.item(item_id)
	if not bool(it.get("identifiable", false)):
		return true
	return bool(identified.get(item_id, false))


func mark_identified(item_id: String) -> void:
	identified[item_id] = true


func owns_uniqueness(pid: String) -> bool:
	return pid in uniqueness


func claim_uniqueness(pid: String) -> void:
	if pid == "" or pid in uniqueness:
		return
	uniqueness.append(pid)
	QuestSystem.refresh_passives()


func equip(item_id: String) -> bool:
	var it: Dictionary = GameData.item(item_id)
	if it.is_empty() or not has_item(item_id):
		return false
	var slot: String = it.get("slot", "")
	if slot == "":
		return false
	if equipment.has(slot):
		inventory.add(equipment[slot], 1)
	inventory.remove(item_id, 1)
	equipment[slot] = item_id
	recompute_derived()
	EventBus.inventory_changed.emit()
	return true


func ammo_count(ammo_id: String) -> int:
	return inventory.count_of(ammo_id)


func pick_ammo() -> String:
	"""自动模式按 猎魔 > 净化 > 银弹 > 普通 的优先级取弹。"""
	var order := ["ammo_hunter", "ammo_exorcism", "ammo_holy", "ammo_silver", "ammo_normal"]
	if ammo_mode != "auto":
		var want := "ammo_" + ammo_mode
		return want if ammo_count(want) > 0 else ""
	for a in order:
		if ammo_count(a) > 0:
			return a
	return ""


func ammo_label() -> String:
	var label := {"auto": "自动", "normal": "普通", "silver": "银质", "holy": "净化", "hunter": "猎魔", "exorcism": "驱邪"}
	return str(label.get(ammo_mode, ammo_mode))


func cycle_ammo() -> String:
	var modes := ["auto", "normal", "silver", "holy", "hunter", "exorcism"]
	var idx := modes.find(ammo_mode)
	ammo_mode = modes[(idx + 1) % modes.size()]
	var label := {"auto": "自动", "normal": "普通", "silver": "银弹", "holy": "净化弹", "hunter": "猎魔弹", "exorcism": "驱邪弹"}
	EventBus.notify("弹药切换：%s" % label.get(ammo_mode, ammo_mode), "info")
	return ammo_mode


func unequip(slot: String) -> void:
	if not equipment.has(slot):
		return
	inventory.add(equipment[slot], 1)
	equipment.erase(slot)
	recompute_derived()
	EventBus.inventory_changed.emit()


func learn_recipe(recipe_id: String) -> void:
	if not recipe_id in known_recipes:
		known_recipes.append(recipe_id)
		EventBus.recipe_learned.emit(recipe_id)
		EventBus.notify("掌握了配方：%s" % GameData.recipes.get(recipe_id, {}).get("name", recipe_id), "good")


func learn_lore(lore_id: String) -> void:
	if not lore_id in known_lore:
		known_lore.append(lore_id)
		EventBus.notify("记录下一条神秘学知识：%s" % GameData.lore_entry(lore_id).get("title", lore_id), "mystic")


# ------------------------------------------------------------------ 关系

func reputation(faction_id: String) -> float:
	return float(faction_rep.get(faction_id, 0.0))


func add_reputation(faction_id: String, value: float) -> void:
	faction_rep[faction_id] = clampf(reputation(faction_id) + value, -100.0, 100.0)
	EventBus.faction_reputation_changed.emit(faction_id, faction_rep[faction_id])


func relationship(npc_id: String) -> float:
	return float(npc_rel.get(npc_id, 0.0))


func add_relationship(npc_id: String, value: float) -> void:
	npc_rel[npc_id] = clampf(relationship(npc_id) + value, -100.0, 100.0)
	EventBus.npc_relationship_changed.emit(npc_id, npc_rel[npc_id])


# ------------------------------------------------------------------ 地理 / 标记

func reveal(coord: Vector2i, kind: String = "terrain") -> void:
	var key := "%d,%d" % [coord.x, coord.y]
	if not discovered.has(key):
		discovered[key] = kind
		EventBus.map_revealed.emit(coord, kind)


func add_marker(marker_id: String, marker_name: String, pos: Vector2, kind: String = "poi") -> void:
	for m in markers:
		if m["id"] == marker_id:
			m["pos"] = [pos.x, pos.y]
			return
	markers.append({"id": marker_id, "name": marker_name, "pos": [pos.x, pos.y], "kind": kind})


func enter_zone(zone_id: String, zone_name: String, zone_mode: String) -> void:
	active_zone = zone_id
	mode = zone_mode
	EventBus.zone_entered.emit(zone_id, zone_name)
	QuestSystem.on_zone(zone_id, zone_name)
	QuestSystem.refresh_passives()


func leave_zone() -> void:
	var old := active_zone
	active_zone = ""
	mode = "overworld"
	if old != "":
		EventBus.zone_exited.emit(old)


# ------------------------------------------------------------------ 序列化

func enable_cheat() -> bool:
	if cheat_active:
		return false
	cheat_active = true
	known_recipes.clear()
	for rid in GameData.recipes.keys():
		known_recipes.append(str(rid))
	meta_bonus["spirit"] = float(meta_bonus.get("spirit", 0.0)) + 40.0
	free_points += 3
	EventBus.notify("金手指已激活：全部配方解锁，灵性上限提升，获得 3 点自由属性。", "legend")
	return true


func gain_xp(amount: int) -> void:
	if amount <= 0:
		return
	xp += amount
	while xp >= xp_next and level < 60:
		xp -= xp_next
		level += 1
		xp_next = int(float(xp_next) * 1.28) + 20
		var pts := 1 if not solo_mode else 2
		free_points += pts
		EventBus.notify("等级提升：Lv.%d，获得 %d 点自由属性点。" % [level, pts], "level")
		Sfx.play("levelup")
		Sfx.haptic("hit")


func xp_ratio() -> float:
	return clampf(float(xp) / float(maxi(xp_next, 1)), 0.0, 1.0)


func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"name": player_name,
		"pathway": pathway_id,
		"sequence": sequence,
		"sequence_history": sequence_history,
		"birth_region": birth_region,
		"age": age, "gender": gender, "portrait_id": portrait_id,
		"appearance": appearance,
		"difficulty_id": difficulty_id, "talent_id": talent_id, "background_id": background_id,
		"revives_left": revives_left, "revives_max": revives_max, "blessing_id": blessing_id, "blessing_day": blessing_day,
		"solo_mode": solo_mode, "free_points": free_points, "level": level, "xp": xp, "xp_next": xp_next, "meta_bonus": meta_bonus, "cheat_active": cheat_active,
		"bank": bank, "stocks": stocks, "stock_prices": stock_prices, "auction": auction, "transport_log": transport_log, "companions": companions, "party": party,
		"church_id": church_id, "church_dept": church_dept, "church_rank": church_rank,
		"church_contribution": church_contribution, "church_joined_day": church_joined_day,
		"church_salary_day": church_salary_day,
		"hp": hp, "hp_max": hp_max,
		"spirit": spirit, "spirit_max": spirit_max,
		"sanity": sanity, "sanity_max": sanity_max,
		"madness": madness, "digestion": digestion, "hunger": hunger,
		"attrs": attrs, "money": money, "dust": dust,
		"inventory": inventory.to_array(),
		"equipment": equipment,
		"enchants": enchants,
		"talisman_made": talisman_made,
		"wonder_day": wonder_day,
		"ammo_mode": ammo_mode,
		"known_recipes": known_recipes,
		"known_lore": known_lore,
		"identified": identified,
		"uniqueness": uniqueness,
		"faction_rep": faction_rep,
		"npc_rel": npc_rel,
		"quest_state": quest_state,
		"flags": flags,
		"stats_counters": stats_counters,
		"mode": mode,
		"active_zone": active_zone,
		"zone_region": zone_region,
		"player_pos": [player_pos.x, player_pos.y],
		"discovered": discovered,
		"markers": markers,
		"fast_travel_points": fast_travel_points,
		"playtime": playtime,
		"world_seed": world_seed,
		"run_seed": run_seed,
		"flags_world": flags_world,
		"clock": WorldClock.to_dict(),
	}


func from_dict(d: Dictionary) -> void:
	player_name = str(d.get("name", "无面之人"))
	pathway_id = str(d.get("pathway", ""))
	sequence = int(d.get("sequence", MORTAL_SEQ))
	sequence_history = d.get("sequence_history", [])
	birth_region = str(d.get("birth_region", "loen"))
	age = int(d.get("age", 22))
	gender = str(d.get("gender", "男"))
	portrait_id = str(d.get("portrait_id", "p_m_gent"))
	if typeof(d.get("appearance", null)) == TYPE_DICTIONARY:
		appearance = (d.get("appearance", {}) as Dictionary).duplicate(true)
	difficulty_id = str(d.get("difficulty_id", "normal"))
	revives_max = int(d.get("revives_max", int(MetaProgress.difficulty(difficulty_id).get("revives", 3))))
	revives_left = int(d.get("revives_left", revives_max))
	blessing_id = str(d.get("blessing_id", ""))
	blessing_day = int(d.get("blessing_day", -999))
	talent_id = str(d.get("talent_id", ""))
	background_id = str(d.get("background_id", "bg_clerk"))
	solo_mode = bool(d.get("solo_mode", false))
	free_points = int(d.get("free_points", 0))
	level = int(d.get("level", 1))
	xp = int(d.get("xp", 0))
	xp_next = int(d.get("xp_next", 100))
	meta_bonus = d.get("meta_bonus", {"hp": 0.0, "spirit": 0.0, "sanity": 0.0, "spirit_regen": 0.0})
	cheat_active = bool(d.get("cheat_active", false))
	bank = d.get("bank", {})
	stocks = d.get("stocks", {})
	stock_prices = d.get("stock_prices", {})
	auction = d.get("auction", {})
	transport_log = d.get("transport_log", [])
	companions = d.get("companions", {})
	party = d.get("party", [])
	church_id = str(d.get("church_id", ""))
	church_dept = str(d.get("church_dept", ""))
	church_rank = int(d.get("church_rank", 0))
	church_contribution = int(d.get("church_contribution", 0))
	church_joined_day = int(d.get("church_joined_day", 0))
	church_salary_day = int(d.get("church_salary_day", 0))
	hp_max = float(d.get("hp_max", 100.0))
	hp = float(d.get("hp", hp_max))
	spirit_max = float(d.get("spirit_max", 100.0))
	spirit = float(d.get("spirit", spirit_max))
	sanity_max = float(d.get("sanity_max", 100.0))
	sanity = float(d.get("sanity", sanity_max))
	madness = float(d.get("madness", 0.0))
	digestion = float(d.get("digestion", 0.0))
	hunger = clampf(float(d.get("hunger", 100.0)), 0.0, 100.0)
	hunger_enabled = true
	attrs = d.get("attrs", {"str": 5, "agi": 5, "int": 5, "will": 5, "luck": 5})
	money = int(d.get("money", 0))
	dust = int(d.get("dust", 0))
	inventory = Inventory.new(48)
	inventory.from_array(d.get("inventory", []))
	equipment = d.get("equipment", {})
	ammo_mode = str(d.get("ammo_mode", "auto"))
	enchants = d.get("enchants", {})
	talisman_made = d.get("talisman_made", {})
	wonder_day = d.get("wonder_day", {})
	known_recipes = d.get("known_recipes", [])
	known_lore = d.get("known_lore", [])
	identified = d.get("identified", {})
	uniqueness = d.get("uniqueness", [])
	faction_rep = d.get("faction_rep", {})
	npc_rel = d.get("npc_rel", {})
	quest_state = d.get("quest_state", {})
	flags = d.get("flags", {})
	stats_counters = d.get("stats_counters", {"kills": 0, "deaths": 0, "potions": 0, "rituals": 0, "days_survived": 0})
	mode = str(d.get("mode", "overworld"))
	active_zone = str(d.get("active_zone", ""))
	zone_region = str(d.get("zone_region", ""))
	var pp = d.get("player_pos", [512, 512])
	player_pos = Vector2(float(pp[0]), float(pp[1]))
	discovered = d.get("discovered", {})
	markers = d.get("markers", [])
	fast_travel_points = d.get("fast_travel_points", [])
	playtime = float(d.get("playtime", 0.0))
	world_seed = int(d.get("world_seed", 20261219))
	run_seed = int(d.get("run_seed", 0))
	flags_world = d.get("flags_world", {})
	if d.has("clock"):
		WorldClock.from_dict(d["clock"])
	recompute_derived()
	EventBus.stats_changed.emit()
	EventBus.hp_changed.emit(int(hp), int(hp_max))
	EventBus.spirit_changed.emit(spirit, spirit_max)
	EventBus.sanity_changed.emit(sanity)
	EventBus.digestion_changed.emit(digestion)
	EventBus.inventory_changed.emit()
