extends "res://scripts/actors/actor.gd"
class_name Enemy
var _ai_accum: float = 0.0
## 敌人：模板来自 data/world/enemies.json，行为为「巡游 → 察觉 → 追击 → 攻击」。

var template_id: String = ""
var tier: int = 9
var pathway_id: String = ""
var xp_value: int = 10
var money_value: int = 5
var loot_table_id: String = "loot_common"
var aggro_range: float = 240.0
var attack_range: float = 48.0
var home: Vector2 = Vector2.ZERO
var is_boss: bool = false
var state: String = "idle"
var target = null
var basic_cd: float = 0.0
var wander_target: Vector2 = Vector2.ZERO
var wander_timer: float = 0.0
var quest_tags: Array = []
var leash: float = 620.0
var _aggro_flash: float = 0.0
var phases: Array = []
var phase_index: int = 0
var phase_atk_mult: float = 1.0
var phase_speed_mult: float = 1.0
var lifesteal: float = 0.0
var windup: Dictionary = {}
var domain_def: Dictionary = {}
var domain_used: bool = false
var spawn_scale: float = 1.0


func setup_from_template(tid: String, level_scale: float = 1.0) -> void:
	var t: Dictionary = GameData.enemy(tid)
	if t.is_empty():
		t = GameData.enemy("thug")
	if t.is_empty():
		configure("未知之物", Team.HOSTILE, 60.0, 8.0, 1.0)
		return
	template_id = str(t.get("id", tid))
	tier = int(t.get("tier", 9))
	pathway_id = str(t.get("pathway", ""))
	path_id = pathway_id
	seq = int(t.get("seq", _seq_from_tier(int(t.get("tier", 9)))))
	spawn_scale = level_scale
	domain_def = t.get("domain", {})
	domain_used = int(GameState.stats_counters.get("domain_day_" + template_id, -1)) == WorldClock.day_index()
	display_name = str(t.get("name", template_id))
	creature_type = str(t.get("creature_type", "human"))
	team = Team.HOSTILE
	is_boss = bool(t.get("boss", false))
	configure(display_name, Team.HOSTILE,
		float(t.get("hp", 60.0)) * level_scale,
		float(t.get("atk", 10.0)) * level_scale,
		float(t.get("defense", 1.0)) * level_scale,
		float(t.get("speed", 100.0)))
	xp_value = int(float(t.get("xp", 10)) * level_scale)
	money_value = int(float(t.get("money", 5)) * level_scale)
	loot_table_id = str(t.get("loot", "loot_common"))
	var col: Array = t.get("color", [0.5, 0.4, 0.4])
	visual_color = Color(float(col[0]), float(col[1]), float(col[2]))
	visual_shape = str(t.get("shape", "human"))
	visual_scale = 1.35 if is_boss else 1.0
	aggro_range = 340.0 if is_boss else 240.0
	attack_range = 60.0 if is_boss else 46.0
	sprite_key = Art.actor_key_for_enemy(template_id, visual_shape)
	sprite_height = 92.0 if is_boss else (56.0 if creature_type == "beast" else 50.0)
	refresh_sprite()
	home = position
	# 技能：把模板里的能力转成引擎格式
	var abs_list: Array = []
	for a in t.get("abilities", []):
		var d: Dictionary = (a as Dictionary).duplicate(true)
		d["id"] = "%s_%s" % [template_id, str(d.get("name", "skill"))]
		d["cooldown"] = float(d.get("cooldown", 4.0))
		d["cost"] = 0.0
		abs_list.append(d)
	# 技能保底：任何敌人至少拥有三套可读、可躲、可反制的动作，避免站着互砍。
	var want := 4 if is_boss else 3
	var names := {}
	for a in abs_list:
		names[str(a.get("name", ""))] = true
	for f in _default_kit(creature_type, tier):
		if abs_list.size() >= want:
			break
		if names.has(str(f.get("name", ""))):
			continue
		var fd: Dictionary = (f as Dictionary).duplicate(true)
		fd["id"] = "%s_%s" % [template_id, str(fd.get("name", "skill"))]
		fd["cooldown"] = float(fd.get("cooldown", 7.0))
		fd["cost"] = 0.0
		abs_list.append(fd)
	set_abilities(abs_list)
	creature_type = str(t.get("creature_type", "human"))
	phases = t.get("phases", [])
	phase_index = 0
	phase_atk_mult = 1.0
	phase_speed_mult = 1.0
	queue_redraw()


