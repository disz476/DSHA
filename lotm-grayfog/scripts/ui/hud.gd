class_name HUD
extends CanvasLayer
## 全部界面：常驻 HUD（状态、技能条、日志、任务追踪、时钟）+ 模态面板（角色/途径/背包/制作/晋升/地图/任务/图鉴/商店/对话/存档/设置/世界）。

const Divination := preload("res://scripts/systems/divination_system.gd")
const WonderSystem := preload("res://scripts/systems/wonder_system.gd")
const DivinationStage := preload("res://scripts/ui/divination_stage.gd")

var world = null
var root: Control
var hud_root: Control
var modal: Control
var modal_box: PanelContainer
var modal_title: Label
var modal_body: VBoxContainer
var modal_scroll: ScrollContainer
var current_panel: String = ""
var _boon_choices: Array = []
var _boon_depth: int = 1

var _name_label: Label
var _seq_label: Label
var _hp_bar
var _spirit_bar
var _sanity_bar
var _hunger_bar
var _digest_bar
var _money_label: Label
var _ammo_hud: Label
var _clock_label: Label
var _quest_label: RichTextLabel
var _ability_bar: HBoxContainer
var _ability_buttons: Array = []
var _insight_bar
var _ultimate_btn: Button
var _combo_label: Label
var _boss_panel: PanelContainer
var _boss_name: Label
var _boss_bar
var _boss_target = null
var _domain_panel: PanelContainer
var _domain_label: Label
var _touch_mode: bool = false
var _log_box: VBoxContainer
var _log_lines: Array = []
var _banner: Label
var _banner_time: float = 0.0
var _update_timer: float = 0.0
var _theme: Theme
var _dialogue_npc = null
var _shop_target = null
var _action_panel: PanelContainer
var _action_title: Label
var _action_info: Label
var _action_hint: Label
var _action_bar
var _growth: Control
var _growth_title: Label
var _growth_sub: Label
var _growth_body: VBoxContainer
var _growth_snapshot: Dictionary = {}
var _growth_seq: int = 10
var _gather_npc = null
var _gather_gid: String = ""
var _informant_npc = null
var _gather_msg: String = ""
var _result_panel: PanelContainer
var _result_title: Label
var _result_sub: Label
var _result_body: Label
var _result_timer: float = 0.0


class StatBar extends Control:
	var ratio: float = 1.0
	var fill_color: Color = Color(0.4, 0.7, 0.45)
	var text: String = ""
	var small: bool = false

	func _init(p_color: Color, p_small: bool = false) -> void:
		fill_color = p_color
		small = p_small
		custom_minimum_size = Vector2(200, 13 if p_small else 17)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_values(p_ratio: float, p_text: String) -> void:
		ratio = clampf(p_ratio, 0.0, 1.0)
		text = p_text
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.06, 0.06, 0.07, 0.9))
		if ratio > 0.0:
			draw_rect(Rect2(0, 0, size.x * ratio, size.y), fill_color)
		draw_rect(r, Color(0.35, 0.3, 0.2, 0.8), false, 1.0)
		var fs := 10 if small else 11
		draw_string(UITheme.font(), Vector2(6, size.y - 4), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(0.92, 0.9, 0.84))


func setup(world_ref) -> void:
	world = world_ref


func _ready() -> void:
	layer = 10
	_theme = UITheme.build()
	root = Control.new()
	root.name = "HUDRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = _theme
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud_root)
	_build_top_left()
	_build_clock()
	_build_quest_tracker()
	_build_log()
	_build_ability_bar()
	_build_combat_hud()
	_build_action_hud()
	_build_action_result()
	_build_banner()
	_build_modal()
	_build_growth()
	_build_tutorial()
	_build_low_hp()
	_build_journey_bar()
	EventBus.notification.connect(_on_notification)
	EventBus.inventory_changed.connect(_refresh_light)
	EventBus.world_event.connect(_on_world_event)
	EventBus.sequence_changed.connect(_on_growth)
	EventBus.action_started.connect(func(_d): _growth.visible = false)
	EventBus.action_finished.connect(_on_action_finished)


func _process(delta: float) -> void:
	Divination.tick(delta)
	_wonder_tick -= delta
	if _wonder_tick <= 0.0:
		_wonder_tick = 5.0
		WonderSystem.tick()
	_update_timer -= delta
	if _update_timer <= 0.0:
		_update_timer = 0.18
		_refresh_hud()
	if _result_timer > 0.0:
		_result_timer -= delta
		if _result_timer <= 0.0 and _result_panel:
			_result_panel.visible = false
	if _banner_time > 0.0:
		_banner_time -= delta
		_banner.modulate.a = clampf(_banner_time / 1.2, 0.0, 1.0)
		if _banner_time <= 0.0:
			_banner.visible = false
	_tick_tutorial(delta)
	if world and is_instance_valid(world.player):
		_update_low_hp(world.player)
	_update_action_hud()
	_daily_widgets_tick(delta)
	_tick_journey_bar()
	HUDExtraPanels.tick_widgets(self, delta)


# ------------------------------------------------------------------ 构建

func _build_top_left() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(14, 12)
	panel.custom_minimum_size = Vector2(286, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(panel)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 7)
	panel.add_child(h)
	# 纸娃娃头像（用主角立绘裁切）
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(50, 66)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(frame)
	var portrait := TextureRect.new()
	portrait.texture = Art.actor_texture("player")
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = Vector2(44, 60)
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(portrait)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	_name_label = Label.new()
	_name_label.add_theme_font_size_override("font_size", 16)
	_name_label.add_theme_color_override("font_color", UITheme.C_GOLD)
	v.add_child(_name_label)
	_seq_label = Label.new()
	_seq_label.add_theme_font_size_override("font_size", 11)
	_seq_label.add_theme_color_override("font_color", UITheme.C_TEXT_DIM)
	v.add_child(_seq_label)
	_hp_bar = StatBar.new(Color(0.62, 0.22, 0.24), true)
	v.add_child(_hp_bar)
	_spirit_bar = StatBar.new(UITheme.C_SPIRIT, true)
	v.add_child(_spirit_bar)
	_sanity_bar = StatBar.new(Color(0.55, 0.5, 0.72), true)
	v.add_child(_sanity_bar)
	_digest_bar = StatBar.new(Color(0.62, 0.55, 0.3), true)
	v.add_child(_digest_bar)
	_hunger_bar = StatBar.new(Color(0.8, 0.55, 0.25), true)
	v.add_child(_hunger_bar)
	_money_label = Label.new()
	_money_label.add_theme_font_size_override("font_size", 11)
	v.add_child(_money_label)
	_ammo_hud = Label.new()
	_ammo_hud.add_theme_font_size_override("font_size", 11)
	_ammo_hud.add_theme_color_override("font_color", Color(0.78, 0.74, 0.55))
	v.add_child(_ammo_hud)


func _build_clock() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.position = Vector2(-232, 12)
	panel.custom_minimum_size = Vector2(218, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(panel)
	var v := VBoxContainer.new()
	panel.add_child(v)
	_clock_label = Label.new()
	_clock_label.add_theme_font_size_override("font_size", 12)
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(_clock_label)
	var zr := _row()
	zr.alignment = BoxContainer.ALIGNMENT_END
	var z_out := _btn("视野－", func(): world.set_zoom(world.zoom_level - 0.2))
	var z_mid := _btn("视野档", func(): world.cycle_zoom())
	var z_in := _btn("视野＋", func(): world.set_zoom(world.zoom_level + 0.2))
	for zb in [z_out, z_mid, z_in]:
		zb.custom_minimum_size = Vector2(58, 26)
		zr.add_child(zb)
	v.add_child(zr)


func _build_quest_tracker() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.position = Vector2(14, 218)
	panel.custom_minimum_size = Vector2(286, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(panel)
	_quest_label = RichTextLabel.new()
	_quest_label.bbcode_enabled = true
	_quest_label.fit_content = true
	_quest_label.custom_minimum_size = Vector2(250, 10)
	_quest_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_label.add_theme_font_size_override("normal_font_size", 12)
	panel.add_child(_quest_label)


func _build_log() -> void:
	_log_box = VBoxContainer.new()
	_log_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_log_box.position = Vector2(16, -232)
	_log_box.custom_minimum_size = Vector2(430, 160)
	_log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log_box.add_theme_constant_override("separation", 1)
	hud_root.add_child(_log_box)


func _build_ability_bar() -> void:
	_ability_bar = HBoxContainer.new()
	_ability_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_ability_bar.position = Vector2(-320, -56)
	_ability_bar.custom_minimum_size = Vector2(640, 48)
	_ability_bar.add_theme_constant_override("separation", 6)
	_ability_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	hud_root.add_child(_ability_bar)


func _build_combat_hud() -> void:
	# 洞察值：命中积累，满 100 可释放灵性爆发
	_insight_bar = StatBar.new(Color(0.58, 0.45, 0.86), true)
	_insight_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_insight_bar.position = Vector2(-170, -106)
	_insight_bar.custom_minimum_size = Vector2(300, 14)
	hud_root.add_child(_insight_bar)
	_ultimate_btn = Button.new()
	_ultimate_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_ultimate_btn.position = Vector2(150, -122)
	_ultimate_btn.custom_minimum_size = Vector2(112, 46)
	_ultimate_btn.add_theme_font_size_override("font_size", 12)
	_ultimate_btn.icon = Art.ability_icon({"icon": "ab_star"})
	_ultimate_btn.expand_icon = true
	_ultimate_btn.add_theme_constant_override("icon_max_width", 24)
	_ultimate_btn.text = "灵性爆发 [X]"
	_ultimate_btn.pressed.connect(_on_ultimate)
	_ultimate_btn.disabled = true
	hud_root.add_child(_ultimate_btn)
	_combo_label = Label.new()
	_combo_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_combo_label.position = Vector2(250, -182)
	_combo_label.custom_minimum_size = Vector2(180, 44)
	_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combo_label.add_theme_font_size_override("font_size", 25)
	_combo_label.add_theme_color_override("font_color", Color(0.95, 0.78, 0.38))
	_combo_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_combo_label.add_theme_constant_override("shadow_offset_x", 1)
	_combo_label.add_theme_constant_override("shadow_offset_y", 2)
	_combo_label.visible = false
	hud_root.add_child(_combo_label)
	# 首领血条
	_boss_panel = PanelContainer.new()
	_boss_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_panel.position = Vector2(-230, 168)
	_boss_panel.custom_minimum_size = Vector2(460, 54)
	_boss_panel.visible = false
	hud_root.add_child(_boss_panel)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 2)
	_boss_panel.add_child(bv)
	_boss_name = Label.new()
	_boss_name.add_theme_font_size_override("font_size", 14)
	_boss_name.add_theme_color_override("font_color", Color(0.88, 0.74, 0.48))
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(_boss_name)
	_boss_bar = StatBar.new(Color(0.66, 0.18, 0.2), true)
	_boss_bar.custom_minimum_size = Vector2(430, 16)
	bv.add_child(_boss_bar)
	# 梦境 / 异空间规则条
	_domain_panel = PanelContainer.new()
	_domain_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_domain_panel.position = Vector2(-625, 154)
	_domain_panel.custom_minimum_size = Vector2(390, 78)
	_domain_panel.visible = false
	hud_root.add_child(_domain_panel)
	_domain_label = Label.new()
	_domain_label.add_theme_font_size_override("font_size", 10)
	_domain_label.add_theme_constant_override("line_spacing", 2)
	_domain_label.add_theme_color_override("font_color", Color(0.78, 0.62, 0.96))
	_domain_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_domain_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_domain_panel.add_child(_domain_label)


func banner(text: String, color: Color = Color(0.9, 0.78, 0.5)) -> void:
	if _banner == null:
		return
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner.visible = true
	_banner_time = 3.4


func _on_ultimate() -> void:
	if world and is_instance_valid(world.player):
		world.player.cast_ultimate()


func _build_action_hud() -> void:
	_action_panel = PanelContainer.new()
	_action_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_action_panel.position = Vector2(-270, 10)
	_action_panel.custom_minimum_size = Vector2(540, 86)
	_action_panel.visible = false
	hud_root.add_child(_action_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	_action_panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	_action_title = Label.new()
	_action_title.add_theme_font_size_override("font_size", 15)
	_action_title.add_theme_color_override("font_color", UITheme.C_GOLD)
	_action_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_action_title)
	var quit := _btn("撤离", func(): world.abort_action())
	quit.custom_minimum_size = Vector2(58, 26)
	head.add_child(quit)
	_action_info = Label.new()
	_action_info.add_theme_font_size_override("font_size", 11)
	_action_info.add_theme_color_override("font_color", UITheme.C_TEXT_DIM)
	v.add_child(_action_info)
	_action_bar = StatBar.new(Color(0.62, 0.48, 0.86), true)
	_action_bar.custom_minimum_size = Vector2(510, 13)
	v.add_child(_action_bar)
	_action_hint = Label.new()
	_action_hint.add_theme_font_size_override("font_size", 11)
	_action_hint.add_theme_color_override("font_color", Color(0.85, 0.74, 0.52))
	v.add_child(_action_hint)


func _build_action_result() -> void:
	_result_panel = PanelContainer.new()
	_result_panel.set_anchors_preset(Control.PRESET_CENTER)
	_result_panel.position = Vector2(-270, -110)
	_result_panel.custom_minimum_size = Vector2(540, 220)
	_result_panel.visible = false
	root.add_child(_result_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_result_panel.add_child(v)
	_result_title = _h("行动完成", 26, UITheme.C_GOLD)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_result_title)
	_result_sub = _h("", 13, UITheme.C_TEXT)
	_result_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_result_sub)
	v.add_child(_sep())
	_result_body = _h("", 14, UITheme.C_TEXT)
	_result_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_result_body)
	var foot := _h("战利品已入账。灰雾记住了你的选择。", 11, UITheme.C_TEXT_DIM)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(foot)
	var row := _row()
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	row.add_child(_btn("收起", func(): _result_panel.visible = false; _result_timer = 0.0))
	v.add_child(row)


func _on_action_finished(success: bool, st: Dictionary) -> void:
	var kind := str(st.get("kind", ""))
	if success and kind == "ascend":
		return
	if _result_panel == null:
		return
	var wave := int(st.get("wave", 1))
	var kills := int(st.get("kills", 0))
	_result_title.text = "行动完成" if success else "行动失败"
	_result_title.add_theme_color_override("font_color", UITheme.C_GOOD if success else Color(0.85, 0.4, 0.35))
	_result_sub.text = "%s ｜ 第 %d 波 ｜ 击杀 %d" % [str(st.get("title", "非凡行动")), wave, kills]
	if success:
		var money := 45 + wave * 18
		var dust := 2 + wave
		_result_body.text = "便士 +%d ｜ 灵性粉尘 +%d ｜ 经验 +%d\n%s" % [money, dust, 30 + kills * 8,
			"仪式已有回应。" if kind == "ritual" else "你从现场带回了战利品与情报。"]
	else:
		_result_body.text = "理智 -6。你被同伴或路人拖回了安全区。\n失败不是免费的，但你还活着。"
	_result_panel.visible = true
	_result_timer = 6.5
	_result_panel.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_result_panel, "modulate:a", 1.0, 0.25)


func _update_action_hud() -> void:
	if _action_panel == null:
		return
	var active: bool = world != null and world.mode == "action" and not world.action_state.is_empty()
	_action_panel.visible = active
	if not active:
		return
	var st: Dictionary = world.action_state
	var kind := str(st.get("kind", ""))
	var wave := int(st.get("wave", 1))
	var max_wave := int(st.get("max_wave", 3))
	var alive := int(st.get("alive", 0))
	var t := float(st.get("time", 0.0))
	_action_title.text = str(st.get("title", "非凡行动"))
	_action_info.text = "第 %d / %d 波 ｜ 剩余 %d ｜ %02d:%02d ｜ %s" % [wave, max_wave, alive,
		int(t) / 60, int(t) % 60, str(st.get("objective", ""))]
	if kind == "ritual":
		var r := float(st.get("ritual", 0.0))
		_action_bar.set_values(r / 100.0, "仪式稳定度 %.0f%%" % r)
		_action_hint.text = "站进中央祭坛圆环，仪式才会推进；离开圆环会停止。"
	elif kind == "spar":
		var target = st.get("target")
		var ratio := 1.0
		if target != null and is_instance_valid(target):
			ratio = clampf(float(target.hp) / maxf(1.0, float(target.hp_max)), 0.0, 1.0)
		_action_bar.set_values(1.0 - ratio, "压制进度 %.0f%%" % ((1.0 - ratio) * 100.0))
		_action_hint.text = "把对手压到 15% 生命以下，不要下死手。"
	else:
		var done := float(wave - 1) + (1.0 - float(alive) / maxf(1.0, float(alive + 1)))
		_action_bar.set_values(clampf(done / float(max_wave), 0.02, 1.0), "清剿进度")
		_action_hint.text = "清空当前波次后会自动进入下一波。"
	if t < 20.0:
		_action_hint.text += " 时间不多了。"


func _build_banner() -> void:
	_banner = Label.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.position = Vector2(-300, 124)
	_banner.custom_minimum_size = Vector2(600, 0)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_size_override("font_size", 17)
	_banner.add_theme_color_override("font_color", Color(0.9, 0.78, 0.5))
	_banner.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_banner.add_theme_constant_override("shadow_offset_x", 1)
	_banner.add_theme_constant_override("shadow_offset_y", 2)
	_banner.visible = false
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(_banner)


func _build_growth() -> void:
	_growth = Control.new()
	_growth.set_anchors_preset(Control.PRESET_FULL_RECT)
	_growth.visible = false
	root.add_child(_growth)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.02, 0.04, 0.86)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_growth.add_child(dim)
	var box := PanelContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.custom_minimum_size = Vector2(640, 420)
	box.position = Vector2(-320, -210)
	_growth.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	box.add_child(v)
	var kicker := _h("灰雾之上，某条途径发出了回响", 12, Color(0.62, 0.58, 0.78))
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(kicker)
	_growth_title = _h("序列晋升", 30, UITheme.C_GOLD)
	_growth_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_growth_title)
	_growth_sub = _h("", 15, UITheme.C_TEXT)
	_growth_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_growth_sub)
	v.add_child(_sep())
	_growth_body = VBoxContainer.new()
	_growth_body.add_theme_constant_override("separation", 6)
	v.add_child(_growth_body)
	var foot := _h("非凡特性在体内重组。你已不是刚才那个人。", 12, UITheme.C_TEXT_DIM)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(foot)
	var row := _row()
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	row.add_child(_btn("继续前行", func(): _growth.visible = false))
	v.add_child(row)


func _on_growth(pid: String, seq: int) -> void:
	if not is_inside_tree() or seq >= 10 or seq >= _growth_seq:
		_growth_seq = seq
		return
	var old_seq := _growth_seq
	_growth_seq = seq
	var nm := GameData.sequence_name(pid, seq)
	_growth_title.text = "序列 %d · %s" % [seq, nm]
	_growth_sub.text = "%s → %s ｜ %s" % [
		("凡人" if old_seq >= 10 else "序列 %d" % old_seq), "序列 %d" % seq,
		str(GameData.pathway(pid).get("name", pid))]
	for c in _growth_body.get_children():
		c.queue_free()
	var stats := [["生命上限", "hp_max"], ["灵性上限", "spirit_max"], ["攻击", "attack"], ["防御", "defense"]]
	var stat_row := HBoxContainer.new()
	stat_row.add_theme_constant_override("separation", 10)
	_growth_body.add_child(stat_row)
	for pair in stats:
		var key := str(pair[1])
		var now := float(GameState.get(key))
		var old := float(_growth_snapshot.get(key, now))
		var d := now - old
		var txt := "%s  %d" % [str(pair[0]), int(now)]
		if absf(d) >= 0.5:
			txt += "  (+%d)" % int(d)
		var lab := _h(txt, 13, UITheme.C_GOOD if d >= 0.5 else UITheme.C_TEXT)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stat_row.add_child(lab)
	_growth_body.add_child(_sep())
	var abs_list: Array = GameData.abilities_of(pid, seq)
	_growth_body.add_child(_h("获得 / 强化的能力", 13, UITheme.C_GOLD))
	if abs_list.is_empty():
		_growth_body.add_child(_h("你的身体与灵性被重新锻打，旧能力威力上升。", 12, UITheme.C_TEXT_DIM))
	else:
		for a in abs_list.slice(0, 4):
			var line := "· %s ｜ %s" % [str(a.get("name", "")), str(a.get("desc", a.get("brief", "")))]
			_growth_body.add_child(_h(line.substr(0, 96), 12, UITheme.C_TEXT))
	_growth_body.add_child(_h("代价：序列越高，人性越薄，失控风险随之上升。晋升不是免费的。", 12, Color(0.85, 0.5, 0.42)))
	_growth.visible = true
	_growth.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_growth, "modulate:a", 1.0, 0.35)


func _build_modal() -> void:
	modal = Control.new()
	modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal.visible = false
	root.add_child(modal)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.6)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	modal.add_child(dim)
	modal_box = PanelContainer.new()
	modal_box.set_anchors_preset(Control.PRESET_CENTER)
	modal_box.custom_minimum_size = Vector2(880, 600)
	modal_box.position = Vector2(-440, -300)
	modal.add_child(modal_box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	modal_box.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	modal_title = Label.new()
	modal_title.add_theme_font_size_override("font_size", 20)
	modal_title.add_theme_color_override("font_color", UITheme.C_GOLD)
	modal_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(modal_title)
	var close_btn := Button.new()
	close_btn.text = "关闭 ✕"
	close_btn.pressed.connect(close_panel)
	head.add_child(close_btn)
	modal_scroll = ScrollContainer.new()
	modal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(modal_scroll)
	modal_body = VBoxContainer.new()
	modal_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_body.add_theme_constant_override("separation", 7)
	modal_scroll.add_child(modal_body)


# ------------------------------------------------------------------ 刷新

func _refresh_hud() -> void:
	if world == null or not is_instance_valid(world.player):
		return
	var p = world.player
	_name_label.text = "%s  ·  Lv.%d" % [GameState.player_name, GameState.level]
	var tier_cn := {"low": "低阶", "mid": "中阶", "saint": "圣者", "angel": "天使", "god": "神明", "mortal": "凡人"}
	_seq_label.text = "%s ｜ %s" % [
		("序列 %d · %s" % [GameState.sequence, GameState.sequence_title()]) if GameState.is_beyonder() else "凡人",
		str(tier_cn.get(GameState.tier_of(), GameState.tier_of()))]
	_hp_bar.set_values(p.hp / maxf(p.hp_max, 1.0), "生命 %d / %d" % [int(p.hp), int(p.hp_max)])
	_spirit_bar.set_values(p.spirit / maxf(p.spirit_max, 1.0), "灵性 %d / %d" % [int(p.spirit), int(p.spirit_max)])
	_sanity_bar.set_values(GameState.sanity / maxf(GameState.sanity_max, 1.0),
		"理智 %d ｜ 疯狂 %d" % [int(GameState.sanity), int(GameState.madness)])
	_digest_bar.set_values(GameState.digestion / 100.0,
		"消化 %.1f%% ｜ %s" % [GameState.digestion, Progression.digestion_status()])
	_hunger_bar.set_values(GameState.hunger / 100.0, "饱食 %d%% ｜ %s" % [int(GameState.hunger), SurvivalSystem.state_name()])
	_hunger_bar.fill_color = SurvivalSystem.state_color()
	_money_label.text = "便士 %d ｜ 粉尘 %d ｜ 复活 %d/%d ｜ 神恩 %s" % [GameState.money, GameState.dust, GameState.revives_left, GameState.revives_max, DeitySystem.blessing_line()]
	if _ammo_hud:
		_ammo_hud.text = "弹药 %s ｜ 普通×%d 银×%d 净化×%d 猎魔×%d" % [GameState.ammo_label(),
			GameState.ammo_count("ammo_normal"), GameState.ammo_count("ammo_silver"),
			GameState.ammo_count("ammo_holy"), GameState.ammo_count("ammo_hunter")]
	_clock_label.text = "%s\n%s ｜ %s ｜ %s" % [
		WorldClock.full_string(), str(GameData.region(world.region_id).get("name", world.region_id)),
		WorldClock.weather, "第 %d 天" % int(WorldClock.total_minutes / 1440)]
	_refresh_quest_tracker()
	_refresh_ability_bar()
	_refresh_combat_hud()
	_growth_snapshot = {"hp_max": GameState.hp_max, "spirit_max": GameState.spirit_max,
		"attack": GameState.attack, "defense": GameState.defense}
	_growth_seq = GameState.sequence


func _refresh_combat_hud() -> void:
	var p = world.player
	_insight_bar.set_values(float(p.insight) / 100.0, "洞察 %d / 100" % int(p.insight))
	_ultimate_btn.disabled = float(p.insight) < 100.0
	_ultimate_btn.text = "灵性爆发 [X]" if p.insight >= 100.0 else "洞察不足"
	_combo_label.visible = int(p.combo) >= 3
	if p.combo >= 3:
		_combo_label.text = "%d 连击" % int(p.combo)
	# 首领血条：优先锁定目标，其次附近首领
	var boss = null
	if p.locked_target != null and is_instance_valid(p.locked_target) and p.locked_target.is_boss and not p.locked_target.is_dead:
		boss = p.locked_target
	else:
		var bd := 760.0
		for e in world.enemies:
			if not is_instance_valid(e) or e.is_dead or not e.is_boss:
				continue
			var d: float = p.position.distance_to(e.position)
			if d < bd:
				bd = d
				boss = e
	_boss_target = boss
	if boss != null:
		_boss_panel.visible = true
		_boss_name.text = str(boss.display_name)
		_boss_bar.set_values(float(boss.hp) / maxf(1.0, boss.hp_max),
			"首领  %d / %d" % [int(boss.hp), int(boss.hp_max)])
	else:
		_boss_panel.visible = false
	if world.has_method("domain_active") and world.domain_active():
		var d: Dictionary = world.domain
		var left := maxf(0.0, float(d.get("timer", 0.0)))
		_domain_panel.visible = true
		var rule: Dictionary = d.get("rule", {})
		var ruleLine := ""
		if not rule.is_empty():
			ruleLine = "\n「%s」%s" % [str(rule.get("name", "")), str(rule.get("desc", ""))]
		if bool(d.get("cleared", false)):
			_domain_label.text = "%s%s\n梦境已碎 · 前往锚点离开" % [str(d.get("name", "梦境")), ruleLine]
		else:
			_domain_label.text = "%s%s\n%02d:%02d ｜ 灵性流失 ｜ [Y] 破梦" % [
				str(d.get("name", "梦境")), ruleLine, int(left) / 60, int(left) % 60]
	else:
		_domain_panel.visible = false


func _refresh_quest_tracker() -> void:
	var t := QuestSystem.tracked()
	var ca: Dictionary = GameState.flags.get("canon_chapter_active", {})
	if not ca.is_empty():
		_quest_label.text = "[color=#d8b668]第 %d 卷《%s》· %s[/color]\n[color=#9eb7d9]%s[/color]" % [int(ca.get("volume", 1)), str(ca.get("vol_name", "")), str(ca.get("title", "")), CanonStorySystem.chapter_status_text()]
		return
	if t.is_empty():
		_quest_label.text = "[color=#8f8577]暂无追踪的委托。按 J 查看。[/color]"
		return
	var obj: Dictionary = t.get("objective", {})
	var prog := int(t.get("progress", 0))
	var need := int(obj.get("count", 1))
	_quest_label.text = "[color=#c8a96a]%s[/color]\n%s\n[color=#9a9080]%s  %d/%d[/color]" % [
		str(t.get("name", "")), str(t.get("stage_desc", "")), _objective_label(str(obj.get("type", ""))), prog, need]


func _objective_label(t: String) -> String:
	match t:
		"kill": return "击杀"
		"interact": return "调查"
		"talk": return "交谈"
		"action": return "行动"
		"collect_tag": return "收集"
		"digestion": return "消化"
		"zone": return "抵达"
		"money": return "筹款"
		"return": return "返回"
	return t


func _refresh_light() -> void:
	_refresh_ability_bar()


func _refresh_ability_bar() -> void:
	if world == null or not is_instance_valid(world.player):
		return
	var p = world.player
	var slots: Array = [0]
	slots.append_array(p.page_ability_indices())
	while _ability_buttons.size() < slots.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(92, 50)
		b.add_theme_font_size_override("font_size", 10)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 26)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var b_idx := _ability_buttons.size()
		b.pressed.connect(func(): _on_hud_bar_button(b_idx))
		_ability_bar.add_child(b)
		_ability_buttons.append(b)
	for i in range(_ability_buttons.size()):
		var b: Button = _ability_buttons[i]
		if i >= slots.size() or not is_instance_valid(p):
			b.visible = false
			continue
		var list_idx: int = int(slots[i])
		if list_idx >= p.abilities.size():
			b.visible = false
			continue
		b.visible = true
		b.set_meta("ability_index", list_idx)
		var a: Dictionary = p.abilities[list_idx]
		var cd: float = p.cooldown_left(a)
		var key := "" if _touch_mode else ("LMB" if i == 0 else str(i))
		b.icon = Art.ability_icon_variant(a)
		if cd > 0.05:
			b.text = "%s\n%.1fs" % [str(a.get("name", "")), cd]
			b.disabled = true
		elif _touch_mode:
			b.text = "%s\n%d 灵" % [str(a.get("name", "")), int(a.get("cost", 0))]
			b.disabled = float(a.get("cost", 0.0)) > p.spirit
		else:
			b.text = "%s\n[%s] %d" % [str(a.get("name", "")), key, int(a.get("cost", 0))]
			b.disabled = float(a.get("cost", 0.0)) > p.spirit


func _on_hud_bar_button(btn_idx: int) -> void:
	if btn_idx < 0 or btn_idx >= _ability_buttons.size():
		return
	var list_idx := int(_ability_buttons[btn_idx].get_meta("ability_index", -1))
	if list_idx >= 0:
		_on_ability_pressed(list_idx)


func _on_ability_pressed(index: int) -> void:
	if world == null or not is_instance_valid(world.player):
		return
	world.player.cast_at_slot(index, world.player.aim_of_mouse())


func _on_notification(text: String, kind: String) -> void:
	_push_log(text, kind)
	if kind in ["world", "danger", "combat"]:
		_banner.text = text
		_banner.visible = true
		_banner_time = 3.2


func _on_world_event(ev: Dictionary) -> void:
	_push_log("世界事件：%s" % str(ev.get("name", "")), "world")


func _push_log(text: String, kind: String) -> void:
	var color := UITheme.C_TEXT
	match kind:
		"warn", "danger": color = Color(0.85, 0.5, 0.42)
		"good", "heal", "loot": color = Color(0.6, 0.85, 0.55)
		"quest": color = Color(0.85, 0.75, 0.45)
		"world", "ritual", "divination": color = Color(0.65, 0.62, 0.9)
		"ability": color = Color(0.7, 0.75, 0.85)
		"trade": color = Color(0.75, 0.8, 0.7)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(350, 0)
	_log_box.add_child(l)
	_log_lines.append(l)
	while _log_lines.size() > 4:
		var old: Label = _log_lines.pop_front()
		if is_instance_valid(old):
			old.queue_free()


# ------------------------------------------------------------------ 面板框架

func is_blocking() -> bool:
	return modal != null and modal.visible


func close_panel() -> void:
	if current_panel == "boon" and not _boon_choices.is_empty():
		return
	if modal:
		modal.visible = false
	current_panel = ""
	_dialogue_npc = null
	_shop_target = null


func set_touch_mode(on: bool) -> void:
	_touch_mode = on
	if _ability_bar:
		_ability_bar.visible = not on
	if _ultimate_btn:
		_ultimate_btn.visible = not on
	_refresh_ability_bar()
	if _log_box:
		_log_box.position = Vector2(16, -318 if on else -232)
		_log_box.custom_minimum_size = Vector2(430, 120 if on else 160)


func toggle_panel(id: String) -> void:
	if modal.visible and current_panel == id:
		close_panel()
	else:
		open_panel(id)


