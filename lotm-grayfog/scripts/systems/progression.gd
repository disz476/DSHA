class_name Progression
extends RefCounted
## 晋升体系：魔药调配 / 服用 / 扮演消化 / 仪式 / 晋升判定。
## 所有判定都返回结构化结果，UI 只负责展示，不重复写规则。

const ACTING_SCALE := 4.0


static func current_sequence() -> Dictionary:
	if GameState.pathway_id == "":
		return {}
	return GameData.sequence(GameState.pathway_id, GameState.sequence)


static func potion_recipe(pid: String, seq: int) -> Dictionary:
	for rid in GameData.recipes.keys():
		var r: Dictionary = GameData.recipes[rid]
		if str(r.get("type", "")) == "potion" and str(r.get("pathway", "")) == pid and int(r.get("seq", -1)) == seq:
			return r
	return {}


static func recipe_for_next() -> Dictionary:
	if GameState.pathway_id == "":
		return {}
	var target := GameState.sequence - 1 if GameState.is_beyonder() else 9
	if target < 0:
		return {}
	return potion_recipe(GameState.pathway_id, target)


## ---------------------------------------------------------------- 材料鉴定与替代

static var _item_pathway_cache: Dictionary = {}


static func _item_pathway(iid: String) -> String:
	if _item_pathway_cache.is_empty():
		for rid in GameData.recipes.keys():
			var r: Dictionary = GameData.recipes[rid]
			if str(r.get("type", "")) != "potion":
				continue
			for ing in r.get("ingredients", []):
				var key := str(ing.get("id", ""))
				if not _item_pathway_cache.has(key):
					_item_pathway_cache[key] = str(r.get("pathway", ""))
	return str(_item_pathway_cache.get(iid, ""))


static func unidentified_materials() -> Array:
	var out: Array = []
	for slot in GameState.inventory.list():
		var iid := str(slot.get("id", ""))
		var it: Dictionary = GameData.item(iid)
		if not bool(it.get("identifiable", false)):
			continue
		if GameState.is_identified(iid):
			continue
		out.append({"id": iid, "name": str(it.get("name", iid)),
			"count": int(slot.get("count", 1)), "grade": int(it.get("grade", 1)),
			"desc": str(it.get("desc", ""))})
	return out


## 鉴定一份材料：消耗 3 点灵力与 10 分钟，成功率随智力上升、材料等级下降。
static func identify(item_id: String) -> Dictionary:
	var it: Dictionary = GameData.item(item_id)
	if it.is_empty():
		return {"ok": false, "message": "没有这种材料。"}
	if not bool(it.get("identifiable", false)):
		return {"ok": true, "message": "「%s」不需要鉴定。" % str(it.get("name", item_id))}
	if GameState.is_identified(item_id):
		return {"ok": true, "message": "你早就认得「%s」了。" % str(it.get("name", item_id))}
	if not GameState.has_item(item_id, 1):
		return {"ok": false, "message": "背包里没有这种材料。"}
	if GameState.spirit < 3.0:
		return {"ok": false, "message": "灵力不足（需要 3 点）。"}
	GameState.spirit -= 3.0
	WorldClock.advance_minutes(10)
	var grade := int(it.get("grade", it.get("rarity", 1)))
	var chance: float = clampf(0.55 + float(GameState.attrs.get("int", 5)) * 0.04
		- float(grade) * 0.03, 0.2, 0.95)
	register_acting("study", 0.5)
	if randf() <= chance:
		GameState.mark_identified(item_id)
		EventBus.notify("鉴定成功：%s" % str(it.get("name", item_id)), "good")
		return {"ok": true, "message": "你辨认出这是「%s」。%s" % [
			str(it.get("name", item_id)), str(it.get("desc", ""))]}
	GameState.add_madness(1.0)
	return {"ok": false, "message": "你盯着它看了十分钟，只看出它不该被这样盯着看。"}


