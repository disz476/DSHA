class_name QuestSystem
extends RefCounted
## 任务系统：接取、阶段推进、交付。状态存在 GameState.quest_state，可随存档持久化。

const KILL_ALIAS := {
	"enemy_lost_control": ["mad_beyonder", "grey_fog_spawn"],
	"undead": ["docker_ghoul", "blood_servant"],
	"cultist": ["cultist"],
}


static func state_of(qid: String) -> Dictionary:
	if not GameState.quest_state.has(qid):
		GameState.quest_state[qid] = {"status": "none", "stage": 0, "progress": 0, "accepted_day": 0}
	return GameState.quest_state[qid]


static func is_active(qid: String) -> bool:
	return str(state_of(qid).get("status", "none")) == "active"


static func accept(qid: String) -> bool:
	var q: Dictionary = GameData.quest(qid)
	if q.is_empty():
		return false
	var st := state_of(qid)
	if str(st.get("status", "none")) != "none":
		return false
	st["status"] = "active"
	st["stage"] = 0
	st["progress"] = 0
	st["accepted_day"] = int(WorldClock.total_minutes / 1440)
	GameState.quest_state[qid] = st
	EventBus.quest_accepted.emit(qid)
	EventBus.notify("接受委托：%s" % str(q.get("name", qid)), "quest")
	_progress_passive(qid)
	return true


static func ensure_main_started() -> void:
	if GameState.quest_state.is_empty():
		accept("quest_main_01")


static func ensure_progress_chain() -> void:
	var guard := 0
	for qid in GameData.quests.keys():
		if str(GameData.quest(str(qid)).get("type", "")) != "main":
			continue
		guard += 1
		if guard > 40:
			break
		var st := state_of(qid)
		if str(st.get("status", "none")) != "claimed":
			continue
		var nxt := str(GameData.quest(qid).get("next", ""))
		if nxt != "" and GameData.quest(nxt).size() > 0 and str(state_of(nxt).get("status", "none")) == "none":
			accept(nxt)


static func active_quests() -> Array:
	var out: Array = []
	for qid in GameState.quest_state.keys():
		if str(GameState.quest_state[qid].get("status", "")) == "active":
			out.append(qid)
	out.sort()
	return out


static func tracked() -> Dictionary:
	var act := active_quests()
	if act.is_empty():
		return {}
	var qid := str(act[0])
	var q: Dictionary = GameData.quest(qid)
	var st: Dictionary = state_of(qid)
	var stages: Array = q.get("stages", [])
	var idx := int(st.get("stage", 0))
	var objective: Dictionary = {}
	if idx < stages.size():
		objective = stages[idx].get("objective", {})
	return {
		"id": qid, "name": str(q.get("name", qid)), "desc": str(q.get("desc", "")),
		"stage": idx, "stages": stages.size(), "objective": objective,
		"progress": int(st.get("progress", 0)),
		"stage_desc": str(stages[idx].get("desc", "")) if idx < stages.size() else "",
		"status": str(st.get("status", "")),
	}


static func _objective(qid: String) -> Dictionary:
	var q: Dictionary = GameData.quest(qid)
	var st := state_of(qid)
	var stages: Array = q.get("stages", [])
	var idx := int(st.get("stage", 0))
	if idx >= stages.size():
		return {}
	return stages[idx].get("objective", {})


static func _bump(qid: String, amount: int = 1) -> void:
	var st := state_of(qid)
	var obj := _objective(qid)
	if obj.is_empty():
		return
	var need := int(obj.get("count", 1))
	st["progress"] = int(st.get("progress", 0)) + amount
	var done := int(st["progress"]) >= need
	GameState.quest_state[qid] = st
	EventBus.quest_updated.emit(qid, int(st.get("stage", 0)))
	if done:
		_advance_stage(qid)


static func _advance_stage(qid: String) -> void:
	var q: Dictionary = GameData.quest(qid)
	var st := state_of(qid)
	var stages: Array = q.get("stages", [])
	var next := int(st.get("stage", 0)) + 1
	st["stage"] = next
	st["progress"] = 0
	if next >= stages.size():
		st["status"] = "completed"
		GameState.quest_state[qid] = st
		EventBus.quest_completed.emit(qid)
		EventBus.notify("委托完成：%s。回到据点交付。" % str(q.get("name", qid)), "quest")
	else:
		GameState.quest_state[qid] = st
		EventBus.notify("任务推进：%s" % str(stages[next].get("desc", "")), "quest")
		_progress_passive(qid)


