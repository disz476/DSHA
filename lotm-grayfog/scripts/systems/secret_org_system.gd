extends Node
## 隐秘组织系统（autoload：SecretOrgSystem）
## 依据起点官方设定集「2.隐秘组织」19 个组织实装：街头秘密接头点 → 密室接头人 → 入会/阵营选择 →
## 交付仪式材料或执行猎杀密令积累贡献 → 晋升会内阶位 → 组织专属实操玩法（禁语苦修、神使QTE、
## 人格面具、禁忌之名、反占卜薄雾、评议团借用1级封印物等），所有被动直接计入角色属性。

var _orgs: Array = []
var _by_id: Dictionary = {}
var _maint_timer: float = 0.0
var _medit_timer: float = 0.0

const RANK_THRESHOLDS := [0, 60, 160, 340]
const LEVEL1_BORROWS := ["artifact_1_63", "artifact_1_42"]  # 女神之剑 / 疯狂的盔甲（官方具名1级封印物）

const MASKS := [
	{"id": "tyrant", "name": "暴君面具", "desc": "攻击 +10%"},
	{"id": "hermit", "name": "隐者面具", "desc": "灵性上限 +12%"},
	{"id": "jester", "name": "小丑面具", "desc": "移动速度 +8%，暴击 +3%"},
	{"id": "sun", "name": "太阳面具", "desc": "生命上限 +10%，理智上限 +8%"},
	{"id": "judge", "name": "审判面具", "desc": "防御 +12%"},
	{"id": "lover", "name": "恋人面具", "desc": "攻击 +5%，速度 +5%"},
	{"id": "magician", "name": "魔术师面具", "desc": "灵性 +6%，冷却与咒语专注提升（暴击 +2%）"},
]


func _ready() -> void:
	_reload()


func _reload() -> void:
	_orgs.clear()
	_by_id.clear()
	var f := FileAccess.open("res://data/world/secret_orgs.json", FileAccess.READ)
	if f == null:
		return
	var arr = JSON.parse_string(f.get_as_text())
	if arr is Array:
		_orgs = arr
		for o in _orgs:
			_by_id[str(o.get("id", ""))] = o


func all_orgs() -> Array:
	if _orgs.is_empty():
		_reload()
	return _orgs


func org(oid: String) -> Dictionary:
	if _by_id.is_empty():
		_reload()
	return _by_id.get(oid, {})


func st(oid: String) -> Dictionary:
	var all: Dictionary = GameState.flags.get("secret_orgs_state", {})
	if not all.has(oid):
		all[oid] = {"joined": false, "rank": 0, "contrib": 0, "choice": "", "intro_done": false, "last_tribute_day": -1}
		GameState.flags["secret_orgs_state"] = all
	return all[oid]


func _save_st(oid: String, d: Dictionary) -> void:
	var all: Dictionary = GameState.flags.get("secret_orgs_state", {})
	all[oid] = d
	GameState.flags["secret_orgs_state"] = all


func rank_name(oid: String) -> String:
	var o := org(oid)
	var s := st(oid)
	if not bool(s.get("joined", false)):
		return "未入会"
	var ranks: Array = o.get("ranks", ["成员", "正式", "执事", "长老"])
	var r := clampi(int(s.get("rank", 0)), 0, ranks.size() - 1)
	var extra := ""
	if oid == "aurora_order" and int(s.get("rank", 0)) >= 3:
		extra = " · 「%s」" % str(GameState.flags.get("aurora_codename", "X"))
	return "%s%s" % [str(ranks[r]), extra]


func add_contrib(oid: String, n: int) -> void:
	var s := st(oid)
	s["contrib"] = int(s.get("contrib", 0)) + maxi(0, n)
	_save_st(oid, s)


