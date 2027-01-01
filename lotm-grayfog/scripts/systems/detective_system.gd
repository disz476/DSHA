extends Node
## 私家侦探与赏金猎人系统（贴合《诡秘之主》夏洛克·莫里亚蒂与格尔曼·斯帕罗原著设定）：
## 委托事务所室内接案、街道现场勘查取证、找猫送还委托人（含“这是推理”与5苏勒原著梗）、演绎推理指认、
## 城外荒野匪帮追剿（固定城市安全区内绝不刷怪）、警方与海军海盗赏金榜（齐林格斯一万金镑赏格为天花板参照）。

signal case_changed()
signal wanted_changed()

# 货币单位：便士（1 金镑 = 240 便士 = 20 苏勒）
const CASE_TEMPLATES := [
	{
		"id": "cat_brody", "title": "寻找走失的黑猫「布罗迪」", "kind": "track_return", "tier": 0,
		"client": "穿深蓝裙装的房东太太", "client_sprite": "npc_female",
		"fee_pence": 60, "cat_name": "黑猫布罗迪",
		"brief": "「我家那口子在普利兹港寄回来的黑猫布罗迪已经两天没回家了！我家小子找遍了厨房都没影……听说侦探眼神都好，求您帮我找找它吧。」",
		"clue_labels": ["巷口窗台上的黑色短毛", "排水沟边带泥的梅花爪印", "鱼摊前被撞翻的鱼篓"],
		"clue_notes": [
			"窗台上几根乌黑发亮的短猫毛，旁边还有一点淡淡的鱼腥味——它不是自己跑远的，是追着鱼腥往市场去了。",
			"梅花爪印一路绕过水洼，停在东区鱼市后巷的方向；脚印间距不大，说明它走得不急。",
			"鱼摊老板说刚才一只黑猫偷了一条鲱鱼往废弃堆肥院跑了——目标就在前面的废弃小院里。",
		],
	},
	{
		"id": "lost_puppy", "title": "悬赏寻回猎犬「哨兵」", "kind": "track_return", "tier": 0,
		"client": "抽着烟斗的老猎人", "client_sprite": "pc_m_detective",
		"fee_pence": 96, "cat_name": "棕色猎犬哨兵",
		"brief": "「我那猎犬哨兵鼻子灵得很，今早追野兔跑出铁栅栏就不见了。哨兵认得我吹的铜哨，可我这老寒腿走不动远路。」",
		"clue_labels": ["篱笆缺口处的棕色狗毛", "沾满泥浆的鹿皮牵引绳", "被刨开的田鼠洞旁犬吠声"],
		"clue_notes": [
			"缺口铁刺上挂着棕色硬毛，旁边泥地上有拖拽痕——它钻出去追猎物了。",
			"断掉的牵引绳卡在木桩上，绳头上一点血迹都没有，多半是卡住了后挣脱的。",
			"田鼠洞边的草丛里传来低低的呜咽声，离这里已经很近了。",
		],
	},
	{
		"id": "watch_heist", "title": "明斯克街银壳怀表失窃案", "kind": "clue_deduce", "tier": 1,
		"client": "戴金边眼镜的钟表店老掌柜", "client_sprite": "p_m_priest",
		"fee_pence": 420, "cat_name": "",
		"brief": "「店里一只客人送来保养的祖传银怀表昨夜不见了！门窗完好，昨晚店里只有三个人进去过。警察太忙顾不上，我只能拜托您这位私家侦探了。」",
		"clue_labels": ["柜台底板的细小齿轮油滴", "后窗插销上的新鲜机油指痕", "壁炉里烧剩半角的提货单"],
		"clue_notes": [
			"地板上有一滴极淡的钟表专用蓝油——普通送奶工身上可不会带修表油。",
			"后窗插销没有撬动痕迹，是有人用专业细钢片拨开插销离开的，指痕上全是钟表机油味。",
			"烧剩的提货单残角上有学徒练习刻字时常用的编号习惯，还有半枚靴底沾着机油。",
		],
		"suspects": ["每天来送奶的送奶工老约翰", "钟表店里刚学徒半年的小学徒", "每晚来送煤块的煤厂伙计"],
		"answer": 1,
		"deduce_truth": "柜台下的钟表蓝油、插销上只有细钢片能留下的拨痕，以及烧剩提货单上的学徒编号——是小学徒用专业拨片开了后窗偷走了怀表。",
		"deduce_hint": "再想想：哪个人身上会同时沾着钟表保养油，又懂得不用钥匙拨开表店后窗插销？",
	},
	{
		"id": "blackmail_letter", "title": "乔伍德区匿名恐吓信", "kind": "clue_deduce", "tier": 1,
		"client": "神情焦虑的纺织厂主", "client_sprite": "merchant",
		"fee_pence": 480, "cat_name": "",
		"brief": "「有人连着三天给我寄恐吓信，说要烧了我的仓库，逼我把南港的货运生意让出来！信封和笔迹我都留着，您一定得帮我找出这只躲在暗处的耗子！」",
		"clue_labels": ["信纸左下角的特殊压印水印", "邮差投递时段的街角目击", "染坊排污沟边的廉价靛蓝墨渍"],
		"clue_notes": [
			"对着光看，信纸下角有个极淡的菱形压印——那是南港赌档用来记赌账的专用账簿纸。",
			"收破烂的老人回忆，每天下午三点都能看到那个穿皮围裙的人在巷口邮筒前转悠。",
			"信封封口用的黑墨水混了粗制靛蓝，和东区地下赌档记黑账用的墨水一模一样。",
		],
		"suspects": ["纺织厂对面的退休老教师", "街角地下赌档的记账管事", "刚搬来乔伍德区的面包师"],
		"answer": 1,
		"deduce_truth": "赌档账簿专用的菱形水印纸，加上信封里混着赌档黑账专用的廉价靛蓝墨水——写信勒索的正是一直盯着你南港货源的地下赌档管事。",
		"deduce_hint": "关键在纸和墨：什么样的人会天天用带账簿压印水印的纸，还沾着粗制靛蓝墨水？",
	},
	{
		"id": "clinic_theft", "title": "诊所失窃的乙醚与吗啡", "kind": "clue_deduce", "tier": 1,
		"client": "皱眉的年轻诊所医生", "client_sprite": "npc_female",
		"fee_pence": 450, "cat_name": "",
		"brief": "「今早清点药柜，少了两瓶乙醚和一支吗啡针剂！这些麻醉药落到瘾君子手里会出人命的。昨晚药房的门锁没坏，您快帮我查查经手的人！」",
		"clue_labels": ["窗台铁栏杆上的海盐结晶", "药柜抽屉上的缆绳麻纤维", "后门台阶上半枚胶底靴印"],
		"clue_notes": [
			"窗台铁栏上沾着白色细晶，一捻就化了——是咸涩的海盐，只有常年在甲板上的人衣服上才带这个。",
			"药柜铜把手上缠着一小缕粗麻绳纤维，和货船水手用的缆绳一个材质。",
			"后门胶底靴印前掌磨得斜，是长期站甲板习惯了稳住重心的人才有的步态。",
		],
		"suspects": ["刚从普利兹港靠岸的货船水手", "街对面西装革履的银行职员", "给诊所送牛奶的乡下姑娘"],
		"answer": 0,
		"deduce_truth": "窗台的港口海盐、抽屉上的船用缆绳麻纤维、常年站甲板的八字靴印——偷药的是刚靠岸的那名货船水手，多半是想转手卖给黑市。",
		"deduce_hint": "线索都带着海边的味道：海盐、船用缆绳、站甲板的脚型。三个人里谁来自海上？",
	},
	{
		"id": "brooch_theatre", "title": "大剧院后台翡翠胸针失窃", "kind": "clue_deduce", "tier": 1,
		"client": "急得团团转的大剧院经理", "client_sprite": "merchant",
		"fee_pence": 520, "cat_name": "",
		"brief": "「今晚慈善义演就要开锣了，压轴道具翡翠胸针却不翼而飞！那可不是普通道具，是某位子爵夫人借给我们撑场面的真货啊！」",
		"clue_labels": ["化妆镜边折断的细别针", "幕布后沾着白粉的丝绸手套", "侧门货箱里掉出的拍卖号牌"],
		"clue_notes": [
			"梳妆盒里没拿走的别针断了，断口有细小的金粉——有人试图撬开胸针上的保险暗扣。",
			"后台幕布后掉了一只沾着道具白粉的薄丝手套，看尺寸是男人的手，指节粗大。",
			"装道具的货箱夹层里掉出半张昨日地下拍卖会的号牌存根，边角印着当铺抵押代号。",
		],
		"suspects": ["饰演女巫的女伶莉迪亚", "主舞台调光师格雷", "戴白手套的剧院男经理"],
		"answer": 1,
		"deduce_truth": "男人尺寸的粗指节手套、沾着后台道具白粉的痕迹，再加上急着脱手换钱的当铺拍卖号牌——是主舞台调光师想偷去抵押赌债。",
		"deduce_hint": "注意手套的尺寸和白粉：什么岗位会天天接触舞台侧幕的道具白粉，又有一双男人的手？",
	},
	{
		"id": "ian_client", "title": "失踪的雇主与黑帮封口", "kind": "battle_case", "tier": 2,
		"client": "抱着旧帽子的慌张少年", "client_sprite": "npc_male",
		"fee_pence": 1200, "battle_total": 3, "enemy_tier": 0,
		"brief": "少年压低声音快哭了：「侦探先生，求您去我家老爷最后常去的据点看看！昨晚他被几个穿黑皮衣的人带走了，今天早上还有人跟踪我……我给您凑了五枚金镑，求您救救他或者告诉我实情！」",
		"clue_labels": ["地毯上的拖拽擦痕与弹壳", "壁炉里未烧尽的黑帮刺青纸片", "街对面马车留下的车辙"],
		"clue_notes": [
			"地板上有脚跟拖出的两道浅沟，旁边掉着一枚左轮弹壳——雇主在这里被武力带走了，凶多吉少。",
			"烧剩的纸片上印着东区「铁钩兄弟会」的黑锚刺青，这是专替人干脏活黑活的亡命帮。",
			"窗外车辙深而窄，是载货马车往城外废弃砖窑方向压出的印子。",
		],
		"enemy_pool": ["thug", "thug", "docker_ghoul"],
		"camp_name": "铁钩兄弟会城外废弃砖窑窝点",
	},
	{
		"id": "cult_coalpit", "title": "废煤矿洞里的血腥祭祀", "kind": "battle_case", "tier": 2,
		"client": "披着黑衣的秘密报案人", "client_sprite": "gather_mask_m",
		"fee_pence": 1920, "battle_total": 4, "enemy_tier": 1,
		"brief": "报案人递给你一枚染血的铁十字便签：「城外废矿井里有一伙邪教徒在举行献祭仪式，已经有两个矿工失踪了。警察局不敢管，教会值夜者还没赶到。这是教区暗中悬赏的黑钱，请您务必铲平那个窝点。」",
		"clue_labels": ["井口铁门上的暗红祭仪粉", "木箱底刻着的倒五芒星", "矿工遗留的半截圣徽项链"],
		"clue_notes": [
			"井口锈铁上撒着暗红色粉末，闻上去混着血腥与线香气味——邪神仪式惯用的血祭引子。",
			"运煤木箱内壁刻着倒五芒星和献祭刻度，指向井底深处的旧采空区。",
			"草丛里捡到的圣徽项链沾满泥血，失踪矿工就在这里遭到了毒手。",
		],
		"enemy_pool": ["cultist", "cult_zealot", "cultist", "mad_beyonder"],
		"camp_name": "城外废矿井邪教祭坛营地",
	},
	{
		"id": "smuggler_guns", "title": "苏尼亚走私军火黑码头", "kind": "battle_case", "tier": 2,
		"client": "戴圆顶礼帽的洋行买办", "client_sprite": "npc_male",
		"fee_pence": 1560, "battle_total": 3, "enemy_tier": 0,
		"brief": "「我们洋行一批精钢订单被人抢了，码头眼线说货落在了城外河湾走私船上。只要您把押货的那伙武装走私犯打跑、把提货单拿回来，我们东家愿意出六枚金镑酬谢！」",
		"clue_labels": ["货栈地面散落的枪管木屑", "沾着桐油的河运船票", "打包麻袋上的「白帆号」火漆"],
		"clue_notes": [
			"木屑带着松木枪托特有的松香味，混杂着枪油味——被劫走的确是一整箱制式步枪。",
			"河运船票日期是昨夜三更，终点写着城外芦苇河湾。",
			"麻袋火漆印是白帆船——走私商船「白帆号」的标志，他们正在城外河湾卸货。",
		],
		"enemy_pool": ["thug", "thug", "mad_beyonder"],
		"camp_name": "城外河湾「白帆号」走私营地",
	},
	{
		"id": "escaped_beyonder", "title": "疯人院逃亡的失控非凡者", "kind": "battle_case", "tier": 3,
		"client": "袖口别着教会圣徽的执事", "client_sprite": "p_m_priest",
		"fee_pence": 3600, "battle_total": 3, "enemy_tier": 2,
		"brief": "「昨夜东区疯人院的封印病房跑出了一名失控病人……他身上的非凡特性已经开始影响周围普通人。教会不便在闹市动手引起恐慌，特批十五枚金镑赏格，请有能力者前往城外废弃疗养院将其处置。」",
		"clue_labels": ["走廊墙壁上抓出的爪痕", "药剂师留下的镇静剂空瓶", "墙缝里找到的失控日记残页"],
		"clue_notes": [
			"石墙上抓出半寸深的指痕——根本不是普通人能抓出来的力量。",
			"镇静剂空瓶滚了一地，他趁着夜间换药时挣脱了束缚。",
			"日记残页字迹潦草：「别让他们把我带回白色高墙……城外老疗养院的地下室……」",
		],
		"enemy_pool": ["mad_beyonder", "mad_beyonder", "wraith"],
		"camp_name": "城外废弃疗养院地下回廊",
	},
]

