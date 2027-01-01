extends "res://scripts/actors/actor.gd"
class_name Player
## 玩家化身：把 GameState 的持久状态同步到 Actor 运行时，处理输入。

var pathway_id: String = ""
var sequence: int = 10
var hotbar_page: int = 0
var digestion: float = 0.0
var sanity: float = 100.0
var madness: float = 0.0
var money: int = 0

var light: PointLight2D
var light_energy_base: float = 1.0
var _step_timer: float = 0.0
var _vel: Vector2 = Vector2.ZERO
var _basic_attack_cd: float = 0.0
var touch_vector: Vector2 = Vector2.ZERO
var dodge_cd: float = 0.0
var dodge_time: float = 0.0
var dodge_dir: Vector2 = Vector2.ZERO
var combo: int = 0
var combo_timer: float = 0.0
var insight: float = 0.0
var locked_target = null
var _afterimage_timer: float = 0.0
var ultimate_flash: float = 0.0
var last_attack_feedback: String = ""
var last_attack_time: float = 0.0


func _init() -> void:
	team = Team.PLAYER
	is_player = true
	visual_shape = "human"
	visual_color = Color(0.22, 0.24, 0.3)
	visual_scale = 1.05
	EventBus.sequence_changed.connect(_on_sequence_changed)


func _on_sequence_changed(_pid: String, seq: int) -> void:
	awaken_flash = 1.6
	queue_redraw()


func sync_from_state() -> void:
	pathway_id = GameState.pathway_id
	sequence = GameState.sequence
	path_id = GameState.pathway_id
	seq = GameState.sequence
	digestion = GameState.digestion
	sanity = GameState.sanity
	madness = GameState.madness
	money = GameState.money
	display_name = GameState.player_name
	hp_max = GameState.hp_max
	hp = clampf(GameState.hp, 1.0, hp_max)
	spirit_max = GameState.spirit_max
	spirit = GameState.spirit
	base_atk = GameState.attack
	base_def = GameState.defense
	base_speed = GameState.move_speed
	crit_chance = GameState.crit
	creature_type = "human"
	visual_color = Color(0.22, 0.24, 0.3) if not GameState.is_beyonder() else Color(0.28, 0.26, 0.38)
	sprite_key = str(GameState.appearance.get("portrait_texture", GameState.appearance.get("sprite_key", "player")))
	if sprite_key == "":
		sprite_key = "player"
	sprite_height = 58.0
	refresh_sprite()
	_apply_outfit_tint()
	refresh_abilities()
	if locked_target != null and (not is_instance_valid(locked_target) or locked_target.is_dead):
		locked_target = null
	queue_redraw()


const WonderSystem := preload("res://scripts/systems/wonder_system.gd")


func refresh_abilities() -> void:
	var list: Array = []
	list.append({
		"id": "basic_attack",
		"name": "普通攻击",
		"kind": "damage",
		"type": "active",
		"power": 1.0,
		"element": "physical",
		"cooldown": 0.55,
		"cost": 0.0,
		"range": 1.8,
	})
	if pathway_id != "" and sequence < 10:
		list.append_array(GameData.unlocked_active_skills(pathway_id, sequence))
	var ds = get_node_or_null("/root/DivinitySystem")
	if ds != null:
		if ds.has_method("authority_abilities"):
			list.append_array(ds.authority_abilities())
		if ds.has_method("source_abilities"):
			list.append_array(ds.source_abilities())
	list.append_array(WonderSystem.abilities())
	# 过滤被动并按 id / 名字去重（神奇物品、神权与源质不与途径技能撞键）
	var actives: Array = [list[0]]
	var seen_names := {}
	var seen_ids := {}
	for a in list:
		if str(a.get("type", "active")) == "passive":
			continue
		var nm := str(a.get("name", ""))
		var aid := str(a.get("id", ""))
		if nm == "普通攻击" or (aid != "" and seen_ids.has(aid)) or (nm != "" and seen_names.has(nm)):
			continue
		seen_ids[aid] = true
		seen_names[nm] = true
		actives.append(a)
	set_abilities(actives)
	hotbar_page = clampi(hotbar_page, 0, maxi(0, ability_page_count() - 1))