func promote(oid: String) -> Dictionary:
	var s := st(oid)
	if not bool(s.get("joined", false)):
		return {"ok": false, "message": "你还未加入该组织。"}
	var r := int(s.get("rank", 0))
	if r >= RANK_THRESHOLDS.size() - 1:
		return {"ok": false, "message": "你已站在该组织可给你的最高位置。"}
	var need := int(RANK_THRESHOLDS[r + 1])
	if int(s.get("contrib", 0)) < need:
		return {"ok": false, "message": "贡献不足：需要 %d，当前 %d。" % [need, int(s.get("contrib", 0))]}
	s["rank"] = r + 1
	_save_st(oid, s)
	GameState.recompute_derived()
	if oid == "aurora_order" and int(s["rank"]) >= 3:
		var letters := "ABCDEFGHJKLMNPQRSTUVWXYZ".split("")
		var pick_l := letters[absi(int(GameState.playtime) + int(s["contrib"])) % letters.size()]
		GameState.flags["aurora_codename"] = str(pick_l) + ("先生" if int(GameState.attrs.get("luck", 10)) % 2 == 0 else "女士")
		EventBus.notify("极光会神使代号授予：你从此以「%s」之名行走。" % str(GameState.flags["aurora_codename"]), "legend")
	EventBus.notify("在「%s」内部晋升：%s" % [str(org(oid).get("name", oid)), rank_name(oid)], "legend")
	Sfx.play("levelup", 0.8)
	return {"ok": true, "message": "已晋升：" + rank_name(oid)}


func request_contact(world, oid: String) -> Dictionary:
	var o := org(oid)
	if o.is_empty():
		return {"ok": false, "message": "没有这个组织的记载。"}
	var ct := str(o.get("contact_type", "secret"))
	if ct == "public":
		return {"ok": true, "mode": "direct", "message": "公开教会可直接面谈"}
	if ct == "gray_fog":
		return {"ok": true, "mode": "gathering", "message": "前往灰雾与组织聚会"}
	if ct == "taboo" and not bool(GameState.flags.get("taboo_unlocked", false)):
		return {"ok": false, "message": "你还没有触及那条禁忌的线索。可以先在禁忌档案中写下那个名字（风险自负）。"}
	if world == null or str(world.mode) != "fixed" or world.map_id in ["cult_ritual", "dream_arena", "rift_arena", "god_realm"]:
		return {"ok": false, "message": "请站在一座固定城市的街区里再派线人联络。"}
	var cost := int(o.get("contact_cost", 8))
	if bool(st(oid).get("joined", false)):
		cost = 0
	if GameState.money < cost:
		return {"ok": false, "message": "联络线人要 %d 便士茶水钱，你的钱不够。" % cost}
	GameState.money -= cost
	var spot: Vector2 = world.place_secret_contact(oid, str(o.get("name", oid)))
	if spot == Vector2.ZERO:
		return {"ok": false, "message": "这条街上找不到安静的接头角落，换条街再试。"}
	world.set_waypoint(spot, "隐秘接头点")
	Sfx.play("ui", 0.6)
	return {"ok": true, "mode": "point", "pos": [spot.x, spot.y], "message": "暗号已传给街头线人。金色光轨指向一处不显眼的墙角——自己走过去，接头人才会现身。"}


func join_org(oid: String) -> Dictionary:
	var o := org(oid)
	if o.is_empty():
		return {"ok": false, "message": "无此组织。"}
	var s := st(oid)
	if bool(s.get("joined", false)):
		return {"ok": false, "message": "你已经是该组织成员了。"}
	# 注意：官方设定魔女教派全部为女性、靠血脉繁衍——非女性角色无法作为血裔入会，但可建立外围供奉关系
	var role_note := ""
	if oid == "demoness_cult":
		role_note = "（你并非魔女家族血裔，只能作为依附家族的外围供奉者，无法继承纯血魔女核心传承。）"
	s["joined"] = true
	s["rank"] = 0
	s["intro_done"] = true
	# 入会赠礼与见面礼
	match str(o.get("mechanic", "")):
		"sea":
			GameState.add_item("item_b3d3a48929", 1)
		"silence":
			GameState.spirit = minf(GameState.spirit_max, GameState.spirit + 30.0)
	_save_st(oid, s)
	GameState.recompute_derived()
	Progression.register_acting("ritual", 1.2)
	Sfx.play("levelup", 0.6)
	return {"ok": true, "message": "你已正式加入「%s」。%s 初始获得被动：%s" % [str(o.get("name", oid)), role_note, "随阶位提升的本途径加成已生效"]}


