extends Control
## 手机触屏操作层（横屏）：左侧虚拟摇杆，右下角战斗键，右上角面板图标栏。
## 只在触屏设备或 --touch 启动时创建，桌面键鼠不受影响。

var world = null
var hud = null
var _joy_vec: Vector2 = Vector2.ZERO
var _joy_touch: int = -1
var _joy: Control
var _base_pos: Vector2
var _radius: float = 64.0
var _knob_pos: Vector2
var _ammo_label: Label
var _attack_hold: bool = false
var _attack_tick: float = 0.0
var _target_hint: Label


func setup(world_ref, hud_ref) -> void:
	world = world_ref
	hud = hud_ref


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_joystick()
	_build_actions()
	_build_panel_bar()
	_build_hint()
	resized.connect(_relayout)
	_relayout()


func _relayout() -> void:
	if _joy == null:
		return
	var vs := get_viewport_rect().size
	_base_pos = Vector2(120.0, vs.y - 118.0)
	_radius = clampf(vs.x * 0.055, 52.0, 76.0)
	# 摇杆：左下大片区域都可以按，按下处即为圆心（浮动摇杆）
	_joy.position = Vector2(0, vs.y * 0.42)
	_joy.size = Vector2(vs.x * 0.40, vs.y * 0.58)
	_joy_home = _base_pos - _joy.position
	_joy_center = _joy_home
	_knob_pos = _base_pos
	_joy.queue_redraw()
	# 技能键：底部居中一排
	var n := _skill_btns.size()
	var bw := 74.0
	var gap := 10.0
	var total := n * bw + (n - 1) * gap
	for i in range(n):
		_place(_skill_btns[i], Vector2((vs.x - total) * 0.5 + i * (bw + gap), vs.y - 80.0), Vector2(bw, bw))
	if _btn_page:
		_place(_btn_page, Vector2((vs.x - 136.0) * 0.5, vs.y - 154.0), Vector2(136.0, 26.0))
	# 战斗键
	_place(_btn_attack, vs - Vector2(108, 108), Vector2(92, 92))
	_place(_btn_dodge, vs - Vector2(108, 208), Vector2(72, 72))
	_place(_btn_ult, vs - Vector2(108, 296), Vector2(72, 72))
	_place(_btn_interact, vs - Vector2(206, 96), Vector2(72, 72))
	_place(_btn_ammo, vs - Vector2(206, 186), Vector2(72, 72))
	_place(_btn_lock, vs - Vector2(206, 274), Vector2(64, 64))
	_place(_btn_break, vs - Vector2(108, 384), Vector2(72, 72))
	_place(_ammo_label, vs - Vector2(214, 352), Vector2(0, 0))
	_place(_target_hint, Vector2(vs.x - 360, vs.y - 384), Vector2(260, 24))
	# 面板栏：默认收起，只留「背包」与「展开」两个小按钮；展开后显示 3x5 网格
	if _btn_menu_toggle:
		if menu_expanded:
			_place(_btn_menu_toggle, Vector2(vs.x - 96.0, 108.0), Vector2(88, 28))
			_btn_menu_toggle.text = "收起 ▴"
		else:
			_place(_btn_menu_toggle, Vector2(vs.x - 96.0, 196.0), Vector2(88, 32))
			_btn_menu_toggle.text = "展开 ▾"
	if _menu_bg:
		_place(_menu_bg, Vector2(vs.x - 252.0, 138.0), Vector2(246, 188))
	var i := 0
	for b in _panel_buttons:
		if menu_expanded:
			var col := i % 3
			var row := int(i / 3)
			_place(b, Vector2(vs.x - 248.0 + col * 80.0, 141.0 + row * 37.0), Vector2(76, 34))
		else:
			_place(b, Vector2(vs.x - 96.0, 158.0), Vector2(88, 34))
		i += 1


func _place(c: Control, pos: Vector2, size: Vector2) -> void:
	if c == null:
		return
	c.position = pos
	c.size = size


# ------------------------------------------------------------------ 摇杆

func _build_joystick() -> void:
	_joy = Control.new()
	_joy.mouse_filter = Control.MOUSE_FILTER_STOP
	_joy.draw.connect(_draw_joystick)
	_joy.gui_input.connect(_on_joy_input)
	add_child(_joy)