# 赏金通缉榜：参照原著「飓风中将齐林格斯悬赏一万镑」的顶级海贼赏格锚点，地方通缉犯赏金按实力阶梯分布。
const WANTED_BOARD := [
	{"id": "w_coaljack", "name": "「煤烟杰克」巴尼", "crime": "东区连环入室劫案主犯，曾被目击左轮手枪击伤三名巡警", "bounty": 1440, "template": "thug", "scale": 1.15, "min_tier": 0, "note": "普通匪徒头目 · 推荐序列 9~8"},
	{"id": "w_ironanchor", "name": "「铁锚」汉斯·克鲁格", "crime": "被海军除名的逃兵，在城外劫掠商船水手，手下一群亡命徒", "bounty": 3840, "template": "docker_ghoul", "scale": 1.3, "min_tier": 1, "note": "悍匪精英 · 推荐序列 8~7"},
	{"id": "w_crimsonhat", "name": "「血色礼帽」维克多", "crime": "失控后堕落的非凡者，夜间出没猎杀旅人，警方悬赏死活不论", "bounty": 10800, "template": "mad_beyonder", "scale": 1.45, "min_tier": 1, "note": "失控非凡者 · 推荐序列 7~6"},
	{"id": "w_windcorsair", "name": "「灰帆子爵」莫罗船长", "crime": "苏尼亚海小型海盗团副船长，流窜鲁恩沿海贩卖私货并纵火屠村", "bounty": 26400, "template": "sequence5_hunter", "scale": 0.85, "min_tier": 2, "note": "成名海盗副船长 · 推荐序列 6~5（顶级海贼赏格可达万镑）"},
]


