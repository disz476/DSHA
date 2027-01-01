class_name Economy
extends RefCounted
## 经济：价格由「基础价 × 地区供需 × 稀有度」决定，买卖都走这里，方便平衡。

const SELL_RATIO := 0.42


static func buy_price(item_id: String, region_id: String = "") -> int:
	var it: Dictionary = GameData.item(item_id)
	if it.is_empty():
		return 0
	if region_id == "":
		region_id = GameState.zone_region
	var base := float(it.get("price", 10))
	var cat := str(it.get("category", "material"))
	var mod := WorldSim.price_modifier(region_id, cat)
	var rarity := int(it.get("rarity", 1))
	var rarity_mul := 1.0 + float(rarity - 1) * 0.12
	return maxi(1, int(round(base * mod * rarity_mul)))


static func sell_price(item_id: String, region_id: String = "") -> int:
	return maxi(1, int(round(buy_price(item_id, region_id) * SELL_RATIO)))


static func buy(item_id: String, count: int = 1) -> Dictionary:
	var price := buy_price(item_id) * count
	if GameState.money < price:
		return {"ok": false, "message": "钱不够（需要 %d 便士）。" % price}
	var added := GameState.add_item(item_id, count)
	if added < count:
		if added > 0:
			GameState.remove_item(item_id, added)
		return {"ok": false, "message": "背包放不下了。"}
	GameState.money -= price
	EventBus.notify("买下 %s ×%d，花费 %d 便士。" % [
		str(GameData.item(item_id).get("name", item_id)), count, price], "trade")
	EventBus.inventory_changed.emit()
	return {"ok": true, "price": price}


static func sell(item_id: String, count: int = 1) -> Dictionary:
	if not GameState.has_item(item_id, count):
		return {"ok": false, "message": "你没有这么多。"}
	var price := sell_price(item_id) * count
	GameState.remove_item(item_id, count)
	GameState.money += price
	EventBus.notify("卖出 %s ×%d，得到 %d 便士。" % [
		str(GameData.item(item_id).get("name", item_id)), count, price], "trade")
	EventBus.inventory_changed.emit()
	return {"ok": true, "price": price}


static func shop_stock_for(npc = null) -> Array:
	## 返回 [{id, price, stock}]，供商店面板直接渲染。
	var ids: Array = []
	if npc != null and "shop_stock" in npc and not (npc.shop_stock as Array).is_empty():
		ids = npc.shop_stock.duplicate()
	else:
		var shop_type := ""
		if npc != null and "data" in npc and typeof(npc.data) == TYPE_DICTIONARY:
			shop_type = str((npc.data.get("poi", {}) as Dictionary).get("shop_type", ""))
		var allowed := ["consumable", "material", "mystic_material", "equipment", "ammo"]
		match shop_type:
			"gun": allowed = ["equipment", "ammo"]
			"potion": allowed = ["potion", "consumable", "mystic_material"]
			"book": allowed = ["document", "mystic_material", "material"]
			"food": allowed = ["consumable"]
		var pool: Array = []
		for id in GameData.items.keys():
			var it: Dictionary = GameData.items[id]
			if str(it.get("category", "")) in allowed:
				if int(it.get("rarity", 1)) <= 3:
					pool.append(id)
		pool.sort()
		for i in range(mini(18, pool.size())):
			ids.append(str(pool[(i * 41 + 7) % pool.size()]))
		# 食物：默认商店与餐馆都保证有货（餐馆只卖食物）
		var foods: Array = []
		for id in GameData.items.keys():
			var it2: Dictionary = GameData.items[id]
			if (str(it2.get("category", "")) == "consumable" and float(it2.get("food_value", 0.0)) > 0.0) or ("ingredient" in (it2.get("tags", []) as Array)):
				foods.append(str(id))
		foods.sort()
		if shop_type == "food":
			ids.clear()
			for fid in foods:
				if int(GameData.item(str(fid)).get("rarity", 1)) <= 3 and str(GameData.item(str(fid)).get("category", "")) == "consumable":
					ids.append(str(fid))
			# 食材原料一并上架，保证买齐能做家常菜
			for fid_raw in foods:
				var raw_it: Dictionary = GameData.item(str(fid_raw))
				if "ingredient" in (raw_it.get("tags", []) as Array) and not str(fid_raw) in ids:
					ids.append(str(fid_raw))
		else:
			for k in range(mini(4, foods.size())):
				var fid2 := str(foods[(k * 3) % foods.size()])
				if not fid2 in ids:
					ids.append(fid2)
	var out: Array = []
	for id in ids:
		if GameData.item(str(id)).is_empty():
			continue
		out.append({"id": str(id), "price": buy_price(str(id)), "sell": sell_price(str(id))})
	out.sort_custom(func(a, b): return int(a["price"]) < int(b["price"]))
	return out


# ------------------------------------------------------------------ 商店（库存 / 折扣 / 议价 / 批量）

