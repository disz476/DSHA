extends Node
## DailyLifeSystem —— 日常生活深化系统（Autoload：DailyLifeSystem）
## 围绕原著时代日常：下厨做菜（食材与代购、厨艺熟练度）、罗塞尔汉字日记（穿越者专属）、
## 报童早报（股市风向真实作用于 Finance.hourly 与线人/拍卖情报）、宅邸睡眠与管家账单。
## 所有玩法都提供纯函数入口供场景与自动化测试调用，UI 负责演出与画面反馈。

# ------------------------------------------------------------------ 菜谱

const RECIPES := [
	{"id": "rec_fish_chips", "name": "鲁恩炸鱼薯条", "out": "food_cook_fish_chips", "minutes": 15,
		"ing": {"mat_fish_001": 1, "mat_potato": 1},
		"desc": "原著里克莱恩喜爱的平民热食。外皮酥脆，配粗盐与一点柠檬汁。"},
	{"id": "rec_chowder", "name": "奶油蛤蜊鱼汤", "out": "food_cook_chowder", "minutes": 20,
		"ing": {"mat_fish_001": 1, "mat_milk": 1, "mat_flour_001": 1},
		"desc": "廷根与拜亚姆渔民常喝的浓白鱼汤，暖身又安神。"},
	{"id": "rec_lamb_stew", "name": "洋葱土豆炖羊肉", "out": "food_cook_lamb_stew", "minutes": 30,
		"ing": {"mat_mutton": 1, "mat_onion": 1, "mat_potato": 1},
		"desc": "铜锅里慢炖到酥烂的红烧羊肉，汤浓肉香，最适合阴冷的北大陆夜晚。"},
	{"id": "rec_butter_toast", "name": "黄油煎吐司配奶酪", "out": "food_cook_toast", "minutes": 8,
		"ing": {"mat_flour_001": 1, "mat_butter": 1},
		"desc": "平底锅煎到金黄的厚吐司，抹上咸黄油与农庄奶酪。"},
	{"id": "rec_sweet_tea", "name": "甜冰茶（罗塞尔配方）", "out": "food_cook_sweettea", "minutes": 6,
		"ing": {"food_tea": 1, "mat_sugar": 1},
		"desc": "罗塞尔大帝推广的冰红茶做法，加足方糖，入口酸甜冰凉，灵思清晰。"},
	{"id": "rec_lemon_cake", "name": "柠檬糖霜蛋糕", "out": "food_cook_cake", "minutes": 25,
		"ing": {"mat_flour_001": 1, "mat_egg": 1, "mat_lemon": 1},
		"desc": "蓬松的鸡蛋糕体淋上柠檬糖霜。甜味是驱散灰雾阴郁最好的东西。"},
	{"id": "rec_chicken_pot", "name": "奶油菌菇焖鸡", "out": "food_cook_chicken", "minutes": 20,
		"ing": {"mat_chicken": 1, "mat_mushroom": 1, "mat_butter": 1},
		"desc": "黄油煎香鸡块再下菌菇与奶油，开锅时满屋香气。"},
	{"id": "rec_full_breakfast", "name": "庄园全套早餐", "out": "food_cook_breakfast", "minutes": 35,
		"ing": {"mat_egg": 1, "mat_mushroom": 1, "mat_flour_001": 1, "food_tea": 1},
		"desc": "煎蛋、菌菇、松饼与热红茶一大盘，王室管事都挑不出毛病。"},
]

const INGREDIENT_DEFS := [
	["mat_potato", "马铃薯", 1, "带泥的耐储土豆，炸薯条或炖肉都少不了它。"],
	["mat_onion", "洋葱", 1, "切的时候催人泪下，下锅后满屋生香。"],
	["mat_mutton", "新鲜羊排肉块", 3, "铁十字街肉铺早晨刚分割的带骨羊肉。"],
	["mat_butter", "黄油块", 2, "油纸包着的金黄黄油，煎烤与烘焙用。"],
	["mat_egg", "新鲜鸡蛋", 1, "草窝里的褐壳鸡蛋，做蛋糕与煎蛋必备。"],
	["mat_lemon", "因蒂斯柠檬", 2, "金黄色外皮，酸味清亮，能去鱼腥。"],
	["mat_milk", "鲜牛奶瓶", 2, "玻璃瓶装的生牛乳，熬浓汤与调奶茶用。"],
	["mat_sugar", "方糖纸包", 2, "整齐切块的蔗糖，泡甜冰茶或做甜点用。"],
	["mat_chicken", "宰杀好的嫩鸡", 3, "鸡毛已拔净的整鸡斩块，肉质紧实。"],
	["mat_mushroom", "林地菌菇", 2, "松林采来的肥厚褐菇，鲜香味浓。"],
]