func _ready() -> void:
	pass # 击杀通知由 world 死亡结算处直接调用 on_enemy_killed，确定性更强


func active_case() -> Dictionary:
	return GameState.flags.get("detective_active", {})


func active_wanted() -> Dictionary:
	return GameState.flags.get("wanted_active", {})


func solved_count() -> int:
	return int(GameState.flags.get("detective_cases_solved", 0))


func detective_rank() -> String:
	var n := solved_count()
	if n >= 30:
		return "传奇私家侦探（鲁恩黑白两道皆卖面子）"
	if n >= 15:
		return "资深名侦探（明斯克街有名的推理高手）"
	if n >= 6:
		return "小有名气的私家侦探"
	if n >= 1:
		return "新晋私家侦探"
	return "初出茅庐的侦探学徒"


# ------------------------------------------------------------------ 委托板生成

func make_board(refresh_offset: int = 0) -> Array:
	var day: int = WorldClock.day_index()
	var out: Array = []
	var used: Dictionary = {}
	var start := (day * 3 + refresh_offset * 5) % CASE_TEMPLATES.size()
	for i in range(CASE_TEMPLATES.size()):
		var idx := (start + i * 5 + (refresh_offset % 3)) % CASE_TEMPLATES.size()
		var c: Dictionary = CASE_TEMPLATES[idx]
		var key := str(c["id"])
		if used.has(key):
			continue
		# 每日前两张优先给容易上手的民事案或第一张找猫案，其余放开各阶
		if out.size() < 2 and int(c["tier"]) > 1 and refresh_offset == 0:
			continue
		used[key] = true
		out.append(_make_card(c, day))
		if out.size() >= 4:
			break
	# 若过滤后不足 4 张，补齐
	if out.size() < 4:
		for c in CASE_TEMPLATES:
			if used.has(str(c["id"])):
				continue
			used[str(c["id"])] = true
			out.append(_make_card(c, day))
			if out.size() >= 4:
				break
	return out


