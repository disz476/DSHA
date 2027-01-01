extends Node
## 战利品掉落与 Roll 点分配系统：
## - 普通怪掉可拾取的发光战利品包裹；背包满了不再凭空吞装备（落进地上包裹可再捡）。
## - 首领/精英掉落进入战利品分配池：「需求 / 贪婪 / 放弃」规则（需求优先于贪婪，同规则比 1d100 点数，公开所有队友点数）。
## - 单机与 AI 队友共同 Roll；联机由房主权威记点与裁决归属，广播结果后只有赢家的客户端真正入包，且用 loot_uid 去重防刷。

signal queue_changed()
signal roll_finished(result: Dictionary)

const BOSS_POOL_ITEMS := [
	"gear_8dac86f286", "gear_3e6d4ca935", "gear_042fe74835", "gear_80b36aac8a",
	"gear_rifle_lee", "gear_shotgun_double", "gear_cane_sword", "gear_silver_rapier",
	"gear_hunter_axe", "gear_warhammer", "gear_445fb562e1", "gear_c9261dd71f",
	"gear_d6119b812b", "gear_059208c8bb", "gear_a17b45aebd", "gear_ring_focus",
	"tal_sleep", "tal_soul", "tal_dream", "tal_sunfire", "tal_purify",
	"artifact_fragment", "mat_divinity_shard", "item_a823ba1536", "item_3694640b09",
	"item_b3d3a48929", "item_f9bebd1124",
]

var queue: Array = []
var active_card: Dictionary = {}
var history: Array = []

# 联机状态（仅房主维护 _net_choices）
var _net_choices: Dictionary = {}  # uid -> {peer_id: mode}
var _net_rolls: Dictionary = {}    # uid -> {peer_id: roll}
var _net_meta: Dictionary = {}     # uid -> {item_id, count, source}


# ------------------------------------------------------------------ 地上战利品包裹（真实场景物件）

func spawn_ground_items(world, pos: Vector2, items: Dictionary, label_text: String = "战利品包裹") -> Object:
	if world == null:
		return null
	var clean: Dictionary = {}
	for k in items.keys():
		var iid := str(k)
		var cnt := int(items[k])
		if cnt > 0 and not GameData.item(iid).is_empty():
			clean[iid] = int(clean.get(iid, 0)) + cnt
	if clean.is_empty():
		return null
	var safe_pos: Vector2 = pos
	if world.has_method("is_walkable") and not world.is_walkable(safe_pos) and world.has_method("_free_spot_near"):
		safe_pos = world._free_spot_near(pos)
	var oid := "ground_loot_%d_%d" % [int(Time.get_ticks_usec() % 100000000), randi_range(0, 999)]
	var obj = world._add_object("poi", oid, label_text, safe_pos, {"action": "ground_loot", "poi": {"items": clean}})
	if obj != null:
		obj.set_meta("ground_loot", true)
		obj.z_index = 2
	return obj


func pickup_ground_items(obj, world) -> Dictionary:
	if obj == null or not is_instance_valid(obj):
		return {"ok": false, "message": "包裹已经不在了。"}
	var poi: Dictionary = obj.data.get("poi", {})
	var items: Dictionary = (poi.get("items", {}) as Dictionary).duplicate(true)
	var gained: Array = []
	var remain: Dictionary = {}
	for k in items.keys():
		var iid := str(k)
		var cnt := int(items[k])
		var added := GameState.add_item(iid, cnt)
		if added > 0:
			var nm := str(GameData.item(iid).get("name", iid))
			gained.append("%s ×%d" % [nm, added])
		if cnt - added > 0:
			remain[iid] = cnt - added
	if remain.is_empty():
		if world != null:
			world.objects.erase(obj)
		obj.queue_free()
	else:
		poi["items"] = remain
		obj.data["poi"] = poi
	Sfx.play("pickup", 0.9)
	var msg := "拾取战利品：" + "、".join(gained) if not gained.is_empty() else "背包已满，一件也没塞进去。清理背包后再来捡吧！"
	if world != null and is_instance_valid(world.player):
		if not gained.is_empty():
			world.float_text(world.player.position + Vector2(0, -32), "拾取 %s" % ("、".join(gained).substr(0, 22)), Color(0.95, 0.85, 0.45), 14)
		world.notify(msg, "loot" if not gained.is_empty() else "warn")
	EventBus.inventory_changed.emit()
	return {"ok": not gained.is_empty(), "gained": gained, "message": msg, "remaining": remain}


