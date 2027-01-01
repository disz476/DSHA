extends Node
## 交通系统（autoload：TransitSystem）
## 原著向公共交通：城内出租马车、城际蒸汽列车、国际联运列车与远洋/内河蒸汽船。
## 取消“点按钮直接瞬移到别的地图”：购票后进入真实车厢/船舱场景，玩家在车厢内走动、看窗外流动风景、
## 与乘客乘务员互动、遇到旅途插曲，列车到站鸣笛停靠后才能从车门下车。

signal journey_updated
signal journey_arrived

var active_journey: Dictionary = {}
var _chug_cd: float = 0.0

const NON_PUBLIC_REGIONS := ["spirit_world", "forsaken_land", "dream"]
const NON_PUBLIC_MAPS := [
	"god_realm", "dream_arena", "rift_arena", "cult_ritual",
	"aurora_hq", "psych_alchemy", "rose_school", "black_emperor",
]

const TRAIN_GROUPS := {
	"tingen": "廷根", "tingen_east": "廷根", "tingen_north": "廷根",
	"backlund_bridge": "贝克兰德", "backlund_east": "贝克兰德", "backlund_north": "贝克兰德",
	"backlund_south": "贝克兰德", "backlund_west": "贝克兰德", "st_selena_cathedral": "贝克兰德",
	"constantin": "康斯顿", "pridemoor": "普利兹港", "winter_sanctuary": "凛冬圣堂",
	"trier": "特里尔", "st_millom": "圣密隆", "feynapotter_city": "费内波特",
	"lenburg_city": "艾萨拉", "masi_city": "马锡", "segall_city": "塞加尔",
	"gold_coast": "黄金海岸",
}


func reset_state() -> void:
	active_journey = {}
	_chug_cd = 0.0


func is_in_transit() -> bool:
	return not active_journey.is_empty()


func is_public_destination(mid: String) -> bool:
	if not GameData.fixed_maps.has(mid):
		return false
	if mid in NON_PUBLIC_MAPS:
		return false
	var m: Dictionary = GameData.fixed_maps[mid]
	if (bool(m.get("interior", false)) and mid != "st_selena_cathedral") or bool(m.get("public_transit_off", false)):
		return false
	if str(m.get("region", "")) in NON_PUBLIC_REGIONS:
		return false
	return true


func city_group(mid: String) -> String:
	return str(TRAIN_GROUPS.get(mid, mid))


func _region_of_map(mid: String) -> String:
	return str(GameData.fixed_maps.get(mid, {}).get("region", ""))


func _same_nation(a: String, b: String) -> bool:
	var la := TRAIN_GROUPS.keys()
	# 鲁恩境内互通铁路：廷根、贝克兰德、康斯顿、普利兹港、凛冬圣堂
	var loen_groups := ["廷根", "贝克兰德", "康斯顿", "普利兹港", "凛冬圣堂"]
	var ga := city_group(a)
	var gb := city_group(b)
	if ga in loen_groups and gb in loen_groups:
		return true
	# 自由城邦联盟三国相邻铁路
	var south_alliance := ["艾萨拉", "马锡", "塞加尔"]
	if ga in south_alliance and gb in south_alliance:
		return true
	return la.size() >= 0 and _region_of_map(a) == _region_of_map(b) and _region_of_map(a) in ["intis", "feysac", "feynapotter"]


func _known_train_pair(a: String, b: String) -> Dictionary:
	var pair := a + "|" + b
	var rev := b + "|" + a
	var table := {
		"tingen|backlund_north": [36, 5.0], "tingen|backlund_west": [36, 5.0], "tingen|backlund_bridge": [36, 5.0],
		"tingen|backlund_east": [36, 5.0], "tingen|backlund_south": [36, 5.0], "tingen|st_selena_cathedral": [36, 5.0],
		"tingen|constantin": [30, 3.5], "tingen|pridemoor": [32, 4.5], "constantin|pridemoor": [38, 6.0],
		"constantin|backlund_north": [48, 7.0], "pridemoor|backlund_west": [42, 6.5],
		"trier|backlund_west": [120, 18.0], "trier|backlund_north": [120, 18.0],
		"trier|st_millom": [110, 16.0], "trier|feynapotter_city": [90, 14.0],
		"pridemoor|bayam_port": [0, 0.0],
	}
	if table.has(pair):
		var v: Array = table[pair]
		return {"cost": int(v[0]), "hours": float(v[1])}
	if table.has(rev):
		var v2: Array = table[rev]
		return {"cost": int(v2[0]), "hours": float(v2[1])}
	return {}


