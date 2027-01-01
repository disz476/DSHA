class_name HUDDepartment
extends RefCounted
## 教会部门排班面板：现场巡夜、封印物押送、档案校阅。

static func build(h: HUD) -> void:
	h.modal_body.add_child(h._h("教会部门 · 今日排班", 18, UITheme.C_GOLD))
	if not ChurchSystem.is_member():
		h.modal_body.add_child(h._h("你还没有正式加入教会部门。请先到教堂的圣坛/值夜者处办理入职，再回来接排班。", 14, UITheme.C_TEXT_DIM))
		h.modal_body.add_child(h._btn("返回教会主页", func(): h.open_panel("church")))
		return
	var dept_name := str(ChurchSystem.department_of(GameState.church_id, GameState.church_dept).get("name", GameState.church_dept))
	h.modal_body.add_child(h._h("部门：%s ｜ 职阶：%s ｜ 贡献：%d" % [dept_name, ChurchSystem.rank_name(), GameState.church_contribution], 13, UITheme.C_GOLD))
	h.modal_body.add_child(h._h("排班每日刷新。巡夜和押送会进入真实场景战斗；档案校阅需要对照封印物图鉴的真实等级作答。", 12, UITheme.C_TEXT_DIM))
	for t in DepartmentSystem.today_tasks():
		var td: Dictionary = t
		var p := PanelContainer.new()
		p.custom_minimum_size.x = 800
		p.add_theme_stylebox_override("panel", h._panel_style())
		h.modal_body.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		p.add_child(v)
		v.add_child(h._h(str(td.get("title", "")), 15, UITheme.C_GOLD))
		v.add_child(h._h(str(td.get("desc", "")), 12, UITheme.C_TEXT))
		v.add_child(h._h("报酬：%d 便士 ｜ 部门贡献 +%d" % [int(td.get("money", 0)), int(td.get("rep", 0))], 12, UITheme.C_GOOD))
		var done := bool(td.get("completed", false))
		var b := h._btn("今日已完成" if done else ("开始档案校阅" if str(td.get("kind", "")) == "archive" else "接取排班并进入现场"), func():
			if str(td.get("kind", "")) == "archive":
				_archive(h)
				return
			var r: Dictionary = DepartmentSystem.begin_task(td, h.world)
			EventBus.notify(str(r.get("message", "")), "good" if bool(r.get("ok", false)) else "warn")
			if bool(r.get("ok", false)):
				h.close_panel()
		)
		b.disabled = done
		v.add_child(b)


static func _archive(h: HUD) -> void:
	h.modal_body.add_child(h._sep())
	h.modal_body.add_child(h._h("查尼斯门 · 封印物档案校阅", 16, UITheme.C_GOLD))
	var qs := DepartmentSystem.archive_questions()
	var answered: Array = h.get_meta("_archive_answers", [])
	for i in range(qs.size()):
		var q: Dictionary = qs[i]
		var correct: bool = int(q.get("answer", -1)) in answered
		h.modal_body.add_child(h._h("%d. 《%s》的教会危险等级是？" % [i + 1, str(q.get("name", ""))], 13, UITheme.C_GOOD if correct else UITheme.C_TEXT))
		var row := h._row()
		for c in [0, 1, 2, 3]:
			var choice: int = c
			var b := h._btn("%d 级" % c, func():
				var r: Dictionary = DepartmentSystem.answer_archive(i, choice)
				if bool(r.get("ok", false)):
					var ar: Array = h.get_meta("_archive_answers", [])
					if not (i in ar):
						ar.append(i)
					h.set_meta("_archive_answers", ar)
					Sfx.play("confirm", 0.6)
				else:
					EventBus.notify(str(r.get("message", "")), "warn")
				h.open_panel("department")
			)
			b.disabled = correct
			row.add_child(b)
		h.modal_body.add_child(row)
	var ar2: Array = h.get_meta("_archive_answers", [])
	if ar2.size() >= qs.size() and qs.size() > 0:
		h.modal_body.add_child(h._btn("提交校阅并领取研究津贴", func():
			var r: Dictionary = DepartmentSystem.finish_archive()
			EventBus.notify(str(r.get("message", "")), "good" if bool(r.get("ok", false)) else "warn")
			h.set_meta("_archive_answers", [])
			h.open_panel("department")
		))