func ability_page_count() -> int:
	var n := maxi(0, abilities.size() - 1)
	return maxi(1, int(ceil(float(n) / 5.0)))


func page_ability_indices() -> Array:
	## 当前翻页下技能按钮对应的 abilities 下标（最多 5 个）
	var out: Array = []
	var start := 1 + hotbar_page * 5
	for i in range(start, mini(start + 5, abilities.size())):
		out.append(i)
	return out


func handle_input(delta: float) -> void:
	if is_dead:
		return
	dodge_cd = maxf(0.0, dodge_cd - delta)
	combo_timer = maxf(0.0, combo_timer - delta)
	if combo_timer <= 0.0:
		combo = 0
	ultimate_flash = maxf(0.0, ultimate_flash - delta)
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if touch_vector.length() > 0.05:
		dir = touch_vector
	if Combat.control_type(self) == "root":
		dir = Vector2.ZERO
	if bool(GameState.flags.get("sitting_at_table", false)):
		dir = Vector2.ZERO
	if Input.is_action_just_pressed("dodge"):
		try_dodge(dir)
	if Input.is_action_just_pressed("lock_on"):
		toggle_lock()
	if Input.is_action_just_pressed("ultimate"):
		cast_ultimate()
	if Input.is_action_just_pressed("break_dream") and world and world.has_method("break_dream"):
		world.break_dream()
	# 翻滚位移
	if dodge_time > 0.0:
		dodge_time = maxf(0.0, dodge_time - delta)
		move_by(dodge_dir * get_effective_stat("speed") * 2.6 * delta)
		_afterimage_timer -= delta
		if _afterimage_timer <= 0.0 and world:
			_afterimage_timer = 0.045
			world.spawn_effect("dodge", position, 18.0, Color(0.62, 0.72, 1.0), 0.28)
	elif can_act():
		# 手感：摇杆死区 + 0.07 秒起步 / 0.09 秒刹停，保留摇杆模拟量（推得浅走得慢）
		var want := dir.limit_length(1.0)
		if want.length() < 0.22:
			want = Vector2.ZERO
		var top := get_effective_stat("speed")
		if bool(GameState.flags.get("riding_carriage", false)):
			top *= float(GameState.flags.get("ride_speed_mult", 1.6))
		var accel := top / 0.07 if want.length() > 0.0 else top / 0.09
		_vel = _vel.move_toward(want * top, accel * delta)
		if _vel.length() > 4.0:
			move_by(_vel * delta)
			_step_timer += delta
		else:
			_vel = Vector2.ZERO
	else:
		_vel = Vector2.ZERO
	# 鼠标指向
	if world and world.has_method("screen_to_world"):
		var aim: Vector2 = world.screen_to_world(get_global_mouse_position())
		if aim.distance_to(position) > 4.0:
			facing = (aim - position).normalized()
	# 技能输入
	for i in range(5):
		if Input.is_action_just_pressed("ability_%d" % (i + 1)):
			var idx := 1 + hotbar_page * 5 + i
			if idx < abilities.size():
				cast_at_slot(idx, aim_of_mouse())
	if Input.is_action_pressed("attack"):
		cast_at_slot(0, aim_of_mouse())
	if Input.is_action_just_pressed("interact") and world:
		world.interact(self)


func aim_of_mouse() -> Vector2:
	if locked_target != null and is_instance_valid(locked_target) and not locked_target.is_dead:
		return locked_target.position
	# 触屏：优先锁定最近的敌人，否则朝面向方向
	if DisplayServer.is_touchscreen_available() or touch_vector != Vector2.ZERO:
		if world:
			var best = null
			var bd := 420.0
			for e in world.enemies:
				if is_instance_valid(e) and not e.is_dead:
					var d: float = e.position.distance_to(position)
					if d < bd:
						bd = d
						best = e
			if best:
				return best.position
		return position + facing * 120.0
	if world and world.has_method("screen_to_world"):
		return world.screen_to_world(get_global_mouse_position())
	return position + facing * 64.0