func recipe_def(rid: String) -> Dictionary:
	for r in RECIPES:
		if str(r["id"]) == rid:
			return r
	return {}


func missing_ingredients(rid: String) -> Dictionary:
	## 返回 {ing_id: 缺少数量}；原料充足时为空字典。
	var miss := {}
	var r := recipe_def(rid)
	if r.is_empty():
		return {"__none__": 1}
	var ing: Dictionary = r["ing"]
	for mid in ing.keys():
		var need := int(ing[mid])
		var have := GameState.inventory.count_of(str(mid))
		if have < need:
			miss[str(mid)] = need - have
	return miss


func buy_missing_quote(rid: String) -> int:
	## 厨房伙计代买缺料的报价（食材市价 1.35 倍向上取整，含跑腿费 1 便士）。
	var miss := missing_ingredients(rid)
	if miss.is_empty():
		return 0
	var total := 0
	for mid in miss.keys():
		if str(mid) == "__none__":
			continue
		var p := int(round(float(GameData.item(str(mid)).get("price", 2)) * 1.35)) * int(miss[mid])
		total += maxi(1, p)
	return maxi(1, total)


func can_cook(rid: String, auto_buy: bool = false) -> Dictionary:
	var r := recipe_def(rid)
	if r.is_empty():
		return {"ok": false, "message": "没有这道菜的菜谱。"}
	var miss := missing_ingredients(rid)
	if not miss.is_empty():
		if not auto_buy:
			return {"ok": false, "code": "missing_ingredients", "message": "食材不足，可自己采购或让厨房伙计代购。"}
		var cost := buy_missing_quote(rid)
		if GameState.money < cost:
			return {"ok": false, "code": "no_money", "message": "连代购食材的钱都不够（需 %d 便士）。" % cost}
	return {"ok": true, "message": "可以下锅。"}


## 真正消耗食材并产出热菜；extra_cook=true 由厨房伙计代购缺料后下锅。
## 返回产出数量（厨艺熟练后有概率多出一锅）。
func cook_now(rid: String, auto_buy: bool = false) -> Dictionary:
	var chk := can_cook(rid, auto_buy)
	if not bool(chk.get("ok", false)):
		return chk
	if auto_buy:
		var fee := buy_missing_quote(rid)
		GameState.money -= fee
		var miss := missing_ingredients(rid)
		for mid in miss.keys():
			if str(mid) != "__none__":
				GameState.add_item(str(mid), int(miss[mid]))
		EventBus.notify("厨房伙计跑腿买回食材，花去 %d 便士。" % fee, "info")
	var r := recipe_def(rid)
	var ing: Dictionary = r["ing"]
	for mid2 in ing.keys():
		var need := int(ing[mid2])
		if GameState.inventory.count_of(str(mid2)) < need or not GameState.remove_item(str(mid2), need):
			return {"ok": false, "code": "race_missing", "message": "下锅前食材被挪用了，没能做成。"}
	var skill := int(GameState.flags.get("cook_skill", 0))
	var lucky_chance := minf(0.35, 0.12 + float(skill) * 0.015)
	var out_n := 2 if randf() < lucky_chance else 1
	var out_id := str(r["out"])
	GameState.add_item(out_id, out_n)
	WorldClock.fast_forward(int(r["minutes"]))
	GameState.flags["cook_skill"] = skill + 1
	GameState.flags["cook_total"] = int(GameState.flags.get("cook_total", 0)) + 1
	EventBus.notify("热腾腾的%s出锅了 ×%d！（耗时 %d 分钟）" % [str(GameData.item(out_id).get("name", out_id)), out_n, int(r["minutes"])], "good")
	QuestSystem.on_action("cook_dish")
	QuestSystem.refresh_passive()
	return {"ok": true, "out": out_id, "count": out_n, "skill": skill + 1,
		"message": "%s ×%d 已放进食盒" % [str(GameData.item(out_id).get("name", out_id)), out_n]}