## 找一份「同途径、等级相近」的已鉴定材料作为替代品。
static func substitute_for(item_id: String) -> String:
	var it: Dictionary = GameData.item(item_id)
	if it.is_empty():
		return ""
	var base_path := _item_pathway(item_id)
	var grade := int(it.get("grade", it.get("rarity", 1)))
	var cands: Array = []
	for iid in GameData.items.keys():
		if iid == item_id:
			continue
		var c: Dictionary = GameData.items[iid]
		if str(c.get("category", "")) != str(it.get("category", "")):
			continue
		if base_path != "" and _item_pathway(iid) != base_path:
			continue
		var g := int(c.get("grade", c.get("rarity", 1)))
		if absi(g - grade) > 1:
			continue
		if GameState.inventory.count_of(iid) <= 0:
			continue
		if not GameState.is_identified(iid):
			continue
		cands.append(iid)
	cands.sort()
	return str(cands[0]) if not cands.is_empty() else ""


## 配料计划：优先用原配方材料，缺口用替代材料补齐；未鉴定的材料视为不可用。
static func plan_ingredients(recipe: Dictionary) -> Array:
	var plan: Array = []
	for ing in recipe.get("ingredients", []):
		var iid := str(ing.get("id", ""))
		var need := int(ing.get("count", 1))
		var name := str(GameData.item(iid).get("name", iid))
		var have := GameState.inventory.count_of(iid)
		var identified := GameState.is_identified(iid)
		var usable := have if identified else 0
		var exact := mini(usable, need)
		var remaining := need - exact
		var sub_id := ""
		if remaining > 0 and str(recipe.get("canon_status", "")) != "official":
			sub_id = substitute_for(iid)
		var entry := {
			"id": iid, "name": name, "need": need, "have": have,
			"identified": identified, "exact": exact,
			"sub_id": sub_id, "sub_count": remaining if sub_id != "" else 0,
			"ok": remaining == 0 or sub_id != "",
			"reason": "",
		}
		if not entry["ok"]:
			if have > 0 and not identified:
				entry["reason"] = "未鉴定"
			else:
				entry["reason"] = "不足且无可替代"
		plan.append(entry)
	return plan


static func missing_ingredients(recipe: Dictionary) -> Array:
	var out: Array = []
	for e in plan_ingredients(recipe):
		if bool(e["ok"]):
			continue
		out.append({"id": e["id"], "need": e["need"], "have": e["have"],
			"name": e["name"], "reason": e["reason"],
			"unidentified": e["have"] > 0 and not bool(e["identified"])})
	return out


static func brew(recipe_id: String) -> Dictionary:
	var recipe: Dictionary = GameData.recipes.get(recipe_id, {})
	if recipe.is_empty():
		return {"ok": false, "message": "没有这份配方。"}
	if recipe_id not in GameState.known_recipes:
		return {"ok": false, "message": "你还没有掌握这份配方。"}
	if str(recipe.get("canon_status", "official")) != "official":
		return {"ok": false, "message": "原著未公开这份完整配方，不能用通用材料虚构调配。请寻找亵渎之牌、组织情报或成品魔药。"}
	var plan := plan_ingredients(recipe)
	var missing: Array = []
	for e in plan:
		if not bool(e["ok"]):
			var why := "未鉴定" if e["reason"] == "未鉴定" else "缺口 %d" % (int(e["need"]) - int(e["exact"]))
			missing.append("%s(%s)" % [str(e["name"]), why])
	if not missing.is_empty():
		return {"ok": false, "message": "材料不足：" + "，".join(missing) + "。未鉴定的材料不能下锅，可在本页先鉴定。"}
	var subs := 0
	for e in plan:
		if int(e["sub_count"]) > 0:
			subs += 1
	var difficulty := float(recipe.get("difficulty", 10))
	var chance: float = clampf(0.45 + float(GameState.attrs.get("int", 5)) * 0.03
		+ GameState.digestion * 0.002 - difficulty * 0.018, 0.15, 0.95)
	if GameState.sanity < 30.0:
		chance -= 0.15
	chance -= 0.08 * float(subs)
	for e in plan:
		if int(e["exact"]) > 0:
			GameState.remove_item(str(e["id"]), int(e["exact"]))
		if int(e["sub_count"]) > 0:
			GameState.remove_item(str(e["sub_id"]), int(e["sub_count"]))
	register_acting("craft", 1.0)
	if randf() <= chance:
		var q := clampf(0.7 + randf() * 0.5 - 0.05 * float(subs), 0.5, 1.2)
		GameState.add_item(str(recipe.get("output", "")), int(recipe.get("output_count", 1)))
		GameState.stats_counters["potions"] = int(GameState.stats_counters.get("potions", 0)) + 1
		EventBus.potion_built.emit({"ok": true, "quality": q})
		return {"ok": true, "message": "魔药成型了。品质 %.2f。" % q, "quality": q,
			"potion": str(recipe.get("output", ""))}
	GameState.add_madness(4.0)
	GameState.change_sanity(-5.0)
	EventBus.potion_built.emit({"ok": false})
	return {"ok": false, "message": "调配失败。锅底留下一层灰，你听见有人在笑。"}