func _sea_route(a: String, b: String) -> Dictionary:
	var s := min_str(a, b) + "|" + max_str(a, b)
	var seas := {
		"bayam_port|pridemoor": [140, 36.0], "bayam_port|storm_abyss": [150, 38.0],
		"pridemoor|storm_abyss": [160, 42.0], "bayam_port|gold_coast": [200, 54.0],
		"gold_coast|pridemoor": [220, 60.0],
	}
	# 双方向字典键可能顺序不同，显式列两条
	var table := {
		"bayam_port|pridemoor": [140, 36.0], "pridemoor|bayam_port": [140, 36.0],
		"bayam_port|storm_abyss": [150, 38.0], "storm_abyss|bayam_port": [150, 38.0],
		"pridemoor|storm_abyss": [160, 42.0], "storm_abyss|pridemoor": [160, 42.0],
		"bayam_port|gold_coast": [200, 54.0], "gold_coast|bayam_port": [200, 54.0],
		"gold_coast|pridemoor": [220, 60.0], "pridemoor|gold_coast": [220, 60.0],
		"constantin|st_millom": [80, 12.0], "st_millom|constantin": [80, 12.0],
	}
	if table.has(s):
		var v: Array = table[s]
		return {"cost": int(v[0]), "hours": float(v[1]), "label": "远洋蒸汽船（固定安全航道）" if str(s).contains("gold_coast") or str(s).contains("bayam") else "蒸汽轮船"}
	return {}


func min_str(a: String, b: String) -> String:
	return a if a < b else b


func max_str(a: String, b: String) -> String:
	return a if a > b else b


func current_station_map(world) -> String:
	if world != null and is_instance_valid(world):
		if world.mode == "fixed":
			return str(world.map_id)
		if world.mode == "interior" and not world.interior_return.is_empty():
			var rmid := str(world.interior_return.get("map_id", ""))
			if GameData.fixed_maps.has(rmid):
				return rmid
	return str(GameState.active_zone) if GameData.fixed_maps.has(str(GameState.active_zone)) else ""