# ------------------------------------------------------------------ 自家住宅与睡眠

func owned_props_in_current_region() -> Array:
	var out: Array = []
	for pid in EstateSystem._owned():
		var d := EstateSystem.property_def(str(pid))
		if not d.is_empty() and str(d.get("region", "")) == str(GameState.zone_region):
			out.append(d)
	return out


## 在自家床上睡觉：推进到次日早晨 7 点（或白天小睡 6 小时），全恢复生命/灵性并大幅回复理智。
func sleep_now(prop_id: String) -> Dictionary:
	var d := EstateSystem.property_def(prop_id)
	if d.is_empty() or not EstateSystem.owns_property(prop_id):
		return {"ok": false, "message": "这处宅子还不是你的产业。"}
	var now_m := int(WorldClock.total_minutes)
	var tod := posmod(now_m, 1440)
	var advance_min := 0
	if tod >= 7 * 60 and tod < 20 * 60:
		# 白天上床：安稳小睡 6 小时
		advance_min = 6 * 60
	else:
		# 夜晚（20:00~次日07:00）：睡到第二天 07:00
		advance_min = posmod(7 * 60 - tod, 1440)
		if advance_min == 0:
			advance_min = 1440
	WorldClock.fast_forward(advance_min)
	var p = _player()
	if p != null and is_instance_valid(p):
		p.heal(p.hp_max)
		p.spirit = p.spirit_max
		if p.has_method("sync_to_state"):
			p.sync_to_state()
	GameState.change_sanity(26.0)
	GameState.reduce_madness(10.0)
	# 房产安稳度转化为醒来后的扮演/修行专注加成
	GameState.flags["home_rested"] = true
	GameState.flags["home_rest_mult"] = float(d.get("rest", 0.2))
	EventBus.notify("你在自己家的床上睡到了天亮（睡了 %.1f 小时）。生命与灵性全满，理智 +26，疯狂 -10。" % (float(advance_min) / 60.0), "heal")
	return {"ok": true, "minutes": advance_min, "message": "一觉安睡到天明"}


func _player():
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		return null
	var w = tree.current_scene.get("world")
	if w != null and is_instance_valid(w):
		return w.player
	return null


# ------------------------------------------------------------------ 报童早报与市井互动

## 生成当天本地报纸（同一游戏日+同一城市内容稳定），仅浏览不扣钱不生效；buy_newspaper 才激活股市风向。
func build_issue(bought: bool = false) -> Dictionary:
	var day := int(WorldClock.day_index())
	var seed_v := day * 97 + absi(hash(str(GameState.zone_region)))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var stocks := MetaProgress.stocks()
	var tip_idx := rng.randi_range(0, maxi(0, stocks.size() - 1))
	var tip_bull := rng.randf() < 0.68
	var tip_stock: Dictionary = stocks[tip_idx] if not stocks.is_empty() else {}
	var tip_name := str(tip_stock.get("name", "北陆铁路联合")) + "（%s）" % str(tip_stock.get("code", "RAIL"))
	Finance.ensure_state()
	var fin_lines: Array = []
	for i in range(mini(3, stocks.size())):
		var s: Dictionary = stocks[(tip_idx + i) % stocks.size()]
		var sid := str(s.get("id", ""))
		var chg := Finance.change_pct(sid)
		fin_lines.append("%s：现价 %.1f 便士（%+.1f%%）" % [str(s.get("name", sid)), Finance.price(sid), chg])
	var masthead := "廷根纪事报"
	match str(GameState.zone_region):
		"backlund": masthead = "贝克兰德早报"
		"bayam": masthead = "拜亚姆海风暴报"
		"trier": masthead = "特里尔自由人报"
		"constantin": masthead = "康斯坦丁公报"
		"intis": masthead = "特里尔晨钟报"
	var headlines := [
		"鲁恩东南铁路延长线获批，钢铁与车皮订单激增",
		"港口卸货季提前，外海渔船满载回港",
		"教会宣布本旬免费开放暖阳弥撒，信众踊跃",
		"蒸汽机行业协会发布新一代差分机齿轮改良",
	]
	var h_idx := rng.randi_range(0, headlines.size() - 1)
	var tip_dir_text := "看涨" if tip_bull else "承压看跌"
	var rumor_text := _street_rumor(rng)
	var issue := {
		"masthead": masthead, "date": WorldClock.date_string(), "day": day,
		"headline": str(headlines[h_idx]),
		"fin_lines": fin_lines, "tip_name": tip_name, "tip_stock_id": str(tip_stock.get("id", "")),
		"tip_bull": tip_bull, "tip_dir": tip_dir_text,
		"tip_article": ("据悉军方与铁路董事会正在谈判一批新机车采购，业内人士预计 %s 股价近两个时辰%s。" % [tip_name, "受到追捧" if tip_bull else "有所回落"]) if tip_bull else
			("据悉铁矿原料运费上涨，加上部分基金获利了结，市场人士认为 %s 股价近期可能%s。" % [tip_name, tip_dir_text]),
		"rumor": rumor_text,
		"ad": "皇家蒸汽与机械展本月开幕：「差分机、飞空艇模型与新型家用缝纫机，欢迎各界绅士淑女莅临。」",
	}
	if bought:
		GameState.flags["stock_tip_day"] = day
		GameState.flags["stock_tip_id"] = issue["tip_stock_id"]
		GameState.flags["stock_tip_drift"] = 0.011 if tip_bull else -0.010
		GameState.flags["last_newspaper_issue"] = issue
	return issue


