extends Node2D
class_name Actor
## 所有可战斗/可交互实体的基类：属性、状态、技能冷却、绘制。
## 不使用物理引擎，移动与碰撞由 World 的格子系统裁决，保证确定性与性能。

signal died(actor)
signal damaged(actor, amount, is_crit)
signal healed(actor, amount)

enum Team { PLAYER = 1, HOSTILE = 2, NEUTRAL = 3 }

var seq: int = 9
var path_id: String = ""
var display_name: String = "无名者"
var team: int = Team.NEUTRAL
var creature_type: String = "human"
var actor_id: String = ""

var level: int = 1
var hp: float = 100.0
var hp_max: float = 100.0
var spirit: float = 50.0
var spirit_max: float = 50.0
var base_atk: float = 10.0
var base_def: float = 2.0
var base_speed: float = 140.0
var crit_chance: float = 0.05
var dodge: float = 0.0

var statuses: Array[Dictionary] = []
var abilities: Array[Dictionary] = []
var cooldowns: Dictionary = {}
var facing: Vector2 = Vector2.DOWN
var is_dead: bool = false
var is_player: bool = false
var passive_applied: bool = false
var invulnerable_time: float = 0.0
var elite: bool = false
var elite_affix: String = ""
var targeted: bool = false

var visual_shape: String = "human"
var visual_color: Color = Color(0.55, 0.55, 0.62)
var visual_scale: float = 1.0
var world = null
## 2D 贴图（assets/art/actors/*.png）。为空时回退到程序化几何绘制。
var sprite_key: String = ""
var sprite_height: float = 48.0
var _sprite: Sprite2D = null

var _hit_flash: float = 0.0
var _bob: float = 0.0
var awaken_flash: float = 0.0

# ---------------- 程序化动作表现 ----------------
## 行走摆动 / 挥击前冲 / 施法上浮 / 受击挤压 / 出生淡入 / 死亡倒地，全部代码驱动，
## 不依赖逐帧美术，任何贴图都能"动起来"。
var _anim_t: float = 0.0
var _anim_prev: Vector2 = Vector2.ZERO
var _anim_move: float = 0.0
var _anim_swing: float = 0.0
var _anim_swing_dir: Vector2 = Vector2.ZERO
var _anim_cast: float = 0.0
var _anim_hit: float = 0.0
var _anim_knock: Vector2 = Vector2.ZERO
var _anim_dead: float = 0.0
var _anim_spawn: float = 0.35
var _sprite_base_pos: Vector2 = Vector2.ZERO
var _sprite_base_scale: Vector2 = Vector2.ONE
var _flip: bool = false
var _step_cd: float = 0.0


func configure(p_name: String, p_team: int, p_hp: float, p_atk: float, p_def: float, p_speed: float = 140.0) -> void:
	display_name = p_name
	team = p_team
	hp_max = p_hp
	hp = p_hp
	base_atk = p_atk
	base_def = p_def
	base_speed = p_speed
	actor_id = "%s_%d" % [p_name, randi()]


func set_abilities(list: Array) -> void:
	abilities.clear()
	var next_cd: Dictionary = {}
	for a in list:
		var copy: Dictionary = AbilityEngine.flatten(a as Dictionary)
		abilities.append(copy)
		var key := str(copy.get("id", copy.get("name", "?")))
		next_cd[key] = float(cooldowns.get(key, 0.0))
	cooldowns = next_cd
	passive_applied = false
	AbilityEngine.apply_passives(self)


func _base_stat(stat: String) -> float:
	match stat:
		"hp": return hp_max
		"atk": return base_atk
		"def": return base_def
		"speed": return base_speed
		"spirit": return spirit_max
		"crit": return crit_chance
		"dodge": return dodge
		_: return 0.0


func get_effective_stat(stat: String) -> float:
	var base := _base_stat(stat)
	var pct := 0.0
	var flat := 0.0
	for s in statuses:
		var mods: Array = s.get("mods", [])
		for m in mods:
			var ms: String = str(m.get("stat", ""))
			if ms != stat and ms != "all":
				continue
			if str(m.get("mode", "pct")) == "flat":
				flat += float(m.get("value", 0.0))
			else:
				pct += float(m.get("value", 0.0))
	var v := maxf(0.0, base * (1.0 + pct) + flat)
	return v


