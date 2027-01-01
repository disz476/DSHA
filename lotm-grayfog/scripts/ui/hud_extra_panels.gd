class_name HUDExtraPanels
extends RefCounted
## 本轮新玩法与联机、金手指面板的统一构建器（直接挂进 HUD.modal_body，复用 HUD 主题与按钮组件）。
## 所有面板均绑定真实玩法逻辑与反馈；非授权者绝不可见金手指内部按钮与接口。

const PANEL_W := 800.0


static func _card(h: HUD, title: String = "", accent: Color = UITheme.C_GOLD) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(PANEL_W, 0)
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", h._panel_style())
	h.modal_body.add_child(pc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	pc.add_child(vb)
	if title != "":
		vb.add_child(h._h(title, 15, accent))
	return vb


static func _banner(h: HUD, key: String, height: float) -> void:
	var tex: Texture2D = Art.ui_texture(key)
	if tex == null:
		return
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(PANEL_W, height)
	h.modal_body.add_child(pc)
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.custom_minimum_size = Vector2(PANEL_W - 16, height - 8)
	pc.add_child(tr)


static func _refresh(h: HUD) -> void:
	if h.current_panel != "":
		h.call("_refresh_panel")


static func _msg_label(h: HUD) -> Label:
	var l: Label = h._h("", 13, UITheme.C_GOLD)
	h.modal_body.add_child(l)
	return l


static func _say(h: HUD, msg: String, good: bool = true) -> void:
	var l: Label = h.get_meta("_extra_msg_label", null)
	if l == null or not is_instance_valid(l):
		l = h._h("", 13, UITheme.C_GOLD)
		h.modal_body.add_child(l)
		h.set_meta("_extra_msg_label", l)
	l.text = msg
	l.add_theme_color_override("font_color", UITheme.C_GOLD if good else Color(0.95, 0.5, 0.45))
	l.reset_size()
	# 置顶显示反馈（保持在顶部横幅下方的独立反馈条，不滚动消失）
	var top_l: Label = h.get_meta("_extra_top_msg", null)
	if top_l == null or not is_instance_valid(top_l):
		top_l = Label.new()
		top_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		top_l.add_theme_font_size_override("font_size", 13)
		top_l.custom_minimum_size = Vector2(PANEL_W, 0)
		var pc := PanelContainer.new()
		pc.name = "ExtraFeedbackBar"
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_theme_stylebox_override("panel", h._panel_style())
		pc.add_child(top_l)
		h.modal_body.add_child(pc)
		h.modal_body.move_child(pc, 0 if not (h.modal_body.get_child(0) is TextureRect) else 1)
		h.set_meta("_extra_top_msg", top_l)
	top_l.text = msg
	top_l.add_theme_color_override("font_color", Color(0.96, 0.82, 0.42) if good else Color(0.96, 0.52, 0.46))


static func build(h: HUD, id: String) -> void:
	# 每次构建清理上一次反馈标签引用
	h.set_meta("_extra_top_msg", null)
	match id:
		"detective":
			_build_detective(h)
		"wanted":
			_build_wanted(h)
		"race":
			_build_race(h)
		"lottery":
			_build_lottery(h)
		"fortune":
			_build_fortune(h)
		"loot_roll":
			_build_loot_roll(h)
		"sovereign":
			_build_sovereign(h)
		"net":
			_build_net(h)


# ================================================================== 私家侦探事务所

static func _build_detective(h: HUD) -> void:
	_banner(h, "bg_detective_office", 116.0)
	h.modal_body.add_child(h._h("%s ｜ 已结委托 %d 件 ｜ 当前现金：%s（%d 便士）" % [
		DetectiveSystem.detective_rank(), DetectiveSystem.solved_count(), EconomicLife.fmt(GameState.money), GameState.money], 13, UITheme.C_GOLD))
	h.modal_body.add_child(h._h("「私家侦探，擅长处理各种事务，收费合理，严格遵守保密原则。」——原著私家侦探营业守则。到城市街道推门进「私家侦探事务所」，在委托台接案后跟着金色引路光轨出去勘查线索、推理或追凶。", 12, UITheme.C_TEXT_DIM))

	var st: Dictionary = DetectiveSystem.active_case()
	if not st.is_empty():
		var c := _card(h, "手上的委托：" + str(st.get("title", "")), UITheme.C_GOLD)
		c.add_child(h._h("委托人：%s ｜ 阶段：%s" % [str(st.get("client", "")), _stage_text(st)], 13, UITheme.C_GOOD))
		c.add_child(h._h("约定酬金：%d 便士（%s）" % [int(st.get("fee_pence", 0)), EconomicLife.fmt(int(st.get("fee_pence", 0)))], 12, UITheme.C_GOLD))
		var notes: Array = st.get("collected_notes", [])
		if not notes.is_empty():
			c.add_child(h._h("—— 已取证到的关键线索（推理时回看这些）——", 13, UITheme.C_GOLD))
			for n in notes:
				c.add_child(h._h("◆ " + str(n), 12, UITheme.C_TEXT))
		var opts: Array = st.get("options", [])
		if str(st.get("stage", "")) == "deduce":
			c.add_child(h._h("演绎推理 · 指认嫌疑人（根据上面证据链判断）：", 13, UITheme.C_GOLD))
			for i in range(opts.size()):
				var idx := i
				c.add_child(h._btn("嫌疑人 %d：%s" % [i + 1, str(opts[i])], func():
					var r: Dictionary = DetectiveSystem.deduce(idx, h.world)
					_refresh(h)
					_say(h, str(r.get("message", "")), bool(r.get("correct", true)))
				))
		elif str(st.get("stage", "")) == "battle":
			c.add_child(h._h("线索已指向城外窝点。城市内绝不动武刷怪：跟着金色光轨走到城门出城，进入荒野会自动刷出匪帮营地并光轨直指敌人。", 12, UITheme.C_GOOD))
			c.add_child(h._btn("重新指引城门/窝点光轨", func():
				DetectiveSystem._on_battle_stage_ready(h.world)
				h.close_panel()
			))
		elif str(st.get("stage", "")) == "investigate":
			c.add_child(h._btn("把金色引路光轨重新指到最近的线索点", func():
				h.close_panel()
				DetectiveSystem._point_waypoint_to_next_clue(h.world)
				if h.world:
					h.world.notify("跟着地面金色光轨走，靠近发光放大镜点按「交互」取证。", "guide")
			))
		elif str(st.get("stage", "")) in ["find_target", "return"]:
			c.add_child(h._h("跟着地面金色光轨走，靠近目标光圈按「交互」操作。", 12, UITheme.C_GOOD))
		c.add_child(h._btn("放弃当前委托（不扣钱）", func():
			DetectiveSystem.abandon_case()
			_refresh(h)
		))
	else:
		h.modal_body.add_child(h._h("当前手上没有进行中的委托，从下方今日委托板挑一单吧：", 13, UITheme.C_GOOD))

	# 今日委托板
	h.modal_body.add_child(h._sep())
	var off: int = int(h.get_meta("_det_board_off", 0))
	var board: Array = DetectiveSystem.make_board(off)
	var bhead := h._row()
	bhead.add_child(h._h("今日委托洽谈板（每日刷新，%d 件可选）" % board.size(), 16, UITheme.C_GOLD))
	bhead.add_child(h._btn("请街坊喝茶换一批（4 便士）", func():
		if GameState.money < 4:
			_say(h, "连 4 便士茶钱都不够，先去码头打打零工吧。", false)
			return
		GameState.money -= 4
		h.set_meta("_det_board_off", off + 1)
		_refresh(h)
	))
	h.modal_body.add_child(bhead)
	for card in board:
		var card_d: Dictionary = card
		var kind_tag: String = str({"track_return": "寻宠找回 · 送回交付", "clue_deduce": "现场取证 · 推理指认", "battle_case": "非凡/恶性追凶 · 城外战斗"}.get(str(card_d.get("kind", "")), "侦探委托"))
		var c2 := _card(h, "【%s】%s" % [kind_tag, str(card_d.get("title", ""))])
		c2.add_child(h._h("委托人：%s ｜ 报酬：%d 便士（%s）" % [str(card_d.get("client", "")), int(card_d.get("fee_pence", 0)), EconomicLife.fmt(int(card_d.get("fee_pence", 0)))], 12, UITheme.C_GOLD))
		c2.add_child(h._h(str(card_d.get("brief", "")), 12, UITheme.C_TEXT))
		var flow_txt := "流程：取完 2 处线索 → 找到走失宠物 → 跟光轨送回委托人处交付。" if str(card_d.get("kind", "")) == "track_return" else ("流程：取证 3 处物证 → 根据线索推理出真正的嫌疑人 → 指认成功领赏。" if str(card_d.get("kind", "")) == "clue_deduce" else "流程：取证现场痕迹 → 出城到荒野剿灭窝点敌人（%d 人）→ 当场领高额赏金与战利品。" % int(card_d.get("battle_total", 3)))
		c2.add_child(h._h(flow_txt, 11, UITheme.C_TEXT_DIM))
		c2.add_child(h._btn("接下这份委托（获取金色引路光轨）", func():
			var r: Dictionary = DetectiveSystem.accept_case(card_d, h.world)
			if bool(r.get("ok", false)):
				h.close_panel()
				if h.world:
					h.world.notify(str(r.get("message", "")), "quest")
					h.world.notify("提示：也可点开角色面板里的「侦探委托与赚钱」随时查看进度与线索复盘。", "info")
			else:
				_say(h, str(r.get("message", "接案失败")), false)
		))

	# 商道押镖区（真实出城护送、战斗与交付）
	h.modal_body.add_child(h._sep())
	h.modal_body.add_child(h._h("商道武装押镖（收定金、护送出城打退劫匪、抵达交货点收尾款）", 16, UITheme.C_GOLD))
	var esc: Dictionary = EconomicLife.escort_active()
	if not esc.is_empty():
		h.modal_body.add_child(h._h("当前押镖：%s ｜ 阶段 %s ｜ 剩余劫匪 %d ｜ 尾款 %d 便士" % [str(esc.get("name", "")), str(esc.get("stage", "")), int(esc.get("remaining", 0)), int(esc.get("payout", 0))], 12, UITheme.C_GOOD))
	for ec in EconomicLife.ESCORT_CONTRACTS:
		var cd: Dictionary = ec
		var r := h._row()
		r.add_child(h._h("%s：定金 %d + 尾款 %d（%d 名劫匪）" % [str(cd["name"]), int(cd["deposit"]), int(cd["payout"]), int(cd["bandits"])], 12))
		r.add_child(h._btn("接此押镖单", func():
			var rr: Dictionary = EconomicLife.accept_escort(str(cd["id"]), h.world)
			_say(h, str(rr.get("message", "")), bool(rr.get("ok", false)))
		))
		h.modal_body.add_child(r)

	var foot := h._row()
	foot.add_child(h._btn("打开赏金通缉榜（猎杀要犯赚金镑）", func(): h.open_panel("wanted")))
	foot.add_child(h._btn("去酒馆赛马博彩", func(): h.open_panel("race")))
	foot.add_child(h._btn("罗塞尔刮刮彩", func(): h.open_panel("lottery")))
	h.modal_body.add_child(foot)


static func _stage_text(st: Dictionary) -> String:
	match str(st.get("stage", "")):
		"investigate":
			return "现场勘查取证 %d/%d" % [int(st.get("clues_got", 0)), int(st.get("clues_total", 3))]
		"find_target":
			return "线索已锁定目标，前往位置抱起走失宠物"
		"return":
			return "已抱到小家伙，跟光轨回委托人处当面交付"
		"deduce":
			return "证据链闭合，进行演绎推理指认"
		"battle":
			return "城外窝点追剿：已击毙 %d/%d" % [int(st.get("combat_killed", 0)), int(st.get("combat_total", 3))]
	return str(st.get("stage", ""))


static func _build_wanted(h: HUD) -> void:
	h.modal_body.add_child(h._h("皇家警察厅与海军部 · 联合赏金通缉令", 17, UITheme.C_GOLD))
	h.modal_body.add_child(h._h("原著中格尔曼·斯帕罗正是靠猎杀海盗赚取高昂赏金（海盗「飓风中将」齐林格斯的悬赏金高达一万金镑）。接下通缉令后，目标会藏身城外荒野——出城跟随金色引路光轨追踪、真枪实弹击倒目标，赏金立即兑付。城中安全区绝不刷匪。", 12, UITheme.C_TEXT_DIM))
	h.modal_body.add_child(h._h("当前赏金猎人账户：%s（%d 便士）｜ 已领取赏金次数：%d" % [EconomicLife.fmt(GameState.money), GameState.money, int(GameState.stats_counters.get("bounties_claimed", 0))], 13, UITheme.C_GOOD))
	var cur: Dictionary = DetectiveSystem.active_wanted()
	if not cur.is_empty():
		var c := _card(h, "正在追捕：" + str(cur.get("name", "")), UITheme.C_GOLD)
		c.add_child(h._h("罪名：%s ｜ 赏格：%d 便士（%s）" % [str(cur.get("crime", "")), int(cur.get("bounty", 0)), EconomicLife.fmt(int(cur.get("bounty", 0)))], 12))
		var rr := h._row()
		rr.add_child(h._btn("把光轨指向城门（出城追捕）", func():
			h.close_panel()
			DetectiveSystem._point_to_gate_safe(h.world)
		))
		rr.add_child(h._btn("放弃这张通缉令", func():
			DetectiveSystem.abandon_wanted()
			_refresh(h)
		))
		h.modal_body.add_child(rr)

	for w in DetectiveSystem.wanted_list():
		var wd: Dictionary = w
		var c2 := _card(h, "%s ｜ 悬赏 %d 便士（%s）" % [str(wd.get("name", "")), int(wd.get("bounty", 0)), EconomicLife.fmt(int(wd.get("bounty", 0)))])
		c2.add_child(h._h("罪名：" + str(wd.get("crime", "")), 12))
		c2.add_child(h._h("难度参考：" + str(wd.get("note", "")), 12, Color(0.95, 0.72, 0.42)))
		c2.add_child(h._btn("揭下这张通缉令去追捕", func():
			var r: Dictionary = DetectiveSystem.accept_wanted(str(wd.get("id", "")), h.world)
			if bool(r.get("ok", false)):
				h.close_panel()
				h.world.notify(str(r.get("message", "")), "quest")
			else:
				_say(h, str(r.get("message", "")), false)
		))
	h.modal_body.add_child(h._btn("返回侦探委托板", func(): h.open_panel("detective")))


# ================================================================== 赛马博彩

static func _build_race(h: HUD) -> void:
	h.modal_body.add_child(h._h("艾斯普皇家赛马场 · 跑马博彩厅", 17, UITheme.C_GOLD))
	h.modal_body.add_child(h._h("维多利亚时代最流行的国民娱乐之一。选好马匹下注，按下开赛——赛道上的马儿会真的撒蹄狂奔、弯道抢位，第一个冲线者定胜负！热门马赔率低但稳，冷门马赔率高能爆冷。", 12, UITheme.C_TEXT_DIM))
	h.modal_body.add_child(h._h("现金：%d 便士（%s）" % [GameState.money, EconomicLife.fmt(GameState.money)], 13, UITheme.C_GOLD))

	var track := HorseTrackView.new()
	track.custom_minimum_size = Vector2(PANEL_W, 204.0)
	h.modal_body.add_child(track)
	h.set_meta("_race_track", track)

	var status_l: Label = h._h("请选择马匹与注额后点「下注开赛」。", 13, UITheme.C_GOOD)
	h.modal_body.add_child(status_l)
	var pick_idx: int = int(h.get_meta("_race_pick", 0))
	var stake_edit := LineEdit.new()
	stake_edit.text = str(h.get_meta("_race_stake_text", "100"))
	stake_edit.placeholder_text = "下注便士数（最低 10）"
	stake_edit.custom_minimum_size = Vector2(220, 34)
	h.modal_body.add_child(stake_edit)

	var row := h._row()
	for i in range(EconomicLife.HORSES.size()):
		var hd: Dictionary = EconomicLife.HORSES[i]
		var idx := i
		var tag := ("[选中] " if i == pick_idx else "") + "%s（%.1f倍）" % [str(hd["name"]), float(hd["odds"])]
		row.add_child(h._btn(tag, func():
			h.set_meta("_race_pick", idx)
			h.set_meta("_race_stake_text", stake_edit.text)
			_refresh(h)
		))
	h.modal_body.add_child(row)

	var pick_note: String = str(EconomicLife.HORSES[clampi(int(h.get_meta("_race_pick", 0)), 0, 3)]["note"])
	h.modal_body.add_child(h._h("选中马匹近况：" + pick_note, 12, UITheme.C_TEXT_DIM))
	var tip_btn := h._btn("花 5 便士买马经内参（查看哪匹马今天状态最好）", func():
		if GameState.money < 5:
			_say(h, "现金不足。", false)
			return
		GameState.money -= 5
		var form_info := _horse_form_tip()
		status_l.text = form_info
		status_l.add_theme_color_override("font_color", UITheme.C_GOLD)
		_say(h, form_info)
	)
	h.modal_body.add_child(tip_btn)

	var old_race: Dictionary = h.get_meta("_race_obj", {})
	var running: bool = not old_race.is_empty() and bool(old_race.get("ok", false)) and not bool(old_race.get("finished", false))
	var start_btn := h._btn("下注开赛！", func():
		var cur_r: Dictionary = h.get_meta("_race_obj", {})
		if not cur_r.is_empty() and bool(cur_r.get("ok", false)) and not bool(cur_r.get("finished", false)):
			_say(h, "这一场马还在跑呢，等冲线后再买下一场。", false)
			return
		var st := maxi(10, int(stake_edit.text.to_int()))
		var r: Dictionary = EconomicLife.create_race(st, int(h.get_meta("_race_pick", 0)))
		if not bool(r.get("ok", false)):
			_say(h, str(r.get("message", "下注失败")), false)
			return
		h.set_meta("_race_obj", r)
		track.start_data(r)
		status_l.text = "开闸！马群冲出去了，眼睛盯紧你押的马！"
		Sfx.play("bell", 0.6)
	)
	start_btn.disabled = running
	h.modal_body.add_child(start_btn)

	track.race_completed.connect(func(r: Dictionary) -> void:
		var pick := int(r.get("pick", 0))
		var win := int(r.get("winner", -1))
		var payout := int(r.get("payout", 0))
		if payout > 0:
			status_l.text = "你的「%s」率先冲线夺冠！彩金赔付 %d 便士（约 %s）已落袋！" % [str(EconomicLife.HORSES[pick]["name"]), payout, EconomicLife.fmt(payout)]
			status_l.add_theme_color_override("font_color", Color(0.55, 0.95, 0.55))
			_say(h, "恭喜压中头马！赢得 %s！" % EconomicLife.fmt(payout), true)
		else:
			status_l.text = "第一名是「%s」，你押的「%s」没能冲在最前，注金打了水漂。" % [str(EconomicLife.HORSES[win]["name"]), str(EconomicLife.HORSES[pick]["name"])]
			status_l.add_theme_color_override("font_color", Color(0.95, 0.5, 0.45))
		h.set_meta("_race_obj", r)
		if h.current_panel == "race":
			start_btn.disabled = false
	)
	if not old_race.is_empty():
		track.start_data(old_race)
		if bool(old_race.get("finished", false)):
			status_l.text = "上一场已完赛，冠军是「%s」。" % str(EconomicLife.HORSES[int(old_race.get("winner", 0))]["name"])

	var foot := h._row()
	foot.add_child(h._btn("去旁边刮罗塞尔彩票", func(): h.open_panel("lottery")))
	foot.add_child(h._btn("去摆塔罗占卜摊", func(): h.open_panel("fortune")))
	foot.add_child(h._btn("去交易所买股票（更长期的投资）", func(): h.open_panel("stock")))
	h.modal_body.add_child(foot)


static func _horse_form_tip() -> String:
	# 每天由日序确定的马房状态偏好（与 EconomicLife 赛中加成同种子，真正预测当日状态）
	var best_i := 0
	var best_v := -1.0
	var txt_parts: Array = []
	for i in range(EconomicLife.HORSES.size()):
		var f := EconomicLife.horse_form_bonus(i)
		txt_parts.append("%s 状态%+.1f%%" % [str(EconomicLife.HORSES[i]["name"]), f * 100.0])
		if f > best_v:
			best_v = f
			best_i = i
	return "马房内部消息：今天「%s」的马蹄铁新换、草料最足，状态最佳（具体数值：%s）" % [str(EconomicLife.HORSES[best_i]["name"]), "，".join(txt_parts)]


# ================================================================== 刮刮乐彩票

static func _build_lottery(h: HUD) -> void:
	h.modal_body.add_child(h._h("罗塞尔彩票 · 刮刮乐柜台", 17, UITheme.C_GOLD))
	h.modal_body.add_child(h._h("票价 10 便士一张，最高头奖 600 便士（2.5 金镑）！用手指或鼠标在银色涂层上真实涂抹刮开。提醒：这是博彩小游戏而非理财渠道，长期期望返奖约七成，小赌怡情。每日限售 40 张防沉迷。", 12, UITheme.C_TEXT_DIM))
	var bought := int(GameState.flags.get("lottery_count_today", 0)) if int(GameState.flags.get("lottery_day", -99)) == WorldClock.day_index() else 0
	h.modal_body.add_child(h._h("今日已购 %d / %d 张 ｜ 现金：%d 便士（%s）" % [bought, EconomicLife.LOTTERY_DAILY_MAX, GameState.money, EconomicLife.fmt(GameState.money)], 13, UITheme.C_GOLD))

	var card := ScratchCardView.new()
	card.custom_minimum_size = Vector2(PANEL_W, 236.0)
	h.modal_body.add_child(card)

	var ticket: Dictionary = h.get_meta("_lot_ticket", {})
	if ticket.is_empty() or not bool(ticket.get("ok", false)):
		# 未买票时展示一张已刮开的样票吸引玩家，但不给奖励
		card.setup_ticket({"ok": true, "prize": 120, "tag": "展示样票", "cleared": 192, "settled": true, "serial": 202688})
	else:
		card.setup_ticket(ticket)

	var msg_l: Label = h._h("买一张后用手指在银色涂层上刮开试试手气吧！" if ticket.is_empty() else ("这张彩票已揭晓，还可继续买一张。" if bool(ticket.get("settled", false)) else "涂层还没刮完，继续用手指刮银色区域！"), 13, UITheme.C_GOOD)
	h.modal_body.add_child(msg_l)

	card.revealed.connect(func(t: Dictionary) -> void:
		msg_l.text = "揭晓：%s，奖金 %d 便士已入账！" % [str(t.get("tag", "")), int(t.get("prize", 0))] if int(t.get("prize", 0)) > 0 else "这张空门了，没有中奖。明天手气会更好！"
		msg_l.add_theme_color_override("font_color", Color(0.55, 0.95, 0.55) if int(t.get("prize", 0)) > 0 else UITheme.C_TEXT_DIM)
	)

	var r := h._row()
	r.add_child(h._btn("花 10 便士买一张新票", func():
		var t: Dictionary = EconomicLife.new_lottery_ticket()
		if not bool(t.get("ok", false)):
			_say(h, str(t.get("message", "购买失败")), false)
			return
		h.set_meta("_lot_ticket", t)
		card.setup_ticket(t)
		msg_l.text = "新票已到手！用鼠标或手指直接在银色涂层上涂抹刮开。"
		msg_l.add_theme_color_override("font_color", UITheme.C_GOLD)
		# 轻刷新顶部现金显示而不清空画布：只更新现金标签在下一拍自动随 _refresh_hud 更新，这里不整页重刷避免丢画布
	))
	r.add_child(h._btn("手指累了？一键刮开当前这张", func():
		var cur_t: Dictionary = h.get_meta("_lot_ticket", {})
		if cur_t.is_empty() or not bool(cur_t.get("ok", false)):
			_say(h, "先点左边「买一张新票」。", false)
			return
		card.force_reveal()
	))
	r.add_child(h._btn("去隔壁下注赛马", func():
		h.set_meta("_lot_ticket", {})
		h.open_panel("race")
	))
	h.modal_body.add_child(r)


# ================================================================== 塔罗占卜摊

static func _build_fortune(h: HUD) -> void:
	h.modal_body.add_child(h._h("街头塔罗占卜摊（原著占卜家经典谋生之道）", 17, UITheme.C_GOLD))
	var day: int = WorldClock.day_index()
	var cnt := int(GameState.flags.get("fortune_count", 0)) if int(GameState.flags.get("fortune_day", -99)) == day else 0
	h.modal_body.add_child(h._h("克莱恩早期在廷根靠摆占卜摊给路人解牌赚便士、练占卜家扮演。流程：招呼路人 → 逐张点击牌背翻开三张塔罗 → 根据牌面正逆位选最贴切的解牌。今天已接待 %d/12 位客人。" % cnt, 12, UITheme.C_TEXT_DIM))

	var st: Dictionary = h.get_meta("_fortune_st", {})
	var msg_l: Label = h._h("点击下方「招呼一位路人坐下」开始这一单。", 13, UITheme.C_GOLD)
	h.modal_body.add_child(msg_l)

	if st.is_empty() or not bool(st.get("ok", false)) or bool(st.get("done", false)):
		if not st.is_empty() and bool(st.get("done", false)):
			msg_l.text = str(h.get_meta("_fortune_last_msg", "上一单已结算完成。")) + "\n（本单小费 %d 便士，当前现金 %d 便士）" % [int(st.get("reward", 0)), GameState.money]
			msg_l.add_theme_color_override("font_color", Color(0.55, 0.95, 0.55))
		h.modal_body.add_child(h._btn("招呼一位路人坐下占卜", func():
			var ns: Dictionary = EconomicLife.start_fortune()
			if not bool(ns.get("ok", false)):
				_say(h, str(ns.get("message", "今天客人满了")), false)
				return
			h.set_meta("_fortune_st", ns)
			_refresh(h)
		))
	else:
		var case_d: Dictionary = st.get("case", {})
		h.modal_body.add_child(h._h("来客：%s" % str(case_d.get("client", "")), 14, UITheme.C_GOLD))
		h.modal_body.add_child(h._h("「%s」" % str(case_d.get("question", "")), 14, UITheme.C_TEXT))
		var cards_row := h._row()
		cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
		var cards_arr: Array = case_d.get("cards", [])
		var rev_arr: Array = st.get("revealed", [false, false, false])
		for i in range(3):
			if i >= cards_arr.size():
				break
			var cd: Dictionary = cards_arr[i]
			var holder := VBoxContainer.new()
			holder.custom_minimum_size = Vector2(236, 232)
			var tv := TarotCardView.new()
			tv.custom_minimum_size = Vector2(228, 192)
			tv.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			holder.add_child(tv)
			var is_rev := bool(rev_arr[i]) if i < rev_arr.size() else false
			tv.setup_card(str(cd.get("name", "愚者")), bool(cd.get("rev", false)), is_rev)
			var idx: int = i
			var flip_btn: Button = h._btn("已翻开" if is_rev else "点击翻开牌背", func():
				if bool(st.get("done", false)):
					return
				if EconomicLife.flip_fortune_card(st, idx):
					h.set_meta("_fortune_st", st)
					_refresh(h)
			)
			flip_btn.disabled = is_rev
			holder.add_child(flip_btn)
			cards_row.add_child(holder)
		h.modal_body.add_child(cards_row)

		var all_up_now := true
		for rr in st.get("revealed", [false, false, false]):
			if not bool(rr):
				all_up_now = false
		if not all_up_now:
			msg_l.text = "逐张点击三张塔罗牌下方的「点击翻开牌背」把牌翻开（%d/3 已翻）。" % _count_true(rev_arr)
		else:
			msg_l.text = "三张牌已全部翻开！根据牌面正逆位含义，选最贴切的解牌："
		var answers: Array = case_d.get("answers", [])
		for ai in range(answers.size()):
			var ans: Dictionary = answers[ai]
			var choice: int = ai
			var b: Button = h._btn("解读 %d：%s" % [ai + 1, str(ans.get("text", ""))], func():
				var r: Dictionary = EconomicLife.interpret_fortune(st, choice)
				if not bool(r.get("ok", false)):
					_say(h, str(r.get("message", "先翻完牌")), false)
					return
				h.set_meta("_fortune_st", st)
				h.set_meta("_fortune_last_msg", str(r.get("message", "已结算")))
				_refresh(h)
			)
			b.custom_minimum_size = Vector2(PANEL_W, 48)
			b.disabled = not all_up_now
			h.modal_body.add_child(b)


static func _count_true(arr: Array) -> int:
	var n := 0
	for v in arr:
		if bool(v):
			n += 1
	return n


# ================================================================== 战利品 Roll 点分配

static func _build_loot_roll(h: HUD) -> void:
	var cur: Dictionary = LootRollSystem.current_item()
	h.modal_body.add_child(h._h("战利品分配（%s）" % LootRollSystem.rule_text(), 12, UITheme.C_TEXT_DIM))
	var parts: Array = LootRollSystem.participants_names()
	h.modal_body.add_child(h._h("本次参与分配的成员（%d）：%s" % [parts.size(), "、".join(parts)], 12, UITheme.C_GOOD))

	if cur.is_empty():
		h.modal_body.add_child(h._h("当前没有待分配的战利品。击败野外首领、通缉匪首或非凡强敌会自动掉落装备进入战利品池（单机掉落会同步在这里；联机由房主同步全房间）。", 14, UITheme.C_GOLD))
	else:
		var iid := str(cur.get("item_id", ""))
		var item: Dictionary = GameData.item(iid)
		var iname := str(item.get("name", iid))
		var c := _card(h, "正在分配装备：%s ×%d" % [iname, int(cur.get("count", 1))], UITheme.C_GOLD)
		var top_r := HBoxContainer.new()
		top_r.add_theme_constant_override("separation", 14)
		var icon := TextureRect.new()
		icon.texture = Art.item_icon(iid)
		icon.custom_minimum_size = Vector2(76, 76)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		top_r.add_child(icon)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cat_cn: String = str({"equipment": "装备武器", "artifact": "教会封印物/圣物", "talisman": "符咒", "material": "神秘材料", "potion": "魔药成品", "mystic_material": "非凡材料"}.get(str(item.get("category", "")), "珍贵物品"))
		info.add_child(h._h("来源：%s 掉落 ｜ 类别：%s" % [str(cur.get("source", "强敌")), cat_cn], 12, UITheme.C_TEXT_DIM))
		var desc := str(item.get("desc", ""))
		if desc == "":
			desc = str(item.get("description", "珍贵的战利品，Roll 赢了就归你。"))
		info.add_child(h._h(desc.substr(0, 110), 13, UITheme.C_TEXT))
		top_r.add_child(info)
		c.add_child(top_r)

		var phase := str(cur.get("phase", "choose"))
		if phase == "choose":
			var rr := h._row()
			rr.alignment = BoxContainer.ALIGNMENT_CENTER
			var b_need := h._btn("需求 Roll（全力要这件）", func(): _do_roll_choice(h, "need"))
			var b_greed := h._btn("贪婪 Roll（随便试试）", func(): _do_roll_choice(h, "greed"))
			var b_pass := h._btn("放弃（让给队友）", func(): _do_roll_choice(h, "pass"))
			for b in [b_need, b_greed, b_pass]:
				b.custom_minimum_size = Vector2(240, 48)
				b.add_theme_font_size_override("font_size", 14)
				rr.add_child(b)
			c.add_child(rr)
			if LootRollSystem.has_multi_players() and Net.is_host:
				c.add_child(h._btn("房主特权：立即结算此件（未投者视为放弃，防挂机卡全队）", func():
					LootRollSystem.host_force_settle_current()
					_refresh(h)
				))
		elif phase == "waiting":
			c.add_child(h._h("你已选择【%s】并掷出点数，已提交给联机房主仲裁。其他玩家投完后结果会实时同步过来…" % str(cur.get("mode", "greed")), 14, UITheme.C_GOLD))
			if Net.is_host:
				c.add_child(h._btn("房主立即结算（未投者视为放弃）", func():
					LootRollSystem.host_force_settle_current()
					_refresh(h)
				))
		else:
			# done
			var win_me := bool(cur.get("winner_is_me", false))
			var banner_txt := "你 Roll 赢了！「%s」已经放进你的背包！" % iname if win_me else "这件战利品归【%s】所有。" % str(cur.get("winner_name", "队友"))
			c.add_child(h._h(banner_txt, 16, Color(0.55, 0.95, 0.55) if win_me else UITheme.C_GOLD))
			var detail := str(cur.get("detail", ""))
			if detail != "":
				c.add_child(h._h(detail, 13, UITheme.C_TEXT))
			var rem := LootRollSystem.queue.size()
			if rem > 0 or not cur.is_empty():
				c.add_child(h._btn("继续下一件战利品（后面还有 %d 件排队）" % rem, func():
					LootRollSystem.next_item()
					_refresh(h)
				))
			if LootRollSystem.queue.size() > 0 and not LootRollSystem.has_multi_players():
				c.add_child(h._btn("单机省事：一键帮我 Roll 完后面所有战利品", func():
					var n := LootRollSystem.quick_roll_all_single()
					_refresh(h)
					_say(h, "已快速投骰分配完 %d 件战利品，翻翻背包看看收获吧！" % n)
				))

	if LootRollSystem.history.size() > 0:
		h.modal_body.add_child(h._sep())
		h.modal_body.add_child(h._h("最近分配记录", 13, UITheme.C_TEXT_DIM))
		var lines: Array = []
		for rec in LootRollSystem.history.slice(maxi(0, LootRollSystem.history.size() - 6)):
			lines.append("「%s」→ %s" % [str(GameData.item(str(rec.get("item_id", ""))).get("name", "?")), str(rec.get("winner", ""))])
		h.modal_body.add_child(h._h("\n".join(lines), 12, UITheme.C_TEXT_DIM))
	h.modal_body.add_child(h._btn("收起分配面板（继续在地图上操作）", func(): h.close_panel()))


static func _do_roll_choice(h: HUD, mode: String) -> void:
	Sfx.play("card", 0.85)
	Sfx.haptic("tap")
	var r: Dictionary = LootRollSystem.choose(mode)
	if not bool(r.get("ok", false)):
		_say(h, str(r.get("message", "投骰失败")), false)
		return
	if h.current_panel == "loot_roll":
		_refresh(h)


# ================================================================== 神主专属内测金手指工坊

static func _build_sovereign(h: HUD) -> void:
	# 铁律守卫：未授权者永远打不开这个面板
	if not MetaProgress.cheat_active():
		h.close_panel()
		return

	h.modal_body.add_child(h._h("神主专属 · 内测特权工坊（仅授权者可入）", 18, Color(1.0, 0.84, 0.36)))
	h.modal_body.add_child(h._h("这里的所有功能只供你内测体验与验收内容，所有金手指接口都带授权校验：普通玩家既看不到入口，也调不动接口、改存档开关也无效。正常游戏平衡丝毫不受影响。", 12, UITheme.C_GOOD))
	var top_note: Label = h._h("点下面任意按钮立即生效。", 14, UITheme.C_GOLD)
	h.modal_body.add_child(top_note)
	h.set_meta("_sov_note", top_note)

	var msg := func(r: Dictionary) -> void:
		top_note.text = str(r.get("message", "已执行。"))
		top_note.add_theme_color_override("font_color", Color(0.55, 0.95, 0.55) if bool(r.get("ok", false)) else Color(0.95, 0.5, 0.45))
		Sfx.play("levelup" if bool(r.get("ok", false)) else "error", 0.7)
		Sfx.haptic("good")
		# 不整页重刷保留输入选择；开关文字单独由刷新按钮更新
		h.modal_body.get_meta("_dummy", 0)
		return

	# 1. 财富
	var c1 := _card(h, "一、财富自由（内测专用）")
	var r1 := h._row()
	r1.add_child(h._btn("+1 万金镑（240 万便士）", func(): msg.call(SovereignCheats.grant_money(2400000))))
	r1.add_child(h._btn("+100 万金镑", func(): msg.call(SovereignCheats.grant_money(240000000))))
	r1.add_child(h._btn("银行各户头灌满巨款", func(): msg.call(SovereignCheats.fill_bank())))
	c1.add_child(r1)

	# 2. 途径与序列自由切换（22 途径 × 序列 0~9 全技能）
	var c2 := _card(h, "二、22 条途径 · 任意序列一键体验（自动配齐原著该序列全部技能 + 100% 消化）")
	var r2 := h._row()
	var pw_opt := OptionButton.new()
	pw_opt.custom_minimum_size = Vector2(280, 36)
	pw_opt.add_theme_font_size_override("font_size", 13)
	var pw_ids: Array = GameData.pathway_ids()
	pw_ids.sort()
	for pid in pw_ids:
		pw_opt.add_item(str(GameData.pathway(str(pid)).get("name", pid)) + "（" + str(pid) + "）")
		pw_opt.set_item_metadata(pw_opt.item_count - 1, str(pid))
	r2.add_child(pw_opt)
	var seq_opt := OptionButton.new()
	seq_opt.custom_minimum_size = Vector2(180, 36)
	for t in range(0, 10):
		seq_opt.add_item("序列 %d" % t if t > 0 else "序列 0（真神）")
	r2.add_child(seq_opt)
	c2.add_child(r2)
	var r2b := h._row()
	r2b.add_child(h._btn("一键成为该途径该序列", func():
		var pid := str(pw_opt.get_selected_metadata())
		var t := clampi(seq_opt.selected, 0, 9)
		msg.call(SovereignCheats.set_pathway_sequence(pid, t))
	))
	r2b.add_child(h._btn("序列 0 真神加冕（附唯一性）", func():
		var pid := str(pw_opt.get_selected_metadata())
		msg.call(SovereignCheats.become_true_god(pid))
	))
	r2b.add_child(h._btn("当前序列魔药立即 100% 消化", func(): msg.call(SovereignCheats.instant_digest())))
	c2.add_child(r2b)

	# 3. 源质与神器包
	var c3 := _card(h, "三、九大源质与神器体验包")
	c3.add_child(h._btn("一键凝聚全部九大源质（点亮源质权柄技能）", func(): msg.call(SovereignCheats.claim_all_sefirah())))
	c3.add_child(h._btn("领内测神器匣（许愿神灯、魔镜阿罗德斯、蠕动的饥饿、丧钟等 8 件）", func(): msg.call(SovereignCheats.give_relic_box())))
	var r3 := h._row()
	var it_opt := OptionButton.new()
	it_opt.custom_minimum_size = Vector2(420, 36)
	var item_ids: Array = []
	for iid in GameData.items.keys():
		var it: Dictionary = GameData.item(str(iid))
		var cat := str(it.get("category", ""))
		if cat in ["artifact", "equipment", "talisman", "potion"]:
			item_ids.append(str(iid))
	item_ids.sort()
	for iid in item_ids:
		it_opt.add_item(str(GameData.item(iid).get("name", iid)))
		it_opt.set_item_metadata(it_opt.item_count - 1, iid)
	r3.add_child(it_opt)
	var cnt_edit := LineEdit.new()
	cnt_edit.text = "1"
	cnt_edit.custom_minimum_size = Vector2(70, 36)
	r3.add_child(cnt_edit)
	r3.add_child(h._btn("发放选中物品", func():
		var iid := str(it_opt.get_selected_metadata())
		msg.call(SovereignCheats.give_item(iid, maxi(1, int(cnt_edit.text.to_int()))))
	))
	c3.add_child(r3)

	# 4. 状态与内测战斗特权
	var c4 := _card(h, "四、内测战斗特权与状态")
	c4.add_child(h._btn("生命/灵性/理智/饱食全部拉满并解锁全部魔药配方", func(): msg.call(SovereignCheats.refill_all())))
	var r4 := h._row()
	r4.add_child(h._btn("开关：无敌护盾（不受伤）", func(): msg.call(SovereignCheats.toggle_privilege("invincible"))))
	r4.add_child(h._btn("开关：秒杀光环（周围自动清场）", func(): msg.call(SovereignCheats.toggle_privilege("one_shot"))))
	r4.add_child(h._btn("开关：无限体力灵性自动回满", func(): msg.call(SovereignCheats.toggle_privilege("auto_refill"))))
	c4.add_child(r4)

	# 5. 召唤陪练与神祇降临
	var c5 := _card(h, "五、召唤陪练与神祇降临（测技能特效与弑神手感）")
	var r5 := h._row()
	r5.add_child(h._btn("召唤 5 只低阶陪练怪", func(): msg.call(SovereignCheats.summon_training("low", h.world))))
	r5.add_child(h._btn("召唤高阶圣者级陪练", func(): msg.call(SovereignCheats.summon_training("high", h.world))))
	r5.add_child(h._btn("召唤源质守卫 Boss", func(): msg.call(SovereignCheats.summon_training("guardian", h.world))))
	c5.add_child(r5)
	var gods: Array = DivinitySystem.get("gods") if DivinitySystem.get("gods") != null else []
	if gods.size() > 0:
		var r5b := h._row()
		var g_opt := OptionButton.new()
		g_opt.custom_minimum_size = Vector2(280, 36)
		for g in gods:
			g_opt.add_item(str(g.get("name", "神明")))
			g_opt.set_item_metadata(g_opt.item_count - 1, str(g.get("id", "")))
		r5b.add_child(g_opt)
		r5b.add_child(h._btn("召唤该神祇化身降临（可挑战弑神夺神位）", func():
			msg.call(SovereignCheats.summon_deity(str(g_opt.get_selected_metadata()), h.world))
		))
		c5.add_child(r5b)

	# 6. 队伍与时间天气与内测传送门
	var c6 := _card(h, "六、队伍、时间天气与内测直达门扉")
	c6.add_child(h._btn("全员同伴入队并拉满好感", func(): msg.call(SovereignCheats.recruit_full_party())))
	var r6 := h._row()
	r6.add_child(h._btn("时间 +1 小时", func():
		WorldClock.fast_forward(60)
		msg.call({"ok": true, "message": "时间已推进 1 小时（用真实分钟累加器，不会卡住）。"})
	))
	r6.add_child(h._btn("时间跳到深夜 23 点", func():
		var cur_h := WorldClock.hour()
		var diff := (23 - cur_h + 24) % 24
		if diff == 0:
			diff = 24
		WorldClock.fast_forward(diff * 60)
		msg.call({"ok": true, "message": "已快进到深夜（适合测邪神呓语与夜间任务）。"})
	))
	for wname in ["晴朗", "雷雨", "大雾", "小雪"]:
		var wn: String = str(wname)
		r6.add_child(h._btn("天气·" + wn, func():
			WorldClock.weather = wn
			EventBus.weather_changed.emit(wn)
			msg.call({"ok": true, "message": "天气已切换为 " + wn})
		))
	c6.add_child(r6)
	var map_ids: Array = GameData.fixed_maps.keys()
	map_ids.sort()
	if map_ids.size() > 0:
		var r6b := h._row()
		var m_opt := OptionButton.new()
		m_opt.custom_minimum_size = Vector2(340, 36)
		for mid in map_ids:
			var md: Dictionary = GameData.fixed_maps[str(mid)]
			m_opt.add_item(str(md.get("name", mid)) + "（" + str(mid) + "）")
			m_opt.set_item_metadata(m_opt.item_count - 1, str(mid))
		r6b.add_child(m_opt)
		r6b.add_child(h._btn("内测门扉直达该地图", func():
			h.close_panel()
			msg.call(SovereignCheats.warp_to_map(str(m_opt.get_selected_metadata()), h.world))
		))
		c6.add_child(r6b)


# ================================================================== 联机大厅（可进、可同步单机角色、独立存档）

static func _build_net(h: HUD) -> void:
	h.modal_body.add_child(h._h("灰雾联机大厅（ENet / WebSocket 实时联机）", 18, UITheme.C_GOLD))
	var st_col: Color = UITheme.C_GOOD if Net.active else UITheme.C_TEXT_DIM
	h.modal_body.add_child(h._h("状态：%s ｜ 本机局域网 IP：%s ｜ 联机独立存档：%s" % [
		Net.status, "、".join(Net.lan_addresses()) if Net.lan_addresses().size() > 0 else "未检测到（请连 Wi-Fi 或开手机热点）",
		"已启用独立联机档案" if Net.coop_session_ready else "进入联机时自动启用保护"], 12, st_col))
	h.modal_body.add_child(h._h("联机数据同步与单机隔离说明：联机时大家进入同一地图、位置/聊天实时同步、首领战利品 Roll 点归属全房间同步且只发一次；联机存档单独写在联机专用文件里。进入联机前会自动拍下你单机角色的快照，退出联机一键还原，单机各玩各的绝不被联机污染。", 12, UITheme.C_TEXT_DIM))

	# 联机存档与单机接入
	var c_save := _card(h, "一、联机独立存档 & 把单机角色接进来", UITheme.C_GOLD)
	var r_s1 := h._row()
	var slot_opt := OptionButton.new()
	slot_opt.custom_minimum_size = Vector2(200, 34)
	for s in range(1, 6):
		slot_opt.add_item("单机槽位 %d" % s)
		slot_opt.set_item_metadata(slot_opt.item_count - 1, s)
	r_s1.add_child(slot_opt)
	r_s1.add_child(h._btn("把该单机角色同步进联机档", func():
		var s := int(slot_opt.get_selected_metadata())
		if not Net.coop_session_ready:
			var br: Dictionary = Net.begin_isolated_coop(h.world, "import_slot", s)
			_say(h, str(br.get("message", "已切入联机档")), bool(br.get("ok", false)))
		else:
			var r: Dictionary = SaveManager.import_single_slot_into_current_world(s)
			if bool(r.get("ok", false)):
				SaveManager.save_coop_session(true)
				if h.world != null and is_instance_valid(h.world.player):
					h.world.player.sync_from_state()
					h.world.player.refresh_abilities()
			_say(h, str(r.get("message", "已同步")), bool(r.get("ok", false)))
	))
	r_s1.add_child(h._btn("继续上次联机存档", func():
		if not Net.coop_session_ready:
			Net.coop_session_ready = true
		# 先拍快照再读联机档
		if Net._pre_coop_snapshot.is_empty():
			Net._pre_coop_snapshot = SaveManager.capture_memory_snapshot()
		if SaveManager.load_coop_session():
			_say(h, "已读取联机专用存档的角色进度。")
		else:
			_say(h, "没有找到历史联机存档。", false)
	))
	c_save.add_child(r_s1)
	var r_s2 := h._row()
	r_s2.add_child(h._btn("退出联机并恢复单机原进度（联机档另存）", func():
		Net.leave_coop_and_restore(h.world)
		_refresh(h)
		_say(h, "已断开联机并还原单机角色与位置。")
	))
	c_save.add_child(r_s2)

	# 房间连接
	var c_room := _card(h, "二、创建房间 / 加入好友", UITheme.C_GOLD)
	var r_ip := h._row()
	var ip_edit := LineEdit.new()
	ip_edit.placeholder_text = "房主 IP（例如 192.168.1.23）"
	ip_edit.text = Net.last_ip
	ip_edit.custom_minimum_size = Vector2(280, 36)
	r_ip.add_child(ip_edit)
	var port_edit := LineEdit.new()
	port_edit.text = str(Net.last_port)
	port_edit.custom_minimum_size = Vector2(100, 36)
	r_ip.add_child(port_edit)
	c_room.add_child(r_ip)
	var r_tr := h._row()
	var tr_opt := OptionButton.new()
	tr_opt.custom_minimum_size = Vector2(280, 36)
	tr_opt.add_item("传输：ENet（同 Wi-Fi 推荐）")
	tr_opt.set_item_metadata(0, "enet")
	tr_opt.add_item("传输：WebSocket（虚拟局域网/异地推荐）")
	tr_opt.set_item_metadata(1, "websocket")
	tr_opt.selected = 1 if Net.transport == "websocket" else 0
	tr_opt.item_selected.connect(func(i):
		Net.transport = str(tr_opt.get_item_metadata(i))
		Net._save_net_cfg())
	r_tr.add_child(tr_opt)
	r_tr.add_child(h._btn("复制我的房主地址", func():
		DisplayServer.clipboard_set(Net.host_address_text())
		_say(h, "已复制：" + Net.host_address_text() + "，发给朋友让他填 IP 加入（传输方式要一致）。")))
	c_room.add_child(r_tr)
	var r_btn := h._row()
	r_btn.add_child(h._btn("创建房间（我是房主）", func():
		_ensure_coop_save(h)
		Net.local_name = GameState.player_name
		Net.host(maxi(1024, int(port_edit.text.to_int())))
		_refresh(h)
	))
	r_btn.add_child(h._btn("输入 IP 加入房间", func():
		if ip_edit.text.strip_edges() == "":
			_say(h, "请先填房主的 IP 地址。", false)
			return
		_ensure_coop_save(h)
		Net.local_name = GameState.player_name
		Net.join(ip_edit.text.strip_edges(), maxi(1024, int(port_edit.text.to_int())))
		_refresh(h)
	))
	r_btn.add_child(h._btn("断开网络", func():
		if Net.coop_session_ready:
			Net.leave_coop_and_restore(h.world)
		else:
			Net.close()
		_refresh(h)
	))
	c_room.add_child(r_btn)
	h.modal_body.add_child(h._h("异地联机（免费）：两台手机都装同一款虚拟局域网工具（如蒲公英、ZeroTier、Tailscale），登录同一账号/加入同一网络；房主在工具里看自己的虚拟 IP，点「复制我的房主地址」发给朋友，朋友填该 IP 加入。双方传输方式必须一致，异地推荐 WebSocket。连不上先查：房主是否已开房、虚拟局域网是否都在线、IP 是否填虚拟网卡地址而非 192.168 家用地址。", 11, UITheme.C_TEXT_DIM))

	# 房主地图同步按钮
	if Net.active and Net.is_host:
		h.modal_body.add_child(h._btn("房主：广播我所在的当前地图，召集已连入玩家汇合", func():
			Net._rpc_room_info.rpc(str(GameState.active_zone), Net.local_name)
			EventBus.notify("已向你房间的旅人发送汇合召集，他们会传送/切入到当前固定地图（室内则提示稍后汇合）。", "good")
		))

	# 成员列表与聊天
	h.modal_body.add_child(h._sep())
	h.modal_body.add_child(h._h("房间内旅人（%d 人）" % Net.players.size(), 15, UITheme.C_GOLD))
	for pid in Net.players.keys():
		var pd: Dictionary = Net.players[pid]
		h.modal_body.add_child(h._h("· %s ｜ %s ｜ 位置地图：%s（peer %d）" % [str(pd.get("name", "?")), str(pd.get("title", "")), str(pd.get("map", "")), int(pid)], 12))

	h.modal_body.add_child(h._sep())
	h.modal_body.add_child(h._h("队伍聊天", 15, UITheme.C_GOLD))
	var hist_lines: Array = []
	for rec in Net.chat_history.slice(maxi(0, Net.chat_history.size() - 8)):
		hist_lines.append("%s：%s" % [str(rec.get("from", "")), str(rec.get("text", ""))])
	h.modal_body.add_child(h._h("\n".join(hist_lines) if hist_lines.size() > 0 else "（还没有人说话）", 12, UITheme.C_TEXT))
	var cr := h._row()
	var msg_edit := LineEdit.new()
	msg_edit.placeholder_text = "输入聊天内容…"
	msg_edit.custom_minimum_size = Vector2(420, 36)
	cr.add_child(msg_edit)
	cr.add_child(h._btn("发送", func():
		Net.send_chat(msg_edit.text)
		msg_edit.text = ""
		_refresh(h)
	))
	h.modal_body.add_child(cr)
	h.modal_body.add_child(h._btn("查看战利品 Roll 点分配面板", func(): h.open_panel("loot_roll")))


static func _ensure_coop_save(h: HUD) -> void:
	if not Net.coop_session_ready:
		Net.begin_isolated_coop(h.world, "from_current", 1)


# ================================================================== 常驻微组件：左侧状态/任务/引导防重叠 + 战利品悬浮入口 + 主界面联机快捷按钮

static func ensure_persistent_widgets(h: HUD) -> void:
	if h.has_meta("_loot_float_btn") and is_instance_valid(h.get_meta("_loot_float_btn")):
		return
	# 顶部右侧「联机」快捷按钮（放在时钟面板左侧，不重叠）
	var net_btn := Button.new()
	net_btn.text = "联机"
	net_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	net_btn.position = Vector2(-342, 14)
	net_btn.custom_minimum_size = Vector2(78, 30)
	net_btn.add_theme_font_size_override("font_size", 12)
	net_btn.tooltip_text = "打开联机大厅（独立存档 / 单机角色导入 / 房间组队）"
	net_btn.pressed.connect(func(): h.open_panel("net"))
	h.hud_root.add_child(net_btn)
	h.set_meta("_net_quick_btn", net_btn)

	# 战利品待分配悬浮提醒（放在底部中央马车按钮左侧空白带）
	var loot_btn := Button.new()
	loot_btn.text = "战利品 Roll"
	loot_btn.position = Vector2(0, 0)
	loot_btn.custom_minimum_size = Vector2(140, 32)
	loot_btn.size = Vector2(140, 32)
	loot_btn.add_theme_font_size_override("font_size", 12)
	loot_btn.visible = false
	loot_btn.pressed.connect(func(): h.open_panel("loot_roll"))
	h.hud_root.add_child(loot_btn)
	h.set_meta("_loot_float_btn", loot_btn)


static func tick_widgets(h: HUD, _delta: float) -> void:
	ensure_persistent_widgets(h)
	# 1) 左上角色卡 -> 任务追踪 -> 新手引导严格纵向排开，杜绝任何叠在一起的情况
	var top_card: PanelContainer = h.get("_top_left_panel_ref") if h.get("_top_left_panel_ref") != null else null
	# 如果 HUD 未存引用，从 hud_root 第一个 PanelContainer 找到角色卡
	if top_card == null:
		for ch in h.hud_root.get_children():
			if ch is PanelContainer and (ch as PanelContainer).position.x < 20 and (ch as PanelContainer).position.y < 20 and (ch as PanelContainer).visible:
				top_card = ch as PanelContainer
				break
	var quest_l: Label = null
	for ch in h.hud_root.get_children():
		if ch is PanelContainer and ch.get_child_count() == 1 and ch.get_child(0) is RichTextLabel and (ch as PanelContainer).position.x < 20:
			# 任务追踪 PanelContainer（内含 RichTextLabel）
			quest_l = null
			var qpc: PanelContainer = ch
			var ql: RichTextLabel = qpc.get_child(0)
			var y_base := 200.0
			if top_card != null and is_instance_valid(top_card):
				y_base = maxf(196.0, top_card.position.y + top_card.size.y + 6.0)
			qpc.position = Vector2(14, y_base)
			ql.custom_minimum_size = Vector2(250, 0)
			# 新手引导卡排在任务追踪下方
			var tut: PanelContainer = h.get("_tutorial_card")
			if tut != null and is_instance_valid(tut):
				tut.position = Vector2(14, qpc.position.y + qpc.size.y + 6.0)
				tut.custom_minimum_size = Vector2(300, 0)
			break

	# 2) 战利品悬浮按钮（放在翻页/骑马区左侧安全空档，不与其它组件重叠）
	var loot_btn: Button = h.get_meta("_loot_float_btn", null)
	if loot_btn != null and is_instance_valid(loot_btn):
		var n_pending := LootRollSystem.queue.size() + (0 if LootRollSystem.active_card.is_empty() else 1)
		# 避免把正在面板中展示的当前卡重复算入提醒闪烁：只要有池子或 active_card 就提示
		loot_btn.visible = n_pending > 0 and not (h.modal != null and h.modal.visible)
		if loot_btn.visible:
			var vs: Vector2 = h.get_viewport().get_visible_rect().size
			loot_btn.position = Vector2(vs.x * 0.5 - 226, vs.y - 200)
			loot_btn.size = Vector2(156, 32)
			loot_btn.text = "战利品待Roll (%d)" % n_pending
