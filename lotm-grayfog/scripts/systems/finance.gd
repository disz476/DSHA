class_name Finance
extends RefCounted
## 银行、股票、拍卖与跨国交通。
## 全部状态放在 GameState（随存档），规则与随机游走集中在这里，UI 只负责展示。

const STOCK_HISTORY_MAX := 24


static func ensure_state() -> void:
	if typeof(GameState.stock_prices) != TYPE_DICTIONARY or (GameState.stock_prices as Dictionary).is_empty():
		GameState.stock_prices = {}
		for s in MetaProgress.stocks():
			GameState.stock_prices[str(s.get("id", ""))] = {
				"price": float(s.get("price", 20.0)),
				"prev": float(s.get("price", 20.0)),
				"history": [],
			}
	if typeof(GameState.stocks) != TYPE_DICTIONARY:
		GameState.stocks = {}
	if typeof(GameState.bank) != TYPE_DICTIONARY:
		GameState.bank = {}
	if typeof(GameState.auction) != TYPE_DICTIONARY:
		GameState.auction = {}
	if typeof(GameState.transport_log) != TYPE_ARRAY:
		GameState.transport_log = []


static func price(stock_id: String) -> float:
	ensure_state()
	var st: Dictionary = GameState.stock_prices.get(stock_id, {})
	return float(st.get("price", 20.0))


static func change_pct(stock_id: String) -> float:
	ensure_state()
	var st: Dictionary = GameState.stock_prices.get(stock_id, {})
	var prev := float(st.get("prev", 1.0))
	if prev <= 0.0:
		return 0.0
	return (float(st.get("price", prev)) - prev) / prev * 100.0


static func hourly() -> void:
	ensure_state()
	for s in MetaProgress.stocks():
		var sid := str(s.get("id", ""))
		var st: Dictionary = GameState.stock_prices.get(sid, {"price": float(s.get("price", 20.0)), "prev": float(s.get("price", 20.0)), "history": []})
		var vol := float(s.get("vol", 0.06))
		var drift := 0.0
		# 世界局势影响：繁荣地区相关行业更容易上涨
		var rid := "backlund" if sid in ["stock_bsc", "stock_pps"] else ("tingen" if sid == "stock_tct" else "trier")
		var region: Dictionary = WorldSim.regions.get(rid, {}) if WorldSim != null else {}
		if not region.is_empty():
			drift += (float(region.get("prosperity", 50)) - 50.0) * 0.0008
		# 早报内部消息风向（仅在购买早报当天的游戏日内生效）
		if int(GameState.flags.get("stock_tip_day", -99)) == int(WorldClock.day_index()) and str(GameState.flags.get("stock_tip_id", "")) == sid:
			drift += float(GameState.flags.get("stock_tip_drift", 0.0))
		var r := randf_range(-1.0, 1.0)
		var p := float(st.get("price", 20.0)) * (1.0 + r * vol * 0.22 + drift)
		p = clampf(p, float(s.get("price", 20.0)) * 0.25, float(s.get("price", 20.0)) * 4.0)
		st["prev"] = float(st.get("price", p))
		st["price"] = p
		var hist: Array = st.get("history", [])
		hist.append(p)
		while hist.size() > STOCK_HISTORY_MAX:
			hist.pop_front()
		st["history"] = hist
		GameState.stock_prices[sid] = st


static func daily() -> void:
	ensure_state()
	# 存款利息
	for bank_id in GameState.bank.keys():
		var amount := int(GameState.bank[bank_id])
		var bdef := _bank_def(str(bank_id))
		var rate := float(bdef.get("rate", 0.006))
		GameState.bank[bank_id] = amount + int(floor(float(amount) * rate))
	_auction_daily()


static func _bank_def(id: String) -> Dictionary:
	for b in MetaProgress.banks():
		if str(b.get("id", "")) == id:
			return b
	return {}


static func deposit(bank_id: String, amount: int) -> Dictionary:
	if amount <= 0 or GameState.money < amount:
		return {"ok": false, "message": "便士不够。"}
	GameState.money -= amount
	GameState.bank[bank_id] = int(GameState.bank.get(bank_id, 0)) + amount
	EventBus.notify("存入 %d 便士到%s。" % [amount, str(_bank_def(bank_id).get("name", "银行"))], "trade")
	return {"ok": true}


static func withdraw(bank_id: String, amount: int) -> Dictionary:
	var have := int(GameState.bank.get(bank_id, 0))
	if amount <= 0 or have < amount:
		return {"ok": false, "message": "存款不足。"}
	GameState.bank[bank_id] = have - amount
	GameState.money += amount
	EventBus.notify("从%s取出 %d 便士。" % [str(_bank_def(bank_id).get("name", "银行")), amount], "trade")
	return {"ok": true}