func element_multiplier(element: String) -> float:
	return Combat.element_multiplier(creature_type, element)


func is_controlled() -> bool:
	return Combat.has_control(self)


func can_act() -> bool:
	if is_dead:
		return false
	var ct := Combat.control_type(self)
	return ct != "stun" and ct != "frozen" and ct != "petrified"


func add_status(def: Dictionary) -> void:
	var copy: Dictionary = def.duplicate(true)
	copy["remaining"] = float(copy.get("duration", 5.0))
	if not copy.has("tick_timer"):
		copy["tick_timer"] = float(copy.get("tick_interval", 1.0))
	# 同名状态刷新时长，不无限叠加
	for i in range(statuses.size()):
		if str(statuses[i].get("id", "")) == str(copy.get("id", "")):
			statuses[i] = copy
			return
	statuses.append(copy)


func remove_status(id: String) -> void:
	for i in range(statuses.size() - 1, -1, -1):
		if str(statuses[i].get("id", "")) == id:
			statuses.remove_at(i)


func has_status(id: String) -> bool:
	for s in statuses:
		if str(s.get("id", "")) == id:
			return true
	return false


func take_damage(amount: float, element: String = "physical", source = null) -> float:
	if is_dead:
		return 0.0
	if invulnerable_time > 0.0:
		return 0.0
	var dmg := amount
	# 睡眠/梦魇：受到外来伤害会惊醒并转为恐惧
	if source != self and not is_player:
		for st in statuses.duplicate():
			if bool(st.get("wake_fear", false)) and str(st.get("effect", "")) == "sleep":
				remove_status(str(st.get("id", "")))
				add_status({"id": "fear", "name": "恐惧", "kind": "debuff", "duration": 4.0,
					"mods": [{"stat": "atk", "mode": "pct", "value": -0.3}]})
	if is_player:
		dmg *= GameState.damage_taken_mod()
	# 护盾优先吸收
	for s in statuses:
		if s.get("kind", "") == "shield":
			var pool := float(s.get("amount", 0.0))
			var absorbed := minf(pool, dmg)
			s["amount"] = pool - absorbed
			dmg -= absorbed
			if float(s["amount"]) <= 0.0:
				s["remaining"] = 0.0
			if dmg <= 0.0:
				_hit_flash = 0.12
				queue_redraw()
				return absorbed
	hp -= dmg
	_hit_flash = 0.12
	_anim_hit = 0.2
	if source != null and source != self and is_instance_valid(source):
		var kdir: Vector2 = (position - source.position)
		if kdir.length() > 0.01:
			_anim_knock = kdir.normalized() * minf(10.0, 2.0 + dmg * 0.25)
		Sfx.play("hit" if dmg < 30.0 else "hit_heavy")
	if source == null or source == self:
		Sfx.play("hit")
	if source != null and source != self and source.has_method("on_hit_landed"):
		source.on_hit_landed(self, dmg)
	damaged.emit(self, dmg, false)
	if hp <= 0.0:
		hp = 0.0
		die(source)
	queue_redraw()
	return dmg


func heal(amount: float) -> float:
	if is_dead:
		return 0.0
	var before := hp
	hp = minf(hp_max, hp + amount)
	var delta := hp - before
	if delta > 0.0:
		_anim_cast = maxf(_anim_cast, 0.22)
	if delta > 0.0:
		healed.emit(self, delta)
	queue_redraw()
	return delta


func spend_spirit(cost: float) -> bool:
	if spirit < cost:
		return false
	spirit -= cost
	return true


func die(killer = null) -> void:
	if is_dead:
		return
	is_dead = true
	_anim_dead = 0.0
	Sfx.play("death")
	statuses.clear()
	died.emit(self)