func travel_options(from_region: String, world = null) -> Array:
	var from_mid := current_station_map(world)
	if from_mid == "":
		# 兼容只传区域的调用（旧测试/外部脚本）：优先选该区域的代表性铁路/港枢纽
		var hubs := {"loen": "tingen", "backlund": "backlund_west", "bayam": "bayam_port", "intis": "trier",
			"feysac": "st_millom", "feynapotter": "feynapotter_city", "lunburg": "lenburg_city"}
		var hmid := str(hubs.get(from_region, ""))
		if hmid != "" and is_public_destination(hmid):
			from_mid = hmid
		else:
			for mid in GameData.fixed_maps.keys():
				if is_public_destination(str(mid)) and _region_of_map(str(mid)) == from_region and str(mid) != "st_selena_cathedral":
					from_mid = str(mid)
					break
	var out: Array = []
	if from_mid == "":
		return out
	var fg := city_group(from_mid)
	for m in GameData.fixed_maps.values():
		var mid := str(m.get("id", ""))
		if not is_public_destination(mid) or mid == from_mid:
			continue
		var tg := city_group(mid)
		if mid == "st_selena_cathedral" and fg == tg:
			# 同城步行即可去教堂，不必给同城重复马车？保留：原著可以坐出租马车去大教堂
			pass
		if fg == tg:
			# 同城不同街区：出租马车（也可直接走过去，地图引路）
			out.append({
				"id": mid, "name": str(m.get("name", mid)), "region": str(m.get("region", "")),
				"from_name": str(GameData.fixed_maps.get(from_mid, {}).get("name", from_mid)),
				"from_mid": from_mid, "mode_kind": "carriage", "mode": "出租马车（城内短途）",
				"hours": 0.35, "cost": 4, "ride_sec": 13.0, "station_note": "街角出租马车站",
			})
			continue
		var sea := _sea_route(from_mid, mid)
		if not sea.is_empty():
			out.append({
				"id": mid, "name": str(m.get("name", mid)), "region": str(m.get("region", "")),
				"from_name": str(GameData.fixed_maps.get(from_mid, {}).get("name", from_mid)),
				"from_mid": from_mid, "mode_kind": "ship", "mode": str(sea.get("label", "蒸汽轮船")),
				"hours": float(sea["hours"]), "cost": int(sea["cost"]),
				"ride_sec": 26.0 if int(sea["cost"]) < 180 else 32.0, "station_note": "码头客运栈桥",
			})
			continue
		# 铁路判定：鲁恩境内、自由城邦三国、或明列的国际联运线路（蒸汽火车+海运接驳）
		var known := _known_train_pair(from_mid, mid)
		if not known.is_empty() or _same_nation(from_mid, mid):
			if city_group(mid) == "黄金海岸" and city_group(from_mid) != "黄金海岸":
				continue
			var nat: bool = known.is_empty() and not _same_nation(from_mid, mid) and not (not known.is_empty() and int(known.get("cost", 0)) >= 80)
			if not known.is_empty():
				var c := int(known["cost"])
				var hrs := float(known["hours"])
				if c <= 0:
					continue
				out.append({
					"id": mid, "name": str(m.get("name", mid)), "region": str(m.get("region", "")),
					"from_name": str(GameData.fixed_maps.get(from_mid, {}).get("name", from_mid)),
					"from_mid": from_mid, "mode_kind": "train", "mode": "国际联运列车" if nat else "蒸汽列车",
					"hours": hrs, "cost": c, "ride_sec": 24.0 if nat else 21.0, "station_note": "蒸汽火车站台",
				})
			elif _same_nation(from_mid, mid):
				var d_dist := 0.0
				var pd := _pair_hours_heuristic(from_mid, mid)
				d_dist = pd
				var hrs2 := clampf(d_dist * 0.32 + 1.5, 2.5, 16.0)
				out.append({
					"id": mid, "name": str(m.get("name", mid)), "region": str(m.get("region", "")),
					"from_name": str(GameData.fixed_maps.get(from_mid, {}).get("name", from_mid)),
					"from_mid": from_mid, "mode_kind": "train", "mode": "蒸汽列车（国内）",
					"hours": snappedf(hrs2, 0.5), "cost": int(clampf(hrs2 * 7.0, 20.0, 80.0)),
					"ride_sec": 20.0, "station_note": "蒸汽火车站台",
				})
	out.sort_custom(func(a, b): return int(a["cost"]) < int(b["cost"]))
	return out


func _pair_hours_heuristic(a: String, b: String) -> float:
	var ha := a.hash() % 97
	var hb := b.hash() % 89
	return float(absi(int(ha) - int(hb)) % 26)


func fare_money_text(pennies: int) -> String:
	var soli := int(pennies / 12)
	var rem := pennies % 12
	if soli <= 0:
		return "%d 便士" % rem
	if rem <= 0:
		return "%d 苏勒" % soli
	return "%d 苏勒 %d 便士" % [soli, rem]