static func buy_stock(stock_id: String, shares: int) -> Dictionary:
	if shares <= 0:
		return {"ok": false, "message": "数量不对。"}
	var cost := int(ceil(price(stock_id) * shares))
	if GameState.money < cost:
		return {"ok": false, "message": "便士不够（需要 %d）。" % cost}
	GameState.money -= cost
	var h: Dictionary = GameState.stocks.get(stock_id, {"shares": 0, "cost": 0})
	h["shares"] = int(h.get("shares", 0)) + shares
	h["cost"] = int(h.get("cost", 0)) + cost
	GameState.stocks[stock_id] = h
	EventBus.notify("买入 %d 股，花费 %d 便士。" % [shares, cost], "trade")
	return {"ok": true}


static func sell_stock(stock_id: String, shares: int) -> Dictionary:
	var h: Dictionary = GameState.stocks.get(stock_id, {"shares": 0, "cost": 0})
	var owned := int(h.get("shares", 0))
	if shares <= 0 or owned < shares:
		return {"ok": false, "message": "没有这么多股票。"}
	var gain := int(floor(price(stock_id) * shares))
	GameState.money += gain
	h["shares"] = owned - shares
	if int(h["shares"]) <= 0:
		GameState.stocks.erase(stock_id)
	else:
		GameState.stocks[stock_id] = h
	EventBus.notify("卖出 %d 股，得到 %d 便士。" % [shares, gain], "trade")
	return {"ok": true}


static func portfolio_value() -> int:
	ensure_state()
	var total := 0
	for sid in GameState.stocks.keys():
		total += int(price(str(sid)) * int(GameState.stocks[sid].get("shares", 0)))
	return total


# ------------------------------------------------------------------ 拍卖

const RIVALS := ["戴面具的绅士", "胖胖的银行家", "穿丧服的寡妇", "退役的海军上校",
	"钟表匠", "收藏家老霍尔", "一位代理人", "戴单片眼镜的先生"]
const AUCTION_CYCLE := 3
const CONSIGN_COMMISSION := 0.1