func _make_card(c: Dictionary, day: int) -> Dictionary:
	var card: Dictionary = c.duplicate(true)
	# 名气加成：名气越高谈价越硬气（+5% 每案，上限 +50%）
	var bonus_pct: float = minf(0.5, float(solved_count()) * 0.05)
	card["fee_pence"] = int(round(float(card["fee_pence"]) * (1.0 + bonus_pct)))
	card["board_day"] = day
	card["card_uid"] = "%s_%d" % [str(card["id"]), day]
	return card


# ------------------------------------------------------------------ 接案与地图布置

func accept_case(card: Dictionary, world) -> Dictionary:
	if not active_case().is_empty():
		return {"ok": false, "message": "你手上已有一件未结委托（%s）。先办完它或在委托板放弃旧案。" % str(active_case().get("title", ""))}
	if card.is_empty():
		return {"ok": false, "message": "委托数据为空。"}
	var st := {
		"uid": "%s_%d_%d" % [str(card.get("id", "c")), WorldClock.day_index(), randi_range(10, 99)],
		"template_id": str(card.get("id", "")),
		"title": str(card.get("title", "私家委托")),
		"kind": str(card.get("kind", "clue_deduce")),
		"client": str(card.get("client", "委托人")),
		"client_sprite": str(card.get("client_sprite", "npc_male")),
		"fee_pence": int(card.get("fee_pence", 60)),
		"brief": str(card.get("brief", "")),
		"clue_labels": card.get("clue_labels", []),
		"clue_notes": card.get("clue_notes", []),
		"clues_total": (card.get("clue_labels", []) as Array).size(),
		"clues_got": 0,
		"collected_indices": [],
		"collected_notes": [],
		"stage": "investigate",
		"options": card.get("suspects", []),
		"answer": int(card.get("answer", 0)),
		"deduce_truth": str(card.get("deduce_truth", "")),
		"deduce_hint": str(card.get("deduce_hint", "")),
		"wrong_tries": 0,
		"cat_name": str(card.get("cat_name", "走失宠物")),
		"enemy_pool": card.get("enemy_pool", []),
		"combat_total": int(card.get("battle_total", 3)),
		"combat_killed": 0,
		"camp_spawned": false,
		"camp_name": str(card.get("camp_name", "城外窝点")),
		"target_pos": [],
		"clue_positions": [],
		"accept_map": str(GameState.active_zone),
	}
	GameState.flags["detective_active"] = st
	if world != null:
		place_investigation_objects(world)
	Sfx.play("page", 0.7)
	case_changed.emit()
	return {"ok": true, "message": "已接下委托「%s」。跟着地面的金色引路光轨去现场勘查线索吧。" % st["title"]}


func place_investigation_objects(world) -> void:
	var st := active_case()
	if st.is_empty() or world == null:
		return
	# 固定城市/荒野均可放置非怪物的线索光点（绝对安全，不是怪）
	if str(st.get("stage", "")) != "investigate":
		return
	# 清理旧的未拾取线索对象与残留交付/目标点
	for o in world.objects.duplicate():
		if is_instance_valid(o) and str(o.data.get("action", "")) in ["det_clue", "det_target_pet", "det_turnin"]:
			world.objects.erase(o)
			o.queue_free()
	var labels: Array = st.get("clue_labels", [])
	var done: Array = st.get("collected_indices", [])
	var positions: Array = []
	var base: Vector2 = world.player.position
	for i in range(labels.size()):
		if i in done:
			continue
		var ang := -PI * 0.5 + float(i) * 1.9 + randf_range(-0.3, 0.3)
		var want := base + Vector2(cos(ang), sin(ang)) * (125.0 + float(i) * 48.0)
		var pos: Vector2 = want
		if world.has_method("_free_spot_near"):
			pos = world._free_spot_near(want)
		var obj = world._add_object("poi", "det_clue_%s_%d" % [str(st["uid"]), i], "线索点 %d" % [i + 1], pos,
			{"action": "det_clue", "poi": {"clue_index": i}})
		if obj != null:
			obj.set_meta("clue_index", i)
			obj.z_index = 3
		positions.append([pos.x, pos.y, i])
	st["clue_positions"] = positions
	GameState.flags["detective_active"] = st
	_point_waypoint_to_next_clue(world)


func _point_waypoint_to_next_clue(world) -> void:
	var st := active_case()
	if st.is_empty() or world == null or not world.has_method("set_waypoint"):
		return
	var best_pos := Vector2.INF
	var best_d := 1e20
	for o in world.objects:
		if is_instance_valid(o) and str(o.data.get("action", "")) == "det_clue":
			var d: float = o.position.distance_to(world.player.position)
			if d < best_d:
				best_d = d
				best_pos = o.position
	if best_pos != Vector2.INF:
		world.set_waypoint(best_pos, "现场线索勘查点")


