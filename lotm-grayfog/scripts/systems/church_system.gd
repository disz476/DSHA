class_name ChurchSystem
extends RefCounted
## 教会：部门、职阶、日常委托。
## 委托每天按「教会 + 天数」确定性生成，注册进 GameData.quests，复用任务系统推进。

const TIERS := ["义工", "队员", "小队长", "执事", "高级执事", "主教", "大主教"]


static func all() -> Array:
	var out: Array = []
	for cid in GameData.churches.keys():
		out.append(GameData.churches[cid])
	out.sort_custom(func(a, b): return str(a.get("city", "")) < str(b.get("city", "")))
	return out


static func church(cid: String) -> Dictionary:
	return GameData.churches.get(cid, {})


static func for_map(map_id: String) -> Array:
	var out: Array = []
	for c in all():
		if str(c.get("map_id", "")) == map_id:
			out.append(c)
	return out


static func day() -> int:
	return int(WorldClock.total_minutes / 1440.0)


static func ensure_daily(cid: String) -> Array:
	"""返回该教会今天的委托 id 列表；跨天时重新生成。"""
	var c := church(cid)
	if c.is_empty():
		return []
	var d := day()
	var key := "church_day_%s" % cid
	if int(GameState.flags.get(key, -1)) == d and GameState.flags.has("church_comm_%s" % cid):
		return GameState.flags.get("church_comm_%s" % cid, [])
	var ids: Array = []
	var pool: Array = c.get("commissions", [])
	for i in range(pool.size()):
		var t: Dictionary = pool[i]
		var qid := "comm_%s_%d_%d" % [cid, d, i]
		if GameData.quests.has(qid):
			ids.append(qid)
			continue
		GameData.quests[qid] = {
			"id": qid, "name": str(t.get("name", "教会委托")), "type": "side",
			"region": _region_of(str(c.get("map_id", "tingen"))),
			"desc": str(t.get("desc", "")),
			"giver": str(c.get("name", "")), "church": cid,
			"stages": [{
				"desc": str(t.get("desc", "")),
				"objective": {"type": str(t.get("type", "kill")), "target": str(t.get("target", "any")),
					"count": int(t.get("count", 1))},
			}],
			"rewards": {"money": int(t.get("money", 60)), "rep": int(t.get("rep", 4)),
				"items": [{"id": "ammo_holy", "count": 2}] if i % 2 == 0 else []},
		}
		ids.append(qid)
	GameState.flags[key] = d
	GameState.flags["church_comm_%s" % cid] = ids
	return ids


static func _region_of(map_id: String) -> String:
	if map_id.begins_with("backlund"):
		return "loen"
	if map_id == "bayam_port":
		return "bayam"
	return "loen"


static func rank_of(cid: String) -> String:
	var rep := float(GameState.faction_rep.get("faction_church", 0.0))
	var idx := clampi(int(rep / 25.0), 0, TIERS.size() - 1)
	return "%s（教会声望 %d）" % [TIERS[idx], int(rep)]


static func promote(cid: String) -> Dictionary:
	var rep := float(GameState.faction_rep.get("faction_church", 0.0))
	if rep < 20.0:
		return {"ok": false, "message": "教会对你的信任还不够（需要 20 点教会声望）。"}
	GameState.add_reputation("faction_church", 10.0)
	return {"ok": true, "message": "你在%s的职阶提升了：%s" % [str(church(cid).get("name", "教会")), rank_of(cid)]}


static func department_of(cid: String, did: String) -> Dictionary:
	for d in church(cid).get("departments", []):
		if str(d.get("id", "")) == did:
			return d
	return {}


# ------------------------------------------------------------------ 任职与查尼斯门

const RANK_THRESHOLDS := [0, 40, 120, 280, 520, 900]
const NIGHTHAWK_RANKS := ["文职雇员", "正式队员", "小队长", "执事", "高级执事", "红手套"]
const VAULT_ITEMS := [
	{"id": "ammo_holy", "count": 6, "cost": 20},
	{"id": "ammo_silver", "count": 12, "cost": 15},
	{"id": "item_f9bebd1124", "count": 1, "cost": 35},
	{"id": "artifact_2_049", "count": 1, "cost": 260},
	{"id": "artifact_3_mirror", "count": 1, "cost": 120},
	{"id": "recipe_scroll_spectator8", "count": 1, "cost": 180},
]


static func is_member() -> bool:
	return GameState.church_id != ""


static func rank_name() -> String:
	if not is_member():
		return "未加入"
	if GameState.church_dept == "nighthawk":
		return NIGHTHAWK_RANKS[clampi(GameState.church_rank, 0, NIGHTHAWK_RANKS.size() - 1)]
	var d := department_of(GameState.church_id, GameState.church_dept)
	var ranks: Array = d.get("ranks", ["成员"])
	return str(ranks[clampi(GameState.church_rank, 0, ranks.size() - 1)])


static func rank_progress() -> Dictionary:
	var idx := clampi(GameState.church_rank, 0, RANK_THRESHOLDS.size() - 1)
	var need := int(RANK_THRESHOLDS[mini(idx + 1, RANK_THRESHOLDS.size() - 1)])
	var prev := int(RANK_THRESHOLDS[idx])
	return {"have": GameState.church_contribution, "prev": prev, "need": need,
		"ratio": clampf(float(GameState.church_contribution - prev) / float(maxi(need - prev, 1)), 0.0, 1.0)}


