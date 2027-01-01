extends Node
## 神系、源质与弑神。七位正神、邪神、外神不是图鉴文字：
## 它们可以被觐见、被挑战、被杀死，神位会空出来，权柄会落到你身上。

const GOD_REALM := "god_realm"
const PATH_BY_DEITY := {
	"sun": "pathway_sun", "storm": "pathway_tyrant", "knowledge": "pathway_tower",
	"steam": "pathway_paragon", "earth": "pathway_mother", "night": "pathway_darkness",
	"war": "pathway_giant",
}

var pantheon: Dictionary = {}
var sefirah: Dictionary = {}
var _template_meta: Dictionary = {}


func _ready() -> void:
	_load_pantheon()
	_load_sefirah()


func _load_json(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return []
	var parsed = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Array else []


func _load_pantheon() -> void:
	pantheon.clear()
	for g in GameData.deities.values():
		var d: Dictionary = g.duplicate(true)
		d["rank"] = "true"
		d["pathways"] = [PATH_BY_DEITY.get(str(d.get("id", "")), "")]
		d["element"] = _deity_element(str(d.get("id", "")))
		d["combat"] = {"hp": 9000, "atk": 56, "def": 22, "speed": 108}
		d["ability_names"] = [str(d.get("title", "神罚")), "权柄显现", "神国降临"]
		d["domain_name"] = "神国·%s" % str(d.get("name", "无名"))
		pantheon[str(d.get("id", ""))] = d
	for d in _load_json("res://data/world/pantheon.json"):
		pantheon[str(d.get("id", ""))] = d


func _load_sefirah() -> void:
	sefirah.clear()
	for d in _load_json("res://data/world/sefirah.json"):
		sefirah[str(d.get("id", ""))] = d


func _deity_element(gid: String) -> String:
	match gid:
		"sun": return "holy"
		"storm": return "lightning"
		"knowledge": return "arcane"
		"steam": return "steam"
		"earth": return "nature"
		"night": return "shadow"
		"war": return "blood"
	return "arcane"


func all_gods() -> Array:
	return pantheon.values()


func by_rank(rank: String) -> Array:
	var out: Array = []
	for g in pantheon.values():
		if str(g.get("rank", "true")) == rank:
			out.append(g)
	out.sort_custom(func(a, b): return str(a.get("name", "")) < str(b.get("name", "")))
	return out


func god(gid: String) -> Dictionary:
	return pantheon.get(gid, {})


func rank_name(rank: String) -> String:
	match rank:
		"true": return "正神"
		"evil": return "邪神"
		"outer": return "外神·旧日"
	return "未知"


func all_sefirah() -> Array:
	return sefirah.values()


func source(sid: String) -> Dictionary:
	return sefirah.get(sid, {})


func shards() -> int:
	return GameState.count_item("mat_divinity_shard")


func _owned_sources() -> Dictionary:
	return GameState.flags.get("sefirah_claimed", {})


func owned_sources() -> Array:
	return _owned_sources().keys()


func gods_slain() -> Dictionary:
	return GameState.flags.get("gods_slain", {})


func is_slain(gid: String) -> bool:
	return gods_slain().has(gid) or bool(_owned_sources().has("god_" + gid))


func can_challenge(gid: String) -> Dictionary:
	var g := god(gid)
	if g.is_empty():
		return {"ok": false, "reasons": ["没有这位神明的记载。"]}
	var reasons: Array = []
	if not GameState.is_beyonder():
		reasons.append("你还只是凡人。")
	if GameState.sequence > 2:
		reasons.append("至少需要序列 2 的天使位格。")
	if GameState.pathway_id != "" and not GameState.owns_uniqueness(GameState.pathway_id):
		reasons.append("必须掌握本途径的唯一性。")
	if shards() < 3:
		reasons.append("需要 3 枚神性碎片（当前 %d）。" % shards())
	if GameState.sanity < 55.0:
		reasons.append("理智低于 55，神国会把你碾碎。")
	if GameState.madness > 55.0:
		reasons.append("疯狂高于 55，你会在见到祂之前失控。")
	if is_slain(gid):
		reasons.append("祂已经陨落，神位空着。")
	if str(g.get("rank", "")) == "outer" and owned_sources().size() < 1:
		reasons.append("挑战外神之前，至少凝聚一枚源质印记。")
	return {"ok": reasons.is_empty(), "reasons": reasons}


func can_attune_source(sid: String) -> Dictionary:
	var s := source(sid)
	if s.is_empty():
		return {"ok": false, "reasons": ["没有这处源质的记载。"]}
	var reasons: Array = []
	if GameState.sequence > 3:
		reasons.append("至少需要序列 3 的圣者位格。")
	if GameState.pathway_id != "" and not GameState.owns_uniqueness(GameState.pathway_id):
		reasons.append("必须先掌握本途径的唯一性。")
	if shards() < 2:
		reasons.append("需要 2 枚神性碎片（当前 %d）。" % shards())
	if bool(_owned_sources().get(sid, false)):
		reasons.append("这处源质已经在你体内留下了印记。")
	if GameState.madness > 65.0:
		reasons.append("疯狂过高，源质会反过来吞掉你。")
	return {"ok": reasons.is_empty(), "reasons": reasons}


func _at_holy_place(world) -> bool:
	if world == null or str(world.mode) != "fixed":
		return false
	var m: Dictionary = GameData.fixed_maps.get(str(world.map_id), {})
	for p in m.get("pois", []):
		if str(p.get("kind", "")) in ["church", "deity"]:
			return true
	return false


func _ensure_god_template(g: Dictionary) -> String:
	var gid := str(g.get("id", ""))
	var tid := "god_avatar_" + gid
	if GameData.enemies.has(tid):
		return tid
	var rank := str(g.get("rank", "true"))
	var combat: Dictionary = g.get("combat", {})
	var hp := float(combat.get("hp", 9000))
	var atk := float(combat.get("atk", 56))
	var def := float(combat.get("def", 22))
	var spd := float(combat.get("speed", 106))
	var names: Array = g.get("ability_names", [])
	while names.size() < 3:
		names.append("神性冲击")
	var element := str(g.get("element", "arcane"))
	var col: Array = g.get("color", [0.7, 0.6, 0.8])
	var phases := [
		{"at": 0.68, "name": "神性显现", "atk": 1.12, "speed": 1.04, "abilities": [
			_ability(str(names[1]), element, 110, 2.1, 7.0, 9.0),
			_ability(str(names[2]), element, 150, 2.6, 6.5, 12.0),
		]},
		{"at": 0.32, "name": "权柄展开", "atk": 1.2, "speed": 1.08, "abilities": [
			_ability(str(names[0]) + "·终式", element, 90, 3.1, 8.0, 8.0),
			_ability(str(names[2]) + "·终式", element, 130, 3.4, 6.0, 11.0),
		]},
	]
	var t := {
		"id": tid, "name": str(g.get("name", "神明")), "creature_type": "god",
		"tier": 1 if rank == "true" else 0, "boss": true,
		"hp": hp, "atk": atk, "defense": def, "speed": spd,
		"xp": 5000, "money": 3000, "loot": "loot_roguelike",
		"color": col, "shape": "human", "pathway": str((g.get("pathways", [""]) as Array)[0]) if not (g.get("pathways", []) as Array).is_empty() else "",
		"abilities": [
			_ability(str(names[0]), element, 120, 2.2, 6.0, 7.5),
			_ability(str(names[1]), element, 100, 1.9, 7.0, 9.0),
			_ability(str(names[2]), element, 140, 2.5, 6.5, 11.0),
		],
		"phases": phases,
		"domain": {"map": GOD_REALM, "name": str(g.get("domain_name", "神国")),
			"trigger": 0.72, "duration": 240, "sanity": 2.2,
			"tint": col, "intro": "门在你身后合上。%s 的王座就在前面。" % str(g.get("name", "祂"))},
		"desc": str(g.get("desc", "")),
	}
	GameData.enemies[tid] = t
	_template_meta[tid] = {"kind": "god", "id": gid}
	return tid


func _ensure_source_template(s: Dictionary) -> String:
	var sid := str(s.get("id", ""))
	var tid := "source_guardian_" + sid
	if GameData.enemies.has(tid):
		return tid
	var element := str(s.get("element", "arcane"))
	var col: Array = s.get("color", [0.6, 0.55, 0.8])
	var t := {
		"id": tid, "name": str(s.get("guardian", "源质守卫")), "creature_type": "god",
		"tier": 2, "boss": true, "hp": 7600, "atk": 58, "defense": 26, "speed": 104,
		"xp": 3600, "money": 1800, "loot": "loot_roguelike", "color": col, "shape": "human",
		"pathway": str((s.get("pathways", [""]) as Array)[0]) if not (s.get("pathways", []) as Array).is_empty() else "",
		"abilities": [
			_ability("源质压制", element, 120, 2.2, 6.5, 8.0),
			_ability("规则回响", element, 110, 2.0, 7.0, 9.5),
			_ability("归于源质", element, 160, 2.8, 5.5, 12.0),
		],
		"phases": [
			{"at": 0.55, "name": "源质活化", "atk": 1.18, "speed": 1.06, "abilities": [
				_ability("源质潮汐", element, 100, 2.5, 8.0, 7.0),
				_ability("不可名状", element, 150, 2.8, 6.0, 11.0),
			]},
		],
		"domain": {"map": GOD_REALM, "name": "源质·" + str(s.get("name", "未知")),
			"trigger": 0.75, "duration": 220, "sanity": 2.0, "tint": col,
			"intro": "你踏进了%s。这里的规则比神国更古老。" % str(s.get("name", "源质"))},
		"desc": str(s.get("desc", "")),
	}
	GameData.enemies[tid] = t
	_template_meta[tid] = {"kind": "source", "id": sid}
	return tid


func _ability(nm: String, element: String, radius: float, power: float, rng: float, cd: float) -> Dictionary:
	return {"name": nm, "kind": "damage", "type": "active", "power": power,
		"element": element, "radius": radius / 32.0, "range": rng, "cooldown": cd}


func challenge(gid: String, world) -> Dictionary:
	var check := can_challenge(gid)
	if not bool(check.get("ok", false)):
		return {"ok": false, "message": str((check.get("reasons", []) as Array)[0]) if not (check.get("reasons", []) as Array).is_empty() else "条件不足。"}
	if not _at_holy_place(world):
		return {"ok": false, "message": "你必须在教堂、祭坛或告解室中才能觐见一位真神。"}
	var g := god(gid)
	GameState.remove_item("mat_divinity_shard", 3)
	GameState.flags["pending_god"] = gid
	GameState.flags["pending_kind"] = "god"
	var tid := _ensure_god_template(g)
	var e = world._spawn_enemy(tid, world.player.position + Vector2(90, 0), 1.0, true)
	if e == null:
		GameState.flags["pending_god"] = ""
		GameState.add_item("mat_divinity_shard", 3)
		return {"ok": false, "message": "神国没有回应。碎片已退回。"}
	e.display_name = str(g.get("name", "神明"))
	world.begin_domain(e)
	return {"ok": true, "message": "你听见门在身后合上。"}


func challenge_source(sid: String, world) -> Dictionary:
	var check := can_attune_source(sid)
	if not bool(check.get("ok", false)):
		return {"ok": false, "message": str((check.get("reasons", []) as Array)[0]) if not (check.get("reasons", []) as Array).is_empty() else "条件不足。"}
	if not _at_holy_place(world):
		return {"ok": false, "message": "源质只能从教堂深处的仪式圈进入。"}
	GameState.remove_item("mat_divinity_shard", 2)
	GameState.flags["pending_god"] = sid
	GameState.flags["pending_kind"] = "source"
	var tid := _ensure_source_template(source(sid))
	var e = world._spawn_enemy(tid, world.player.position + Vector2(90, 0), 1.0, true)
	if e == null:
		GameState.flags["pending_god"] = ""
		GameState.add_item("mat_divinity_shard", 2)
		return {"ok": false, "message": "源质拒绝了你的进入。碎片已退回。"}
	e.display_name = str(source(sid).get("guardian", "源质守卫"))
	var src: Dictionary = source(sid)
	e.domain_def = {
		"map": "god_realm", "name": "源质·%s" % str(src.get("name", sid)),
		"duration": 130.0, "sanity": 1.4,
		"tint": src.get("color", [0.6, 0.6, 0.8]),
		"intro": "灰雾尽头的帷幕向两边分开——你踏入了源质「%s」。%s" % [str(src.get("name", sid)), str(src.get("desc", ""))],
	}
	world.begin_domain(e)
	return {"ok": true, "message": "你踏进了源质。"}


func on_enemy_slain(e) -> bool:
	if e == null:
		return false
	var tid := str(e.template_id)
	if tid.begins_with("god_avatar_"):
		return _claim_god(tid.trim_prefix("god_avatar_"), e)
	if tid.begins_with("source_guardian_"):
		return _claim_source(tid.trim_prefix("source_guardian_"), e)
	return false


func _claim_god(gid: String, e) -> bool:
	var g := god(gid)
	if g.is_empty():
		return false
	var fallen: Dictionary = GameState.flags.get("gods_slain", {})
	if fallen.has(gid):
		return false
	fallen[gid] = WorldClock.day_index()
	GameState.flags["gods_slain"] = fallen
	var auth: Array = GameState.flags.get("divine_authorities", [])
	if gid not in auth:
		auth.append(gid)
	GameState.flags["divine_authorities"] = auth
	GameState.flags["apotheosis_id"] = gid
	GameState.flags["god_title"] = "弑神者·%s" % str(g.get("name", gid))
	GameState.flags["pending_god"] = ""
	GameState.stats_counters["gods_slain"] = int(GameState.stats_counters.get("gods_slain", 0)) + 1
	var paths: Array = g.get("pathways", [])
	for pid in paths:
		if str(pid) != "":
			GameState.claim_uniqueness(str(pid))
	var uniq := str(g.get("uniqueness_item", ""))
	if uniq != "":
		GameState.add_item(uniq, 1)
	GameState.recompute_derived()
	if e and is_instance_valid(e) and e.world:
		e.world.notify("神位空了。%s的权柄正在向你俯首。" % str(g.get("name", "祂")), "legend")
		if e.world.player:
			e.world.player.refresh_abilities()
	WorldSim.history.append({"day": WorldClock.day_index(), "text": "%s陨落，神位被一位凡人夺取。" % str(g.get("name", "一位神明"))})
	return true


func _claim_source(sid: String, e) -> bool:
	var s := source(sid)
	if s.is_empty():
		return false
	var owned: Dictionary = GameState.flags.get("sefirah_claimed", {})
	owned[sid] = true
	GameState.flags["sefirah_claimed"] = owned
	GameState.flags["pending_god"] = ""
	GameState.add_item("mat_source_key", 1)
	GameState.stats_counters["sefirah_claimed"] = owned.size()
	GameState.recompute_derived()
	QuestSystem.refresh_passives()
	if e and is_instance_valid(e) and e.world:
		e.world.notify("源质「%s」在你体内留下了印记。你听见了旧日的呼吸。" % str(s.get("name", sid)), "legend")
		if e.world.player:
			e.world.player.refresh_abilities()
	WorldSim.history.append({"day": WorldClock.day_index(), "text": "源质「%s」被一位旅人凝聚。" % str(s.get("name", sid))})
	return true


func cancel_pending() -> void:
	GameState.flags["pending_god"] = ""
	GameState.flags["pending_kind"] = ""


const SOURCE_SKILLS := {
	"castle": {"name": "源堡之雾", "kind": "control", "element": "spatial", "power": 2.4, "cd": 18.0,
		"desc": "源堡共鸣：展开灰雾与光门领域，隐匿自身并迟滞、禁锢范围内敌人。"},
	"chaos_sea": {"name": "全知圣光", "kind": "damage", "element": "holy", "power": 2.8, "cd": 15.0,
		"desc": "混沌海共鸣：降下蕴含全知全能气息的神圣光海，净化污秽与亡者。"},
	"dark_river": {"name": "永暗归眠", "kind": "dream", "element": "shadow", "power": 2.5, "cd": 20.0,
		"desc": "永暗之河共鸣：万物归眠于无色的河水，使范围内敌人陷入沉眠与消融。"},
	"mother_nest": {"name": "母巢恩泽", "kind": "heal", "element": "nature", "power": 2.6, "cd": 22.0,
		"desc": "母巢共鸣：阴性生命本源涌动，治愈自身并赋予周围蓬勃生命力。"},
	"knowledge_wild": {"name": "知识洪流", "kind": "mind", "element": "arcane", "power": 2.7, "cd": 17.0,
		"desc": "知识荒野共鸣：掀起浩瀚神秘学知识洪流冲击敌方心智。"},
	"shadow_world": {"name": "欲望深渊", "kind": "curse", "element": "desire", "power": 2.6, "cd": 18.0,
		"desc": "暗影世界共鸣：根须缠绕目标灵魂，引爆其欲望与罪孽。"},
	"disorder": {"name": "失序之律", "kind": "debuff", "element": "order", "power": 2.2, "cd": 19.0,
		"desc": "失序之国共鸣：使区域内秩序自相矛盾，敌人的攻击与控制偏离。"},
	"calamity": {"name": "灾祸降临", "kind": "damage", "element": "fire", "power": 2.9, "cd": 16.0,
		"desc": "灾祸之城共鸣：赤红天灾之火沿黑色轨道蔓延，焚毁敌人。"},
	"light_key": {"name": "光之钥", "kind": "luck", "element": "fate", "power": 2.3, "cd": 24.0,
		"desc": "光之钥共鸣：拨动命运之锁，提升自身幸运并规避即将到来的厄运。"},
}


func source_skill_def(sid: String) -> Dictionary:
	return (SOURCE_SKILLS.get(sid, {}) as Dictionary).duplicate(true)


func source_abilities() -> Array:
	var out: Array = []
	for sid in owned_sources():
		var def := source_skill_def(str(sid))
		if def.is_empty():
			continue
		def["id"] = "source_auth_" + str(sid)
		def["name"] = "源质·" + str(def.get("name", sid))
		def["type"] = "active"
		def["icon"] = "ab_seal" if str(def["kind"]) in ["control", "buff", "debuff"] else "ab_ritual"
		def["cooldown"] = float(def.get("cd", 20.0))
		def["cost"] = 28.0
		def["radius"] = 5.0
		def["range"] = 8.0
		out.append(def)
	return out


func god_title() -> String:
	return str(GameState.flags.get("god_title", ""))


func authority_abilities() -> Array:
	var out: Array = []
	for gid in GameState.flags.get("divine_authorities", []):
		var g := god(str(gid))
		if g.is_empty():
			continue
		out.append({
			"id": "authority_" + str(gid),
			"name": "神权·" + str(g.get("title", g.get("name", "权柄"))),
			"kind": "damage", "type": "active", "power": 2.6,
			"element": str(g.get("element", "arcane")),
			"cooldown": 18.0, "cost": 16.0, "radius": 4.5, "range": 8.0,
			"desc": "已夺取的神权，造成一次大范围元素伤害并短暂眩晕。",
		})
	for sid in owned_sources():
		var s := source(str(sid))
		if s.is_empty():
			continue
		out.append({
			"id": "source_" + str(sid),
			"name": "源质·" + str(s.get("name", "印记")),
			"kind": "damage", "type": "active", "power": 3.0,
			"element": str(s.get("element", "arcane")),
			"cooldown": 26.0, "cost": 22.0, "radius": 5.5, "range": 9.0,
			"desc": "源质印记的全力释放。",
		})
	return out


func player_mods() -> Dictionary:
	var mods := {"hp": 0.0, "spirit": 0.0, "sanity": 0.0, "atk_pct": 0.0, "def_pct": 0.0, "crit": 0.0, "hp_pct": 0.0, "spirit_pct": 0.0}
	var n := 0
	for gid in GameState.flags.get("divine_authorities", []):
		var g := god(str(gid))
		if g.is_empty():
			continue
		n += 1
		mods["hp"] += 36.0
		mods["spirit"] += 20.0
		mods["sanity"] += 12.0
		mods["atk_pct"] += 0.07
		mods["def_pct"] += 0.06
		mods["crit"] += 0.02
	for sid in owned_sources():
		var s := source(str(sid))
		if s.is_empty():
			continue
		n += 1
		mods["sanity"] += 14.0
		match str(sid):
			"castle":
				mods["spirit_pct"] = float(mods.get("spirit_pct", 0.0)) + 0.12
			"chaos_sea":
				mods["atk_pct"] += 0.10
			"dark_river":
				mods["hp_pct"] = float(mods.get("hp_pct", 0.0)) + 0.12
			"mother_nest":
				mods["hp_pct"] = float(mods.get("hp_pct", 0.0)) + 0.15
				mods["hp"] += 30.0
			"knowledge_wild":
				mods["spirit_pct"] = float(mods.get("spirit_pct", 0.0)) + 0.12
			"shadow_world":
				mods["crit"] += 0.08
			"disorder":
				mods["def_pct"] += 0.12
			"calamity":
				mods["atk_pct"] += 0.12
			"light_key":
				mods["crit"] += 0.05
	if n > 0:
		mods["hp"] += 18.0 * n
	return mods


func status_line() -> String:
	var title := god_title()
	if title == "": title = "尚未弑神"
	return "%s ｜ 神性碎片 %d ｜ 源质印记 %d" % [title, shards(), owned_sources().size()]
