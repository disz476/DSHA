class_name HUDCanonAdvance
extends RefCounted
## 晋升/配方/全卷主线/DIY 扩展面板：真实调用 Progression、CanonStorySystem 与外观状态。

const W := 800.0


static func _label(h: HUD, txt: String, sz: int = 13, col: Color = UITheme.C_TEXT) -> Label:
	return h._h(txt, sz, col)


static func _card(h: HUD, title: String = "") -> VBoxContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size.x = W
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", h._panel_style())
	h.modal_body.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	if title != "":
		v.add_child(_label(h, title, 15, UITheme.C_GOLD))
	return v


static func build_craft(h: HUD) -> void:
	h.modal_body.add_child(_label(h, "魔药工坊 · 原著 22 途径配方与材料", 18, UITheme.C_GOLD))
	h.modal_body.add_child(_label(h, "配方学习、材料鉴定、依次处理和魔药服用均实际扣除/获得物品。想查看其他途径的配方可在下方切换；高序列配方不会因为看过就能跳过消化、仪式和唯一性。", 12, UITheme.C_TEXT_DIM))
	var top := h._row()
	top.add_child(_label(h, "查看途径：", 13))
	var pw := OptionButton.new()
	pw.custom_minimum_size = Vector2(250, 36)
	for pid in GameData.pathway_ids():
		pw.add_item(str(GameData.pathway(str(pid)).get("name", pid)))
		pw.set_item_metadata(pw.item_count - 1, str(pid))
		if str(pid) == str(h.get_meta("_craft_path", GameState.pathway_id if GameState.pathway_id != "" else "pathway_fool")):
			pw.select(pw.item_count - 1)
	pw.item_selected.connect(func(i: int) -> void:
		h.set_meta("_craft_path", str(pw.get_item_metadata(i)))
		h.set_meta("_craft_page", 0)
		h.open_panel("craft_workshop")
	)
	top.add_child(pw)
	top.add_child(h._btn("只看当前途径", func():
		h.set_meta("_craft_path", GameState.pathway_id if GameState.pathway_id != "" else "pathway_fool")
		h.set_meta("_craft_page", 0)
		h.open_panel("craft_workshop")
	))
	h.modal_body.add_child(top)

	var pid: String = str(h.get_meta("_craft_path", "pathway_fool"))
	var page: int = int(h.get_meta("_craft_page", 0))
	var recipes: Array = []
	for s in range(9, -1, -1):
		var r: Dictionary = Progression.potion_recipe(pid, s)
		if not r.is_empty():
			recipes.append(r)
	var per := 3
	var pages := maxi(1, int(ceil(float(recipes.size()) / float(per))))
	page = clampi(page, 0, pages - 1)
	var nav := h._row()
	nav.add_child(h._btn("◀ 上一组", func():
		h.set_meta("_craft_page", maxi(0, page - 1))
		h.open_panel("craft_workshop")
	))
	nav.add_child(_label(h, "%s · 配方 %d/%d 页（共 %d 份）" % [str(GameData.pathway(pid).get("name", pid)), page + 1, pages, recipes.size()], 13, UITheme.C_GOLD))
	nav.add_child(h._btn("下一组 ▶", func():
		h.set_meta("_craft_page", mini(pages - 1, page + 1))
		h.open_panel("craft_workshop")
	))
	h.modal_body.add_child(nav)

	for i in range(page * per, mini((page + 1) * per, recipes.size())):
		var rec: Dictionary = recipes[i]
		var rid: String = str(rec.get("id", ""))
		var seq: int = int(rec.get("seq", 9))
		var known: bool = rid in GameState.known_recipes
		var status := str(rec.get("canon_status", "official"))
		var status_text := "官方配方" if status == "official" else ("原著残方·待补全" if status == "partial" else "原著未公开完整配方")
		var c := _card(h, "%s · 序列 %d（%s） · %s" % [str(rec.get("name", "魔药配方")), seq, "已掌握" if known else "未习得", status_text])
		var ing := VBoxContainer.new()
		c.add_child(ing)
		for e in rec.get("ingredients", []):
			var iid := str(e.get("id", ""))
			var need := int(e.get("count", 1))
			var it: Dictionary = GameData.item(iid)
			var have := GameState.inventory.count_of(iid)
			var identified := GameState.is_identified(iid)
			var rr := h._row()
			var ic := TextureRect.new()
			ic.texture = Art.item_icon(iid)
			ic.custom_minimum_size = Vector2(28, 28)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			rr.add_child(ic)
			var amount := str(e.get("canon_amount", "×%d" % need))
			var txt := "%s · 原文用量 %s ｜ 持有 %d%s" % [str(it.get("name", iid)), amount, have, "（已鉴定）" if identified else "（未鉴定，不能直接下锅）"]
			rr.add_child(_label(h, txt, 12, UITheme.C_GOOD if have >= need and identified else Color(0.88, 0.62, 0.36)))
			var source_btn := h._btn("来源", func():
				_show_material_source(h, iid)
			)
			source_btn.custom_minimum_size = Vector2(60, 30)
			rr.add_child(source_btn)
			if have > 0 and not identified:
				rr.add_child(h._btn("鉴定", func():
					var ri: Dictionary = Progression.identify(iid)
					EventBus.notify(str(ri.get("message", "")), "good" if bool(ri.get("ok", false)) else "warn")
					h.open_panel("craft_workshop")
				))
			ing.add_child(rr)
		c.add_child(_label(h, "处理顺序：" + str(rec.get("condition", "按配方顺序依次处理。")), 11, UITheme.C_TEXT_DIM))
		var b_row := h._row()
		if not known:
			b_row.add_child(h._btn("通过古籍/组织学习此配方（消耗 80 便士）", func():
				if GameState.money < 80:
					EventBus.notify("现金不足，需要 80 便士购买配方抄本。", "warn")
					return
				GameState.money -= 80
				GameState.learn_recipe(rid)
				h.open_panel("craft_workshop")
			))
		elif status == "official":
			b_row.add_child(h._btn("开始调配（进入开锅操作）", func():
				h.set_meta("_brew_recipe", rec)
				h.open_panel("brew_live")
			))
		else:
			b_row.add_child(h._btn("寻找亵渎之牌/配方情报", func():
				EventBus.notify("已标记配方线索：参加塔罗会、隐秘组织聚会、探索亵渎之牌相关遗迹，或寻找成品魔药。原著未公开的配方不会用假材料补全。", "quest")
			))
		c.add_child(b_row)

	var last: Dictionary = h.get_meta("_brew_result", {})
	if not last.is_empty():
		h.modal_body.add_child(_label(h, "上次调配结果：" + str(last.get("message", "")), 14, Color(0.55, 0.95, 0.6) if bool(last.get("ok", false)) else Color(0.95, 0.55, 0.42)))