func _default_kit(kind: String, t: int) -> Array:
	var scale := 1.0 + maxf(0.0, float(9 - t)) * 0.05
	match kind:
		"beast":
			return [
				{"name": "撕裂扑咬", "kind": "damage", "type": "active", "params": {"power": 1.7 * scale, "range": 2.6, "radius": 1.8}, "element": "physical", "cooldown": 6.5},
				{"name": "野兽撕痕", "kind": "dot", "type": "active", "params": {"power": 0.7 * scale, "duration": 5, "range": 2.4}, "element": "blood", "cooldown": 11.0},
				{"name": "低吼威慑", "kind": "buff", "type": "active", "params": {"atk_pct": 0.25, "duration": 6}, "cooldown": 16.0},
			]
		"undead":
			return [
				{"name": "腐爪", "kind": "damage", "type": "active", "params": {"power": 1.4 * scale, "range": 2.2}, "element": "shadow", "cooldown": 5.0},
				{"name": "尸寒", "kind": "debuff", "type": "active", "params": {"duration": 5, "speed_pct": -0.25, "range": 3.0}, "element": "shadow", "cooldown": 9.0},
				{"name": "不死执念", "kind": "shield", "type": "active", "params": {"power": 1.2 * scale, "duration": 6}, "cooldown": 16.0},
			]
		"spirit":
			return [
				{"name": "穿魂", "kind": "damage", "type": "active", "params": {"power": 1.5 * scale, "range": 4.0, "radius": 1.6}, "element": "spirit", "cooldown": 6.0},
				{"name": "阴冷低语", "kind": "mind", "type": "active", "params": {"effect": "fear", "duration": 3, "radius": 3.5}, "element": "spirit", "cooldown": 14.0},
				{"name": "灵体虚化", "kind": "buff", "type": "active", "params": {"dodge": 0.25, "duration": 4}, "cooldown": 13.0},
			]
		"construct":
			return [
				{"name": "铁臂横扫", "kind": "damage", "type": "active", "params": {"power": 1.8 * scale, "range": 2.4, "radius": 2.2}, "element": "physical", "cooldown": 5.5},
				{"name": "过载护壳", "kind": "shield", "type": "active", "params": {"power": 1.4 * scale, "duration": 6}, "cooldown": 15.0},
				{"name": "蒸汽喷口", "kind": "dot", "type": "active", "params": {"power": 0.6 * scale, "duration": 4, "radius": 3.0}, "element": "steam", "cooldown": 10.0},
			]
		"demon":
			return [
				{"name": "地狱火", "kind": "damage", "type": "active", "params": {"power": 1.9 * scale, "range": 4.5, "radius": 2.6}, "element": "fire", "cooldown": 7.0},
				{"name": "硫磺腐蚀", "kind": "debuff", "type": "active", "params": {"def_pct": -0.3, "duration": 5, "range": 3.5}, "element": "corruption", "cooldown": 11.0},
				{"name": "诱惑低语", "kind": "mind", "type": "active", "params": {"effect": "charm", "duration": 2.5, "radius": 3.5}, "element": "corruption", "cooldown": 16.0},
				]
		_:
			return [
				{"name": "突刺", "kind": "damage", "type": "active", "params": {"power": 1.5 * scale, "range": 2.6}, "element": "physical", "cooldown": 4.5},
				{"name": "战术后撤", "kind": "movement", "type": "active", "params": {"distance": 2.5}, "cooldown": 8.0},
				{"name": "搏命", "kind": "buff", "type": "active", "params": {"atk_pct": 0.2, "duration": 5}, "cooldown": 14.0},
			]


func take_damage(amount: float, element: String = "physical", source = null) -> float:
	var got: float = super.take_damage(amount, element, source)
	if got > 0.0 and is_boss and not is_dead and not domain_used and not domain_def.is_empty():
		if hp / maxf(hp_max, 1.0) <= float(domain_def.get("trigger", 0.6)):
			domain_used = true
			if world and world.has_method("begin_domain"):
				world.call_deferred("begin_domain", self)
	return got


