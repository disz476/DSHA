extends Node
## 维多利亚日常经济与赚钱玩法系统：
## 货币金镑/苏勒/便士换算、银行定期与抵押贷款、股票历史走势与分红、赛马博彩、刮刮乐彩票、塔罗占卜摊、商道押镖。
## 内嵌所有状态在 GameState.flags / GameState.bank / GameState.stocks，随存档持久化；纯逻辑函数可被测试直接驱动。

signal race_updated
signal economy_changed()

const POUND := 240
const SOL := 12

const FIXED_TIERS := [
	{"days": 7, "rate": 0.008, "label": "7 天短期存单（日息 0.80%）"},
	{"days": 30, "rate": 0.011, "label": "30 天中期存单（日息 1.10%）"},
	{"days": 90, "rate": 0.014, "label": "90 天长期存单（日息 1.40%）"},
]

const HORSES := [
	{"name": "灰雾闪电", "odds": 1.8, "speed": 1.06, "jitter": 0.16, "coat": Color(0.55, 0.58, 0.62), "note": "热门头牌，发挥稳定，赔率较低。"},
	{"name": "贝克兰德之星", "odds": 2.6, "speed": 1.00, "jitter": 0.20, "coat": Color(0.42, 0.26, 0.16), "note": "老牌名驹，冲刺稳健。"},
	{"name": "鲁恩烈阳", "odds": 3.8, "speed": 0.97, "jitter": 0.28, "coat": Color(0.72, 0.5, 0.24), "note": "爆发力强但性子烈，状态起伏大。"},
	{"name": "南大陆幽灵", "odds": 6.5, "speed": 0.93, "jitter": 0.42, "coat": Color(0.2, 0.2, 0.24), "note": "黑马冷门，一旦发力可能爆冷。"},
]

# 票价 10 便士，蒙特卡洛期望返奖率约 73.6%（头奖 600 便士 = 2.5 金镑），庄家长期正收益不破坏经济。
const LOTTERY_WEIGHTS := [
	{"amount": 0, "weight": 400, "tag": "空门"},
	{"amount": 2, "weight": 200, "tag": "回本小彩"},
	{"amount": 5, "weight": 180, "tag": "彩头"},
	{"amount": 10, "weight": 120, "tag": "翻倍彩"},
	{"amount": 20, "weight": 60, "tag": "好运彩"},
	{"amount": 50, "weight": 30, "tag": "鸿运大奖"},
	{"amount": 120, "weight": 8, "tag": "半镑巨彩"},
	{"amount": 600, "weight": 2, "tag": "头奖·罗塞尔金库"},
]
const LOTTERY_COST := 10
const LOTTERY_CELLS := 192
const LOTTERY_DAILY_MAX := 40