func tick(delta: float) -> void:
	_anim_step(delta)
	if is_dead:
		return
	if invulnerable_time > 0.0:
		invulnerable_time = maxf(0.0, invulnerable_time - delta)
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta)
		queue_redraw()
	_bob += delta
	if awaken_flash > 0.0:
		awaken_flash = maxf(0.0, awaken_flash - delta)
		queue_redraw()
	var i := statuses.size() - 1
	while i >= 0:
		var s: Dictionary = statuses[i]
		s["remaining"] = float(s.get("remaining", 0.0)) - delta
		# 持续伤害 / 持续治疗
		var tick_interval := float(s.get("tick_interval", 0.0))
		if tick_interval > 0.0:
			s["tick_timer"] = float(s.get("tick_timer", 0.0)) - delta
			if float(s["tick_timer"]) <= 0.0:
				s["tick_timer"] = tick_interval
				if s.has("dot"):
					take_damage(float(s["dot"]), str(s.get("element", "physical")), self)
				if s.has("hot"):
					heal(float(s["hot"]))
				if is_dead:
					return
		if float(s.get("remaining", 0.0)) <= 0.0:
			if str(s.get("effect", "")) == "puppet" and s.has("source_team"):
				team = int(s["source_team"])
			statuses.remove_at(i)
		i -= 1
	# 冷却
	for k in cooldowns.keys():
		if float(cooldowns[k]) > 0.0:
			cooldowns[k] = maxf(0.0, float(cooldowns[k]) - delta)
	# 灵性自然回复
	var regen := delta * (0.6 + spirit_max * 0.004)
	if is_player:
		regen *= SurvivalSystem.spirit_mod()
	spirit = minf(spirit_max, spirit + regen)


func cooldown_left(ability: Dictionary) -> float:
	return float(cooldowns.get(str(ability.get("id", ability.get("name", "?"))), 0.0))


func ability_ready(ability: Dictionary) -> bool:
	if is_dead or not can_act():
		return false
	if cooldown_left(ability) > 0.0:
		return false
	if float(ability.get("cost", 0.0)) > spirit:
		return false
	return true


func start_cooldown(ability: Dictionary) -> void:
	var key := str(ability.get("id", ability.get("name", "?")))
	cooldowns[key] = float(ability.get("cooldown", ability.get("cd", 5.0)))
	spirit -= float(ability.get("cost", 0.0))


func cast_slot(index: int, target_position: Vector2) -> bool:
	if index < 0 or index >= abilities.size():
		return false
	var a: Dictionary = abilities[index]
	if not ability_ready(a):
		return false
	var sc: Dictionary = AbilityEngine.scale_for_caster(self, a)
	start_cooldown(sc)
	AbilityEngine.execute(self, sc, target_position, world)
	return true


func move_by(delta_pos: Vector2) -> void:
	if delta_pos.length() < 0.001:
		return
	facing = delta_pos.normalized()
	if world and world.has_method("try_move_actor"):
		world.try_move_actor(self, delta_pos)
	else:
		position += delta_pos


## 刷新角色贴图；贴图缺失时保持程序化外观。
func refresh_sprite() -> void:
	if sprite_key == "":
		if _sprite:
			_sprite.visible = false
		queue_redraw()
		return
	var tex: Texture2D = Art.actor_texture(sprite_key)
	if tex == null:
		if _sprite:
			_sprite.visible = false
		queue_redraw()
		return
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.centered = true
		add_child(_sprite)
	_sprite.texture = tex
	_sprite.visible = true
	var h := maxf(28.0, sprite_height)
	var k := h / maxf(1.0, float(tex.get_height()))
	_sprite.scale = Vector2(k, k)
	# 脚底对齐原点
	_sprite_base_pos = Vector2(0, -h * 0.5 + 4.0)
	_sprite_base_scale = Vector2(k, k)
	_sprite.position = _sprite_base_pos
	_sprite.scale = _sprite_base_scale
	_sprite.rotation = 0.0
	_sprite.modulate = Color(1, 1, 1, 1)
	_anim_prev = position
	_anim_spawn = 0.35
	queue_redraw()


## 挥击/近战前冲动作。
func play_swing(dir: Vector2 = Vector2.ZERO) -> void:
	_anim_swing = 0.24
	if dir.length() > 0.01:
		_anim_swing_dir = dir.normalized()
		facing = _anim_swing_dir
	else:
		_anim_swing_dir = facing if facing.length() > 0.01 else Vector2.DOWN


## 施法动作：上浮 + 放大 + 提亮。
func play_cast() -> void:
	_anim_cast = 0.4