# ------------------------------------------------------------------ 击杀掉落增强（挂钩在 world 击杀结算）

func on_enemy_loot(world, e) -> void:
	if world == null or e == null or not is_instance_valid(e):
		return
	var tid := str(e.template_id)
	var pos: Vector2 = e.position
	if bool(e.is_boss):
		# 首领掉 2~3 件高价值装备/物资进 Roll 分配池，同时掉一只地面战利品宝箱
		var count := 3 if float(e.get("tier") if "tier" in e else 1) >= 6 else 2
		var picks: Array = []
		var used: Dictionary = {}
		var tries := 0
		while picks.size() < count and tries < 40:
			tries += 1
			var iid: String = BOSS_POOL_ITEMS[randi_range(0, BOSS_POOL_ITEMS.size() - 1)]
			if used.has(iid) or GameData.item(iid).is_empty():
				continue
			used[iid] = true
			picks.append({"item_id": iid, "count": 1})
		# 首领概率额外掉一件神秘学遗物（非编号非凡物品，小概率）
		if randf() < 0.14:
			for wid in ["artifact_x_brooch", "artifact_x_tinder", "artifact_x_scales", "wpn_biotoxin"]:
				if not GameData.item(wid).is_empty():
					picks.append({"item_id": wid, "count": 1})
					break
		offer_items(picks, str(e.get("display_name") if "display_name" in e else tid))
		spawn_ground_items(world, pos + Vector2(16, 8), {"item_divinity_dummy": 0, "mat_divinity_shard": 1}, "首领秘宝残箱") if not GameData.item("mat_divinity_shard").is_empty() else null
		return

	# 普通怪：约 30% 概率掉地上包裹，按野兽/匪徒/非凡者分类给合理物品
	if randf() > 0.30:
		return
	var bag: Dictionary = {}
	if tid in ["mist_wolf", "moor_hound", "hellhound", "docker_ghoul", "blood_servant"]:
		bag = _pick_n({"mat_mutton": [1, 2], "mat_egg": [1, 1], "food_bread_white": [0, 1], "mat_book": [0, 1]}, 2)
		if randf() < 0.35:
			bag["artifact_fragment"] = 1
	elif tid in ["cultist", "cult_zealot", "mad_beyonder", "wraith", "dark_wraith", "blood_earl"]:
		bag = _pick_n({"item_a823ba1536": [1, 1], "item_b3d3a48929": [1, 1], "artifact_fragment": [1, 1], "mat_divinity_shard": [1, 1], "item_7c654634e1": [1, 1]}, 2)
	else:
		bag = _pick_n({"item_3694640b09": [1, 2], "food_ration": [1, 1], "food_tea": [1, 1], "food_pie": [1, 1], "item_4220d8b40b": [1, 1]}, 2)
	if not bag.is_empty():
		var label := "掉落·匪徒行囊" if not (tid in ["mist_wolf", "moor_hound", "hellhound"]) else "掉落·猎获皮袋"
		spawn_ground_items(world, pos + Vector2(randf_range(-14, 14), randf_range(-14, 14)), bag, label)


func _pick_n(table: Dictionary, n: int) -> Dictionary:
	var out: Dictionary = {}
	var keys: Array = table.keys()
	keys.shuffle()
	for i in range(mini(n, keys.size())):
		var iid := str(keys[i])
		if GameData.item(iid).is_empty():
			continue
		var r: Array = table[iid]
		var c := randi_range(int(r[0]), int(r[1]))
		if c > 0:
			out[iid] = c
	return out


# ------------------------------------------------------------------ 战利品分配池（单机与联机统一入口）