const FORTUNE_CASES := [
	{
		"client": "大衣上沾着煤灰的年轻职员",
		"question": "占卜家先生，我攒了一笔积蓄，想盘下东区一间小煤铺……这趟生意能成吗？",
		"cards": [{"name": "星币三", "rev": false}, {"name": "高塔", "rev": true}, {"name": "愚者", "rev": true}],
		"answers": [
			{"text": "星币三正位：此牌主协作与营建，说明需找靠谱的合伙人合伙盘铺，踏实经营便能稳步生财。", "best": true},
			{"text": "愚者逆位：想干就干，今晚直接把全部身家拍给房东，别做任何检查！", "best": false},
			{"text": "高塔逆位：说明房子今晚会立刻倒塌，你命不久矣。", "best": false},
		],
	},
	{
		"client": "戴旧毡帽的中年水手",
		"question": "先生，我刚丢了一只装工资的钱袋，还能找得回来吗？",
		"cards": [{"name": "月亮", "rev": false}, {"name": "圣杯侍从", "rev": false}, {"name": "审判", "rev": true}],
		"answers": [
			{"text": "月亮正位：前方笼罩着迷雾与欺瞒，钱袋多半是被熟悉的人顺手牵羊，回你最后停留的昏暗小巷与酒馆附近细查。", "best": true},
			{"text": "圣杯侍从正位：钱袋自己长脚游去了因蒂斯，趁早再买一个吧。", "best": false},
			{"text": "审判逆位：不用找，这是女神对你撒谎的惩罚。", "best": false},
		],
	},
	{
		"client": "提着藤编皮箱的秀丽小姐",
		"question": "我收到一封来自远方庄园的求婚信，信上说得天花乱坠……我该不该应允这门亲事？",
		"cards": [{"name": "恋人", "rev": false}, {"name": "太阳", "rev": false}, {"name": "宝剑七", "rev": false}],
		"answers": [
			{"text": "恋人正位：彼此心意真诚、条件相契，是段良缘；不过仍建议先通两封家书确认对方诚意。", "best": true},
			{"text": "宝剑七正位：对方铁定在骗你偷你嫁妆，立刻拿枪去找他对质。", "best": false},
			{"text": "太阳正位：婚事黄了，夏天会发大水。", "best": false},
		],
	},
	{
		"client": "拎着公文包的铁路公司办事员",
		"question": "最近贝克兰德与特里尔的铁路概念股涨得厉害，您看这趟风口还能追吗？",
		"cards": [{"name": "命运之轮", "rev": true}, {"name": "节制", "rev": false}, {"name": "世界", "rev": true}],
		"answers": [
			{"text": "节制正位：运势刚烈但需调和——切勿孤注一掷追高，分批小额投入、留足余钱才能笑到最后。", "best": true},
			{"text": "世界逆位：明天股市关门永远不开了。", "best": false},
			{"text": "命运之轮逆位：把房子卖了全仓押进一只股票，马上翻倍！", "best": false},
		],
	},
	{
		"client": "愁眉苦脸的面包房寡妇",
		"question": "我儿子跟着一帮水手去了苏尼亚海，已经半年没有音讯了，他还平安吗？",
		"cards": [{"name": "圣杯骑士", "rev": false}, {"name": "死神", "rev": true}, {"name": "女祭司", "rev": false}],
		"answers": [
			{"text": "圣杯骑士正位：远方有归航的讯息正在路上，不必往最坏处想，三日内留意港口捎来的家书。", "best": true},
			{"text": "死神逆位：他在海上遇到了海怪，今晚就去海边哭吧。", "best": false},
			{"text": "女祭司正位：他已经忘记你了，重新生一个还来得及。", "best": false},
		],
	},
	{
		"client": "袖口磨破的巡回剧团演员",
		"question": "团长打算带我们去南大陆巡演，可盘缠紧巴巴的，这趟巡演值得去吗？",
		"cards": [{"name": "权杖三", "rev": false}, {"name": "星币四", "rev": true}, {"name": "恶魔", "rev": false}],
		"answers": [
			{"text": "权杖三正位：远方贸易与开拓之牌，出海远行正合运势，但船票与合同务必提前谈妥、白纸黑字。", "best": true},
			{"text": "恶魔正位：你们会被卖到马戏团一辈子出不来。", "best": false},
			{"text": "星币四逆位：盘缠不重要，光着膀子上船就行。", "best": false},
		],
	},
]


func _ready() -> void:
	EventBus.day_passed.connect(func(_d: int) -> void: _on_day_passed())
	EventBus.world_time_changed.connect(func(_d: int, _h: int, _m: int) -> void: _record_stock_points_throttled(_h))


# ------------------------------------------------------------------ 货币换算（1金镑 = 20苏勒 = 240便士）

func fmt(pence: int) -> String:
	if pence < 0:
		return "-" + fmt(-pence)
	var pounds: int = pence / POUND
	var rem: int = pence % POUND
	var sol: int = rem / SOL
	var pen: int = rem % SOL
	if pounds == 0 and sol == 0:
		return "%d 便士" % pen
	if pounds == 0:
		return "%d 苏勒" % sol if pen == 0 else "%d 苏勒 %d 便士" % [sol, pen]
	if sol == 0 and pen == 0:
		return "%d 金镑" % pounds
	if pen == 0:
		return "%d 金镑 %d 苏勒" % [pounds, sol]
	return "%d 金镑 %d 苏勒 %d 便士" % [pounds, sol, pen]


func fmt_compact(pence: int) -> String:
	if pence < 0:
		return "-" + fmt_compact(-pence)
	var pounds: int = pence / POUND
	var sol: int = (pence % POUND) / SOL
	if pounds <= 0:
		if sol <= 0:
			return "%d便士" % pence
		return "%d苏勒" % sol
	return "%d镑" % pounds if sol == 0 else "%d镑%d苏" % [pounds, sol]


# ------------------------------------------------------------------ 银行活期池通用工具

func bank_total() -> int:
	var total := 0
	for k in GameState.bank.keys():
		total += int(GameState.bank[k])
	return total


func _first_bank_id() -> String:
	var bs: Array = MetaProgress.banks()
	if not bs.is_empty():
		return str(bs[0].get("id", "royal"))
	return "royal"


func _bank_withdraw_pool(amount: int) -> bool:
	if amount <= 0 or bank_total() < amount:
		return false
	var left := amount
	for k in GameState.bank.keys():
		var have: int = int(GameState.bank[k])
		var take: int = mini(have, left)
		GameState.bank[k] = have - take
		left -= take
		if left <= 0:
			break
	return left <= 0


func _bank_deposit_pool(amount: int) -> void:
	if amount <= 0:
		return
	var bid := _first_bank_id()
	GameState.bank[bid] = int(GameState.bank.get(bid, 0)) + amount


# ------------------------------------------------------------------ 定期存款