func buy_newspaper() -> Dictionary:
	if GameState.money < 1:
		return {"ok": false, "message": "口袋里连 1 个便士都掏不出来。"}
	GameState.money -= 1
	WorldClock.fast_forward(5)
	var issue := build_issue(true)
	GameState.add_item("doc_newspaper", 1)
	return {"ok": true, "issue": issue, "message": "买下了今日报纸（已激活其中的财经风向，同时存入背包可反复翻阅）。"}


func _street_rumor(rng: RandomNumberGenerator) -> String:
	var pool := [
		"旧书店后门的废纸篓里偶尔能翻到罗塞尔年间的汉字手稿，识字的先生看了直摇头，说是异乡鬼画符。",
		"心理炼金会最近在城里的沙龙很活跃，据说正式成员随身都带着未着色的心理学怀表。",
		"极光会的布道者最近又在码头与地下黑市出没，听到他们念叨『真实造物主』最好绕开走。",
		"密修会的人专门搜刮占卜家途径的古董笔记，出手阔绰，但跟他们做交易得先留好后路。",
		"摩斯苦修会崇尚苦修与知识，据说入会要过严苛的试炼，但从里面出来的学徒没有一个是庸手。",
		"代罚者与机械之心的巡逻都盯着教会三区交界处的巷口，晚上在那边摆摊记得收摊早一些。",
		"要素黎明的人在暗中收集罗塞尔遗留的文献，尤其是用古怪方块字写成的手稿。",
	]
	return str(pool[rng.randi_range(0, pool.size() - 1)])


func give_alms() -> Dictionary:
	## 施舍乞丐 1 便士：每日前 3 次给真实反馈（理智/扮演/揭示本城一处尚未标记的 POI）。
	var day := int(WorldClock.day_index())
	var key := "alms_day_%d" % day
	var n := int(GameState.flags.get(key, 0))
	if GameState.money < 1:
		return {"ok": false, "message": "你比他好不了多少，还是先把 1 便士留给自己买黑面包吧。"}
	GameState.money -= 1
	if n >= 3:
		return {"ok": true, "reward": false, "message": "乞丐摆了摆手，推辞道：『老爷，好意心领了，铜子您留着吃饭。』"}
	GameState.flags[key] = n + 1
	WorldClock.fast_forward(3)
	GameState.change_sanity(2.0)
	var extra := "你的善意让胸口暖了一瞬（理智 +2）。"
	Progression.register_acting("social", 0.8)
	if randf() < 0.55:
		var marked := ""
		var existing := {}
		for mk in GameState.markers:
			existing[str((mk as Dictionary).get("id", ""))] = true
		if GameData.fixed_maps.has(str(GameState.active_zone)):
			var fm: Dictionary = GameData.fixed_maps[str(GameState.active_zone)]
			for p in fm.get("pois", []):
				var ppid := str(p.get("id", ""))
				if existing.has(ppid) or ppid == "":
					continue
				var parr: Array = p.get("pos", [5, 5])
				GameState.add_marker(ppid, str(p.get("name", "传闻地点")), Vector2(float(parr[0]) * 32.0, float(parr[1]) * 32.0), "poi")
				marked = str(p.get("name", "传闻地点"))
				break
		if marked != "":
			extra += " 乞丐接过便士，悄悄告诉你一条小道消息，已在地图上标出「%s」。" % marked
	return {"ok": true, "reward": true, "message": extra}