func start_journey(world, dest_mid: String, mode_kind: String = "") -> Dictionary:
	if is_in_transit() or world == null or not is_instance_valid(world):
		return {"ok": false, "message": "你已经在旅途之中了。"}
	if not is_public_destination(dest_mid):
		return {"ok": false, "message": "那个地方不通普通车马（秘境、灵界或隐秘圣所需要非凡方式前往）。"}
	var opts := travel_options(str(world.region_id), world)
	var chosen: Dictionary = {}
	for o in opts:
		if str(o.get("id", "")) == dest_mid and (mode_kind == "" or str(o.get("mode_kind", "")) == mode_kind):
			chosen = o
			break
	if chosen.is_empty():
		return {"ok": false, "message": "这里没有直达那儿的公共班次（先坐去对应枢纽港城中转）。"}
	var fare := int(chosen["cost"])
	var mk := str(chosen["mode_kind"])
	# 自有马车：城内或同城出租用自家车，免费且更快
	if mk == "carriage" and EstateSystem != null:
		var own: Dictionary = EstateSystem.best_carriage()
		if not own.is_empty():
			fare = 0
	if GameState.money < fare:
		return {"ok": false, "message": "车费不够（需 %s）。" % fare_money_text(fare)}
	GameState.money -= fare
	var dur := float(chosen["ride_sec"])
	if fare == 0 and mk == "carriage":
		dur *= 0.75
	var from_name := str(chosen.get("from_name", "当前车站"))
	var to_name := str(chosen.get("name", dest_mid))
	active_journey = {
		"from_mid": str(chosen.get("from_mid", world.map_id)), "from_name": from_name,
		"to_mid": dest_mid, "to_name": to_name,
		"mode_kind": mk, "mode_label": str(chosen.get("mode", mk)),
		"cost": fare, "hours": float(chosen.get("hours", 2.0)), "duration_sec": dur,
		"elapsed": 0.0, "clock_done": 0, "arrived": false, "events": [], "stops_name": str(chosen.get("station_note", "站台")),
		"at_sea": mk == "ship",
	}
	GameState.flags["in_transit"] = true
	GameState.flags["journey_return_pos"] = [world.player.position.x, world.player.position.y]
	Sfx.play("door", 0.8)
	if mk == "train":
		Sfx.play("boss", 0.35)  # 低沉蒸汽轰鸣起势
	elif mk == "ship":
		Sfx.play("boss", 0.28)
	else:
		Sfx.play("bell", 0.4)
	world.enter_vehicle_scene(active_journey)
	EventBus.notify("你登上了%s，从 %s 出发前往 %s。车内可以走动，看窗外风景或找乘务员聊天。" % [active_journey["mode_label"], from_name, to_name], "info")
	return {"ok": true, "message": "已登车出发"}


func tick_ride(delta: float, world) -> void:
	if active_journey.is_empty() or world == null or not is_instance_valid(world):
		return
	if world.mode != "vehicle":
		return
	if world.is_ui_blocking():
		return
	if not bool(active_journey.get("arrived", false)):
		active_journey["elapsed"] = float(active_journey.get("elapsed", 0.0)) + delta
		var dur := maxf(1.0, float(active_journey.get("duration_sec", 20.0)))
		var ratio := clampf(float(active_journey["elapsed"]) / dur, 0.0, 1.0)
		# 世界时钟随旅程真实推进（票价含途中简餐，不因长途航行把角色饿死）
		var total_min := int(round(float(active_journey.get("hours", 2.0)) * 60.0))
		var want_min := int(floor(total_min * ratio))
		var done_min := int(active_journey.get("clock_done", 0))
		if want_min > done_min:
			WorldClock.fast_forward(want_min - done_min)
			active_journey["clock_done"] = want_min
		# 车轮节奏声
		_chug_cd -= delta
		if _chug_cd <= 0.0:
			_chug_cd = 0.62 if str(active_journey.get("mode_kind", "")) == "train" else 1.15
			Sfx.play("step", 0.22)
		# 旅途事件：1/3 与 2/3 处各触发一次
		var evs: Array = active_journey.get("events", [])
		if ratio >= 0.33 and not evs.has(1):
			evs.append(1)
			_trigger_journey_event(1, world)
			journey_updated.emit()
			return
		elif ratio >= 0.68 and not evs.has(2):
			evs.append(2)
			_trigger_journey_event(2, world)
			journey_updated.emit()
			return
		if float(active_journey["elapsed"]) >= dur:
			active_journey["arrived"] = true
			_on_journey_arrived(world)
	journey_updated.emit()


func _on_journey_arrived(world) -> void:
	Sfx.play("bell", 0.85)
	if world.has_method("mark_vehicle_arrived"):
		world.mark_vehicle_arrived()
	EventBus.notify("「当——当——」%s 即将停靠：%s！请到车门处下车，或点击上方「下车抵达」。" % [str(active_journey.get("mode_label", "列车")), str(active_journey.get("to_name", ""))], "good")
	journey_arrived.emit()