func rule_text() -> String:
	return "投骰规则：需求 > 贪婪 > 放弃；同规则比 1~100 点数高者得。全体放弃则随机分给一位未弃权的队员。联机归属与点数全房间实时同步，且每人仅入包一次。"


func local_peer_id() -> int:
	if not Net.active:
		return 1
	return int(multiplayer.get_unique_id())


func has_multi_players() -> bool:
	return Net.active and Net.players.size() > 1


func participants_names() -> Array:
	var names: Array = []
	if has_multi_players():
		for pid in Net.players.keys():
			names.append(str(Net.players[pid].get("name", "旅人")))
	else:
		names.append(GameState.player_name + "（你）")
		for cid in GameState.party:
			names.append(str(CompanionSystem.def(str(cid)).get("name", cid)) + "（队友）")
	return names


func offer_items(entries: Array, source_name: String) -> void:
	var clean: Array = []
	for e in entries:
		var iid := str(e.get("item_id", ""))
		var cnt := int(e.get("count", 1))
		if cnt > 0 and not GameData.item(iid).is_empty():
			clean.append({"item_id": iid, "count": cnt})
	if clean.is_empty():
		return
	if has_multi_players():
		if Net.is_host:
			for c in clean:
				var uid := _make_uid()
				Net.net_offer_loot.rpc(uid, str(c["item_id"]), int(c["count"]), source_name)
				_add_offer_local(uid, str(c["item_id"]), int(c["count"]), source_name)
		else:
			# 客户端请求房主生成权威分配池
			Net.rpc_request_loot_offer.rpc_id(1, JSON.stringify(clean), source_name)
		return
	for c in clean:
		_add_offer_local(_make_uid(), str(c["item_id"]), int(c["count"]), source_name)
	queue_changed.emit()


func _make_uid() -> String:
	return "lt_%d_%d_%d" % [int(Time.get_ticks_usec() % 10000000), randi_range(100, 999), queue.size()]


func _add_offer_local(uid: String, item_id: String, count: int, source_name: String) -> void:
	for q in queue:
		if str(q.get("uid", "")) == uid:
			return
	queue.append({"uid": uid, "item_id": item_id, "count": count, "source": source_name})
	queue_changed.emit()


# 联机房主收到客户端掉落请求时生成池子
func on_host_receive_offer_request(json_items: String, source_name: String) -> void:
	if not Net.is_host:
		return
	var parsed = JSON.parse_string(json_items)
	if typeof(parsed) != TYPE_ARRAY:
		return
	offer_items(parsed, source_name)


func current_item() -> Dictionary:
	if not active_card.is_empty() and str(active_card.get("phase", "")) != "":
		return active_card
	if queue.is_empty():
		return {}
	var nxt: Dictionary = queue.pop_front()
	nxt["phase"] = "choose"
	nxt["rolls"] = []
	nxt["winner_name"] = ""
	nxt["detail"] = ""
	active_card = nxt
	queue_changed.emit()
	return active_card


func peek_item() -> Dictionary:
	if not active_card.is_empty():
		return active_card
	if queue.is_empty():
		return {}
	return {"item_id": str(queue[0].get("item_id", "")), "count": int(queue[0].get("count", 1)), "preview": true, "source": str(queue[0].get("source", ""))}