# ------------------------------------------------------------------ 罗塞尔汉字日记（穿越者专属）

## 第 1~3 篇引自起点官方正文《诡秘之主》第 59 章《罗塞尔的初始》、第 21 章《他乡遇故知》公开原文；
## 第 4~10 篇依据原著设定（塔罗纸牌、蒸汽机与差分机、蒸汽与机械之神改名、女儿贝尔纳黛、寻找归途、
## 南大陆与神秘聚会等）以罗塞尔口吻整理成游戏内抄页。
const DIARIES := [
	{"id": "doc_roselle_01", "title": "五月二十一日至二十三日 · 初始的选择", "date": "五月 21~23 日", "lore_kw": "扮演",
		"body": "五月二十一日，工匠之神的教会给了我两个选择，两条序列途径的起始，一个是“通识者”，这属于他们自身所掌握的那个完整序列链条，一个是“窥秘人”，从摩斯苦修会得到，缺乏更高的序列。\n\n五月二十二日，我的选择很简单，“通识者”！有完整序列的“通识者”！虽然掌握更多的神秘学知识有助于我找到回家的办法，但问题是，自身不够强大的情况下，穿越这种事情必然借助外力，而外力是好是坏，是善意还是恶意，无法控制，非常危险，既然如此，还不如让自身变得强大，靠自己的力量回去。\n\n五月二十三日，我成为了一位“通识者”，靠着魔药的力量，我竟然完整回想起了以前学过的知识，物理，化学，等等，等等。\n\n而当我以“通识者”自居，做的事情都符合它的定位时，那些让我几乎发疯的耳语安静了不少——这就是查拉图先生提过的“扮演”吗？"},
	{"id": "doc_roselle_02", "title": "汉字与翻译腔 · 异乡人的独白", "date": "一一八四年 一月", "lore_kw": "罗塞尔",
		"body": "十一月十八日，真是件神奇的事情，一个异想天开的实验和一个偶然出现的失误，让我发现了一位困于风暴之中，迷失于黑暗深处的可怜家伙……\n\n写完上面这段话，自己读了一遍，忽然有点唏嘘，哪怕是用汉字，也不知不觉带上了浓烈的翻译腔，四十年弹指一挥间啊，以往的记忆真的就像梦一样了。\n\n一一八四年一月二日，我的外交委员会的先生们都是蠢驴！\n\n一月三日，当初的选择还是太草率了，现在看来，不管是“学徒”，还是“占卜家”，“偷盗者”，都更加地好，可惜，没办法再回头了。"},
	{"id": "doc_roselle_03", "title": "消化与钥匙 · 最重要的忠告", "date": "一一八四年 一月四日", "lore_kw": "魔药",
		"body": "我说过一万遍了，不要被那些神棍忽悠，不，那些神棍或许自己也被忽悠了。\n\n魔药的关键不是掌握，是消化！不是挖掘，是扮演！\n\n而魔药的名称也不仅仅是核心象征，还是具体意象，更是消化的“钥匙”！\n\n——愿每一个能读懂这行汉字的老乡都记住这句话。把它抄在心脏上，比抄在笔记里管用。那些教会保密柜里的卷宗写满了配方和仪式，却总在最关键的地方语焉不详。"},
	{"id": "doc_roselle_04", "title": "纸牌、塔罗与茶馆里的消遣", "date": "二月九日（附页）", "lore_kw": "罗塞尔",
		"body": "今晚在牌桌上连赢了三局昆特，对面的老牌贵族脸绿得像海底的海藻。\n\n我把塔罗牌的占卜体系重新梳理了一遍，顺手把家乡扑克的花样改成了更合这里审美的图腾。现在满鲁恩都在打我们推广出来的纸牌——什么升级、斗地主、德州、昆特，茶馆里吵吵嚷嚷，连教堂唱诗班下工都要来两把。\n\n文化入侵？不，这叫给沉闷的蒸汽时代添点乐子。谁要是再跟老子提骑士精神的古老纸牌，我就让他先输光口袋里的便士再说话。"},
	{"id": "doc_roselle_05", "title": "锅炉轰鸣与齿轮之梦", "date": "五月十七日", "lore_kw": "蒸汽",
		"body": "改良后的蒸汽机效率又往上提了一截，矿山的抽水机一响，对面的蒸汽机械师都快把帽子抛到房梁上去了。\n\n说实话，物理和化学都刻在我骨头里。第一次靠魔药把它们重新激活时，那种感觉比在地球上考年级第一还爽。\n\n但差分机的解析精度还不够，飞空艇的设计图也只敢画在私人图纸上。先把铁路铺出去，把煤和铁的标准立起来——工业化的浪潮一旦冲起来，谁想挡，谁就得被齿轮碾成铁屑。"},
	{"id": "doc_roselle_06", "title": "神名的更替与信仰的生意", "date": "七月二十九日", "lore_kw": "蒸汽",
		"body": "工匠之神的教会最近改口叫“蒸汽与机械之神”了。赞歌里的神名可以改，烟囱里冒出来的黑烟可不会停。\n\n穿越前我以为神灵高高在上、亘古不变；来到这里才明白，神名、教会、途径、利益，全都缠在一起。七个正神教会各握一段序列，彼此抢信徒，也彼此提防。\n\n普通人最大的错觉，就是以为自己只要祈祷得够虔诚就能避开超凡。错，蒸汽锅炉爆炸的时候，神可不会替你拧安全阀。"},
	{"id": "doc_roselle_07", "title": "给贝尔纳黛的信（未寄出草稿）", "date": "霜月（未注明日期）", "lore_kw": "古斯塔夫",
		"body": "小贝尔纳黛今天又板着脸给我背功课了，小小年纪像个小老太婆，认真得让人心疼。\n\n我给她留下的那些东西里，有些不是金银，是书页。她将来一定会问我那些方块字是什么。傻姑娘，那是爸爸老家的话，一字一句都是想你爸爸的地方才会说的语言。\n\n我得罪的人越来越多，北边的、南边的，连曾经一起喝酒的人都开始算起旧账。万一哪天我不在了……不，我不能把那句丧气话写完。"},
	{"id": "doc_roselle_08", "title": "南大陆的烈日与金字塔", "date": "南大陆远征手记残页", "lore_kw": "拜朗",
		"body": "船队绕过海峡往南，拜朗的太阳毒得能把甲板晒出裂纹。当地人皮肤黝黑，讲的语言带着古老的腔调，他们信的不是北大陆那七位正神。\n\n殖民的旗子插到哪里，当地的古墓与神庙就被撬到哪里。我的军官们只看得到黄金、香料和魔药材料，却没人想过地下那些东西为什么埋了上千年。\n\n我在日记边上提醒自己：越古老的东西越不能乱碰，诅咒从来不是乡巴佬编出来吓人的。"},
	{"id": "doc_roselle_09", "title": "聚会、灰雾与克制的试探", "date": "某次秘密聚会后", "lore_kw": "灰雾",
		"body": "戴上面具、改掉嗓音、坐在烛火围成的小圈子里交换情报——这里的隐秘聚会比我想象中多得多，而且各行各业的人都有。\n\n有人换魔药配方，有人卖封印物线索，还有人只是想来打听一句“大帝当年究竟怎么死的”。我听得嘴角直抽，还得维持高深莫测的坐姿。\n\n规矩只有一条最要紧：不要贪。便宜到离谱的魔药和主动贴上来送你的神器，往往已经在暗中标好了索命的价码。"},
	{"id": "doc_roselle_10", "title": "归途何处的自问", "date": "深夜 · 墨迹潦草", "lore_kw": "穿越",
		"body": "夜里三点睡不着，壁炉的火快熄了。我盯着自己的手看了很久——这双手在这里能翻动万吨钢铁，在原来的世界却只是普通人。\n\n有没有人跟我经历过一模一样的事？也在梦里听到奇怪的低语，也在某一天睁开眼成了另一个人？\n\n如果哪天有后来者捡到这本笔记，别把我的名字当成神。用你自己的判断走你的路，消化你的魔药，守住你的人性。别像某些人一样，爬得太高，忘了自己当初为什么出发。"},
]