static func _show_material_source(h: HUD, iid: String) -> void:
	var it: Dictionary = GameData.item(iid)
	var txt := "材料来源：%s\n" % str(it.get("name", iid))
	txt += str(it.get("desc", "这是一种可用于魔药的材料。")) + "\n\n"
	txt += "获取方式：前往对应途径非凡生物出没的荒野/副本击杀后析出非凡特性与材料；也可在杂货铺、黑市、隐秘组织聚会和拍卖行寻找。已拥有物品可直接查看图标与描述。"
	EventBus.notify(txt, "info")
	h.set_meta("_craft_result", {"ok":true,"message":txt})


static func _build_brew_live(h: HUD) -> void:
	var rec: Dictionary = h.get_meta("_brew_recipe", {})
	if rec.is_empty():
		return
	# 用动态炼金锅取代直接一句结果：按顺序处理三类主辅料，最后搅拌成液。
	var body: VBoxContainer = h.modal_body
	body.add_child(_label(h, "铜锅已架起 · 灵性火焰正在燃烧", 17, UITheme.C_GOLD))
	var pot := BrewPotView.new()
	pot.custom_minimum_size = Vector2(800, 160)
	body.add_child(pot)
	h.set_meta("_brew_pot", pot)
	var state: Dictionary = {"step":0,"recipe":rec,"done":false}
	h.set_meta("_brew_steps", state)
	var ingredients: Array = rec.get("ingredients", [])
	for i in range(mini(ingredients.size(), 12)):
		var ing: Dictionary = ingredients[i]
		var idx := i
		var iid := str(ing.get("id", ""))
		body.add_child(h._btn("第 %d 步：处理 %s（%d 份）" % [i + 1, str(GameData.item(iid).get("name", iid)), int(ing.get("count", 1))], func():
			if int(state.get("step", 0)) != idx or bool(state.get("done", false)):
				return
			state["step"] = idx + 1
			pot.add_ingredient(Art.item_icon(iid), i)
			Sfx.play("sizzle", 0.55)
			if idx + 1 >= mini(ingredients.size(), 12):
				body.add_child(h._btn("搅拌并完成魔药", func():
					if bool(state.get("done", false)):
						return
					state["done"] = true
					pot.finish()
					var rb: Dictionary = Progression.brew(str(rec.get("id", "")))
					h.set_meta("_brew_result", rb)
					EventBus.notify(str(rb.get("message", "")), "good" if bool(rb.get("ok", false)) else "warn")
					body.add_child(_label(h, str(rb.get("message", "")), 16, UITheme.C_GOOD if bool(rb.get("ok", false)) else Color(0.95, 0.4, 0.35)))
					body.add_child(h._btn("返回配方工坊", func(): h.open_panel("craft_workshop")))
				))
		))