func _anim_step(delta: float) -> void:
	if _sprite == null or not _sprite.visible:
		return
	_anim_t += delta
	var vel := (position - _anim_prev) / maxf(delta, 0.0001)
	_anim_prev = position
	var moving := clampf(vel.length() / 110.0, 0.0, 1.0)
	_anim_move = lerpf(_anim_move, moving, minf(1.0, delta * 12.0))
	var offset := Vector2.ZERO
	var sx := 1.0
	var sy := 1.0
	var rot := 0.0
	# 呼吸
	sy += sin(_anim_t * 2.4) * 0.018
	# 行走：颠簸 + 左右摇摆
	if _anim_move > 0.02:
		var step := sin(_anim_t * 12.0)
		offset.y -= absf(step) * 3.2 * _anim_move
		rot += step * 0.06 * _anim_move
		sx += 0.02 * _anim_move
		_step_cd -= delta
		if _step_cd <= 0.0 and is_player:
			_step_cd = 0.32
			Sfx.play("step")
	# 挥击前冲
	if _anim_swing > 0.0:
		_anim_swing = maxf(0.0, _anim_swing - delta)
		var p := 1.0 - _anim_swing / 0.24
		var lunge := sin(p * PI)
		offset += _anim_swing_dir * lunge * 11.0
		sx += lunge * 0.12
		sy += lunge * 0.06
		rot += lunge * 0.16 * (1.0 if _anim_swing_dir.x >= 0.0 else -1.0)
	# 施法
	if _anim_cast > 0.0:
		_anim_cast = maxf(0.0, _anim_cast - delta)
		var lift := sin((1.0 - _anim_cast / 0.4) * PI)
		offset.y -= lift * 6.0
		sx += lift * 0.10
		sy += lift * 0.14
	# 受击挤压
	if _anim_hit > 0.0:
		_anim_hit = maxf(0.0, _anim_hit - delta)
		var ph := _anim_hit / 0.2
		sx -= 0.10 * ph
		sy += 0.08 * ph
		offset += Vector2(randf_range(-3.0, 3.0), randf_range(-2.0, 2.0)) * ph
	# 击退
	if _anim_knock.length() > 0.5:
		_anim_knock = _anim_knock.lerp(Vector2.ZERO, minf(1.0, delta * 14.0))
		offset += _anim_knock
	# 出生淡入
	var alpha := 1.0
	if _anim_spawn > 0.0:
		_anim_spawn = maxf(0.0, _anim_spawn - delta)
		var ps := _anim_spawn / 0.35
		alpha = 1.0 - ps
		offset.y -= ps * 14.0
		sy *= 1.0 + ps * 0.12
	# 死亡：倒地 + 消散
	if is_dead:
		_anim_dead += delta
		var pd := clampf(_anim_dead / 0.6, 0.0, 1.0)
		alpha = 1.0 - pd
		rot += pd * 1.2
		offset.y += pd * 10.0
		sy *= 1.0 - pd * 0.25
		if pd >= 1.0:
			if not is_player and team == Team.HOSTILE:
				if world != null and world.has_method("_remove_actor"):
					world._remove_actor(self)
				else:
					queue_free()
			else:
				_sprite.visible = false
			return
	_sprite.position = _sprite_base_pos + offset
	_sprite.scale = Vector2(_sprite_base_scale.x * sx, _sprite_base_scale.y * sy)
	_sprite.rotation = rot
	if absf(facing.x) > 0.15:
		_flip = facing.x < 0.0
	_sprite.flip_h = _flip
	var m := Color(1, 1, 1, alpha)
	if _hit_flash > 0.0:
		m = Color(1.0, 0.55, 0.52, alpha)
	elif _anim_cast > 0.0:
		m = Color(1.18, 1.14, 1.0, alpha)
	_sprite.modulate = m