func fixed_deposits() -> Array:
	if not GameState.flags.has("bank_fixed_deposits"):
		GameState.flags["bank_fixed_deposits"] = []
	return GameState.flags["bank_fixed_deposits"]


func deposit_fixed(amount: int, days: int) -> Dictionary:
	var chosen: Dictionary = {}
	for t in FIXED_TIERS:
		if int(t["days"]) == days:
			chosen = t
			break
	if chosen.is_empty():
		return {"ok": false, "message": "没有这档定期存期。"}
	if amount < 100:
		return {"ok": false, "message": "定期存单最低存入 100 便士。"}
	if bank_total() < amount:
		return {"ok": false, "message": "活期存款不足（定期从活期余额划转）。当前活期合计 %d 便士。" % bank_total()}
	if not _bank_withdraw_pool(amount):
		return {"ok": false, "message": "活期划转失败。"}
	var item := {
		"id": "fd_%d_%d" % [WorldClock.day_index(), int(Time.get_ticks_msec() % 100000)],
		"amount": amount,
		"start_day": WorldClock.day_index(),
		"days": days,
		"rate": float(chosen["rate"]),
	}
	fixed_deposits().append(item)
	EventBus.notify("定期存单已开立：%s，存期 %d 天，预期利息 %d 便士。" % [fmt(amount), days, fixed_interest(item)], "good")
	economy_changed.emit()
	return {"ok": true, "id": str(item["id"]), "message": "开立成功。"}


func fixed_interest(d: Dictionary) -> int:
	var amt: float = float(int(d.get("amount", 0)))
	return int(round(amt * float(d.get("rate", 0.008)) * float(int(d.get("days", 7)))))


func withdraw_fixed(fid: String, early: bool = false) -> Dictionary:
	var list := fixed_deposits()
	for i in range(list.size()):
		var d: Dictionary = list[i]
		if str(d.get("id", "")) != fid:
			continue
		var amt := int(d.get("amount", 0))
		var elapsed: int = WorldClock.day_index() - int(d.get("start_day", WorldClock.day_index()))
		var matured: bool = elapsed >= int(d.get("days", 7))
		if not matured and not early:
			return {"ok": false, "need_early": true, "message": "尚未到期（第 %d/%d 天）。提前支取将放弃全部定期利息，确定可再次点击提前支取。" % [elapsed, int(d.get("days", 7))]}
		list.remove_at(i)
		GameState.flags["bank_fixed_deposits"] = list
		var interest := fixed_interest(d) if matured else 0
		_bank_deposit_pool(amt + interest)
		Sfx.play("coin", 0.6)
		EventBus.notify("定期存单兑付：本金 %d%s 已存入活期。" % [amt, ("，利息 %d" % interest) if interest > 0 else "（提前支取未计利息）"], "good")
		economy_changed.emit()
		return {"ok": true, "principal": amt, "interest": interest}
	return {"ok": false, "message": "找不到这张存单。"}


# ------------------------------------------------------------------ 房产抵押贷款

func loan_state() -> Dictionary:
	if not GameState.flags.has("bank_mortgage_loan"):
		GameState.flags["bank_mortgage_loan"] = {"principal": 0, "interest": 0.0}
	return GameState.flags["bank_mortgage_loan"]


func max_loan_limit() -> int:
	var base_limit := 2400  # 普通市民信用抵押额度 10 金镑
	var estate_val := 0
	for prop in EstateSystem.PROPERTIES:
		var pd: Dictionary = prop if typeof(prop) == TYPE_DICTIONARY else {}
		var pid := str(pd.get("id", ""))
		if pid != "" and EstateSystem.owns_property(pid):
			estate_val += int(pd.get("price", pd.get("cost", 0)))
	return base_limit + int(estate_val * 0.5)


func loan_total_due() -> int:
	var s := loan_state()
	return int(s.get("principal", 0)) + int(ceil(float(s.get("interest", 0.0))))


func borrow_loan(amount: int) -> Dictionary:
	if amount <= 0:
		return {"ok": false, "message": "借款金额无效。"}
	var s := loan_state()
	if int(s.get("principal", 0)) + amount > max_loan_limit():
		return {"ok": false, "message": "超出可抵押授信额度（上限 %s，可通过购置房产提升额度）。" % fmt(max_loan_limit())}
	s["principal"] = int(s.get("principal", 0)) + amount
	loan_state() # ensure ref
	GameState.flags["bank_mortgage_loan"] = s
	GameState.money += amount
	GameState.stats_counters["loan_borrowed_total"] = int(GameState.stats_counters.get("loan_borrowed_total", 0)) + amount
	Sfx.play("coin")
	EventBus.notify("银行贷款已放款 %s 到现金。日息 0.12%%，记得按期偿还。" % fmt(amount), "good")
	economy_changed.emit()
	return {"ok": true}


