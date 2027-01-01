class_name CardGameEngine
extends RefCounted
## 罗塞尔纸牌 · 昆特牌戏（三局两胜）
## 原著依据：起点正文第四章写明罗塞尔·古斯塔夫奠定了纸牌组成与玩法（含「昆特」）。
## 纯状态机实现（不依赖节点），便于 UI 直接驱动，也便于自动化测试打完整场对局。
##
## 规则：
## - 三局两胜；未打出的手牌跨局保留，第 2/3 局开局每人再补抽 2 张牌。
## - 双方轮流出牌到各自桌面，牌面右上角数字即战力；一方可按「过牌」本局停手，
##   另一方若未过牌可继续出牌或也过牌；双方都过牌时战力高者赢本局（平局双方各记一胜）。
## - 特技：号角（己方场上所有牌战力+2）、间谍（3点计入对方桌面，自己从牌堆抽2张）、灼烧（烧毁对方最高战力牌）。

const UNITS := [
	{"name": "值夜者新兵", "power": 2, "icon": "ab_candle"},
	{"name": "蒸汽机械师", "power": 3, "icon": "ab_gear"},
	{"name": "午夜诗人", "power": 3, "icon": "ab_mind"},
	{"name": "占卜家学徒", "power": 4, "icon": "ab_star"},
	{"name": "代罚者水手", "power": 5, "icon": "ab_lightning"},
	{"name": "机械之心骑士", "power": 5, "icon": "ab_shield"},
	{"name": "极光会刺杀者", "power": 6, "icon": "ab_blood"},
	{"name": "密修会秘法师", "power": 6, "icon": "ab_spatial"},
	{"name": "拾穗者猎魔人", "power": 7, "icon": "ab_fire"},
	{"name": "黄昏巨人卫士", "power": 8, "icon": "ab_bone"},
]

const SPECIALS := [
	{"kind": "horn", "name": "蒸汽号角", "power": 2, "icon": "ab_bell", "desc": "己方桌面所有牌战力 +2"},
	{"kind": "spy", "name": "拜朗暗桩", "power": 3, "icon": "ab_eye", "desc": "3点放到对方桌面；自己抽 2 张牌"},
	{"kind": "scorch", "name": "烈焰审判", "power": 1, "icon": "ab_fire", "desc": "焚毁对方桌面上战力最高的一张牌"},
]


static func _icon_ok(key: String) -> String:
	if ResourceLoader.exists("res://assets/art/icons/abilities/%s.png" % key):
		return key
	return "ab_star"