func deliver_tribute(oid: String) -> Dictionary:
	# 交付仪式材料换贡献：优先扣银粉，其次神秘学墨汁/圣水，明确告诉玩家缺什么
	var candidates := ["mat_ee06ae8b1e", "item_7c654634e1", "item_b3d3a48929"]
	var used_id := ""
	for cid in candidates:
		if GameState.count_item(cid) >= 2:
			used_id = cid
			break
	if used_id == "":
		return {"ok": false, "message": "交付需要「银粉×2」（或神秘学墨汁×2 / 圣水×2）。银粉可在商店、药剂铺或废料堆取得。"}
	GameState.remove_item(used_id, 2)
	var s := st(oid)
	var today := int(WorldClock.day_index())
	var bonus := 35 if int(s.get("last_tribute_day", -1)) != today else 20
	s["last_tribute_day"] = today
	_save_st(oid, s)
	add_contrib(oid, bonus)
	Sfx.play("coin", 0.6)
	return {"ok": true, "message": "你当面交付了两份仪式材料，灰雾中点了一下头。贡献 +%d（今日多次交付收益递减为 20）。" % bonus}


func start_hunt(oid: String, need: int = 3) -> Dictionary:
	if bool(GameState.flags.get("secret_hunt", {}).get("active", false)):
		return {"ok": false, "message": "你手上还有一单未完成的组织密令（%d/%d）。" % [int(GameState.flags["secret_hunt"].get("done", 0)), int(GameState.flags["secret_hunt"].get("need", 3))]}
	GameState.flags["secret_hunt"] = {"oid": oid, "done": 0, "need": need, "active": true}
	return {"ok": true, "message": "组织密令已下达：猎杀 %d 名非凡敌人/邪教徒（去随机郊外、秘境或主动挑战街上凶兆点）。杀满后贡献自动入账，不必折返。" % need}


func on_kill(_enemy) -> void:
	var h: Dictionary = GameState.flags.get("secret_hunt", {})
	if not bool(h.get("active", false)):
		return
	h["done"] = int(h.get("done", 0)) + 1
	if int(h["done"]) >= int(h.get("need", 3)):
		var oid := str(h.get("oid", ""))
		h["active"] = false
		add_contrib(oid, 50)
		EventBus.notify("组织密令完成！目标清除，贡献 +50 已由接头人暗中记入你的卷宗。", "good")
		Sfx.play("levelup", 0.5)
	GameState.flags["secret_hunt"] = h


func choose_side(oid: String, choice_id: String) -> Dictionary:
	var o := org(oid)
	var choices: Array = o.get("choices", [])
	if choices.is_empty():
		return {"ok": false, "message": "该组织没有派系分支。"}
	var s := st(oid)
	if str(s.get("choice", "")) != "":
		return {"ok": false, "message": "你已经选择了派系（%s），不能反复横跳。" % str(s["choice"])}
	if not bool(s.get("joined", false)):
		return {"ok": false, "message": "先正式加入该组织再选择派系。"}
	for c in choices:
		if str(c.get("id", "")) == choice_id:
			s["choice"] = choice_id
			_save_st(oid, s)
			GameState.recompute_derived()
			add_contrib(oid, 20)
			Sfx.play("levelup", 0.7)
			return {"ok": true, "message": "你宣誓站入「%s」一边，贡献 +20，专属被动已生效。" % str(c.get("name", choice_id))}
	return {"ok": false, "message": "无效的派系选项。"}


# ---------------- 各组织专属实操玩法 ----------------

func start_silence_vow() -> Dictionary:
	if int(GameState.flags.get("vow_silence_until", 0)) > int(WorldClock.total_minutes):
		return {"ok": false, "message": "你正处在禁语苦修中（到第 %d 天结束）。" % int(ceil(float(GameState.flags["vow_silence_until"]) / 1440.0))}
	var until_m := int(WorldClock.total_minutes) + 3 * 1440
	GameState.flags["vow_silence_until"] = until_m
	GameState.flags["vow_active"] = true
	GameState.recompute_derived()
	Sfx.play("bell", 0.6)
	return {"ok": true, "message": "你宣誓进入「窥秘人」式的静默苦修：未来 3 个游戏日内你不再与路人闲聊废话，而是把语言化作内省——期间灵性上限 +12%、理智更稳固且灵性持续自回。苦修满期后永久再获灵性上限加成。"}