func open_panel(id: String) -> void:
	if world == null:
		return
	current_panel = id
	modal.visible = true
	Sfx.play("confirm", 0.5)
	modal_box.pivot_offset = modal_box.size * 0.5
	modal_box.scale = Vector2(0.96, 0.96)
	modal_box.modulate = Color(1, 1, 1, 0.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(modal_box, "scale", Vector2.ONE, 0.12)
	tw.tween_property(modal_box, "modulate", Color(1, 1, 1, 1), 0.12)
	for c in modal_body.get_children():
		c.queue_free()
	var titles := {
		"character": "角色", "pathway": "非凡途径", "inventory": "背包",
		"craft": "调配与制作", "advance": "晋升", "map": "地图",
		"quest": "任务日志", "codex": "神秘学图鉴", "shop": "商店",
		"save": "存档", "settings": "设置", "world": "世界",
		"dialogue": "对话", "artifacts": "封印物", "church": "教会", "net": "联机大厅",
		"bank": "银行", "stock": "证券交易所", "auction": "拍卖行", "travel": "交通与远行",
		"party": "同伴与队伍", "deities": "七位正神", "divinity": "神系 · 源质 · 弑神", "characteristics": "非凡特性",
		"cults": "邪神组织", "boon": "遗迹祝福",
		"gatherings": "组织聚会 · 线人", "gather_cipher": "解读暗号", "gather_member": "聚会成员",
		"gather_host": "聚会主持人", "gather_auction": "现场竞拍", "gather_servant": "侍者",
		"informant": "线人", "dine": "餐桌 · 用餐", "estate": "房产中介", "carriage": "马车行",
		"divination": "占卜", "wonder": "附魔 · 符咒 · 神奇物品", "threat": "凶兆 · 抉择",
		"local_service": "室内场所", "prayer_gesture": "祈祷圣徽手势", "secret_orgs": "隐秘组织",
		"kitchen": "私人厨房 · 生火下厨", "card_game": "昆特牌戏 · 罗塞尔纸牌",
		"roselle_reader": "罗塞尔日记 · 汉字手稿", "roselle_shelf": "罗塞尔日记收藏架",
		"newspaper": "晨报 · 市井与股市行情",
		"detective": "私家侦探事务所 · 委托", "wanted": "赏金通缉榜",
		"race": "赛马博彩", "lottery": "罗塞尔刮刮彩", "fortune": "街头塔罗占卜摊",
		"loot_roll": "战利品投骰分配", "sovereign": "神主专属 · 内测金手指工坊",
		"craft_workshop": "魔药工坊 · 配方与材料", "brew_live": "魔药工坊 · 铜锅调配", "canon_advance": "晋升圣所",
		"canon_story": "全卷主线 · 原著八卷", "identity": "灰雾衣橱 · 自由DIY",
		"department": "教会部门 · 今日排班",
		"org_deal": "组织密谈", "aurora_qte": "神性试炼",
	}
	modal_title.text = str(titles.get(id, id))
	if id == "quest":
		GameState.stats_counters["tut_quest"] = 1
	if id == "character":
		GameState.stats_counters["tut_character"] = 1
	match id:
		"character": _build_character()
		"pathway": _build_pathway()
		"inventory": _build_inventory()
		"craft": HUDCanonAdvance.build_craft(self)
		"advance": _build_advance()
		"map": _build_map()
		"quest": _build_quest()
		"codex": _build_codex()
		"shop": _build_shop()
		"save": _build_save()
		"settings": _build_settings()
		"world": _build_world()
		"dialogue": _build_dialogue()
		"artifacts": _build_artifacts()
		"church": _build_church()
		"net": _build_net()
		"bank": _build_bank()
		"stock": _build_stock()
		"auction": _build_auction()
		"travel": _build_travel()
		"party": _build_party()
		"deities": _build_deities()
		"divinity": _build_divinity()
		"characteristics": _build_characteristics()
		"cults": _build_cults()
		"boon": _build_boon()
		"gatherings": _build_gatherings()
		"gather_cipher": _build_gather_cipher()
		"gather_member": _build_gather_member()
		"gather_host": _build_gather_host()
		"gather_auction": _build_gather_auction()
		"gather_servant": _build_gather_servant()
		"informant": _build_informant()
		"dine": _build_dine()
		"estate": _build_estate()
		"carriage": _build_carriage()
		"divination": _build_divination()
		"wonder": _build_wonder()
		"threat": _build_threat()
		"local_service": _build_local_service()
		"kitchen": _build_kitchen()
		"card_game": _build_card_game()
		"roselle_reader": _build_roselle_reader()
		"roselle_shelf": _build_roselle_shelf()
		"newspaper": _build_newspaper()
		"prayer_gesture": _draw_gesture_body()
		"secret_orgs": _build_secret_orgs()
		"org_deal": _build_org_deal()
		"aurora_qte": _build_aurora_qte()
		"detective": HUDExtraPanels.build(self, id)
		"wanted": HUDExtraPanels.build(self, id)
		"race": HUDExtraPanels.build(self, id)
		"lottery": HUDExtraPanels.build(self, id)
		"fortune": HUDExtraPanels.build(self, id)
		"loot_roll": HUDExtraPanels.build(self, id)
		"sovereign": HUDExtraPanels.build(self, id)
		"craft_workshop": HUDCanonAdvance.build_craft(self)
		"brew_live": HUDCanonAdvance._build_brew_live(self)
		"canon_advance": HUDCanonAdvance.build_advance(self)
		"canon_story": HUDCanonAdvance.build_story(self)
		"identity": HUDCanonAdvance.build_identity(self)
		"department": HUDDepartment.build(self)
	modal_scroll.scroll_vertical = 0


func _h(text: String, size: int = 14, color: Color = UITheme.C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(func():
		Sfx.play("click")
		Sfx.haptic("tap")
		cb.call())
	b.button_down.connect(func():
		b.pivot_offset = b.size * 0.5
		b.scale = Vector2(0.94, 0.94))
	b.button_up.connect(func(): b.scale = Vector2.ONE)
	b.mouse_exited.connect(func(): b.scale = Vector2.ONE)
	return b


func _panel_style() -> StyleBoxFlat:
	return UITheme.style(UITheme.C_PANEL_LIGHT, UITheme.C_BORDER, 1, 3)


func _row() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return h


func _sep() -> HSeparator:
	return HSeparator.new()


func _kv(k: String, v: String) -> HBoxContainer:
	var h := _row()
	var kl := _h(k, 13, UITheme.C_TEXT_DIM)
	kl.custom_minimum_size = Vector2(110, 0)
	kl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	h.add_child(kl)
	h.add_child(_h(v, 13, UITheme.C_TEXT))
	return h


# ------------------------------------------------------------------ 角色

func _portrait_key() -> String:
	for p in MetaProgress.portraits():
		if str(p.get("id", "")) == GameState.portrait_id:
			return str(p.get("texture", "player"))
	return "player"


func _build_character() -> void:
	var p = world.player
	_build_paperdoll()
	modal_body.add_child(_h("身份", 16, UITheme.C_GOLD))
	modal_body.add_child(_kv("姓名", GameState.player_name))
	modal_body.add_child(_kv("途径", GameData.pathway(GameState.pathway_id).get("name", "凡人") if GameState.is_beyonder() else "凡人"))
	modal_body.add_child(_kv("序列", "%d · %s" % [GameState.sequence, GameData.sequence_name(GameState.pathway_id, GameState.sequence)] if GameState.is_beyonder() else "10 · 凡人"))
	modal_body.add_child(_kv("位格", GameState.tier_of()))
	modal_body.add_child(_kv("等级", "Lv.%d ｜ 经验 %d / %d" % [GameState.level, GameState.xp, GameState.xp_next]))
	modal_body.add_child(_kv("出生地", str(GameData.region(str(GameState.birth_region)).get("name", "鲁恩"))))
	modal_body.add_child(_kv("年龄 / 性别", "%d 岁 / %s" % [GameState.age, GameState.gender]))
	modal_body.add_child(_kv("天赋", str(MetaProgress.talent(GameState.talent_id).get("name", "无"))))
	modal_body.add_child(_kv("难度", str(MetaProgress.difficulty(GameState.difficulty_id).get("name", GameState.difficulty_id))))
	modal_body.add_child(_kv("复活次数", "%d / %d" % [GameState.revives_left, GameState.revives_max]))
	modal_body.add_child(_kv("神恩", DeitySystem.blessing_line()))
	modal_body.add_child(_kv("见神次数", "%d" % DeitySystem.vision_count()))
	modal_body.add_child(_kv("模式", "独自升级（自由加点）" if GameState.solo_mode else ("穿越者" if GameState.cheat_active else "常规")))
	if GameState.solo_mode:
		modal_body.add_child(_kv("自由属性点", "%d 点" % GameState.free_points))
	modal_body.add_child(_sep())
	modal_body.add_child(_h("属性", 16, UITheme.C_GOLD))
	var attrs: Dictionary = GameState.attrs
	var grid := GridContainer.new()
	grid.columns = 3
	for k in ["str", "agi", "int", "will", "luck"]:
		var names := {"str": "力量", "agi": "敏捷", "int": "智力", "will": "意志", "luck": "幸运"}
		grid.add_child(_h("%s  %d" % [names[k], int(attrs.get(k, 0))], 13))
	modal_body.add_child(grid)
	if GameState.free_points > 0:
		var ar := _row()
		for pair in [["str", "力量"], ["agi", "敏捷"], ["int", "智力"], ["will", "意志"], ["luck", "幸运"]]:
			var b := _btn("+%s" % str(pair[1]), func():
				if GameState.spend_free_point(str(pair[0])):
					p.sync_from_state()
					open_panel("character"))
			ar.add_child(b)
		modal_body.add_child(ar)
	modal_body.add_child(_kv("攻击", "%.1f" % p.get_effective_stat("atk")))
	modal_body.add_child(_kv("防御", "%.1f" % p.get_effective_stat("def")))
	modal_body.add_child(_kv("速度", "%.1f" % p.get_effective_stat("speed")))
	modal_body.add_child(_kv("武器", _equip_name("weapon")))
	modal_body.add_child(_kv("护甲", _equip_name("armor")))
	modal_body.add_child(_kv("饰品", _equip_name("accessory")))
	modal_body.add_child(_sep())
	modal_body.add_child(_h("状态", 16, UITheme.C_GOLD))
	modal_body.add_child(_kv("生命", "%d / %d" % [int(p.hp), int(p.hp_max)]))
	modal_body.add_child(_kv("灵性", "%d / %d" % [int(p.spirit), int(p.spirit_max)]))
	modal_body.add_child(_kv("理智", "%d / %d" % [int(GameState.sanity), int(GameState.sanity_max)]))
	modal_body.add_child(_kv("疯狂", "%d" % int(GameState.madness)))
	modal_body.add_child(_kv("消化", "%.1f%%（%s）" % [GameState.digestion, Progression.digestion_status()]))
	modal_body.add_child(_h("当前魔药对本序列技能的加成：%s" % _digest_skill_bonus_text(), 11, Color(0.56, 0.82, 0.96)))
	modal_body.add_child(_kv("便士 / 粉尘", "%d / %d" % [GameState.money, GameState.dust]))
	modal_body.add_child(_sep())
	var c: Dictionary = GameState.stats_counters
	modal_body.add_child(_h("记录：击杀 %d ｜ 死亡 %d ｜ 魔药 %d ｜ 仪式 %d ｜ 生存天数 %d" % [
		int(c.get("kills", 0)), int(c.get("deaths", 0)), int(c.get("potions", 0)),
		int(c.get("rituals", 0)), int(c.get("days_survived", 0))], 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_sep())
	modal_body.add_child(_h("生活赚钱与社交入口（打开面板查看，跨地图请按引路走过去）", 14, UITheme.C_GOLD))
	var er1 := _row()
	er1.add_child(_btn("侦探委托与赚钱", func(): open_panel("detective")))
	er1.add_child(_btn("赏金通缉榜", func(): open_panel("wanted")))
	er1.add_child(_btn("联机大厅", func(): open_panel("net")))
	modal_body.add_child(er1)
	var er2 := _row()
	er2.add_child(_btn("全卷主线", func(): open_panel("canon_story")))
	er2.add_child(_btn("灰雾衣橱DIY", func(): open_panel("identity")))
	modal_body.add_child(er2)
	var er3 := _row()
	er3.add_child(_btn("赛马博彩", func(): open_panel("race")))
	er2.add_child(_btn("刮刮彩", func(): open_panel("lottery")))
	er2.add_child(_btn("塔罗占卜摊", func(): open_panel("fortune")))
	modal_body.add_child(er3)
	if MetaProgress.cheat_active():
		modal_body.add_child(_btn("神主专属 · 内测金手指工坊", func(): open_panel("sovereign")))


func _equip_name(slot: String) -> String:
	var id := str(GameState.equipment.get(slot, ""))
	if id == "":
		return "—"
	return str(GameData.item(id).get("name", id))


# ------------------------------------------------------------------ 途径

var _pathway_view := "pathway_fool"
var _seq_view := 9


func _build_pathway() -> void:
	var h := _row()
	var opt := OptionButton.new()
	var ids: Array = GameData.pathway_ids()
	ids.sort()
	var sel := 0
	for i in range(ids.size()):
		var p: Dictionary = GameData.pathway(str(ids[i]))
		opt.add_item("%s（%s）" % [str(p.get("name", "")), str(p.get("common_name", ""))], i)
		if str(ids[i]) == _pathway_view:
			sel = i
	opt.select(sel)
	opt.item_selected.connect(func(i): _pathway_view = str(ids[i]); _refresh_pathway_body())
	h.add_child(opt)
	modal_body.add_child(h)
	var sep := HSeparator.new()
	modal_body.add_child(sep)
	var holder := VBoxContainer.new()
	holder.name = "PathwayHolder"
	holder.add_theme_constant_override("separation", 6)
	modal_body.add_child(holder)
	_refresh_pathway_body()


func _refresh_pathway_body() -> void:
	var holder := modal_body.get_node_or_null("PathwayHolder")
	if holder == null:
		return
	for c in holder.get_children():
		c.queue_free()
	var p: Dictionary = GameData.pathway(_pathway_view)
	if p.is_empty():
		return
	holder.add_child(_h(str(p.get("name", "")), 18, UITheme.C_GOLD))
	holder.add_child(_h("俗称：%s ｜ 塔罗：%s ｜ 分组：%s ｜ 源质：%s（可信度 %s）" % [
		str(p.get("common_name", "")), str(p.get("tarot", "")), str(p.get("group_name", "")),
		str(p.get("sefirah", "")), str(p.get("sefirah_confidence", ""))], 12, UITheme.C_TEXT_DIM))
	var uniq: Dictionary = p.get("uniqueness", {})
	if not uniq.is_empty():
		var owned: bool = GameState.owns_uniqueness(str(p.get("id", "")))
		holder.add_child(_h("唯一性：%s ｜ %s" % [str(uniq.get("name", "")), "已掌握" if owned else "未掌握"],
			12, UITheme.C_GOOD if owned else UITheme.C_GOLD))
	holder.add_child(_h(str(p.get("theme", "")), 13))
	if str(p.get("id", "")) in Combat.SUPPRESS_HEAVY:
		holder.add_child(_h("压制极强：同途径高序列对低序列的压制远比别的途径明显。", 12, Color(0.86, 0.72, 1.0)))
	else:
		holder.add_child(_h("同途径：高序列压制低序列，序列差越大压制越重。", 12, UITheme.C_TEXT_DIM))
	var adj_names: Array = []
	for a in p.get("adjacent", []):
		adj_names.append(str(GameData.pathway(str(a)).get("name", a)))
	holder.add_child(_h("可互换的相邻途径：%s" % ("、".join(adj_names) if not adj_names.is_empty() else "无"), 12, UITheme.C_TEXT_DIM))
	holder.add_child(_h("战斗风格：%s" % str(p.get("combat_style", "")), 12, UITheme.C_TEXT_DIM))
	holder.add_child(_btn("非凡特性库存（%d 份，压力 %d）" % [CharacteristicSystem.total_held(), CharacteristicSystem.pressure()], func(): open_panel("characteristics")))
	holder.add_child(_sep())
	var seqs: Array = p.get("sequences", [])
	var ladder := HBoxContainer.new()
	ladder.add_theme_constant_override("separation", 4)
	for s in seqs:
		var b := Button.new()
		b.text = "%d %s" % [int(s.get("seq", 0)), str(s.get("name", ""))]
		b.add_theme_font_size_override("font_size", 11)
		b.pressed.connect(func(sv = s): _seq_view = int(sv.get("seq", 9)); _refresh_pathway_body())
		ladder.add_child(b)
	holder.add_child(ladder)
	var seq_data: Dictionary = GameData.sequence(_pathway_view, _seq_view)
	if seq_data.is_empty():
		return
	holder.add_child(_sep())
	holder.add_child(_h("序列 %d · %s ｜ %s" % [int(seq_data.get("seq", 0)), str(seq_data.get("name", "")), str(seq_data.get("tier", ""))], 16, UITheme.C_GOLD))
	holder.add_child(_h("服用效果：" + str(seq_data.get("effects", "")), 13))
	var acting: Dictionary = seq_data.get("acting", {})
	if not acting.is_empty():
		holder.add_child(_h("扮演方式（每日上限 %.0f）：" % float(acting.get("daily_cap", 10.0)), 13, UITheme.C_TEXT_DIM))
		for r in acting.get("rules", []):
			holder.add_child(_h("　· [%s] %s（权重 %.1f）" % [_act_tag_cn(str(r.get("tag", ""))), str(r.get("desc", "")), float(r.get("weight", 1.0))], 12))
		holder.add_child(_h("　" + str(acting.get("note", "")), 12, UITheme.C_TEXT_DIM))
	var ab_list: Array = seq_data.get("abilities", [])
	if not ab_list.is_empty():
		holder.add_child(_h("非凡能力：", 13, UITheme.C_TEXT_DIM))
		for a in ab_list:
			var ar := _row()
			var ai := TextureRect.new()
			ai.custom_minimum_size = Vector2(36, 36)
			ai.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ai.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ai.texture = Art.ability_icon_variant(a)
			ar.add_child(ai)
			var av := VBoxContainer.new()
			av.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			av.add_theme_constant_override("separation", 0)
			var kind_cn: String = str({"damage": "伤害", "control": "控制", "mind": "心灵", "dream": "梦境", "heal": "治疗",
				"buff": "增益", "shield": "护盾", "stealth": "隐匿", "divination": "占卜", "ritual": "仪式",
				"teleport": "传送", "movement": "位移", "summon": "召唤", "puppeteer": "操纵", "curse": "诅咒",
				"transform": "变形", "dispel": "驱散", "steal": "窃取", "drain": "汲取", "dot": "持续", "luck": "命运",
				"terrain": "领域", "copy": "模仿"}.get(str(a.get("kind", "")), "秘术"))
			var tag2: String = "被动特质" if str(a.get("type", "")) == "passive" else "主动释放"
			var tier_note := " · 本序列层面强化" if bool(a.get("tier_boost", false)) else ""
			av.add_child(_h("%s［%s · %s%s］" % [str(a.get("name", "")), kind_cn, tag2, tier_note], 12))
			av.add_child(_h("　" + str(a.get("desc", "")), 11, UITheme.C_TEXT_DIM))
			var nums: Array = []
			var pw := float(a.get("power", 0.0))
			if pw > 0.0:
				nums.append("威力 %.2f" % pw)
			var el2 := str(a.get("element", ""))
			if el2 != "":
				nums.append("属性 %s" % el2)
			var rgc := float(a.get("range", 0.0))
			if rgc > 0.0:
				nums.append("射程 %.0f米" % rgc)
			var rdc := float(a.get("radius", 0.0))
			if rdc > 0.0:
				nums.append("范围 %.1f米" % rdc)
			var cd := float(a.get("cooldown", 0.0))
			if cd > 0.0:
				nums.append("冷却 %.1fs" % cd)
			var cs := float(a.get("cost", 0.0))
			if cs > 0.0:
				nums.append("灵性 %.0f" % cs)
			if str(a.get("type", "")) == "passive":
				nums.append("被动 · 常驻")
			if not nums.is_empty():
				av.add_child(_h("　" + " ｜ ".join(nums), 10, Color(0.72, 0.68, 0.55)))
			ar.add_child(av)
			if str(a.get("type", "")) != "passive" and GameState.is_beyonder() and world.player.has_ability(str(a.get("id", ""))):
				var cast_btn := _btn("释放", func():
					var ok: bool = world.player.cast_ability_id(str(a.get("id", "")), world.player.position + world.player.facing * 120.0)
					if not ok:
						EventBus.notify("现在还不能释放「%s」。" % str(a.get("name", "")), "warn")
					else:
						close_panel())
				cast_btn.custom_minimum_size = Vector2(52, 0)
				ar.add_child(cast_btn)
			holder.add_child(ar)
	var rec: Dictionary = seq_data.get("recipe", {})
	if not rec.is_empty():
		holder.add_child(_h("魔药配方：主料 %s；辅料 %s。%s" % [
			"、".join(rec.get("main", [])), "、".join(rec.get("aux", [])), str(rec.get("condition", ""))], 12))
	var rit = seq_data.get("ritual", null)
	if rit != null and typeof(rit) == TYPE_DICTIONARY:
		holder.add_child(_h("晋升仪式：%s" % str(rit.get("name", "")), 13, UITheme.C_TEXT_DIM))
		for st in rit.get("steps", []):
			holder.add_child(_h("　%d. %s" % [rit.get("steps", []).find(st) + 1, str(st)], 12))
		holder.add_child(_h("　失败：" + str(rit.get("failure", "")), 12, UITheme.C_DANGER))
	holder.add_child(_h("失控风险：" + str(seq_data.get("loss_of_control", "")), 12, Color(0.8, 0.55, 0.45)))


# ------------------------------------------------------------------ 背包

func _build_inventory() -> void:
	modal_body.add_child(_h("纸娃娃 · 当前装备", 16, UITheme.C_GOLD))
	var slots := _slot_defs()
	var doll_row := HBoxContainer.new()
	doll_row.add_theme_constant_override("separation", 12)
	modal_body.add_child(doll_row)
	var doll_box := PanelContainer.new()
	doll_box.custom_minimum_size = Vector2(168, 250)
	doll_row.add_child(doll_box)
	var doll := TextureRect.new()
	doll.texture = Art.actor_texture(_portrait_key())
	doll.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	doll.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	doll.custom_minimum_size = Vector2(156, 238)
	doll_box.add_child(doll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	doll_row.add_child(grid)
	for sd in slots:
		var slot := str(sd["id"])
		var iid := str(GameState.equipment.get(slot, ""))
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(292, 58)
		var row := _row()
		card.add_child(row)
		var ic := TextureRect.new()
		ic.custom_minimum_size = Vector2(42, 42)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture = Art.item_icon(iid) if iid != "" else null
		row.add_child(ic)
		var vv := VBoxContainer.new()
		vv.add_theme_constant_override("separation", 0)
		vv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vv.add_child(_h(str(sd["name"]), 11, UITheme.C_TEXT_DIM))
		var nm := "—" if iid == "" else str(GameData.item(iid).get("name", iid))
		vv.add_child(_h(nm, 12, UITheme.C_TEXT if iid == "" else UITheme.C_GOLD))
		row.add_child(vv)
		if iid != "":
			var un := _btn("卸", func(s = slot): GameState.unequip(s); open_panel("inventory"))
			un.custom_minimum_size = Vector2(34, 30)
			row.add_child(un)
		grid.add_child(card)
	modal_body.add_child(_sep())
	modal_body.add_child(_h("物品（%d 格）" % GameState.inventory.list().size(), 16, UITheme.C_GOLD))
	var list: Array = GameState.inventory.list()
	if list.is_empty():
		modal_body.add_child(_h("空空如也。", 13, UITheme.C_TEXT_DIM))
	for slot in list:
		var iid := str(slot.get("id", ""))
		var it: Dictionary = GameData.item(iid)
		var count := int(slot.get("count", 0))
		var h := _row()
		var ic2 := TextureRect.new()
		ic2.custom_minimum_size = Vector2(42, 42)
		ic2.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic2.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic2.texture = Art.item_icon(iid)
		h.add_child(ic2)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 1)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(_h("%s ×%d" % [str(it.get("name", iid)), count], 13))
		col.add_child(_h("　" + str(it.get("desc", "")), 10, UITheme.C_TEXT_DIM))
		h.add_child(col)
		h.add_child(_h(str(it.get("category_label", "")), 10, UITheme.C_TEXT_DIM))
		var cat := str(it.get("category", ""))
		if cat == "potion":
			h.add_child(_btn("服用", func(): _use_potion(iid)))
		elif cat == "consumable":
			if SurvivalSystem.is_food(iid):
				h.add_child(_btn("进食", func(): _eat(iid)))
			else:
				h.add_child(_btn("使用", func(): _use_consumable(iid)))
		elif cat == "ammo":
			h.add_child(_btn("装填", func(): GameState.ammo_mode = str(it.get("ammo_kind", "normal")); GameState.cycle_ammo(); open_panel("inventory")))
		elif cat == "equipment" or cat == "artifact":
			h.add_child(_btn("装备", func(): GameState.equip(iid); open_panel("inventory")))
			if cat == "artifact" or not (it.get("artifact", {}) as Dictionary).is_empty():
				h.add_child(_btn("催动使用", func(): _use_artifact(iid)))
		elif cat == "document":
			h.add_child(_btn("阅读", func(): _read_doc(iid)))
		elif cat == "furniture":
			h.add_child(_btn("摆放", func(): _place_furniture(iid)))
		elif cat in ["material", "mystic_material", "crafting", "relic"]:
			h.add_child(_btn("卖 %d" % Economy.sell_price(iid), func(): Economy.sell(iid, 1); open_panel("inventory")))
		modal_body.add_child(h)


func _slot_defs() -> Array:
	return [
		{"id": "weapon", "name": "武器"}, {"id": "head", "name": "头部"},
		{"id": "armor", "name": "身体"}, {"id": "hands", "name": "手部"},
		{"id": "feet", "name": "脚部"}, {"id": "cloak", "name": "披风"},
		{"id": "accessory", "name": "饰品"}, {"id": "relic", "name": "封印物"},
	]


func _build_paperdoll() -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var pv := PanelContainer.new()
	pv.custom_minimum_size = Vector2(190, 250)
	h.add_child(pv)
	var portrait := TextureRect.new()
	portrait.texture = Art.actor_texture("player")
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pv.add_child(portrait)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 4)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(right)
	for sd in _slot_defs():
		var slot := str(sd["id"])
		var iid := str(GameState.equipment.get(slot, ""))
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 34)
		b.add_theme_font_size_override("font_size", 11)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.icon = Art.item_icon(iid) if iid != "" else null
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 26)
		b.text = "%s：%s" % [str(sd["name"]), "—" if iid == "" else str(GameData.item(iid).get("name", iid))]
		if iid != "":
			b.tooltip_text = "点击卸下"
			b.pressed.connect(func(s = slot): GameState.unequip(s); open_panel("character"))
		else:
			b.pressed.connect(func(): open_panel("inventory"))
		right.add_child(b)
	modal_body.add_child(h)
	modal_body.add_child(_sep())


func _use_artifact(iid: String) -> void:
	if str(GameState.equipment.get("relic", "")) != iid:
		if not GameState.has_item(iid):
			EventBus.notify("背包里没有这件物品。", "warn")
			return
		GameState.equip(iid)
		GameState.recompute_derived()
	var r: Dictionary = ArtifactSystem.use(iid, world)
	EventBus.notify(str(r.get("message", "")), "ritual" if r.get("ok", false) else "warn")
	if world and world.has_method("notify"):
		world.notify(str(r.get("message", "")), "ritual" if r.get("ok", false) else "warn")
	if modal != null and modal.visible:
		_refresh_panel()


func _use_potion(iid: String) -> void:
	var r: Dictionary = Progression.drink(iid)
	EventBus.notify(str(r.get("message", "")), "good" if r.get("ok", false) else "warn")
	if r.get("ok", false):
		world.player.sync_from_state()
		world.player.refresh_abilities()
		close_panel()


func _use_consumable(iid: String) -> void:
	var it: Dictionary = GameData.item(iid)
	if not GameState.remove_item(iid, 1):
		return
	var healed: float = world.player.heal(float(it.get("heal", 15)))
	if it.has("sanity"):
		GameState.change_sanity(float(it.get("sanity", 5)))
	for s in it.get("cure", []):
		Combat.cleanse(world.player, [str(s)])
	EventBus.notify("使用了 %s（恢复 %d 生命）。" % [str(it.get("name", iid)), int(healed)], "heal")
	open_panel("inventory")


func _eat(iid: String) -> void:
	var r: Dictionary = SurvivalSystem.eat(iid)
	EventBus.notify(str(r.get("message", "")), "good" if r.get("ok", false) else "warn")
	open_panel("inventory")


func _read_doc(iid: String) -> void:
	if iid.begins_with("doc_roselle_"):
		open_diary(iid)
		return
	if iid == "doc_newspaper":
		_paper_issue = GameState.flags.get("last_newspaper_issue", DailyLifeSystem.build_issue(false))
		open_panel("newspaper")
		return
	var r: Dictionary = LifeSim.read_book(iid)
	EventBus.notify(str(r.get("message", "")), "lore")
	open_panel("inventory")


func _place_furniture(iid: String) -> void:
	var r: Dictionary = LifeSim.place_furniture(iid)
	EventBus.notify(str(r.get("message", "")), "good" if r.get("ok", false) else "warn")
	open_panel("inventory")


# ------------------------------------------------------------------ 制作 / 魔药

func _build_craft() -> void:
	modal_body.add_child(_h("材料鉴定", 16, UITheme.C_GOLD))
	var unknown: Array = Progression.unidentified_materials()
	if unknown.is_empty():
		modal_body.add_child(_h("手上的神秘学材料都认得了。", 12, UITheme.C_TEXT_DIM))
	else:
		modal_body.add_child(_h("未鉴定的材料不能下锅。鉴定消耗 3 点灵力与 10 分钟，成功率随智力上升、材料等级下降。", 12, UITheme.C_TEXT_DIM))
		var max_show := mini(unknown.size(), 8)
		for i in range(max_show):
			var u: Dictionary = unknown[i]
			var uh := _row()
			uh.add_child(_h("%s ×%d（等级 %d）" % [str(u["name"]), int(u["count"]), int(u["grade"])], 12))
			var uid := str(u["id"])
			uh.add_child(_btn("鉴定", func(iid = uid): _identify(iid)))
			modal_body.add_child(uh)
		if unknown.size() > max_show:
			modal_body.add_child(_h("…… 还有 %d 种未鉴定材料" % (unknown.size() - max_show), 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_sep())
	modal_body.add_child(_h("魔药调配", 16, UITheme.C_GOLD))
	var pid: String = GameState.pathway_id if GameState.is_beyonder() else "pathway_fool"
	var cur: int = GameState.sequence if GameState.is_beyonder() else 10
	for s in range(cur, cur - 2, -1):
		if s < 0:
			continue
		var rec: Dictionary = Progression.potion_recipe(pid, s)
		if rec.is_empty():
			continue
		var h := _row()
		var nm := str(rec.get("name", ""))
		h.add_child(_h("%s" % nm, 13))
		var plan: Array = Progression.plan_ingredients(rec)
		var missing: Array = []
		var subs: Array = []
		for e in plan:
			if not bool(e["ok"]):
				missing.append("%s(%s)" % [str(e["name"]), str(e["reason"])])
			elif int(e["sub_count"]) > 0:
				subs.append("%s→%s" % [str(e["name"]), str(GameData.item(str(e["sub_id"])).get("name", e["sub_id"]))])
		if missing.is_empty():
			var txt := "材料齐备"
			var col := UITheme.C_GOOD
			if not subs.is_empty():
				txt += "（替代：" + "，".join(subs) + "，成功率 -%d%%）" % (8 * subs.size())
				col = UITheme.C_GOLD
			h.add_child(_h(txt, 11, col))
		else:
			h.add_child(_h("缺：" + "，".join(missing), 11, Color(0.8, 0.6, 0.4)))
		h.add_child(_btn("调配", func(rid = str(rec.get("id", ""))): _brew(rid)))
		modal_body.add_child(h)
	modal_body.add_child(_sep())
	modal_body.add_child(_h("生活制作", 16, UITheme.C_GOLD))
	for rec in LifeSim.cookable_recipes():
		var h2 := _row()
		h2.add_child(_h(str(rec.get("name", "")), 13))
		var ok := true
		var need_txt: Array = []
		for ing in rec.get("ingredients", []):
			var have := GameState.inventory.count_of(str(ing.get("id", "")))
			var need := int(ing.get("count", 1))
			need_txt.append("%s %d/%d" % [str(GameData.item(str(ing.get("id", ""))).get("name", "")), have, need])
			if have < need:
				ok = false
		h2.add_child(_h("，".join(need_txt), 11, UITheme.C_GOOD if ok else Color(0.8, 0.6, 0.4)))
		h2.add_child(_btn("制作", func(rid = str(rec.get("id", ""))): _craft_life(rid)))
		modal_body.add_child(h2)
	modal_body.add_child(_sep())
	modal_body.add_child(_h("背包中的魔药", 16, UITheme.C_GOLD))
	var found := false
	for slot in GameState.inventory.list():
		var it: Dictionary = GameData.item(str(slot.get("id", "")))
		if str(it.get("category", "")) != "potion":
			continue
		found = true
		var h3 := _row()
		h3.add_child(_h("%s ×%d" % [str(it.get("name", "")), int(slot.get("count", 0))], 13))
		var pid2 := str(it.get("potion", {}).get("pathway", ""))
		var seq2 := int(it.get("potion", {}).get("seq", 9))
		h3.add_child(_h("%s · 序列 %d" % [str(GameData.pathway(pid2).get("name", "")), seq2], 11, UITheme.C_TEXT_DIM))
		h3.add_child(_btn("服用", func(iid = str(slot.get("id", ""))): _use_potion(iid)))
		modal_body.add_child(h3)
	if not found:
		modal_body.add_child(_h("没有魔药。材料齐备后可以自行调配。", 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_sep())
	modal_body.add_child(_h("已有配方：%d 份" % GameState.known_recipes.size(), 12, UITheme.C_TEXT_DIM))


func _identify(iid: String) -> void:
	var r: Dictionary = Progression.identify(iid)
	EventBus.notify(str(r.get("message", "")), "good" if r.get("ok", false) else "warn")
	open_panel("craft")


func _brew(rid: String) -> void:
	var r: Dictionary = Progression.brew(rid)
	EventBus.notify(str(r.get("message", "")), "good" if r.get("ok", false) else "warn")
	open_panel("craft")


func _craft_life(rid: String) -> void:
	var r: Dictionary = LifeSim.cook(rid)
	EventBus.notify(str(r.get("message", "")), "good" if r.get("ok", false) else "warn")
	open_panel("craft")


# ------------------------------------------------------------------ 晋升

func _build_advance() -> void:
	if not GameState.is_beyonder():
		modal_body.add_child(_h("你还只是一个凡人。", 16, UITheme.C_GOLD))
		modal_body.add_child(_h("喝下第一瓶序列 9 魔药，才能踏上非凡之路。下面列出的 22 条途径都可以作为起点——材料齐备时直接在「调配与制作」里熬制。", 13))
		modal_body.add_child(_sep())
		modal_body.add_child(_h("可选起点", 15, UITheme.C_GOLD))
		for pid in GameData.pathway_ids():
			var p: Dictionary = GameData.pathway(pid)
			var r: Dictionary = Progression.potion_recipe(pid, 9)
			var ready: bool = not r.is_empty() and Progression.missing_ingredients(r).is_empty()
			var known: bool = not r.is_empty() and str(r.get("id", "")) in GameState.known_recipes
			var row := _row()
			var name_l := _h("%s（%s）" % [str(p.get("name", pid)), GameData.sequence_name(pid, 9)], 13)
			name_l.custom_minimum_size.x = 300
			row.add_child(name_l)
			var label := "缺材料"
			var tcol := UITheme.C_TEXT_DIM
			if ready and known:
				label = "材料齐备，可熬制"
				tcol = UITheme.C_GOOD
			elif ready:
				label = "材料齐备，配方未习得"
				tcol = UITheme.C_GOLD
			var tag := _h(label, 12, tcol)
			tag.custom_minimum_size.x = 220
			row.add_child(tag)
			row.add_child(_h(str(p.get("group_name", "")), 12, UITheme.C_TEXT_DIM))
			modal_body.add_child(row)
		modal_body.add_child(_sep())
		var go := _btn("前往调配与制作", func(): open_panel("craft"))
		var go2 := _btn("附魔 · 符咒 · 神奇物品", func(): open_panel("wonder"))
		go.custom_minimum_size = Vector2(180, 34)
		modal_body.add_child(go)
		return
	modal_body.add_child(_h("%s · 序列 %d %s" % [str(GameData.pathway(GameState.pathway_id).get("name", "")),
		GameState.sequence, GameData.sequence_name(GameState.pathway_id, GameState.sequence)], 17, UITheme.C_GOLD))
	modal_body.add_child(_kv("消化", "%.1f%%（%s）" % [GameState.digestion, Progression.digestion_status()]))
	var bar := StatBar.new(Color(0.62, 0.55, 0.3))
	bar.custom_minimum_size = Vector2(500, 18)
	bar.set_values(GameState.digestion / 100.0, "%.1f / 100" % GameState.digestion)
	modal_body.add_child(bar)
	modal_body.add_child(_sep())
	var pw: Dictionary = GameData.pathway(GameState.pathway_id)
	var uniq2: Dictionary = pw.get("uniqueness", {})
	modal_body.add_child(_kv("源质", str(pw.get("sefirah", "未知"))))
	modal_body.add_child(_kv("唯一性", "%s（%s）" % [str(uniq2.get("name", "未知")),
		"已掌握" if GameState.owns_uniqueness(GameState.pathway_id) else "未掌握：序列 2 起为硬性条件"]))
	modal_body.add_child(_h("扮演提示", 15, UITheme.C_GOLD))
	for r in Progression.acting_rules():
		modal_body.add_child(_h("· [%s] %s" % [_act_tag_cn(str(r.get("tag", ""))), str(r.get("desc", ""))], 13))
	var s: Dictionary = Progression.current_sequence()
	var rit = s.get("ritual", null)
	if rit != null and typeof(rit) == TYPE_DICTIONARY:
		modal_body.add_child(_sep())
		modal_body.add_child(_h("晋升仪式：%s" % str(rit.get("name", "")), 15, UITheme.C_GOLD))
		for i in range(rit.get("steps", []).size()):
			modal_body.add_child(_h("　%d. %s" % [i + 1, str(rit.get("steps", [])[i])], 13))
		modal_body.add_child(_h("　条件：%s" % str(rit.get("condition", "")), 12, UITheme.C_TEXT_DIM))
		modal_body.add_child(_h("　风险：%s" % str(rit.get("failure", "")), 12, UITheme.C_DANGER))
	modal_body.add_child(_sep())
	var check: Dictionary = Progression.can_advance()
	modal_body.add_child(_h("晋升条件", 15, UITheme.C_GOLD))
	if check["ok"]:
		modal_body.add_child(_h("一切就绪。你可以尝试晋升。", 13, UITheme.C_GOOD))
	else:
		for r in check["reasons"]:
			modal_body.add_child(_h("· " + str(r), 13, Color(0.85, 0.65, 0.45)))
	var h := _row()
	if rit != null and typeof(rit) == TYPE_DICTIONARY:
		var done := Progression.ritual_done()
		h.add_child(_btn("重新举行仪式" if done else "举行晋升仪式", func(): _do_ritual()))
	h.add_child(_btn("尝试晋升", func(): _do_advance()))
	modal_body.add_child(h)


func _do_ritual() -> void:
	if not GameState.is_beyonder():
		EventBus.notify("你还是凡人，没有可举行的非凡仪式。", "warn")
		return
	close_panel()
	world.enter_action("ritual")


func _do_advance() -> void:
	var check: Dictionary = Progression.can_advance()
	if not bool(check.get("ok", false)):
		EventBus.notify("现在还不能晋升：%s" % "；".join(check.get("reasons", [])), "warn")
		return
	close_panel()
	world.enter_action("ascend")


# ------------------------------------------------------------------ 地图


class MapView extends Control:
	var world = null
	var cell: int = 7

	func _init(p_world) -> void:
		world = p_world
		custom_minimum_size = Vector2(620, 330)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if world == null:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.045, 0.055))
		var cx := size.x * 0.5
		var cy := size.y * 0.5
		var span := int(min(size.x, size.y) / cell / 2)
		var pc: Vector2 = world.player.position
		for dy in range(-span, span):
			for dx in range(-span, span):
				var t: Vector2i = world.chunks.world_to_tile(pc + Vector2(dx, dy) * 32)
				var tile: int = world.chunks.tile_at(t.x, t.y)
				var col: Color = TerrainGen.TILE_COLORS.get(tile, Color.BLACK)
				draw_rect(Rect2(cx + dx * cell, cy + dy * cell, cell, cell), col)
		# 玩家
		draw_circle(Vector2(cx, cy), 4.0, Color(0.95, 0.85, 0.45))
		# 标记
		for m in GameState.markers:
			var mp: Array = m.get("pos", [0, 0])
			var rel := Vector2(float(mp[0]), float(mp[1])) - pc
			var px := cx + rel.x / 32.0 * cell
			var py := cy + rel.y / 32.0 * cell
			var half := float(span) * float(cell)
			if absf(px - cx) <= half and absf(py - cy) <= half:
				draw_circle(Vector2(px, py), 3.0, Color(0.95, 0.75, 0.4))
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.4, 0.34, 0.22), false, 1.0)