static func _rival_for(lot_id: String, cycle: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(lot_id) * 131 + cycle * 7919
	var name := str(RIVALS[rng.randi_range(0, RIVALS.size() - 1)])
	return {"name": name, "mul": rng.randf_range(1.3, 2.4), "eager": rng.randf_range(0.15, 0.6)}


static func auction_state() -> Array:
	ensure_state()
	var day := WorldClock.day_index()
	if GameState.auction.is_empty():
		for lot in MetaProgress.auction_lots():
			var lid0 := str(lot.get("id", ""))
			var rv0 := _rival_for(lid0, 0)
			GameState.auction[lid0] = {
				"bid": 0, "bidder": "", "bidder_name": "", "ends": day + AUCTION_CYCLE,
				"sold": false, "cycle": 0, "history": [],
				"rival": str(rv0["name"]), "rival_max": int(float(lot.get("base", 100)) * float(rv0["mul"])),
			}
	var out: Array = []
	for lot in MetaProgress.auction_lots():
		var lid := str(lot.get("id", ""))
		var st: Dictionary = GameState.auction.get(lid, {})
		var d: Dictionary = lot.duplicate(true)
		d["bid"] = int(st.get("bid", 0))
		d["bidder"] = str(st.get("bidder", ""))
		d["bidder_name"] = str(st.get("bidder_name", ""))
		d["ends"] = int(st.get("ends", day + AUCTION_CYCLE))
		d["sold"] = bool(st.get("sold", false))
		d["cycle"] = int(st.get("cycle", 0))
		d["history"] = (st.get("history", []) as Array).duplicate()
		d["rival"] = str(st.get("rival", ""))
		d["rival_max"] = int(st.get("rival_max", 0))
		d["current"] = maxi(int(lot.get("base", 100)), int(st.get("bid", 0)))
		d["buyout"] = int(float(lot.get("base", 100)) * 1.8)
		d["days_left"] = maxi(0, int(d["ends"]) - day)
		out.append(d)
	return out


static func bid(lot_id: String, amount: int) -> Dictionary:
	ensure_state()
	var st: Dictionary = GameState.auction.get(lot_id, {})
	if st.is_empty():
		return {"ok": false, "message": "拍品不存在。"}
	if bool(st.get("sold", false)):
		return {"ok": false, "message": "这件已经成交了。"}
	var lot := _lot_def(lot_id)
	var base := int(lot.get("base", 100))
	var min_bid := maxi(base, int(st.get("bid", 0)) + maxi(5, int(base * 0.05)))
	if amount < min_bid:
		return {"ok": false, "message": "出价至少 %d。" % min_bid}
	if GameState.money < amount:
		return {"ok": false, "message": "便士不够。"}
	var hist: Array = st.get("history", [])
	if str(st.get("bidder", "")) == "player":
		GameState.money += int(st.get("bid", 0))
	GameState.money -= amount
	st["bid"] = amount
	st["bidder"] = "player"
	st["bidder_name"] = GameState.player_name
	hist.append("第 %d 天：你出价 %d" % [WorldClock.day_index(), amount])
	# 场内对手：只要还没到他的心理价位，就可能立刻压过
	var rival_max := int(st.get("rival_max", 0))
	if amount < rival_max and randf() < 0.65:
		var raise := amount + maxi(10, int(base * 0.12))
		raise = mini(raise, rival_max)
		if raise > amount:
			st["bid"] = raise
			st["bidder"] = "rival"
			st["bidder_name"] = str(st.get("rival", "场内买家"))
			hist.append("第 %d 天：%s 加价到 %d" % [WorldClock.day_index(), str(st.get("rival", "")), raise])
			st["history"] = hist
			GameState.auction[lot_id] = st
			GameState.money += amount
			return {"ok": true, "outbid": true, "message": "%s 立刻加价到 %d。你的钱已退回。" % [str(st.get("rival", "")), raise]}
	st["history"] = hist
	GameState.auction[lot_id] = st
	return {"ok": true, "outbid": false, "message": "你暂时领先（%d 便士）。" % amount}


static func buyout(lot_id: String) -> Dictionary:
	ensure_state()
	var st: Dictionary = GameState.auction.get(lot_id, {})
	if st.is_empty():
		return {"ok": false, "message": "拍品不存在。"}
	var lot := _lot_def(lot_id)
	var cost := int(float(lot.get("base", 100)) * 1.8)
	if GameState.money < cost:
		return {"ok": false, "message": "一口价需要 %d 便士。" % cost}
	GameState.money -= cost
	if str(st.get("bidder", "")) == "player":
		GameState.money += int(st.get("bid", 0))
	st["sold"] = true
	st["bidder"] = "player"
	st["bidder_name"] = GameState.player_name
	var hist: Array = st.get("history", [])
	hist.append("第 %d 天：你以一口价 %d 拍下" % [WorldClock.day_index(), cost])
	st["history"] = hist
	GameState.auction[lot_id] = st
	GameState.add_item(str(lot.get("item", "mat_book")), 1)
	EventBus.notify("你以一口价拍下了「%s」。" % str(lot.get("name", "")), "legend")
	return {"ok": true}


static func _lot_def(id: String) -> Dictionary:
	for lot in MetaProgress.auction_lots():
		if str(lot.get("id", "")) == id:
			return lot
	return {}


# ------------------------------------------------------------------ 玩家寄售

static func _consign_root() -> Array:
	var r = GameState.flags.get("auction_consign", null)
	if typeof(r) != TYPE_ARRAY:
		r = []
		GameState.flags["auction_consign"] = r
	return r


static func consign_state() -> Array:
	return _consign_root()


static func consign(item_id: String, count: int = 1) -> Dictionary:
	var it: Dictionary = GameData.item(item_id)
	if it.is_empty():
		return {"ok": false, "message": "没有这件东西。"}
	if str(it.get("category", "")) in ["quest", "uniqueness", "potion"]:
		return {"ok": false, "message": "拍卖行不收这种东西。"}
	if not GameState.has_item(item_id, count):
		return {"ok": false, "message": "你没有这么多。"}
	var base := maxi(20, int(round(Economy.buy_price(item_id) * 0.9)))
	GameState.remove_item(item_id, count)
	var day := WorldClock.day_index()
	var cid := "c%d_%d" % [day, randi() % 100000]
	var rv := _rival_for(cid, day)
	var arr := _consign_root()
	arr.append({
		"id": cid, "item": item_id, "count": count, "name": str(it.get("name", item_id)),
		"base": base, "bid": 0, "bidder": "", "bidder_name": "", "ends": day + AUCTION_CYCLE,
		"rival": str(rv["name"]), "rival_max": int(float(base) * float(rv["mul"])),
		"history": [], "done": false, "day": day,
	})
	EventBus.notify("「%s」×%d 已交给拍卖行寄售，起拍价 %d，%d 天后结算（成交扣一成佣金）。" % [
		str(it.get("name", item_id)), count, base, AUCTION_CYCLE], "trade")
	EventBus.inventory_changed.emit()
	return {"ok": true, "message": "已寄售。"}


static func cancel_consign(cid: String) -> Dictionary:
	var arr := _consign_root()
	for i in range(arr.size()):
		var e: Dictionary = arr[i]
		if str(e.get("id", "")) == cid:
			if int(e.get("bid", 0)) > 0:
				return {"ok": false, "message": "已经有人出价，撤不回来了。"}
			GameState.add_item(str(e.get("item", "")), int(e.get("count", 1)))
			arr.remove_at(i)
			EventBus.notify("撤回了寄售的「%s」。" % str(e.get("name", "")), "trade")
			EventBus.inventory_changed.emit()
			return {"ok": true, "message": "已撤回。"}
	return {"ok": false, "message": "找不到这件寄售。"}


static func _auction_daily() -> void:
	var day := WorldClock.day_index()
	for lid in GameState.auction.keys():
		var st: Dictionary = GameState.auction[lid]
		if bool(st.get("sold", true)):
			continue
		var lot := _lot_def(str(lid))
		var base := int(lot.get("base", 100))
		var hist: Array = st.get("history", [])
		# 场内对手自己也会出价
		if str(st.get("bidder", "")) != "player" and randf() < 0.3:
			var rival_max := int(st.get("rival_max", 0))
			var cur := int(st.get("bid", 0))
			if rival_max > cur:
				var offer := maxi(base, cur + maxi(5, int(base * 0.08)))
				offer = mini(offer, rival_max)
				st["bid"] = offer
				st["bidder"] = "rival"
				st["bidder_name"] = str(st.get("rival", "场内买家"))
				hist.append("第 %d 天：%s 出价 %d" % [day, str(st.get("rival", "")), offer])
		if day >= int(st.get("ends", 999999)):
			if str(st.get("bidder", "")) == "player":
				GameState.add_item(str(lot.get("item", "mat_book")), 1)
				EventBus.notify("拍卖结束：你以 %d 便士拍得「%s」。" % [int(st.get("bid", 0)), str(lot.get("name", ""))], "good")
			elif str(st.get("bidder", "")) == "rival":
				EventBus.notify("拍卖结束：「%s」被%s以 %d 便士拍走。" % [str(lot.get("name", "")),
					str(st.get("bidder_name", "场内买家")), int(st.get("bid", 0))], "info")
			else:
				EventBus.notify("「%s」流拍，下一轮重新开拍。" % str(lot.get("name", "")), "info")
			# 重新开拍
			var cycle := int(st.get("cycle", 0)) + 1
			var rv := _rival_for(str(lid), cycle)
			st = {
				"bid": 0, "bidder": "", "bidder_name": "", "ends": day + AUCTION_CYCLE,
				"sold": false, "cycle": cycle, "history": [],
				"rival": str(rv["name"]), "rival_max": int(float(base) * float(rv["mul"])),
			}
		else:
			st["history"] = hist
		GameState.auction[lid] = st
	# 玩家寄售结算
	var arr := _consign_root()
	for i in range(arr.size() - 1, -1, -1):
		var e: Dictionary = arr[i]
		if bool(e.get("done", false)):
			continue
		var hist2: Array = e.get("history", [])
		if str(e.get("bidder", "")) == "" and randf() < 0.35:
			var rmax := int(e.get("rival_max", 0))
			var cur2 := int(e.get("bid", 0))
			if rmax > cur2:
				var offer2 := mini(maxi(int(e.get("base", 1)), cur2 + 3), rmax)
				e["bid"] = offer2
				e["bidder"] = "rival"
				e["bidder_name"] = str(e.get("rival", "场内买家"))
				hist2.append("第 %d 天：%s 出价 %d" % [day, str(e.get("rival", "")), offer2])
				e["history"] = hist2
		if day >= int(e.get("ends", 999999)):
			if str(e.get("bidder", "")) != "":
				var gross := int(e.get("bid", 0)) * int(e.get("count", 1))
				var net := int(round(gross * (1.0 - CONSIGN_COMMISSION)))
				GameState.money += net
				EventBus.notify("寄售成交：「%s」×%d 以 %d 拍出，扣佣金后到手 %d 便士。" % [
					str(e.get("name", "")), int(e.get("count", 1)), gross, net], "trade")
			else:
				GameState.add_item(str(e.get("item", "")), int(e.get("count", 1)))
				EventBus.notify("寄售流拍：「%s」×%d 退回你的背包。" % [str(e.get("name", "")), int(e.get("count", 1))], "warn")
			arr.remove_at(i)


# ------------------------------------------------------------------ 交通

static func travel_options(from_region: String) -> Array:
	return TransitSystem.travel_options(from_region)


static func travel(map_id: String, world) -> Dictionary:
	return TransitSystem.start_journey(world, map_id)