func collect_clue(obj, world) -> Dictionary:
	var st := active_case()
	if st.is_empty() or str(st.get("stage", "")) != "investigate":
		return {"ok": false, "message": "当前没有正在勘查的委托线索。"}
	var idx := int(obj.data.get("poi", {}).get("clue_index", obj.get_meta("clue_index", 0)))
	var done: Array = st.get("collected_indices", [])
	if idx in done:
		return {"ok": false, "message": "这条线索已经取证过了。"}
	done.append(idx)
	st["collected_indices"] = done
	st["clues_got"] = done.size()
	var notes: Array = st.get("collected_notes", [])
	var cnotes: Array = st.get("clue_notes", [])
	var note := str(cnotes[idx]) if idx >= 0 and idx < cnotes.size() else "找到一条有用的物证线索。"
	notes.append(note)
	st["collected_notes"] = notes
	if is_instance_valid(obj):
		world.objects.erase(obj)
		obj.queue_free()
	Sfx.play("page", 0.85)
	Progression.register_acting("detect", 1.8)
	var msg := "【取证 %d/%d】%s\n%s" % [st["clues_got"], st["clues_total"], str((st["clue_labels"] as Array)[idx]) if idx < (st["clue_labels"] as Array).size() else "线索", note]
	if world != null and is_instance_valid(world.player):
		world.float_text(world.player.position + Vector2(0, -34), "取证成功 %d/%d" % [st["clues_got"], st["clues_total"]], Color(0.95, 0.84, 0.42), 16)

	if int(st["clues_got"]) >= int(st["clues_total"]):
		var kind := str(st.get("kind", "clue_deduce"))
		if kind == "track_return":
			st["stage"] = "find_target"
			_spawn_target_pet(world)
			msg += "\n\n线索串起来了！你锁定了小家伙藏身的位置，光轨已经指过去，把它安全带回来。"
		elif kind == "battle_case":
			st["stage"] = "battle"
			msg += "\n\n所有线索都指向城外荒野的【%s】！为了不波及无辜市民，请跟着金色引路光轨出城；一旦踏入城外荒野，追击就会自动展开。" % str(st["camp_name"])
			if world != null:
				_on_battle_stage_ready(world)
		else:
			st["stage"] = "deduce"
			msg += "\n\n关键证据已经集齐！现在打开「演绎推理」或前往事务所推理书桌指认嫌疑人（依据线索内容判断，指错可重新分析但扣少量报酬）。"
			if world != null:
				world.notify("证据链已闭合！回到面板或侦探事务所做最后的演绎推理吧。", "legend")
				if hud_of(world) != null:
					hud_of(world).open_panel("detective")
	GameState.flags["detective_active"] = st
	case_changed.emit()
	return {"ok": true, "done_all": int(st["clues_got"]) >= int(st["clues_total"]), "note": note, "message": msg}


func hud_of(world):
	if world != null and "hud" in world and world.hud != null and is_instance_valid(world.hud):
		return world.hud
	return null


func _spawn_target_pet(world) -> void:
	var st := active_case()
	if st.is_empty():
		return
	var pos := Vector2(world.player.position.x + 150.0, world.player.position.y - 60.0)
	if world.has_method("_free_spot_near"):
		pos = world._free_spot_near(pos)
	world._add_object("poi", "det_target_pet", "找到了·" + str(st.get("cat_name", "小家伙")), pos,
		{"action": "det_target_pet", "poi": {}})
	if world.has_method("set_waypoint"):
		world.set_waypoint(pos, "目标藏身位置（抱起它）")


func pickup_target(world) -> Dictionary:
	var st := active_case()
	if st.is_empty() or str(st.get("stage", "")) != "find_target":
		return {"ok": false}
	st["stage"] = "return"
	for o in world.objects.duplicate():
		if is_instance_valid(o) and str(o.data.get("action", "")) == "det_target_pet":
			world.objects.erase(o)
			o.queue_free()
	# 在接案地点（玩家附近原起点或当前位置偏移）放置委托人等待点，金色引路引回去当面交付
	var home_pos := Vector2(world.player.position.x - 180.0, world.player.position.y + 40.0)
	if world.has_method("_free_spot_near"):
		home_pos = world._free_spot_near(home_pos)
	st["target_pos"] = [home_pos.x, home_pos.y]
	var turnin = world._add_object("poi", "det_turnin_client", "委托人（在这里交付）", home_pos,
		{"action": "det_turnin", "poi": {}})
	if turnin != null:
		turnin.z_index = 3
	GameState.flags["detective_active"] = st
	world.set_waypoint(home_pos, "回到委托人身边当面交付")
	Sfx.play("confirm")
	case_changed.emit()
	return {"ok": true, "message": "已经抱稳小家伙了！它正喵喵叫着往你怀里钻。跟着金色引路光轨回到委托人身边当面交付吧。"}


# ------------------------------------------------------------------ 演绎推理与结案

func deduce(choice_idx: int, world) -> Dictionary:
	var st := active_case()
	if st.is_empty() or str(st.get("stage", "")) != "deduce":
		return {"ok": false, "message": "现在还不是演绎指认的时候（先完成现场取证）。"}
	var options: Array = st.get("options", [])
	if choice_idx < 0 or choice_idx >= options.size():
		return {"ok": false, "message": "请选择一个嫌疑人。"}
	if choice_idx != int(st.get("answer", 0)):
		st["wrong_tries"] = int(st.get("wrong_tries", 0)) + 1
		GameState.flags["detective_active"] = st
		case_changed.emit()
		Sfx.play("error", 0.5)
		return {"ok": true, "correct": false, "message": "「不太对……」你把假设套在已收集的物证上，发现矛盾了：\n%s\n（指认偏差第 %d 次，结案赏金扣除 15%%，可继续推理）" % [str(st.get("deduce_hint", "再核对线索。")), int(st["wrong_tries"])]}
	# 指认正确！扣除指错罚金后结案
	var penalty_ratio: float = maxf(0.5, 1.0 - float(int(st.get("wrong_tries", 0))) * 0.15)
	st["fee_pence"] = int(round(float(int(st["fee_pence"])) * penalty_ratio))
	GameState.flags["detective_active"] = st
	return settle_case(true, world, false)