static func shop_key(target) -> String:
	if target == null:
		return "default"
	if "obj_id" in target:
		return "poi_%s" % str(target.obj_id)
	if "npc_id" in target:
		return "npc_%s" % str(target.npc_id)
	return "default"


static func _shop_state() -> Dictionary:
	var st = GameState.flags.get("shop_state", null)
	var day := WorldClock.day_index()
	if typeof(st) != TYPE_DICTIONARY or int((st as Dictionary).get("day", -1)) != day:
		st = {"day": day, "stock": {}, "haggle": {}}
		GameState.flags["shop_state"] = st
	return st


static func _base_stock(target, item_id: String) -> int:
	var it: Dictionary = GameData.item(item_id)
	var rarity := int(it.get("rarity", 1))
	var h: int = absi(hash("%s|%s|%d" % [shop_key(target), item_id, WorldClock.day_index()]))
	var lo := 6 - mini(4, rarity)
	return lo + (h % 4)


static func stock_of(target, item_id: String) -> int:
	var st := _shop_state()
	var stock: Dictionary = st.get("stock", {})
	var key := "%s|%s" % [shop_key(target), item_id]
	if not stock.has(key):
		stock[key] = _base_stock(target, item_id)
		st["stock"] = stock
	return int(stock[key])


static func _take_stock(target, item_id: String, count: int) -> void:
	var st := _shop_state()
	var stock: Dictionary = st.get("stock", {})
	var key := "%s|%s" % [shop_key(target), item_id]
	stock[key] = maxi(0, int(stock.get(key, _base_stock(target, item_id))) - count)
	st["stock"] = stock


static func rep_discount() -> float:
	## 声望与教会贡献带来的常驻折扣，最高 10%。
	var best := 0.0
	for fid in GameState.faction_rep.keys():
		best = maxf(best, float(GameState.faction_rep[fid]))
	return clampf((best - 10.0) / 500.0, 0.0, 0.06) + clampf(float(GameState.church_contribution) / 4000.0, 0.0, 0.04)


static func haggle_discount(target) -> float:
	var st := _shop_state()
	var h: Dictionary = st.get("haggle", {})
	var key := shop_key(target)
	if h.has(key) and bool((h[key] as Dictionary).get("ok", false)):
		return float((h[key] as Dictionary).get("mul", 1.0))
	return 1.0


static func discount_mul(target) -> float:
	return (1.0 - rep_discount()) * haggle_discount(target)


static func haggle_today(target) -> bool:
	var st := _shop_state()
	var h: Dictionary = st.get("haggle", {})
	return h.has(shop_key(target))


static func haggle(target) -> Dictionary:
	var st := _shop_state()
	var h: Dictionary = st.get("haggle", {})
	var key := shop_key(target)
	if h.has(key):
		return {"ok": false, "message": "今天已经和这家店谈过了。"}
	var chance := clampf(0.28 + float(GameState.attrs.get("luck", 5)) * 0.03
		+ float(GameState.attrs.get("will", 5)) * 0.02, 0.2, 0.85)
	if randf() <= chance:
		h[key] = {"ok": true, "mul": 0.86}
		st["haggle"] = h
		EventBus.notify("店主被你说动了：今天这家店全场再让 14%。", "good")
		return {"ok": true, "message": "议价成功：今天这家店再打 86 折。"}
	h[key] = {"ok": false, "mul": 1.0}
	st["haggle"] = h
	EventBus.notify("店主翻了个白眼，一分钱也不让。", "warn")
	return {"ok": false, "message": "议价失败。"}


static func shop_price(target, item_id: String) -> int:
	return maxi(1, int(round(float(buy_price(item_id)) * discount_mul(target))))


static func buy_from(target, item_id: String, count: int = 1) -> Dictionary:
	var stock := stock_of(target, item_id)
	if stock <= 0:
		return {"ok": false, "message": "今天卖完了，明天再来。"}
	count = clampi(count, 1, stock)
	var unit := shop_price(target, item_id)
	var price := unit * count
	if GameState.money < price:
		return {"ok": false, "message": "钱不够（需要 %d 便士）。" % price}
	var added := GameState.add_item(item_id, count)
	if added < count:
		if added > 0:
			GameState.remove_item(item_id, added)
		return {"ok": false, "message": "背包放不下了。"}
	GameState.money -= price
	_take_stock(target, item_id, count)
	EventBus.notify("买下 %s ×%d，花费 %d 便士。" % [str(GameData.item(item_id).get("name", item_id)), count, price], "trade")
	EventBus.inventory_changed.emit()
	return {"ok": true, "price": price, "count": count}


static func sell_to(item_id: String, count: int = 1) -> Dictionary:
	if not GameState.has_item(item_id, count):
		return {"ok": false, "message": "你没有这么多。"}
	var price := sell_price(item_id) * count
	GameState.remove_item(item_id, count)
	GameState.money += price
	EventBus.notify("卖出 %s ×%d，得到 %d 便士。" % [str(GameData.item(item_id).get("name", item_id)), count, price], "trade")
	EventBus.inventory_changed.emit()
	return {"ok": true, "price": price}