static func drink(potion_item_id: String) -> Dictionary:
	var it: Dictionary = GameData.item(potion_item_id)
	if it.is_empty() or not it.has("potion"):
		return {"ok": false, "message": "这不是魔药。"}
	if not GameState.has_item(potion_item_id, 1):
		return {"ok": false, "message": "你手上没有这瓶魔药。"}
	var p: Dictionary = it["potion"]
	var pid := str(p.get("pathway", ""))
	var target_seq := int(p.get("seq", 9))
	GameState.remove_item(potion_item_id, 1)
	EventBus.potion_drunk.emit(potion_item_id)
	QuestSystem.on_action("drink_potion")
	if not GameState.is_beyonder():
		GameState.set_sequence(pid, target_seq)
		GameState.digestion = 0.0
		GameState.change_sanity(-8.0)
		Progression.register_acting("ritual", 3.0)
		return {"ok": true, "message": "你成为了「%s」。药液在胃里烧，像一条活着的蛇。"
			% GameData.sequence_name(pid, target_seq), "became": true}
	if pid != GameState.pathway_id:
		var adjacent := GameData.adjacent_pathways(GameState.pathway_id)
		var short_pid := str(GameData.pathway(pid).get("short", ""))
		if short_pid in adjacent and GameState.sequence >= 7:
			GameState.add_madness(12.0)
			return {"ok": false, "message": "相邻途径的魔药在体内冲突。你需要一场「途径转换」仪式，而不是直接喝下去。",
				"adjacent": true}
		GameState.add_madness(25.0)
		GameState.change_sanity(-20.0)
		return {"ok": false, "message": "这不是你的途径。魔药在你体内寻找出口，你几乎失控。"}
	if target_seq != GameState.sequence - 1:
		GameState.add_madness(15.0)
		GameState.change_sanity(-10.0)
		return {"ok": false, "message": "这一瓶对应的不是你下一级序列。强行喝下去只会污染你的特性。"}
	if GameState.digestion < 99.0:
		GameState.add_madness(10.0)
		GameState.change_sanity(-8.0)
		return {"ok": false, "message": "你的上一份魔药还没有消化完（%.1f%%）。现在喝下去，等于把两层序列一起吞。" % GameState.digestion}
	return {"ok": true, "message": "你已经服下了更高序列的魔药。现在，完成晋升仪式。", "pending": true}


static func advancement_sequence() -> Dictionary:
	if GameState.pathway_id == "" or GameState.sequence <= 0:
		return {}
	var raw: Variant = GameData.sequence(GameState.pathway_id, GameState.sequence - 1)
	return raw if raw is Dictionary else {}