func _build_map() -> void:
	var mv := MapView.new(world)
	modal_body.add_child(mv)
	modal_body.add_child(_h("当前位置：%s ｜ 区块 %d ｜ 坐标 %d, %d" % [
		world.zone_name, world.chunks.loaded_chunk_count(),
		int(world.player.position.x), int(world.player.position.y)], 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_sep())
	modal_body.add_child(_h("固定地图 · 手绘城市与圣所", 15, UITheme.C_GOLD))
	modal_body.add_child(_h("这些地图的建筑、教堂、商店与 NPC 位置固定，不会随种子改变。", 11, UITheme.C_TEXT_DIM))
	modal_body.add_child(_h("说明：本世界已取消菜单一键瞬移。同城可点「引路」沿地面光轨自己走过去；去外地请点击「班次」买票坐进马车、蒸汽列车或轮船，真正乘车到站。", 11, UITheme.C_GOOD))
	var pub_list: Array = []
	for mid_k in GameData.fixed_maps.keys():
		if TransitSystem.is_public_destination(str(mid_k)) and str(mid_k) != str(world.map_id):
			pub_list.append(str(mid_k))
	pub_list.sort()
	modal_body.add_child(_h("公共城镇与圣所（共 %d 处可乘公共班次到达）" % pub_list.size(), 14, UITheme.C_GOLD))
	for mid in pub_list.slice(0, 28):
		var fm: Dictionary = GameData.fixed_maps[mid]
		var fh := _row()
		fh.add_child(_h("%s" % str(fm.get("name", mid)), 13))
		fh.add_child(_h("%d×%d" % [int(fm.get("width", 0)), int(fm.get("height", 0))], 11, UITheme.C_TEXT_DIM))
		fh.add_child(_btn("乘车班次", func(): open_panel("travel")))
		modal_body.add_child(fh)
	modal_body.add_child(_sep())
	modal_body.add_child(_h("随机郊外 · 程序生成", 15, UITheme.C_GOLD))
	modal_body.add_child(_h("郊外由世界种子生成：地形、资源点、怪物群与灵界裂隙每次进入都会重新排列；离开后不保留。", 11, UITheme.C_TEXT_DIM))
	var wr := _row()
	wr.add_child(_h("当前：%s" % ("郊外" if world.mode == "overworld" else "固定地图内"), 12))
	var out_btn := _btn("出城（进入随机郊外）", func(): world.enter_overworld(str(GameState.zone_region)))
	out_btn.disabled = world.mode == "overworld"
	wr.add_child(out_btn)
	modal_body.add_child(wr)
	modal_body.add_child(_h("领域地图只在你或首领主动开启梦境/异空间之门时进入。", 11, UITheme.C_TEXT_DIM))
	modal_body.add_child(_sep())
	modal_body.add_child(_h("刷野与区域安全 · 由你选择", 15, UITheme.C_GOLD))
	var cur_wt := str(GameState.flags.get("wild_threat", "standard"))
	modal_body.add_child(_h("当前郊外刷野强度：" + str({"peaceful": "和平（不刷怪）", "low": "稀疏（少而精）",
		"standard": "标准（适中）", "rich": "猎潮（密集）"}.get(cur_wt, "标准")), 12, UITheme.C_GOOD))
	var wt_row := _row()
	for pair in [["peaceful", "和平"], ["low", "稀疏"], ["standard", "标准"], ["rich", "猎潮"]]:
		var wid := str(pair[0])
		var wb := _btn(("▶ " if cur_wt == wid else "") + str(pair[1]), func(w = wid):
			GameState.flags["wild_threat"] = w
			if w == "peaceful" and world.mode == "overworld":
				for en in world.enemies.duplicate():
					if is_instance_valid(en) and not en.is_boss:
						world._remove_actor(en)
			_refresh_panel())
		wt_row.add_child(wb)
	modal_body.add_child(wt_row)
	if world.mode == "fixed" and GameData.fixed_maps.has(world.map_id):
		var fk := "fixed_hunt_" + str(world.map_id)
		var hunt_on := bool(GameState.flags.get(fk, false))
		var fm2: Dictionary = GameData.fixed_maps[world.map_id]
		if not bool(fm2.get("arena", false)):
			modal_body.add_child(_h("本固定地图默认「安全无刷野」：街上的凶兆、窝点与首领只会以线索点存在，由你调查后亲手选择开打方式。", 12, UITheme.C_TEXT_DIM))
			modal_body.add_child(_btn(("关闭本地狩猎模式（恢复绝对安全）" if hunt_on else "开启本地狩猎模式（少量游荡巡逻怪）"), func():
				GameState.flags[fk] = not bool(GameState.flags.get(fk, false))
				_refresh_panel()))
	modal_body.add_child(_sep())
	modal_body.add_child(_h("已知地点", 15, UITheme.C_GOLD))
	if GameState.markers.is_empty():
		modal_body.add_child(_h("还没有标记任何地点。探索、占卜或阅读都能发现它们。", 12, UITheme.C_TEXT_DIM))
	var shown_mk := 0
	for m in GameState.markers:
		if shown_mk >= 24:
			break
		shown_mk += 1
		var h := _row()
		h.add_child(_h("%s" % str(m.get("name", "")), 13))
		var mp: Array = m.get("pos", [0, 0])
		var pos := Vector2(float(mp[0]), float(mp[1]))
		var dist := pos.distance_to(world.player.position) / 32.0
		h.add_child(_h("%d 格" % int(dist), 11, UITheme.C_TEXT_DIM))
		h.add_child(_btn("引路", func(mpos = pos, mn = str(m.get("name", ""))):
			world.set_waypoint(mpos, mn)
			close_panel()))
		modal_body.add_child(h)
	modal_body.add_child(_sep())
	modal_body.add_child(_h("「引路」只在本张地图内用金色光轨为你指路，角色仍需自己走或坐出租马车，不再原地瞬移。", 11, UITheme.C_TEXT_DIM))


func _travel_fixed(mid: String) -> void:
	var r := Finance.travel(mid, world)
	if bool(r.get("ok", false)):
		close_panel()
	else:
		world.notify(str(r.get("message", "无法前往。")), "warn")


func _fast_travel(mid: String) -> void:
	for m in GameState.markers:
		if str(m.get("id", "")) == mid:
			var mp: Array = m.get("pos", [0, 0])
			world.set_waypoint(Vector2(float(mp[0]), float(mp[1])), str(m.get("name", "")))
			close_panel()
			return


# ------------------------------------------------------------------ 任务

func _build_quest() -> void:
	QuestSystem.refresh_passives()
	modal_body.add_child(_h("任务与剧情导引", 16, UITheme.C_GOLD))
	var sr := _row()
	sr.add_child(_btn("全卷主线（原著八卷）", func(): open_panel("canon_story")))
	sr.add_child(_btn("灰雾衣橱DIY", func(): open_panel("identity")))
	sr.add_child(_btn("晋升圣所", func(): open_panel("canon_advance")))
	modal_body.add_child(sr)
	var ca: Dictionary = GameState.flags.get("canon_chapter_active", {})
	if not ca.is_empty():
		modal_body.add_child(_h("原著主线：第 %d 卷《%s》· %s
%s" % [int(ca.get("volume", 1)), str(ca.get("vol_name", "")), str(ca.get("title", "")), CanonStorySystem.chapter_status_text()], 12, UITheme.C_GOOD))
		modal_body.add_child(_btn("继续本章/前往目的地", func():
			var tr: Dictionary = CanonStorySystem.go_to_chapter(world)
			EventBus.notify(str(tr.get("message", "")), "quest" if bool(tr.get("ok", false)) else "warn")
			close_panel()
		))
		modal_body.add_child(_sep())
	modal_body.add_child(_h("城市、教堂内没有游荡怪物；红色「凶兆」标记可主动挑战首领。随机郊外与无尽秘境才有野怪。", 11, UITheme.C_TEXT_DIM))
	var done_list: Array = []
	for qid0 in GameState.quest_state.keys():
		if str(QuestSystem.state_of(str(qid0)).get("status", "")) == "completed":
			done_list.append(str(qid0))
	if not done_list.is_empty():
		modal_body.add_child(_h("已完成待领取（%d）" % done_list.size(), 14, UITheme.C_GOOD))
		for dq in done_list:
			var dqr := _row()
			dqr.add_child(_h(str(GameData.quest(dq).get("name", dq)), 13, UITheme.C_GOLD))
			dqr.add_child(_btn("领取奖励并推进", func(x = dq):
				QuestSystem.claim(x)
				QuestSystem.ensure_progress_chain()
				open_panel("quest")))
			modal_body.add_child(dqr)
		modal_body.add_child(_sep())
	var act := QuestSystem.active_quests()
	if act.is_empty():
		modal_body.add_child(_h("当前没有进行中的委托。可在下方接受本地委托，或去教堂/值夜者处接取主线。", 12, UITheme.C_TEXT_DIM))
	for qid in act:
		var q: Dictionary = GameData.quest(qid)
		var st: Dictionary = GameState.quest_state[qid]
		modal_body.add_child(_h("%s ｜ %s" % [str(q.get("name", qid)), str(q.get("region", ""))], 14))
		modal_body.add_child(_h(str(q.get("desc", "")), 12, UITheme.C_TEXT_DIM))
		var stages: Array = q.get("stages", [])
		for i in range(stages.size()):
			var mark := "✓" if i < int(st.get("stage", 0)) else ("→" if i == int(st.get("stage", 0)) else "·")
			modal_body.add_child(_h("　%s %s" % [mark, str(stages[i].get("desc", ""))], 12,
				UITheme.C_GOOD if i < int(st.get("stage", 0)) else UITheme.C_TEXT))
			if i == int(st.get("stage", 0)):
				var guide := str(stages[i].get("guide", ""))
				if guide == "":
					guide = _auto_guide_for_obj(stages[i].get("objective", {}))
				if guide != "":
					modal_body.add_child(_h("　▸ 导引：" + guide, 12, Color(0.56, 0.82, 0.96)))
		var act_row := _row()
		act_row.add_child(_h("把这条委托变成一次实地行动：进入现场、清剿目标、带回结果。", 11, UITheme.C_TEXT_DIM))
		act_row.add_child(_btn("执行行动", func(qq = qid): world.enter_action("mission", {"quest": qq}); close_panel()))
		modal_body.add_child(act_row)
		modal_body.add_child(_sep())
	modal_body.add_child(_h("本地可接委托", 16, UITheme.C_GOLD))
	var avail := QuestSystem.available_in_region(GameState.zone_region)
	if avail.is_empty():
		modal_body.add_child(_h("这里暂时没有新的委托。换座城市或等世界事件。", 12, UITheme.C_TEXT_DIM))
	for qid in avail:
		var q2: Dictionary = GameData.quest(qid)
		var h := _row()
		h.add_child(_h("%s ｜ %s" % [str(q2.get("name", qid)), str(q2.get("desc", ""))], 12))
		h.add_child(_btn("接受", func(qq = qid): QuestSystem.accept(qq); open_panel("quest")))
		modal_body.add_child(h)


func _auto_guide_for_obj(obj: Dictionary) -> String:
	var typ := str(obj.get("type", ""))
	var tg := str(obj.get("target", ""))
	match typ:
		"zone":
			return "打开地图 M，前往目标地点（地图名或区域包含「%s」）。固定地图内不会遇袭。" % tg
		"interact":
			if tg == "anomaly":
				return "在街区、教堂或商店附近寻找交互点按「交互」调查异常。"
			return "靠近目标标记（名称对应 %s）按交互按钮或 E。" % tg
		"kill":
			return "击杀目标（%s）。若目标在凶兆点里，走近红色线索点选择原地迎战或拉入梦境。" % ("任意魔物" if tg == "any" else tg)
		"action":
			return "执行动作：%s（可在教堂祈祷、占卜面板占卜、对凶兆首领拉入领域或发起行动委托）。" % tg
		"digestion":
			return "通过扮演守则行动提升魔药消化度至 %d（当前 %.0f%%）。" % [int(obj.get("count", 1)), GameState.digestion]
		"collect_tag":
			return "收集带有「%s」标签的魔药材料，或去商店/药剂店购买。" % tg
	return ""


# ------------------------------------------------------------------ 封印物

func _build_artifacts() -> void:
	var eq := str(GameState.equipment.get("relic", ""))
	modal_title.text = "封印物与神奇遗物 · 图鉴与催动"
	modal_body.add_child(_h("教会编号封印物严格分 0 / 1 / 2 / 3 四级；非编号的武器手套指环归入「非凡物品」。催动封印物会真正释放带范围特效与音效的能力，同时按原著付出理智、疯狂、生命或特殊代价。", 12, UITheme.C_TEXT_DIM))
	var tabs := _row()
	tabs.add_child(_btn(("● " if _artifact_tab == "sealed" else "") + "教会编号封印物（52件）", func(): _artifact_tab = "sealed"; open_panel("artifacts")))
	tabs.add_child(_btn(("● " if _artifact_tab == "wonder" else "") + "非凡物品与非凡武器（非编号）", func(): _artifact_tab = "wonder"; open_panel("artifacts")))
	modal_body.add_child(tabs)

	modal_body.add_child(_sep())
	modal_body.add_child(_h("当前装备在「封印物/遗物」槽：", 13, UITheme.C_GOLD))
	if eq != "" and ArtifactSystem.is_relic_item(eq):
		modal_body.add_child(_relic_detail_card(eq, true))
	else:
		modal_body.add_child(_h("遗物槽为空。点下面任意已拥有的卡片「装备并催动」即可立即上身释放；平时可把编号封印物留在背包密封保管，避免随身佩戴侵蚀理智。", 11, UITheme.C_TEXT_DIM))

	modal_body.add_child(_sep())
	var list: Array = []
	for iid in GameData.items.keys():
		var it2: Dictionary = GameData.items[iid]
		var art2: Dictionary = it2.get("artifact", {})
		if art2.is_empty():
			continue
		var is_seal := bool(art2.get("is_sealed", true))
		if _artifact_tab == "sealed" and is_seal and str(it2.get("category", "")) == "artifact":
			list.append(it2)
		elif _artifact_tab == "wonder" and not is_seal:
			list.append(it2)
	if _artifact_tab == "sealed":
		list.sort_custom(func(a, b):
			var la := int(a.get("artifact", {}).get("level", 2))
			var lb := int(b.get("artifact", {}).get("level", 2))
			if la != lb:
				return la < lb
			return str(a.get("artifact", {}).get("code", "")) < str(b.get("artifact", {}).get("code", "")))
	else:
		list.sort_custom(func(a, b): return str(a.get("name", "")) < str(b.get("name", "")))
	modal_body.add_child(_h("图鉴目录（%d 件 · 已收容显示金色）：" % list.size(), 13, UITheme.C_GOLD))
	var grid := VBoxContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("separation", 8)
	for it3 in list:
		grid.add_child(_relic_detail_card(str(it3["id"]), false))
	modal_body.add_child(grid)


func _relic_meta_line(it: Dictionary) -> String:
	var art: Dictionary = it.get("artifact", {})
	var ab: Dictionary = art.get("ability", {})
	var bits: Array = []
	if not ab.is_empty():
		var abn := str(art.get("ability_name", ab.get("name", "主动异能")))
		var kind := str(ab.get("kind", "damage"))
		if kind in ["aura", "buff", "shield", "heal", "stealth"]:
			bits.append(abn + "：以自身为中心")
		elif kind == "divination" or str(art.get("active", "")) == "mirror":
			bits.append(abn + "：镜界问答揭示")
		else:
			bits.append(abn)
		var rad := float(ab.get("radius", 0.0))
		var rng := float(ab.get("range", 0.0))
		if rad > 0.0:
			bits.append("范围半径 %.1f 米" % rad)
		if rng > 0.0:
			bits.append("射程 %.0f 米" % rng)
		var pw := float(ab.get("power", 0.0))
		if pw > 0.0:
			bits.append("威力/强度 %.1f" % pw)
	bits.append("冷却 %.0f 秒" % float(art.get("cooldown", 60.0)))
	bits.append("灵性 %d" % int(art.get("spirit_cost", 20)))
	return " ｜ ".join(bits)


func _relic_detail_card(iid: String, equipped_view: bool) -> PanelContainer:
	var it: Dictionary = GameData.item(iid)
	var art: Dictionary = it.get("artifact", {})
	var owned: bool = GameState.has_item(iid) or str(GameState.equipment.get("relic", "")) == iid
	var is_eq: bool = str(GameState.equipment.get("relic", "")) == iid
	var card := PanelContainer.new()
	var sb := _panel_style()
	if is_eq:
		sb.border_color = UITheme.C_GOLD
		sb.set_border_width_all(2)
	card.add_theme_stylebox_override("panel", sb)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	var row := _row()
	var ic := TextureRect.new()
	ic.custom_minimum_size = Vector2(62, 62)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture = Art.item_icon(iid)
	row.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	var level_tag := ("［%d级封印物］" % int(art.get("level", 2))) if bool(art.get("is_sealed", true)) else ("［%s］" % str(it.get("category_label", "非凡物品")))
	v.add_child(_h("%s %s%s" % [level_tag, str(it.get("name", iid)), "  ✦已装备" if is_eq else ""], 13,
		UITheme.C_GOLD if (owned or equipped_view) else UITheme.C_TEXT_DIM))
	v.add_child(_h(str(art.get("effect", it.get("desc", ""))), 11, UITheme.C_TEXT))
	v.add_child(_h("✦ " + _relic_meta_line(it), 10, Color(0.62, 0.86, 0.95)))
	v.add_child(_h("代价：" + str(art.get("curse", "未知")), 10, Color(0.88, 0.55, 0.5)))
	row.add_child(v)
	if owned:
		var bcol := VBoxContainer.new()
		bcol.add_theme_constant_override("separation", 4)
		var cd := ArtifactSystem.cooldown_left(iid)
		bcol.add_child(_btn("冷却中" if cd > 0.0 else ("催动" if is_eq else "装备并催动"), func(x = iid): _use_artifact(x)))
		var u_b := bcol.get_child(0) as Button
		if u_b != null:
			u_b.disabled = cd > 0.0
		if is_eq:
			bcol.add_child(_btn("卸下", func(): GameState.unequip("relic"); open_panel("artifacts")))
		else:
			bcol.add_child(_btn("仅装备", func(x = iid): GameState.equip(x); open_panel("artifacts")))
		row.add_child(bcol)
	else:
		row.add_child(_h("未收容\n（探索/聚会/教会）", 10, UITheme.C_TEXT_DIM))
	vbox.add_child(row)
	if bool(art.get("is_sealed", true)):
		vbox.add_child(_h("随身佩戴持续代价：装备在遗物槽期间，每小时微量侵蚀理智与稳定度（平日放背包密封保管则安全）。" if is_eq else "提示：放入背包密封携带不会触发随身侵蚀，装备上身才生效属性与持续代价。", 10, Color(0.78, 0.68, 0.42)))
	card.custom_minimum_size = Vector2(800, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(vbox)
	return card


# ------------------------------------------------------------------ 教会

func _build_church() -> void:
	var list: Array = ChurchSystem.for_map(str(world.map_id))
	if list.is_empty():
		list = ChurchSystem.all()
	var banner := TextureRect.new()
	banner.texture = Art.building_texture("church")
	banner.custom_minimum_size = Vector2(0, 92)
	banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	modal_body.add_child(banner)
	modal_body.add_child(_h("教会 · 值夜者 · 查尼斯门", 18, UITheme.C_GOLD))
	modal_body.add_child(_h("加入官方非凡者队伍，累积贡献晋升职阶，领取周薪，并用贡献从查尼斯门兑换收容物与补给。", 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_btn("今日部门排班（巡夜/押送/档案校阅）", func(): open_panel("department")))
	var god_row := _row()
	god_row.add_child(_h("神恩：%s ｜ 祈祷可获得三日祝福，但神可能会看见你。" % DeitySystem.blessing_line(), 11, UITheme.C_TEXT_DIM))
	god_row.add_child(_btn("向七位正神祈祷", func(): open_panel("deities")))
	god_row.add_child(_btn("亲手绘制祈祷圣徽", func(): open_prayer_gesture()))
	modal_body.add_child(god_row)
	if ChurchSystem.is_member():
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _panel_style())
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		var top := _row()
		var crest := TextureRect.new()
		crest.custom_minimum_size = Vector2(48, 48)
		crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		crest.texture = Art.building_texture("church")
		top.add_child(crest)
		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_child(_h("%s ｜ %s" % [str(ChurchSystem.church(GameState.church_id).get("name", "")), ChurchSystem.rank_name()], 15, UITheme.C_GOLD))
		tv.add_child(_h("部门：%s ｜ 贡献 %d ｜ 入职第 %d 天" % [
			str(ChurchSystem.department_of(GameState.church_id, GameState.church_dept).get("name", GameState.church_dept)),
			GameState.church_contribution, maxi(1, ChurchSystem.day() - GameState.church_joined_day + 1)], 11, UITheme.C_TEXT_DIM))
		top.add_child(tv)
		cv.add_child(top)
		var pr := ChurchSystem.rank_progress()
		var pb := ProgressBar.new()
		pb.max_value = 100.0
		pb.value = float(pr["ratio"]) * 100.0
		pb.custom_minimum_size = Vector2(0, 12)
		pb.show_percentage = false
		cv.add_child(pb)
		cv.add_child(_h("下一职阶：%d / %d 贡献" % [GameState.church_contribution, int(pr["need"])], 11, UITheme.C_TEXT_DIM))
		var actions := _row()
		var due := ChurchSystem.salary_due()
		actions.add_child(_btn("领取周薪（%d 便士）" % due, func(): _church_salary()))
		actions.add_child(_btn("巡夜行动", func(): world.enter_action("patrol"); close_panel()))
		actions.add_child(_btn("申请晋升", func(): _promote(GameState.church_id)))
		cv.add_child(actions)
		card.add_child(cv)
		modal_body.add_child(card)
		modal_body.add_child(_h("查尼斯门 · 贡献兑换", 14, UITheme.C_GOLD))
		var vg := GridContainer.new()
		vg.columns = 3
		vg.add_theme_constant_override("h_separation", 8)
		vg.add_theme_constant_override("v_separation", 8)
		for e in ChurchSystem.vault_stock():
			var vc := PanelContainer.new()
			vc.add_theme_stylebox_override("panel", _panel_style())
			var vv := VBoxContainer.new()
			var ico := TextureRect.new()
			ico.texture = Art.item_icon(str(e["id"]))
			ico.custom_minimum_size = Vector2(44, 44)
			ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			vv.add_child(ico)
			vv.add_child(_h("%s ×%d" % [str(e["name"]), int(e["count"])], 11))
			vv.add_child(_h("%d 贡献" % int(e["cost"]), 10, UITheme.C_GOLD))
			vv.add_child(_btn("兑换", func(iid = str(e["id"])): _church_redeem(iid)))
			vc.add_child(vv)
			vg.add_child(vc)
		modal_body.add_child(vg)
	else:
		modal_body.add_child(_h("你目前是平民。选择一座教堂与一个部门入职，才能接取内部委托、领取周薪并进入查尼斯门。", 12, UITheme.C_TEXT_DIM))
	for c in list:
		var cid := str(c.get("id", ""))
		modal_body.add_child(_sep())
		var head := _row()
		var ch_icon := TextureRect.new()
		ch_icon.custom_minimum_size = Vector2(46, 46)
		ch_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ch_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ch_icon.texture = Art.building_texture("church")
		head.add_child(ch_icon)
		var hv := VBoxContainer.new()
		hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hv.add_child(_h("%s ｜ %s" % [str(c.get("name", cid)), str(c.get("deity", ""))], 15, UITheme.C_GOLD))
		hv.add_child(_h("%s ｜ %s" % [str(c.get("address", "")), ChurchSystem.rank_of(cid)], 11, UITheme.C_TEXT_DIM))
		head.add_child(hv)
		modal_body.add_child(head)
		modal_body.add_child(_h("教义：" + "；".join(c.get("dogma", [])), 11, UITheme.C_TEXT_DIM))
		for d in c.get("departments", []):
			var dr := _row()
			dr.add_child(_h("　· %s：%s（%s）" % [str(d.get("name", "")), str(d.get("desc", "")),
				" / ".join(d.get("ranks", []))], 11))
			if not ChurchSystem.is_member():
				var did := str(d.get("id", ""))
				dr.add_child(_btn("入职", func(c2 = cid, d2 = did): _church_join(c2, d2)))
			modal_body.add_child(dr)
		if ChurchSystem.is_member() and GameState.church_id == cid:
			modal_body.add_child(_h("你是这里的%s。" % ChurchSystem.rank_name(), 12, UITheme.C_GOOD))
		modal_body.add_child(_h("今日委托", 12, UITheme.C_GOLD))
		var ids: Array = ChurchSystem.ensure_daily(cid)
		for qid in ids:
			var q: Dictionary = GameData.quest(qid)
			var st: Dictionary = QuestSystem.state_of(qid)
			var status := str(st.get("status", "none"))
			var hh := _row()
			hh.add_child(_h(str(q.get("name", qid)), 12))
			var obj: Dictionary = q.get("stages", [{}])[0].get("objective", {})
			hh.add_child(_h("%s %d/%d" % [_objective_label(str(obj.get("type", ""))),
				int(st.get("progress", 0)), int(obj.get("count", 1))], 11, UITheme.C_TEXT_DIM))
			if status == "none":
				hh.add_child(_btn("接受", func(qq = qid): QuestSystem.accept(qq); open_panel("church")))
			elif status == "active":
				hh.add_child(_h("进行中", 11, UITheme.C_GOLD))
			elif status == "completed":
				hh.add_child(_btn("交付", func(qq = qid): QuestSystem.claim(qq); open_panel("church")))
			else:
				hh.add_child(_h("已交付", 11, UITheme.C_GOOD))
			modal_body.add_child(hh)
	var others := []
	for c in ChurchSystem.all():
		if str(c.get("id", "")) not in list.map(func(x): return str(x.get("id", ""))):
			others.append(c)
	if not others.is_empty():
		modal_body.add_child(_sep())
		modal_body.add_child(_h("其他城市的教会", 14, UITheme.C_GOLD))
		for c in others:
			var rr := _row()
			var ic := TextureRect.new()
			ic.custom_minimum_size = Vector2(40, 40)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.texture = Art.building_texture("church")
			rr.add_child(ic)
			rr.add_child(_h("%s ｜ %s" % [str(c.get("name", "")), str(c.get("address", ""))], 12))
			rr.add_child(_h(ChurchSystem.rank_of(str(c.get("id", ""))), 11, UITheme.C_TEXT_DIM))
			modal_body.add_child(rr)
	modal_body.add_child(_h("提示：委托每日刷新；值夜者正式队员可晋升至红手套。贡献来自教会委托与原著案件。", 11, UITheme.C_TEXT_DIM))


func _church_join(cid: String, did: String) -> void:
	var r := ChurchSystem.join(cid, did)
	EventBus.notify(str(r.get("message", "")), "good" if r.get("ok", false) else "warn")
	open_panel("church")


func _church_salary() -> void:
	var r := ChurchSystem.claim_salary()
	EventBus.notify(str(r.get("message", "")), "trade" if r.get("ok", false) else "warn")
	open_panel("church")


func _church_redeem(iid: String) -> void:
	var r := ChurchSystem.redeem(iid)
	EventBus.notify(str(r.get("message", "已兑换。")), "good" if r.get("ok", false) else "warn")
	open_panel("church")


func _promote(cid: String) -> void:
	var r: Dictionary = ChurchSystem.promote_member()
	EventBus.notify(str(r.get("message", "")), "good" if r.get("ok", false) else "warn")
	open_panel("church")


# ------------------------------------------------------------------ 联机

func _build_net() -> void:
	HUDExtraPanels.build(self, "net")


func _net_host(port: int) -> void:
	Net.local_name = GameState.player_name
	Net.host(port)
	open_panel("net")


func _net_join(ip: String, port: int) -> void:
	Net.local_name = GameState.player_name
	Net.join(ip, port)
	open_panel("net")


# ------------------------------------------------------------------ 图鉴

func _build_codex() -> void:
	modal_body.add_child(_h("敌人图鉴 ｜ %d 种已知威胁" % GameData.enemies.size(), 15, UITheme.C_GOLD))
	modal_body.add_child(_h("你可以在行动、巡夜与祭坛中遭遇它们。首领拥有独立模型与多阶段招式。", 11, UITheme.C_TEXT_DIM))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for eid in GameData.enemies.keys():
		var e: Dictionary = GameData.enemies[eid]
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(188, 158)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 2)
		card.add_child(cv)
		var key := Art.actor_key_for_enemy(str(e.get("id", eid)), str(e.get("shape", "human")))
		var tex := TextureRect.new()
		tex.custom_minimum_size = Vector2(172, 92)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if key != "":
			tex.texture = Art.actor_texture(key)
		cv.add_child(tex)
		var nm := "%s%s" % [str(e.get("name", eid)), " ［首领］" if bool(e.get("boss", false)) else ""]
		cv.add_child(_h(nm, 12, UITheme.C_GOLD if bool(e.get("boss", false)) else UITheme.C_TEXT))
		cv.add_child(_h("序列 %s ｜ %s" % [str(e.get("tier", "?")), str(e.get("creature_type", ""))], 10, UITheme.C_TEXT_DIM))
		grid.add_child(card)
	modal_body.add_child(grid)
	modal_body.add_child(_sep())
	modal_body.add_child(_h("神秘学图鉴 ｜ 已收录 %d / %d" % [GameState.known_lore.size(), GameData.lore.size()], 15, UITheme.C_GOLD))
	for lid in GameData.lore.keys():
		var l: Dictionary = GameData.lore_entry(lid)
		var known: bool = lid in GameState.known_lore
		var title := str(l.get("title", lid))
		if not known:
			title = "？？？（未收录）"
		modal_body.add_child(_h("%s ［%s / 可信度 %s］" % [title, str(l.get("source", "原著")), str(l.get("confidence", "中"))], 13,
			UITheme.C_TEXT if known else UITheme.C_TEXT_DIM))
		if known:
			modal_body.add_child(_h("　" + str(l.get("summary", l.get("content", ""))), 12, UITheme.C_TEXT_DIM))
			if bool(l.get("original", false)):
				modal_body.add_child(_h("　（本条为游戏原创补充）", 11, Color(0.7, 0.55, 0.4)))
		modal_body.add_child(_sep())
	modal_body.add_child(_h("收藏进度", 15, UITheme.C_GOLD))
	var cs := LifeSim.collection_status()
	modal_body.add_child(_h("物品图鉴 %d / %d ｜ 文献 %d / %d" % [int(cs["items_known"]), int(cs["items_total"]),
		int(cs["lore_known"]), int(cs["lore_total"])], 13))


# ------------------------------------------------------------------ 商店

func _build_shop() -> void:
	var target = _shop_target
	var title := "商店"
	if target != null and "obj_name" in target:
		title = str(target.obj_name)
	if target != null and "obj_name" in target:
		modal_body.add_child(_h(title, 16, UITheme.C_GOLD))
	var mul := Economy.discount_mul(target)
	var disc_line := "你的钱：%d 便士" % GameState.money
	if mul < 0.999:
		disc_line += " ｜ 常驻折扣 %d%%" % int(round((1.0 - mul) * 100.0))
	modal_body.add_child(_h(disc_line, 12, UITheme.C_TEXT_DIM))
	var hrow := _row()
	if Economy.haggle_today(target):
		hrow.add_child(_h("今天已经议过价了。", 12, UITheme.C_TEXT_DIM))
	else:
		hrow.add_child(_btn("议价（每天一次）", func():
			var r := Economy.haggle(target)
			world.notify(str(r.get("message", "")), "trade")
			open_panel("shop")))
	hrow.add_child(_h("库存每天补货；越稀有越少。", 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(hrow)
	modal_body.add_child(_sep())
	modal_body.add_child(_h("购买", 15, UITheme.C_GOLD))
	var stock := Economy.shop_stock_for(target)
	for e in stock:
		var iid := str(e["id"])
		var it: Dictionary = GameData.item(iid)
		var left := Economy.stock_of(target, iid)
		var unit := Economy.shop_price(target, iid)
		var h := _row()
		var nm := _h("%s" % str(it.get("name", iid)), 13)
		nm.custom_minimum_size = Vector2(230, 0)
		h.add_child(nm)
		h.add_child(_h("%d 便士" % unit, 12, UITheme.C_GOLD))
		h.add_child(_h("库存 %d" % left, 11, UITheme.C_TEXT_DIM))
		if left <= 0:
			h.add_child(_h("售罄", 12, UITheme.C_TEXT_DIM))
		else:
			h.add_child(_btn("买 1", func(x = iid):
				world.notify(str(Economy.buy_from(target, x, 1).get("message", "")), "trade")
				open_panel("shop")))
			if left >= 3:
				h.add_child(_btn("买 5", func(x = iid):
					world.notify(str(Economy.buy_from(target, x, 5).get("message", "")), "trade")
					open_panel("shop")))
			if left > 1:
				h.add_child(_btn("全买", func(x = iid, n = left):
					world.notify(str(Economy.buy_from(target, x, n).get("message", "")), "trade")
					open_panel("shop")))
		modal_body.add_child(h)
	modal_body.add_child(_sep())
	modal_body.add_child(_h("出售（店家只给四成价；想卖好价钱去聚会或拍卖行）", 15, UITheme.C_GOLD))
	for slot in GameState.inventory.list():
		var iid2 := str(slot.get("id", ""))
		var it2: Dictionary = GameData.item(iid2)
		if str(it2.get("category", "")) in ["quest", "potion"]:
			continue
		var cnt := int(slot.get("count", 1))
		var h2 := _row()
		var nm2 := _h("%s ×%d" % [str(it2.get("name", iid2)), cnt], 12)
		nm2.custom_minimum_size = Vector2(230, 0)
		h2.add_child(nm2)
		h2.add_child(_h("%d / 件" % Economy.sell_price(iid2), 12, UITheme.C_TEXT_DIM))
		h2.add_child(_btn("卖 1", func(x = iid2):
			world.notify(str(Economy.sell_to(x, 1).get("message", "")), "trade")
			open_panel("shop")))
		if cnt > 1:
			h2.add_child(_btn("全卖", func(x = iid2, n = cnt):
				world.notify(str(Economy.sell_to(x, n).get("message", "")), "trade")
				open_panel("shop")))
		modal_body.add_child(h2)


# ------------------------------------------------------------------ 对话

func open_dialogue(npc) -> void:
	_dialogue_npc = npc
	open_panel("dialogue")


func _build_dialogue() -> void:
	if _dialogue_npc == null:
		modal_body.add_child(_h("没有人在这里。", 13))
		return
	var n = _dialogue_npc
	modal_body.add_child(_h(str(n.display_name), 18, UITheme.C_GOLD))
	var fac: Dictionary = GameData.faction(n.faction_id)
	modal_body.add_child(_h("%s ｜ %s ｜ 关系 %.0f" % [str(n.role), str(fac.get("name", "")), n.relation()], 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_sep())
	for line in n.dialogue_lines():
		modal_body.add_child(_h(str(line), 14))
	QuestSystem.on_talk(n.npc_id)
	n.remember("与%s交谈" % GameState.player_name)
	modal_body.add_child(_sep())
	var h := _row()
	h.add_child(_btn("交易", func(): _shop_target = n; open_panel("shop")))
	var qid: String = n.quest_offer()
	if qid != "":
		var q: Dictionary = GameData.quest(qid)
		h.add_child(_btn("委托：%s" % str(q.get("name", qid)), func(): QuestSystem.accept(qid); close_panel()))
	h.add_child(_btn("离开", close_panel))
	modal_body.add_child(h)
	Progression.register_acting("social", 0.6)


func open_shop(target) -> void:
	_shop_target = target
	open_panel("shop")


# ------------------------------------------------------------------ 存档

func _build_save() -> void:
	modal_body.add_child(_h("存档槽", 16, UITheme.C_GOLD))
	var slots := SaveManager.list_saves()
	for i in range(5):
		var info := {}
		for s in slots:
			if int(s.get("slot", -1)) == i:
				info = s
		var h := _row()
		var label := "自动存档" if i == 0 else "槽位 %d" % i
		h.add_child(_h(label, 14))
		if info.is_empty():
			h.add_child(_h("空", 12, UITheme.C_TEXT_DIM))
		else:
			var meta: Dictionary = info.get("meta", {})
			h.add_child(_h("%s ｜ %s" % [str(meta.get("date", "")), str(meta.get("sequence", ""))], 11, UITheme.C_TEXT_DIM))
		if i > 0:
			h.add_child(_btn("保存", func(slot = i): _save_to(slot)))
		if not info.is_empty():
			h.add_child(_btn("读取", func(slot = i): _load_from(slot)))
			if i > 0:
				h.add_child(_btn("删除", func(slot = i): SaveManager.delete_save(slot); open_panel("save")))
		modal_body.add_child(h)
	modal_body.add_child(_sep())
	modal_body.add_child(_h("F5 快速保存 ｜ F9 快速读取", 11, UITheme.C_TEXT_DIM))


func _save_to(slot: int) -> void:
	world.player.sync_to_state()
	GameState.flags["current_slot"] = slot
	var ok := SaveManager.save_game(slot)
	EventBus.notify("已保存到槽位 %d。" % slot if ok else "保存失败。", "good" if ok else "warn")
	open_panel("save")


func _load_from(slot: int) -> void:
	if SaveManager.load_game(slot):
		GameState.flags["current_slot"] = slot
		close_panel()
		if world.has_method("from_dict"):
			world.from_dict({"mode": GameState.mode, "map_id": GameState.active_zone,
				"region_id": GameState.zone_region,
				"player_pos": [GameState.player_pos.x, GameState.player_pos.y]})
		world.player.sync_from_state()
		EventBus.notify("读取完成。", "good")


# ------------------------------------------------------------------ 设置

func _build_settings() -> void:
	var topnet := _row()
	topnet.add_child(_btn("局域网联机大厅", func(): open_panel("net")))
	topnet.add_child(_btn("隐秘组织与教团", func(): open_panel("secret_orgs")))
	modal_body.add_child(topnet)
	modal_body.add_child(_h("生存", 16, UITheme.C_GOLD))
	var hint := SurvivalSystem.pathway_hint()
	modal_body.add_child(_h("饱食 %d%%（%s）· 100 点约 5 个游戏日才见底%s" % [
		int(round(GameState.hunger)), SurvivalSystem.state_name(),
		"；" + hint if hint != "" else ""], 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_sep())
	modal_body.add_child(_h("时间流速", 16, UITheme.C_GOLD))
	var hs := HSlider.new()
	hs.min_value = 0.5
	hs.max_value = 20.0
	hs.step = 0.5
	hs.value = clampf(WorldClock.time_scale, 0.5, 20.0)
	hs.custom_minimum_size = Vector2(360, 0)
	hs.value_changed.connect(func(v):
		WorldClock.time_scale = v
		if world != null:
			world.time_scale = 1.0
		if _time_scale_label != null:
			_time_scale_label.text = "当前：1 现实秒 = %.1f 游戏分钟（一游戏日 = %.1f 现实分钟）" % [v, 1440.0 / (v * 60.0)]
	)
	modal_body.add_child(hs)
	_time_scale_label = _h("当前：1 现实秒 = %.1f 游戏分钟（一游戏日 = %.1f 现实分钟）" % [WorldClock.time_scale, 1440.0 / (WorldClock.time_scale * 60.0)], 12, UITheme.C_TEXT_DIM)
	modal_body.add_child(_time_scale_label)
	modal_body.add_child(_h("说明：这里只调节游戏内昼夜与日期流速；人物走路、攻击、技能和怪物动作速度恒为正常原速，不受滑条影响。", 11, UITheme.C_GOOD))
	modal_body.add_child(_sep())
	modal_body.add_child(_h("战斗表现", 16, UITheme.C_GOLD))
	modal_body.add_child(_btn("切换特效强度：%s" % ("精简（手机省电）" if bool(GameState.flags.get("fx_low", false)) else "标准（完整特效）"), func():
		GameState.flags["fx_low"] = not bool(GameState.flags.get("fx_low", false))
		open_panel("settings")
	))
	modal_body.add_child(_h("精简模式会减少粒子数量并限制同屏特效，不改变伤害、范围判定和人物移动速度。", 11, UITheme.C_TEXT_DIM))
	modal_body.add_child(_sep())
	modal_body.add_child(_h("镜头缩放", 16, UITheme.C_GOLD))
	var zs := HSlider.new()
	zs.min_value = 0.95
	zs.max_value = 2.65
	zs.step = 0.05
	zs.value = world.zoom_level
	zs.custom_minimum_size = Vector2(360, 0)
	zs.value_changed.connect(func(v): world.set_zoom(v))
	modal_body.add_child(zs)
	modal_body.add_child(_h("当前：%.0f%%（也可用鼠标滚轮 / +/-）" % (world.zoom_level * 100.0), 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_h("复活次数：%d / %d ｜ 难度「%s」" % [GameState.revives_left, GameState.revives_max, str(MetaProgress.difficulty(GameState.difficulty_id).get("name", ""))], 12, Color(0.85, 0.55, 0.45)))
	modal_body.add_child(_sep())
	modal_body.add_child(_h("声音与震动", 16, UITheme.C_GOLD))
	var sfx_row := _row()
	sfx_row.add_child(_h("音效", 13))
	var sfx_s := HSlider.new()
	sfx_s.min_value = 0.0
	sfx_s.max_value = 1.0
	sfx_s.step = 0.05
	sfx_s.value = Sfx.sfx_volume
	sfx_s.custom_minimum_size = Vector2(260, 0)
	sfx_s.value_changed.connect(func(v): Sfx.set_sfx_volume(v))
	sfx_row.add_child(sfx_s)
	modal_body.add_child(sfx_row)
	var mus_row := _row()
	mus_row.add_child(_h("音乐", 13))
	var mus_s := HSlider.new()
	mus_s.min_value = 0.0
	mus_s.max_value = 1.0
	mus_s.step = 0.05
	mus_s.value = Sfx.music_volume
	mus_s.custom_minimum_size = Vector2(260, 0)
	mus_s.value_changed.connect(func(v): Sfx.set_music_volume(v))
	mus_row.add_child(mus_s)
	modal_body.add_child(mus_row)
	var hap_row := _row()
	hap_row.add_child(_h("震动反馈", 13))
	var hap_b := _btn("开" if Sfx.haptic_on else "关", func(): pass)
	hap_b.pressed.connect(func():
		Sfx.set_haptic_enabled(not Sfx.haptic_on)
		hap_b.text = "开" if Sfx.haptic_on else "关"
		Sfx.haptic("hit"))
	hap_row.add_child(hap_b)
	modal_body.add_child(hap_row)
	modal_body.add_child(_h("当前饱食度 %d%%（%s）。饥饿会削弱力量与灵性回复，饿到 0 会持续掉血直至饿死。" % [
		int(GameState.hunger), SurvivalSystem.state_name()], 12, SurvivalSystem.state_color()))
	modal_body.add_child(_sep())
	modal_body.add_child(_h("操作", 16, UITheme.C_GOLD))
	var lines := [
		"WASD 移动 ｜ 鼠标左键 普通攻击 ｜ 1-5 技能",
		"E 交互 ｜ I 背包 ｜ C 角色 ｜ P 途径 ｜ G 晋升",
		"M 地图 ｜ J 任务 ｜ K 图鉴 ｜ B 调配 ｜ V 世界 ｜ N 聚会",
		"F5 保存 ｜ F9 读取 ｜ ESC 关闭界面 / 暂停",
		"T 原地等待 1 小时 ｜ F 钓鱼（需靠近水）",
	]
	for l in lines:
		modal_body.add_child(_h(l, 13))
	modal_body.add_child(_sep())
	modal_body.add_child(_h("隐秘低语", 15, UITheme.C_TEXT_DIM))
	var status_txt := "灰雾已认主。" if MetaProgress.cheat_active() else "唯有那句话的主人，才能让灰雾回应。"
	modal_body.add_child(_h(status_txt, 12, UITheme.C_TEXT_DIM))
	if not MetaProgress.cheat_active():
		var cheat_row := _row()
		var cheat_edit := LineEdit.new()
		cheat_edit.placeholder_text = "低声念出那句话"
		cheat_edit.secret = true
		cheat_edit.secret_character = "•"
		cheat_edit.custom_minimum_size = Vector2(260, 36)
		cheat_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cheat_row.add_child(cheat_edit)
		var speak_btn := _btn("低语", func(): pass)
		speak_btn.pressed.connect(func():
			if cheat_edit.text.strip_edges() == "":
				return
			speak_btn.disabled = true
			MetaProgress.authenticate_authority(cheat_edit.text, func(res: Dictionary):
				if not is_inside_tree():
					return
				cheat_edit.text = ""
				if bool(res.get("ok", false)):
					GameState.enable_cheat()
					if world:
						world.notify("灰雾之后有什么东西睁开了眼。", "legend")
					Sfx.play("levelup", 0.8)
				else:
					if world:
						world.notify(str(res.get("message", "灰雾没有回应。")), "warn")
					Sfx.play("error", 0.5)
				if modal.visible and current_panel == "settings":
					_refresh_panel())
			)
		cheat_row.add_child(speak_btn)
		modal_body.add_child(cheat_row)
	modal_body.add_child(_sep())
	if MetaProgress.cheat_active():
		var sov_b := _btn("神主专属 · 内测金手指工坊（高阶内测特权）", func(): open_panel("sovereign"))
		sov_b.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36))
		sov_b.custom_minimum_size = Vector2(480, 40)
		modal_body.add_child(sov_b)
		modal_body.add_child(_sep())
	modal_body.add_child(_h("关于", 16, UITheme.C_GOLD))
	modal_body.add_child(_h("《诡秘之主：灰雾之下》 ｜ Godot %s ｜ 22 条途径 / %d 条序列 / %d 个能力" % [
		Engine.get_version_info().get("string", "4.x"), GameData.sequence_index.size(), GameData.ability_index.size()], 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_h("作者：%s ｜ 制作工具：%s" % [MetaProgress.author(), MetaProgress.tool_name()], 13, UITheme.C_GOLD))
	modal_body.add_child(_h(str(MetaProgress.statement()), 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_h("本作为《诡秘之主》同人非商业作品，原作版权归爱潜水的乌贼所有；游戏内美术为原创生成素材。", 11, UITheme.C_TEXT_DIM))


# ------------------------------------------------------------------ 金融

func _refresh_panel() -> void:
	if current_panel != "":
		open_panel(current_panel)


func _build_bank() -> void:
	Finance.ensure_state()
	HUDFinanceExt.build_bank_top(self)
	modal_body.add_child(_h("便士 %d ｜ 存款合计 %d ｜ 股票市值 %d" % [GameState.money,
		_total_deposits(), Finance.portfolio_value()], 14, UITheme.C_GOLD))
	modal_body.add_child(_h("存款按日计息，利息直接计入本金。银行不会询问钱的来历——只要你别问它把钱借给了谁。", 12, UITheme.C_TEXT_DIM))
	for b in MetaProgress.banks():
		var bid := str(b.get("id", ""))
		modal_body.add_child(_sep())
		modal_body.add_child(_h("%s ｜ 日息 %.2f%% ｜ 本行存款 %d" % [str(b.get("name", bid)),
			float(b.get("rate", 0.006)) * 100.0, int(GameState.bank.get(bid, 0))], 14))
		modal_body.add_child(_h(str(b.get("desc", "")), 12, UITheme.C_TEXT_DIM))
		var row := _row()
		for amt in [100, 500, 2000]:
			var dep := _btn("存入 %d" % amt, func(): Finance.deposit(bid, amt); _refresh_panel())
			var wd := _btn("取出 %d" % amt, func(): Finance.withdraw(bid, amt); _refresh_panel())
			row.add_child(dep)
			row.add_child(wd)
		modal_body.add_child(row)


func _total_deposits() -> int:
	var total := 0
	for k in GameState.bank.keys():
		total += int(GameState.bank[k])
	return total


func _build_stock() -> void:
	Finance.ensure_state()
	HUDFinanceExt.build_stock_header(self)
	modal_body.add_child(_h("便士 %d ｜ 持仓市值 %d" % [GameState.money, Finance.portfolio_value()], 14, UITheme.C_GOLD))
	modal_body.add_child(_h("股价每小时波动，战争、瘟疫与教会丑闻都会影响行情。低买高卖，或者被套牢。", 12, UITheme.C_TEXT_DIM))
	for s in MetaProgress.stocks():
		var sid := str(s.get("id", ""))
		var chg := Finance.change_pct(sid)
		var col := Color(0.55, 0.9, 0.55) if chg >= 0.0 else Color(0.95, 0.45, 0.4)
		var hold: Dictionary = GameState.stocks.get(sid, {})
		modal_body.add_child(_sep())
		var head := _row()
		head.add_child(_h("%s（%s）" % [str(s.get("name", sid)), str(s.get("code", ""))], 14))
		var pr := _h("%.1f 便士  %+.1f%%" % [Finance.price(sid), chg], 14, col)
		pr.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		head.add_child(pr)
		modal_body.add_child(head)
		modal_body.add_child(_h("持有 %d 股 ｜ 成本 %d ｜ %s" % [int(hold.get("shares", 0)),
			int(hold.get("cost", 0)), str(s.get("desc", ""))], 12, UITheme.C_TEXT_DIM))
		var row := _row()
		for n in [10, 50]:
			row.add_child(_btn("买入 %d" % n, func(): var r := Finance.buy_stock(sid, n); world.notify(str(r.get("message", "已买入。")), "trade"); _refresh_panel()))
			row.add_child(_btn("卖出 %d" % n, func(): var r := Finance.sell_stock(sid, n); world.notify(str(r.get("message", "已卖出。")), "trade"); _refresh_panel()))
		modal_body.add_child(row)


func _build_auction() -> void:
	Finance.ensure_state()
	var lots := Finance.auction_state()
	var day := WorldClock.day_index()
	modal_body.add_child(_h("便士 %d ｜ 共 %d 件拍品 ｜ 每 %d 天一轮" % [GameState.money, lots.size(), Finance.AUCTION_CYCLE], 14, UITheme.C_GOLD))
	modal_body.add_child(_h("场内买家会自己出价，也会压你的价；一口价能立刻拿走，但要多付八成。每轮结束自动重新开拍。", 12, UITheme.C_TEXT_DIM))
	for lot in lots:
		var lid := str(lot.get("id", ""))
		modal_body.add_child(_sep())
		modal_body.add_child(_h("%s ｜ %s" % [str(lot.get("name", lid)), str(lot.get("house", ""))], 15, UITheme.C_GOLD))
		modal_body.add_child(_h(str(lot.get("desc", "")), 12, UITheme.C_TEXT_DIM))
		var leader := "无人出价"
		if str(lot.get("bidder", "")) == "player":
			leader = "你领先"
		elif str(lot.get("bidder", "")) == "rival":
			leader = "%s 领先" % str(lot.get("bidder_name", "场内买家"))
		modal_body.add_child(_h("起拍 %d ｜ 当前 %d ｜ %s ｜ 还有 %d 天（第 %d 天落槌）" % [
			int(lot.get("base", 0)), int(lot.get("current", 0)), leader,
			int(lot.get("days_left", 0)), int(lot.get("ends", 0))], 12))
		modal_body.add_child(_h("主要对手：%s（心理价位约 %d）" % [str(lot.get("rival", "")), int(lot.get("rival_max", 0))], 11, UITheme.C_TEXT_DIM))
		var hist: Array = lot.get("history", [])
		for k in range(maxi(0, hist.size() - 4), hist.size()):
			modal_body.add_child(_h("· %s" % str(hist[k]), 11, UITheme.C_TEXT_DIM))
		var row := _row()
		if bool(lot.get("sold", false)):
			row.add_child(_h("已成交", 13, UITheme.C_GOLD))
		else:
			var min_bid := int(lot.get("current", 0)) + maxi(5, int(float(lot.get("base", 100)) * 0.05))
			row.add_child(_btn("出价 %d" % min_bid, func():
				var r := Finance.bid(lid, min_bid)
				world.notify(str(r.get("message", "")), "trade")
				_refresh_panel()))
			row.add_child(_btn("一口价 %d" % int(lot.get("buyout", 0)), func():
				var r := Finance.buyout(lid)
				world.notify("拍下成功。" if bool(r.get("ok", false)) else str(r.get("message", "失败。")), "trade")
				_refresh_panel()))
		modal_body.add_child(row)
	# 寄售
	modal_body.add_child(_sep())
	modal_body.add_child(_h("寄售（成交扣一成佣金，流拍原物退回）", 15, UITheme.C_GOLD))
	var cons := Finance.consign_state()
	for c in cons:
		var cid := str(c.get("id", ""))
		var crow := _row()
		crow.add_child(_h("%s ×%d ｜ 起拍 %d ｜ 当前 %d ｜ 还有 %d 天" % [
			str(c.get("name", "")), int(c.get("count", 1)), int(c.get("base", 0)),
			int(c.get("bid", 0)), maxi(0, int(c.get("ends", 0)) - day)], 12))
		if int(c.get("bid", 0)) <= 0:
			crow.add_child(_btn("撤回", func(x = cid):
				world.notify(str(Finance.cancel_consign(x).get("message", "")), "trade")
				_refresh_panel()))
		modal_body.add_child(crow)
	if cons.is_empty():
		modal_body.add_child(_h("你还没有寄售任何东西。", 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_h("可寄售的物品", 13, UITheme.C_GOLD))
	for slot in GameState.inventory.list():
		var iid := str(slot.get("id", ""))
		var it: Dictionary = GameData.item(iid)
		if str(it.get("category", "")) in ["quest", "uniqueness", "potion"]:
			continue
		var r2 := _row()
		var nm := _h("%s ×%d" % [str(it.get("name", iid)), int(slot.get("count", 1))], 12)
		nm.custom_minimum_size = Vector2(230, 0)
		r2.add_child(nm)
		r2.add_child(_h("起拍 %d" % maxi(20, int(round(Economy.buy_price(iid) * 0.9))), 12, UITheme.C_GOLD))
		r2.add_child(_btn("寄售 1 件", func(x = iid):
			world.notify(str(Finance.consign(x, 1).get("message", "")), "trade")
			_refresh_panel()))
		modal_body.add_child(r2)


func _build_travel() -> void:
	if TransitSystem.is_in_transit():
		modal_body.add_child(_h("你正在旅途中：%s → %s（%s）。请回到车厢里继续乘坐。" % [
			str(TransitSystem.active_journey.get("from_name", "")), str(TransitSystem.active_journey.get("to_name", "")),
			str(TransitSystem.active_journey.get("mode_label", ""))], 13, UITheme.C_GOLD))
		return
	var cur_mid := TransitSystem.current_station_map(world)
	var cur_name := str(GameData.fixed_maps.get(cur_mid, {}).get("name", world.zone_name))
	modal_body.add_child(_h("出发站：%s ｜ 票价含途中简餐（长途不会把你饿死在车里）" % cur_name, 12, UITheme.C_GOLD))
	modal_body.add_child(_h("普通交通不再瞬移：点「购票登车」后会真实走进车厢/船舱——在座位上休息、看窗外风景、找乘务员买茶或听乘客聊天。车到终点站鸣笛后，从车门或顶部按钮下车。", 11, UITheme.C_TEXT_DIM))
	var opts := TransitSystem.travel_options(str(GameState.zone_region), world)
	if opts.is_empty():
		modal_body.add_child(_h("当前身处秘境、灵界或荒野郊外，没有公共马车与火车班次。请回到城镇或港口车站。", 12, Color(0.95, 0.7, 0.4)))
	for mk_pair in [["carriage", "一、城内与短途出租马车（也可自己走）"], ["train", "二、蒸汽列车与国际联运火车"], ["ship", "三、蒸汽轮船与远洋航线"]]:
		var group_items: Array = []
		for o in opts:
			if str(o.get("mode_kind", "")) == str(mk_pair[0]):
				group_items.append(o)
		if group_items.is_empty():
			continue
		modal_body.add_child(_sep())
		modal_body.add_child(_h(str(mk_pair[1]), 14, UITheme.C_GOLD))
		for o in group_items:
			var box := PanelContainer.new()
			box.add_theme_stylebox_override("panel", _panel_style())
			var vb := VBoxContainer.new()
			vb.add_theme_constant_override("separation", 4)
			box.add_child(vb)
			vb.add_child(_h("%s  →  %s  ［%s］" % [str(o.get("from_name", cur_name)), str(o.get("name", "")), str(o.get("mode", ""))], 13))
			vb.add_child(_h("旅程约 %.1f 小时 ｜ 票价 %s ｜ 发车点：%s" % [float(o.get("hours", 1.0)),
				TransitSystem.fare_money_text(int(o.get("cost", 0))), str(o.get("station_note", "站台"))], 11, UITheme.C_TEXT_DIM))
			var r := _row()
			r.add_child(_h("车程里窗外景色持续移动，途中会遇见一些人和事。", 11, UITheme.C_TEXT_DIM))
			r.add_child(_btn("购票登车（%s）" % TransitSystem.fare_money_text(int(o.get("cost", 0))), func(oo = o):
				var res := Finance.travel(str(oo.get("id", "")), world)
				if bool(res.get("ok", false)):
					close_panel()
				else:
					world.notify(str(res.get("message", "无法启程")), "warn")))
			vb.add_child(r)
			modal_body.add_child(box)


func _build_party() -> void:
	CompanionSystem.ensure_state()
	modal_body.add_child(_h("队伍 %d / %d ｜ 便士 %d" % [GameState.party.size(), CompanionSystem.MAX_ACTIVE, GameState.money], 14, UITheme.C_GOLD))
	modal_body.add_child(_h("随行同伴会跟随你战斗、自动使用本途径技能；倒下后会在片刻后自行归队。好感影响切磋与赠礼的回报。", 12, UITheme.C_TEXT_DIM))
	var orow := _row()
	orow.add_child(_h("战术指令：", 13, UITheme.C_GOLD))
	for pair in [["follow", "跟随"], ["focus", "集火"], ["hold", "固守"], ["retreat", "撤退"]]:
		var oid := str(pair[0])
		var b := _btn(str(pair[1]), func():
			CompanionSystem.set_order(oid)
			world.notify("同伴指令：%s" % CompanionSystem.order_name(), "social")
			_refresh_panel())
		orow.add_child(b)
	modal_body.add_child(orow)
	for c in CompanionSystem.all():
		var cid := str(c.get("id", ""))
		var st := CompanionSystem.state(cid)
		var rec := bool(st.get("recruited", false))
		var active := cid in GameState.party
		modal_body.add_child(_sep())
		var head := _row()
		var tx := Art.actor_texture(str(c.get("portrait", "npc_female")))
		if tx != null:
			var tr := TextureRect.new()
			tr.texture = tx
			tr.custom_minimum_size = Vector2(52, 86)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			head.add_child(tr)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var nm := "%s ｜ %s" % [str(c.get("name", cid)), str(c.get("role", ""))]
		if active:
			nm += "  【随行】"
		info.add_child(_h(nm, 14, UITheme.C_GOLD if active else UITheme.C_TEXT))
		info.add_child(_h("序列 %d ｜ 生命 %d ｜ 攻击 %d ｜ 好感 %d（%s）" % [int(c.get("seq", 10)),
			int(c.get("hp", 100)), int(c.get("atk", 10)), CompanionSystem.affinity(cid),
			CompanionSystem.affinity_title(cid)], 12, UITheme.C_TEXT_DIM))
		info.add_child(_h(str(c.get("desc", "")), 12))
		head.add_child(info)
		modal_body.add_child(head)
		var row := _row()
		if not rec:
			row.add_child(_btn("招募（%d 便士）" % int(c.get("hire", 100)), func():
				var r := CompanionSystem.recruit(cid)
				world.notify(str(r.get("message", "")), "social")
				world.sync_party()
				_refresh_panel()))
		else:
			row.add_child(_btn("留在驻地" if active else "随行", func():
				var r := CompanionSystem.toggle_active(cid)
				world.notify(str(r.get("message", "")), "social")
				world.sync_party()
				_refresh_panel()))
			var gift_id := ""
			for g in c.get("likes", []):
				if GameState.has_item(str(g), 1):
					gift_id = str(g)
					break
			if gift_id != "":
				row.add_child(_btn("赠礼：%s" % str(GameData.item(gift_id).get("name", gift_id)), func():
					var r := CompanionSystem.gift(cid, gift_id)
					world.notify(str(r.get("message", "")), "social")
					_refresh_panel()))
			row.add_child(_btn("进入切磋场", func():
				world.enter_action("spar", {"companion": cid})
				close_panel()))
		modal_body.add_child(row)


# ------------------------------------------------------------------ 世界

func _build_world() -> void:
	modal_body.add_child(_h("地区状态", 16, UITheme.C_GOLD))
	for rid in WorldSim.regions.keys():
		var st: Dictionary = WorldSim.regions[rid]
		modal_body.add_child(_h("%s ｜ 繁荣 %d ｜ 治安 %d ｜ 紧张 %d ｜ 动荡 %d" % [
			str(st.get("name", rid)), clampi(int(st.get("prosperity", 0)), 0, 100),
			clampi(int(st.get("security", 0)), 0, 100), clampi(int(st.get("tension", 0)), 0, 100),
			clampi(int(st.get("unrest", 0)), 0, 100)], 12))
	modal_body.add_child(_sep())
	modal_body.add_child(_h("势力", 16, UITheme.C_GOLD))
	for fid in WorldSim.factions.keys():
		var f: Dictionary = WorldSim.factions[fid]
		modal_body.add_child(_h("%s ｜ 影响力 %.0f ｜ 动向：%s ｜ 你的声望 %.0f" % [
			str(f.get("name", fid)), float(f.get("power", 0)), str(f.get("last_move", "—")),
			GameState.reputation(fid)], 12))
	modal_body.add_child(_sep())
	modal_body.add_child(_h("正在发生", 16, UITheme.C_GOLD))
	if WorldSim.active_events.is_empty():
		modal_body.add_child(_h("暂时风平浪静。", 12, UITheme.C_TEXT_DIM))
	for e in WorldSim.active_events:
		modal_body.add_child(_h("· %s（%s）— %s" % [str(e.get("name", "")),
			str(WorldSim.region_state(str(e.get("region", ""))).get("name", "")), str(e.get("desc", ""))], 12))
	modal_body.add_child(_sep())
	modal_body.add_child(_h("编年史", 16, UITheme.C_GOLD))
	for h in WorldSim.recent_history(12):
		modal_body.add_child(_h("第 %d 天：%s" % [int(h.get("day", 0)), str(h.get("text", ""))], 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_sep())
	var sysrow := _row()
	sysrow.add_child(_btn("神系 · 源质 · 弑神", func(): open_panel("divinity")))
	sysrow.add_child(_btn("邪神组织 · 祭坛", func(): open_panel("cults")))
	sysrow.add_child(_btn("组织聚会 · 线人", func(): open_panel("gatherings")))
	modal_body.add_child(sysrow)


# ------------------------------------------------------------------ 神明

func show_boon_choice(choices: Array, depth: int) -> void:
	_boon_choices = choices
	_boon_depth = depth
	open_panel("boon")


func _build_boon() -> void:
	modal_title.text = "第 %d 层 · 选择祝福" % _boon_depth
	modal_body.add_child(_h("看守者倒下，遗迹把三种可能塞进你手里。只能选一个，它会一直生效到这一轮结束。", 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_h("当前：%s" % RogueBoon.summary(), 12, UITheme.C_GOLD))
	modal_body.add_child(_sep())
	for b in _boon_choices:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _panel_style())
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 5)
		card.add_child(v)
		var rarity := int(b.get("rarity", 1))
		var col := UITheme.C_TEXT
		var tag := "常见"
		if rarity == 2:
			col = Color(0.62, 0.78, 0.95)
			tag = "稀有"
		elif rarity == 3:
			col = Color(0.95, 0.75, 0.35)
			tag = "传说"
		v.add_child(_h("%s ｜ %s" % [str(b.get("name", "")), tag], 17, col))
		v.add_child(_h(str(b.get("desc", "")), 13, UITheme.C_TEXT))
		var bbtn := _btn("拿走它", func(x = str(b.get("id", ""))): _choose_boon(x))
		bbtn.custom_minimum_size = Vector2(0, 40)
		v.add_child(bbtn)
		modal_body.add_child(card)
	modal_body.add_child(_h("选择后立刻进入下一层。祝福只在本次遗迹探索中有效。", 11, UITheme.C_TEXT_DIM))


func _choose_boon(id: String) -> void:
	var b := RogueBoon.apply(id)
	if b.is_empty():
		return
	_boon_choices.clear()
	modal.visible = false
	current_panel = ""
	world.notify("你吞下了「%s」的力量：%s" % [str(b.get("name", id)), str(b.get("desc", ""))], "mystic")
	world.continue_roguelike()


func _build_cults() -> void:
	CultSystem.ensure_state()
	modal_body.add_child(_btn("查看官方 19 个隐秘组织全录 →", func(): open_panel("secret_orgs")))
	modal_body.add_child(_h("邪神不是背景板。每个组织都在按天推进仪式、扩张影响；放着不管，仪式会完成，地区会失控。", 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_h("突袭祭坛需要 3 份「邪教仪式线索」。线索从邪教徒、狂信徒与秘密 keeper 的尸体上掉落。", 12, UITheme.C_GOLD))
	var clue := CultSystem.clue_count()
	modal_body.add_child(_h("当前线索：%d / 3 ｜ 已突袭：%d 次" % [clue, int(GameState.stats_counters.get("cult_raids", 0))], 13, UITheme.C_TEXT))
	modal_body.add_child(_sep())
	for c in CultSystem.all():
		var cid := str(c.get("id", ""))
		var st := CultSystem.state(cid)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _panel_style())
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		card.add_child(v)
		var col: Array = c.get("color", [0.6, 0.2, 0.2])
		var title := _h("%s ｜ 侍奉 %s" % [str(c.get("name", cid)), str(c.get("deity", ""))], 16, Color(float(col[0]), float(col[1]), float(col[2])))
		v.add_child(title)
		v.add_child(_h("「%s」 ｜ %s" % [str(c.get("doctrine", "")), str(c.get("desc", ""))], 11, UITheme.C_TEXT_DIM))
		v.add_child(_h("阶段：%s ｜ 影响力 %.0f / 100 ｜ 已完成仪式 %d 次" % [
			CultSystem.ritual_stage(cid), float(st.get("influence", 0.0)), int(st.get("completed", 0))], 12, UITheme.C_TEXT))
		v.add_child(_h("仪式进度：%s（%.0f / 100）" % [str(c.get("ritual", "")), float(st.get("ritual", 0.0))], 11, UITheme.C_TEXT_DIM))
		v.add_child(_cult_bar(float(st.get("ritual", 0.0)), 100.0, Color(float(col[0]), float(col[1]), float(col[2]))))
		v.add_child(_h(CultSystem.threat_text(cid), 11, Color(0.86, 0.62, 0.42)))
		var row := _row()
		var b := _btn("突袭祭坛（3 线索）", func(x = cid): _raid_cult(x))
		b.disabled = clue < 3 or not CultSystem.active_cult_id().is_empty()
		row.add_child(b)
		row.add_child(_h("据点：%s ｜ 首领：%s" % [str(c.get("stronghold", "")), "活跃" if bool(st.get("leader_alive", true)) else "已击杀（会重新推举）"], 11, UITheme.C_TEXT_DIM))
		v.add_child(row)
		modal_body.add_child(card)
	modal_body.add_child(_sep())
	modal_body.add_child(_h("祭坛里的大主教会随该组织完成的仪式次数变强。砸毁祭坛会让仪式倒退 55 点、影响力下降 24 点。", 11, UITheme.C_TEXT_DIM))


func _cult_bar(value: float, max_value: float, color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = max_value
	bar.value = clampf(value, 0.0, max_value)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.12, 0.11, 0.12, 0.9)
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = color
	fg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar


func _raid_cult(id: String) -> void:
	if CultSystem.raid(id, world):
		close_panel()
	else:
		open_panel("cults")


func _build_deities() -> void:
	modal_body.add_child(_h("祈祷会获得三日恩赐，并让祂记住你的名字。神明偶尔会回望——那不是祝福。", 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_h("当前神恩：%s ｜ 已见神迹：%d 次" % [DeitySystem.blessing_line(), DeitySystem.vision_count()], 12, UITheme.C_GOLD))
	modal_body.add_child(_sep())
	for g in DeitySystem.all():
		var gid := str(g.get("id", ""))
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _panel_style())
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		card.add_child(h)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(86, 106)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = Art.deity_texture(gid)
		h.add_child(icon)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 2)
		h.add_child(v)
		v.add_child(_h("%s ｜ %s" % [str(g.get("name", gid)), str(g.get("title", ""))], 15, UITheme.C_GOLD))
		v.add_child(_h("领域：%s ｜ 教会：%s" % [str(g.get("domain", "")), str(g.get("church", ""))], 11, UITheme.C_TEXT_DIM))
		v.add_child(_h("恩赐：" + str(g.get("boon_desc", "")), 11, UITheme.C_GOOD))
		v.add_child(_h("风险：" + str(g.get("danger", "")), 11, Color(0.82, 0.52, 0.46)))
		var foot := _row()
		foot.add_child(_h("好感 %d ｜ 注视概率 %.0f%%" % [DeitySystem.favor(gid), DeitySystem.vision_chance(gid) * 100.0], 11, UITheme.C_TEXT_DIM))
		var pray_btn := _btn("祈祷（10 灵性）", func(x = gid): _pray(x))
		pray_btn.disabled = not bool(DeitySystem.can_pray(gid).get("ok", false))
		foot.add_child(pray_btn)
		v.add_child(foot)
		modal_body.add_child(card)
	modal_body.add_child(_sep())
	modal_body.add_child(_h("提示：直视神明几乎必死。死亡会消耗复活次数；次数耗尽，存档会被删除。", 11, Color(0.85, 0.5, 0.45)))
	modal_body.add_child(_h("在教堂面板里也能进入这里。祈祷每天对同一位神明只能进行一次。", 11, UITheme.C_TEXT_DIM))


func _build_characteristics() -> void:
	modal_body.add_child(_h("非凡特性不灭、守恒、聚合。杀死的非凡者不会真正消失，祂的特性只是换了主人。", 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_h(CharacteristicSystem.summary_line(), 14, UITheme.C_GOLD))
	if CharacteristicSystem.pressure() >= 12:
		modal_body.add_child(_h("聚合压力已高：同途径的非凡者会主动找上门。去教堂释放特性可以降低压力。", 12, Color(0.9, 0.65, 0.35)))
	modal_body.add_child(_sep())
	var held: Dictionary = GameState.flags.get("characteristics", {})
	if held.is_empty():
		modal_body.add_child(_h("你还没有抽走任何特性。杀死非凡者后，它们会进入这里。", 12, UITheme.C_TEXT_DIM))
		return
	for k in held.keys():
		var n := int(held[k])
		if n <= 0:
			continue
		var parts := str(k).split(":")
		if parts.size() != 2:
			continue
		var pid := str(parts[0])
		var tier := int(parts[1])
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _panel_style())
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		card.add_child(v)
		v.add_child(_h("%s · 序列 %d" % [str(GameData.pathway(pid).get("name", pid)), tier], 14, UITheme.C_GOLD))
		v.add_child(_h("持有 %d 份 ｜ 该档剩余 %d / %d" % [n, CharacteristicSystem.available(pid, tier), CharacteristicSystem.max_pool(pid, tier)], 11, UITheme.C_TEXT_DIM))
		var row := _row()
		row.add_child(_btn("交给教堂（+8 贡献）", func(x = pid, t = tier): _release_char(x, t, 1)))
		row.add_child(_btn("吸收一份", func(x = pid, t = tier): _absorb_char(x, t)))
		v.add_child(row)
		modal_body.add_child(card)


func _release_char(pid: String, tier: int, n: int) -> void:
	var r := CharacteristicSystem.release(pid, tier, n)
	world.notify(str(r.get("message", "")), "good" if bool(r.get("ok", false)) else "warn")
	open_panel("characteristics")


func _absorb_char(pid: String, tier: int) -> void:
	var r := CharacteristicSystem.absorb(pid, tier, 1)
	world.notify(str(r.get("message", "")), "mystic" if bool(r.get("ok", false)) else "warn")
	open_panel("characteristics")


func _build_divinity() -> void:
	modal_body.add_child(_h("七位正神、四位邪神、十一位外神，以及九大源质都在这里。觐见需要 3 枚神性碎片，凝聚源质需要 2 枚。", 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_h(DivinitySystem.status_line(), 13, UITheme.C_GOLD))
	modal_body.add_child(_h("击杀死神后，祂的权柄与唯一性归你，神位空悬；源质则留下永久印记。", 11, UITheme.C_TEXT_DIM))
	modal_body.add_child(_sep())
	for rank in ["true", "evil", "outer"]:
		var gods := DivinitySystem.by_rank(rank)
		if gods.is_empty():
			continue
		modal_body.add_child(_h(DivinitySystem.rank_name(rank), 16, UITheme.C_GOLD))
		for g in gods:
			_divinity_god_card(g)
	modal_body.add_child(_sep())
	modal_body.add_child(_h("九大源质", 16, UITheme.C_GOLD))
	modal_body.add_child(_h("源质不是地方，是规则本身。凝聚一枚印记，你会得到永久的权柄，也会被旧日记住。", 11, UITheme.C_TEXT_DIM))
	for s in DivinitySystem.all_sefirah():
		_divinity_source_card(s)
	modal_body.add_child(_sep())
	modal_body.add_child(_h("神性碎片可从首领身上取得。神战与源质战都在神国内进行，死亡即失败，碎片不退。", 11, UITheme.C_TEXT_DIM))


func _divinity_god_card(g: Dictionary) -> void:
	var gid := str(g.get("id", ""))
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style())
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	card.add_child(h)
	var tex := Art.deity_texture(gid)
	if tex != null:
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(84, 104)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = tex
		h.add_child(icon)
	else:
		var ph := PanelContainer.new()
		ph.custom_minimum_size = Vector2(84, 104)
		var st := StyleBoxFlat.new()
		var col: Array = g.get("color", [0.4, 0.36, 0.5])
		st.bg_color = Color(float(col[0]), float(col[1]), float(col[2]), 0.55)
		st.set_corner_radius_all(6)
		ph.add_theme_stylebox_override("panel", st)
		var initial := Label.new()
		initial.text = str(g.get("name", "?")).substr(0, 1)
		initial.add_theme_font_size_override("font_size", 34)
		initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ph.add_child(initial)
		h.add_child(ph)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	h.add_child(v)
	v.add_child(_h("%s ｜ %s" % [str(g.get("name", gid)), str(g.get("title", ""))], 15, UITheme.C_GOLD))
	var names: Array = []
	for pid in g.get("pathways", []):
		names.append(str(GameData.pathway(str(pid)).get("name", pid)))
	v.add_child(_h("途径：%s ｜ 神国：%s" % [", ".join(names), str(g.get("domain_name", "未知"))], 11, UITheme.C_TEXT_DIM))
	v.add_child(_h(str(g.get("desc", "")), 11, UITheme.C_TEXT))
	if DivinitySystem.is_slain(gid):
		v.add_child(_h("已陨落 · 神位空悬" + ("（你已取代祂）" if str(GameState.flags.get("apotheosis_id", "")) == gid else ""), 12, Color(0.9, 0.75, 0.45)))
	else:
		var check := DivinitySystem.can_challenge(gid)
		var ok := bool(check.get("ok", false))
		if ok:
			v.add_child(_h("条件满足：可觐见并夺取神位（消耗 3 神性碎片）", 11, UITheme.C_GOOD))
		else:
			var reasons: Array = check.get("reasons", [])
			v.add_child(_h("尚不可觐见：" + ("；".join(reasons) if not reasons.is_empty() else "未知"), 10, Color(0.82, 0.55, 0.45)))
		var foot := _row()
		var btn := _btn("觐见 · 弑神", func(x = gid): _challenge_god(x))
		btn.disabled = not ok
		foot.add_child(btn)
		v.add_child(foot)
	modal_body.add_child(card)


func _divinity_source_card(s: Dictionary) -> void:
	var sid := str(s.get("id", ""))
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	card.add_child(v)
	var img_path := "res://assets/art/ui/sefirah_%s.jpg" % sid
	if ResourceLoader.exists(img_path):
		var im := TextureRect.new()
		im.texture = load(img_path) as Texture2D
		im.custom_minimum_size = Vector2(0, 120)
		im.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		im.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		v.add_child(im)
	v.add_child(_h("%s ｜ 旧日：%s" % [str(s.get("name", sid)), str(s.get("old_one", "未知"))], 14, UITheme.C_GOLD))
	v.add_child(_h(str(s.get("desc", "")), 11, UITheme.C_TEXT_DIM))
	var sk_def: Dictionary = DivinitySystem.source_skill_def(sid)
	if not sk_def.is_empty():
		v.add_child(_h("凝聚后获得：权柄技能「源质·%s」 ｜ 专属被动：%s" % [str(sk_def.get("name", "")), str(s.get("boon", ""))], 11, Color(0.58, 0.86, 0.95)))
	v.add_child(_h("守卫：%s ｜ 恩惠：%s" % [str(s.get("guardian", "—")), str(s.get("boon", "—"))], 11, UITheme.C_TEXT))
	var owned: bool = bool(GameState.flags.get("sefirah_claimed", {}).get(sid, false))
	if owned:
		v.add_child(_h("印记已凝聚。", 12, UITheme.C_GOOD))
	else:
		var check := DivinitySystem.can_attune_source(sid)
		var ok := bool(check.get("ok", false))
		if not ok:
			var reasons: Array = check.get("reasons", [])
			v.add_child(_h("尚不可凝聚：" + ("；".join(reasons) if not reasons.is_empty() else "未知"), 10, Color(0.82, 0.55, 0.45)))
		var btn := _btn("进入源质（2 碎片）", func(x = sid): _challenge_source(x))
		btn.disabled = not ok
		v.add_child(btn)
	modal_body.add_child(card)


func _challenge_god(gid: String) -> void:
	var r := DivinitySystem.challenge(gid, world)
	if not bool(r.get("ok", false)):
		world.notify(str(r.get("message", "神国没有回应。")), "warn")
		return
	close_panel()


func _challenge_source(sid: String) -> void:
	var r := DivinitySystem.challenge_source(sid, world)
	if not bool(r.get("ok", false)):
		world.notify(str(r.get("message", "源质没有回应。")), "warn")
		return
	close_panel()


func _pray(god_id: String) -> void:
	var r := DeitySystem.pray(god_id)
	if not bool(r.get("ok", false)):
		world.notify(str(r.get("message", "祈祷没有回应。")), "warn")
		return
	EventBus.notify(str(r.get("message", "祈祷被听见了。")), "mystic")
	if bool(r.get("vision", false)):
		close_panel()
		show_divine_vision(r.get("god", {}))
	else:
		open_panel("deities")


var _vision_overlay: Control
var _vision_god_id: String = ""


func show_divine_vision(god: Dictionary) -> void:
	if _vision_overlay and is_instance_valid(_vision_overlay):
		_vision_overlay.queue_free()
	_vision_god_id = str(god.get("id", ""))
	var vision_layer := CanvasLayer.new()
	vision_layer.layer = 120
	root.add_child(vision_layer)
	_vision_overlay = Control.new()
	_vision_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vision_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	vision_layer.add_child(_vision_overlay)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.005, 0.005, 0.012, 1.0)
	_vision_overlay.add_child(bg)
	var tex := TextureRect.new()
	tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tex.texture = Art.deity_texture(_vision_god_id)
	tex.modulate = Color(0.82, 0.82, 0.9, 0.9)
	_vision_overlay.add_child(tex)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.01, 0.01, 0.02, 0.34)
	_vision_overlay.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vision_overlay.add_child(center)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(620, 0)
	v.add_theme_constant_override("separation", 10)
	center.add_child(v)
	var t := Label.new()
	t.text = str(god.get("name", "祂"))
	t.add_theme_font_size_override("font_size", 46)
	t.add_theme_color_override("font_color", Color(0.92, 0.84, 0.66))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sub := Label.new()
	sub.text = str(god.get("title", "")) + " ｜ " + str(god.get("domain", ""))
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", Color(0.64, 0.58, 0.48))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var desc := Label.new()
	desc.text = str(god.get("desc", ""))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 13)
	desc.add_theme_color_override("font_color", Color(0.8, 0.78, 0.72))
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(desc)
	var warn := Label.new()
	warn.text = "你看见了不该被凡人看见的东西。理智正在被抽走。"
	warn.add_theme_font_size_override("font_size", 12)
	warn.add_theme_color_override("font_color", Color(0.9, 0.42, 0.34))
	warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(warn)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)
	var close_btn := _btn("闭眼低头（理智 -48）", func(): _resolve_vision(false))
	close_btn.custom_minimum_size = Vector2(220, 42)
	close_btn.add_theme_color_override("font_color", Color(0.94, 0.90, 0.80))
	close_btn.add_theme_stylebox_override("normal", UITheme.style(Color(0.10, 0.09, 0.075, 0.98), Color(0.55, 0.46, 0.30), 1, 3))
	close_btn.add_theme_stylebox_override("hover", UITheme.style(Color(0.16, 0.14, 0.11, 1.0), Color(0.78, 0.65, 0.40), 1, 3))
	row.add_child(close_btn)
	var stare := _btn("直视祂（几乎必死）", func(): _resolve_vision(true))
	stare.custom_minimum_size = Vector2(220, 42)
	stare.add_theme_color_override("font_color", Color(1.0, 0.62, 0.52))
	stare.add_theme_stylebox_override("normal", UITheme.style(Color(0.13, 0.045, 0.04, 0.98), Color(0.66, 0.22, 0.18), 1, 3))
	stare.add_theme_stylebox_override("hover", UITheme.style(Color(0.22, 0.06, 0.05, 1.0), Color(0.92, 0.34, 0.26), 1, 3))
	row.add_child(stare)
	if world:
		world.paused = true


func _resolve_vision(stare: bool) -> void:
	if _vision_god_id == "":
		return
	var gid := _vision_god_id
	_vision_god_id = ""
	var r := DeitySystem.resolve_vision(gid, stare, world)
	if _vision_overlay and is_instance_valid(_vision_overlay):
		_vision_overlay.queue_free()
		_vision_overlay = null
	if world:
		world.paused = false
	if bool(r.get("died", false)):
		close_panel()
	else:
		open_panel("deities")


# ------------------------------------------------------------------ 新手引导

var _tutorial_card: PanelContainer
var _tutorial_label: Label
var _tut_step: int = -1
var _tut_start: Vector2
var _tut_tick: float = 0.0

const TUTORIAL_LINES := [
	"① 移动：左下摇杆（或 WASD）先走几步。城市街道与教堂是安全的，不会有怪秒你。",
	"② 交互：靠近门口、柜台、NPC 或红色「凶兆」线索点，点「交互」/ E 进入室内或剧情。",
	"③ 战斗与技能：左键/「攻击」普攻；下方 1-5 是主动技能，点上方「技能组 ▶」翻页查看更多技能。",
	"④ 任务与导引：点「任务」/ J，里面写着每一步去哪里做；完成后直接点「领取奖励」。",
	"⑤ 消化与变强：扮演与探索提升魔药消化度——消化越高，当前序列技能威力、范围越强、冷却越短。",
	"⑥ 安全与刷野：固定城市/教堂不刷野；红色凶兆由你选「拉入梦境 / 拉入异空间 / 原地迎战」。",
	"⑦ 去随机荒野刷怪：地图 M 里点「出城」，郊外刷野强度可选和平/稀疏/标准/猎潮。教堂附近绝对安全。",
]


func _build_tutorial() -> void:
	_tutorial_card = PanelContainer.new()
	_tutorial_card.position = Vector2(14, 152)
	_tutorial_card.custom_minimum_size = Vector2(360, 0)
	_tutorial_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_tutorial_card.visible = false
	hud_root.add_child(_tutorial_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_tutorial_card.add_child(v)
	var top := _row()
	var title := _h("新手引导", 12, UITheme.C_GOLD)
	top.add_child(title)
	var next_b := _btn("下一条", func():
		if _tut_step >= 0:
			_tut_step += 1
			if _tut_step >= TUTORIAL_LINES.size():
				_finish_tutorial()
			else:
				_refresh_tutorial())
	top.add_child(next_b)
	var skip := _btn("关闭引导", func(): _finish_tutorial())
	top.add_child(skip)
	v.add_child(top)
	_tutorial_label = _h("", 12, UITheme.C_TEXT)
	_tutorial_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_tutorial_label)


func begin_tutorial() -> void:
	if bool(GameState.flags.get("tutorial_done", false)):
		return
	_tut_step = 0
	_tut_tick = 0.0
	if world and is_instance_valid(world.player):
		_tut_start = world.player.position
	_refresh_tutorial()


func _refresh_tutorial() -> void:
	if _tutorial_card == null:
		return
	if _tut_step < 0 or _tut_step >= TUTORIAL_LINES.size():
		_tutorial_card.visible = false
		return
	_tutorial_label.text = TUTORIAL_LINES[_tut_step]
	_tutorial_card.visible = modal == null or not modal.visible


func _finish_tutorial() -> void:
	_tut_step = -1
	GameState.flags["tutorial_done"] = true
	if _tutorial_card:
		_tutorial_card.visible = false


func _tick_tutorial(delta: float) -> void:
	if _tut_step < 0:
		return
	_tut_tick -= delta
	if _tut_tick > 0.0:
		return
	_tut_tick = 0.25
	if modal and modal.visible:
		if _tutorial_card:
			_tutorial_card.visible = false
		return
	if _tutorial_card:
		_tutorial_card.visible = true
	var p = world.player if world and is_instance_valid(world.player) else null
	match _tut_step:
		0:
			if p and p.position.distance_to(_tut_start) > 90.0:
				_tut_step += 1
		1:
			if int(GameState.stats_counters.get("tut_interact", 0)) > 0:
				_tut_step += 1
		2:
			if int(GameState.stats_counters.get("tut_attack", 0)) > 0:
				_tut_step += 1
		3:
			if int(GameState.stats_counters.get("tut_quest", 0)) > 0:
				_tut_step += 1
		4:
			if world and p and world.has_method("is_safe_position") and world.is_safe_position(p.position):
				_tut_step += 1
		5:
			_tut_step = 6
		6:
			if world and p and world.mode == "overworld":
				_finish_tutorial()
			return
	_refresh_tutorial()


# ------------------------------------------------------------------ 低血量警示

var _low_hp: Control


func _build_low_hp() -> void:
	_low_hp = Control.new()
	_low_hp.set_anchors_preset(Control.PRESET_FULL_RECT)
	_low_hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_low_hp.visible = false
	hud_root.add_child(_low_hp)
	for side in ["top", "bottom", "left", "right"]:
		var c := ColorRect.new()
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.color = Color(0.55, 0.04, 0.04, 0.0)
		match side:
			"top":
				c.set_anchors_preset(Control.PRESET_TOP_WIDE)
				c.offset_bottom = 88
			"bottom":
				c.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
				c.offset_top = -88
			"left":
				c.set_anchors_preset(Control.PRESET_LEFT_WIDE)
				c.offset_right = 88
			"right":
				c.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
				c.offset_left = -88
		_low_hp.add_child(c)


func _update_low_hp(p) -> void:
	if _low_hp == null:
		return
	var ratio := float(p.hp) / maxf(1.0, float(p.hp_max))
	var low: bool = ratio < 0.3 and not p.is_dead
	_low_hp.visible = low
	if not low:
		return
	var pulse := 0.10 + 0.08 * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 260.0))
	for c in _low_hp.get_children():
		c.color.a = pulse


# ------------------------------------------------------------------ 组织聚会

func open_gather_npc(npc) -> void:
	_gather_npc = npc
	_gather_gid = str(npc.get_meta("gather_id", ""))
	_gather_msg = ""
	var role := str(npc.get_meta("gather_role", "member"))
	if role == "host":
		open_gather_host()
	elif role == "servant":
		open_panel("gather_servant")
	else:
		open_panel("gather_member")


func open_gather_host() -> void:
	_gather_npc = null
	_gather_gid = str(world.active_gathering) if world != null else ""
	_gather_msg = ""
	open_panel("gather_host")


func open_informant(npc) -> void:
	_informant_npc = npc
	open_panel("informant")


func _gather_try_enter(gid: String) -> void:
	if world == null or not world.has_method("enter_gathering"):
		return
	if world.enter_gathering(gid):
		close_panel()


func _build_gatherings() -> void:
	modal_body.add_child(_btn("隐秘组织全录（19 个隐秘势力）→", func(): open_panel("secret_orgs")))
	modal_body.add_child(_h("今天是%s ｜ %s ｜ 你的钱：%d 便士" % [
		WorldClock.weekday_name(), WorldClock.time_string(), GameState.money], 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_h("聚会有固定时间，错过了就要等下一场。暗号与引荐只能从线人那里拿到——先去找人，再来赴约。", 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_sep())
	for d in GatheringSystem.all():
		var gid := str(d.get("id", ""))
		var s: Dictionary = GatheringSystem.st(gid)
		var sefirah := str(d.get("access", "")) == "sefirah"
		var known := bool(s.get("known", false)) or sefirah
		if not known:
			var intro := str(d.get("introducer", ""))
			var inf: Dictionary = GatheringSystem.informant(intro)
			var where := str(GameData.fixed_maps.get(str(d.get("map_id", "")), {}).get("name", "某座城市"))
			modal_body.add_child(_h("？？？——%s有一场你还不知道的聚会。" % where, 14, UITheme.C_TEXT_DIM))
			if not inf.is_empty():
				modal_body.add_child(_h("线人：%s（%s）。去找他买情报。" % [str(inf.get("name", "")), where], 12, UITheme.C_TEXT_DIM))
			modal_body.add_child(_sep())
			continue
		modal_body.add_child(_h(str(d.get("name", gid)), 16, UITheme.C_GOLD))
		modal_body.add_child(_h("%s ｜ %s" % [str(d.get("place", "")), GatheringSystem.session_label(gid)], 12))
		modal_body.add_child(_h("%s%s" % ["【原著】" if bool(d.get("canon", false)) else "【演绎】", str(d.get("desc", ""))], 12, UITheme.C_TEXT_DIM))
		if not sefirah:
			modal_body.add_child(_kv("入场费", "%d 便士 ｜ 层次 %d ｜ 暴露度 %.0f / 60" % [
				int(d.get("fee", 0)), int(d.get("tier", 0)) + 1, GatheringSystem.exposure(gid)]))
			var nd := GatheringSystem.next_session_day(gid)
			var when := "今天" if nd == WorldClock.day_index() else "%d 天后" % (nd - WorldClock.day_index())
			modal_body.add_child(_kv("下一场", "%s（%s）" % [when, GatheringSystem.WEEKDAYS[nd % 7]]))
		var row := _row()
		var acc: Dictionary = GatheringSystem.access_state(gid)
		if sefirah:
			row.add_child(_btn("踏上灰雾", func(g = gid): _gather_try_enter(g)))
		else:
			if str(d.get("access", "")) == "cipher":
				row.add_child(_btn("解读暗号", func(g = gid): _gather_gid = g; _gather_msg = ""; open_panel("gather_cipher")))
			var introducer := str(d.get("introducer", ""))
			if introducer != "":
				row.add_child(_btn("请求引荐", func(g = gid, i = introducer):
					_gather_msg = str(GatheringSystem.ask_intro(i, g).get("message", ""))
					open_panel("gatherings")))
			if bool(acc.get("ok", false)):
				row.add_child(_btn("前往会场", func(g = gid): _gather_try_enter(g)))
			else:
				row.add_child(_h(str(acc.get("reason", "")), 12, Color(0.85, 0.55, 0.45)))
		modal_body.add_child(row)
		modal_body.add_child(_sep())
	if _gather_msg != "":
		modal_body.add_child(_h(_gather_msg, 12, UITheme.C_GOLD))


func _build_gather_cipher() -> void:
	var d: Dictionary = GatheringSystem.def(_gather_gid)
	if d.is_empty():
		modal_body.add_child(_h("没有这场聚会。", 13))
		return
	var c: Dictionary = GatheringSystem.cipher(_gather_gid)
	modal_body.add_child(_h("%s · 第五版" % str(d.get("paper", "报纸")), 16, UITheme.C_GOLD))
	modal_body.add_child(_h(str(c.get("ad", "")), 14))
	modal_body.add_child(_sep())
	modal_body.add_child(_h(str(c.get("rule", "")), 13, UITheme.C_TEXT_DIM))
	modal_body.add_child(_h("选错会白耗 40 分钟并提高暴露度；错三次，今夜的聚会就没了。", 12, Color(0.85, 0.55, 0.45)))
	var opts: Array = c.get("options", [])
	for i in range(opts.size()):
		modal_body.add_child(_btn("敲门：%s" % str(opts[i]), func(idx = i):
			var r: Dictionary = GatheringSystem.solve_cipher(_gather_gid, idx)
			_gather_msg = str(r.get("message", ""))
			open_panel("gather_cipher")))
	if _gather_msg != "":
		modal_body.add_child(_h(_gather_msg, 13, UITheme.C_GOLD))
	var s: Dictionary = GatheringSystem.st(_gather_gid)
	if int(s.get("pass_day", -999)) == WorldClock.day_index():
		var acc: Dictionary = GatheringSystem.access_state(_gather_gid)
		if bool(acc.get("ok", false)):
			modal_body.add_child(_btn("前往会场", func(): _gather_try_enter(_gather_gid)))
		else:
			modal_body.add_child(_h(str(acc.get("reason", "")), 12, Color(0.85, 0.55, 0.45)))
	modal_body.add_child(_btn("返回", func(): open_panel("gatherings")))


func _build_gather_member() -> void:
	if _gather_npc == null or not is_instance_valid(_gather_npc):
		modal_body.add_child(_h("人已经走了。", 13))
		return
	var gid := _gather_gid
	var slot := int(_gather_npc.get_meta("gather_slot", 0))
	var m: Dictionary = GatheringSystem.member(gid, slot)
	if m.is_empty():
		modal_body.add_child(_h("人已经走了。", 13))
		return
	var tarot := str(GatheringSystem.def(gid).get("access", "")) == "sefirah"
	modal_body.add_child(_h("%s%s" % [str(m.get("alias", "")), "" if not tarot else "（%s）" % str(m.get("real", ""))], 18, UITheme.C_GOLD))
	modal_body.add_child(_h("你的钱：%d 便士 ｜ 本场暴露度 %.0f / 60" % [GameState.money, GatheringSystem.exposure(gid)], 12, UITheme.C_TEXT_DIM))
	if _gather_msg != "":
		modal_body.add_child(_h(_gather_msg, 13, UITheme.C_GOLD))
	modal_body.add_child(_sep())
	if tarot:
		var t: Dictionary = m.get("tribute", {})
		var tdesc := "便士 %d" % int(t.get("amount", 0))
		if str(t.get("kind", "")) == "diary":
			tdesc = "《罗塞尔日记（残页）》×%d" % int(t.get("count", 1))
		elif str(t.get("kind", "")) == "item":
			tdesc = "%s ×%d" % [str(GameData.item(str(t.get("id", ""))).get("name", "")), int(t.get("count", 1))]
		var r1 := _row()
		r1.add_child(_h("献祭：%s" % tdesc, 13))
		if bool(m.get("tribute_claimed", false)):
			r1.add_child(_h("已收下", 12, UITheme.C_TEXT_DIM))
		else:
			r1.add_child(_btn("收下", func():
				_gather_msg = str(GatheringSystem.claim_tribute(gid, slot).get("message", ""))
				open_panel("gather_member")))
		modal_body.add_child(r1)
		var wish := str(m.get("wish", ""))
		var r2 := _row()
		r2.add_child(_h("祈求：%s（回赠 %d 便士）" % [str(GameData.item(wish).get("name", wish)), int(m.get("reward", 0))], 13))
		if bool(m.get("wish_done", false)):
			r2.add_child(_h("已赐予", 12, UITheme.C_TEXT_DIM))
		else:
			r2.add_child(_btn("赐予", func():
				_gather_msg = str(GatheringSystem.grant_wish(gid, slot).get("message", ""))
				open_panel("gather_member")))
		modal_body.add_child(r2)
		modal_body.add_child(_btn("离开", close_panel))
		return
	if bool(m.get("refuse", false)):
		modal_body.add_child(_h("对方不想再和你说话。", 13, Color(0.85, 0.55, 0.45)))
		modal_body.add_child(_btn("离开", close_panel))
		return
	modal_body.add_child(_h("出售", 15, UITheme.C_GOLD))
	var offers: Array = m.get("offers", [])
	for i in range(offers.size()):
		var o: Dictionary = offers[i]
		var h := _row()
		var label := "%s%s ×%d" % ["" if str(o.get("kind", "")) != "recipe" else "【配方】", str(o.get("name", "")), int(o.get("count", 1))]
		var nm := _h(label, 13)
		nm.custom_minimum_size = Vector2(260, 0)
		h.add_child(nm)
		h.add_child(_h("%d 便士" % GatheringSystem.offer_price(m, o), 12, UITheme.C_GOLD))
		if bool(o.get("sold", false)):
			h.add_child(_h("已售出", 12, UITheme.C_TEXT_DIM))
		else:
			h.add_child(_btn("买下", func(idx = i):
				_gather_msg = str(GatheringSystem.buy_offer(gid, slot, idx).get("message", ""))
				open_panel("gather_member")))
		modal_body.add_child(h)
	modal_body.add_child(_sep())
	modal_body.add_child(_h("求购（他们出的价比商店高得多）", 15, UITheme.C_GOLD))
	var wants: Array = m.get("wants", [])
	for i in range(wants.size()):
		var w: Dictionary = wants[i]
		var h2 := _row()
		var nm2 := _h("%s（你有 %d）" % [str(w.get("name", "")), GameState.count_item(str(w.get("id", "")))], 13)
		nm2.custom_minimum_size = Vector2(260, 0)
		h2.add_child(nm2)
		h2.add_child(_h("%d 便士/件" % GatheringSystem.want_price(m, w), 12, UITheme.C_GOLD))
		if bool(w.get("done", false)):
			h2.add_child(_h("已收够", 12, UITheme.C_TEXT_DIM))
		else:
			h2.add_child(_btn("卖给他", func(idx = i):
				_gather_msg = str(GatheringSystem.sell_to(gid, slot, idx).get("message", ""))
				open_panel("gather_member")))
		modal_body.add_child(h2)
	modal_body.add_child(_sep())
	var hr := _row()
	if bool(m.get("haggled", false)):
		hr.add_child(_h("已经还过价了。", 12, UITheme.C_TEXT_DIM))
	else:
		hr.add_child(_btn("压价（买入 -20%）", func():
			_gather_msg = str(GatheringSystem.haggle(gid, slot, "press").get("message", ""))
			open_panel("gather_member")))
		hr.add_child(_btn("抬价（卖出 +25%）", func():
			_gather_msg = str(GatheringSystem.haggle(gid, slot, "raise").get("message", ""))
			open_panel("gather_member")))
	hr.add_child(_btn("离开", close_panel))
	modal_body.add_child(hr)


func _build_gather_host() -> void:
	var gid := _gather_gid
	var d: Dictionary = GatheringSystem.def(gid)
	if d.is_empty():
		modal_body.add_child(_h("你不在聚会里。", 13))
		return
	var tarot := str(d.get("access", "")) == "sefirah"
	modal_body.add_child(_h("%s%s" % [str(d.get("host", "主持人")), "" if tarot else " · %s" % str(d.get("host_title", ""))], 18, UITheme.C_GOLD))
	modal_body.add_child(_h("你的钱：%d 便士 ｜ 本场暴露度 %.0f / 60" % [GameState.money, GatheringSystem.exposure(gid)], 12, UITheme.C_TEXT_DIM))
	if _gather_msg != "":
		modal_body.add_child(_h(_gather_msg, 13, UITheme.C_GOLD))
	modal_body.add_child(_sep())
	if tarot:
		modal_body.add_child(_h("发布委托（消耗 25 灵性，两天后有结果）", 15, UITheme.C_GOLD))
		var cr := _row()
		for pair in [["material", "搜集材料"], ["intel", "打探情报"], ["hunt", "猎杀邪教徒"]]:
			cr.add_child(_btn(str(pair[1]), func(k = str(pair[0])):
				_gather_msg = str(GatheringSystem.post_commission(gid, k).get("message", ""))
				open_panel("gather_host")))
		modal_body.add_child(cr)
		var s: Dictionary = GatheringSystem.st(gid)
		var pending: Array = s.get("commissions", [])
		if not pending.is_empty():
			modal_body.add_child(_h("进行中的委托：%d 条" % pending.size(), 12, UITheme.C_TEXT_DIM))
		modal_body.add_child(_btn("离开灰雾", func():
			if world and world.has_method("exit_gathering"):
				world.exit_gathering()
			close_panel()))
		return
	# 鉴定
	modal_body.add_child(_h("鉴定（主持人替你辨认未知的材料）", 15, UITheme.C_GOLD))
	var any_unidentified := false
	for slot in GameState.inventory.list():
		var iid := str(slot.get("id", ""))
		var it: Dictionary = GameData.item(iid)
		if bool(it.get("identifiable", false)) and not GameState.is_identified(iid):
			any_unidentified = true
			var cost := 40 + int(it.get("rarity", 1)) * 25
			if gid != "backlund_wise_eye":
				cost = int(cost * 1.4)
			var h := _row()
			var nm := _h("未知材料 ×%d" % int(slot.get("count", 1)), 13)
			nm.custom_minimum_size = Vector2(240, 0)
			h.add_child(nm)
			h.add_child(_h("%d 便士" % cost, 12, UITheme.C_GOLD))
			h.add_child(_btn("鉴定", func(x = iid):
				_gather_msg = str(GatheringSystem.host_appraise(gid, x).get("message", ""))
				open_panel("gather_host")))
			modal_body.add_child(h)
	if not any_unidentified:
		modal_body.add_child(_h("你身上没有需要鉴定的东西。", 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_sep())
	# 寄售
	modal_body.add_child(_h("寄售（下一次聚会结算，扣一成佣金）", 15, UITheme.C_GOLD))
	for slot in GameState.inventory.list():
		var iid2 := str(slot.get("id", ""))
		var it2: Dictionary = GameData.item(iid2)
		if str(it2.get("category", "")) in ["quest", "uniqueness", "potion"]:
			continue
		var h2 := _row()
		var nm2 := _h("%s ×%d" % [str(it2.get("name", iid2)), int(slot.get("count", 1))], 13)
		nm2.custom_minimum_size = Vector2(240, 0)
		h2.add_child(nm2)
		h2.add_child(_h("要价 %d" % maxi(2, int(round(Economy.buy_price(iid2, GatheringSystem.region_of(gid)) * 1.1))), 12, UITheme.C_GOLD))
		h2.add_child(_btn("寄售 1 件", func(x = iid2):
			_gather_msg = str(GatheringSystem.consign(gid, x, 1).get("message", ""))
			open_panel("gather_host")))
		modal_body.add_child(h2)
	modal_body.add_child(_sep())
	# 取货
	var s2: Dictionary = GatheringSystem.st(gid)
	var pickup: Array = s2.get("pickup", [])
	modal_body.add_child(_h("取货（%d 件）" % pickup.size(), 15, UITheme.C_GOLD))
	for i in range(pickup.size()):
		var e: Dictionary = pickup[i]
		var h3 := _row()
		h3.add_child(_h("%s ×%d" % [str(e.get("name", "")), int(e.get("count", 1))], 13))
		h3.add_child(_btn("取走", func(idx = i):
			_gather_msg = str(GatheringSystem.collect_pickup(gid, idx).get("message", ""))
			open_panel("gather_host")))
		modal_body.add_child(h3)
	modal_body.add_child(_sep())
	# 求购登记
	modal_body.add_child(_h("求购登记（预付定金，下一场有人带来就能取货）", 15, UITheme.C_GOLD))
	var shown := 0
	for rid in GameState.known_recipes:
		var rec: Dictionary = GameData.recipes.get(str(rid), {})
		for ing in rec.get("ingredients", []):
			var iid3 := str(ing.get("id", ""))
			if iid3 == "" or GameState.has_item(iid3, int(ing.get("count", 1))):
				continue
			var it3: Dictionary = GameData.item(iid3)
			if it3.is_empty():
				continue
			var price := maxi(3, int(round(Economy.buy_price(iid3, GatheringSystem.region_of(gid)) * 1.5)))
			var h4 := _row()
			var nm4 := _h("%s（%s 需要）" % [str(it3.get("name", iid3)), str(rec.get("name", ""))], 12)
			nm4.custom_minimum_size = Vector2(280, 0)
			h4.add_child(nm4)
			h4.add_child(_h("%d 便士" % price, 12, UITheme.C_GOLD))
			h4.add_child(_btn("登记", func(x = iid3):
				_gather_msg = str(GatheringSystem.post_wanted(gid, x).get("message", ""))
				open_panel("gather_host")))
			modal_body.add_child(h4)
			shown += 1
			if shown >= 10:
				break
		if shown >= 10:
			break
	if shown == 0:
		modal_body.add_child(_h("你目前没有缺的配方材料。", 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_sep())
	var br := _row()
	br.add_child(_btn("现场竞拍", func(): _gather_msg = ""; open_panel("gather_auction")))
	br.add_child(_btn("离场", func():
		if world and world.has_method("exit_gathering"):
			world.exit_gathering()
		close_panel()))
	modal_body.add_child(br)


func _build_gather_auction() -> void:
	var gid := _gather_gid
	var ses: Dictionary = GatheringSystem.session(gid)
	var lots: Array = ses.get("lots", [])
	modal_body.add_child(_h("现场竞拍", 16, UITheme.C_GOLD))
	modal_body.add_child(_h("你的钱：%d 便士。举牌要真掏钱，落槌时付不起就归别人。" % GameState.money, 12, UITheme.C_TEXT_DIM))
	if _gather_msg != "":
		modal_body.add_child(_h(_gather_msg, 13, UITheme.C_GOLD))
	modal_body.add_child(_sep())
	if lots.is_empty():
		modal_body.add_child(_h("今天没有拍品。", 13))
	for i in range(lots.size()):
		var l: Dictionary = lots[i]
		modal_body.add_child(_h("%s" % str(l.get("name", "")), 15, UITheme.C_GOLD))
		var leader := "无人出价"
		if str(l.get("leader", "")) == "player":
			leader = "你领先"
		elif str(l.get("leader", "")) == "rival":
			leader = "%s 领先" % str(l.get("rival", ""))
		modal_body.add_child(_h("起拍 %d ｜ 当前 %d 便士 ｜ %s ｜ 还剩 %d 次喊价" % [
			int(l.get("base", 0)), int(l.get("price", 0)), leader, int(l.get("calls", 0))], 12))
		var log: Array = l.get("log", [])
		for k in range(maxi(0, log.size() - 3), log.size()):
			modal_body.add_child(_h("· %s" % str(log[k]), 11, UITheme.C_TEXT_DIM))
		var r := _row()
		if bool(l.get("done", false)):
			r.add_child(_h("已落槌", 12, UITheme.C_TEXT_DIM))
		else:
			r.add_child(_btn("举牌加价", func(idx = i):
				_gather_msg = str(GatheringSystem.player_bid(gid, idx).get("message", ""))
				open_panel("gather_auction")))
			r.add_child(_btn("放弃", func(idx = i):
				_gather_msg = str(GatheringSystem.pass_lot(gid, idx).get("message", ""))
				open_panel("gather_auction")))
		modal_body.add_child(r)
		modal_body.add_child(_sep())
	modal_body.add_child(_btn("返回主持人", func(): _gather_msg = ""; open_panel("gather_host")))


func _build_gather_servant() -> void:
	var gid := _gather_gid
	modal_body.add_child(_h("侍者", 18, UITheme.C_GOLD))
	modal_body.add_child(_h("「需要什么，告诉我。」——在场成员的需求他都清楚。", 13))
	modal_body.add_child(_sep())
	var ses: Dictionary = GatheringSystem.session(gid)
	for m in ses.get("members", []):
		var names: Array = []
		for w in m.get("wants", []):
			if not bool(w.get("done", false)):
				names.append(str(w.get("name", "")))
		var sells: Array = []
		for o in m.get("offers", []):
			if not bool(o.get("sold", false)):
				sells.append(str(o.get("name", "")))
		modal_body.add_child(_h("%s ｜ 想收：%s ｜ 在卖：%s" % [
			str(m.get("alias", "")), "、".join(names) if not names.is_empty() else "—",
			"、".join(sells) if not sells.is_empty() else "—"], 12))
	modal_body.add_child(_sep())
	var r := _row()
	r.add_child(_btn("找主持人", func(): open_gather_host()))
	r.add_child(_btn("离开", close_panel))
	modal_body.add_child(r)


func _build_informant() -> void:
	if _informant_npc == null or not is_instance_valid(_informant_npc):
		modal_body.add_child(_h("人不在这里。", 13))
		return
	var iid := str(_informant_npc.get_meta("informant_id", ""))
	var inf: Dictionary = GatheringSystem.informant(iid)
	if inf.is_empty():
		modal_body.add_child(_h("这人不认得你。", 13))
		return
	var s: Dictionary = GatheringSystem.inf_state(iid)
	modal_body.add_child(_h(str(inf.get("name", "线人")), 18, UITheme.C_GOLD))
	modal_body.add_child(_h("%s ｜ 信任 %d ｜ 你的钱：%d 便士" % [str(inf.get("role", "")), int(s.get("trust", 0)), GameState.money], 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_h(str(inf.get("desc", "")), 13))
	modal_body.add_child(_sep())
	var r := _row()
	var fee := int(inf.get("fee", 50))
	var tipped := int(s.get("tip_day", -999)) == WorldClock.day_index()
	r.add_child(_btn("买情报（%d 便士）" % fee, func():
		EventBus.notify(str(GatheringSystem.buy_tip(iid).get("message", "")), "info")
		open_panel("informant")))
	if tipped:
		r.add_child(_h("今天已经说完了", 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(r)
	modal_body.add_child(_h("信任达到 2 才能替你引荐；达到 3 时，聚会当天他会直接把暗号告诉你。", 12, UITheme.C_TEXT_DIM))
	for gid in inf.get("knows", []):
		var d: Dictionary = GatheringSystem.def(str(gid))
		if d.is_empty():
			continue
		var row := _row()
		row.add_child(_h(str(d.get("name", gid)), 13))
		row.add_child(_btn("请求引荐（%d 便士）" % (fee * 2), func(g = str(gid)):
			EventBus.notify(str(GatheringSystem.ask_intro(iid, g).get("message", "")), "good")
			open_panel("informant")))
		modal_body.add_child(row)
	modal_body.add_child(_btn("离开", close_panel))


# ------------------------------------------------------------------ 餐桌 · 用餐
func _dine_menu() -> Array:
	## 店内菜单：从食物目录里挑几样热食，按当日市价现点现吃
	var out: Array = []
	var foods: Array = []
	for id in GameData.items.keys():
		var it: Dictionary = GameData.items[str(id)]
		if float(it.get("food_value", 0.0)) >= 20.0 and str(it.get("category", "")) == "consumable":
			foods.append(str(id))
	foods.sort()
	for i in range(mini(4, foods.size())):
		var fid := str(foods[(i * 5 + 1) % foods.size()])
		out.append(fid)
	return out


func _build_dine() -> void:
	var pct := int(round(GameState.hunger))
	var banner := TextureRect.new()
	banner.custom_minimum_size = Vector2(0, 126)
	banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	banner.texture = Art.ui_texture("bg_table_feast")
	modal_body.add_child(banner)
	modal_body.add_child(_h("饱食度 %d%% ｜ %s ｜ 你的钱：%d 便士" % [pct, SurvivalSystem.state_name(), GameState.money], 14,
		SurvivalSystem.state_color()))
	if str(SurvivalSystem.pathway_hint()) != "":
		modal_body.add_child(_h(str(SurvivalSystem.pathway_hint()), 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_h("现点热食 · 拉上椅子坐下慢慢吃（点「入座品尝」会直接回到餐厅场景，热菜摆上木桌，点一口吃一口）", 12, UITheme.C_GOLD))
	var shown_ids: Array = _dine_menu()
	for fid in shown_ids:
		var it: Dictionary = GameData.item(str(fid))
		if it.is_empty():
			continue
		var price := int(round(float(Economy.buy_price(str(fid))) * 1.25))
		var r := _row()
		var ic := TextureRect.new()
		ic.custom_minimum_size = Vector2(46, 46)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture = Art.item_icon(str(fid))
		r.add_child(ic)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 1)
		v.add_child(_h("%s（饱食+%d 生命+%d 理智+%d）" % [str(it.get("name", fid)), int(round(float(it.get("food_value", 0.0)))), int(float(it.get("heal", 0.0))), int(float(it.get("sanity", 0.0)))], 13))
		v.add_child(_h("%d 便士 · 五口吃完约花20分钟，光盘额外回理智" % price, 11, UITheme.C_TEXT_DIM))
		r.add_child(v)
		r.add_child(_btn("入座品尝", func(item_id = str(fid), pr = price): _dine_order(item_id, pr)))
		r.add_child(_btn("打包带走", func(item_id = str(fid), pr = price): _dine_takeaway(item_id, pr)))
		modal_body.add_child(r)
	modal_body.add_child(_sep())
	modal_body.add_child(_h("背包里的干粮与自做热菜", 15, UITheme.C_GOLD))
	var any := false
	for slot in GameState.inventory.list():
		var id := str(slot.get("id", ""))
		if not SurvivalSystem.is_food(id):
			continue
		var n := int(slot.get("count", 0))
		if n <= 0:
			continue
		any = true
		var it2: Dictionary = GameData.item(id)
		var r2 := _row()
		var ic2 := TextureRect.new()
		ic2.custom_minimum_size = Vector2(34, 34)
		ic2.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic2.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic2.texture = Art.item_icon(id)
		r2.add_child(ic2)
		r2.add_child(_h("%s ×%d" % [str(it2.get("name", id)), n], 13))
		if world != null and world.mode == "interior" and str(world.interior_kind) in ["restaurant", "tavern", "home"]:
			r2.add_child(_btn("端上桌坐下吃", func(item_id = id): _dine_serve_bag(item_id)))
		r2.add_child(_btn("包里快速吃", func(item_id = id): _dine_eat_packed(item_id)))
		modal_body.add_child(r2)
	if not any:
		modal_body.add_child(_h("（背包里没有能吃的——可以做点热菜存着）", 12, UITheme.C_TEXT_DIM))


func _dine_order(item_id: String, price: int) -> void:
	if world == null or not world.has_method("start_seated_meal"):
		return
	var r: Dictionary = world.start_seated_meal(item_id, price, false)
	if not bool(r.get("ok", false)):
		Sfx.play("error")
		EventBus.notify(str(r.get("message", "没法入座。")), "warn")
		return
	close_panel()
	show_meal_widget()


func _dine_takeaway(item_id: String, price: int) -> void:
	if GameState.money < price:
		Sfx.play("error")
		EventBus.notify("钱不够，老板娘把你从头看到脚。", "warn")
		return
	GameState.money -= price
	GameState.add_item(item_id, 1)
	WorldClock.fast_forward(3)
	Sfx.play("coin", 0.7)
	EventBus.notify("老板用油纸把热菜仔细包好递给你（已放入背包，随时可吃）。", "trade")
	open_panel("dine")


func _dine_serve_bag(item_id: String) -> void:
	var r: Dictionary = world.start_seated_meal(item_id, 0, true)
	if not bool(r.get("ok", false)):
		EventBus.notify(str(r.get("message", "")), "warn")
		return
	close_panel()
	show_meal_widget()


func _dine_eat_packed(item_id: String) -> void:
	var r: Dictionary = SurvivalSystem.eat(item_id)
	Sfx.play("eat" if r.get("ok", false) else "error", 0.85)
	Sfx.haptic("tap")
	if bool(r.get("ok", false)):
		if "cooked" in (GameData.item(item_id).get("tags", []) as Array):
			QuestSystem.on_action("eat_hot_meal")
		WorldClock.fast_forward(6)
		close_panel()
		open_panel("dine")
	EventBus.notify(str(r.get("message", "")), "info" if r.get("ok", false) else "warn")


# ------------------------------------------------------------------ 房产中介
func _build_estate() -> void:
	var banner := TextureRect.new()
	banner.custom_minimum_size = Vector2(0, 118)
	banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	banner.texture = Art.ui_texture("bg_home_hearth")
	modal_body.add_child(banner)
	modal_body.add_child(_h("你的钱：%d 便士 ｜ 已持有房产 %d 处" % [GameState.money, EstateSystem._owned().size()], 14, UITheme.C_GOLD))
	modal_body.add_child(_h("每一套房产都是能推门走进去的真实内室：卧室安睡、厨房生火、书房研读，每天还替你收租。买在本城的宅子，推开城里宅邸/公寓的大门就是自己家。", 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_sep())
	for d in EstateSystem.PROPERTIES:
		var pid := str(d["id"])
		var owned: bool = EstateSystem.owns_property(pid)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _panel_style())
		var vv := VBoxContainer.new()
		vv.add_theme_constant_override("separation", 4)
		var r := _row()
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 2)
		v.add_child(_h("%s ｜ %s" % [str(d["name"]), str(d["city"])], 14,
			UITheme.C_GOLD if owned else UITheme.C_TEXT))
		v.add_child(_h(str(d["desc"]), 11, UITheme.C_TEXT_DIM))
		v.add_child(_h("%d 便士 ｜ 每日租金 +%d ｜ 室内安睡加成 +%d%%" % [
			int(d["price"]), int(d["rent"]), int(round(float(d["rest"]) * 100.0))], 11, UITheme.C_TEXT_DIM))
		r.add_child(v)
		if owned:
			r.add_child(_btn("出售（七五折）", func(x = pid): _estate_sell(x)))
		else:
			r.add_child(_btn("买下", func(x = pid): _estate_buy(x)))
		vv.add_child(r)
		var actions := _row()
		actions.add_child(_btn("推门看样板房" if not owned else "参观这套宅子内室", func(x = pid): _estate_view_model(x)))
		if owned and str(d.get("region", "")) == str(GameState.zone_region) and world != null and world.mode == "fixed":
			actions.add_child(_btn("◈ 引路去本城我家宅门（金色光轨引路，不瞬移）", func(): _estate_guide_home()))
		elif owned:
			actions.add_child(_h("回到本城后，推宅邸门即回自己家", 11, UITheme.C_TEXT_DIM))
		vv.add_child(actions)
		card.add_child(vv)
		modal_body.add_child(card)


func _estate_buy(pid: String) -> void:
	var r: Dictionary = EstateSystem.buy_property(pid)
	if bool(r.get("ok", false)):
		Sfx.play("coin")
		Sfx.haptic("tap")
		WorldClock.fast_forward(60)
	else:
		Sfx.play("error")
	if world and world.has_method("notify"):
		world.notify(str(r.get("message", "")), "trade")
	open_panel("estate")


func _estate_sell(pid: String) -> void:
	var r: Dictionary = EstateSystem.sell_property(pid)
	Sfx.play("coin")
	if world and world.has_method("notify"):
		world.notify(str(r.get("message", "")), "trade")
	open_panel("estate")


# ------------------------------------------------------------------ 马车行
func _build_carriage() -> void:
	modal_body.add_child(_h("你的钱：%d 便士" % GameState.money, 13, UITheme.C_TEXT_DIM))
	var best := EstateSystem.best_carriage()
	if best.is_empty():
		modal_body.add_child(_h("你现在还是靠两条腿和街边的出租马车。", 12, UITheme.C_TEXT_DIM))
	else:
		modal_body.add_child(_h("现用：%s（车程 ×%.2f，车费 ×%.2f）" % [
			str(best["name"]), float(best["hours"]), float(best["cost"])], 13, UITheme.C_GOOD))
	modal_body.add_child(_sep())
	for d in EstateSystem.CARRIAGES:
		var cid := str(d["id"])
		var owned: bool = EstateSystem.owns_carriage(cid)
		var r := _row()
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 0)
		v.add_child(_h("%s ｜ %d 便士" % [str(d["name"]), int(d["price"])], 14,
			UITheme.C_GOLD if owned else UITheme.C_TEXT))
		v.add_child(_h(str(d["desc"]), 11, UITheme.C_TEXT_DIM))
		v.add_child(_h("远行车程 ×%.2f ｜ 车费 ×%.2f" % [float(d["hours"]), float(d["cost"])], 11, UITheme.C_TEXT_DIM))
		r.add_child(v)
		if owned:
			r.add_child(_h("已拥有", 13, UITheme.C_GOOD))
		else:
			r.add_child(_btn("买下", func(x = cid): _carriage_buy(x)))
		modal_body.add_child(r)


func _carriage_buy(cid: String) -> void:
	var r: Dictionary = EstateSystem.buy_carriage(cid)
	if bool(r.get("ok", false)):
		Sfx.play("coin")
		Sfx.haptic("tap")
	else:
		Sfx.play("error")
	if world and world.has_method("notify"):
		world.notify(str(r.get("message", "")), "trade")
	open_panel("carriage")


# ------------------------------------------------------------------ 占卜

var _wonder_tick: float = 2.0
var _threat_obj_id: String = ""
var _enc_slot: String = "weapon"
var _enc_idx: int = 0
var _div_method: String = "pendulum"
var _div_topic: String = "quest"
var _div_result: Dictionary = {}
var _div_stage = null


func _build_divination() -> void:
	modal_body.add_child(_h("占卜是《诡秘之主》里最基础也最常用的非凡手段：先确定问题，再选择方法。启示会真实作用于任务、鉴定、战斗与晋升。", 13, UITheme.C_TEXT_DIM))
	modal_body.add_child(_kv("灵性", "%d / %d" % [int(GameState.spirit), int(GameState.spirit_max)]))
	modal_body.add_child(_kv("理智", "%d / %d ｜ 疯狂 %d" % [int(GameState.sanity), int(GameState.sanity_max), int(GameState.madness)]))
	var stage = DivinationStage.new()
	stage.method = _div_method
	modal_body.add_child(stage)
	_div_stage = stage
	if not _div_result.is_empty():
		stage.method = str(_div_result.get("method", _div_method))
		stage.finish(str(_div_result.get("grade", "fail")))

	modal_body.add_child(_h("占卜方法", 15, UITheme.C_GOLD))
	var mgrid := GridContainer.new()
	mgrid.columns = 2
	mgrid.add_theme_constant_override("h_separation", 8)
	mgrid.add_theme_constant_override("v_separation", 6)
	for mid in Divination.method_list():
		var m: Dictionary = Divination.METHODS[mid]
		var chk: Dictionary = Divination.check(mid, world)
		var cost_txt := "灵性 %d" % int(float(m.get("cost", 0.0))) if float(m.get("cost", 0.0)) > 0.0 else "无消耗"
		var label := "%s（%s）" % [str(m.get("name", mid)), cost_txt]
		if _div_method == mid:
			label = "▶ " + label
		var b := _btn(label, func(x = mid):
			_div_method = x
			open_panel("divination"))
		b.disabled = not bool(chk.get("ok", false))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mgrid.add_child(b)
	modal_body.add_child(mgrid)
	var sel: Dictionary = Divination.METHODS[_div_method]
	modal_body.add_child(_h(str(sel.get("desc", "")), 12, UITheme.C_TEXT_DIM))
	var sel_chk: Dictionary = Divination.check(_div_method, world)
	if not bool(sel_chk.get("ok", false)):
		modal_body.add_child(_h("当前无法使用：%s" % str(sel_chk.get("reason", "")), 12, Color(0.88, 0.45, 0.42)))

	modal_body.add_child(_h("占卜什么", 15, UITheme.C_GOLD))
	var tgrid := GridContainer.new()
	tgrid.columns = 3
	tgrid.add_theme_constant_override("h_separation", 8)
	tgrid.add_theme_constant_override("v_separation", 6)
	for tid in Divination.topic_list():
		var t: Dictionary = Divination.TOPICS[tid]
		var label2 := str(t.get("name", tid))
		if _div_topic == tid:
			label2 = "▶ " + label2
		var b2 := _btn(label2, func(x = tid):
			_div_topic = x
			open_panel("divination"))
		b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tgrid.add_child(b2)
	modal_body.add_child(tgrid)
	modal_body.add_child(_h(str(Divination.TOPICS[_div_topic].get("desc", "")), 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_kv("成功率", "%d%%" % int(Divination.chance(_div_method, _div_topic) * 100.0)))

	var go := _btn("开始占卜", func(): _run_divination())
	go.disabled = not bool(sel_chk.get("ok", false))
	go.custom_minimum_size = Vector2(0, 38)
	modal_body.add_child(go)

	if not _div_result.is_empty():
		modal_body.add_child(_sep())
		var g: String = str(_div_result.get("grade", "fail"))
		var col := UITheme.C_GOOD
		if g == "vague":
			col = UITheme.C_GOLD
		elif g == "fail":
			col = UITheme.C_TEXT_DIM
		elif g == "backlash":
			col = Color(0.9, 0.4, 0.42)
		modal_body.add_child(_h(str(_div_result.get("title", "")), 17, col))
		for line in _div_result.get("lines", []):
			modal_body.add_child(_h(str(line), 13))
		for rw in _div_result.get("rewards", []):
			modal_body.add_child(_h("· " + str(rw), 13, col))

	if not Divination.history.is_empty():
		modal_body.add_child(_sep())
		modal_body.add_child(_h("占卜记录", 14, UITheme.C_GOLD))
		for h in Divination.history:
			modal_body.add_child(_h("%s · %s —— %s" % [str(h.get("method", "")), str(h.get("topic", "")), str(h.get("title", ""))], 12, UITheme.C_TEXT_DIM))


func _run_divination() -> void:
	var chk: Dictionary = Divination.check(_div_method, world)
	if not bool(chk.get("ok", false)):
		if world:
			world.notify(str(chk.get("reason", "")), "warn")
		return
	var m: Dictionary = Divination.METHODS[_div_method]
	_div_result = {}
	if _div_stage and is_instance_valid(_div_stage):
		_div_stage.start(_div_method)
	Sfx.play("cast", 0.7)
	var wait: float = float(m.get("time", 1.5))
	await get_tree().create_timer(wait).timeout
	var res: Dictionary = Divination.perform(_div_method, _div_topic, world)
	_div_result = res
	var g: String = str(res.get("grade", "fail"))
	if g in ["clear", "vague"]:
		Sfx.play("confirm", 0.8)
		Sfx.haptic("tap")
	else:
		Sfx.play("hit", 0.8)
		Sfx.haptic("heavy")
	if world:
		var rws: Array = res.get("rewards", [])
		world.notify("%s%s" % [str(res.get("title", "")), ("：" + "；".join(rws)) if not rws.is_empty() else ""], "ability")
	if modal.visible and current_panel == "divination":
		open_panel("divination")


# ------------------------------------------------------------------ 附魔 · 符咒 · 神奇物品

func _icon(tex: Texture2D, size: int = 44) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.custom_minimum_size = Vector2(size, size)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return tr


func _build_wonder() -> void:
	var banner := Art.ui_texture("wonder_banner")
	if banner != null:
		var bt := TextureRect.new()
		bt.texture = banner
		bt.custom_minimum_size = Vector2(0, 120)
		bt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bt.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		modal_body.add_child(bt)
	modal_body.add_child(_h("原著规则：非凡武器是把非凡能力固化在物品上，不含非凡特性，因此有一定使用期限；灵性符咒必须借仪式铭刻，念完咒文灌注灵性后三秒内丢向目标，低品级符咒每两周必须重新制作。", 13, UITheme.C_TEXT_DIM))
	modal_body.add_child(_kv("灵性 / 粉尘", "%d / %d ｜ %d" % [int(GameState.spirit), int(GameState.spirit_max), GameState.dust]))

	# ---- 已装备的神奇物品
	modal_body.add_child(_h("已装备的神奇物品", 15, UITheme.C_GOLD))
	var any_w := false
	for slot in GameState.equipment.keys():
		var iid := str(GameState.equipment[slot])
		if not WonderSystem.is_wonder(iid):
			continue
		any_w = true
		var it: Dictionary = GameData.item(iid)
		var w: Dictionary = it.get("wonder", {})
		var left: int = WonderSystem.days_left(iid)
		var head := "%s（%s）" % [str(it.get("name", iid)), str(slot)]
		if left >= 0:
			head += " ｜ 剩余 %d 天" % left if left > 0 else " ｜ 已失效"
		var wrow := _row()
		var wtex: Texture2D = Art.item_icon(iid)
		if wtex != null:
			wrow.add_child(_icon(wtex, 48))
		wrow.add_child(_h(head, 14, UITheme.C_GOOD if left != 0 else UITheme.C_TEXT_DIM))
		modal_body.add_child(wrow)
		modal_body.add_child(_h("效果：" + str(w.get("effect", "")), 12))
		modal_body.add_child(_h("负面：" + str(w.get("curse", "")), 12, Color(0.88, 0.5, 0.45)))
	if not any_w:
		modal_body.add_child(_h("尚未装备任何非凡物品或非凡武器。", 12, UITheme.C_TEXT_DIM))

	# ---- 附魔
	modal_body.add_child(_sep())
	modal_body.add_child(_h("附魔（把非凡能力固化到装备上，有期限）", 15, UITheme.C_GOLD))
	var slot_row := _row()
	for sl in WonderSystem.ENCHANT_SLOTS:
		var label: String = str({"weapon": "武器", "armor": "护甲", "hands": "手部", "cloak": "披风",
			"head": "头部", "feet": "脚部", "accessory": "饰品"}.get(sl, sl))
		var b := _btn(("▶ " if _enc_slot == sl else "") + str(label), func(x = sl):
			_enc_slot = x
			open_panel("wonder"))
		b.disabled = not GameState.equipment.has(sl)
		slot_row.add_child(b)
	modal_body.add_child(slot_row)
	var cur: Dictionary = GameState.enchants.get(_enc_slot, {})
	if not cur.is_empty():
		var erow := _row()
		var eab: Dictionary = cur.get("ability", {})
		var etex: Texture2D = Art.ability_icon(eab) if not eab.is_empty() else null
		if etex != null:
			erow.add_child(_icon(etex, 40))
		erow.add_child(_h("当前附魔：「%s」 剩余 %d 天" % [str(cur.get("name", "")), WonderSystem.enchant_days_left(_enc_slot)], 13, UITheme.C_GOOD))
		modal_body.add_child(erow)
		modal_body.add_child(_btn("抹去附魔", func():
			WonderSystem.clear_enchant(_enc_slot)
			open_panel("wonder")))
	var abs_list: Array = WonderSystem.enchantable_abilities()
	if abs_list.is_empty():
		modal_body.add_child(_h("你还不是非凡者，没有可用于附魔的能力。", 12, UITheme.C_TEXT_DIM))
	else:
		var opt := OptionButton.new()
		for i in range(abs_list.size()):
			opt.add_item(str(abs_list[i].get("name", "?")), i)
		opt.select(clampi(_enc_idx, 0, abs_list.size() - 1))
		opt.item_selected.connect(func(i): _enc_idx = i)
		modal_body.add_child(opt)
		var pick: Dictionary = abs_list[clampi(_enc_idx, 0, abs_list.size() - 1)]
		var cost: Dictionary = WonderSystem.enchant_cost(pick)
		modal_body.add_child(_h("消耗：粉尘 %d ｜ 灵性 %d ｜ 维持 %d 天" % [int(cost["dust"]), int(cost["spirit"]), int(cost["days"])], 12, UITheme.C_TEXT_DIM))
		modal_body.add_child(_h(str(pick.get("desc", "")), 12, UITheme.C_TEXT_DIM))
		var eb := _btn("附魔到该部位", func():
			var r: Dictionary = WonderSystem.enchant(_enc_slot, str(abs_list[clampi(_enc_idx, 0, abs_list.size() - 1)].get("id", "")))
			if world:
				world.notify(str(r.get("message", "")), "ability" if bool(r.get("ok", false)) else "warn")
			open_panel("wonder"))
		eb.disabled = not GameState.equipment.has(_enc_slot)
		modal_body.add_child(eb)

	# ---- 符咒
	modal_body.add_child(_sep())
	modal_body.add_child(_h("灵性符咒 · 制作", 15, UITheme.C_GOLD))
	for it in WonderSystem.talisman_recipes():
		var iid2 := str(it.get("id", ""))
		var t: Dictionary = it.get("talisman", {})
		var chk: Dictionary = WonderSystem.can_craft(iid2, world)
		var row := _row()
		var name_txt := "%s（%s）" % [str(it.get("name", iid2)),
			{"low": "低阶·14天", "mid": "中阶", "high": "半神级"}.get(str(t.get("tier", "low")), "")]
		var ttex: Texture2D = Art.item_icon(iid2)
		if ttex != null:
			row.add_child(_icon(ttex, 44))
		row.add_child(_h(name_txt, 13, UITheme.C_GOLD if bool(chk.get("ok", false)) else UITheme.C_TEXT_DIM))
		var cb := _btn("铭刻（粉尘%d 灵性%d）" % [int(t.get("dust", 20)), int(t.get("spirit", 15))], func(x = iid2):
			var r2: Dictionary = WonderSystem.craft(x, world)
			if world and not bool(r2.get("ok", false)):
				world.notify(str(r2.get("message", "")), "warn")
			open_panel("wonder"))
		cb.disabled = not bool(chk.get("ok", false))
		row.add_child(cb)
		modal_body.add_child(row)
		modal_body.add_child(_h("咒文：「%s」｜ %s" % [str(t.get("incantation", "")), str(it.get("desc", ""))], 11, UITheme.C_TEXT_DIM))
		if not bool(chk.get("ok", false)):
			modal_body.add_child(_h("无法铭刻：" + str(chk.get("reason", "")), 11, Color(0.88, 0.45, 0.42)))

	modal_body.add_child(_sep())
	modal_body.add_child(_h("灵性符咒 · 使用", 15, UITheme.C_GOLD))
	var owned := false
	for it2 in WonderSystem.talisman_recipes():
		var iid3 := str(it2.get("id", ""))
		var cnt: int = GameState.inventory.count_of(iid3)
		if cnt <= 0:
			continue
		owned = true
		var left2: int = WonderSystem.talisman_days_left(iid3)
		var row2 := _row()
		var utex: Texture2D = Art.item_icon(iid3)
		if utex != null:
			row2.add_child(_icon(utex, 44))
		row2.add_child(_h("%s ×%d ｜ 灵性剩余 %d 天" % [str(it2.get("name", iid3)), cnt, maxi(0, left2)], 13,
			UITheme.C_GOOD if left2 > 0 else Color(0.88, 0.45, 0.42)))
		var ub := _btn("念咒使用", func(x = iid3): _use_talisman(x))
		ub.disabled = left2 <= 0
		row2.add_child(ub)
		modal_body.add_child(row2)
	if not owned:
		modal_body.add_child(_h("你还没有任何符咒。", 12, UITheme.C_TEXT_DIM))


func _use_talisman(iid: String) -> void:
	var chk: Dictionary = WonderSystem.can_use(iid, world)
	if not bool(chk.get("ok", false)):
		if world:
			world.notify(str(chk.get("reason", "")), "warn")
		return
	Sfx.play("cast", 0.7)
	await get_tree().create_timer(0.8).timeout
	var res: Dictionary = WonderSystem.use(iid, world)
	if world and not bool(res.get("ok", false)):
		world.notify(str(res.get("message", "")), "warn")
	if modal.visible and current_panel == "wonder":
		open_panel("wonder")


# ------------------------------------------------------------------ 凶兆 · 玩家主动抉择战斗方式

func open_threat(target: WorldObject) -> void:
	if target == null:
		return
	_threat_obj_id = str(target.obj_id)
	open_panel("threat")


func _build_threat() -> void:
	var target: WorldObject = null
	if world and world.has_method("_find_object"):
		target = world._find_object(_threat_obj_id)
	if target == null:
		modal_body.add_child(_h("这处凶兆已经消散（可能刚被你处理完）。", 14, UITheme.C_TEXT_DIM))
		return
	var d: Dictionary = target.data
	modal_body.add_child(_h("原著规则：城市、教堂与圣所本身不会有怪物游荡。这处「凶兆」是等你主动揭开的线索——由你决定何时、何地、以何种方式开战。", 12, UITheme.C_TEXT_DIM))
	var is_boss_site := str(d.get("poi_kind", "boss")) == "boss"
	if is_boss_site:
		var tid := str(d.get("boss", ""))
		var ed: Dictionary = GameData.enemy(tid)
		var hrow := _row()
		var key := Art.actor_key_for_enemy(tid, str(ed.get("shape", "human")))
		var tex: Texture2D = Art.actor_texture(key)
		if tex != null:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.custom_minimum_size = Vector2(96, 96)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			hrow.add_child(tr)
		var vbox := VBoxContainer.new()
		vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vbox.add_child(_h(str(ed.get("name", tid)), 18, UITheme.C_GOLD))
		vbox.add_child(_h("推荐位格：序列 %d ｜ 首领" % int(ed.get("seq", 5)), 12, UITheme.C_TEXT_DIM))
		vbox.add_child(_h(str(ed.get("desc", ed.get("lore", "气息阴森，远非寻常野兽。"))).substr(0, 110), 12))
		hrow.add_child(vbox)
		modal_body.add_child(hrow)
		var sk := Sfx
		var b_dream := _btn("拉入梦境决战（灵性 20）", func(): _do_pull_threat("dream"))
		b_dream.disabled = GameState.spirit < 20.0
		modal_body.add_child(b_dream)
		modal_body.add_child(_h("  消耗 20 灵性，把对方拖进梦境空间：地形与规则改变，现实街区不受波及；击败首领后触碰锚点或稍候片刻即可凯旋。", 11, UITheme.C_TEXT_DIM))
		var b_rift := _btn("拉入异空间裂隙（灵性 26）", func(): _do_pull_threat("rift"))
		b_rift.disabled = GameState.spirit < 26.0
		modal_body.add_child(b_rift)
		modal_body.add_child(_h("  消耗 26 灵性，撕开空间丢入裂隙回廊。逃离时对方会受到命运余波影响。", 11, UITheme.C_TEXT_DIM))
		modal_body.add_child(_btn("就在此地迎战（不耗灵性，原地开打）", func(): _do_pull_threat("local")))
	else:
		modal_body.add_child(_h(str(target.obj_name), 17, UITheme.C_GOLD))
		for u in d.get("units", []):
			modal_body.add_child(_h("· %s" % str(GameData.enemy(str(u.get("template", ""))).get("name", "邪祟")), 13))
		var ub := _btn("踏入窝点 · 主动清剿", func(): _do_pull_threat("local"))
		modal_body.add_child(ub)
	modal_body.add_child(_btn("暂不惊动（关闭）", func(): close_panel()))


func _do_pull_threat(how: String) -> void:
	if world == null:
		return
	var res: Dictionary = {"ok": false}
	if how == "local":
		res = world.pull_threat_local(_threat_obj_id)
		close_panel()
	elif how == "dream":
		res = world.pull_threat_realm(_threat_obj_id, "dream")
		if bool(res.get("ok", false)):
			close_panel()
	else:
		res = world.pull_threat_realm(_threat_obj_id, "rift")
		if bool(res.get("ok", false)):
			close_panel()
	if not bool(res.get("ok", false)):
		if world:
			world.notify(str(res.get("message", "现在无法这么做。")), "warn")


func _digest_skill_bonus_text() -> String:
	var dummy = {"is_player": true}
	var sample := {"origin_seq": GameState.sequence, "seq": GameState.sequence, "kind": "damage"}
	var mi := AbilityEngine.mastery_info(dummy, sample)
	return "威力 +%d%% ｜ 范围 +%d%% ｜ 冷却 -%d%% ｜ 灵性消耗 -%d%%（完全消化后永久记录精通）" % [
		int(round(float(mi.get("power_pct", 0.0)) * 100.0)),
		int(round(float(mi.get("radius_pct", 0.0)) * 100.0)),
		int(round(float(mi.get("cd_pct", 0.0)) * 100.0)),
		int(round(float(mi.get("cost_pct", 0.0)) * 100.0)),
	]


func _act_tag_cn(tag: String) -> String:
	var mp: Dictionary = {"charm": "魅力", "command": "统御", "control": "节制", "cook": "烹饪", "corrupt": "污染", "craft": "锻造", "curse": "诅咒", "deceive": "欺诈", "divination": "占卜", "drain": "汲取", "dream": "入梦", "explore": "探索", "farm": "耕种", "fight": "战斗", "gamble": "博弈", "gather": "采集", "haunt": "侵扰", "heal": "救治", "hunt": "狩猎", "intimidate": "威慑", "kill": "猎杀", "mercy": "慈悲", "mind": "心灵", "observe": "观察", "perform": "表演", "preach": "布道", "protect": "守护", "puppeteer": "操纵", "ritual": "仪式", "social": "社交", "steal": "偷窃", "stealth": "隐匿", "study": "研读", "tame": "驯服", "trade": "交易", "train": "训练", "transform": "变形", "travel": "旅行"}
	return str(mp.get(tag, tag))


# ------------------------------------------------------------------ 车厢旅途非模态HUD与插曲弹窗

var _jbox: PanelContainer
var _jlbl: Label
var _jprog: ProgressBar
var _jbtn_out: Button


func _build_journey_bar() -> void:
	_jbox = PanelContainer.new()
	_jbox.position = Vector2(392, 8)
	_jbox.custom_minimum_size = Vector2(560, 0)
	_jbox.visible = false
	_jbox.mouse_filter = Control.MOUSE_FILTER_STOP
	_jbox.add_theme_stylebox_override("panel", _panel_style())
	hud_root.add_child(_jbox)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	_jbox.add_child(vb)
	_jlbl = _h("", 12, UITheme.C_GOLD)
	vb.add_child(_jlbl)
	_jprog = ProgressBar.new()
	_jprog.custom_minimum_size = Vector2(0, 10)
	_jprog.show_percentage = false
	vb.add_child(_jprog)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	var b_tea := _btn("叫茶点/找乘务", func():
		if TransitSystem.is_in_transit():
			open_journey_npc("tea_cart", TransitSystem))
	row.add_child(b_tea)
	_jbtn_out = _btn("下车（未到站）", func(): TransitSystem.disembark(world))
	row.add_child(_jbtn_out)


func _tick_journey_bar() -> void:
	if _jbox == null or not is_instance_valid(_jbox):
		return
	var on := TransitSystem.is_in_transit() and world != null and is_instance_valid(world) and str(world.mode) == "vehicle"
	_jbox.visible = on
	if not on:
		return
	var j: Dictionary = TransitSystem.active_journey
	var dur := maxf(1.0, float(j.get("duration_sec", 20.0)))
	var ratio := clampf(float(j.get("elapsed", 0.0)) / dur, 0.0, 1.0)
	_jprog.max_value = 1.0
	_jprog.value = ratio
	var arr := bool(j.get("arrived", false))
	if arr:
		_jlbl.text = "%s 已停靠 %s！请到车门下车" % [str(j.get("mode_label", "列车")), str(j.get("to_name", ""))]
		_jbtn_out.text = "下车抵达 ✓"
		_jbtn_out.disabled = false
	else:
		_jlbl.text = "%s 行驶中：%s → %s ｜ %d%%" % [str(j.get("mode_label", "列车")), str(j.get("from_name", "")), str(j.get("to_name", "")), int(ratio * 100.0)]
		_jbtn_out.text = "行驶中 %d%%" % int(ratio * 100.0)
		_jbtn_out.disabled = true


func open_journey_event(ev: Dictionary, ts) -> void:
	current_panel = "journey_event"
	modal_title.text = "旅途插曲 · " + str(ev.get("title", ""))
	modal.visible = true
	Sfx.play("bell", 0.4)
	for c in modal_body.get_children():
		c.queue_free()
	modal_body.add_child(_h(str(ev.get("desc", "")), 13))
	modal_body.add_child(_sep())
	for o in ev.get("options", []):
		modal_body.add_child(_btn(str(o.get("label", "")), func(oo = o):
			var msg := str(ts.apply_event_option(oo, world))
			world.float_text(world.player.position + Vector2(0, -28), "际遇已结算", UITheme.C_GOOD, 13)
			_show_journey_result(str(ev.get("title", "")), msg)))


func _show_journey_result(title: String, msg: String) -> void:
	current_panel = "journey_result"
	modal_title.text = title
	modal.visible = true
	for c in modal_body.get_children():
		c.queue_free()
	modal_body.add_child(_h(msg, 13, UITheme.C_GOLD))
	modal_body.add_child(_btn("回到车厢继续旅途", func(): close_panel()))


func open_journey_npc(role: String, ts) -> void:
	current_panel = "journey_npc"
	modal_title.text = "车厢茶点与乘务" if role == "tea_cart" else "同车交谈"
	modal.visible = true
	for c in modal_body.get_children():
		c.queue_free()
	if role == "tea_cart":
		modal_body.add_child(_h("小推车上的铜壶正冒着热气，托盘里有锡制茶杯、黑麦面包和切片香肠。", 12))
		modal_body.add_child(_btn("热牛奶红茶配蜂蜜（2 便士：饱食+12，理智+5，灵性+10）", func():
			_apply_tea_cart("tea")))
		modal_body.add_child(_btn("厚切牛肉黑麦三明治（5 便士：饱食+25，生命+20）", func():
			_apply_tea_cart("meal")))
		modal_body.add_child(_btn("来一小杯海岛朗姆酒（4 便士：理智+7，寒意驱散）", func():
			_apply_tea_cart("rum")))
	elif role == "steward":
		var j: Dictionary = ts.active_journey
		var rem := maxf(0.0, float(j.get("duration_sec", 20.0)) - float(j.get("elapsed", 0.0)))
		modal_body.add_child(_h("乘务：『先生/女士，本次是%s，从 %s 发往 %s。平稳行驶中，请保管好随身财物，到站会有铃声提醒。』" % [
			str(j.get("mode_label", "")), str(j.get("from_name", "")), str(j.get("to_name", ""))], 13))
		modal_body.add_child(_h("预计还需在车厢里待约 %d 秒；游戏内时钟会按 %d 小时旅程同步推进。" % [int(rem), int(j.get("hours", 1.0))], 12, UITheme.C_TEXT_DIM))
		modal_body.add_child(_btn("打听沿途风声（免费，了解当地教会与势力）", func():
			GameState.change_sanity(2.0)
			var tips := [
				"『最近值夜者在北区巡夜查得紧，夜里别乱闯墓园。』",
				"『蒸汽火车快是快，就是有人嫌锅炉声吵，宁可坐夜班马车。』",
				"『港口的线人什么消息都卖，只要你出得起便士，还能替你牵线进那些神秘聚会。』",
				"『听老水手说，北边的帕苏岛风暴之渊教堂，连海怪都不敢靠近那片海域。』",
			]
			world.notify(tips[absi(int(WorldClock.day_index())) % tips.size()], "info")
			close_panel()))
	elif role == "passenger":
		var lines := [
			["一位去贝克兰德谋职的打字员", "『都说贝克兰德是万城之母，可房租贵得吓人。要能考进政府机关，那才算端上铁饭碗。』"],
			["翻着旧书的瘦削青年", "『你相信灵性残留吗？我表哥在霍伊大学研究古赫密斯语，总说文字本身就带着力量。』"],
			["袖口磨损的老船长", "『苏尼亚海的天气跟孩子的脸一样，刚才还晴天，转眼风暴教会的钟声就得敲响了。』"],
			["抱着药箱的中年妇人", "『家里的孩子夜里总惊醒，医生说是受了惊吓，邻居却劝我去教堂请一瓶圣水。』"],
		]
		var pick: Array = lines[absi(int(GameState.playtime)) % lines.size()]
		modal_body.add_child(_h("%s：" % str(pick[0]), 13, UITheme.C_GOLD))
		modal_body.add_child(_h(str(pick[1]), 13))
		modal_body.add_child(_btn("多谢分享，聊得很愉快（理智+2）", func():
			GameState.change_sanity(2.0)
			Progression.register_acting("social", 0.3)
			close_panel()))


func _apply_tea_cart(what: String) -> void:
	var cost := 2
	if what == "meal":
		cost = 5
	elif what == "rum":
		cost = 4
	if GameState.money < cost:
		world.notify("车票外的茶点需要现付便士，你的钱袋不够。", "warn")
		return
	GameState.money -= cost
	Sfx.play("eat", 0.8)
	if what == "tea":
		GameState.hunger = minf(100.0, GameState.hunger + 12.0)
		GameState.change_sanity(5.0)
		TransitSystem.player_restore_spirit(10.0)
		close_panel()
		world.notify("热红茶配蜂蜜滑过喉咙：饱食 +12、理智 +5、灵性 +10。", "good")
	elif what == "meal":
		GameState.hunger = minf(100.0, GameState.hunger + 25.0)
		world.player.heal(20.0)
		close_panel()
		world.notify("厚实的三明治下肚，胃里踏实多了：饱食 +25，生命 +20。", "good")
	else:
		GameState.change_sanity(7.0)
		close_panel()
		world.notify("朗姆酒暖了肠胃：理智 +7。", "good")


# ------------------------------------------------------------------ 室内服务与祈祷手势

var _local_kind: String = "church"
var _local_poi: Dictionary = {}
var _local_msg: String = ""


func open_local_service(kind: String, poi: Dictionary = {}) -> void:
	_local_kind = kind
	_local_poi = poi.duplicate(true)
	_local_msg = ""
	open_panel("local_service")


func _local_finish(msg: String, sound: String = "confirm") -> void:
	_local_msg = msg
	Sfx.play(sound, 0.7)
	Sfx.haptic("tap")
	GameState.recompute_derived()
	if world != null and is_instance_valid(world.player):
		world.player.sync_from_state()
		world.float_text(world.player.position + Vector2(0, -30), "已完成操作", UITheme.C_GOOD, 13)
	if modal != null and modal.visible and current_panel == "local_service":
		_refresh_panel()


func _pass_hours(h: float) -> void:
	WorldClock.fast_forward(int(round(h * 60.0)))


func _learn_one_lore(prefer_kw: String = "") -> String:
	var pool: Array = []
	for lid in GameData.lore.keys():
		if not GameState.known_lore.has(lid):
			pool.append(str(lid))
	if pool.is_empty():
		return ""
	if prefer_kw != "":
		for lid2 in pool:
			var t := str(GameData.lore_entry(lid2).get("title", "")) + str(GameData.lore_entry(lid2).get("summary", ""))
			if t.contains(prefer_kw):
				pool.erase(lid2)
				pool.push_front(lid2)
				break
	pool.sort()
	var idx := absi(int(GameState.playtime)) % mini(4, pool.size())
	var pick := str(pool[idx])
	GameState.learn_lore(pick)
	var lsum := str(GameData.lore_entry(pick).get("summary", "")).substr(0, 44)
	return "《%s》：%s" % [str(GameData.lore_entry(pick).get("title", pick)), lsum]


func _build_local_service() -> void:
	var title := str(_local_poi.get("name", INTERIOR_NAMES_FALLBACK.get(_local_kind, "室内")))
	modal_title.text = title + (" · 街头日常" if _local_kind in ["news_boy", "beggar"] else " · 室内服务")
	var keeper_def: Array = world.INTERIOR_KEEPER.get(_local_kind, ["主人", "npc_male"])
	var sub_line := ("%s ｜ 与街头普通人打交道，善意与消息都可能派上真用场。" % str(_local_poi.get("name", "街坊"))) if _local_kind in ["news_boy", "beggar"] else ("%s ｜ 在这里你可以实际动手办事，时间、金钱、饱食与状态会真实变化。" % str(keeper_def[0]))
	modal_body.add_child(_h(sub_line, 12, UITheme.C_GOLD))
	if _local_msg != "":
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _panel_style())
		card.add_child(_h("▸ 本次结果：" + _local_msg, 12, UITheme.C_GOOD))
		modal_body.add_child(card)
	modal_body.add_child(_sep())

	if _local_kind == "tavern":
		modal_body.add_child(_btn("借用酒馆后厨柴火灶做一道拿手菜（付 3 便士柴火租金，挑菜谱开火看锅）", func():
			if GameState.money < 3:
				_local_finish("后厨伙计摇头：柴火也是要花钱买的，先生先凑 3 便士吧。")
				return
			GameState.money -= 3
			Sfx.play("coin", 0.7)
			open_panel("kitchen")))
	if _local_kind in ["bookshop", "library"]:
		var shelf_card := PanelContainer.new()
		shelf_card.add_theme_stylebox_override("panel", _panel_style())
		var shv := VBoxContainer.new()
		shv.add_theme_constant_override("separation", 6)
		shv.add_child(_h("◆ 罗塞尔年代的方块字手稿（已研读 %d / 10 篇）" % _diary_collected_count(), 13, UITheme.C_GOLD))
		shv.add_child(_h("旁人眼里是无人识得的异乡天书，而你——来自故乡的穿越者——能直接读懂字里行间的魔药与扮演秘辛。", 11, UITheme.C_TEXT_DIM))
		var shb := _row()
		shb.add_child(_btn("花 6 便士淘一页手稿并当场展开", func(): _buy_and_open_diary()))
		shb.add_child(_btn("打开日记收藏架重读", func(): open_panel("roselle_shelf")))
		shv.add_child(shb)
		shelf_card.add_child(shv)
		modal_body.add_child(shelf_card)

	match _local_kind:
		"news_boy":
			var nr := _row()
			var nic := TextureRect.new()
			nic.custom_minimum_size = Vector2(88, 100)
			nic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			nic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			nic.texture = Art.actor_texture("inf_newsboy")
			nr.add_child(nic)
			var nv := VBoxContainer.new()
			nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nv.add_child(_h("报童小汤姆抱着一大摞油墨未干的报纸跑过来，鞋底在石板路上啪嗒作响。", 12))
			nv.add_child(_h("“先生！今天的早报刚印好——铁路股的消息可灵通了，港口那些事我也在码头听了一耳朵！”", 12, UITheme.C_GOLD))
			nr.add_child(nv)
			modal_body.add_child(nr)
			modal_body.add_child(_btn("付 1 便士买下今日早报，当场摊开细读（获得背包报纸，并激活今日股市风向）", func(): _buy_newspaper_now()))
			modal_body.add_child(_btn("让报童免费说两句今天最响的头条（不打听股市细账）", func():
				var iss := DailyLifeSystem.build_issue(false)
				_local_finish("小汤姆晃着报纸喊道：“今日头条——%s！至于哪支股票要涨，一个便士看整版财经！”" % str(iss.get("headline", "")), "page")))
		"beggar":
			modal_body.add_child(_h("墙角缩着一位衣衫褴褛的老乞丐，面前的破帽子里只有两枚沾泥的铜便士。他浑浊的眼睛小心打量着过路人。", 12))
			modal_body.add_child(_h("原著的世界里，贫穷与饥饿是廷根和东区最真实的底色。一枚铜子不多，却能换来一天的善意与消息。", 11, UITheme.C_TEXT_DIM))
			modal_body.add_child(_btn("往破帽里放 1 便士（每日前三次得理智/扮演反馈，他有概率告诉你一处未标注地点）", func():
				var r := DailyLifeSystem.give_alms()
				_local_finish(str(r.get("message", "")), "coin" if r.get("ok", false) else "error")))
			modal_body.add_child(_btn("分给他一块黑面包（需背包里有黑面包，理智+5，扮演心得提升）", func(): _alms_bread()))
		"home":
			var hb := TextureRect.new()
			hb.custom_minimum_size = Vector2(0, 118)
			hb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			hb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			hb.texture = Art.ui_texture("bg_home_hearth")
			modal_body.add_child(hb)
			if bool(_local_poi.get("preview", false)):
				var pid_p := str(_local_poi.get("prop_id", ""))
				var pdef := EstateSystem.property_def(pid_p)
				modal_body.add_child(_h("你正在参观这套房产的样板房。床、灶台、餐桌和壁炉都是按交付标准布置的。", 12, UITheme.C_GOLD))
				modal_body.add_child(_h("合同价款：%d 便士 ｜ 买下后每日租金收益 +%d 便士，在自己家睡觉恢复更强。产权一次写入你的名下，永久有效。" % [int(pdef.get("price", 0)), int(pdef.get("rent", 0))], 12))
				modal_body.add_child(_btn("✒ 在购房契约上签字画押并付清 %d 便士（当场成为这套宅子的主人）" % int(pdef.get("price", 0)), func(): _sign_contract_in_home(pid_p)))
			else:
				modal_body.add_child(_h("这是你自己的家。推开门就有热饭、软床和安宁——不必再花旅馆钱，也不用担心荒野里的眼睛。", 12, UITheme.C_GOOD))
				modal_body.add_child(_btn("去卧室上床睡觉（一觉到清晨7点：生命/灵性全满、理智+26、疯狂-10）", func():
					close_panel()
					try_sleep_at_home(str(_local_poi.get("prop_id", "")), false)))
				modal_body.add_child(_btn("去厨房灶台做饭（选菜谱、看火候、出锅后端上桌）", func(): open_panel("kitchen")))
				modal_body.add_child(_btn("去餐桌吃饭（点热菜或把自己做的热菜端上桌）", func(): open_panel("dine")))
		"church":
			modal_body.add_child(_btn("亲手绘制祈祷圣徽（手势祈祷，给三日神恩与好感）", func(): open_prayer_gesture(str(_local_poi.get("deity", "")))))
			modal_body.add_child(_btn("捐 5 便士点灯祈福（生命回复40%、理智+10、教会声望+2，耗时1小时）", func():
				if GameState.money < 5:
					_local_finish("钱袋里凑不出 5 便士，神父温和地让你改天再来。")
					return
				GameState.money -= 5
				world.player.heal(world.player.hp_max * 0.4)
				GameState.change_sanity(10.0)
				GameState.reduce_madness(6.0)
				_pass_hours(1.0)
				_local_finish("烛火前静坐一小时，伤口被圣油抚平。生命恢复40%，理智 +10，疯狂 -6。")))
			modal_body.add_child(_btn("参加一场弥撒（免费，耗时2小时：理智+12，获圣水×1，每日一次）", func():
				var today := int(WorldClock.day_index())
				if int(GameState.flags.get("mass_day", -1)) == today:
					_local_finish("今天已经参加过弥撒了，神父劝你把宁静分给其他信徒。")
					return
				GameState.flags["mass_day"] = today
				_pass_hours(2.0)
				GameState.change_sanity(12.0)
				GameState.add_item("item_b3d3a48929", 1)
				Progression.register_acting("social", 1.0)
				_local_finish("唱诗声在大厅回荡，你领到一小瓶圣水（已入包）。理智 +12，饱食随时间微降。")))
		"library", "study":
			modal_body.add_child(_btn("静心研读神秘学典籍（耗时45分钟：学一篇文献，理智+3）", func():
				_pass_hours(0.75)
				var got := _learn_one_lore()
				if got == "":
					GameState.change_sanity(3.0)
					Progression.register_acting("study", 1.5)
					_local_finish("书架上的典籍都已读过，温习旧笔记仍有收获：理智 +3，扮演上升。")
					return
				GameState.change_sanity(3.0)
				Progression.register_acting("study", 1.5)
				_local_finish("你抄录了关键段落。新学文献 " + got + "（理智 +3）")))
			modal_body.add_child(_btn("查阅地方志与地图档案（耗时30分钟：揭示城中未标记地点）", func():
				_pass_hours(0.5)
				var found := ""
				for q in GameState.markers:
					pass
				# 找一张固定地图里有但还没加进 markers 的 POI 标注出来
				var mlist := []
				for pmid in GameData.fixed_maps.keys():
					if TransitSystem.is_public_destination(str(pmid)):
						mlist.append(str(pmid))
				mlist.sort()
				for pmid2 in mlist.slice(0, 6):
					var mm: Dictionary = GameData.fixed_maps[pmid2]
					for pp in mm.get("pois", []):
						var pid := str(pp.get("id", ""))
						var exists := false
						for mk in GameState.markers:
							if str(mk.get("id", "")) == pid:
								exists = true
								break
						if not exists:
							var base_pos := Vector2(float(pp["pos"][0]) * 32.0, float(pp["pos"][1]) * 32.0)
							GameState.add_marker(pid, str(pp.get("name", pid)), base_pos, "poi")
							found = str(pp.get("name", pid))
							break
					if found != "":
						break
				Progression.register_acting("study", 1.0)
				if found == "":
					_local_finish("查阅了警局与市政的公开地图册：城中值得记下的地点你基本都已掌握。")
				else:
					_local_finish("你在笔记本上画下了一处新地标：%s（已记入地图标记）" % found)))
		"bookshop":
			modal_body.add_child(_btn("在旧书堆里淘一册神秘学笔记（12 便士：学得文献 + 神秘材料×1）", func():
				if GameState.money < 12:
					_local_finish("老板指了指标价牌：十二便士，一个子儿也不能少。")
					return
				GameState.money -= 12
				_pass_hours(0.5)
				var got := _learn_one_lore()
				var mats := ["mat_ee06ae8b1e", "mat_0aa81bd708", "item_7c654634e1"]
				var mid_m: String = str(mats[absi(int(GameState.playtime)) % mats.size()])
				GameState.add_item(mid_m, 1)
				_local_finish("书页夹层里掉出一小包仪式材料。%s" % (got if got != "" else "还收获了读书笔记，扮演上升。"))))
			modal_body.add_child(_btn("与老板聊聊最近收来的奇书（免费：阅读扮演）", func():
				_pass_hours(0.4)
				Progression.register_acting("study", 1.2)
				GameState.change_sanity(2.0)
				_local_finish("老板压低声音讲了几个客人来寻禁书的故事，你对神秘圈的暗流多了一分了解（扮演上升）。")))
		"apothecary":
			modal_body.add_child(_btn("配一剂安神草药茶（6 便士：理智+10，疯狂-4，耗时30分钟）", func():
				if GameState.money < 6:
					_local_finish("药剂师摊摊手：药材也是要本钱收来的。")
					return
				GameState.money -= 6
				_pass_hours(0.5)
				GameState.change_sanity(10.0)
				GameState.reduce_madness(4.0)
				_local_finish("苦味药茶入喉，脑海里杂乱的低语安静了不少。理智 +10，疯狂 -4。")))
			modal_body.add_child(_btn("买一小包仪式草药与银粉材料（15 便士：随机神秘材料×2）", func():
				if GameState.money < 15:
					_local_finish("还差几个便士，药剂师不肯赊账。")
					return
				GameState.money -= 15
				var pool := ["mat_ee06ae8b1e", "item_7c654634e1"]
				for mid_m in GameData.items.keys():
					if str(GameData.items[mid_m].get("category", "")) == "mystic_material" and pool.size() < 18:
						pool.append(str(mid_m))
				pool.sort()
				var pick1 := str(pool[absi(int(GameState.playtime)) % pool.size()])
				var pick2 := str(pool[absi(int(GameState.playtime) + 7) % pool.size()])
				GameState.add_item(pick1, 1)
				GameState.add_item(pick2, 1)
				_local_finish("纸包好的两份材料放进背包：%s、%s。" % [str(GameData.item(pick1).get("name", pick1)), str(GameData.item(pick2).get("name", pick2))])))
		"clinic":
			modal_body.add_child(_btn("请医生彻底诊治（10 便士：生命全满、理智+15，耗时1小时）", func():
				if GameState.money < 10:
					_local_finish("医生遗憾地摇头：诊金十便士，请先筹钱。")
					return
				GameState.money -= 10
				_pass_hours(1.0)
				world.player.heal(world.player.hp_max)
				GameState.change_sanity(15.0)
				_local_finish("伤口缝合包扎妥当，烧也退了。生命已恢复满值，理智 +15。")))
			modal_body.add_child(_btn("心理疏导与镇静（8 便士：疯狂-12、理智+20，耗时1小时）", func():
				if GameState.money < 8:
					_local_finish("钱不够，医生只给你倒了一杯免费温水。")
					return
				GameState.money -= 8
				_pass_hours(1.0)
				GameState.reduce_madness(12.0)
				GameState.change_sanity(20.0)
				_local_finish("在医生的引导下说出压在心底的噩梦，醒来后头脑清明。疯狂 -12，理智 +20。")))
		"police":
			modal_body.add_child(_btn("翻看本郡委托告示板（自动接取附近一条未接委托）", func():
				var avail := QuestSystem.available_in_region(GameState.zone_region)
				var picked := ""
				for qid in avail:
					QuestSystem.accept(str(qid))
					picked = str(GameData.quest(str(qid)).get("name", qid))
					break
				if picked == "":
					_local_finish("警员翻了翻登记册：本郡暂时没有新的公开委托，去别的城区看看，或直接调查街上的凶兆线索点。")
				else:
					_local_finish("已在登记册按下手印，接下委托：「%s」（可在任务面板查看导引）" % picked)))
			modal_body.add_child(_btn("向警长缴纳 30 便士疏通关系（提升警局声望，洗清小额罚单）", func():
				if GameState.money < 30:
					_local_finish("警长瞥了你的钱袋一眼，哼了一声没接话。")
					return
				GameState.money -= 30
				GameState.add_reputation("faction_police", 10.0)
				_local_finish("警长在笔记本上划掉了你的名字。警察厅声望 +10。")))
		"theatre":
			modal_body.add_child(_btn("买张票进去看一场正戏（6 便士：理智+20、疯狂-6，耗时2小时）", func():
				if GameState.money < 6:
					_local_finish("检票员不让无票的人进门。")
					return
				GameState.money -= 6
				_pass_hours(2.0)
				GameState.change_sanity(20.0)
				GameState.reduce_madness(6.0)
				Progression.register_acting("entertain", 1.4)
				_local_finish("幕间光影流转，三个小时里你忘了现实的阴冷。理智 +20，疯狂 -6，扮演上升。")))
		"manor":
			modal_body.add_child(_btn("递名帖求见主人社交拜访（4 便士茶礼，有随机得失）", func():
				if GameState.money < 4:
					_local_finish("门房看了眼你寒酸的名帖，没让进门。")
					return
				GameState.money -= 4
				_pass_hours(1.0)
				var luck_roll := (int(GameState.attrs.get("int", 10)) + int(GameState.attrs.get("luck", 10))) % 7
				if luck_roll <= 4:
					var gift := 18 + (absi(int(GameState.playtime)) % 22)
					GameState.money += gift
					Progression.register_acting("social", 1.2)
					_local_finish("客厅里的伯爵夫人很欣赏你的谈吐，临别赠你 %d 便士的谢礼（社交扮演上升）。" % gift)
				else:
					var got_lore := _learn_one_lore("贵族")
					_local_finish("虽然主人不在，你与老管家聊了几句上流社会的忌讳。%s" % (("听闻秘辛：" + got_lore) if got_lore != "" else "（社交扮演上升）"))))
			modal_body.add_child(_btn("在偏厅用茶点（3 便士：饱食+12，理智+5）", func():
				if GameState.money < 3:
					_local_finish("连茶点费都不够，只好起身告辞。")
					return
				GameState.money -= 3
				GameState.hunger = minf(100.0, GameState.hunger + 12.0)
				GameState.change_sanity(5.0)
				_local_finish("黄油司康配伯爵茶：饱食 +12，理智 +5。")))
		"tenement":
			var rent_cost := 0 if EstateSystem.owned_in_region(GameState.zone_region) else 3
			modal_body.add_child(_btn(("回自己在本郡的房产休息（免费）" if rent_cost == 0 else "租下床位睡一晚（3 便士）") + "：生命灵性全满、饱食下降，到次日清晨", func():
				if GameState.money < rent_cost:
					_local_finish("房东太太抱紧账簿：没钱可住不了店。")
					return
				GameState.money -= rent_cost
				var now_m := int(WorldClock.total_minutes)
				var target_next := int(ceil(float(now_m) / 1440.0)) * 1440 + 6 * 60
				WorldClock.fast_forward(maxi(60, target_next - now_m))
				world.player.heal(world.player.hp_max)
				GameState.spirit = GameState.spirit_max
				GameState.change_sanity(10.0)
				_local_finish("在旧羽绒被里沉沉睡到天亮。生命与灵性全满，理智 +10；睡了一夜肚子饿了，记得吃饭。")))
			modal_body.add_child(_btn("替街区跑腿打零工（耗时3小时：赚12–20便士，饱食-10）", func():
				_pass_hours(3.0)
				var earn := 12 + absi(int(GameState.playtime)) % 9
				GameState.money += earn
				GameState.hunger = maxf(0.0, GameState.hunger - 10.0)
				Progression.register_acting("craft", 0.5)
				_local_finish("跑腿送信、替屠夫看摊，三小时后拿到 %d 便士工钱（饱食 -10）。" % earn)))
		"factory":
			modal_body.add_child(_btn("顶一班机器检修工（耗时4小时：赚18–28便士，饱食-14，得材料）", func():
				_pass_hours(4.0)
				var earn := 18 + absi(int(GameState.playtime)) % 11
				GameState.money += earn
				GameState.hunger = maxf(0.0, GameState.hunger - 14.0)
				GameState.add_item("mat_ee06ae8b1e", 1)
				Progression.register_acting("craft", 1.0)
				_local_finish("在轰鸣的活塞与蒸汽里忙了四小时，掌心灵活了不少（工匠扮演上升）：赚得 %d 便士，废料里拣出银粉一份。" % earn)))
			modal_body.add_child(_btn("在废料堆用灵视淘零件（耗10灵性：神秘材料×1，每日限3次）", func():
				if GameState.spirit < 10:
					_local_finish("灵性不够，没法在废铜烂铁里分辨灵性残留。")
					return
				var today := int(WorldClock.day_index())
				var key_u := "factory_scavenge_%d" % today
				if int(GameState.flags.get(key_u, 0)) >= 3:
					_local_finish("今天已经把这片废料场翻遍了，工头挥挥手让你明天再来。")
					return
				GameState.use_spirit(10)
				GameState.flags[key_u] = int(GameState.flags.get(key_u, 0)) + 1
				var pool := ["mat_ee06ae8b1e", "item_7c654634e1"]
				for mid_m in GameData.items.keys():
					if str(GameData.items[mid_m].get("category", "")) == "mystic_material" and pool.size() < 22:
						pool.append(str(mid_m))
				pool.sort()
				var pick1 := str(pool[absi(int(GameState.playtime)) % pool.size()])
				GameState.add_item(pick1, 1)
				_local_finish("在废铜片底下找出一件残留灵性的零件：获得「%s」。" % str(GameData.item(pick1).get("name", pick1)))))
		"museum":
			modal_body.add_child(_btn("买票参观古物展（2 便士：学文献，扮演上升，耗时1小时）", func():
				if GameState.money < 2:
					_local_finish("门票要 2 便士。")
					return
				GameState.money -= 2
				_pass_hours(1.0)
				var got := _learn_one_lore("第四纪")
				Progression.register_acting("study", 1.2)
				_local_finish("玻璃展柜后的铭牌记载着第四纪王朝旧闻。%s" % (got if got != "" else "你静静看完了全部展厅，学识与扮演稳步提升。"))))
		"warehouse":
			modal_body.add_child(_btn("买一只没人认领的盲箱货包（25 便士，开随机材料/子弹，小概率翻车）", func():
				if GameState.money < 25:
					_local_finish("管事拍了拍箱子：二十五便士，买定离手。")
					return
				GameState.money -= 25
				var roll := absi(int(GameState.playtime * 13.0 + GameState.money)) % 10
				if roll <= 1:
					GameState.change_sanity(-5.0)
					_local_finish("撬开木箱一股腐臭扑面而来——里面竟是一团长毛的污秽血肉，恶心得你退后两步（理智 -5）。")
				else:
					var pool := []
					for iid in GameData.items.keys():
						if str(GameData.items[iid].get("category", "")) in ["mystic_material", "ammo", "consumable"] and pool.size() < 40:
							pool.append(str(iid))
					pool.sort()
					if pool.is_empty():
						GameState.money += 30
						_local_finish("箱底滚出一小袋金币抵现：获得 30 便士。")
					else:
						var p1 := str(pool[absi(roll * 11 + int(GameState.playtime)) % pool.size()])
						GameState.add_item(p1, 2)
						_local_finish("运气好！箱子里是「%s」×2，转手就赚了一笔。" % str(GameData.item(p1).get("name", p1)))))
			modal_body.add_child(_btn("帮码头货栈扛包（耗时3小时：赚15–24便士，饱食-12）", func():
				_pass_hours(3.0)
				var earn := 15 + absi(int(GameState.playtime)) % 10
				GameState.money += earn
				GameState.hunger = maxf(0.0, GameState.hunger - 12.0)
				_local_finish("肩膀被麻绳磨得发酸，换来 %d 便士血汗钱（饱食 -12）。" % earn)))
		_:
			modal_body.add_child(_btn("在此歇脚片刻（免费：理智+4）", func():
				GameState.change_sanity(4.0)
				_local_finish("你在角落里坐了一会儿，心情平复了些许。")))


const INTERIOR_NAMES_FALLBACK := {
	"church": "教堂圣殿", "library": "图书馆", "study": "书房讲堂", "bookshop": "旧书店",
	"apothecary": "药剂铺", "clinic": "诊所", "police": "警务所", "theatre": "剧院",
	"manor": "宅邸客厅", "tenement": "公寓出租屋", "factory": "蒸汽工厂", "museum": "博物馆",
	"station": "火车站候车厅", "warehouse": "码头货栈",
}


# ---------------- 祈祷手势面板 ----------------

var _gesture_canvas = null
var _gesture_lbl: Label = null
var _gesture_mode: String = "night"


func open_prayer_gesture(deity_hint: String = "") -> void:
	if deity_hint == "蒸汽与机械之神":
		_gesture_mode = "steam"
	elif deity_hint == "大地母神":
		_gesture_mode = "earth"
	elif deity_hint == "黑夜女神":
		_gesture_mode = "night"
	else:
		# 按当前地图教会判断默认手势
		for ch in ChurchSystem.for_map(str(world.map_id)):
			var pg := str(ch.get("prayer_gesture", ""))
			if pg != "":
				_gesture_mode = pg
				break
	open_panel("prayer_gesture")


func _draw_gesture_body() -> void:
	modal_body.add_child(_h("依原著祈祷手势亲手完成动作——手势本身代表对神灵象征的遵循，每日首次成形可获神恩与好感。", 11, UITheme.C_TEXT_DIM))
	var tabs := _row()
	for t_pair in [["night", "黑夜·绯红之月（点四下）"], ["steam", "蒸汽·三角圣徽（点三下）"], ["earth", "大地母神·虚合双掌（拖动）"]]:
		var mm := str(t_pair[0])
		tabs.add_child(_btn(str(t_pair[1]), func():
			_gesture_mode = mm
			open_panel("prayer_gesture")))
	modal_body.add_child(tabs)
	var guide_text := {
		"night": "原著：「顺时针在胸口点四下构成绯红之月」。请从正上方①开始，依次顺时针点右②、下③、左④。",
		"steam": "原著：「在胸口点三下构成三角圣徽」。请依次点亮上方①、左下②、右下③。",
		"earth": "原著：「双手十指交触，掌心虚含，摆在嘴鼻前」。请按住下方的双掌圣印，拖到胸口上方金色光环中。",
	}
	_gesture_lbl = _h(str(guide_text.get(_gesture_mode, "")), 12, UITheme.C_GOOD)
	modal_body.add_child(_gesture_lbl)
	var wrap := CenterContainer.new()
	modal_body.add_child(wrap)
	_gesture_canvas = load("res://scripts/ui/prayer_canvas.gd").new()
	_gesture_canvas.set_mode(_gesture_mode)
	_gesture_canvas.progress_note.connect(func(txt: String, ok: bool):
		if _gesture_lbl != null and is_instance_valid(_gesture_lbl):
			_gesture_lbl.text = txt
			_gesture_lbl.add_theme_color_override("font_color", UITheme.C_GOOD if ok else Color(1.0, 0.48, 0.42)))
	_gesture_canvas.completed.connect(_on_gesture_completed)
	wrap.add_child(_gesture_canvas)
	var r := _row()
	r.add_child(_btn("重新练一次手势", func(): open_panel("prayer_gesture")))
	r.add_child(_btn("关闭并回到祈祷", func(): open_panel("deities")))
	modal_body.add_child(r)


func _on_gesture_completed() -> void:
	var today := int(WorldClock.day_index())
	var deity_name: String = str({"night": "黑夜女神", "steam": "蒸汽与机械之神", "earth": "大地母神"}.get(_gesture_mode, "黑夜女神"))
	var god := DeitySystem.god_by_name(deity_name)
	QuestSystem.on_action("pray")
	if not god.is_empty():
		var gid := str(god.get("id", ""))
		var last: Dictionary = GameState.flags.get("deity_last_pray", {})
		if int(last.get(gid, -1)) != today:
			last[gid] = today
			GameState.flags["deity_last_pray"] = last
			var f: Dictionary = GameState.flags.get("deity_favor", {})
			f[gid] = int(f.get(gid, 0)) + 2
			GameState.flags["deity_favor"] = f
			GameState.blessing_id = gid
			GameState.blessing_day = today
			GameState.change_sanity(14.0)
			GameState.reduce_madness(5.0)
			GameState.recompute_derived()
			if _gesture_lbl != null and is_instance_valid(_gesture_lbl):
				_gesture_lbl.text = "圣徽成形！%s赐予你三日祝福：好感 +2，理智 +14，疯狂 -5（已记入祈祷，可推进祈祷类任务）。" % deity_name
				_gesture_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45))
			return
	if _gesture_lbl != null and is_instance_valid(_gesture_lbl):
		_gesture_lbl.text = "圣徽再次成形，气息更加平稳（今日该神明的首次神恩已领过；练习仍有助灵性与专注）。"
		_gesture_lbl.add_theme_color_override("font_color", UITheme.C_GOOD)




# ------------------------------------------------------------------ 隐秘组织全录与密谈面板

var _org_deal_id: String = ""
var _org_msg: String = ""
var _aurora_bar = null
var _aurora_stage: int = 1
var _aurora_lbl: Label = null


func open_org_deal(oid: String, in_room: bool = false) -> void:
	_org_deal_id = oid
	_org_msg = ""
	if not in_room:
		# 公开组织或非密室场景打开时说明可直接谈；秘密组织未入会也可看组织概况但接头需进密室
		pass
	open_panel("org_deal")


func _cur_map_group() -> String:
	var mid := TransitSystem.current_station_map(world)
	return TransitSystem.city_group(mid) if mid != "" else ""


func _org_nearby(o: Dictionary) -> bool:
	var maps: Array = o.get("maps", [])
	if maps.is_empty():
		return str(o.get("mechanic", "")) == "sea" and GameState.zone_region == "bayam"
	var cur := TransitSystem.current_station_map(world)
	if cur in maps:
		return true
	var cg := _cur_map_group()
	for m in maps:
		if TransitSystem.city_group(str(m)) == cg and cg != "":
			return true
	return false


func _build_secret_orgs() -> void:
	SecretOrgSystem._reload()
	var nav := _row()
	nav.add_child(_btn("邪神教团突袭", func(): open_panel("cults")))
	nav.add_child(_btn("组织聚会与线人", func(): open_panel("gatherings")))
	nav.add_child(_btn("联络面板（线人暗号）", func(): open_panel("informant")))
	modal_body.add_child(nav)
	modal_body.add_child(_h("共 %d 个官方隐秘组织。已加入组织后，每晋升一阶都会给你常驻属性加成；各组织还有自己的实操玩法（禁语苦修、神使 QTE、人格面具、禁忌之名、借用 1 级封印物等）。" % SecretOrgSystem.all_orgs().size(), 12, UITheme.C_GOLD))
	var hint_map := TransitSystem.current_station_map(world)
	modal_body.add_child(_h("秘密组织接头流程（不是点一下文字）：派线人递暗号 → 地面亮起金色光轨 → 自己走到紫色法阵旁按「交互」→ 进入密室与蒙面接头人面谈。", 11, UITheme.C_TEXT_DIM))

	var near_list: Array = []
	var far_list: Array = []
	for o in SecretOrgSystem.all_orgs():
		if _org_nearby(o) or str(o.get("contact_type", "")) in ["public", "gray_fog"]:
			near_list.append(o)
		else:
			far_list.append(o)
	modal_body.add_child(_h("一、当前城市可接洽的组织（%d 个）" % near_list.size(), 15, UITheme.C_GOLD))
	for o in near_list:
		_org_card(o, true)
	modal_body.add_child(_sep())
	modal_body.add_child(_h("二、异地或需特殊渠道接触的组织（%d 个）" % far_list.size(), 14, UITheme.C_GOLD))
	for o2 in far_list:
		_org_card(o2, false)


func _org_card(o: Dictionary, nearby: bool) -> void:
	var oid := str(o.get("id", ""))
	var ct := str(o.get("contact_type", "secret"))
	var s := SecretOrgSystem.st(oid)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style())
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	card.add_child(vb)
	var title := str(o.get("name", oid))
	if oid == "twilight_hermits" and not bool(GameState.flags.get("taboo_unlocked", false)):
		title = "□□隐士会（禁忌 · 名字被雾气遮住）"
	vb.add_child(_h(title + (" ｜ 已加入：" if bool(s.get("joined", false)) else " ｜ ") + SecretOrgSystem.rank_name(oid), 14, UITheme.C_GOLD))
	vb.add_child(_h("信仰/源头：%s ｜ 创立：%s ｜ 掌握途径：%s" % [str(o.get("patron", "")), str(o.get("founded", "")), str(o.get("pathways_text", ""))], 11, UITheme.C_TEXT_DIM))
	vb.add_child(_h(str(o.get("desc", "")), 11))
	var row := _row()
	if ct == "public":
		row.add_child(_btn("直接交谈/祈祷", func(): open_org_deal(oid, false)))
	elif ct == "gray_fog":
		row.add_child(_btn("进入灰雾聚会", func(): open_panel("gatherings")))
	elif oid == "twilight_hermits":
		row.add_child(_btn("亲手写下禁忌之名（危险！）", func(): _org_taboo_world()))
		if bool(GameState.flags.get("taboo_unlocked", false)):
			row.add_child(_btn("按暗号接头", func(): _org_contact(oid)))
	elif ct == "special":
		row.add_child(_btn("考据救赎蔷薇古徽", func(): open_org_deal(oid, false)))
	elif nearby:
		row.add_child(_btn("派线人联络（%d 便士）" % (0 if bool(s.get("joined", false)) else int(o.get("contact_cost", 8))), func(): _org_contact(oid)))
	else:
		var mnames: Array = []
		for m in (o.get("maps", []) as Array).slice(0, 3):
			mnames.append(str(GameData.fixed_maps.get(str(m), {}).get("name", m)))
		row.add_child(_h("活跃于：" + "、".join(mnames) if mnames.size() > 0 else "行踪极隐秘", 11, UITheme.C_TEXT_DIM))
		row.add_child(_btn("查看班次前往", func(): open_panel("travel")))
	modal_body.add_child(card)


func _org_contact(oid: String) -> void:
	var r := SecretOrgSystem.request_contact(world, oid)
	if not bool(r.get("ok", false)):
		world.notify(str(r.get("message", "无法联络")), "warn")
		return
	match str(r.get("mode", "")):
		"direct":
			open_org_deal(oid, false)
		"gathering":
			open_panel("gatherings")
		_:
			close_panel()
			_aurora_msg_toast(str(r.get("message", "按光轨前往接头点")))


func _aurora_msg_toast(t: String) -> void:
	EventBus.notify(t, "info")


func _org_taboo_world() -> void:
	var r := SecretOrgSystem.utter_taboo_name(world)
	_org_msg = str(r.get("message", ""))
	open_org_deal("twilight_hermits", false)


func _build_org_deal() -> void:
	var oid := _org_deal_id
	var o := SecretOrgSystem.org(oid)
	if o.is_empty():
		modal_body.add_child(_h("组织信息缺失。", 12))
		return
	modal_title.text = "密谈 · " + str(o.get("name", oid))
	var s := SecretOrgSystem.st(oid)
	var joined := bool(s.get("joined", false))
	var rank := int(s.get("rank", 0))
	vb_info_header(o, s, joined, rank)
	if _org_msg != "":
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", _panel_style())
		box.add_child(_h("▸ " + _org_msg, 12, UITheme.C_GOOD))
		modal_body.add_child(box)
	modal_body.add_child(_sep())
	var mech := str(o.get("mechanic", ""))
	if oid == "twilight_hermits":
		modal_body.add_child(_h("「□□隐士会」——名字本身携带隐秘规则。", 13, UITheme.C_GOLD))
		modal_body.add_child(_btn("亲手以灵知写下它的名字（理智 -15，被祂注视 24 小时；若有命运薄雾可反制）", func(): _so_taboo_here()))
		if bool(GameState.flags.get("taboo_unlocked", false)) and not joined:
			modal_body.add_child(_btn("以刚获得的隐秘暗号尝试接头（生成接头点）", func(): _so_request_contact_here(oid)))
	elif mech == "tarot":
		modal_body.add_child(_btn("上灰雾，召开/参与塔罗会", func(): open_panel("gatherings")))
	elif mech == "relic_lore" or oid == "redemption_rose":
		modal_body.add_child(_btn("考据第三纪救赎蔷薇古徽（耗时1小时：得文献 + 贡献，每日一次）", func(): _so_relic_lore(oid)))
	elif not joined:
		modal_body.add_child(_h("尚未加入该组织。入会后将获得常驻属性被动（随阶位提升），并开启专属修炼玩法。", 12, UITheme.C_TEXT_DIM))
		modal_body.add_child(_btn("献上 20 便士见面礼并立下密誓（直接入会）", func(): _so_join_paid(oid)))
		modal_body.add_child(_btn("密誓入会：耗 10 灵性 + 一份银粉献祭信物", func(): _so_join_ritual(oid)))
	else:
		# 已加入：贡献与晋升
		var need := 0
		var r_now := rank
		if r_now < 3:
			need = int(SecretOrgSystem.RANK_THRESHOLDS[r_now + 1])
		var prog := ProgressBar.new()
		prog.custom_minimum_size = Vector2(0, 12)
		prog.show_percentage = false
		prog.max_value = maxf(1.0, float(need if need > 0 else maxi(1, int(s.get("contrib", 0)))))
		prog.value = float(s.get("contrib", 0)) if need > 0 else prog.max_value
		modal_body.add_child(prog)
		var next_txt := "已满阶" if need <= 0 else ("晋升下一阶需 %d 贡献（当前 %d）" % [need, int(s.get("contrib", 0))])
		modal_body.add_child(_h("会内贡献：" + next_txt, 12, UITheme.C_GOLD))
		if need > 0:
			var pr := _row()
			pr.add_child(_btn("申请晋升（%s）" % next_txt, func(): _so_promote(oid)))
			modal_body.add_child(pr)
		var trow := _row()
		trow.add_child(_btn("交付2份材料换贡献", func(): _so_tribute(oid)))
		trow.add_child(_btn("领猎杀密令（+50贡献）", func(): _so_hunt(oid)))
		modal_body.add_child(trow)
		# 派系选择
		if o.get("choices", []).size() > 0:
			modal_body.add_child(_h("派系归属：", 13, UITheme.C_GOLD))
			if str(s.get("choice", "")) == "":
				for ch in o.get("choices", []):
					modal_body.add_child(_h("· " + str(ch.get("name", "")) + "：" + str(ch.get("desc", "")), 11, UITheme.C_TEXT_DIM))
					modal_body.add_child(_btn("宣誓加入「" + str(ch.get("name", "")) + "」", func(cid = str(ch.get("id", ""))): _so_choose(oid, cid)))
			else:
				modal_body.add_child(_h("当前已效忠派系分支：%s（阵营被动持续生效）" % str(s.get("choice", "")), 11, UITheme.C_GOOD))
		# 组织专属玩法
		modal_body.add_child(_h("组织专属玩法", 14, UITheme.C_GOLD))
		match mech:
			"silence":
				modal_body.add_child(_btn("开启「窥秘人禁语苦修」（3 游戏日静默内省，期间灵性+12%且持续回灵，圆满后永久加灵性）", func(): _so_vow()))
			"qte":
				modal_body.add_child(_h("神性试炼：指针进入金色区域瞬间按「定住」，共三关，金区一关比一关窄、指针越来越快。", 11, UITheme.C_TEXT_DIM))
				modal_body.add_child(_btn("开始神性试炼 QTE（通过 3 关永久攻击 +2%，可叠 5 层）", func(): open_aurora_qte()))
			"mask":
				modal_body.add_child(_h("人格面具气场（持续 24 游戏小时，可随时换戴）：", 11, UITheme.C_TEXT_DIM))
				for m in SecretOrgSystem.MASKS:
					modal_body.add_child(_btn("戴上「%s」：%s" % [str(m["name"]), str(m["desc"])], func(mid = str(m["id"])): _so_mask(mid)))
				modal_body.add_child(_sep())
				modal_body.add_child(_h("评议团 1 级封印物执掌（%s）" % ("已获资格" if rank >= 3 else "需晋升到第 4 阶「评议团委员」"), 12, UITheme.C_GOLD))
				for rid in SecretOrgSystem.LEVEL1_BORROWS:
					var it := GameData.item(rid)
					var idesc := str(it.get("desc", "")).substr(0, 54)
					modal_body.add_child(_h("%s：%s" % [str(it.get("name", rid)), idesc], 11))
					modal_body.add_child(_btn("抵押 80 贡献借出「%s」（3 游戏日后归还，自带原著代价）" % str(it.get("name", rid)), func(x = rid): _so_borrow(x)))
			"mist":
				modal_body.add_child(_btn("开启反占卜命运薄雾（耗15灵性：12小时移速+5%，免疫禁忌之名窥视）", func(): _so_mist()))
			"sea":
				modal_body.add_child(_btn("公开向海神祈祷（耗5灵性：大幅回灵、生命+25%、海神庇佑12小时）", func(): _so_sea()))
			_:
				modal_body.add_child(_btn("在接头人指导下进行秘法冥想（耗20分钟：灵性回复+扮演）", func(): _so_meditate(oid)))
	modal_body.add_child(_sep())
	var foot := _row()
	foot.add_child(_btn("继续查看组织名录", func(): open_panel("secret_orgs")))
	if world != null and str(world.mode) == "interior":
		foot.add_child(_btn("起身推门离开密室", func(): close_panel(); world.exit_interior()))
	modal_body.add_child(foot)


func vb_info_header(o: Dictionary, s: Dictionary, joined: bool, rank: int) -> void:
	modal_body.add_child(_h("信仰/源头：%s ｜ 途径：%s ｜ 创立：%s" % [str(o.get("patron", "")), str(o.get("pathways_text", "")), str(o.get("founded", ""))], 11, UITheme.C_TEXT_DIM))
	modal_body.add_child(_h(str(o.get("desc", "")), 12))
	modal_body.add_child(_h("你的身份：%s" % SecretOrgSystem.rank_name(str(o.get("id", ""))), 13, UITheme.C_GOLD))


# ---------------- 单行回调辅助方法（确保括号干净） ----------------

func _so_refresh_msg(res: Dictionary) -> void:
	_org_msg = str(res.get("message", ""))
	Sfx.play("confirm" if bool(res.get("ok", false)) else "error", 0.6)
	if bool(res.get("ok", false)):
		Sfx.haptic("tap")
	GameState.recompute_derived()
	if world != null and world.get("player") != null:
		world.player.sync_from_state()
	if modal.visible and current_panel == "org_deal":
		_refresh_panel()
	else:
		open_panel("org_deal")

func _so_join_paid(oid: String) -> void:
	if GameState.money < 20:
		_so_refresh_msg({"ok": false, "message": "见面礼需要 20 便士，你的钱袋不够。"})
		return
	GameState.money -= 20
	_so_refresh_msg(SecretOrgSystem.join_org(oid))

func _so_join_ritual(oid: String) -> void:
	if GameState.spirit < 10.0 or not GameState.has_item("mat_ee06ae8b1e", 1):
		_so_refresh_msg({"ok": false, "message": "需要 10 点灵性与 1 份银粉作为密誓信物。"})
		return
	GameState.use_spirit(10.0)
	GameState.remove_item("mat_ee06ae8b1e", 1)
	if world != null and world.has_method("spawn_effect"):
		world.spawn_effect("ritual", world.player.position, 60.0, Color(0.7, 0.4, 1.0, 0.7), 1.5)
	_so_refresh_msg(SecretOrgSystem.join_org(oid))

func _so_promote(oid: String) -> void:
	_so_refresh_msg(SecretOrgSystem.promote(oid))

func _so_tribute(oid: String) -> void:
	_so_refresh_msg(SecretOrgSystem.deliver_tribute(oid))

func _so_hunt(oid: String) -> void:
	_so_refresh_msg(SecretOrgSystem.start_hunt(oid, 3))

func _so_choose(oid: String, cid: String) -> void:
	_so_refresh_msg(SecretOrgSystem.choose_side(oid, cid))

func _so_vow() -> void:
	_so_refresh_msg(SecretOrgSystem.start_silence_vow())

func _so_mask(mid: String) -> void:
	_so_refresh_msg(SecretOrgSystem.use_mask(mid))

func _so_borrow(rid: String) -> void:
	_so_refresh_msg(SecretOrgSystem.borrow_relic(rid))

func _so_mist() -> void:
	_so_refresh_msg(SecretOrgSystem.toggle_fate_mist())

func _so_sea() -> void:
	_so_refresh_msg(SecretOrgSystem.sea_prayer())

func _so_meditate(oid: String) -> void:
	WorldClock.fast_forward(20)
	TransitSystem.player_restore_spirit(18.0)
	Progression.register_acting("ritual", 0.8)
	SecretOrgSystem.add_contrib(oid, 6)
	_so_refresh_msg({"ok": true, "message": "在接头人的节奏提示下完成二十分钟冥想说辞校准：灵性 +18，扮演上升，贡献 +6。"})

func _so_relic_lore(oid: String) -> void:
	var today := int(WorldClock.day_index())
	if int(GameState.flags.get("relic_lore_day", -1)) == today:
		_so_refresh_msg({"ok": false, "message": "今天的第三纪残卷已经研读完，再读只会徒增疯狂。明天再来。"})
		return
	GameState.flags["relic_lore_day"] = today
	WorldClock.fast_forward(60)
	GameState.change_sanity(-2.0)
	var got := _learn_one_lore("第三纪")
	SecretOrgSystem.add_contrib(oid, 25)
	_so_refresh_msg({"ok": true, "message": "你对着救赎蔷薇的残破壁画拓本做了比对。%s 考据进度 +25。" % (got if got != "" else "你对第三纪救赎蔷薇的了解更深了")})

func _so_taboo_here() -> void:
	_so_refresh_msg(SecretOrgSystem.utter_taboo_name(world))

func _so_request_contact_here(oid: String) -> void:
	var r := SecretOrgSystem.request_contact(world, oid)
	if bool(r.get("ok", false)) and str(r.get("mode", "")) == "point":
		close_panel()
		if world != null and str(world.mode) == "interior":
			world.exit_interior()
		world.notify(str(r.get("message", "")), "info")
	else:
		_so_refresh_msg(r)


# ---------------- 极光会 QTE ----------------

func open_aurora_qte() -> void:
	_aurora_stage = 1
	open_panel("aurora_qte")


func _build_aurora_qte() -> void:
	modal_title.text = "极光会 · 神性试炼（第 %d / 3 关）" % _aurora_stage
	modal_body.add_child(_h("原著：人生是一场精神旅行，精神足够坚韧、承受住一次又一次的试炼就能积攒神性。看准时机让指针落入金色区域！", 11, UITheme.C_TEXT_DIM))
	_aurora_lbl = _h("金区宽度与指针速度随关卡变化——盯紧指针，别被呼吸声骗了。", 12, UITheme.C_GOLD)
	modal_body.add_child(_aurora_lbl)
	_aurora_bar = load("res://scripts/ui/qte_bar.gd").new()
	if _aurora_stage == 1:
		_aurora_bar.zone_w = 0.24
		_aurora_bar.speed = 1.15
	elif _aurora_stage == 2:
		_aurora_bar.zone_w = 0.18
		_aurora_bar.speed = 1.5
	else:
		_aurora_bar.zone_w = 0.13
		_aurora_bar.speed = 1.85
	_aurora_bar.zone_start = 0.18 + float(_aurora_stage % 3) * 0.22
	modal_body.add_child(_aurora_bar)
	modal_body.add_child(_btn("定住！（命中金色区域进入下一关）", func(): _aurora_try_hit()))
	modal_body.add_child(_btn("放弃试炼（按已通关数结算）", func(): _aurora_finish_now()))


func _aurora_try_hit() -> void:
	if _aurora_bar == null or not bool(_aurora_bar.active):
		return
	_aurora_bar.active = false
	var ok: bool = _aurora_bar.hit()
	if ok:
		Sfx.play("confirm", 0.8)
		_aurora_stage += 1
		if _aurora_stage > 3:
			_aurora_finish_now()
		else:
			open_panel("aurora_qte")
	else:
		Sfx.play("hit_heavy", 0.6)
		_aurora_finish_now()


func _aurora_finish_now() -> void:
	# 按已通过关数结算（当前正在挑战而未命中的这一关卡不计入）
	var passed := maxi(0, _aurora_stage - 1)
	var r := SecretOrgSystem.complete_aurora_trial(passed)
	_org_msg = str(r.get("message", ""))
	open_org_deal("aurora_order", true)


# ================================================================== 1.2.7 日常生活深化（场景内真实操作）

var _artifact_tab: String = "sealed"
var _meal_widget: PanelContainer = null
var _meal_title: Label = null
var _meal_hint: Label = null
var _meal_bar: ProgressBar = null
var _meal_right_btn: Button = null
var _time_scale_label: Label
var _cook_widget: PanelContainer = null
var _cook_label: Label = null
var _cook_bar: ProgressBar = null
var _cook_btns_row: HBoxContainer = null
var _cook_phase: String = ""
var _cook_t: float = 0.0
var _cook_dur: float = 2.6
var _cook_recipe_id: String = ""
var _cook_auto_buy: bool = false
var _cook_out_id: String = ""
var _cook_done_hold: float = 0.0
var _sleep_layer: ColorRect = null
var _sleep_label: Label = null
var _sleep_t: float = 0.0
var _btn_mount_carriage: Button = null
var _diary_item_id: String = ""
var _diary_res: Dictionary = {}
var _paper_issue: Dictionary = {}
var _card_state: Dictionary = {}
var _card_stake: int = 50
var _card_settled: bool = false
var _card_msg: String = ""


func _ensure_daily_widgets() -> void:
	if _meal_widget != null and is_instance_valid(_meal_widget):
		return
	if root == null:
		return
	# ---- 餐桌吃菜组件 ----
	_meal_widget = PanelContainer.new()
	_meal_widget.add_theme_stylebox_override("panel", _panel_style())
	_meal_widget.visible = false
	_meal_widget.mouse_filter = Control.MOUSE_FILTER_STOP
	var mh := HBoxContainer.new()
	mh.add_theme_constant_override("separation", 8)
	var mic := TextureRect.new()
	mic.custom_minimum_size = Vector2(64, 64)
	mic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mic.name = "DishIcon"
	mh.add_child(mic)
	var mv := VBoxContainer.new()
	mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mv.add_theme_constant_override("separation", 3)
	_meal_title = _h("桌上的热菜", 13, UITheme.C_GOLD)
	_meal_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_meal_title.custom_minimum_size = Vector2(170, 0)
	mv.add_child(_meal_title)
	_meal_bar = ProgressBar.new()
	_meal_bar.custom_minimum_size = Vector2(150, 10)
	_meal_bar.show_percentage = false
	_meal_bar.max_value = 5.0
	_meal_bar.value = 5.0
	mv.add_child(_meal_bar)
	_meal_hint = _h("趁热吃，口感最好", 10, UITheme.C_TEXT_DIM)
	mv.add_child(_meal_hint)
	mh.add_child(mv)
	var mbtns := VBoxContainer.new()
	mbtns.add_theme_constant_override("separation", 5)
	var bite_b := _btn("吃一口", func(): _ui_bite())
	bite_b.custom_minimum_size = Vector2(84, 38)
	bite_b.name = "BiteButton"
	mbtns.add_child(bite_b)
	_meal_right_btn = _btn("离席", func(): _ui_leave_table())
	_meal_right_btn.custom_minimum_size = Vector2(84, 30)
	mbtns.add_child(_meal_right_btn)
	mh.add_child(mbtns)
	_meal_widget.add_child(mh)
	root.add_child(_meal_widget)

	# ---- 做菜锅具进度组件 ----
	_cook_widget = PanelContainer.new()
	_cook_widget.add_theme_stylebox_override("panel", _panel_style())
	_cook_widget.visible = false
	_cook_widget.mouse_filter = Control.MOUSE_FILTER_STOP
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 5)
	_cook_label = _h("铸铁锅里咕嘟冒泡……", 13, UITheme.C_GOLD)
	cv.add_child(_cook_label)
	_cook_bar = ProgressBar.new()
	_cook_bar.custom_minimum_size = Vector2(380, 12)
	_cook_bar.show_percentage = false
	cv.add_child(_cook_bar)
	_cook_btns_row = _row()
	_cook_btns_row.visible = false
	_cook_btns_row.add_child(_btn("端去餐桌坐下吃", func(): _ui_eat_cooked_dish()))
	_cook_btns_row.add_child(_btn("收进食盒（放背包）", func(): _finish_cook_widget_hide()))
	cv.add_child(_cook_btns_row)
	_cook_widget.add_child(cv)
	root.add_child(_cook_widget)

	# ---- 驾驶马车按钮（居中、位于翻页键上方，不遮挡摇杆和技能键） ----
	_btn_mount_carriage = _btn("驾驶私人马车", func(): _ui_toggle_carriage())
	_btn_mount_carriage.custom_minimum_size = Vector2(126, 32)
	_btn_mount_carriage.visible = false
	root.add_child(_btn_mount_carriage)

	# ---- 入睡转场黑场 ----
	_sleep_layer = ColorRect.new()
	_sleep_layer.color = Color(0.03, 0.04, 0.08, 0.96)
	_sleep_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sleep_layer.visible = false
	_sleep_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	var sc := CenterContainer.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 14)
	var moon := TextureRect.new()
	moon.texture = Art.ability_icon({"icon": "ab_dream"})
	moon.custom_minimum_size = Vector2(84, 84)
	moon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	moon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sv.add_child(moon)
	_sleep_label = _h("夜色合拢，你在自家的床上沉沉睡去……\n清晨，雾霭与远处的教堂钟声一起漫进窗户。", 16, UITheme.C_GOLD)
	_sleep_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sv.add_child(_sleep_label)
	sc.add_child(sv)
	_sleep_layer.add_child(sc)
	root.add_child(_sleep_layer)


func _daily_widgets_tick(delta: float) -> void:
	_ensure_daily_widgets()
	if _meal_widget == null or not is_instance_valid(_meal_widget):
		return
	var modal_open: bool = modal != null and modal.is_visible_in_tree()
	var vs := get_viewport().get_visible_rect().size
	# 餐桌组件位置（顶部居中，低于状态条、高于顶部横幅）
	_meal_widget.position = Vector2(vs.x * 0.5 - 215.0, 10.0)
	_meal_widget.size = Vector2(430, 96)
	var sitting: bool = GameState.flags.get("sitting_at_table", false) and world != null and is_instance_valid(world.get("_meal_node")) and world.get("_meal_node") != null
	_meal_widget.visible = sitting and not modal_open and _cook_phase != "cooking" and _sleep_t <= 0.0
	if sitting:
		var left: int = int(world.get("_meal_bites"))
		var iid: String = str(world.get("_meal_item_id"))
		_meal_title.text = str(GameData.item(iid).get("name", iid))
		_meal_bar.value = float(left)
		_meal_hint.text = "还剩 %d 口（每口吃一口都回饱食）" % left
		_meal_right_btn.text = "打包离席" if bool(world.get("_meal_from_bag")) else "放下刀叉离席"
	# 做菜进度条与锅内蒸汽音效演出
	if _cook_phase == "cooking":
		_cook_t += delta
		var ratio := clampf(_cook_t / _cook_dur, 0.0, 1.0)
		_cook_widget.position = Vector2(vs.x * 0.5 - 205.0, 10.0)
		_cook_widget.size = Vector2(450, 108)
		_cook_widget.visible = not modal_open
		_cook_bar.visible = true
		_cook_bar.value = ratio * 100.0
		_cook_btns_row.visible = false
		_cook_label.text = "炉火正旺，油花滋滋作响…… 烹饪中 %d%%（看厨房里的锅在冒热气）" % int(round(ratio * 100.0))
		if world and world.has_method("spawn_effect") and randf() < delta * 4.0:
			var stove_p: Vector2 = world.player.position + Vector2(30, -24)
			world.spawn_effect("cast", stove_p, 24.0, Color(0.95, 0.85, 0.65, 0.35), 0.9)
		if _cook_t >= _cook_dur:
			_cook_phase = "done"
			var res: Dictionary = DailyLifeSystem.cook_now(_cook_recipe_id, _cook_auto_buy)
			if bool(res.get("ok", false)):
				_cook_out_id = str(res.get("out", ""))
				_cook_label.text = "出锅了！%s（点右边可直接端到餐桌趁热吃）" % str(res.get("message", ""))
				Sfx.play("bell", 0.7)
				Sfx.haptic("tap")
				if world and world.has_method("float_text"):
					world.float_text(world.player.position + Vector2(0, -44), "热菜出锅！", Color(1.0, 0.85, 0.42), 15)
			else:
				_cook_out_id = ""
				_cook_label.text = "没能做成：" + str(res.get("message", "食材不足"))
				Sfx.play("error", 0.8)
			_cook_bar.visible = false
			_cook_btns_row.visible = true
			_cook_widget.visible = not modal_open
			_cook_done_hold = 8.0
	elif _cook_phase == "done":
		_cook_done_hold -= delta
		_cook_widget.position = Vector2(vs.x * 0.5 - 205.0, 10.0)
		_cook_widget.size = Vector2(450, 108)
		_cook_widget.visible = not modal_open and _sleep_t <= 0.0
		if _cook_done_hold <= 0.0:
			_cook_phase = ""
			_cook_widget.visible = false
	else:
		if _cook_widget != null and _cook_phase != "cooking":
			_cook_widget.visible = false

	# 驾车按钮位置与状态（翻页键 y = vs.y-154 上方留空处）
	_btn_mount_carriage.position = Vector2(vs.x * 0.5 - 63.0, vs.y - 200.0)
	var can_show_mount: bool = world != null and str(world.mode) in ["fixed", "overworld"] \
		and not bool(GameState.flags.get("in_transit", false)) \
		and not EstateSystem.best_carriage().is_empty() \
		and not sitting and _cook_phase != "cooking" and _sleep_t <= 0.0 and not modal_open
	_btn_mount_carriage.visible = can_show_mount
	if can_show_mount:
		_btn_mount_carriage.text = "下车步行" if bool(GameState.flags.get("riding_carriage", false)) else "驾驶私人马车"
	# 睡眠转场
	if _sleep_t > 0.0:
		_sleep_t -= delta
		_sleep_layer.visible = true
		_sleep_layer.modulate.a = clampf(_sleep_t / 0.8, 0.0, 1.0) if _sleep_t < 0.8 else 1.0
		if _sleep_t <= 0.0:
			_sleep_layer.visible = false


func show_meal_widget() -> void:
	_ensure_daily_widgets()
	refresh_meal_widget()


func refresh_meal_widget() -> void:
	if _meal_widget != null and is_instance_valid(_meal_widget):
		_meal_widget.visible = true


func hide_meal_widget() -> void:
	if _meal_widget != null and is_instance_valid(_meal_widget):
		_meal_widget.visible = false


func _ui_bite() -> void:
	if world and world.has_method("take_meal_bite"):
		var r: Dictionary = world.take_meal_bite()
		if not bool(r.get("ok", false)):
			EventBus.notify(str(r.get("message", "")), "warn")
		refresh_meal_widget()


func _ui_leave_table() -> void:
	if world and world.has_method("end_seated_meal"):
		var pack := bool(world.get("_meal_from_bag"))
		world.end_seated_meal(pack)
	hide_meal_widget()


func _ui_toggle_carriage() -> void:
	if world == null:
		return
	if bool(GameState.flags.get("riding_carriage", false)):
		world.dismount_carriage(false)
	else:
		var r: Dictionary = world.mount_carriage()
		if not bool(r.get("ok", false)):
			EventBus.notify(str(r.get("message", "")), "warn")


func try_sleep_at_home(prop_id: String, preview: bool = false) -> bool:
	if preview:
		EventBus.notify("样板房不能过夜。签了购房契约这里才是你的卧室。", "warn")
		return false
	var r: Dictionary = DailyLifeSystem.sleep_now(prop_id)
	if not bool(r.get("ok", false)):
		EventBus.notify(str(r.get("message", "")), "warn")
		return false
	_ensure_daily_widgets()
	_sleep_t = 2.6
	_sleep_layer.modulate.a = 1.0
	_sleep_layer.visible = true
	Sfx.play("door", 0.8)
	Sfx.play("levelup", 0.4)
	Sfx.haptic("tap")
	if world and world.has_method("float_text"):
		world.float_text(world.player.position + Vector2(0, -46), "神清气爽 · 理智+26", UITheme.C_GOOD, 14)
	return true


# ------------------------------------------------------------------ 房产样板间与契约

func _estate_view_model(pid: String) -> void:
	var d := EstateSystem.property_def(pid)
	if d.is_empty() or world == null:
		return
	if world.mode == "interior":
		world.exit_interior()
	if world.mode != "fixed":
		EventBus.notify("请先来到城市街道再推门看样板房（不要跨图瞬移）。", "warn")
		return
	close_panel()
	world.enter_interior("home", {"id": "model_" + pid, "name": str(d["name"]) + " · 样板房", "prop_id": pid, "preview": not EstateSystem.owns_property(pid)})


func _estate_guide_home() -> void:
	close_panel()
	if world == null or world.mode != "fixed":
		return
	var best_pos := Vector2.INF
	var best_d := 1.0e20
	for d in world.get("_building_doors"):
		if str(d.get("kind", "")) in ["manor", "tenement"]:
			var dp: Vector2 = d["pos"]
			var dist := dp.distance_to(world.player.position)
			if dist < best_d:
				best_d = dist
				best_pos = dp
	if best_pos != Vector2.INF:
		world.set_waypoint(best_pos, "我家宅门")
		EventBus.notify("金色引路光轨已指向本城宅门。用摇杆跟着光轨走过去，推门就会回到自己家。", "good")
	else:
		EventBus.notify("本城暂时没有可直达的宅邸门牌——推开任意宅邸或公寓门即可回自己家。", "info")


func _sign_contract_in_home(pid: String) -> void:
	var r: Dictionary = EstateSystem.buy_property(pid)
	if bool(r.get("ok", false)):
		Sfx.play("coin")
		Sfx.play("levelup", 0.5)
		Sfx.haptic("tap")
		WorldClock.fast_forward(60)
		_local_poi["preview"] = false
		_local_poi["name"] = str(EstateSystem.property_def(pid).get("name", "自家宅邸"))
		if world != null:
			world.home_preview = false
			world.zone_name = str(_local_poi["name"])
			world.notify("契约有皇家公证处印鉴，钥匙归你！这张床、这口锅从现在起都是你的了。", "good")
		_local_finish("✒ 合同已生效：你付清了全部房款，正式成为这套房产的主人。现在就能在这张床上睡觉、在灶台上做饭了。", "levelup")
	else:
		Sfx.play("error")
		_local_finish(str(r.get("message", "购房未成交")), "error")


# ------------------------------------------------------------------ 厨房做菜

func _build_kitchen() -> void:
	modal_title.text = "私人厨房 · 铸铁灶台与铜炖锅"
	var banner := TextureRect.new()
	banner.custom_minimum_size = Vector2(0, 120)
	banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	banner.texture = Art.ui_texture("bg_home_hearth")
	modal_body.add_child(banner)
	modal_body.add_child(_h("厨房炉火正旺 ｜ 厨艺熟练度：%d 级（每做一道菜 +1 经验，高熟练度有更多概率一锅多出一份）" % int(GameState.flags.get("cook_skill", 0)), 13, UITheme.C_GOLD))
	modal_body.add_child(_h("点「开火下锅」后关掉菜单，你会看到自家灶台上的锅冒热气、听到油煎声与进度条——出锅的热菜直接放进背包，可端到餐桌趁热吃。", 11, UITheme.C_TEXT_DIM))
	modal_body.add_child(_sep())
	for r in DailyLifeSystem.RECIPES:
		var rid := str(r["id"])
		var out_it := GameData.item(str(r["out"]))
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _panel_style())
		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 4)
		var h := _row()
		var ic := TextureRect.new()
		ic.custom_minimum_size = Vector2(52, 52)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture = Art.item_icon(str(r["out"]))
		h.add_child(ic)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 2)
		v.add_child(_h("%s（每份饱食+%d 生命+%d 理智+%d 灵性+%d）" % [str(out_it.get("name", r["name"])),
			int(float(out_it.get("food_value", 0))), int(float(out_it.get("heal", 0))),
			int(float(out_it.get("sanity", 0))), int(float(out_it.get("spirit", 0)))], 13))
		v.add_child(_h(str(r.get("desc", "")) + "  耗时 %d 分钟" % int(r["minutes"]), 10, UITheme.C_TEXT_DIM))
		h.add_child(v)
		vbox.add_child(h)
		# 食材清单（有/需，绿色充足红色缺少）
		var ir := _row()
		var ing: Dictionary = r["ing"]
		var idx_i := 0
		for mid in ing.keys():
			var have := GameState.inventory.count_of(str(mid))
			var need := int(ing[mid])
			var it_ing := GameData.item(str(mid))
			var row_ing := _row()
			row_ing.add_theme_constant_override("separation", 2)
			var iic := TextureRect.new()
			iic.custom_minimum_size = Vector2(26, 26)
			iic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			iic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			iic.texture = Art.item_icon(str(mid))
			row_ing.add_child(iic)
			row_ing.add_child(_h("%s %d/%d" % [str(it_ing.get("name", mid)), have, need], 10,
				UITheme.C_GOOD if have >= need else Color(0.95, 0.5, 0.45)))
			ir.add_child(row_ing)
			idx_i += 1
		vbox.add_child(ir)
		var br := _row()
		var miss := DailyLifeSystem.missing_ingredients(rid)
		if miss.is_empty():
			br.add_child(_btn("生火下锅做这道菜", func(x = rid): _start_cooking(x, false)))
		else:
			var quote := DailyLifeSystem.buy_missing_quote(rid)
			br.add_child(_btn("让厨房伙计代购缺料下锅（补 %d 便士）" % quote, func(x = rid): _start_cooking(x, true)))
		vbox.add_child(br)
		card.add_child(vbox)
		modal_body.add_child(card)