func disembark(world) -> bool:
	if active_journey.is_empty():
		return false
	if not bool(active_journey.get("arrived", false)):
		if world != null and world.has_method("notify"):
			world.notify("车还没进站，车长会拦着你跳车的。坐稳看会儿风景吧。", "warn")
		return false
	var to_mid := str(active_journey.get("to_mid", "tingen"))
	var to_name := str(active_journey.get("to_name", to_mid))
	if world != null and world.get("hud") != null and world.hud.has_method("close_panel"):
		world.hud.close_panel()
	var cost := int(active_journey.get("cost", 0))
	var mode_kind := str(active_journey.get("mode_kind", "carriage"))
	var hrs := float(active_journey.get("hours", 1.0))
	active_journey = {}
	GameState.flags["in_transit"] = false
	if world.has_method("leave_vehicle_scene"):
		world.leave_vehicle_scene(to_mid)
	GameState.transport_log.append({"day": WorldClock.day_index(), "to": to_mid, "cost": cost})
	Progression.register_acting("travel", 0.4)
	Sfx.play("door", 0.9)
	EventBus.notify("你提着行李走下%s，踏上了 %s 的地面。旅途耗时约 %.1f 小时。" % [("列车" if mode_kind == "train" else ("轮船" if mode_kind == "ship" else "马车")), to_name, hrs], "good")
	# 老习惯文案用中文更清晰
	# （上面三元表达式可读，下面再补一条带站名的区域进入提示）
	return true


func _trigger_journey_event(stage: int, world) -> void:
	var mk := str(active_journey.get("mode_kind", "carriage"))
	var land := mk != "ship"
	var sub := absi(str(active_journey.get("to_mid", "")).hash()) % (3 if land else 2)
	var pick_idx := (stage - 1 + sub) % 3 if land else (3 + sub)
	var key := "%s|%d|%d" % [mk, stage, pick_idx]
	var ev := _event_def(pick_idx, key)
	if hud_ok(world) and world.hud.has_method("open_journey_event"):
		world.hud.open_journey_event(ev, self)


func hud_ok(world) -> bool:
	return world != null and world.get("hud") != null


func _event_def(pick: int, _key: String = "") -> Dictionary:
	var defs := [
		{
			"title": "过道里的茶车铃",
			"desc": "乘务员推着锃亮的锡制茶车从过道经过：『热红茶、柠檬塔，先生？旅途枯燥，来点热的吧。』",
			"options": [
				{"label": "要一杯加奶热茶与点心（2 便士）", "effect": "tea", "cost": 2},
				{"label": "点点头礼貌谢绝，继续看窗外", "effect": "rest_watch"},
			],
		},
		{
			"title": "邻座的手提箱",
			"desc": "对面的绅士把一只包着铁皮的旧皮箱抱得很紧。你注意到箱子缝隙里渗出极淡的暗红色雾气——普通人看不见那种颜色。",
			"options": [
				{"label": "不动声色地开启灵性感知观察", "effect": "inspect_case"},
				{"label": "换了离他远些的座位（谨慎保命）", "effect": "safe_seat"},
			],
		},
		{
			"title": "卖报童上了车",
			"desc": "一个背着帆布包的小男孩跑上车厢，怀里抱着一摞油墨未干的报纸：『号外！《鲁恩早报》与港口行情，只要 1 便士！』",
			"options": [
				{"label": "买一份报纸读读（1 便士）", "effect": "buy_paper", "cost": 1},
				{"label": "笑着摆摆手", "effect": "rest_watch"},
			],
		},
		{
			"title": "风暴擦过舷窗",
			"desc": "船身忽然被一记侧浪抬了起来，舱顶的铜灯剧烈摇晃。水手在外面吼着调整帆索，远处的雷云像一堵黑墙。",
			"options": [
				{"label": "扶稳把手，沉心默念风暴之主的尊名稳住心神", "effect": "storm_pray"},
				{"label": "牢牢抓住床柱，凭身体硬扛过去", "effect": "storm_brace"},
			],
		},
		{
			"title": "角落里的骨珠低语",
			"desc": "夜里走廊尽头坐着一个穿旧呢外套的搭船客，正对着空无一人的角落低声念叨，手里捻着一串灰白色的骨珠。",
			"options": [
				{"label": "用灵视远远瞥一眼那串骨珠", "effect": "inspect_beads"},
				{"label": "当作没看见，绕开回座位", "effect": "safe_seat"},
			],
		},
	]
	return defs[clampi(pick, 0, defs.size() - 1)]