static func ritual_required() -> bool:
	# 官方设定：序列 1～5 的仪式用于稳定状态、可以替代；序列 0 必须举行成神仪式。
	var s := advancement_sequence()
	if s.is_empty():
		return false
	var r: Variant = s.get("ritual", null)
	return GameState.sequence - 1 == 0 and r is Dictionary and bool(r.get("required", true))


static func ritual_done() -> bool:
	var target := maxi(0, GameState.sequence - 1)
	return bool(GameState.flags.get("ritual_done_%s_%d" % [GameState.pathway_id, target], false))


static func perform_ritual() -> Dictionary:
	var s := advancement_sequence()
	if s.is_empty():
		return {"ok": false, "message": "你还不是非凡者，或已经没有下一序列。"}
	var r: Variant = s.get("ritual", null)
	if not (r is Dictionary):
		return {"ok": false, "message": "原著未公开下一序列的具体仪式；可用其他稳定状态的方法晋升。"}
	var steps: Array = r.get("steps", [])
	var items: Array = r.get("items", [])
	var missing: Array = []
	for it_name in items:
		for iid in GameData.items.keys():
			if str(GameData.items[iid].get("name", "")) == str(it_name):
				if not GameState.has_item(iid, 1):
					missing.append(str(it_name))
				break
	if not missing.is_empty():
		return {"ok": false, "message": "仪式缺少：" + ", ".join(missing)}
	if GameState.sanity < 25.0:
		return {"ok": false, "message": "你的精神状态不足以主持仪式（理智 %.0f）。" % GameState.sanity}
	var chance: float = clampf(0.55 + GameState.digestion * 0.004 + float(GameState.attrs.get("will", 5)) * 0.02 - GameState.madness * 0.004, 0.1, 0.95)
	GameState.add_madness(8.0)
	GameState.stats_counters["rituals"] = int(GameState.stats_counters.get("rituals", 0)) + 1
	if randf() <= chance:
		var target := maxi(0, GameState.sequence - 1)
		GameState.flags["ritual_done_%s_%d" % [GameState.pathway_id, target]] = true
		GameState.flags["ritual_steps"] = steps
		Progression.register_acting("ritual", 4.0)
		return {"ok": true, "message": "仪式完成。你听见了「%s」的回音。" % str(r.get("name", "仪式"))}
	GameState.change_sanity(-15.0)
	GameState.add_madness(12.0)
	return {"ok": false, "message": "仪式失败。灰雾里有什么东西替你回答了。"}


static func can_advance() -> Dictionary:
	var reasons: Array = []
	var ok := true
	if not GameState.is_beyonder():
		reasons.append("你还不是非凡者：先服下一瓶序列 9 魔药。")
		ok = false
	if GameState.digestion < 100.0:
		reasons.append("消化进度不足（%.1f%% / 100%%）。" % GameState.digestion)
		ok = false
	if ritual_required() and not ritual_done():
		reasons.append("尚未完成本序列的晋升仪式。")
		ok = false
	var next_seq := GameState.sequence - 1
	if next_seq < 0:
		reasons.append("你已经在序列 0。")
		ok = false
	else:
		var potion_id := "potion_%s_s%d" % [str(GameData.pathway(GameState.pathway_id).get("short", "")), next_seq]
		if not GameState.has_item(potion_id, 1):
			reasons.append("缺少下一序列的魔药（%s）。" % str(GameData.item(potion_id).get("name", potion_id)))
			ok = false
	if next_seq == 0 and not GameState.owns_uniqueness(GameState.pathway_id):
		reasons.append("缺少本途径的唯一性：晋升序列 0 必须掌握「%s」。" % str(
			GameData.pathway(GameState.pathway_id).get("uniqueness", {}).get("name", "唯一性")))
		ok = false
	if GameState.sanity < 30.0:
		reasons.append("理智过低，强行晋升会失控。")
		ok = false
	if GameState.madness > 60.0:
		reasons.append("疯狂累积过高。")
		ok = false
	return {"ok": ok, "reasons": reasons}