func settle_case(success: bool, world, is_pet_return: bool) -> Dictionary:
	var st := active_case()
	if st.is_empty():
		return {"ok": false}
	var fee := int(st.get("fee_pence", 60))
	GameState.money += fee
	GameState.stats_counters["money_earned"] = int(GameState.stats_counters.get("money_earned", 0)) + fee
	if success:
		GameState.flags["detective_cases_solved"] = solved_count() + 1
	Progression.register_acting("detect", 4.0)
	Progression.register_acting("observe", 1.5)
	GameState.flags.erase("detective_active")
	# 清理本任务残留线索对象
	if world != null:
		for o in world.objects.duplicate():
			if is_instance_valid(o) and str(o.data.get("action", "")) in ["det_clue", "det_target_pet", "det_turnin"]:
				world.objects.erase(o)
				o.queue_free()
		if is_instance_valid(world.player):
			world.float_text(world.player.position + Vector2(0, -40), "结案报酬 +%d 便士" % fee, Color(1.0, 0.86, 0.3), 20)
			if world.has_method("notify"):
				pass
	Sfx.play("levelup", 0.95)
	GameState.stats_counters["money_total_earned"] = int(GameState.stats_counters.get("money_total_earned", 0)) + fee
	# 完成高阶非凡案额外给神秘馈赠（配方残页/神秘材料/罗塞尔日记手稿）
	var bonus_msg := ""
	if int(st.get("tier", 0)) >= 2 or str(st.get("kind", "")) == "battle_case":
		var pool := ["mystic_candle", "mat_silver_powder", "artifact_fragment"]
		for bid in ["artifact_fragment", "mat_silver_powder", "mat_book", "mat_divinity_shard"]:
			if not GameData.item(bid).is_empty():
				pool.append(bid)
		var give_id := "artifact_fragment" if randf() < 0.4 else "mat_divinity_shard"
		if not GameData.item(give_id).is_empty():
			GameState.add_item(give_id, 1)
			bonus_msg = "\n此外委托人还偷偷塞给你一件谢礼：「%s」。" % str(GameData.item(give_id).get("name", give_id))
		if str(st.get("template_id", "")) == "cult_coalpit":
			CultSystem.add_clue(1)
			bonus_msg += "\n你还从窝点搜出 1 份邪教仪式线索（已记入隐秘线索）。"
	var summary := "委托圆满结案：「%s」\n" % str(st.get("title", ""))
	if is_pet_return and str(st.get("template_id", "")) == "cat_brody":
		summary += "委托人惊喜地抱过黑猫布罗迪，忍不住问：「你怎么找到布罗迪的？」\n你压了压帽檐，淡淡一笑：「这是推理。」\n"
	summary += "委托人按约定支付酬金：%d 便士（折合 %s）！当前侦探名气：%s（已结案 %d 件）。" % [
		fee, EconomicLife.fmt(fee), detective_rank(), solved_count()]
	summary += bonus_msg
	case_changed.emit()
	if world != null and is_instance_valid(world.player):
		world.notify(summary, "legend")
	return {"ok": true, "reward": fee, "message": summary}


func abandon_case() -> Dictionary:
	GameState.flags.erase("detective_active")
	_cleanup_case_world_objects()
	case_changed.emit()
	return {"ok": true, "message": "已推掉当前委托（无违约金，声誉未损）。"}


func _cleanup_case_world_objects() -> void:
	var scene = Engine.get_main_loop().current_scene
	var w = scene.world if (scene != null and "world" in scene) else null
	if w == null:
		return
	for o in w.objects.duplicate():
		if is_instance_valid(o) and str(o.data.get("action", "")) in ["det_clue", "det_target_pet", "det_turnin"]:
			w.objects.erase(o)
			o.queue_free()


# ------------------------------------------------------------------ 城外战斗追踪（严格不在 fixed 城市刷怪！）

func _nearest_city_exit(world) -> Vector2:
	var best_pos := Vector2.INF
	var best_d := 1e20
	for o in world.objects:
		if is_instance_valid(o) and str(o.data.get("action", "")) == "exit":
			var d: float = o.position.distance_to(world.player.position)
			if d < best_d:
				best_d = d
				best_pos = o.position
	return best_pos


func _on_battle_stage_ready(world) -> void:
	if world == null or not is_instance_valid(world.player):
		return
	var st := active_case()
	if st.is_empty():
		return
	var stage := str(st.get("stage", ""))
	if stage == "battle":
		if str(world.mode) == "overworld":
			_spawn_case_camp(world, false)
		elif str(world.mode) == "fixed":
			var gate := _nearest_city_exit(world)
			if gate != Vector2.INF and world.has_method("set_waypoint"):
				world.set_waypoint(gate, "城门（出城前往匪帮窝点）")
	elif stage == "investigate" and str(world.mode) == "fixed":
		# 读档或跨图回城后补放剩余线索点
		var has_clue := false
		for o in world.objects:
			if is_instance_valid(o) and str(o.data.get("action", "")) == "det_clue":
				has_clue = true
				break
		if not has_clue and int(st.get("clues_got", 0)) < int(st.get("clues_total", 1)):
			place_investigation_objects(world)
	elif stage == "return" and world.has_method("set_waypoint"):
		var tp: Array = st.get("target_pos", [])
		if tp.size() == 2:
			world.set_waypoint(Vector2(float(tp[0]), float(tp[1])), "委托人所在位置（当面交付）")