func _draw_joystick() -> void:
	var c := _joy_center
	_joy.draw_circle(c, _radius + 10.0, Color(0.03, 0.04, 0.05, 0.52))
	_joy.draw_arc(c, _radius + 10.0, 0, TAU, 48, Color(0.80, 0.68, 0.45, 0.72), 2.5)
	_joy.draw_arc(c, _radius - 6.0, 0, TAU, 40, Color(0.74, 0.63, 0.42, 0.18), 1.0)
	var kp := c + _joy_vec * (_radius * 0.62)
	_joy.draw_circle(kp, _radius * 0.40, Color(0.16, 0.16, 0.18, 0.85))
	_joy.draw_arc(kp, _radius * 0.40, 0, TAU, 32, Color(0.86, 0.76, 0.52, 0.85), 2.0)


func _on_joy_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _joy_touch < 0:
			_joy_touch = event.index
			_joy_center = event.position
			_joy_vec = Vector2.ZERO
			_apply()
			_joy.queue_redraw()
		elif not event.pressed and event.index == _joy_touch:
			_joy_touch = -1
			_joy_vec = Vector2.ZERO
			_joy_center = _joy_home
			_apply()
			_joy.queue_redraw()
	elif event is InputEventScreenDrag and event.index == _joy_touch:
		_update_joy(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_joy_center = event.position
			_joy_vec = Vector2.ZERO
			_apply()
			_joy.queue_redraw()
		else:
			_joy_vec = Vector2.ZERO
			_joy_center = _joy_home
			_apply()
			_joy.queue_redraw()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_update_joy(event.position)


func _update_joy(local_pos: Vector2) -> void:
	var v := (local_pos - _joy_center) / maxf(40.0, _radius * 0.78)
	_joy_vec = v.limit_length(1.0)
	_apply()
	_joy.queue_redraw()


func _apply() -> void:
	if world and is_instance_valid(world.player):
		world.player.touch_vector = _joy_vec


# ------------------------------------------------------------------ 战斗键

var _btn_attack: Button
var _btn_interact: Button
var _btn_ammo: Button
var _btn_dodge: Button
var _btn_ult: Button
var _btn_lock: Button
var _btn_break: Button
var _panel_buttons: Array = []
var _skill_btns: Array = []
var _btn_page: Button
var menu_expanded: bool = false
var _btn_menu_toggle: Button
var _menu_bg: ColorRect
var _joy_center: Vector2 = Vector2(90, 90)
var _joy_home: Vector2 = Vector2(90, 90)


func _make_button(icon: Texture2D, label: String, round_style: bool, font_size: int = 13) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.icon = _small(icon, 40 if round_style else 22)
	b.text = label
	b.expand_icon = false
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", Color(0.93, 0.89, 0.78))
	b.add_theme_constant_override("icon_max_width", 40 if round_style else 22)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.08, 0.10, 0.72)
	sb.border_color = Color(0.72, 0.61, 0.38, 0.8)
	sb.set_border_width_all(2)
	var r := 46 if round_style else 10
	sb.set_corner_radius_all(r)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	b.add_theme_stylebox_override("normal", sb)
	var hover := sb.duplicate()
	hover.bg_color = Color(0.16, 0.14, 0.09, 0.9)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	return b


func _small(tex: Texture2D, px: int) -> Texture2D:
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null:
		return tex
	img = img.duplicate()
	img.resize(px, px, Image.INTERPOLATE_BILINEAR)
	return ImageTexture.create_from_image(img)


func _build_actions() -> void:
	_btn_attack = _make_button(Art.ability_icon({"icon":"ab_eye"}), "攻击", true, 15)
	_btn_attack.button_down.connect(func():
		_attack_hold = true
		_on_attack()
	)
	_btn_attack.button_up.connect(func(): _attack_hold = false)
	add_child(_btn_attack)
	_btn_interact = _make_button(Art.item_icon("acc_watch"), "交互", true, 13)
	_btn_interact.pressed.connect(_on_interact)
	add_child(_btn_interact)
	_btn_ammo = _make_button(Art.item_icon("ammo_hunter"), "换弹", true, 13)
	_btn_ammo.pressed.connect(_on_ammo)
	add_child(_btn_ammo)
	_btn_dodge = _make_button(Art.ability_icon({"icon":"ab_shadow"}), "闪避", true, 13)
	_btn_dodge.pressed.connect(_on_dodge)
	add_child(_btn_dodge)
	_btn_ult = _make_button(Art.ability_icon({"icon":"ab_star"}), "爆发", true, 13)
	_btn_ult.pressed.connect(_on_ult)
	add_child(_btn_ult)
	_btn_lock = _make_button(Art.ability_icon({"icon":"ab_eye"}), "锁定", true, 12)
	_btn_lock.pressed.connect(_on_lock)
	add_child(_btn_lock)
	_btn_break = _make_button(Art.ability_icon({"icon":"ab_star"}), "破梦", true, 12)
	_btn_break.pressed.connect(_on_break)
	add_child(_btn_break)
	_btn_page = Button.new()
	_btn_page.text = "技能组 1/1 ▶"
	_btn_page.add_theme_font_size_override("font_size", 12)
	_btn_page.focus_mode = Control.FOCUS_NONE
	_btn_page.pressed.connect(func():
		if world and is_instance_valid(world.player):
			world.player.hotbar_page = (int(world.player.hotbar_page) + 1) % world.player.ability_page_count()
			Sfx.play("ui", 0.4))
	add_child(_btn_page)
	for i in range(1, 6):
		var sb := _make_button(Art.ability_icon({"icon": "ab_star"}), "技能%d" % i, true, 11)
		sb.pressed.connect(func(idx = i): _on_skill(idx))
		sb.add_theme_color_override("font_color", Color(1.0, 0.98, 0.92))
		sb.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03, 0.95))
		sb.add_theme_constant_override("outline_size", 5)
		add_child(sb)
		_skill_btns.append(sb)
	_btn_ammo.mouse_entered.connect(_refresh_ammo)
	_refresh_ammo()