func _draw() -> void:
	var c := visual_color
	if _hit_flash > 0.0:
		c = c.lerp(Color(1, 0.35, 0.3), 0.65)
	var s := visual_scale
	var bob := sin(_bob * 3.0) * 1.2
	var has_art := _sprite != null and _sprite.visible
	if awaken_flash > 0.0:
		var t := 1.0 - awaken_flash / 1.6
		var rr := 34.0 + t * 92.0
		draw_circle(Vector2(0, -6), 26.0 + 22.0 * (1.0 - t), Color(c.r, c.g, c.b, 0.12 * (1.0 - t)))
		draw_arc(Vector2(0, -6), rr, 0, TAU, 48, Color(1.0, 0.85, 0.45, 0.85 * (1.0 - t)), 3.0)
		for i in range(6):
			var ang := TAU * float(i) / 6.0 + t * 2.0
			draw_circle(Vector2(cos(ang), sin(ang)) * rr * 0.7 + Vector2(0, -6), 2.4, Color(1.0, 0.9, 0.6, 1.0 - t))
	if not has_art:
		match visual_shape:
			"human":
				# 身体（大衣）
				draw_rect(Rect2(-7 * s, -4 * s + bob, 14 * s, 18 * s), c.darkened(0.15))
				# 肩
				draw_rect(Rect2(-9 * s, -6 * s + bob, 18 * s, 6 * s), c)
				# 头
				draw_circle(Vector2(0, -12 * s + bob), 5.2 * s, Color(0.92, 0.84, 0.76))
				# 帽子
				draw_rect(Rect2(-9 * s, -20 * s + bob, 18 * s, 3 * s), Color(0.12, 0.11, 0.13))
				draw_rect(Rect2(-5.5 * s, -26 * s + bob, 11 * s, 7 * s), Color(0.12, 0.11, 0.13))
			"beast":
				draw_circle(Vector2(0, bob), 11 * s, c)
				draw_circle(Vector2(-8 * s, -8 * s + bob), 4 * s, c.darkened(0.1))
				draw_circle(Vector2(8 * s, -8 * s + bob), 4 * s, c.darkened(0.1))
				draw_circle(Vector2(-3.5 * s, -2 * s + bob), 1.6 * s, Color(0.95, 0.2, 0.15))
				draw_circle(Vector2(3.5 * s, -2 * s + bob), 1.6 * s, Color(0.95, 0.2, 0.15))
			"spirit":
				draw_circle(Vector2(0, bob), 10 * s, Color(c.r, c.g, c.b, 0.55))
				draw_circle(Vector2(0, bob), 6 * s, Color(c.r, c.g, c.b, 0.8))
			"construct":
				draw_rect(Rect2(-9 * s, -12 * s + bob, 18 * s, 22 * s), c)
				draw_rect(Rect2(-5 * s, -8 * s + bob, 10 * s, 5 * s), Color(0.95, 0.75, 0.3))
			"god":
				draw_circle(Vector2(0, bob), 26 * s, Color(c.r, c.g, c.b, 0.25))
				draw_circle(Vector2(0, bob), 16 * s, Color(c.r, c.g, c.b, 0.75))
				for i in range(8):
					var ang := TAU * float(i) / 8.0 + _bob * 0.4
					draw_line(Vector2(0, bob) + Vector2(cos(ang), sin(ang)) * 18 * s,
						Vector2(0, bob) + Vector2(cos(ang), sin(ang)) * 26 * s,
						Color(c.r, c.g, c.b, 0.7), 1.5)
			_:
				draw_circle(Vector2(0, bob), 10 * s, c)
	# 精英光环 / 锁定标记
	if elite:
		draw_arc(Vector2(0, -4), 26.0 * s, 0, TAU, 32, Color(0.95, 0.72, 0.28, 0.55), 2.0)
		draw_arc(Vector2(0, -4), 30.0 * s, -PI * 0.5, PI * 0.5, 18, Color(0.95, 0.72, 0.28, 0.28), 1.2)
	if targeted:
		var tr := 22.0 * s
		var col := Color(0.95, 0.82, 0.45, 0.9)
		for i in range(4):
			var ang := PI * 0.25 + i * PI * 0.5
			var dir := Vector2(cos(ang), sin(ang))
			draw_line(dir * tr, dir * (tr + 7.0), col, 2.0)
	# 血条
	var bar_y := (-sprite_height - 6.0) if has_art else (-34.0 * s)
	if hp < hp_max - 0.01:
		var w := 26.0 * s
		draw_rect(Rect2(-w * 0.5, bar_y, w, 3.0), Color(0.1, 0.1, 0.1, 0.85))
		draw_rect(Rect2(-w * 0.5, bar_y, w * clampf(hp / hp_max, 0.0, 1.0), 3.0),
			Color(0.75, 0.18, 0.2) if team != Team.PLAYER else Color(0.3, 0.7, 0.4))
	# 状态角标
	if not statuses.is_empty():
		for i in range(mini(statuses.size(), 4)):
			draw_circle(Vector2(-12 * s + i * 7.0, bar_y - 6.0), 2.2, Color(0.65, 0.5, 0.9))
	if is_controlled():
		draw_arc(Vector2(0, bar_y + 4.0), 6.0 * s, 0, TAU, 12, Color(0.9, 0.8, 0.3), 1.2)