func use_mask(mask_id: String) -> Dictionary:
	var s := st("psych_alchemy_soc")
	if not bool(s.get("joined", false)):
		return {"ok": false, "message": "需先加入心理炼金会。"}
	for m in MASKS:
		if str(m["id"]) == mask_id:
			GameState.flags["psych_mask"] = mask_id
			GameState.flags["psych_mask_until"] = int(WorldClock.total_minutes) + 1440
			GameState.recompute_derived()
			Sfx.play("e_mind", 0.7)
			return {"ok": true, "message": "你戴上了「%s」的人格投影，思维结构随之改变：%s（持续 24 游戏小时）。" % [str(m["name"]), str(m["desc"])]}
	return {"ok": false, "message": "没有这张面具。"}


func complete_aurora_trial(cleared: int) -> Dictionary:
	add_contrib("aurora_order", cleared * 15)
	if cleared >= 3:
		var cur := int(GameState.flags.get("aurora_divinity", 0))
		if cur < 5:
			GameState.flags["aurora_divinity"] = cur + 1
			GameState.recompute_derived()
		return {"ok": true, "message": "三重神性试炼通过！极光会神性凝聚 +1（每层永久攻击 +2%，当前 %d/5 层），组织贡献 +45。" % int(GameState.flags.get("aurora_divinity", cur))}
	GameState.change_sanity(-4.0 * float(3 - cleared))
	return {"ok": false, "message": "试炼止步第 %d 关，心神震荡（理智 -%d），但已通过的部分获得贡献 +%d。" % [cleared, (3 - cleared) * 4, cleared * 15]}


func toggle_fate_mist() -> Dictionary:
	if not bool(st("fate_hermits").get("joined", false)):
		return {"ok": false, "message": "需先加入命运隐士会。"}
	if GameState.spirit < 15.0:
		return {"ok": false, "message": "开启反占卜薄雾需要 15 点灵性。"}
	GameState.use_spirit(15.0)
	GameState.flags["fate_mist_until"] = int(WorldClock.total_minutes) + 720
	GameState.recompute_derived()
	Sfx.play("e_spatial", 0.8)
	return {"ok": true, "message": "一层谁也无法看透的灰白薄雾裹住你的命运线：未来 12 游戏小时移速 +5%、免疫黄昏禁忌之名带来的凝视，且能借薄雾反制窥视。"}


func utter_taboo_name(world) -> Dictionary:
	# 真正的风险反馈：场景闪金光/黑雾、理智扣减、24小时被注视 debuff、但获得隐秘真相文献并解锁接头线索
	var now := int(WorldClock.total_minutes)
	var protected_mist := int(GameState.flags.get("fate_mist_until", 0)) > now
	if world != null and is_instance_valid(world) and world.has_method("spawn_effect"):
		world.spawn_effect("curse", world.player.position, 130.0, Color(0.95, 0.82, 0.35, 0.85), 2.4)
		world.spawn_effect("domain", world.player.position, 180.0, Color(0.2, 0.18, 0.25, 0.8), 2.8)
	Sfx.play("e_chaos", 1.0)
	Sfx.haptic("warn")
	GameState.flags["taboo_unlocked"] = true
	if protected_mist:
		add_contrib("fate_hermits", 40)
		GameState.change_sanity(-2.0)
		GameState.recompute_derived()
		return {"ok": true, "message": "你刚在心里描出那个名字，指尖的薄雾便猛然一卷——冥冥中投向你的金色视线被命运隐士会的遮掩引开了！理智仅 -2，命运隐士会贡献 +40，同时你已记住那段隐秘联络暗号。"}
	GameState.change_sanity(-15.0)
	GameState.flags["adam_gaze_until"] = now + 1440
	var learned := []
	for lid in GameData.lore.keys():
		if learned.size() >= 2:
			break
		if not GameState.known_lore.has(lid):
			GameState.learn_lore(lid)
			learned.append(str(GameData.lore_entry(lid).get("title", lid)))
	GameState.recompute_derived()
	return {"ok": true, "message": "就在名字落下的刹那，你后颈汗毛倒竖——有一双超越时代的眼睛「看」了过来！理智 -15，未来 24 游戏小时处于「被隐秘意志注视」（理智回复效率下降），但你撬开了被刻意抹去的真相：新知 %s。黄昏隐士会的隐秘联络也已解锁。" % ("、".join(learned) if not learned.is_empty() else "第一块亵渎石板的传说")}