func _start_cooking(rid: String, auto_buy: bool) -> void:
	var chk := DailyLifeSystem.can_cook(rid, auto_buy)
	if not bool(chk.get("ok", false)):
		Sfx.play("error")
		EventBus.notify(str(chk.get("message", "不能下锅")), "warn")
		return
	_ensure_daily_widgets()
	_cook_recipe_id = rid
	_cook_auto_buy = auto_buy
	_cook_phase = "cooking"
	_cook_t = 0.0
	_cook_dur = 2.6
	close_panel()
	# 角色站到家灶台边看着锅
	if world != null and str(world.mode) == "interior" and str(world.interior_kind) == "home":
		var stand := Vector2(17.8, 5.2) * 32.0
		if world.is_walkable(stand):
			world.player.position = stand
			world.player.facing = Vector2(0, -1)
	Sfx.play("stove_light", 0.85)
	Sfx.play("sizzle", 0.7)
	Sfx.haptic("tap")


func _ui_eat_cooked_dish() -> void:
	var out_id := _cook_out_id
	_finish_cook_widget_hide()
	if out_id == "" or world == null:
		return
	if str(world.mode) == "interior" and str(world.interior_kind) in ["restaurant", "tavern", "home"]:
		_dine_serve_bag(out_id)
	else:
		open_panel("inventory")