static func build_advance(h: HUD) -> void:
	h.modal_body.add_child(_label(h, "晋升圣所 · 魔药、仪式与神位", 18, UITheme.C_GOLD))
	h.modal_body.add_child(_label(h, "晋升需满足消化、下一序列魔药、理智与疯狂等条件。序列1～5的仪式用于稳定状态、可有替代方法；序列0必须完成成神仪式并掌握唯一性。仪式会进入真实祭坛场景。", 12, UITheme.C_TEXT_DIM))
	if not GameState.is_beyonder():
		h.modal_body.add_child(_label(h, "你仍是凡人：先在配方工坊制作并服下序列 9 魔药。", 15, UITheme.C_GOOD))
		h.modal_body.add_child(h._btn("打开配方工坊", func(): h.open_panel("craft_workshop")))
		return
	var pid := GameState.pathway_id
	var seq := GameState.sequence
	h.modal_body.add_child(_label(h, "%s · 序列 %d %s" % [str(GameData.pathway(pid).get("name", pid)), seq, GameData.sequence_name(pid, seq)], 16, UITheme.C_GOLD))
	var c := _card(h, "晋升条件核对")
	var check: Dictionary = Progression.can_advance()
	for reason in ["消化 %.1f%% / 100%%" % GameState.digestion, "下一序列魔药与配方", "晋升仪式（按原著本序列要求）", "理智、疯狂与唯一性"]:
		var good: bool = bool(check.get("ok", false))
		c.add_child(_label(h, ("✓ " if good else "· ") + reason, 13, UITheme.C_GOOD if good else UITheme.C_TEXT))
	if not bool(check.get("ok", false)):
		for r in check.get("reasons", []):
			c.add_child(_label(h, "· " + str(r), 13, Color(0.9, 0.65, 0.42)))
	# 晋升页展示“即将晋升到的下一序列”的仪式，序列 9 -> 8 时读取序列 8。
	var s: Dictionary = {}
	if seq > 0:
		var raw_seq: Variant = GameData.sequence(pid, seq - 1)
		if raw_seq is Dictionary:
			s = raw_seq
	var rit: Dictionary = {}
	var raw_rit: Variant = s.get("ritual", {})
	if raw_rit is Dictionary:
		rit = raw_rit
	if not rit.is_empty():
		var rc := _card(h, "本序列原著仪式：" + str(rit.get("name", "")))
		for step in rit.get("steps", []):
			rc.add_child(_label(h, "· " + str(step), 13))
		rc.add_child(_label(h, "条件：" + str(rit.get("condition", "")), 12, UITheme.C_TEXT_DIM))
		rc.add_child(_label(h, "失败代价：" + str(rit.get("failure", "")), 12, UITheme.C_DANGER))
		rc.add_child(h._btn("进入祭坛举行晋升仪式", func():
			h.close_panel()
			h.world.enter_action("ritual")
		))
	var row := h._row()
	row.add_child(h._btn("查看下一序列配方", func():
		h.set_meta("_craft_path", GameState.pathway_id)
		h.set_meta("_craft_page", int((9 - maxi(0, seq - 1)) / 3))
		h.open_panel("craft_workshop")
	))
	row.add_child(h._btn("尝试晋升（进入特性战场）", func():
		if not bool(Progression.can_advance().get("ok", false)):
			EventBus.notify("还不能晋升，请先完成页面列出的条件。", "warn")
			return
		h.close_panel()
		h.world.enter_action("ascend")
	))
	h.modal_body.add_child(row)