static func build_deck(rng: RandomNumberGenerator) -> Array:
	var deck: Array = []
	# 18 张单位牌（2~8点梯度）+ 4 张特技牌，共 22 张
	for i in range(18):
		var u: Dictionary = UNITS[rng.randi_range(0, UNITS.size() - 1)]
		deck.append({"kind": "unit", "name": str(u["name"]), "power": int(u["power"]),
			"icon": _icon_ok(str(u["icon"])), "desc": "战力牌 · 基础 %d 点" % int(u["power"])})
	for i in range(4):
		var s: Dictionary = SPECIALS[i % SPECIALS.size()]
		deck.append({"kind": str(s["kind"]), "name": str(s["name"]), "power": int(s["power"]),
			"icon": _icon_ok(str(s["icon"])), "desc": str(s["desc"])})
	# 洗牌
	for i in range(deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = deck[i]
		deck[i] = deck[j]
		deck[j] = tmp
	return deck


static func new_match(stake: int, custom_seed: int = -1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	if custom_seed >= 0:
		rng.seed = custom_seed
	else:
		rng.randomize()
	var pdeck := build_deck(rng)
	var adeck := build_deck(rng)
	var p_hand: Array = []
	var a_hand: Array = []
	for i in range(10):
		p_hand.append(pdeck.pop_back())
		a_hand.append(adeck.pop_back())
	var st := {
		"stake": maxi(0, stake), "round": 1, "p_wins": 0, "ai_wins": 0,
		"phase": "play", "winner": "", "hand": p_hand, "deck": pdeck, "board": [],
		"ai_hand": a_hand, "ai_deck": adeck, "ai_board": [],
		"passed": false, "ai_passed": false, "log": [],
		"rng_seed_state": int(rng.state),
	}
	_log(st, "第一局开始。赌注 %d 便士。轮到你出牌，或按「过牌」保留手牌。" % st["stake"])
	return st


static func _log(st: Dictionary, msg: String) -> void:
	var arr: Array = st["log"]
	arr.append(msg)
	while arr.size() > 7:
		arr.pop_front()


static func board_total(arr: Array) -> int:
	var t := 0
	for c in arr:
		t += int((c as Dictionary).get("power", 0))
	return t


static func _apply_card(st: Dictionary, side: String, card: Dictionary) -> void:
	var my_board: Array = st["board"] if side == "p" else st["ai_board"]
	var opp_board: Array = st["ai_board"] if side == "p" else st["board"]
	var kind := str(card.get("kind", "unit"))
	if kind == "spy":
		opp_board.append(card)
		var my_deck: Array = st["deck"] if side == "p" else st["ai_deck"]
		var my_hand: Array = st["hand"] if side == "p" else st["ai_hand"]
		var drawn := 0
		for i in range(2):
			if not my_deck.is_empty() and my_hand.size() < 12:
				my_hand.append(my_deck.pop_back())
				drawn += 1
		_log(st, "%s打出「%s」：暗桩送往对面，自己补抽了 %d 张牌。" % ["你" if side == "p" else "对方", card["name"], drawn])
	elif kind == "horn":
		my_board.append(card)
		for c in my_board:
			(c as Dictionary)["power"] = int((c as Dictionary)["power"]) + 2
		_log(st, "%s吹响「蒸汽号角」：己方桌面全部牌战力 +2！" % ["你" if side == "p" else "对方"])
	elif kind == "scorch":
		my_board.append(card)
		var best_idx := -1
		var best_p := -1
		for i in range(opp_board.size()):
			var pw := int((opp_board[i] as Dictionary)["power"])
			if pw > best_p:
				best_p = pw
				best_idx = i
		if best_idx >= 0:
			var burned: Dictionary = opp_board[best_idx]
			opp_board.remove_at(best_idx)
			_log(st, "%s祭出「烈焰审判」，把对方 %d 点的「%s」烧成了灰！" % [
				"你" if side == "p" else "对方", best_p, burned.get("name", "")])
		else:
			_log(st, "%s打出「烈焰审判」，但对方场上还没有目标。" % ("你" if side == "p" else "对方"))
	else:
		my_board.append(card)
		_log(st, "%s打出「%s」（当前 %d 点）。" % ["你" if side == "p" else "对方", card["name"], int(card["power"])])


static func play_card(st: Dictionary, idx: int) -> Dictionary:
	if str(st.get("phase", "")) != "play":
		return {"ok": false, "message": "本场牌局已结束。"}
	if bool(st.get("passed", false)):
		return {"ok": false, "message": "你已在本局过牌停手，等对方行动或点下一局。"}
	var hand: Array = st["hand"]
	if idx < 0 or idx >= hand.size():
		return {"ok": false, "message": "这张手牌不存在。"}
	var card: Dictionary = hand[idx]
	hand.remove_at(idx)
	_apply_card(st, "p", card)
	_ai_turn(st)
	_check_round_end(st)
	return {"ok": true, "message": "ok"}


static func pass_round(st: Dictionary) -> Dictionary:
	if str(st.get("phase", "")) != "play":
		return {"ok": false, "message": "本场牌局已结束。"}
	if bool(st.get("passed", false)):
		return {"ok": false, "message": "你已经过牌了。"}
	st["passed"] = true
	_log(st, "你过牌收手（当前桌面 %d 点），把剩余手牌留给后面的局。" % board_total(st["board"]))
	# 玩家过牌后，对方若未过牌会一直行动到过牌
	var guard := 0
	while not bool(st["ai_passed"]) and guard < 40:
		_ai_turn(st)
		guard += 1
	_check_round_end(st)
	return {"ok": true, "message": "ok"}


static func _ai_turn(st: Dictionary) -> void:
	if bool(st["ai_passed"]) or str(st["phase"]) != "play":
		return
	var ai_hand: Array = st["ai_hand"]
	if ai_hand.is_empty():
		st["ai_passed"] = true
		_log(st, "对方无牌可出，过牌停手。")
		return
	var ai_sum := board_total(st["ai_board"])
	var p_sum := board_total(st["board"])
	# AI 策略：已领先且牌不宽裕则及时收手保下局
	if ai_sum > p_sum and (ai_hand.size() <= 2 or (ai_sum >= p_sum + 9 and ai_hand.size() >= 4)):
		st["ai_passed"] = true
		_log(st, "对方收拢手牌过牌停手（桌面 %d 点）。" % ai_sum)
		return
	# 选牌：落后时找能以最小代价反超的牌；领先不多时出高性价比牌
	var pick := 0
	var best_score := -1.0e9
	var max_opp := 0
	for c in st["board"]:
		max_opp = maxi(max_opp, int((c as Dictionary)["power"]))
	for i in range(ai_hand.size()):
		var c: Dictionary = ai_hand[i]
		var kind := str(c["kind"])
		var pw := int(c["power"])
		var val := float(pw)
		if kind == "spy":
			val = 9.0 + ai_hand.size() * 0.35
		elif kind == "horn":
			val = pw + st["ai_board"].size() * 2.0 * 1.3
		elif kind == "scorch":
			val = 2.0 + max_opp * (1.3 if max_opp >= 6 else 0.5)
		else:
			if ai_sum < p_sum:
				val += 4.0 if ai_sum + pw > p_sum else -1.0
			elif ai_sum > p_sum + 6:
				val *= 0.4
		val += randf_range(-0.6, 0.6)
		if val > best_score:
			best_score = val
			pick = i
	var chosen: Dictionary = ai_hand[pick]
	ai_hand.remove_at(pick)
	_apply_card(st, "ai", chosen)


static func _check_round_end(st: Dictionary) -> void:
	if str(st["phase"]) != "play":
		return
	if not (bool(st["passed"]) and bool(st["ai_passed"])):
		return
	var ps := board_total(st["board"])
	var as_ := board_total(st["ai_board"])
	if ps > as_:
		st["p_wins"] = int(st["p_wins"]) + 1
		_log(st, "第 %d 局结算：你 %d 点对 %d 点，赢下本局！" % [int(st["round"]), ps, as_])
	elif ps < as_:
		st["ai_wins"] = int(st["ai_wins"]) + 1
		_log(st, "第 %d 局结算：你 %d 点对 %d 点，这一局输了。" % [int(st["round"]), ps, as_])
	else:
		st["p_wins"] = int(st["p_wins"]) + 1
		st["ai_wins"] = int(st["ai_wins"]) + 1
		_log(st, "第 %d 局双方同为 %d 点——平局，双方各记一局胜。" % [int(st["round"]), ps])
	_finish_or_next(st)


static func _finish_or_next(st: Dictionary) -> void:
	var pw := int(st["p_wins"])
	var aw := int(st["ai_wins"])
	if pw >= 2 or aw >= 2:
		st["phase"] = "over"
		if pw > aw:
			st["winner"] = "player"
			_log(st, "全场结束：你以 %d : %d 赢下这场昆特牌戏！" % [pw, aw])
		elif aw > pw:
			st["winner"] = "ai"
			_log(st, "全场结束：对方以 %d : %d 赢下了赌注。" % [aw, pw])
		else:
			st["winner"] = "draw"
			_log(st, "双方战成平手，桌注退回。")
		return
	# 进入下一局：清空桌面、重置过牌状态、各补抽 2 张牌
	st["round"] = int(st["round"]) + 1
	st["board"] = []
	st["ai_board"] = []
	st["passed"] = false
	st["ai_passed"] = false
	for pair in [["deck", "hand"], ["ai_deck", "ai_hand"]]:
		var dk: Array = st[str(pair[0])]
		var hd: Array = st[str(pair[1])]
		for i in range(2):
			if not dk.is_empty() and hd.size() < 12:
				hd.append(dk.pop_back())
	_log(st, "—— 第 %d 局开始！双方各补抽 2 张牌，未打出的手牌继续保留。 ——" % int(st["round"]))


static func forfeit(st: Dictionary) -> void:
	st["phase"] = "over"
	st["winner"] = "ai"
	_log(st, "你推开了牌桌认负，桌注归对方所有。")