func _refresh_ammo() -> void:
	if _btn_ammo and GameState:
		_btn_ammo.text = str(GameState.ammo_label())
		_btn_ammo.tooltip_text = "当前弹药：" + str(GameState.ammo_label()) + "（点击切换）"


func _process(delta: float) -> void:
	if world == null or not is_instance_valid(world.player):
		return
	_attack_tick -= delta
	if _attack_hold and _attack_tick <= 0.0:
		_attack_tick = 0.16
		_on_attack()
	if _target_hint != null:
		var p = world.player
		var target = p.locked_target
		if target != null and is_instance_valid(target) and not target.is_dead:
			_target_hint.text = "%s  %d/%d" % [str(target.display_name), int(target.hp), int(target.hp_max)]
		elif world.enemies.size() > 0:
			_target_hint.text = "近敌自动瞄准 · 点击锁定换目标"
		else:
			_target_hint.text = "攻击：近身扇形 / 远程射程"
	var modal_open: bool = hud != null and hud.modal != null and hud.modal.visible
	for c in [_joy, _btn_attack, _btn_interact, _btn_ammo, _btn_dodge, _btn_ult, _btn_lock]:
		if c:
			c.visible = not modal_open
	var in_domain: bool = world != null and world.has_method("domain_active") and world.domain_active()
	if _btn_break:
		_btn_break.visible = not modal_open and in_domain and not bool(world.domain.get("cleared", false))
		if in_domain:
			_btn_break.disabled = float(world._domain_break_cd) > 0.0 or GameState.sanity < 25.0
			_btn_break.text = "破梦" if float(world._domain_break_cd) <= 0.0 else "%.0f" % float(world._domain_break_cd)
	if not modal_open and world and is_instance_valid(world.player):
		var p = world.player
		if p.dodge_cd > 0.05:
			_btn_dodge.text = "%.1f" % p.dodge_cd
		else:
			_btn_dodge.text = "闪避"
		_btn_ult.disabled = float(p.insight) < 100.0
		_btn_ult.text = "爆发" if p.insight >= 100.0 else "%d" % int(p.insight)
	for bi in range(_panel_buttons.size()):
		var b = _panel_buttons[bi]
		b.visible = not modal_open and (menu_expanded or bi == 0)
	if _btn_menu_toggle:
		_btn_menu_toggle.visible = not modal_open
	if _menu_bg:
		_menu_bg.visible = not modal_open and menu_expanded
	if not modal_open and world and is_instance_valid(world.player) and _btn_interact:
		if world.has_method("nearby_building_door") and not world.nearby_building_door().is_empty():
			_btn_interact.text = "进门"
		else:
			_btn_interact.text = "交互"
	if modal_open:
		for sb2 in _skill_btns:
			sb2.visible = false
		if _btn_page:
			_btn_page.visible = false
	if not modal_open and world and is_instance_valid(world.player):
		var pl = world.player
		if _btn_page:
			_btn_page.visible = not modal_open
			_btn_page.text = "技能组 %d/%d ▶" % [int(pl.hotbar_page) + 1, pl.ability_page_count()]
		for i in range(_skill_btns.size()):
			var b2: Button = _skill_btns[i]
			var indices: Array = pl.page_ability_indices()
			if i >= indices.size():
				b2.visible = false
				continue
			var idx: int = indices[i]
			b2.visible = not modal_open
			var a: Dictionary = pl.abilities[idx]
			var cd: float = pl.cooldown_left(a)
			var tex := Art.ability_icon_variant(a)
			if tex != null:
				b2.icon = _small(tex, 40)
			var nm := str(a.get("name", ""))
			if cd > 0.05:
				b2.text = "%.1f" % cd
				b2.disabled = true
			else:
				b2.text = nm.substr(0, 4)
				b2.disabled = float(a.get("cost", 0.0)) > pl.spirit
	if _ammo_label and Engine.get_process_frames() % 30 == 0:
		_refresh_ammo()