func apply_event_option(opt: Dictionary, world) -> String:
	var eff := str(opt.get("effect", "rest_watch"))
	var cost := int(opt.get("cost", 0))
	if cost > 0 and GameState.money < cost:
		return "你摸了摸口袋——便士不够。乘务员微笑着走开了。"
	if cost > 0:
		GameState.money -= cost
	match eff:
		"tea":
			Sfx.play("eat", 0.7)
			GameState.hunger = minf(100.0, GameState.hunger + 12.0)
			GameState.change_sanity(5.0)
			player_restore_spirit(10.0)
			return "热茶下肚，胸腔里暖融融的。饱食 +12，理智 +5，灵性 +10。"
		"rest_watch":
			GameState.change_sanity(3.0)
			return "你把注意力放回窗外不断后退的原野，心情平静了些。理智 +3。"
		"safe_seat":
			GameState.change_sanity(2.0)
			GameState.flags["journey_avoid_danger"] = int(GameState.flags.get("journey_avoid_danger", 0)) + 1
			return "你不动声色地挪到了远离那个人的位置。远离是非，有时候比逞强更重要。"
		"inspect_case":
			player_use_spirit(8.0)
			GameState.change_sanity(-5.0)
			GameState.add_item("mat_ee06ae8b1e", 1)
			GameState.add_item("item_a823ba1536", 1)
			Progression.register_acting("observe", 1.2)
			return "灵视里，皮箱缝里的血雾扭曲成一枚破损的邪徽——像是某个邪教献祭失败的残次品。你趁他不注意用银粉悄然中和了泄漏，还顺手抄下了箱扣上的古老铭文（获得水银 ×1、蓝色药剂 ×1）。理智 -5，扮演上升。"
		"buy_paper":
			GameState.flags["paper_read_day"] = WorldClock.day_index()
			var lore_pool := GameData.lore.keys()
			if not lore_pool.is_empty():
				var lid := str(lore_pool[absi(key_hash_day()) % lore_pool.size()])
				GameState.learn_lore(lid)
			Progression.register_acting("study", 0.6)
			return "你从头版读到航运消息与赫德森运河的传闻（学会一篇文献，扮演上升）。"
		"storm_pray":
			Sfx.play("e_holy", 0.6)
			GameState.change_sanity(6.0)
			_favor_fallback("风暴之主")
			return "你低声念出风暴之主的尊名，心跳竟与远处的雷霆节拍奇异地合上了——船身依旧摇晃，你却再没有被甩出去过。理智 +6，风暴之主好感 +2。"
		"storm_brace":
			if world != null and world.get("player") != null: world.player.take_damage(6.0, "physical", null)
			return "一记巨浪把船舱掀得东倒西歪，你的肩膀撞上了床柱（生命 -6），但好歹没摔出舱外。"
		"inspect_beads":
			player_use_spirit(6.0)
			GameState.change_sanity(-7.0)
			GameState.add_item("mat_ee06ae8b1e" if GameData.items.has("mat_ee06ae8b1e") else "mat_ee06ae8b1e", 1)
			Progression.register_acting("mystery", 1.0)
			return "骨珠里封存着一丝极其微弱的怨念！你取出随身圣水泼洒在外围，把那丝怨念驱散后收走了凝出的灵性结晶（理智 -7）。"
	return "旅途继续向前。"


func key_hash_day() -> int:
	return int(WorldClock.day_index() * 37 + absi(str(active_journey.get("to_mid", "")).hash() % 1000))


func _favor_fallback(gname: String) -> void:
	GameState.flags["deity_favor_" + gname] = int(GameState.flags.get("deity_favor_" + gname, 0)) + 2


func player_use_spirit(n: float) -> void:
	GameState.spirit = maxf(0.0, GameState.spirit - n)


func player_restore_spirit(n: float) -> void:
	GameState.spirit = minf(GameState.spirit_max, GameState.spirit + n)