static func build_story(h: HUD) -> void:
	h.modal_body.add_child(_label(h, "全卷主线 · 诡秘之主八卷剧情", 18, UITheme.C_GOLD))
	h.modal_body.add_child(_label(h, "你将作为被卷入原著历史的同行者，走过安提哥努斯笔记、贝克兰德大雾霾、海上晋升、黑皇帝陵寝、神弃之地、阿蒙与源堡。每章有调查物件、战斗、护送或仪式，不是只读剧情文字。", 12, UITheme.C_TEXT_DIM))
	var active: Dictionary = CanonStorySystem.active
	if active.is_empty():
		active = GameState.flags.get("canon_chapter_active", {})
	if not active.is_empty():
		var c := _card(h, "正在执行：第 %d 卷《%s》· %s" % [int(active.get("volume", 1)), str(active.get("vol_name", "")), str(active.get("title", ""))])
		c.add_child(_label(h, str(active.get("intro", "")), 13))
		c.add_child(_label(h, CanonStorySystem.chapter_status_text(), 14, UITheme.C_GOOD))
		var notes: Array = active.get("clue_notes", [])
		for i in notes:
			c.add_child(_label(h, "◆ " + str((active.get("clue_texts", []) as Array)[int(i)]), 12))
		var rr := h._row()
		rr.add_child(h._btn("重新指引当前剧情目标", func():
			CanonStorySystem.resume(h.world)
			h.close_panel()
		))
		rr.add_child(h._btn("乘车/前往本章目的地", func():
			var tr: Dictionary = CanonStorySystem.go_to_chapter(h.world)
			EventBus.notify(str(tr.get("message", "")), "quest" if bool(tr.get("ok", false)) else "warn")
			h.close_panel()
		))
		rr.add_child(h._btn("放弃本章", func():
			CanonStorySystem.abandon(h.world)
			h.open_panel("canon_story")
		))
		h.modal_body.add_child(rr)
	else:
		h.modal_body.add_child(_label(h, "当前没有进行中的章节。已推进：%d / %d 章；达到对应序列即可解锁后续卷，不会提前获得高序列能力。" % [CanonStorySystem.completed_count(), CanonStorySystem.CHAPTERS.size()], 13, UITheme.C_GOOD))
	h.modal_body.add_child(h._sep())
	var page: int = int(h.get_meta("_story_page", 0))
	var chunks: Array = []
	for v in range(1, 9):
		var vol_ch: Array = []
		for c in CanonStorySystem.CHAPTERS:
			if int(c.get("volume", 1)) == v:
				vol_ch.append(c)
		chunks.append({"volume":v,"name":CanonStorySystem.all_volumes()[v - 1],"items":vol_ch})
	page = clampi(page, 0, chunks.size() - 1)
	var nav := h._row()
	nav.add_child(h._btn("◀ 上一卷", func(): h.set_meta("_story_page", maxi(0, page - 1)); h.open_panel("canon_story")))
	nav.add_child(_label(h, "第 %d 卷《%s》" % [int(chunks[page]["volume"]), str(chunks[page]["name"])], 16, UITheme.C_GOLD))
	nav.add_child(h._btn("下一卷 ▶", func(): h.set_meta("_story_page", mini(chunks.size() - 1, page + 1)); h.open_panel("canon_story")))
	h.modal_body.add_child(nav)
	for cd in chunks[page]["items"]:
		var cdata: Dictionary = cd
		var locked: bool = int(cdata.get("min_seq", 10)) < GameState.sequence and not MetaProgress.cheat_active()
		var c := _card(h, str(cdata.get("title", "")) + ("（需序列 %d）" % int(cdata.get("min_seq", 9)) if locked else ""))
		c.add_child(_label(h, str(cdata.get("intro", "")), 12))
		var kind_cn: String = {"investigate":"调查取证","battle":"异常清剿","boss":"关键首领","escort":"护送行动","ritual":"晋升仪式","final":"终局仪式"}.get(str(cdata.get("kind", "")), "剧情")
		c.add_child(_label(h, "玩法：" + kind_cn + " ｜ 主线奖励 " + str(cdata.get("reward", 0)) + " 便士", 12, UITheme.C_GOLD))
		var b := h._btn("开启本章" if not locked else "尚未达到序列要求", func():
			var r: Dictionary = CanonStorySystem.start_chapter(str(cdata.get("id", "")), h.world)
			EventBus.notify(str(r.get("message", "")), "quest" if bool(r.get("ok", false)) else "warn")
			if bool(r.get("ok", false)):
				h.close_panel()
		)
		b.disabled = locked or not active.is_empty()
		c.add_child(b)