func repay_loan(amount: int) -> Dictionary:
	if amount <= 0:
		return {"ok": false, "message": "还款金额无效。"}
	var s := loan_state()
	var due := loan_total_due()
	if due <= 0:
		return {"ok": false, "message": "当前没有未结清的贷款。"}
	var pay := mini(amount, due)
	if GameState.money < pay:
		return {"ok": false, "message": "现金不足，需要 %d 便士。" % pay}
	GameState.money -= pay
	var interest: float = float(s.get("interest", 0.0))
	var principal: int = int(s.get("principal", 0))
	if float(pay) <= interest:
		interest -= float(pay)
	else:
		principal = maxi(0, principal - int(ceil(float(pay) - interest)))
		interest = 0.0
	s["interest"] = interest
	s["principal"] = principal
	GameState.flags["bank_mortgage_loan"] = s
	Sfx.play("coin", 0.7)
	EventBus.notify("偿还银行贷款 %s。剩余待还 %s。" % [fmt(pay), fmt(loan_total_due())], "good")
	economy_changed.emit()
	return {"ok": true, "remaining": loan_total_due()}


# ------------------------------------------------------------------ 股票走势缓存与分红

func ensure_stock_histories() -> void:
	Finance.ensure_state()
	if not GameState.flags.has("stock_series_48"):
		GameState.flags["stock_series_48"] = {}
	var store: Dictionary = GameState.flags["stock_series_48"]
	for s in MetaProgress.stocks():
		var sid := str(s.get("id", ""))
		var cur_p := Finance.price(sid)
		if not store.has(sid) or (store[sid] as Array).size() < 12:
			var rng := RandomNumberGenerator.new()
			rng.seed = int(sid.hash()) + 1347
			var arr: Array = []
			var base_p: float = float(s.get("price", 20.0))
			var walk := base_p * rng.randf_range(0.85, 1.12)
			for i in range(40):
				walk = clampf(walk * (1.0 + rng.randf_range(-0.03, 0.03)), base_p * 0.4, base_p * 3.0)
				arr.append(walk)
			# 最近真实记录接入序列尾端
			var st: Dictionary = GameState.stock_prices.get(sid, {})
			var hist: Array = st.get("history", [])
			for hv in hist:
				arr.append(float(hv))
			arr.append(cur_p)
			while arr.size() > 48:
				arr.pop_front()
			store[sid] = arr
		else:
			# 若历史点比当前价差距过远（新加股票），衔接一段
			var cur_arr: Array = store[sid]
			if cur_arr.is_empty() or absf(float(cur_arr[-1]) - cur_p) > cur_p * 0.5:
				store[sid] = []
		while (store[sid] as Array).size() < 12:
			(store[sid] as Array).append(cur_p)


var _last_rec_h := -1

func _record_stock_points_throttled(h: int) -> void:
	if h != _last_rec_h:
		_last_rec_h = h
		_record_stock_points()


func _record_stock_points() -> void:
	ensure_stock_histories()
	var store: Dictionary = GameState.flags.get("stock_series_48", {})
	for s in MetaProgress.stocks():
		var sid := str(s.get("id", ""))
		var arr: Array = store.get(sid, [])
		arr.append(Finance.price(sid))
		while arr.size() > 48:
			arr.pop_front()
		store[sid] = arr
	GameState.flags["stock_series_48"] = store


func price_series(sid: String) -> Array:
	ensure_stock_histories()
	return (GameState.flags.get("stock_series_48", {}).get(sid, []) as Array).duplicate()


func stock_sector_label(sid: String) -> String:
	for s in MetaProgress.stocks():
		if str(s.get("id", "")) == sid:
			return str(s.get("sector", "工业"))
	return "综合"


func pay_dividends(force: bool = false) -> Dictionary:
	Finance.ensure_state()
	var day: int = WorldClock.day_index()
	var last_day: int = int(GameState.flags.get("last_dividend_day", -99))
	if not force and (day % 7 != 0 or last_day == day):
		return {"ok": false, "message": "股息每周结算一次（本周可结算日或尚未持仓）。"}
	if not force and last_day == day:
		return {"ok": false, "message": "今日股息已发放，请勿重复领取。"}
	GameState.flags["last_dividend_day"] = day
	var total := 0
	var lines: Array = []
	for s in MetaProgress.stocks():
		var sid := str(s.get("id", ""))
		var shares: int = int(GameState.stocks.get(sid, {}).get("shares", 0))
		if shares <= 0:
			continue
		var per_share: int = maxi(1, int(round(Finance.price(sid) * 0.018)))
		var div := per_share * shares
		total += div
		lines.append("%s 每股派 %d 便士 × %d 股 = %d" % [str(s.get("name", sid)), per_share, shares, div])
	if total <= 0:
		if not force:
			GameState.flags["last_dividend_day"] = last_day
		return {"ok": false, "message": "当前未持有任何股票，没有股息可派。"}
	_bank_deposit_pool(total)
	GameState.stats_counters["dividend_total"] = int(GameState.stats_counters.get("dividend_total", 0)) + total
	GameState.stats_counters["money_earned"] = int(GameState.stats_counters.get("money_earned", 0)) + total
	Sfx.play("coin", 0.9)
	EventBus.notify("证券交易所股息入账：%s（已存入活期）。\n%s" % [fmt(total), "\n".join(lines)], "good")
	economy_changed.emit()
	return {"ok": true, "amount": total, "lines": lines, "message": "派息 %s 已入账。" % fmt(total)}