static func join(cid: String, dept: String = "nighthawk") -> Dictionary:
	if is_member():
		return {"ok": false, "message": "你已经隶属于%s。" % str(church(GameState.church_id).get("name", "某个教会"))}
	if church(cid).is_empty():
		return {"ok": false, "message": "没有这座教堂。"}
	if department_of(cid, dept).is_empty():
		return {"ok": false, "message": "没有这个部门。"}
	GameState.church_id = cid
	GameState.church_dept = dept
	GameState.church_rank = 0
	GameState.church_contribution = 0
	GameState.church_joined_day = day()
	GameState.church_salary_day = day()
	var ch: Dictionary = church(cid)
	GameState.add_reputation(_rep_faction(cid), 5.0)
	var tail := "从今天起，夜晚有人与你同行。" if str(ch.get("deity", "")) == "黑夜女神" else "神徽与制服已交到你的手中。"
	EventBus.notify("你加入了%s的%s。%s" % [str(ch.get("name", cid)), str(department_of(cid, dept).get("name", dept)), tail], "legend")
	return {"ok": true, "message": "已加入。"}


static func add_contribution(amount: int) -> void:
	if not is_member():
		return
	GameState.church_contribution += maxi(0, amount)
	GameState.add_reputation(_rep_faction(GameState.church_id), float(amount) * 0.4)


static func promote_member() -> Dictionary:
	if not is_member():
		return {"ok": false, "message": "你还不是教会成员。"}
	var idx := GameState.church_rank
	var next_need := int(RANK_THRESHOLDS[mini(idx + 1, RANK_THRESHOLDS.size() - 1)])
	if idx >= RANK_THRESHOLDS.size() - 1:
		return {"ok": false, "message": "你已站在这个部门能给出的最高位置。"}
	if GameState.church_contribution < next_need:
		return {"ok": false, "message": "贡献不足：需要 %d，当前 %d。" % [next_need, GameState.church_contribution]}
	GameState.church_rank = idx + 1
	EventBus.notify("职阶提升：%s。" % rank_name(), "legend")
	return {"ok": true, "message": "你现在是%s。" % rank_name()}


static func salary_due() -> int:
	if not is_member():
		return 0
	var days := day() - GameState.church_salary_day
	if days < 7:
		return 0
	var base := 600 + GameState.church_rank * 180
	if GameState.church_dept == "nighthawk":
		base += 120
	return base * int(days / 7)


static func claim_salary() -> Dictionary:
	var amount := salary_due()
	if amount <= 0:
		return {"ok": false, "message": "还没到发薪日（每 7 天结算一次）。"}
	GameState.money += amount
	GameState.church_salary_day = day()
	EventBus.notify("教会发下了 %d 便士的薪水。" % amount, "trade")
	return {"ok": true, "amount": amount}


static func vault_stock() -> Array:
	var out: Array = []
	for e in VAULT_ITEMS:
		var it := GameData.item(str(e.get("id", "")))
		if it.is_empty():
			continue
		out.append({"id": str(e["id"]), "name": str(it.get("name", e["id"])),
			"count": int(e.get("count", 1)), "cost": int(e.get("cost", 10))})
	return out


static func redeem(item_id: String) -> Dictionary:
	if not is_member():
		return {"ok": false, "message": "查尼斯门只对教会成员开放。"}
	for e in VAULT_ITEMS:
		if str(e.get("id", "")) != item_id:
			continue
		var cost := int(e.get("cost", 10))
		if GameState.church_contribution < cost:
			return {"ok": false, "message": "贡献不足（需要 %d）。" % cost}
		if GameState.add_item(item_id, int(e.get("count", 1))) <= 0:
			return {"ok": false, "message": "背包放不下。"}
		GameState.church_contribution -= cost
		EventBus.notify("你用贡献从查尼斯门换出了%s。" % str(GameData.item(item_id).get("name", item_id)), "good")
		return {"ok": true}
	return {"ok": false, "message": "没有这件物品。"}


static func _rep_faction(cid: String) -> String:
	var deity := str(church(cid).get("deity", "黑夜女神"))
	match deity:
		"风暴之主": return "faction_church_storm"
		"蒸汽与机械之神": return "faction_machinery"
		"大地母神": return "faction_church_earth"
		"知识与智慧之神": return "faction_church_knowledge"
		"永恒烈阳": return "faction_church_sun"
		"战神": return "faction_church_war"
	return "faction_church_night"


static func player_mods() -> Dictionary:
	## 部门与职阶带来的常驻属性加成（加入不同教会非凡队伍有真实差别）
	var out := {"atk_pct": 0.0, "def_pct": 0.0, "hp_pct": 0.0, "spirit_pct": 0.0, "sanity_pct": 0.0, "speed_pct": 0.0}
	if GameState.church_id == "":
		return out
	match str(GameState.church_dept):
		"nighthawk":
			out["spirit_pct"] += 0.08
			out["sanity_pct"] += 0.06
		"punisher":
			out["atk_pct"] += 0.08
		"mechanical":
			out["def_pct"] += 0.08
			out["speed_pct"] += 0.04
		"earth_blessed":
			out["hp_pct"] += 0.09
			out["sanity_pct"] += 0.04
		"tower_scholar":
			out["spirit_pct"] += 0.06
			out["speed_pct"] += 0.05
		"sun_clergy":
			out["atk_pct"] += 0.05
			out["hp_pct"] += 0.05
		"war_guard":
			out["atk_pct"] += 0.06
			out["def_pct"] += 0.06
	out["atk_pct"] = float(out["atk_pct"]) + float(GameState.church_rank) * 0.02
	out["hp_pct"] = float(out["hp_pct"]) + float(GameState.church_rank) * 0.015
	return out