func borrow_relic(item_id: String) -> Dictionary:
	var s := st("psych_alchemy_soc")
	if not bool(s.get("joined", false)) or int(s.get("rank", 0)) < 3:
		return {"ok": false, "message": "只有心理炼金会「评议团委员」阶位才有资格执掌一件 1 级封印物。"}
	if not LEVEL1_BORROWS.has(item_id) or GameData.item(item_id).is_empty():
		return {"ok": false, "message": "库房里没有这件可出借的封印物。"}
	if not GameState.flags.get("borrowed_relic", {}).is_empty():
		return {"ok": false, "message": "你手里已经借有一件评议团封印物，归还后才能再借。"}
	var contrib_cost := 80
	if int(s.get("contrib", 0)) < contrib_cost:
		return {"ok": false, "message": "执掌一件 1 级封印物需抵押 80 点会内贡献，你还差一些。"}
	if GameState.add_item(item_id, 1) <= 0:
		return {"ok": false, "message": "背包已满。"}
	s["contrib"] = int(s["contrib"]) - contrib_cost
	_save_st("psych_alchemy_soc", s)
	GameState.flags["borrowed_relic"] = {"id": item_id, "due_min": int(WorldClock.total_minutes) + 3 * 1440}
	Sfx.play("equip", 0.8)
	return {"ok": true, "message": "你将「%s」带出了评议团库房（-80 贡献）。它在 3 游戏日内归你支配，期间请自行承担它的负面代价；期满组织会自动收回。" % str(GameData.item(item_id).get("name", item_id))}


func sea_prayer() -> Dictionary:
	var cost := 0 if bool(st("sea_god_church").get("joined", false)) else 3
	if GameState.money < cost or GameState.spirit < 5.0:
		return {"ok": false, "message": "祈祷需要至少 5 点灵性（非会员另捐 3 便士灯油钱）。"}
	GameState.money -= cost
	GameState.use_spirit(5.0)
	TransitSystem.player_restore_spirit(45.0)
	GameState.change_sanity(8.0)
	if world_ref() != null and world_ref().get("player") != null:
		world_ref().player.heal(world_ref().player.hp_max * 0.25)
	GameState.flags["sea_blessing_until"] = int(WorldClock.total_minutes) + 720
	QuestSystem.on_action("pray")
	add_contrib("sea_god_church", 12)
	GameState.recompute_derived()
	Sfx.play("e_holy", 0.8)
	return {"ok": true, "message": "海潮声仿佛在你胸腔里回响：灵性大幅回复，生命恢复 25%，理智 +8，获得海神庇佑（12 小时移速 +8%），教会贡献 +12。"}


func world_ref():
	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		return tree.current_scene.get("world")
	return null


func _process(delta: float) -> void:
	_maint_timer += delta
	if _maint_timer >= 2.0:
		_maint_timer = 0.0
		tick_maintenance()


func tick_maintenance() -> void:
	var now_m := int(WorldClock.total_minutes)
	# 借用到期收回
	var br: Dictionary = GameState.flags.get("borrowed_relic", {})
	if not br.is_empty() and now_m >= int(br.get("due_min", 0)):
		var rid := str(br.get("id", ""))
		GameState.remove_item(rid, 1)
		GameState.flags["borrowed_relic"] = {}
		GameState.recompute_derived()
		EventBus.notify("评议团借用期限已到：「%s」被神秘力量收回，库房的封条重新合上。" % str(GameData.item(rid).get("name", rid)), "world")
	# 禁语苦修圆满结算
	if bool(GameState.flags.get("vow_active", false)) and now_m >= int(GameState.flags.get("vow_silence_until", 0)):
		GameState.flags["vow_active"] = false
		GameState.flags["silence_mastery"] = int(GameState.flags.get("silence_mastery", 0)) + 1
		add_contrib("moss_ascetics", 40)
		GameState.recompute_derived()
		EventBus.notify("禁语苦修圆满！你在静默中磨去了浮躁：灵性上限永久额外提升，魔药扮演随之精进。", "legend")
		Sfx.play("levelup", 0.7)
	# 禁语修行中的持续冥想回灵
	if now_m < int(GameState.flags.get("vow_silence_until", 0)):
		_medit_timer += 2.0
		if _medit_timer >= 6.0:
			_medit_timer = 0.0
			GameState.spirit = minf(GameState.spirit_max, GameState.spirit + 2.5)
			GameState.reduce_madness(0.25)