func choose(mode: String) -> Dictionary:
	if mode not in ["need", "greed", "pass"]:
		return {"ok": false, "message": "无效的投骰方式。"}
	var cur := current_item()
	if cur.is_empty():
		return {"ok": false, "message": "当前没有待分配的战利品。"}
	if str(cur.get("phase", "")) != "choose":
		return {"ok": false, "message": "本次投骰已提交或已完成，请点「下一件」继续。"}
	cur["mode"] = mode
	cur["my_roll"] = randi_range(1, 100)
	var uid := str(cur.get("uid", ""))

	if has_multi_players():
		cur["phase"] = "waiting"
		active_card = cur
		if Net.is_host:
			_net_choices[uid] = _net_choices.get(uid, {})
			_net_rolls[uid] = _net_rolls.get(uid, {})
			_net_meta[uid] = {"item_id": str(cur["item_id"]), "count": int(cur["count"]), "source": str(cur.get("source", ""))}
			_host_record_choice(local_peer_id(), uid, mode)
			_maybe_auto_settle(uid)
		else:
			Net.rpc_submit_loot_choice.rpc_id(1, uid, mode)
		queue_changed.emit()
		return {"ok": true, "waiting": true, "message": "已投骰提交给房主，等待其他队员选择后同步分配结果…"}

	# 单机：与 AI 队友同台比骰
	var rolls: Array = []
	rolls.append({"name": GameState.player_name + "（你）", "mode": mode, "roll": int(cur["my_roll"]), "who": "me", "cid": "", "peer": -1})
	for cid in GameState.party:
		var d := CompanionSystem.def(str(cid))
		var ai_mode := "greed"
		if mode != "pass" and randf() < 0.42:
			ai_mode = "need"
		rolls.append({"name": str(d.get("name", cid)), "mode": ai_mode, "roll": randi_range(1, 100), "who": "npc", "cid": str(cid), "peer": -1})
	var win_idx: int = compute_winner_index(rolls)
	# 如果恰好一个队友都没有且玩家放弃，也会进兜底重 roll 规则
	_finish_local_result(cur, rolls, win_idx)
	return {"ok": true, "waiting": false, "winner": str(cur.get("winner_name", "")), "rolls": cur.get("rolls", [])}


static func compute_winner_index(rolls: Array) -> int:
	# 返回 rolls 下标：优先级 need(2) > greed(1) > pass(0)，同优先级比点数
	var best_idx := 0
	var best_rank := -1
	var best_roll := -1
	for i in range(rolls.size()):
		var m := str(rolls[i].get("mode", "pass"))
		var rank := 2 if m == "need" else (1 if m == "greed" else 0)
		var r := int(rolls[i].get("roll", 0))
		if rank > best_rank or (rank == best_rank and r > best_roll):
			best_rank = rank
			best_roll = r
			best_idx = i
	# 若全体都是 pass（best_rank == 0），随机挑一个中骰子最大的当兜底，物品绝不凭空消失
	return best_idx


func _finish_local_result(cur: Dictionary, rolls: Array, win_idx: int) -> void:
	cur["rolls"] = rolls
	cur["phase"] = "done"
	var winner: Dictionary = rolls[win_idx]
	cur["winner_name"] = str(winner.get("name", "队员"))
	cur["winner_who"] = str(winner.get("who", "npc"))
	var detail_lines: Array = []
	for r in rolls:
		var mtxt := "需求" if str(r.get("mode", "")) == "need" else ("贪婪" if str(r.get("mode", "")) == "greed" else "放弃")
		detail_lines.append("%s：%s（%d 点）" % [str(r.get("name", "?")), mtxt, int(r.get("roll", 0))])
	cur["detail"] = "\n".join(detail_lines)
	var iid := str(cur.get("item_id", ""))
	var cnt := int(cur.get("count", 1))
	var item_name := str(GameData.item(iid).get("name", iid))
	if str(winner.get("who", "")) == "me":
		_award_item_to_me(iid, cnt)
		cur["winner_is_me"] = true
		Sfx.play("levelup", 0.85)
		Sfx.haptic("good")
	else:
		cur["winner_is_me"] = false
		if str(winner.get("who", "")) == "npc" and str(winner.get("cid", "")) != "":
			var cid := str(winner.get("cid", ""))
			CompanionSystem.add_affinity(cid, 2)
			# 队友把装备换成的材料与你分享：返还估值 20% 的现金或粉尘
			var rebate: int = maxi(8, int(shop_value_of(iid) * cnt * 0.2))
			GameState.dust += 2
			GameState.money += rebate
			cur["detail"] += "\n（队友收下了装备，回赠你 %d 便士材料补贴与 2 份灵性粉尘，好感 +2）" % rebate
		Sfx.play("confirm", 0.7)
	history.append({"item_id": iid, "winner": str(cur["winner_name"]), "uid": str(cur.get("uid", ""))})
	while history.size() > 30:
		history.pop_front()
	active_card = cur
	queue_changed.emit()
	roll_finished.emit(cur)