func try_dodge(dir: Vector2 = Vector2.ZERO) -> bool:
	"""翻滚：短距离位移 + 无敌帧，用来躲首领的预警重击。"""
	if is_dead or dodge_cd > 0.0 or not can_act():
		return false
	dodge_dir = dir.normalized() if dir.length() > 0.05 else facing
	if dodge_dir.length() < 0.05:
		dodge_dir = Vector2.DOWN
	dodge_time = 0.20
	dodge_cd = 1.15
	invulnerable_time = 0.34
	combo_timer = maxf(combo_timer, 1.2)
	var perfect := false
	if world:
		for e in world.enemies:
			if is_instance_valid(e) and not e.is_dead and not e.windup.is_empty():
				if position.distance_to(e.position) < 180.0:
					perfect = true
					break
	if world:
		world.spawn_effect("dodge", position, 24.0, Color(0.62, 0.72, 1.0), 0.32)
		if perfect:
			GameState.restore_spirit(8.0)
			GameState.change_sanity(2.0)
			GameState.stats_counters["perfect_dodges"] = int(GameState.stats_counters.get("perfect_dodges", 0)) + 1
			world.notify("完美闪避！灵性 +8", "good")
		else:
			world.notify("闪避", "combat")
	return true


func toggle_lock() -> void:
	var candidates: Array = []
	if world:
		for e in world.enemies:
			if is_instance_valid(e) and not e.is_dead and position.distance_to(e.position) <= 520.0:
				candidates.append(e)
	if candidates.is_empty():
		if locked_target != null and is_instance_valid(locked_target):
			locked_target.targeted = false
		locked_target = null
		if world:
			world.notify("附近没有可锁定目标。", "combat")
		return
	candidates.sort_custom(func(x, y): return position.distance_squared_to(x.position) < position.distance_squared_to(y.position))
	var next_index := 0
	if locked_target != null and is_instance_valid(locked_target):
		var old_idx: int = candidates.find(locked_target)
		next_index = (old_idx + 1) % candidates.size() if old_idx >= 0 else 0
		locked_target.targeted = false
	locked_target = candidates[next_index]
	locked_target.targeted = true
	if world:
		world.notify("锁定：%s（%d/%d，再点切换）" % [str(locked_target.display_name), next_index + 1, candidates.size()], "combat")

func cast_ultimate() -> bool:
	"""灵性爆发：用战斗中积累的洞察值释放一次范围爆发。"""
	if is_dead or insight < 100.0 or world == null:
		return false
	insight = 0.0
	ultimate_flash = 0.7
	invulnerable_time = 0.55
	var element := "arcane"
	match pathway_id:
		"pathway_darkness", "pathway_death": element = "shadow"
		"pathway_sun": element = "holy"
		"pathway_tyrant": element = "lightning"
		"pathway_giant", "pathway_priest": element = "blade"
		"pathway_mother", "pathway_moon": element = "nature"
		"pathway_abyss", "pathway_demoness": element = "blood"
		"pathway_error", "pathway_door": element = "spatial"
		"pathway_fate": element = "fate"
	var hits := 0
	for e in world.enemies.duplicate():
		if not is_instance_valid(e) or e.is_dead:
			continue
		if position.distance_to(e.position) > 190.0:
			continue
		var res := Combat.calc_damage(self, e, 2.4, element)
		e.take_damage(res["amount"], element, self)
		e.add_status({"id": "ult_stun", "name": "震慑", "kind": "control", "effect": "stun",
			"duration": 1.1, "mods": []})
		world.float_text(e.position + Vector2(0, -26), str(int(res["amount"])), Color(0.95, 0.85, 0.45), 20)
		hits += 1
	if hits == 0:
		insight = 60.0
	world.spawn_ability_fx("", position, Color(0.75, 0.62, 1.0), "aura")
	world.spawn_effect("aura", position, 190.0, Color(0.75, 0.62, 1.0), 0.8)
	world.shake(7.0, 0.28)
	world.hitstop(0.07)
	world.notify("灵性爆发！击中 %d 个目标。" % hits, "combat")
	GameState.stats_counters["ultimates_used"] = int(GameState.stats_counters.get("ultimates_used", 0)) + 1
	return hits > 0