func _finish_cook_widget_hide() -> void:
	_cook_phase = ""
	if _cook_widget != null and is_instance_valid(_cook_widget):
		_cook_widget.visible = false


# ------------------------------------------------------------------ 罗塞尔日记阅读器与书架

func _diary_collected_count() -> int:
	var n := 0
	for did in DailyLifeSystem.diary_ids():
		if bool(GameState.flags.get("diary_read_" + str(did), false)) or GameState.has_item(str(did)):
			n += 1
	return n


func _buy_and_open_diary() -> void:
	var r: Dictionary = DailyLifeSystem.buy_random_diary(6)
	if not bool(r.get("ok", false)):
		Sfx.play("error")
		_local_finish(str(r.get("message", "")), "error")
		return
	Sfx.play("page")
	open_diary(str(r.get("item_id", "")))


func open_diary(iid: String) -> void:
	_diary_item_id = iid
	_diary_res = DailyLifeSystem.read_diary(iid)
	Sfx.play("page", 0.8)
	open_panel("roselle_reader")


func _build_roselle_reader() -> void:
	var title_s := str(_diary_res.get("title", "罗塞尔日记残页"))
	modal_title.text = "罗塞尔日记 · 汉字手书" if not bool(_diary_res.get("native", false)) else "无法理解的方块天书"
	var wrap := Control.new()
	wrap.custom_minimum_size = Vector2(800, 400)
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := TextureRect.new()
	bg.texture = Art.ui_texture("bg_diary_parchment")
	bg.position = Vector2.ZERO
	bg.size = Vector2(800, 400)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(bg)
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.scroll_active = true
	rt.position = Vector2(76, 40)
	rt.size = Vector2(648, 320)
	rt.add_theme_font_size_override("normal_font_size", 14)
	rt.add_theme_font_size_override("bold_font_size", 15)
	rt.add_theme_color_override("default_color", Color(0.22, 0.13, 0.07, 1))
	rt.add_theme_color_override("font_color", Color(0.22, 0.13, 0.07, 1))
	var body_txt := str(_diary_res.get("body", "")).replace("[", "［").replace("]", "］")
	var gains_s := str(_diary_res.get("gains", "")).replace("[", "［").replace("]", "］")
	var date_txt := str(_diary_res.get("date", ""))
	var header := "罗塞尔手书残页 · %s（中文原稿）" % date_txt if not bool(_diary_res.get("native", false)) else "陌生文字残页（无法解读）"
	rt.text = "[center][b]%s[/b]\n[b]%s[/b][/center]\n\n%s\n\n[color=#5a2b12][b]✦ %s[/b][/color]" % [title_s, header, body_txt, gains_s]
	wrap.add_child(rt)
	modal_body.add_child(wrap)
	var row := _row()
	if world != null and str(world.interior_kind) in ["bookshop", "library"]:
		row.add_child(_btn("收好这页，再花 6 便士淘下一篇", func(): _buy_and_open_diary()))
	row.add_child(_btn("翻看收藏架上的其他残页", func(): open_panel("roselle_shelf")))
	row.add_child(_btn("收好手稿，合上纸页", func(): close_panel()))