func ai_update(delta: float, player) -> void:
	if is_dead:
		return
	_check_phase()
	if world and world.has_method("is_safe_position") and world.is_safe_position(position):
		var center: Vector2 = world.nearest_safe_center(position)
		if center != Vector2.INF:
			var away: Vector2 = (position - center).normalized()
			if away.length() < 0.05:
				away = Vector2.DOWN
			state = "return"
			move_by(away * get_effective_stat("speed") * 1.35 * delta)
			return
	if not windup.is_empty():
		windup["timer"] = float(windup.get("timer", 0.0)) - delta
		if float(windup["timer"]) <= 0.0:
			var slot := int(windup.get("slot", 0))
			var strike_pos: Vector2 = windup.get("pos", position)
			windup.clear()
			if slot >= 0 and slot < abilities.size() and ability_ready(abilities[slot]):
				cast_slot(slot, strike_pos)
				if world and is_boss and position.distance_to(player.position) < 240.0:
					world.shake(3.0, 0.16)
					world.hitstop(0.025)
		return
	basic_cd = maxf(0.0, basic_cd - delta)
	if player == null or player.is_dead:
		state = "idle"
		return
	var to_player: Vector2 = player.position - position
	var dist := to_player.length()
	var can_see := dist <= aggro_range
	if is_boss and dist < aggro_range * 1.6:
		can_see = true
	if state == "idle":
		if can_see:
			state = "chase"
			_aggro_flash = 1.2
		else:
			_wander(delta)
			return
	if state == "chase":
		if dist > leash:
			state = "return"
			return
		if dist > attack_range * 0.85:
			var dir := to_player.normalized()
			# 与同类保持一点间距，避免完全重叠
			var push := Vector2.ZERO
			if world:
				for other in world.actors:
					if other == self or other.is_dead or other.team != team:
						continue
					var d: float = position.distance_to(other.position)
					if d < 26.0 and d > 0.01:
						push += (position - other.position).normalized() * (26.0 - d) * 0.6
			move_by((dir * get_effective_stat("speed") + push) * delta)
		if dist <= attack_range:
			_attack(player)
	if state == "return":
		if position.distance_to(home) < 24.0:
			state = "idle"
			hp = minf(hp_max, hp + hp_max * 0.3)
		else:
			move_by((home - position).normalized() * get_effective_stat("speed") * delta)
		if can_see and dist < aggro_range * 0.7:
			state = "chase"


func resume_from_hp() -> void:
	phase_index = 0
	var ratio := hp / maxf(hp_max, 1.0)
	while phase_index < phases.size() and ratio <= float(phases[phase_index].get("at", 0.5)):
		var nxt: Dictionary = phases[phase_index]
		var atk := float(nxt.get("atk", 1.15))
		var spd := float(nxt.get("speed", 1.05))
		phase_atk_mult *= atk
		phase_speed_mult *= spd
		base_atk *= atk
		base_speed *= spd
		display_name = str(nxt.get("name", display_name))
		phase_index += 1
	invulnerable_time = 0.0


func _check_phase() -> void:
	if phases.is_empty() or phase_index >= phases.size():
		return
	var nxt: Dictionary = phases[phase_index]
	var ratio := hp / maxf(hp_max, 1.0)
	if ratio > float(nxt.get("at", 0.5)):
		return
	phase_index += 1
	phase_atk_mult *= float(nxt.get("atk", 1.15))
	phase_speed_mult *= float(nxt.get("speed", 1.05))
	base_atk *= float(nxt.get("atk", 1.15))
	base_speed *= float(nxt.get("speed", 1.05))
	display_name = str(nxt.get("name", display_name))
	var abs_list: Array = []
	for a in nxt.get("abilities", []):
		var d: Dictionary = (a as Dictionary).duplicate(true)
		d["id"] = "%s_p%d_%s" % [template_id, phase_index, str(d.get("name", "skill"))]
		d["cooldown"] = float(d.get("cooldown", 4.0))
		d["cost"] = 0.0
		abs_list.append(d)
	if not abs_list.is_empty():
		set_abilities(abs_list)
	invulnerable_time = 1.1
	if world:
		world.notify("%s 进入了「%s」阶段！" % [str(template_id), str(nxt.get("name", "新形态"))], "warn")
		if world.has_method("spawn_ability_fx"):
			world.spawn_ability_fx("", position, Color(0.9, 0.35, 0.4), "curse")
		if world.has_method("spawn_effect"):
			world.spawn_effect("aura", position, 120.0, Color(0.9, 0.3, 0.25), 0.8)
		if world.has_method("shake"):
			world.shake(8.0, 0.38)
		if world.has_method("hitstop"):
			world.hitstop(0.12)
	queue_redraw()