func shop_value_of(iid: String) -> int:
	var it: Dictionary = GameData.item(iid)
	return maxi(10, int(it.get("price", it.get("value", 80))))


func _award_item_to_me(iid: String, cnt: int) -> void:
	var uid := str(active_card.get("uid", "")) if not active_card.is_empty() else ""
	_award_once_by_uid(uid, iid, cnt)


func _award_once_by_uid(uid: String, iid: String, cnt: int) -> void:
	if not GameState.flags.has("roll_awarded_uids"):
		GameState.flags["roll_awarded_uids"] = {}
	var claimed: Dictionary = GameState.flags["roll_awarded_uids"]
	if uid != "" and claimed.has(uid):
		return
	if uid != "":
		claimed[uid] = true
		if claimed.size() > 300:
			var k0: String = str(claimed.keys()[0])
			claimed.erase(k0)
	GameState.flags["roll_awarded_uids"] = claimed
	var added := GameState.add_item(iid, cnt)
	var left := cnt - added
	var wname := str(GameData.item(iid).get("name", iid))
	if left > 0:
		var scene = Engine.get_main_loop().current_scene
		if scene != null and "world" in scene and scene.world != null:
			spawn_ground_items(scene.world, scene.world.player.position + Vector2(20, 20), {iid: left}, "你的 Roll 战利品（背包已满）")
	EventBus.item_gained.emit(iid, cnt)
	EventBus.inventory_changed.emit()


func next_item() -> Dictionary:
	active_card = {}
	var nxt := current_item()
	queue_changed.emit()
	return nxt


# 单机快速把当前池子里所有东西按玩家「需求」自动 Roll 完（连刷 Boss 省手）
func quick_roll_all_single() -> int:
	if has_multi_players():
		return 0
	if active_card.is_empty():
		current_item()
	var done := 0
	while not active_card.is_empty() or not queue.is_empty():
		if active_card.is_empty():
			current_item()
		if str(active_card.get("phase", "")) != "choose":
			next_item()
			if active_card.is_empty() and queue.is_empty():
				break
			continue
		choose("need")
		done += 1
		next_item()
	queue_changed.emit()
	return done


# ------------------------------------------------------------------ 联机房主权威仲裁接口（由 Net RPC 调用）

func _host_record_choice(peer_id: int, uid: String, mode: String) -> void:
	if not Net.is_host:
		return
	if mode not in ["need", "greed", "pass"]:
		mode = "pass"
	if not _net_choices.has(uid):
		_net_choices[uid] = {}
		_net_rolls[uid] = {}
	# 同一人对同一 uid 重复提交直接忽略（防止刷点数）
	var ch: Dictionary = _net_choices[uid]
	if ch.has(peer_id):
		return
	ch[peer_id] = mode
	var rl: Dictionary = _net_rolls[uid]
	rl[peer_id] = randi_range(1, 100)
	_maybe_auto_settle(uid)


func on_host_net_choice(peer_id: int, uid: String, mode: String) -> void:
	_host_record_choice(peer_id, uid, mode)


func _maybe_auto_settle(uid: String) -> void:
	if not Net.is_host or not _net_choices.has(uid):
		return
	var ch: Dictionary = _net_choices[uid]
	for pid in Net.players.keys():
		if not ch.has(int(pid)):
			return
	host_settle(uid)


func host_force_settle_current() -> void:
	if not Net.is_host or active_card.is_empty():
		return
	var uid := str(active_card.get("uid", ""))
	if not _net_choices.has(uid):
		_net_choices[uid] = {}
		_net_rolls[uid] = {}
	_net_meta[uid] = {"item_id": str(active_card.get("item_id", "")), "count": int(active_card.get("count", 1))}
	for pid in Net.players.keys():
		var p := int(pid)
		if not (_net_choices[uid] as Dictionary).has(p):
			(_net_choices[uid] as Dictionary)[p] = "pass"
			(_net_rolls[uid] as Dictionary)[p] = 1
	host_settle(uid)


