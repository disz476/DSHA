class_name HUDFinanceExt
extends RefCounted
## 银行定期/抵押贷款扩展区 + 股票走势图与股息区（挂进原 _build_bank / _build_stock 面板）

static func build_bank_top(h: HUD) -> void:
	h.modal_body.add_child(h._h("活期合计 %d 便士（%s）｜ 现金 %d 便士" % [h._total_deposits(), EconomicLife.fmt(h._total_deposits()), GameState.money], 13, UITheme.C_GOLD))
	h.modal_body.add_child(h._h("定期存单（高息锁期，到期自动本息转回活期；提前支取只退本金放弃利息）", 15, UITheme.C_GOLD))
	for ft in EconomicLife.FIXED_TIERS:
		var ftd: Dictionary = ft
		var dday: int = int(ftd["days"])
		var r_f := HBoxContainer.new()
		r_f.add_theme_constant_override("separation", 10)
		var lbl: Label = h._h(str(ftd["label"]), 12)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r_f.add_child(lbl)
		var b: Button = h._btn("从活期存 1000 便士", func():
			var rf: Dictionary = EconomicLife.deposit_fixed(1000, dday)
			EventBus.notify(str(rf.get("message", "")), "trade")
			h.call("_refresh_panel")
		)
		r_f.add_child(b)
		h.modal_body.add_child(r_f)
	var fd_list := EconomicLife.fixed_deposits()
	for fdi in fd_list:
		var fdd: Dictionary = fdi
		var fid: String = str(fdd.get("id", ""))
		var days_left: int = maxi(0, int(fdd.get("days", 7)) - (WorldClock.day_index() - int(fdd.get("start_day", 0))))
		var rf2 := HBoxContainer.new()
		var lbl2: Label = h._h("存单 %d 便士 · 剩 %d 天 · 到期利息 %d" % [int(fdd.get("amount", 0)), days_left, EconomicLife.fixed_interest(fdd)], 12, UITheme.C_GOOD)
		lbl2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rf2.add_child(lbl2)
		rf2.add_child(h._btn("兑付/提前支取", func():
			var rw: Dictionary = EconomicLife.withdraw_fixed(fid, false)
			if not bool(rw.get("ok", false)) and bool(rw.get("need_early", false)):
				var rw2: Dictionary = EconomicLife.withdraw_fixed(fid, true)
				EventBus.notify("已提前支取本金（放弃定期利息）。" if bool(rw2.get("ok", false)) else str(rw2.get("message", "")), "trade")
			else:
				EventBus.notify(str(rw.get("message", "已兑付")), "trade")
			h.call("_refresh_panel")
		))
		h.modal_body.add_child(rf2)
	h.modal_body.add_child(h._sep())
	h.modal_body.add_child(h._h("房产/信用抵押贷款（额度上限 %s，日息 0.12%%）" % EconomicLife.fmt(EconomicLife.max_loan_limit()), 14, UITheme.C_GOLD))
	h.modal_body.add_child(h._h("当前待还本息合计：%d 便士（%s）｜ 购置房产可大幅提升银行授信额度。" % [EconomicLife.loan_total_due(), EconomicLife.fmt(EconomicLife.loan_total_due())], 12, Color(0.95, 0.7, 0.4)))
	var lr := HBoxContainer.new()
	lr.add_theme_constant_override("separation", 8)
	lr.add_child(h._btn("借 5000", func(): _loan_do(h, 0)))
	lr.add_child(h._btn("还 5000", func(): _loan_do(h, 1)))
	lr.add_child(h._btn("全部结清欠款", func(): _loan_do(h, 2)))
	h.modal_body.add_child(lr)
	h.modal_body.add_child(h._sep())


static func _loan_do(h: HUD, kind: int) -> void:
	var r: Dictionary = {}
	if kind == 0:
		r = EconomicLife.borrow_loan(5000)
	elif kind == 1:
		r = EconomicLife.repay_loan(5000)
	else:
		r = EconomicLife.repay_loan(EconomicLife.loan_total_due())
	EventBus.notify(str(r.get("message", "已处理")), "trade")
	h.call("_refresh_panel")


static func build_stock_header(h: HUD) -> void:
	EconomicLife.ensure_stock_histories()
	h.modal_body.add_child(h._h("现金 %d 便士（%s）｜ 持仓市值 %d ｜ 累计已领分红 %d 便士" % [
		GameState.money, EconomicLife.fmt(GameState.money), Finance.portfolio_value(), int(GameState.stats_counters.get("dividend_total", 0))], 13, UITheme.C_GOLD))
	var chart_row := HBoxContainer.new()
	chart_row.add_theme_constant_override("separation", 10)
	var sid_chart: String = str(h.get_meta("_chart_sid", "stock_bsc"))
	var cob := OptionButton.new()
	cob.custom_minimum_size = Vector2(280, 34)
	cob.add_theme_font_size_override("font_size", 12)
	for s0 in MetaProgress.stocks():
		cob.add_item(str(s0.get("name", "")) + " 走势")
		cob.set_item_metadata(cob.item_count - 1, str(s0.get("id", "")))
		if str(s0.get("id", "")) == sid_chart:
			cob.select(cob.item_count - 1)
	cob.item_selected.connect(func(idx: int) -> void:
		h.set_meta("_chart_sid", str(cob.get_item_metadata(idx)))
		h.open_panel("stock")
	)
	chart_row.add_child(cob)
	chart_row.add_child(h._btn("结算本周股息分红", func():
		var rd: Dictionary = EconomicLife.pay_dividends(false)
		EventBus.notify(str(rd.get("message", "")), "trade")
		h.open_panel("stock")
	))
	h.modal_body.add_child(chart_row)
	var sc := StockLineChart.new()
	sc.setup(sid_chart)
	h.modal_body.add_child(sc)
	h.modal_body.add_child(h._h("股价每小时波动，48 小时走势上图；持股满一周自动派息（每股派现约股价 1.8%），早报风向可指引当日涨跌。", 11, UITheme.C_TEXT_DIM))