static func advance() -> Dictionary:
	var check := can_advance()
	if not check["ok"]:
		return {"ok": false, "message": "现在还不能晋升。", "reasons": check["reasons"]}
	var next_seq := GameState.sequence - 1
	var potion_id := "potion_%s_s%d" % [str(GameData.pathway(GameState.pathway_id).get("short", "")), next_seq]
	GameState.remove_item(potion_id, 1)
	var risk: float = clampf(0.08 + GameState.madness * 0.006 + (100.0 - GameState.sanity) * 0.004, 0.05, 0.6)
	if GameState.sequence <= 3:
		risk += 0.1
	if randf() < risk:
		GameState.add_madness(30.0)
		GameState.change_sanity(-25.0)
		EventBus.lost_control.emit("晋升失败：特性在你体内翻涌")
		return {"ok": false, "message": "晋升失败。你在镜子里看见了一张不属于自己的脸。",
			"lost_control": true}
	var old_seq := GameState.sequence
	GameState.set_sequence(GameState.pathway_id, next_seq)
	GameState.flags.erase("ritual_done_%s_%d" % [GameState.pathway_id, maxi(0, old_seq - 1)])
	GameState.change_sanity(-5.0)
	if GameState.solo_mode:
		GameState.gain_free_points(5)
	var nm := GameData.sequence_name(GameState.pathway_id, next_seq)
	EventBus.level_up_text.emit("序列 %d · %s" % [next_seq, nm])
	return {"ok": true, "message": "你成为了「%s」。" % nm, "sequence": next_seq}


# ------------------------------------------------------------------ 扮演

static func acting_rules() -> Array:
	var s := current_sequence()
	if s.is_empty():
		return []
	return s.get("acting", {}).get("rules", [])


static func acting_cap() -> float:
	var s := current_sequence()
	if s.is_empty():
		return 10.0
	return float(s.get("acting", {}).get("daily_cap", 12.0))


static func _roll_day_if_needed() -> void:
	var today := int(WorldClock.total_minutes / 1440)
	if int(GameState.flags.get("acting_day", -1)) != today:
		GameState.flags["acting_day"] = today
		GameState.flags["acting_today"] = 0.0


static func register_acting(tag: String, weight: float = 1.0) -> float:
	"""玩家做了一件符合当前序列「扮演」的事：按权重累积消化进度。"""
	if not GameState.is_beyonder() or GameState.digestion >= 100.0:
		return 0.0
	_roll_day_if_needed()
	var rules := acting_rules()
	var matched := 0.0
	var rule_desc := ""
	for r in rules:
		if str(r.get("tag", "")) == tag:
			matched = float(r.get("weight", 1.0))
			rule_desc = str(r.get("desc", ""))
			break
	if matched <= 0.0:
		return 0.0
	var used := float(GameState.flags.get("acting_today", 0.0))
	var cap := acting_cap()
	if used >= cap:
		return 0.0
	var gain: float = minf(matched * weight * ACTING_SCALE, cap - used)
	GameState.flags["acting_today"] = used + gain
	GameState.add_digestion(gain)
	EventBus.acting_logged.emit("扮演：%s（+%.1f 消化）" % [rule_desc if rule_desc != "" else tag, gain], gain)
	return gain


static func digestion_status() -> String:
	if not GameState.is_beyonder():
		return "凡人"
	if GameState.digestion >= 100.0:
		return "完全消化 · 可以尝试晋升"
	if GameState.digestion >= 60.0:
		return "大部分消化 · 魔药仍在低语"
	if GameState.digestion >= 30.0:
		return "部分消化 · 偶尔听见不属于自己的念头"
	return "几乎未消化 · 魔药在胃里翻动"