func _build_roselle_shelf() -> void:
	modal_title.text = "罗塞尔日记收藏架"
	modal_body.add_child(_h("罗塞尔用汉语汉字写日记——这个世界除了来自地球的老乡，几乎没人识得。已研读 %d / 10 篇。收集购买过的页会被永久记入你的私人书架，即使把手稿转赠他人也能回来重读。" % _diary_collected_count(), 12, UITheme.C_TEXT_DIM))
	modal_body.add_child(_btn("淘一页未读的新手稿（6 便士，自动展开阅读）", func(): _buy_and_open_diary()))
	modal_body.add_child(_sep())
	for d in DailyLifeSystem.DIARIES:
		var did := str(d["id"])
		var have: bool = GameState.has_item(did) or bool(GameState.flags.get("diary_read_" + did, false))
		var read_flag: bool = bool(GameState.flags.get("diary_read_" + did, false))
		var row := _row()
		row.add_child(_h(("◆ " if read_flag else "◇ ") + str(d["title"]), 12, UITheme.C_GOLD if read_flag else (UITheme.C_TEXT if have else UITheme.C_TEXT_DIM)))
		if have:
			row.add_child(_btn("展开阅读", func(x = did): open_diary(x)))
		else:
			row.add_child(_h("未收集", 11, UITheme.C_TEXT_DIM))
		modal_body.add_child(row)