func player_mods() -> Dictionary:
	var out := {"atk_pct": 0.0, "def_pct": 0.0, "hp_pct": 0.0, "spirit_pct": 0.0, "sanity_pct": 0.0, "speed_pct": 0.0, "crit": 0.0}
	var now_m := int(WorldClock.total_minutes)
	for o in all_orgs():
		var oid := str(o.get("id", ""))
		var s := st(oid)
		if not bool(s.get("joined", false)):
			continue
		var r := float(int(s.get("rank", 0)) + 1)
		match str(o.get("mechanic", "")):
			"silence":
				out["spirit_pct"] = float(out["spirit_pct"]) + 0.03 * r
			"qte", "war_drill":
				out["atk_pct"] = float(out["atk_pct"]) + 0.025 * r
			"mask", "gnosis":
				out["spirit_pct"] = float(out["spirit_pct"]) + 0.03 * r
			"mist", "antigonus":
				out["speed_pct"] = float(out["speed_pct"]) + 0.018 * r
			"sea":
				out["def_pct"] = float(out["def_pct"]) + 0.025 * r
			"blood_pact", "flesh_boon", "potion_charm":
				out["atk_pct"] = float(out["atk_pct"]) + 0.02 * r
				out["hp_pct"] = float(out["hp_pct"]) + 0.02 * r
			"temperance":
				out["def_pct"] = float(out["def_pct"]) + 0.03 * r
		# 派系分支效果
		var ch := str(s.get("choice", ""))
		if ch == "fate_council":
			out["crit"] = float(out["crit"]) + 0.04
		elif ch == "moon_congregation":
			out["hp_pct"] = float(out["hp_pct"]) + 0.10
		elif ch == "royal":
			out["sanity_pct"] = float(out["sanity_pct"]) + 0.08
		elif ch == "artificial":
			out["atk_pct"] = float(out["atk_pct"]) + 0.10
	# 心理炼金会人格面具
	if now_m < int(GameState.flags.get("psych_mask_until", 0)):
		match str(GameState.flags.get("psych_mask", "")):
			"tyrant": out["atk_pct"] = float(out["atk_pct"]) + 0.10
			"hermit": out["spirit_pct"] = float(out["spirit_pct"]) + 0.12
			"jester":
				out["speed_pct"] = float(out["speed_pct"]) + 0.08
				out["crit"] = float(out["crit"]) + 0.03
			"sun":
				out["hp_pct"] = float(out["hp_pct"]) + 0.10
				out["sanity_pct"] = float(out["sanity_pct"]) + 0.08
			"judge": out["def_pct"] = float(out["def_pct"]) + 0.12
			"lover":
				out["atk_pct"] = float(out["atk_pct"]) + 0.05
				out["speed_pct"] = float(out["speed_pct"]) + 0.05
			"magician":
				out["spirit_pct"] = float(out["spirit_pct"]) + 0.06
				out["crit"] = float(out["crit"]) + 0.02
	# 禁语苦修
	if now_m < int(GameState.flags.get("vow_silence_until", 0)):
		out["spirit_pct"] = float(out["spirit_pct"]) + 0.12
		out["sanity_pct"] = float(out["sanity_pct"]) + 0.08
	out["spirit_pct"] = float(out["spirit_pct"]) + float(int(GameState.flags.get("silence_mastery", 0))) * 0.04
	# 极光会神性层数
	out["atk_pct"] = float(out["atk_pct"]) + float(int(GameState.flags.get("aurora_divinity", 0))) * 0.02
	# 反占卜薄雾与海神庇佑
	if now_m < int(GameState.flags.get("fate_mist_until", 0)):
		out["speed_pct"] = float(out["speed_pct"]) + 0.05
	if now_m < int(GameState.flags.get("sea_blessing_until", 0)):
		out["speed_pct"] = float(out["speed_pct"]) + 0.08
	# 被禁忌之名注视的负面影响
	if now_m < int(GameState.flags.get("adam_gaze_until", 0)):
		out["sanity_pct"] = float(out["sanity_pct"]) - 0.10
	return out