func on_hit_landed(target, amount: float) -> void:
	combo += 1
	combo_timer = 2.8
	insight = minf(100.0, insight + 3.5 + minf(3.0, amount / 40.0))
	var rb = get_node_or_null("/root/RogueBoon")
	if rb != null:
		var rm: Dictionary = rb.mods()
		var steal := float(rm.get("lifesteal", 0.0))
		if steal > 0.0 and amount > 0.0:
			heal(amount * steal)
		var ex := float(rm.get("execute", 0.0))
		if ex > 0.0 and target != null and not bool(target.get("is_boss")) and float(target.get("hp")) > 0.0 and float(target.get("hp")) / maxf(float(target.get("hp_max")), 1.0) <= ex:
			target.take_damage(float(target.get("hp")) + 1.0, "blade", self)


func take_damage(amount: float, element: String = "physical", source = null) -> float:
	if world and world.has_method("is_safe_position") and world.is_safe_position(position):
		return 0.0
	if MetaProgress.cheat_active() and bool(GameState.flags.get("sovereign_invincible", false)):
		return 0.0
	var got := super.take_damage(amount, element, source)
	if got > 0.0:
		combo = 0
		combo_timer = 0.0
		if world:
			world.shake(3.5, 0.16)
	return got


func prepare_basic_attack() -> void:
	"""根据装备的武器与弹药，决定普通攻击的元素与威力，并消耗一发弹药。"""
	if abilities.is_empty():
		return
	var ab: Dictionary = abilities[0]
	var wid := str(GameState.equipment.get("weapon", ""))
	var w: Dictionary = GameData.item(wid)
	if w.is_empty():
		ab["element"] = "blade"
		ab["power"] = 0.8
		ab["icon"] = "weapon_knuckles"
		ab["name"] = "徒手攻击"
		return
	var cls := str(w.get("weapon_class", "melee"))
	var dtype := str(w.get("damage_type", "physical"))
	if cls == "gun":
		var chosen: String = GameState.pick_ammo()
		if chosen == "":
			ab["element"] = "bullet"
			ab["power"] = 0.2
			ab["range"] = 7.5
			ab["name"] = "%s（空仓）" % str(w.get("name", "枪械"))
			ab["icon"] = "weapon_revolver"
			EventBus.notify("没有可用的弹药了。按 R 切换弹药，或去商店补充。", "warn")
			return
		var am: Dictionary = GameData.item(chosen)
		ab["element"] = str(am.get("element", "physical"))
		ab["power"] = float(w.get("power", 1.0))
		ab["name"] = "%s · %s" % [str(w.get("name", "枪械")), str(am.get("name", ""))]
		ab["range"] = 7.5
		ab["icon"] = "ammo_" + str(am.get("ammo_kind", "normal"))
		GameState.remove_item(chosen, 1)
	else:
		ab["element"] = dtype if dtype in ["silver", "holy", "hunter"] else "blade"
		ab["power"] = float(w.get("power", 1.0))
		ab["name"] = "挥砍 · %s" % str(w.get("name", "武器"))
		ab["icon"] = "weapon_sword" if dtype == "physical" else "weapon_dagger"
	ab["power"] = float(ab.get("power", 1.0)) * (1.0 + minf(20, combo) * 0.008)


func cast_at_slot(index: int, target_pos: Vector2) -> bool:
	if index < 0 or index >= abilities.size():
		return false
	if index == 0:
		prepare_basic_attack()
		GameState.stats_counters["tut_attack"] = 1
	var ok := cast_slot(index, target_pos)
	if ok:
		var a: Dictionary = abilities[index]
		if str(a.get("kind", "")) != "passive":
			GameState.stats_counters["abilities_used"] = int(GameState.stats_counters.get("abilities_used", 0)) + 1
	queue_redraw()
	return ok


func cast_ability_id(ability_id: String, target_pos: Vector2) -> bool:
	for i in range(abilities.size()):
		if str(abilities[i].get("id", "")) == ability_id:
			return cast_at_slot(i, target_pos)
	return false


func has_ability(ability_id: String) -> bool:
	for a in abilities:
		if str(a.get("id", "")) == ability_id:
			return true
	return false


func sync_to_state() -> void:
	GameState.hp = hp
	GameState.spirit = spirit
	# 货币以 GameState.money 为唯一权威（防止玩家缓存把刚发的结算/工资覆盖回旧值）
	money = GameState.money
	GameState.sanity = sanity
	GameState.madness = madness
	GameState.digestion = digestion