# ------------------------------------------------------------------ 早报

func _buy_newspaper_now() -> void:
	var r: Dictionary = DailyLifeSystem.buy_newspaper()
	if not bool(r.get("ok", false)):
		Sfx.play("error")
		_local_finish(str(r.get("message", "")), "error")
		return
	_paper_issue = r.get("issue", {})
	Sfx.play("coin")
	open_panel("newspaper")


func _build_newspaper() -> void:
	if _paper_issue.is_empty():
		_paper_issue = GameState.flags.get("last_newspaper_issue", DailyLifeSystem.build_issue(false))
	modal_title.text = str(_paper_issue.get("masthead", "早报")) + " · 第 %s 期" % str(_paper_issue.get("date", ""))
	# 报纸刊头
	var mast := PanelContainer.new()
	var msb := _panel_style()
	msb.bg_color = Color(0.89, 0.86, 0.77, 1)
	msb.border_color = Color(0.25, 0.22, 0.18, 1)
	mast.add_theme_stylebox_override("panel", msb)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 2)
	var m1 := _h("【 %s 】" % str(_paper_issue.get("masthead", "早报")), 22, Color(0.15, 0.12, 0.1, 1))
	m1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(m1)
	var m2 := _h("%s ｜ 定价：1 便士 ｜ 鲁恩王国公共印刷所承印" % str(_paper_issue.get("date", "")), 11, Color(0.3, 0.26, 0.2, 1))
	m2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(m2)
	mast.add_child(mv)
	modal_body.add_child(mast)
	modal_body.add_child(_h("头条：" + str(_paper_issue.get("headline", "")), 15, UITheme.C_GOLD))
	modal_body.add_child(_sep())
	# 三栏新闻卡
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 10)
	var c1 := _paper_col("财经与股市风向", str(_paper_issue.get("tip_article", "")) + "\n\n实时牌价摘抄：\n" + "\n".join(_paper_issue.get("fin_lines", [])), 272)
	cols.add_child(c1)
	var today_active := int(GameState.flags.get("stock_tip_day", -99)) == int(WorldClock.day_index())
	(c1.get_child(0) as VBoxContainer).add_child(_h("✦ 本报今日风向加成已写入行情模型（今日内每小时额外向该方向漂移）" if today_active else "注：报纸的股市风向只在买报当天生效；旧报纸仅供重温版面。", 10, UITheme.C_GOOD if today_active else UITheme.C_TEXT_DIM))
	cols.add_child(_paper_col("市井与暗流传闻", str(_paper_issue.get("rumor", "")) + "\n\n（报童在街头巷尾跑断腿听来的消息，有时比官方公报更早一步。）", 258))
	cols.add_child(_paper_col("商情与时代广告", str(_paper_issue.get("ad", "")) + "\n\n教堂布告：值夜者及相关教会部门提醒各位市民，夜间雾气浓重时请结伴出行，远离无灯小巷与怪异集会。", 258))
	modal_body.add_child(cols)
	var br := _row()
	br.add_child(_btn("收起报纸（留在背包可随时再读）", func(): close_panel()))
	br.add_child(_btn("去证券交易所看盘（需在城内走向交易所门）", func():
		close_panel()
		EventBus.notify("去街上的证券交易所推门进入，就能按早报的风向低买高卖。", "info")))