## 触屏没有鼠标：自动瞄准最近的敌人，没有敌人就朝面向打
func _auto_target(reach: float = 420.0) -> Vector2:
	var p = world.player
	var target: Vector2 = p.position + p.facing * 140.0
	var best := reach
	for e in world.enemies:
		if is_instance_valid(e) and not e.is_dead:
			var d: float = e.position.distance_to(p.position)
			if d < best:
				best = d
				target = e.position
	p.facing = (target - p.position).normalized() if target.distance_to(p.position) > 4.0 else p.facing
	return target


func _on_attack() -> void:
	if world == null or not is_instance_valid(world.player):
		return
	world.player.cast_at_slot(0, _auto_target(260.0))


func _on_skill(index: int) -> void:
	if world == null or not is_instance_valid(world.player):
		return
	var p = world.player
	var indices: Array = p.page_ability_indices()
	var pos := index - 1
	if pos < 0 or pos >= indices.size():
		return
	p.cast_at_slot(int(indices[pos]), _auto_target())


func _on_dodge() -> void:
	if world and is_instance_valid(world.player):
		world.player.try_dodge(world.player.touch_vector)


func _on_ult() -> void:
	if world and is_instance_valid(world.player):
		world.player.cast_ultimate()


func _on_lock() -> void:
	if world and is_instance_valid(world.player):
		world.player.toggle_lock()


func _on_break() -> void:
	if world and world.has_method("break_dream"):
		world.break_dream()


func _on_interact() -> void:
	if world:
		world.interact(world.player)


func _on_ammo() -> void:
	GameState.cycle_ammo()
	_refresh_ammo()
	if world:
		world.notify("已切换弹药：" + GameState.ammo_label(), "info")


# ------------------------------------------------------------------ 面板图标栏

func _build_panel_bar() -> void:
	var items := [
		["背包", "inventory", Art.item_icon("acc_satchel")],
		["角色", "character", Art.actor_texture("player")],
		["途径", "pathway", Art.item_icon("mat_book")],
		["封印物", "artifacts", Art.item_icon("artifact_book")],
		["教会", "church", Art.building_texture("church")],
		["任务", "quest", Art.ability_icon({"icon":"ab_quill"})],
		["主线", "canon_story", Art.ability_icon({"icon":"ab_star"})],
		["地图", "map", Art.item_icon("mat_cloth")],
		["同伴", "party", Art.ability_icon({"icon":"ab_puppet"})],
		["银行", "bank", Art.item_icon("artifact_box")],
		["股票", "stock", Art.ability_icon({"icon":"ab_wheel"})],
		["拍卖", "auction", Art.ability_icon({"icon":"ab_dice"})],
		["旅行", "travel", Art.building_texture("carriage")],
		["组织", "secret_orgs", Art.ability_icon({"icon":"ab_puppet"})],
		["设置", "settings", Art.item_icon("acc_watch")],
	]
	for it in items:
		var b := _make_button(it[2], str(it[0]), false, 12)
		b.pressed.connect(func(pid = str(it[1])):
			set_menu_expanded(false)
			hud.toggle_panel(pid))
		add_child(b)
		_panel_buttons.append(b)
	_menu_bg = ColorRect.new()
	_menu_bg.color = Color(0.06, 0.06, 0.09, 0.84)
	_menu_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu_bg.visible = false
	add_child(_menu_bg)
	# 背景放在按钮下方层级：移到最前
	move_child(_menu_bg, 0)
	_btn_menu_toggle = _make_button(Art.item_icon("mat_cloth"), "展开 ▾", false, 12)
	_btn_menu_toggle.pressed.connect(func(): set_menu_expanded(not menu_expanded))
	add_child(_btn_menu_toggle)


func set_menu_expanded(v: bool) -> void:
	menu_expanded = v
	if _btn_menu_toggle != null:
		_relayout()
	for i in range(_panel_buttons.size()):
		_panel_buttons[i].visible = v or i == 0
	Sfx.play("ui", 0.35)


func _build_hint() -> void:
	var hint := Label.new()
	hint.text = "摇杆移动 · 点按攻击"
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.78, 0.74, 0.62, 0.5))
	hint.position = Vector2(36, 0)
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.position = Vector2(36, get_viewport_rect().size.y - 26)
	add_child(hint)