func _draw() -> void:
	super._draw()
	# 灵性微光（未成为非凡者时也有一点，方便看见自己）
	var glow := 0.25 if not GameState.is_beyonder() else 0.55
	var aura := Color(0.5, 0.65, 1.0)
	if GameState.is_beyonder():
		aura = _pathway_aura()
		var s := clampf(float(10 - GameState.sequence) / 9.0, 0.0, 1.0)
		glow = 0.55 + s * 0.9
	draw_circle(Vector2(0, -4), 30.0 + glow * 10.0, Color(aura.r, aura.g, aura.b, 0.045 * glow))
	if GameState.is_beyonder():
		draw_arc(Vector2(0, -4), 28.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(float(10 - GameState.sequence) / 9.0, 0.06, 1.0),
			32, Color(aura.r, aura.g, aura.b, 0.35), 1.4)
	# 朝向指示
	draw_line(Vector2(0, 2), facing * 13.0 + Vector2(0, 2), Color(0.85, 0.85, 0.9, 0.35), 1.4)
	# DIY 帽饰：叠加在立绘上方，随角色朝向、移动与施法动作一起显示。
	var hat := int(GameState.appearance.get("hat", 0))
	if hat == 1:
		draw_rect(Rect2(-14, -63, 28, 4), Color(0.06, 0.055, 0.07))
		draw_rect(Rect2(-9, -80, 18, 17), Color(0.07, 0.065, 0.085))
		draw_line(Vector2(-9, -68), Vector2(9, -68), Color(0.65, 0.52, 0.27), 2.0)
	elif hat == 2:
		draw_arc(Vector2(0, -59), 16, PI, TAU, 20, Color(0.35, 0.25, 0.14), 6.0)
		draw_line(Vector2(-19, -58), Vector2(19, -58), Color(0.6, 0.45, 0.24), 3.0)
	elif hat == 3:
		draw_arc(Vector2(0, -49), 22, PI, TAU, 24, Color(0.16, 0.13, 0.22), 8.0)
	elif hat == 4:
		draw_arc(Vector2(0, -67), 15 + sin(Time.get_ticks_msec() / 500.0) * 2, 0, TAU, 28, Color(0.78, 0.72, 0.52, 0.75), 2.0)
	# 攻击辅助反馈：攻击按钮按下去有明确动作，未命中也给出短提示而非像按键失灵。
	if last_attack_feedback != "" and Time.get_ticks_msec() / 1000.0 - last_attack_time < 0.65:
		draw_arc(Vector2.ZERO, 28.0, -PI * 0.9, PI * 0.25, 20, Color(0.9, 0.76, 0.4, 0.65), 2.2)


func _pathway_aura() -> Color:
	match str(GameData.pathway(GameState.pathway_id).get("group", "")):
		"fool": return Color(0.62, 0.66, 0.78)
		"door": return Color(0.55, 0.72, 0.95)
		"error": return Color(0.72, 0.72, 0.78)
		"darkness": return Color(0.48, 0.42, 0.68)
		"death": return Color(0.58, 0.66, 0.58)
		"twilight": return Color(0.68, 0.45, 0.72)
		"war": return Color(0.78, 0.36, 0.28)
		"knowledge": return Color(0.45, 0.62, 0.72)
		"life": return Color(0.48, 0.72, 0.5)
		"desire": return Color(0.68, 0.38, 0.55)
	return Color(0.58, 0.58, 0.72)


func _apply_outfit_tint() -> void:
	# 服装配色作为轻量染色，保留原始立绘的明暗与纹理；不同颜色在场景中直接可见。
	var colors := [Color(0.84, 0.86, 0.94), Color(0.9, 0.9, 0.96), Color(1.0, 0.72, 0.75), Color(0.74, 0.83, 1.0), Color(0.72, 0.95, 0.8), Color(1.0, 0.9, 0.65)]
	var idx := clampi(int(GameState.appearance.get("coat", 0)), 0, colors.size() - 1)
	if _sprite != null:
		_sprite.self_modulate = colors[idx]
	queue_redraw()