func market_briefs() -> Array:
	ensure_stock_histories()
	var out: Array = []
	var day: int = WorldClock.day_index()
	var stocks: Array = MetaProgress.stocks()
	for i in range(stocks.size()):
		var s: Dictionary = stocks[i]
		var sid := str(s.get("id", ""))
		var chg := Finance.change_pct(sid)
		var tag := "交投平稳" if absf(chg) < 0.4 else ("买盘活跃" if chg > 0 else "抛压沉重")
		if int(GameState.flags.get("stock_tip_day", -99)) == day and str(GameState.flags.get("stock_tip_id", "")) == sid:
			tag = "早报透露利好消息" if float(GameState.flags.get("stock_tip_drift", 0.0)) > 0.0 else "早报传出利空传闻"
		out.append("%s（%s）：%s，现价 %.1f 便士（%+.1f%%）" % [str(s.get("name", sid)), stock_sector_label(sid), tag, Finance.price(sid), chg])
	return out.slice(0, 4)


# ------------------------------------------------------------------ 每日结算（定期到期、贷款计息、周息分红）

func _on_day_passed() -> void:
	var today: int = WorldClock.day_index()
	var list := fixed_deposits()
	var keep: Array = []
	var paid := 0
	for d in list:
		var elapsed: int = today - int(d.get("start_day", today))
		if elapsed >= int(d.get("days", 7)):
			paid += int(d.get("amount", 0)) + fixed_interest(d)
		else:
			keep.append(d)
	GameState.flags["bank_fixed_deposits"] = keep
	if paid > 0:
		_bank_deposit_pool(paid)
		EventBus.notify("有定期存单到期，本息共 %s 已自动转回活期账户。" % fmt(paid), "good")
	var s := loan_state()
	if int(s.get("principal", 0)) > 0:
		s["interest"] = float(s.get("interest", 0.0)) + float(int(s.get("principal", 0))) * 0.0012
		GameState.flags["bank_mortgage_loan"] = s
		EventBus.notify("银行寄来催息便条：抵押贷款今日新增利息 %d 便士（当前共欠 %s）。" % [int(round(float(s["interest"]))), fmt(loan_total_due())], "warn")
	if today % 7 == 0:
		pay_dividends(true)
	economy_changed.emit()


# ------------------------------------------------------------------ 赛马博彩（实时赛道推进，UI 画奔马）

func create_race(stake: int, pick: int) -> Dictionary:
	if pick < 0 or pick >= HORSES.size():
		return {"ok": false, "message": "请选择要下注的马匹。"}
	if stake < 10:
		return {"ok": false, "message": "每注最低 10 便士。"}
	if GameState.money < stake:
		return {"ok": false, "message": "现金不足，下注需要 %d 便士。" % stake}
	if stake > 24000:
		return {"ok": false, "message": "单场赛马下注上限 100 金镑（24000 便士），理性博彩。"}
	GameState.money -= stake
	return {
		"ok": true, "stake": stake, "pick": pick,
		"odds": float(HORSES[pick]["odds"]),
		"positions": [0.0, 0.0, 0.0, 0.0],
		"elapsed": 0.0, "finished": false, "winner": -1, "payout": 0,
	}


func horse_form_bonus(i: int) -> float:
	# 每天由日序与马匹种子决定的状态加成（-5% ~ +8%），买马经内参可预知
	var day: int = WorldClock.day_index()
	var v := absi(int(("%d_horse_%d" % [day, i]).hash())) % 140
	return (float(v) - 50.0) / 1000.0