static func claim(qid: String) -> Dictionary:
	var q: Dictionary = GameData.quest(qid)
	var st := state_of(qid)
	if str(st.get("status", "")) != "completed":
		return {"ok": false, "message": "这个委托还没有完成。"}
	var rewards: Dictionary = q.get("rewards", {})
	var money := int(rewards.get("money", 0))
	GameState.money += money
	for it in rewards.get("items", []):
		GameState.add_item(str(it.get("id", "")), int(it.get("count", 1)))
	for l in rewards.get("lore", []):
		GameState.learn_lore(str(l))
	st["status"] = "claimed"
	GameState.quest_state[qid] = st
	GameState.add_reputation("faction_police", 5.0)
	if str(q.get("church", "")) != "":
		if GameState.church_id == str(q.get("church", "")):
			ChurchSystem.add_contribution(8 + int(rewards.get("rep", 0)))
		GameState.add_reputation("church_night", 3.0)
	EventBus.notify("委托交付：%s（+%d 便士）" % [str(q.get("name", qid)), money], "good")
	var nxt := str(q.get("next", ""))
	if nxt != "" and not GameData.quest(nxt).is_empty():
		accept(nxt)
	return {"ok": true, "money": money}


static func on_kill(enemy) -> void:
	SecretOrgSystem.on_kill(enemy)
	for qid in active_quests():
		var obj := _objective(qid)
		if str(obj.get("type", "")) != "kill":
			continue
		var target := str(obj.get("target", "any"))
		var tid: String = ""
		var ctype: String = ""
		if enemy != null and enemy.get("template_id") != null:
			tid = str(enemy.get("template_id"))
		if enemy != null and enemy.get("creature_type") != null:
			ctype = str(enemy.get("creature_type"))
		var matched := false
		if target == "any" or target == "":
			matched = true
		elif target == ctype:
			matched = true
		elif target == tid:
			matched = true
		elif KILL_ALIAS.has(target) and tid in KILL_ALIAS[target]:
			matched = true
		elif target.begins_with("enemy_") and tid.find(target.substr(6)) >= 0:
			matched = true
		if matched:
			_bump(qid, 1)


static func on_interact(poi_id: String) -> void:
	for qid in active_quests():
		var obj := _objective(qid)
		if str(obj.get("type", "")) != "interact":
			continue
		var target := str(obj.get("target", ""))
		if target == poi_id:
			_bump(qid, 1)
		elif target == "anomaly" and poi_id != "":
			_bump(qid, 1)


static func on_action(action: String) -> void:
	GameState.stats_counters["action_%s" % action] = int(GameState.stats_counters.get("action_%s" % action, 0)) + 1
	for qid in active_quests():
		var obj := _objective(qid)
		if str(obj.get("type", "")) == "action" and str(obj.get("target", "")) == action:
			_bump(qid, 1)


static func on_talk(npc_id: String) -> void:
	for qid in active_quests():
		var obj := _objective(qid)
		if str(obj.get("type", "")) == "talk" and str(obj.get("target", "")) == npc_id:
			_bump(qid, 1)


static func on_zone(zone_id: String, zone_name: String) -> void:
	for qid in active_quests():
		var obj := _objective(qid)
		if str(obj.get("type", "")) != "zone":
			continue
		var target := str(obj.get("target", ""))
		if zone_id.find(target) >= 0 or zone_name.find(target) >= 0:
			_bump(qid, 1)


static func refresh_passive() -> void:
	for qid in active_quests():
		_progress_passive(str(qid))


static func _progress_passive(qid: String) -> void:
	for i in range(4):
		var obj := _objective(qid)
		if obj.is_empty():
			return
		var t := str(obj.get("type", ""))
		var need := int(obj.get("count", 1))
		var have := 0
		match t:
			"collect_tag":
				for id in GameState.inventory.list():
					var it: Dictionary = GameData.item(str(id.get("id", "")))
					if str(obj.get("target", "")) in it.get("tags", []):
						have += int(id.get("count", 0))
			"digestion":
				have = int(GameState.digestion)
			"money":
				have = GameState.money
			"return":
				if str(GameState.active_zone).find(str(obj.get("target", ""))) >= 0:
					have = need
			"sefirah":
				have = int(GameState.flags.get("sefirah_claimed", {}).size())
			"uniqueness":
				have = int(GameState.uniqueness.size())
			_:
				return
		if have >= need:
			_advance_stage(qid)
		else:
			return


static func on_hour(_hour: int) -> void:
	for qid in active_quests():
		_progress_passive(qid)


static func available_in_region(region_id: String) -> Array:
	var out: Array = []
	for qid in GameData.quests.keys():
		var q: Dictionary = GameData.quest(qid)
		if str(q.get("type", "")) == "main":
			continue
		if str(q.get("region", "")) != region_id:
			continue
		if str(state_of(qid).get("status", "none")) == "none":
			out.append(qid)
	out.sort()
	return out


static func refresh_passives() -> void:
	for qid in active_quests():
		_progress_passive(qid)