func _spawn_case_camp(world, force_check: bool) -> void:
	var st := active_case()
	if st.is_empty() or str(st.get("stage", "")) != "battle" or str(world.mode) != "overworld":
		return
	# 若场上已有本案活匪徒，只刷新光轨不重复刷
	var alive := 0
	for e in world.enemies:
		if is_instance_valid(e) and not bool(e.is_dead) and e.has_meta("detective_uid") and str(e.get_meta("detective_uid")) == str(st.get("uid", "")):
			alive += 1
	if alive > 0 and not force_check:
		return
	var need := int(st.get("combat_total", 3)) - int(st.get("combat_killed", 0))
	if need <= 0:
		return
	# 清掉旧的残留同案死敌引用
	var base: Vector2 = world._free_spot_near(world.player.position + Vector2(280.0, -80.0)) if world.has_method("_free_spot_near") else world.player.position + Vector2(280.0, -80.0)
	var pool: Array = st.get("enemy_pool", ["thug"])
	if pool.is_empty():
		pool = ["thug"]
	var spawned := 0
	for i in range(need):
		var tid := str(pool[i % pool.size()])
		if GameData.enemy(tid).is_empty():
			tid = "thug"
		var off := Vector2(randf_range(-55.0, 55.0), randf_range(-55.0, 55.0))
		var sc := 1.15 if str(st.get("template_id", "")) != "escaped_beyonder" else 1.25
		var e = world._spawn_enemy(tid, base + off, sc, true)
		if e != null:
			e.set_meta("detective_uid", str(st.get("uid", "")))
			e.set_meta("detective_leader", i == 0)
			if "display_name" in e:
				var prefix := "匪帮头目" if i == 0 else "窝点打手"
				e.display_name = "%s·%s" % [prefix, str(e.display_name)]
				for c in e.get_children():
					if c is Label:
						(c as Label).text = e.display_name
			spawned += 1
	st["camp_spawned"] = true
	st["combat_total"] = int(st.get("combat_killed", 0)) + maxi(spawned, need)
	if spawned == 0:
		# 极端情况下受限于特性池打空则保底补刷 thug
		var fb = world._spawn_enemy("thug", base, 1.1, true)
		if fb != null:
			fb.set_meta("detective_uid", str(st.get("uid", "")))
			st["combat_total"] = int(st.get("combat_killed", 0)) + 1
	GameState.flags["detective_active"] = st
	world.set_waypoint(base, str(st.get("camp_name", "匪帮窝点")) + "（战斗目标）")
	world.notify("金色引路光轨锁定了【%s】——目标匪徒正在前方聚集，拔枪干吧！" % str(st.get("camp_name", "窝点")), "danger")


# ------------------------------------------------------------------ 赏金通缉（格尔曼式猎杀海盗/匪首赚金镑）

func wanted_list() -> Array:
	return WANTED_BOARD


func accept_wanted(wid: String, world) -> Dictionary:
	if not active_wanted().is_empty():
		return {"ok": false, "message": "你已有一张未完成的通缉追捕令（%s），先办完它或放弃。" % str(active_wanted().get("name", ""))}
	var def: Dictionary = {}
	for w in WANTED_BOARD:
		if str(w["id"]) == wid:
			def = w
			break
	if def.is_empty():
		return {"ok": false}
	GameState.flags["wanted_active"] = {
		"wid": wid, "name": str(def["name"]), "bounty": int(def["bounty"]),
		"template": str(def["template"]), "scale": float(def["scale"]), "crime": str(def["crime"]),
		"spawned": false,
	}
	if world != null:
		if str(world.mode) == "overworld":
			_spawn_wanted_target(world)
		else:
			var gate := _nearest_city_exit(world)
			if gate != Vector2.INF:
				world.set_waypoint(gate, "城门（出城追捕通缉犯）")
	Sfx.play("bell", 0.6)
	wanted_changed.emit()
	return {"ok": true, "message": "已接下通缉令：%s（赏格 %s）！通缉犯躲在城外荒野，跟着金色光轨出城追捕；城中绝不动武。" % [str(def["name"]), EconomicLife.fmt(int(def["bounty"]))]}


func _spawn_wanted_target(world) -> void:
	var w := active_wanted()
	if w.is_empty() or str(world.mode) != "overworld" or bool(w.get("spawned", false)):
		return
	var pos := Vector2(world.player.position.x + 300.0, world.player.position.y + 80.0)
	if world.has_method("_free_spot_near"):
		pos = world._free_spot_near(pos)
	var tpl := str(w.get("template", "thug"))
	if GameData.enemy(tpl).is_empty():
		tpl = "thug"
	var e = world._spawn_enemy(tpl, pos, float(w.get("scale", 1.2)), true)
	var spawned = e
	if e == null:
		e = world._spawn_enemy("thug", pos, float(w.get("scale", 1.2)), true)
		spawned = e
	if spawned == null:
		return
	spawned.set_meta("wanted_id", str(w.get("wid", "")))
	spawned.set_meta("wanted_name", str(w.get("name", "")))
	if "display_name" in spawned:
		spawned.display_name = "通缉犯·" + str(w.get("name", ""))
		for c in spawned.get_children():
			if c is Label:
				(c as Label).text = spawned.display_name
	# 带两名喽啰
	for i in range(2):
		var minion = world._spawn_enemy("thug", pos + Vector2(-40 + i * 80, 40), 1.1, true)
		if minion != null:
			minion.set_meta("wanted_minion", str(w.get("wid", "")))
	w["spawned"] = true
	GameState.flags["wanted_active"] = w
	world.set_waypoint(pos, "通缉目标：" + str(w.get("name", "")))
	world.notify("发现通缉令上的身影！【%s】就在前方！干掉他，警局立即支付悬赏。" % str(w.get("name", "")), "danger")