func step_race(r: Dictionary, dt: float) -> void:
	if not bool(r.get("ok", false)) or bool(r.get("finished", false)):
		return
	r["elapsed"] = float(r.get("elapsed", 0.0)) + dt
	var pos: Array = r.get("positions", [0.0, 0.0, 0.0, 0.0])
	var elapsed: float = float(r["elapsed"])
	for i in range(HORSES.size()):
		if float(pos[i]) >= 100.0:
			continue
		var h: Dictionary = HORSES[i]
		var base: float = float(h["speed"])
		# 起跑与末段冲刺略有提速，中段上下追逐（好戏感）
		var phase_mult := 1.15 if elapsed < 1.2 else (1.18 if elapsed > 4.5 else 1.0)
		var stride := base * phase_mult * (1.0 + horse_form_bonus(i)) + randf_range(-float(h["jitter"]), float(h["jitter"]))
		pos[i] = minf(100.0, float(pos[i]) + maxf(0.05, stride) * dt * 13.5)
	r["positions"] = pos
	for i in range(HORSES.size()):
		if float(pos[i]) >= 100.0:
			r["finished"] = true
			r["winner"] = i
			var payout := 0
			if int(r["pick"]) == i:
				payout = int(round(float(r["stake"]) * float(r["odds"])))
				GameState.money += payout
				GameState.stats_counters["money_earned"] = int(GameState.stats_counters.get("money_earned", 0)) + payout
				Sfx.play("levelup", 0.9)
			else:
				Sfx.play("error", 0.5)
			r["payout"] = payout
			GameState.stats_counters["horse_races"] = int(GameState.stats_counters.get("horse_races", 0)) + 1
			EventBus.stats_changed.emit()
			break


# ------------------------------------------------------------------ 刮刮乐彩票（手刮遮罩 + 结算）

func new_lottery_ticket() -> Dictionary:
	if GameState.money < LOTTERY_COST:
		return {"ok": false, "message": "购彩需要 %d 便士。" % LOTTERY_COST}
	var day: int = WorldClock.day_index()
	if int(GameState.flags.get("lottery_day", -99)) != day:
		GameState.flags["lottery_day"] = day
		GameState.flags["lottery_count_today"] = 0
	if int(GameState.flags.get("lottery_count_today", 0)) >= LOTTERY_DAILY_MAX:
		return {"ok": false, "message": "彩票站今日配额已售罄（每日限 %d 张），明天再来吧。" % LOTTERY_DAILY_MAX}
	var total_w := 0
	for w in LOTTERY_WEIGHTS:
		total_w += int(w["weight"])
	var pick := randi_range(0, total_w - 1)
	var acc := 0
	var chosen: Dictionary = LOTTERY_WEIGHTS[0]
	for w in LOTTERY_WEIGHTS:
		acc += int(w["weight"])
		if pick < acc:
			chosen = w
			break
	GameState.money -= LOTTERY_COST
	GameState.flags["lottery_count_today"] = int(GameState.flags.get("lottery_count_today", 0)) + 1
	return {
		"ok": true, "cost": LOTTERY_COST, "prize": int(chosen["amount"]),
		"tag": str(chosen["tag"]), "cleared": 0, "settled": false, "serial": randi_range(100000, 999999),
	}


func mark_lottery_cells(t: Dictionary, count: int) -> void:
	if bool(t.get("settled", false)) or count <= 0:
		return
	t["cleared"] = mini(LOTTERY_CELLS, int(t.get("cleared", 0)) + count)
	if int(t["cleared"]) >= int(float(LOTTERY_CELLS) * 0.42):
		settle_lottery(t)


func settle_lottery(t: Dictionary) -> Dictionary:
	if bool(t.get("settled", false)):
		return {"ok": false, "prize": int(t.get("prize", 0)), "payout": 0}
	t["settled"] = true
	t["cleared"] = LOTTERY_CELLS
	var prize := int(t.get("prize", 0))
	if prize > 0:
		GameState.money += prize
		GameState.stats_counters["money_earned"] = int(GameState.stats_counters.get("money_earned", 0)) + prize
		Sfx.play("levelup" if prize >= 50 else "coin", 0.85)
		EventBus.notify("刮刮乐中奖！%s：赢得 %s！" % [str(t.get("tag", "彩头")), fmt(prize)], "legend" if prize >= 120 else "good")
	else:
		Sfx.play("page", 0.5)
		EventBus.notify("这张彩票没有中奖。小赌怡情，祝您下次好运。", "info")
	EventBus.stats_changed.emit()
	return {"ok": true, "prize": prize, "payout": prize}


# ------------------------------------------------------------------ 塔罗占卜摊

func start_fortune() -> Dictionary:
	var day: int = WorldClock.day_index()
	if int(GameState.flags.get("fortune_day", -99)) != day:
		GameState.flags["fortune_day"] = day
		GameState.flags["fortune_count"] = 0
	if int(GameState.flags.get("fortune_count", 0)) >= 12:
		return {"ok": false, "message": "今天占卜摊前已经排满了街坊，明日再开摊吧（每日 12 位客人）。"}
	var idx := randi_range(0, FORTUNE_CASES.size() - 1)
	var c: Dictionary = (FORTUNE_CASES[idx] as Dictionary).duplicate(true)
	return {"ok": true, "case": c, "revealed": [false, false, false], "done": false, "reward": 0}


func flip_fortune_card(st: Dictionary, idx: int) -> bool:
	if not bool(st.get("ok", false)) or bool(st.get("done", false)):
		return false
	if idx < 0 or idx >= 3:
		return false
	var rev: Array = st.get("revealed", [false, false, false])
	rev[idx] = true
	st["revealed"] = rev
	Sfx.play("card", 0.65)
	return true