func _paper_col(title_s: String, body_s: String, w_px: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(w_px, 0)
	var sb := _panel_style()
	sb.bg_color = Color(0.88, 0.85, 0.76, 0.96)
	sb.border_color = Color(0.3, 0.26, 0.2, 1)
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.add_child(_h("【" + title_s + "】", 13, Color(0.16, 0.12, 0.08, 1)))
	var l := _h(body_s, 11, Color(0.24, 0.2, 0.16, 1))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(w_px - 24, 0)
	v.add_child(l)
	p.add_child(v)
	return p


# ------------------------------------------------------------------ 昆特牌戏（三局两胜，可完整操作）

func _build_card_game() -> void:
	modal_title.text = "昆特牌戏 · 罗塞尔纸牌"
	if _card_state.is_empty() or str(_card_state.get("phase", "")) == "lobby":
		var banner := TextureRect.new()
		banner.custom_minimum_size = Vector2(0, 128)
		banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		banner.texture = Art.ui_texture("bg_card_table")
		modal_body.add_child(banner)
		modal_body.add_child(_h("罗塞尔大帝奠定并推广的纸牌玩法之一：三局两胜的策略较量。", 15, UITheme.C_GOLD))
		modal_body.add_child(_h("· 三局两胜；没打出的手牌会留到下一局，第 2、3 局开局各补抽 2 张。\n· 双方轮流出牌比桌面总战力；你按「过牌」后本局不再出牌，对方可继续出到过牌为止。\n· 特技牌：蒸汽号角（己方全场牌 +2 点）、拜朗暗桩（给对面 3 点，自己抽 2 张）、烈焰审判（烧毁对面最大的一张牌）。\n· 过牌时机决定胜负——是先声夺人还是藏牌保下局，全看你的判断。", 12, UITheme.C_TEXT))
		var stake_row := _row()
		stake_row.add_child(_h("选择桌注（便士）：", 13))
		for st_v in [10, 50, 200]:
			var b := _btn(("● " if _card_stake == st_v else "") + "%d" % st_v, func(v = st_v): _card_stake = v; open_panel("card_game"))
			stake_row.add_child(b)
		stake_row.add_child(_h("你的钱：%d 便士" % GameState.money, 12, UITheme.C_GOLD))
		modal_body.add_child(stake_row)
		modal_body.add_child(_btn("洗牌入局（先付桌注 %d 便士，赢下整场赢回双倍）" % _card_stake, func(): _card_start()))
		if _card_msg != "":
			modal_body.add_child(_h(_card_msg, 12, UITheme.C_GOOD if "赢下" in _card_msg or "胜利" in _card_msg else UITheme.C_TEXT_DIM))
		return

	# 对局桌面
	var st := _card_state
	modal_body.add_child(_h("第 %d 局（三局两胜） ｜ 局分 你 %d : %d 对方 ｜ 桌注 %d 便士 ｜ 状态：%s" % [
		int(st["round"]), int(st["p_wins"]), int(st["ai_wins"]), int(st["stake"]),
		"你已本局过牌" if bool(st["passed"]) else "轮到你出牌（也可过牌保牌）"], 14, UITheme.C_GOLD))

	# 对方桌面
	var ai_panel := _card_zone_box(Color(0.10, 0.20, 0.15, 0.95))
	ai_panel.add_child(_h("对方牌桌 · 当前战力 %d ｜ 手牌 %d 张 ｜ 剩余牌库 %d 张%s" % [
		CardGameEngine.board_total(st["ai_board"]), (st["ai_hand"] as Array).size(), (st["ai_deck"] as Array).size(),
		"（对方已过牌）" if bool(st["ai_passed"]) else ""], 12, Color(0.8, 0.95, 0.85)))
	var ai_grid := GridContainer.new()
	ai_grid.columns = 10
	ai_grid.add_theme_constant_override("h_separation", 6)
	ai_grid.add_theme_constant_override("v_separation", 4)
	for c in st["ai_board"]:
		ai_grid.add_child(_mini_board_card(c, false))
	ai_panel.add_child(ai_grid)

	# 战力对比条 + 战斗日志
	var cmp_s := "桌面比分   你 %d   ：   %d 对方" % [CardGameEngine.board_total(st["board"]), CardGameEngine.board_total(st["ai_board"])]
	var cmp_l := _h(cmp_s, 15, UITheme.C_GOLD if CardGameEngine.board_total(st["board"]) >= CardGameEngine.board_total(st["ai_board"]) else Color(1.0, 0.62, 0.5))
	cmp_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modal_body.add_child(cmp_l)
	var logs: Array = st.get("log", [])
	var show_logs: Array = logs.slice(maxi(0, logs.size() - 3), logs.size())
	modal_body.add_child(_h("对局记录：" + " / ".join(show_logs), 10, UITheme.C_TEXT_DIM))

	# 我方桌面
	var p_panel := _card_zone_box(Color(0.12, 0.17, 0.26, 0.95))
	p_panel.add_child(_h("你的桌面 · 已打出 %d 张牌（正在生效的点数）" % (st["board"] as Array).size(), 12, UITheme.C_TEXT))
	var p_grid := GridContainer.new()
	p_grid.columns = 10
	p_grid.add_theme_constant_override("h_separation", 6)
	p_grid.add_theme_constant_override("v_separation", 4)
	for c2 in st["board"]:
		p_grid.add_child(_mini_board_card(c2, true))
	p_panel.add_child(p_grid)

	if str(st.get("phase", "")) == "over":
		var win := str(st.get("winner", ""))
		var res_txt := "你赢下了整场牌局！" if win == "player" else ("双方平局，桌注退回。" if win == "draw" else "对方赢下整场牌局，你输掉了桌注。")
		modal_body.add_child(_h("【终局】%s" % res_txt, 16, UITheme.C_GOLD if win == "player" else Color(1, 0.6, 0.5)))
		modal_body.add_child(_btn("再来一局（按原桌注重洗牌）", func(): _card_start()))
		modal_body.add_child(_btn("收起牌桌起身离开", func(): _card_state = {}; close_panel()))
		return

	# 我方手牌
	modal_body.add_child(_h("你的手牌（点击牌下方「打出」出牌，下方有每张牌的具体效果）：", 12, UITheme.C_GOLD))
	var hgrid := GridContainer.new()
	hgrid.columns = 5
	hgrid.add_theme_constant_override("h_separation", 8)
	hgrid.add_theme_constant_override("v_separation", 8)
	var hand: Array = st["hand"]
	for i in range(hand.size()):
		var card: Dictionary = hand[i]
		hgrid.add_child(_hand_card_widget(card, i))
	modal_body.add_child(hgrid)
	var act := _row()
	var pb := _btn("过牌（本局收手，保留剩余手牌给下一局）", func(): _card_pass())
	pb.disabled = bool(st["passed"])
	act.add_child(pb)
	act.add_child(_btn("认输离桌（输掉当前桌注）", func(): _card_forfeit()))


func _card_zone_box(col: Color) -> VBoxContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(840, 0)
	var sb := _panel_style()
	sb.bg_color = col
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	modal_body.add_child(p)
	return v


func _mini_board_card(c: Dictionary, friendly: bool) -> PanelContainer:
	var card_p := PanelContainer.new()
	card_p.custom_minimum_size = Vector2(80, 52)
	var sb := _panel_style()
	sb.bg_color = Color(0.18, 0.24, 0.32, 1) if friendly else Color(0.24, 0.14, 0.14, 1)
	card_p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	var top := _row()
	var t := TextureRect.new()
	t.custom_minimum_size = Vector2(22, 22)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture = Art.ability_icon({"icon": str(c.get("icon", "ab_star"))})
	top.add_child(t)
	var pl := _h(str(int(c.get("power", 0))), 16, UITheme.C_GOLD)
	top.add_child(pl)
	v.add_child(top)
	v.add_child(_h(str(c.get("name", "")).substr(0, 5), 9))
	card_p.add_child(v)
	return card_p


func _hand_card_widget(c: Dictionary, idx: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(160, 132)
	var sb := _panel_style()
	sb.border_color = UITheme.C_GOLD
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	var top := _row()
	var t := TextureRect.new()
	t.custom_minimum_size = Vector2(30, 30)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture = Art.ability_icon({"icon": str(c.get("icon", "ab_star"))})
	top.add_child(t)
	var pl := _h("%d 点" % int(c.get("power", 0)), 17, UITheme.C_GOLD)
	top.add_child(pl)
	v.add_child(top)
	v.add_child(_h(str(c.get("name", "")), 12))
	var dl := _h(str(c.get("desc", "")), 10, UITheme.C_TEXT_DIM)
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dl.custom_minimum_size = Vector2(142, 26)
	v.add_child(dl)
	var bb := _btn("打出这张牌", func(i = idx): _card_play(i))
	bb.custom_minimum_size = Vector2(0, 28)
	v.add_child(bb)
	p.add_child(v)
	return p


func _card_start() -> void:
	if GameState.money < _card_stake:
		Sfx.play("error")
		_card_msg = "钱袋里的便士不够付 %d 桌注，先去赚点钱或把桌注调小。" % _card_stake
		open_panel("card_game")
		return
	GameState.money -= _card_stake
	_card_state = CardGameEngine.new_match(_card_stake)
	_card_settled = false
	_card_msg = ""
	Sfx.play("card")
	open_panel("card_game")


func _card_play(idx: int) -> void:
	if _card_state.is_empty():
		return
	var r: Dictionary = CardGameEngine.play_card(_card_state, idx)
	if not bool(r.get("ok", false)):
		EventBus.notify(str(r.get("message", "")), "warn")
	else:
		Sfx.play("card", 0.85)
		Sfx.haptic("tap")
	_card_after_step()


func _card_pass() -> void:
	if _card_state.is_empty():
		return
	CardGameEngine.pass_round(_card_state)
	Sfx.play("card", 0.7)
	_card_after_step()


func _card_after_step() -> void:
	if str(_card_state.get("phase", "")) == "over" and not _card_settled:
		_card_settled = true
		QuestSystem.on_action("finish_card_game")
		var win := str(_card_state.get("winner", ""))
		var stake := int(_card_state.get("stake", 0))
		if win == "player":
			GameState.money += stake * 2
			Sfx.play("coin")
			Sfx.play("levelup", 0.6)
			_card_msg = "你在昆特牌戏中赢下全场！赢回 %d 便士净赚 +%d。" % [stake * 2, stake]
			EventBus.notify(_card_msg, "loot")
			if world and world.has_method("float_text"):
				world.float_text(world.player.position + Vector2(0, -40), "牌局胜利 +%d 便士" % stake, UITheme.C_GOLD, 14)
		elif win == "draw":
			GameState.money += stake
			_card_msg = "整场平局，桌注 %d 便士已原数退回。" % stake
		else:
			Sfx.play("error", 0.7)
			_card_msg = "牌局惜败，%d 便士桌注留在了牌桌上。" % stake
		open_panel("card_game")
	else:
		_refresh_panel()


func _card_forfeit() -> void:
	if _card_state.is_empty():
		return
	CardGameEngine.forfeit(_card_state)
	_card_after_step()


func _alms_bread() -> void:
	if GameState.inventory.count_of("item_cdfafeb25c") < 1:
		_local_finish("你的背包里没有黑面包——去食品店买一块再来吧。")
		return
	GameState.remove_item("item_cdfafeb25c", 1)
	GameState.change_sanity(5.0)
	GameState.reduce_madness(3.0)
	Progression.register_acting("social", 1.5)
	WorldClock.fast_forward(10)
	_local_finish("老乞丐接过黑面包连声道谢，慢慢掰着吃。你也在这份朴实善意里静下了心（理智 +5，疯狂 -3，扮演提升）。", "eat")