func abandon_wanted() -> void:
	GameState.flags.erase("wanted_active")
	wanted_changed.emit()


# ------------------------------------------------------------------ 击杀与帧轮询钩子

func on_enemy_killed(e) -> void:
	if e == null:
		return
	if e.has_meta("detective_uid"):
		var uid := str(e.get_meta("detective_uid"))
		var st := active_case()
		if not st.is_empty() and uid == str(st.get("uid", "")) and str(st.get("stage", "")) == "battle":
			st["combat_killed"] = int(st.get("combat_killed", 0)) + 1
			GameState.flags["detective_active"] = st
			case_changed.emit()
			var scene = Engine.get_main_loop().current_scene
			var w = scene.world if (scene != null and "world" in scene) else null
			if int(st["combat_killed"]) >= int(st.get("combat_total", 3)) and str(st.get("kind", "")) == "battle_case":
				if w != null:
					settle_case(true, w, false)
	else:
		pass
	if e.has_meta("wanted_id"):
		var wid := str(e.get_meta("wanted_id"))
		var w := active_wanted()
		if not w.is_empty() and wid == str(w.get("wid", "")):
			var bounty := int(w.get("bounty", 1000))
			GameState.money += bounty
			GameState.stats_counters["money_earned"] = int(GameState.stats_counters.get("money_earned", 0)) + bounty
			GameState.stats_counters["bounties_claimed"] = int(GameState.stats_counters.get("bounties_claimed", 0)) + 1
			GameState.flags.erase("wanted_active")
			Progression.register_acting("hunt", 4.5)
			Sfx.play("levelup", 1.0)
			wanted_changed.emit()
			var scene2 = Engine.get_main_loop().current_scene
			if scene2 != null and "world" in scene2 and scene2.world != null:
				scene2.world.notify("皇家警察厅与海军部联名悬赏兑付！【%s】已伏诛，赏金 %s（%d 便士）已直接汇入你的钱袋！" % [str(w.get("name", "")), EconomicLife.fmt(bounty), bounty], "legend")


func on_world_ready(world) -> void:
	if world == null:
		return
	# 非公共固定地图（如室内、梦世界、副本）不放街道事务所门
	if str(world.mode) == "fixed" and GameData.fixed_maps.has(str(world.map_id)):
		ensure_office_door(world)
	_on_battle_stage_ready(world)
	var w := active_wanted()
	if not w.is_empty() and str(world.mode) == "overworld":
		_spawn_wanted_target(world)


func tick_world(world, _delta: float) -> void:
	if world == null or not is_instance_valid(world.player):
		return
	if world.mode == "overworld":
		var st := active_case()
		if not st.is_empty() and str(st.get("stage", "")) == "battle" and not bool(st.get("camp_spawned", false)):
			_spawn_case_camp(world, false)
		var w := active_wanted()
		if not w.is_empty() and not bool(w.get("spawned", false)):
			_spawn_wanted_target(world)


func ensure_office_door(world) -> void:
	for o in world.objects:
		if is_instance_valid(o) and str(o.obj_id) == "detective_office_gate":
			return
	var base: Vector2 = world.player.position
	var pos := Vector2.INF
	var candidates := [Vector2(185, -95), Vector2(-185, -95), Vector2(205, 95), Vector2(-205, 95)]
	for off in candidates:
		var cand: Vector2 = base + (off as Vector2)
		if world.has_method("is_walkable") and not world.is_walkable(cand):
			continue
		if world.has_method("_free_spot_near"):
			cand = world._free_spot_near(cand)
		# 避免贴着已有门太近
		if world.has_method("nearby_building_door") and not (world.nearby_building_door(cand) as Dictionary).is_empty():
			continue
		pos = cand
		break
	if pos == Vector2.INF:
		pos = base + Vector2(170, -80)
	var poi := {"id": "det_office_" + str(GameState.active_zone), "name": "私家侦探事务所", "enter_kind": "detective"}
	var door = world._add_object("poi", "detective_office_gate", "侦探事务所", pos,
		{"action": "enter_building", "poi": poi})
	if door != null:
		door.set_meta("detective_door", true)
		door.z_index = 2
	# 同一城市的街角也设一个街头塔罗占卜摊，供路人玩法入口
	for ch in world.objects:
		if is_instance_valid(ch) and str(ch.obj_id) == "fortune_stall_poi":
			return
	var fpos := pos + Vector2(95.0, 40.0)
	if world.has_method("_free_spot_near"):
		fpos = world._free_spot_near(fpos)
	world._add_object("poi", "fortune_stall_poi", "街头塔罗占卜摊", fpos, {"action": "fortune_open", "poi": {}})



func _point_to_gate_safe(world) -> void:
	if world == null:
		return
	if str(world.mode) == "overworld":
		var w := active_wanted()
		if not w.is_empty() and not bool(w.get("spawned", false)):
			_spawn_wanted_target(world)
		return
	_point_to_gate_only(world)


func _point_to_gate_only(world) -> void:
	var gate := _nearest_city_exit(world)
	if gate != Vector2.INF and world.has_method("set_waypoint"):
		world.set_waypoint(gate, "城门（出城进入荒野追捕）")