static func build_identity(h: HUD) -> void:
	h.modal_body.add_child(_label(h, "灰雾衣橱 · 自由定制身份与外观", 18, UITheme.C_GOLD))
	h.modal_body.add_child(_label(h, "姓名、性别、年龄、体型和服装都可改；选择后实时写入当前角色，立绘和称号同步更新。不是只改一行名字。", 12, UITheme.C_TEXT_DIM))
	var a: Dictionary = GameState.appearance.duplicate(true)
	var name_edit := LineEdit.new()
	name_edit.text = GameState.player_name
	name_edit.max_length = 16
	name_edit.custom_minimum_size = Vector2(320, 36)
	h.modal_body.add_child(name_edit)
	var row := h._row()
	row.add_child(_label(h, "性别：", 13))
	var gender := OptionButton.new()
	for g in ["男", "女", "保密/其他"]:
		gender.add_item(g)
	gender.selected = 0 if GameState.gender == "男" else (1 if GameState.gender == "女" else 2)
	row.add_child(gender)
	row.add_child(_label(h, "年龄：", 13))
	var age := SpinBox.new()
	age.min_value = 16
	age.max_value = 120
	age.value = GameState.age
	row.add_child(age)
	h.modal_body.add_child(row)

	var preview := TextureRect.new()
	preview.custom_minimum_size = Vector2(800, 120)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.modal_body.add_child(preview)
	var current_sprite := str(a.get("portrait_texture", "player"))
	preview.texture = Art.actor_texture(current_sprite)
	var opts: Array = []
	for p in MetaProgress.portraits():
		opts.append(p)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.custom_minimum_size.x = 800
	for pd in opts:
		var pdd: Dictionary = pd
		var texture := str(pdd.get("texture", "player"))
		var card := VBoxContainer.new()
		card.custom_minimum_size = Vector2(252, 128)
		var im := TextureRect.new()
		im.texture = Art.actor_texture(texture)
		im.custom_minimum_size = Vector2(80, 76)
		im.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		im.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		card.add_child(im)
		card.add_child(_label(h, str(pdd.get("name", "形象")), 11, UITheme.C_TEXT))
		card.add_child(h._btn("穿上这身", func():
			a["portrait_texture"] = texture
			a["sprite_key"] = texture
			a["portrait_id"] = str(pdd.get("id", "p_m_gent"))
			GameState.appearance = a.duplicate(true)
			GameState.portrait_id = str(pdd.get("id", "p_m_gent"))
			preview.texture = Art.actor_texture(texture)
			if h.world != null and is_instance_valid(h.world.player):
				h.world.player.sprite_key = texture
				h.world.player.refresh_sprite()
			h.world.player.call("_apply_outfit_tint")
			EventBus.notify("形象已切换为「%s」，当前立绘已更新。" % str(pdd.get("name", "形象")), "good")
		))
		grid.add_child(card)
	h.modal_body.add_child(grid)

	var colors := ["深黑", "雾灰", "酒红", "靛蓝", "墨绿", "黄铜"]
	var cr := h._row()
	cr.add_child(_label(h, "服装主色：", 13))
	for i in range(colors.size()):
		var ci := i
		cr.add_child(h._btn(colors[i], func():
			a["coat"] = ci
			GameState.appearance = a.duplicate(true)
			preview.self_modulate = [Color(0.84,0.86,0.94), Color(0.9,0.9,0.96), Color(1.0,0.72,0.75), Color(0.74,0.83,1.0), Color(0.72,0.95,0.8), Color(1.0,0.9,0.65)][ci]
			if h.world != null and is_instance_valid(h.world.player):
				h.world.player.call("_apply_outfit_tint")
			EventBus.notify("服装主色已改为「%s」。" % colors[ci], "good")
		))
	h.modal_body.add_child(cr)
	var hr := h._row()
	hr.add_child(_label(h, "帽饰：", 13))
	for hp in ["无帽", "绅士礼帽", "侦探猎鹿帽", "夜行兜帽", "灰雾光环"]:
		var hat_name: String = hp
		hr.add_child(h._btn(hat_name, func():
			a["hat"] = ["无帽", "绅士礼帽", "侦探猎鹿帽", "夜行兜帽", "灰雾光环"].find(hat_name)
			GameState.appearance = a.duplicate(true)
			if h.world != null and is_instance_valid(h.world.player):
				h.world.player.queue_redraw()
			EventBus.notify("帽饰已切换为「%s」。" % hat_name, "good")
		))
	h.modal_body.add_child(hr)
	var save_btn := h._btn("保存身份与外观", func():
		GameState.player_name = name_edit.text.strip_edges() if name_edit.text.strip_edges() != "" else "无面之人"
		GameState.gender = ["男", "女", "保密/其他"][gender.selected]
		GameState.age = int(age.value)
		GameState.appearance = a.duplicate(true)
		if h.world != null and is_instance_valid(h.world.player):
			h.world.player.sync_from_state()
			h.world.player.refresh_sprite()
		EventBus.notify("身份卡已保存：%s · %s · %d 岁。" % [GameState.player_name, GameState.gender, GameState.age], "good")
		h.open_panel("identity")
	)
	h.modal_body.add_child(save_btn)