func interpret_fortune(st: Dictionary, answer_idx: int) -> Dictionary:
	if not bool(st.get("ok", false)) or bool(st.get("done", false)):
		return {"ok": false, "message": "这单占卜已经结束。"}
	var rev: Array = st.get("revealed", [])
	for r in rev:
		if not bool(r):
			return {"ok": false, "message": "先把三张塔罗牌逐张翻开再解牌（顺序翻牌也是占卜仪式的一部分）。"}
	var c: Dictionary = st.get("case", {})
	var answers: Array = c.get("answers", [])
	if answer_idx < 0 or answer_idx >= answers.size():
		return {"ok": false}
	var ans: Dictionary = answers[answer_idx]
	var best := bool(ans.get("best", false))
	var reward := 0
	if best:
		reward = randi_range(32, 58)
	else:
		# 非最佳解：看是否接近（第二项或第三项给个基础茶钱）
		reward = 8 if answer_idx == 1 else 5
	GameState.money += reward
	GameState.flags["fortune_count"] = int(GameState.flags.get("fortune_count", 0)) + 1
	GameState.stats_counters["fortune_clients"] = int(GameState.stats_counters.get("fortune_clients", 0)) + 1
	GameState.stats_counters["money_earned"] = int(GameState.stats_counters.get("money_earned", 0)) + reward
	st["done"] = true
	st["reward"] = reward
	Progression.register_acting("divination", 2.4 if best else 0.8)
	Sfx.play("coin", 0.8)
	return {"ok": true, "best": best, "reward": reward,
		"message": ("路人听得眼睛发亮，连声道谢并多塞了些小费：+%d 便士！占卜家扮演精进。" % reward) if best else ("路人半信半疑地付了基础茶钱：+%d 便士。" % reward)}


# ------------------------------------------------------------------ 商道押镖（真跑图真战斗真交付）

const ESCORT_CONTRACTS := [
	{"id": "esc_merchant", "name": "纺织商号的羊毛呢料车队", "desc": "商号老板担心城外劫匪截货，请一位懂枪的护卫押送至城外商路交货站。", "deposit": 40, "payout": 180, "bandits": 3, "scale": 0.9},
	{"id": "esc_bank", "name": "银行证券与汇票押运", "desc": "皇家银行有一批不记名汇票须武装押送至城外驿马中转站，酬金丰厚。", "deposit": 120, "payout": 520, "bandits": 4, "scale": 1.15},
	{"id": "esc_relic", "name": "密封神秘货物的秘押", "desc": "一位不愿透露姓名的委托人要求护送铅封铁箱穿过城外荒野，传闻路上不太平。", "deposit": 300, "payout": 1350, "bandits": 5, "scale": 1.4},
]


func escort_active() -> Dictionary:
	return GameState.flags.get("escort_active", {})


func accept_escort(cid: String, world) -> Dictionary:
	if not escort_active().is_empty():
		return {"ok": false, "message": "你手上还有一单未完成的押镖，先完成或放弃它。"}
	var def: Dictionary = {}
	for c in ESCORT_CONTRACTS:
		if str(c["id"]) == cid:
			def = c
			break
	if def.is_empty():
		return {"ok": false}
	GameState.money += int(def["deposit"])
	GameState.stats_counters["money_earned"] = int(GameState.stats_counters.get("money_earned", 0)) + int(def["deposit"])
	var task := {
		"cid": cid, "name": str(def["name"]), "deposit": int(def["deposit"]), "payout": int(def["payout"]),
		"bandit_total": int(def["bandits"]), "scale": float(def["scale"]),
		"stage": "reach_wild", "remaining": int(def["bandits"]), "delivery_pos": [],
	}
	GameState.flags["escort_active"] = task
	Sfx.play("coin")
	if world != null:
		if str(world.mode) == "overworld":
			_spawn_escort_in_wild(world)
		else:
			_point_to_nearest_city_exit(world)
	return {"ok": true, "message": "已收下 %d 便士定金！请把商队货物护送出城：跟着金色光轨走到城门出城。" % int(def["deposit"])}


func _point_to_nearest_city_exit(world) -> void:
	var best_pos := Vector2.INF
	var best_d := 1e20
	for o in world.objects:
		if is_instance_valid(o) and str(o.data.get("action", "")) == "exit":
			var d: float = o.position.distance_to(world.player.position)
			if d < best_d:
				best_d = d
				best_pos = o.position
	if best_pos != Vector2.INF:
		world.set_waypoint(best_pos, "城门出口（出城进入商道）")
	else:
		EventBus.notify("请自行走出城门进入城外荒野，押镖目标会在城外出现。", "info")