func diary_ids() -> Array:
	var ids: Array = []
	for d in DIARIES:
		ids.append(str(d["id"]))
	return ids


func diary_def(item_id: String) -> Dictionary:
	for d in DIARIES:
		if str(d["id"]) == item_id:
			return d
	return {}


func buy_random_diary(price: int = 6) -> Dictionary:
	if GameState.money < price:
		return {"ok": false, "message": "淘一页旧手稿要 %d 便士，你钱袋不够。" % price}
	GameState.money -= price
	WorldClock.fast_forward(8)
	var buys := int(GameState.flags.get("diary_buys_total", 0))
	GameState.flags["diary_buys_total"] = buys + 1
	# 第一篇固定给「五月二十一日·初始的选择」（呼应任务引导与罗塞尔原文），其后优先给未读页
	var chosen := ""
	if buys == 0:
		chosen = "doc_roselle_01"
	var unread_pool: Array = []
	for did in diary_ids():
		if not bool(GameState.flags.get("diary_read_" + str(did), false)):
			unread_pool.append(str(did))
	if chosen == "":
		if not unread_pool.is_empty():
			chosen = str(unread_pool[randi() % unread_pool.size()])
		else:
			chosen = str(diary_ids()[randi() % diary_ids().size()])
	GameState.add_item(chosen, 1)
	QuestSystem.refresh_passive()
	return {"ok": true, "item_id": chosen, "name": str(GameData.item(chosen).get("name", chosen)),
		"message": "你从发黄纸页里抽出一张带火漆印的手稿：%s（在背包「文献」里点「阅读」）" % str(GameData.item(chosen).get("name", chosen))}