func host_settle(uid: String) -> void:
	if not Net.is_host or not _net_choices.has(uid):
		return
	# 找物品信息：从 _net_meta 或当前 active_card / queue 查
	var meta: Dictionary = _net_meta.get(uid, {})
	var iid := str(meta.get("item_id", ""))
	var cnt := int(meta.get("count", 1))
	if iid == "":
		var found := find_loot_by_uid(uid)
		iid = str(found.get("item_id", ""))
		cnt = int(found.get("count", 1))
	var ch: Dictionary = _net_choices.get(uid, {})
	var rl: Dictionary = _net_rolls.get(uid, {})
	var rolls: Array = []
	for pid in Net.players.keys():
		var peer := int(pid)
		var nm := str(Net.players[pid].get("name", "旅人"))
		var mode := str(ch.get(peer, "pass"))
		var r := int(rl.get(peer, 1))
		rolls.append({"name": nm, "mode": mode, "roll": r, "peer": peer, "who": "peer", "cid": ""})
	# 房主自己在玩单机刚开房没人选时不卡在面板外（此处只在全员提交或房主手动结算时被调）
	var win_idx := compute_winner_index(rolls)
	var winner: Dictionary = rolls[win_idx]
	var winner_peer := int(winner.get("peer", 1))
	var detail_lines: Array = []
	for r in rolls:
		var mtxt := "需求" if str(r.get("mode", "")) == "need" else ("贪婪" if str(r.get("mode", "")) == "greed" else "放弃")
		detail_lines.append("%s：%s（%d 点）" % [str(r.get("name", "?")), mtxt, int(r.get("roll", 0))])
	var detail := "\n".join(detail_lines)
	var wname := str(winner.get("name", "队员"))
	Net.net_loot_result.rpc(uid, iid, cnt, winner_peer, wname, detail)
	on_net_loot_result(uid, iid, cnt, winner_peer, wname, detail)
	_net_choices.erase(uid)
	_net_rolls.erase(uid)
	_net_meta.erase(uid)


func find_loot_by_uid(uid: String) -> Dictionary:
	if str(active_card.get("uid", "")) == uid:
		return active_card
	for q in queue:
		if str(q.get("uid", "")) == uid:
			return q
	return {}


func on_net_loot_offer(uid: String, item_id: String, count: int, source_name: String) -> void:
	_add_offer_local(uid, item_id, count, source_name)


func on_net_loot_result(uid: String, item_id: String, count: int, winner_peer: int, winner_name: String, detail: String) -> void:
	if find_loot_by_uid(uid).is_empty() and str(active_card.get("uid", "")) != uid:
		# 如果本地之前没收过这个 offer（如中途加入），也允许正确发放赢家奖励
		pass
	var already_claimed: bool = (GameState.flags.get("roll_awarded_uids", {}) as Dictionary).has(uid)
	var is_me: bool = winner_peer == local_peer_id() and bool(Net.active)
	if is_me and not already_claimed:
		_award_once_by_uid(uid, item_id, count)
		Sfx.play("levelup", 0.9)
	var item_name := str(GameData.item(item_id).get("name", item_id))
	var msg := ("你 Roll 赢了！获得「%s」！" if is_me else "战利品归属：「%s」由 %s 获得。") % ([item_name] if is_me else [item_name, winner_name])
	EventBus.notify(msg, "legend" if is_me else "loot")
	# 更新本地面板显示（仅当正在看同一 uid）
	if str(active_card.get("uid", "")) == uid:
		active_card["phase"] = "done"
		active_card["winner_name"] = winner_name
		active_card["winner_is_me"] = is_me
		active_card["detail"] = detail
	else:
		active_card = {"uid": uid, "item_id": item_id, "count": count, "phase": "done",
			"winner_name": winner_name, "winner_is_me": is_me, "detail": detail, "rolls": []}
	queue_changed.emit()
	roll_finished.emit(active_card)