func make_elite(affix: String) -> void:
	elite = true
	elite_affix = affix
	match affix:
		"迅捷":
			display_name = "迅捷的" + display_name
			base_speed *= 1.30
		"坚韧":
			display_name = "坚韧的" + display_name
			hp_max *= 1.55
			hp = hp_max
			base_def *= 1.25
		"嗜血":
			display_name = "嗜血的" + display_name
			lifesteal = 0.28
		_:
			display_name = "狂暴的" + display_name
			base_atk *= 1.30
	xp_value = int(xp_value * 1.6)
	money_value = int(money_value * 1.8)
	queue_redraw()


func _begin_windup(slot: int, a: Dictionary, target_pos: Vector2) -> void:
	var params: Dictionary = a.get("params", {})
	var radius := maxf(28.0, float(params.get("radius", params.get("range", 2.0))) * 32.0)
	windup = {"slot": slot, "pos": target_pos, "timer": 0.52, "total": 0.52, "radius": radius}
	if world:
		world.spawn_effect("telegraph", target_pos, radius, Color(0.9, 0.2, 0.2), 0.52)
		world.notify("%s 正在蓄力：%s" % [display_name, str(a.get("name", "重击"))], "danger")


func _draw() -> void:
	super._draw()
	if not windup.is_empty():
		var total := maxf(0.01, float(windup.get("total", 0.52)))
		var t := clampf(1.0 - float(windup.get("timer", 0.0)) / total, 0.0, 1.0)
		var r := float(windup.get("radius", 48.0))
		var p: Vector2 = windup.get("pos", position) - position
		draw_arc(p, r, 0, TAU, 40, Color(0.85, 0.18, 0.18, 0.30), 2.0)
		draw_arc(p, r, -PI * 0.5, -PI * 0.5 + TAU * t, 40, Color(1.0, 0.42, 0.25, 0.95), 3.0)
		draw_circle(p, 5.0, Color(1.0, 0.82, 0.42, 0.8))


func _wander(delta: float) -> void:
	wander_timer -= delta
	if wander_timer <= 0.0:
		wander_timer = randf_range(2.0, 5.0)
		wander_target = home + Vector2(randf_range(-90, 90), randf_range(-90, 90))
	if position.distance_to(wander_target) > 8.0:
		move_by((wander_target - position).normalized() * get_effective_stat("speed") * 0.35 * delta)


func _attack(player) -> void:
	if world and world.has_method("is_safe_position") and world.is_safe_position(player.position):
		state = "return"
		return
	# 优先释放有冷却的独特能力
	var used := false
	for i in range(abilities.size()):
		var a: Dictionary = abilities[i]
		if str(a.get("kind", "")) == "passive":
			continue
		if not ability_ready(a):
			continue
		# 30% 概率用技能，避免每帧都放
		if randf() < 0.45:
			var kind := str(a.get("kind", ""))
			if (is_boss or elite) and kind in ["damage", "curse", "mind", "drain", "dot"]:
				_begin_windup(i, a, player.position)
				used = true
				break
			cast_slot(i, player.position)
			used = true
			break
	if used:
		return
	if basic_cd > 0.0:
		return
	basic_cd = 1.25 if not is_boss else 0.9
	var res := Combat.calc_damage(self, player, 1.0, "physical")
	player.take_damage(res["amount"], "physical", self)
	if lifesteal > 0.0:
		heal(res["amount"] * lifesteal)
	if world:
		world.float_text(player.position + Vector2(0, -22), "-" + str(int(res["amount"])), Color(1, 0.35, 0.35))
		world.spawn_effect("damage", player.position, 18.0, Color(0.9, 0.3, 0.3), 0.25)
		world.on_player_hurt(self)


func on_stolen(caster) -> bool:
	if money_value <= 0:
		return false
	var take := int(maxf(1.0, money_value * randf_range(0.3, 0.8)))
	money_value -= take
	caster.money += take
	if world:
		world.notify("你摸走了 %d 便士。" % take, "loot")
	return true


## 模板没写序列时按层级折算：tier 越高越强
func _seq_from_tier(tier: int) -> int:
	match tier:
		1: return 4
		2: return 6
		3: return 7
		4: return 8
	return 9