class BrewPotView extends Control:
	var ingredients: Array = []
	var finished: bool = false
	var t: float = 0.0

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func add_ingredient(tex: Texture2D, idx: int) -> void:
		ingredients.append({"tex":tex,"idx":idx,"age":0.0})
		queue_redraw()

	func finish() -> void:
		finished = true
		queue_redraw()

	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y * 0.55)
		draw_circle(c + Vector2(0, 22), 68, Color(0.07, 0.06, 0.05))
		draw_arc(c + Vector2(0, 16), 64, 0, TAU, 48, Color(0.65, 0.48, 0.25), 5.0)
		var liquid := Color(0.35, 0.15, 0.42) if not finished else Color(0.85, 0.64, 0.2)
		draw_circle(c + Vector2(0, 15), 49 + sin(t * 3) * 3, liquid)
		for i in range(ingredients.size()):
			var d: Dictionary = ingredients[i]
			var pos := c + Vector2(-42 + i * 25, -26 - sin(t * 2 + i) * 8)
			if d["tex"] != null:
				draw_texture_rect(d["tex"], Rect2(pos - Vector2(14, 14), Vector2(28, 28)), false)
		for i in range(5):
			var x := c.x - 32 + i * 16 + sin(t * 2 + i) * 5
			var y := c.y - 30 - fmod(t * 28 + i * 20, 70)
			draw_circle(Vector2(x, y), 3, Color(0.9, 0.8, 0.6, 0.7))
		if finished:
			draw_arc(c + Vector2(0, -20), 42 + sin(t * 4) * 5, 0, TAU, 40, Color(1.0, 0.82, 0.35), 3.0)