func read_diary(item_id: String) -> Dictionary:
	var d := diary_def(item_id)
	if d.is_empty():
		return {"ok": false, "message": "这不是罗塞尔的手稿。"}
	# 非穿越者灵魂（测试或特殊出身显式标记）看到的是无法理解的方块鬼画符
	if bool(GameState.flags.get("native_soul", false)):
		GameState.change_sanity(-2.0)
		return {"ok": false, "native": true, "item_id": item_id, "title": str(d["title"]),
			"body": "这页纸上密密麻麻写着从未见过的方块笔画——横平竖直却毫无规律，像某种冷僻的异域文字。你盯着看了半分钟，太阳穴突突直跳，只得沮丧地放下。\n\n（只有来自同一个故乡的穿越者灵魂才能读懂汉字。）",
			"gains": "理智 -2（非穿越者无法理解汉字）", "message": "土著灵魂看不懂汉字天书（理智 -2）。"}
	var reread := bool(GameState.flags.get("diary_read_" + item_id, false))
	var gains_parts: Array = []
	var gains_msg := "重温旧页，字字依旧。" 
	if not reread:
		GameState.flags["diary_read_" + item_id] = true
		GameState.change_sanity(5.0)
		gains_parts.append("理智 +5")
		if GameState.is_beyonder():
			GameState.add_digestion(4.5)
			gains_parts.append("魔药消化 +4.5%（含饱食修正）")
		# 关联神秘学文献：优先找包含关键词且尚未掌握的文献
		var kw := str(d.get("lore_kw", ""))
		var learned_title := ""
		var keys: Array = GameData.lore.keys()
		keys.sort()
		for lid in keys:
			if GameState.known_lore.has(str(lid)):
				continue
			var le: Dictionary = GameData.lore_entry(str(lid))
			var txt := str(le.get("title", "")) + str(le.get("summary", ""))
			if kw != "" and txt.contains(kw):
				GameState.learn_lore(str(lid))
				learned_title = str(le.get("title", lid))
				break
		if learned_title != "":
			gains_parts.append("记入新文献《%s》" % learned_title)
		gains_msg = "汉字在异乡人眼里重逾千金：" + " · ".join(gains_parts)
		Progression.register_acting("study", 1.5)
	QuestSystem.on_action("read_diary")
	QuestSystem.refresh_passive()
	return {"ok": true, "native": false, "reread": reread, "item_id": item_id,
		"title": str(d["title"]), "date": str(d["date"]), "body": str(d["body"]).replace("\n", "\n"),
		"gains": gains_msg, "message": gains_msg}