func _spawn_escort_in_wild(world) -> void:
	var t := escort_active()
	if t.is_empty() or str(t.get("stage", "")) != "reach_wild":
		return
	# 在城外玩家前方生成 4~5 名押镖劫匪与交货点
	var base_dir := Vector2(1, 0).rotated(randf() * TAU)
	var anchor: Vector2 = world._free_spot_near(world.player.position + base_dir * 220.0) if world.has_method("_free_spot_near") else world.player.position + base_dir * 200.0
	var templates := ["thug", "docker_ghoul", "cultist", "mad_beyonder"]
	var spawned := 0
	for i in range(int(t["bandit_total"])):
		var tid: String = templates[i % templates.size()]
		if GameData.enemy(tid).is_empty():
			tid = GameData.enemies.keys()[i % GameData.enemies.keys().size()]
		var pos := Vector2(anchor) + Vector2(randf_range(-45, 45), randf_range(-45, 45))
		var e = world._spawn_enemy(tid, pos, float(t.get("scale", 1.0)), true)
		if e != null:
			e.set_meta("escort_bandit", true)
			if "display_name" in e:
				e.display_name = "劫道悍匪"
			spawned += 1
	var drop_pos := Vector2(anchor) + base_dir * 130.0
	if world.has_method("is_walkable") and not world.is_walkable(drop_pos):
		drop_pos = Vector2(anchor)
	t["delivery_pos"] = [drop_pos.x, drop_pos.y]
	t["stage"] = "fight" if spawned > 0 else "deliver"
	t["remaining"] = maxi(spawned, 1 if spawned > 0 else 0)
	if spawned == 0:
		t["remaining"] = 0
	GameState.flags["escort_active"] = t
	world.set_waypoint(Vector2(anchor), "商道伏击点")
	world.notify("前方商道上尘土大起——%d 名劫道匪徒拦住了货车！拔枪护镖！" % spawned, "danger")


func on_enemy_killed(e) -> void:
	if e == null or not e.has_meta("escort_bandit"):
		return
	var t := escort_active()
	if t.is_empty() or str(t.get("stage", "")) != "fight":
		return
	t["remaining"] = maxi(0, int(t.get("remaining", 1)) - 1)
	GameState.flags["escort_active"] = t
	var world = Engine.get_main_loop().current_scene
	if world != null and "world" in world and world.world != null:
		var w = world.world
		if int(t["remaining"]) > 0:
			w.notify("押镖战斗：还剩 %d 名劫匪未倒下！" % int(t["remaining"]), "combat")
		else:
			t["stage"] = "deliver"
			GameState.flags["escort_active"] = t
			var dp: Array = t.get("delivery_pos", [w.player.position.x, w.player.position.y])
			w.set_waypoint(Vector2(float(dp[0]), float(dp[1])), "商队交货点")
			w.notify("匪徒已被击退！押送货车前往交货点交付货物领尾款。", "good")


func on_world_ready(world) -> void:
	if world == null:
		return
	var t := escort_active()
	if t.is_empty():
		return
	if str(t.get("stage", "")) == "reach_wild" and str(world.mode) == "overworld":
		_spawn_escort_in_wild(world)
	elif str(t.get("stage", "")) == "deliver":
		var dp: Array = t.get("delivery_pos", [])
		if dp.size() == 2 and str(world.mode) == "overworld":
			world.set_waypoint(Vector2(float(dp[0]), float(dp[1])), "商队交货点")


func tick_world(world, _delta: float) -> void:
	if world == null or not is_instance_valid(world.player):
		return
	var t := escort_active()
	if t.is_empty():
		return
	if str(t.get("stage", "")) == "deliver" and str(world.mode) == "overworld":
		var dp: Array = t.get("delivery_pos", [])
		if dp.size() == 2:
			var target := Vector2(float(dp[0]), float(dp[1]))
			if world.player.position.distance_to(target) < 62.0:
				complete_escort(world)


func complete_escort(world) -> Dictionary:
	var t := escort_active()
	if t.is_empty():
		return {"ok": false}
	var pay := int(t.get("payout", 100))
	GameState.money += pay
	GameState.stats_counters["money_earned"] = int(GameState.stats_counters.get("money_earned", 0)) + pay
	GameState.stats_counters["escort_done"] = int(GameState.stats_counters.get("escort_done", 0)) + 1
	GameState.flags.erase("escort_active")
	Progression.register_acting("guard", 2.5)
	Sfx.play("levelup", 0.85)
	if world != null and is_instance_valid(world.player):
		world.float_text(world.player.position + Vector2(0, -34), "押镖交付成功 +%d 便士" % pay, Color(1.0, 0.85, 0.35), 18)
		world.notify("商队货主清点完货物后大喜：尾款 %s 当场结清！（定金加尾款共赚 %s）" % [fmt(pay), fmt(pay + int(t.get("deposit", 0)))], "legend")
	return {"ok": true, "payout": pay}
