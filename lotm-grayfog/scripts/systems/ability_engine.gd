class_name AbilityEngine
extends RefCounted
## 数据驱动技能执行器：按 ability.kind 分派到具体 handler。
## 新增途径/序列不需要改这里，只需要在 JSON 里给出 kind 与参数。

const TILE := 32.0

const KIND_COLORS := {
	"damage": Color(0.95, 0.35, 0.3),
	"dot": Color(0.55, 0.85, 0.35),
	"heal": Color(0.4, 0.95, 0.6),
	"buff": Color(0.95, 0.85, 0.4),
	"debuff": Color(0.7, 0.45, 0.9),
	"shield": Color(0.5, 0.75, 1.0),
	"summon": Color(0.8, 0.7, 1.0),
	"summon_minion": Color(0.8, 0.7, 1.0),
	"teleport": Color(0.6, 0.9, 1.0),
	"divination": Color(0.75, 0.8, 1.0),
	"stealth": Color(0.6, 0.6, 0.7),
	"transform": Color(0.9, 0.5, 0.8),
	"mind": Color(0.85, 0.5, 0.95),
	"dream": Color(0.6, 0.55, 0.95),
	"curse": Color(0.6, 0.2, 0.5),
	"aura": Color(0.9, 0.75, 0.4),
	"control": Color(0.7, 0.75, 0.9),
	"steal": Color(0.85, 0.8, 0.5),
	"ritual": Color(0.9, 0.6, 0.25),
	"resource": Color(0.5, 0.85, 1.0),
	"terrain": Color(0.45, 0.7, 0.5),
	"movement": Color(0.7, 0.9, 1.0),
	"luck": Color(0.95, 0.9, 0.45),
	"revive": Color(1.0, 0.95, 0.7),
	"clone": Color(0.75, 0.75, 0.95),
	"mark": Color(1.0, 0.6, 0.2),
	"drain": Color(0.75, 0.2, 0.35),
	"dispel": Color(0.85, 0.95, 1.0),
	"puppeteer": Color(0.8, 0.6, 0.7),
	"utility": Color(0.8, 0.8, 0.8),
	"craft": Color(0.85, 0.7, 0.5),
	"passive": Color(0.7, 0.7, 0.7),
	"copy": Color(0.6, 0.85, 0.95),
}


const ELEMENT_COLORS := {
	"physical": Color(0.92, 0.82, 0.7), "blade": Color(0.9, 0.92, 1.0), "bullet": Color(1.0, 0.78, 0.4),
	"holy": Color(1.0, 0.93, 0.6), "silver": Color(0.85, 0.9, 1.0), "hunter": Color(0.7, 0.95, 0.9),
	"fire": Color(1.0, 0.5, 0.22), "lightning": Color(0.6, 0.8, 1.0), "shadow": Color(0.45, 0.32, 0.62),
	"poison": Color(0.55, 0.85, 0.35), "mind": Color(0.85, 0.5, 0.95), "death": Color(0.55, 0.65, 0.6),
	"arcane": Color(0.7, 0.55, 1.0), "spatial": Color(0.55, 0.85, 1.0), "time": Color(0.8, 0.75, 0.95),
	"blood": Color(0.8, 0.16, 0.24), "nature": Color(0.5, 0.85, 0.5), "chaos": Color(0.7, 0.35, 0.85),
	"order": Color(0.75, 0.85, 1.0), "truth": Color(1.0, 0.95, 0.8), "fate": Color(0.95, 0.85, 0.5), "moon": Color(0.92, 0.36, 0.42),
}


static func flatten(a: Dictionary) -> Dictionary:
	"""把 {"params": {...}} 展开到顶层，技能引擎与 UI 用同一份扁平数据。"""
	var d: Dictionary = a.duplicate(true)
	var p: Dictionary = d.get("params", {})
	for k in p.keys():
		if not d.has(k):
			d[k] = p[k]
	return d


static func execute(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	ability = flatten(ability)
	var kind: String = str(ability.get("kind", "utility"))
	var atype: String = str(ability.get("type", ability.get("atype", "active")))
	if atype == "passive":
		return {"ok": false, "reason": "passive"}
	var aname := str(ability.get("name", "?"))
	if world != null:
		world.set_meta("last_ability", ability.duplicate(true))
		world.set_meta("fx_origin", caster.position)
		var elem := str(ability.get("element", ""))
		var fx_col: Color = ELEMENT_COLORS.get(elem, KIND_COLORS.get(kind, Color(0.8, 0.8, 0.9)))
		world.set_meta("fx_color", fx_col)
		if world.has_method("spawn_effect"):
			world.spawn_effect("cast", caster.position, 26.0, fx_col, 0.35)
		var is_basic_fx: bool = str(ability.get("id", "")) == "basic_attack"
		if not is_basic_fx:
			# 每个元素有自己的释放音；没有专属音的走通用 cast
			Sfx.play(Sfx.element_sound(elem), 0.85)
			if caster.is_player:
				Sfx.haptic("tap")
	if caster.has_method("play_swing"):
		var is_basic: bool = str(ability.get("id", "")) == "basic_attack" or float(ability.get("cost", 0.0)) <= 0.0
		var aim: Vector2 = target_pos - caster.position
		if is_basic and kind in ["damage", "dot", "drain", "control"]:
			caster.play_swing(aim)
			Sfx.play("swing", 0.7)
		else:
			caster.play_cast()
	if world:
		world.notify("%s 使用了「%s」" % [caster.display_name, aname], "ability")
		var icon_col: Color = ELEMENT_COLORS.get(str(ability.get("element", "")),
			KIND_COLORS.get(kind, Color(0.8, 0.8, 0.9)))
		if world.has_method("spawn_ability_fx"):
			world.spawn_ability_fx(str(ability.get("icon", "")), caster.position, icon_col, kind)
		# 作用范围圈：让「范围」看得见
		var rad_px := _radius_px(ability)
		if rad_px > 0.0 and world.has_method("spawn_effect"):
			var center: Vector2 = target_pos if kind not in ["aura", "buff", "shield", "heal"] else caster.position
			world.spawn_effect("range", center, rad_px, icon_col, 0.55)
		# 射程提示：从施法者到落点的一条虚线
		var rng_px := _radius_px(ability, "range")
		if rng_px > 0.0 and kind in ["damage", "dot", "control", "mind", "curse", "drain", "steal",
				"mark", "debuff", "dispel", "puppeteer", "dream"] and world.has_method("spawn_effect"):
			world.spawn_effect("reach", caster.position, rng_px, icon_col, 0.4, target_pos)

	var res: Dictionary = _dispatch(kind, caster, ability, target_pos, world)
	_extras(caster, ability, target_pos, world, res)
	return res


static func _dispatch(kind: String, caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	match kind:
		"damage": return _damage(caster, ability, target_pos, world)
		"dot": return _dot(caster, ability, target_pos, world)
		"heal": return _heal(caster, ability, target_pos, world)
		"buff": return _buff(caster, ability, target_pos, world, 1.0)
		"debuff": return _buff(caster, ability, target_pos, world, -1.0)
		"shield": return _shield(caster, ability, target_pos, world)
		"summon", "summon_minion": return _summon(caster, ability, target_pos, world)
		"teleport": return _teleport(caster, ability, target_pos, world)
		"divination": return _divination(caster, ability, target_pos, world)
		"stealth": return _stealth(caster, ability, target_pos, world)
		"transform": return _transform(caster, ability, target_pos, world)
		"mind", "dream": return _mind(caster, ability, target_pos, world, kind)
		"curse": return _curse(caster, ability, target_pos, world)
		"aura": return _aura(caster, ability, target_pos, world)
		"control": return _control(caster, ability, target_pos, world)
		"steal": return _steal(caster, ability, target_pos, world)
		"ritual": return _ritual(caster, ability, target_pos, world)
		"resource": return _resource(caster, ability, target_pos, world)
		"terrain": return _terrain(caster, ability, target_pos, world)
		"movement": return _movement(caster, ability, target_pos, world)
		"luck": return _luck(caster, ability, target_pos, world)
		"revive": return _revive(caster, ability, target_pos, world)
		"clone": return _clone(caster, ability, target_pos, world)
		"mark": return _mark(caster, ability, target_pos, world)
		"drain": return _drain(caster, ability, target_pos, world)
		"dispel": return _dispel(caster, ability, target_pos, world)
		"puppeteer": return _puppeteer(caster, ability, target_pos, world)
		"craft": return _craft(caster, ability, target_pos, world)
		"utility": return _utility(caster, ability, target_pos, world)
		"copy": return _copy(caster, ability, target_pos, world)
		_:
			if world:
				world.notify("「%s」没有可执行的引擎实现（kind=%s）" % [str(ability.get("name", "?")), kind], "warn")
			return {"ok": false, "reason": "no_handler", "kind": kind}


# ---------------------------------------------------------------- 目标选择

static func _radius_px(ability: Dictionary, key: String = "radius") -> float:
	return float(ability.get(key, 0.0)) * TILE


static func _is_hostile(a, b) -> bool:
	return a.team != b.team


static func _alive_in_radius(world, center: Vector2, radius_px: float) -> Array:
	var out: Array = []
	if world == null:
		return out
	for a in world.actors:
		if a.is_dead:
			continue
		if a.position.distance_to(center) <= radius_px:
			out.append(a)
	return out


static func _pick_target(caster, ability: Dictionary, target_pos: Vector2, world) -> Array:
	"""单体目标：先找落点周围的目标，再从施法距离内挑一个朝向夹角最小的可见目标。
	基础近战是 130° 扇形，避免两个像素错开就空挥；但不会越过射程或隔墙抓取。
	"""
	var reach := maxf(_radius_px(ability, "range"), 2.0 * TILE)
	var is_basic: bool = str(ability.get("id", "")) == "basic_attack"
	var select_radius: float = 1.7 * TILE if not is_basic else 2.2 * TILE
	var best = null
	var best_d := INF
	for a in _alive_in_radius(world, target_pos, select_radius):
		if not _is_hostile(caster, a):
			continue
		var d: float = a.position.distance_to(target_pos)
		if d <= reach + 18.0 and d < best_d:
			best_d = d
			best = a
	if best != null:
		return [best]
	var aim: Vector2 = (target_pos - caster.position).normalized()
	if aim.length() < 0.1:
		aim = caster.facing
	var best_score := INF
	for a in _alive_in_radius(world, caster.position, reach + 16.0):
		if not _is_hostile(caster, a):
			continue
		var off: Vector2 = a.position - caster.position
		var d: float = off.length()
		var angle: float = rad_to_deg(absf(off.normalized().angle_to(aim)))
		var cone: float = 65.0 if is_basic else 38.0
		# 贴身敌人允许 360° 反击，不要求像素级朝向
		if angle > cone and d > 46.0:
			continue
		var score: float = angle * 2.6 + d * 0.16
		if score < best_score:
			best_score = score
			best = a
	if best == null:
		return []
	return [best]


static func _targets(caster, ability: Dictionary, target_pos: Vector2, world, friendly: bool) -> Array:
	var radius := _radius_px(ability)
	var out: Array = []
	if radius > 0.0:
		var center: Vector2 = target_pos if not friendly else caster.position
		for a in _alive_in_radius(world, center, radius):
			if friendly:
				if a.team == caster.team:
					out.append(a)
			else:
				if _is_hostile(caster, a):
					out.append(a)
		if friendly and caster not in out:
			out.append(caster)
	else:
		if friendly:
			out = [caster]
		else:
			out = _pick_target(caster, ability, target_pos, world)
	return out


static func _fx(world, kind: String, pos: Vector2, radius: float, duration: float = 0.5) -> void:
	if world and world.has_method("spawn_effect"):
		var col: Color = KIND_COLORS.get(kind, Color.WHITE)
		var origin := Vector2.INF
		if world.has_meta("fx_color"):
			col = world.get_meta("fx_color")
		if world.has_meta("fx_origin"):
			origin = world.get_meta("fx_origin")
		world.spawn_effect(kind, pos, radius, col, duration, origin)
		if kind in ["damage", "dot", "curse", "drain", "steal", "mark", "mind", "dream", "control", "dispel"] and origin != Vector2.INF:
			var lab: Dictionary = world.get_meta("last_ability", {})
			var el := str(lab.get("element", "physical"))
			world.spawn_effect("projectile_" + el, pos, maxf(24.0, radius * 0.55), col, duration, origin)


# ---------------------------------------------------------------- 各类实现

static func _damage(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var targets := _targets(caster, ability, target_pos, world, false)
	var power := float(ability.get("power", 1.0))
	var element := str(ability.get("element", "physical"))
	var hits := []
	for t in targets:
		var scale_range: Array = ability.get("random_scale", [])
		var mult := 1.0
		if scale_range.size() == 2:
			mult = randf_range(float(scale_range[0]), float(scale_range[1]))
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var res := Combat.calc_damage(caster, t, power * mult, element, rng)
		var dealt: float = t.take_damage(res["amount"], element, caster)
		hits.append({"target": t, "amount": dealt, "crit": res["crit"]})
		var sup: Dictionary = res.get("suppress", {})
		if bool(sup.get("tag", false)) and world and dealt > 0.01:
			var sm := float(sup.get("mult", 1.0))
			world.float_text(t.position + Vector2(0, -40), "压制 ×%.1f" % sm, Color(0.85, 0.68, 1.0), 13)
			Sfx.play("e_suppress", 0.7)
			if caster.is_player:
				if not GameState.flags.has("sup_tip"):
					GameState.flags["sup_tip"] = 1
					world.notify("同途径的高位者会压制低位者——你很熟悉这种感觉。", "info")
		if world:
			if dealt <= 0.01:
				world.float_text(t.position + Vector2(0, -20), "免疫", Color(0.7, 0.75, 0.85))
				world.notify("%s 对这种伤害免疫——换净化弹、银弹或猎魔弹。" % str(t.display_name), "warn")
			else:
				world.float_text(t.position + Vector2(0, -20), str(int(round(dealt))),
					Color(1, 0.85, 0.4) if res["crit"] else Color(1, 0.45, 0.4))
				if res["crit"]:
					Sfx.play("crit")
					if caster.is_player:
						Sfx.haptic("crit")
					if world.has_method("shake"):
						world.shake(5.0, 0.2)
					if world.has_method("hitstop"):
						world.hitstop(0.06)
					world.spawn_effect("crit", t.position, TILE * 1.3, Color(1.0, 0.85, 0.4), 0.35)
				elif power >= 1.8 and world.has_method("shake"):
					world.shake(2.4, 0.12)
	var self_dmg := float(ability.get("self_damage", 0.0))
	if self_dmg > 0.0:
		caster.take_damage(self_dmg, "physical", caster)
	_fx(world, "damage", target_pos, maxf(_radius_px(ability), TILE), 0.4)
	return {"ok": true, "kind": "damage", "hits": hits}


static func _dot(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var targets := _targets(caster, ability, target_pos, world, false)
	var duration := float(ability.get("duration", 8.0))
	var element := str(ability.get("element", "physical"))
	var per_tick: float = caster.get_effective_stat("atk") * float(ability.get("power", 1.0)) * 0.35
	for t in targets:
		t.add_status({
			"id": str(ability.get("id", "dot")),
			"name": str(ability.get("name", "持续伤害")),
			"kind": "dot",
			"duration": duration,
			"tick_interval": float(ability.get("tick", 1.0)),
			"dot": per_tick,
			"element": element,
		})
	_fx(world, "dot", target_pos, maxf(_radius_px(ability), TILE * 0.8), 0.6)
	return {"ok": true, "kind": "dot", "count": targets.size()}


static func _heal(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var targets := _targets(caster, ability, target_pos, world, true)
	var amount: float = caster.get_effective_stat("atk") * float(ability.get("power", 0.5)) * 2.2
	var total := 0.0
	for t in targets:
		total += t.heal(amount)
		if world:
			world.float_text(t.position + Vector2(0, -24), "+" + str(int(total)), Color(0.5, 1, 0.6))
	_fx(world, "heal", caster.position, maxf(_radius_px(ability), TILE), 0.6)
	return {"ok": true, "kind": "heal", "amount": total}


static func _buff(caster, ability: Dictionary, target_pos: Vector2, world, sign: float) -> Dictionary:
	var targets := _targets(caster, ability, target_pos, world, sign > 0.0)
	var stat := str(ability.get("stat", "all"))
	var value := sign * float(ability.get("value", 0.2))
	var duration := float(ability.get("duration", 10.0))
	var mods := []
	if stat == "haste":
		mods = [{"stat": "speed", "mode": "pct", "value": value}]
	elif stat == "cooldown_reset":
		for t in targets:
			for k in t.cooldowns.keys():
				t.cooldowns[k] = 0.0
		return {"ok": true, "kind": "buff", "note": "cooldown_reset"}
	elif stat == "insight" or stat == "spellpower" or stat == "precision" or stat == "learning" or stat == "luck":
		mods = [{"stat": "atk", "mode": "pct", "value": value * 0.6}]
	elif stat == "pain_immune" or stat == "undying":
		mods = [{"stat": "def", "mode": "pct", "value": value}]
	else:
		mods = [{"stat": stat, "mode": "pct", "value": value}]
	for t in targets:
		t.add_status({
			"id": str(ability.get("id", "buff")),
			"name": str(ability.get("name", "强化")),
			"kind": "buff",
			"duration": duration,
			"mods": mods,
			"tag": "buff" if sign > 0.0 else "debuff",
		})
		var madness := float(ability.get("madness", 0.0))
		if madness > 0.0 and world and world.has_method("add_madness"):
			world.add_madness(madness)
	_fx(world, "buff" if sign > 0.0 else "debuff", caster.position, maxf(_radius_px(ability), TILE), 0.7)
	return {"ok": true, "kind": "buff", "count": targets.size()}


static func _shield(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var targets := _targets(caster, ability, target_pos, world, true)
	var amount: float = float(ability.get("amount", 30.0)) + caster.get_effective_stat("def") * 2.0
	for t in targets:
		t.add_status({
			"id": str(ability.get("id", "shield")),
			"name": str(ability.get("name", "护盾")),
			"kind": "shield",
			"duration": float(ability.get("duration", 8.0)),
			"amount": amount,
		})
	_fx(world, "shield", caster.position, maxf(_radius_px(ability), TILE), 0.8)
	return {"ok": true, "kind": "shield", "amount": amount, "count": targets.size()}


static func _summon(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	if world == null:
		return {"ok": false, "reason": "no_world"}
	var special := str(ability.get("special", ""))
	if special != "" and world.has_method("spawn_signature_summon"):
		var count := int(ability.get("count", 1))
		var spawned: Array = []
		for i in range(count):
			var offset := Vector2(cos(TAU * float(i) / float(maxi(count, 1))), sin(TAU * float(i) / float(maxi(count, 1)))) * TILE * 0.9
			var s = world.spawn_signature_summon(caster, ability, target_pos + offset, special)
			if s:
				spawned.append(s)
		_fx(world, "summon", target_pos, TILE * 2.0, 0.9)
		return {"ok": true, "kind": "summon", "special": special, "count": spawned.size()}
	if not world.has_method("spawn_summon"):
		return {"ok": false, "reason": "no_world"}
	var count := int(ability.get("count", 1))
	var spawned: Array = []
	for i in range(count):
		var offset := Vector2(cos(TAU * float(i) / float(maxi(count, 1))), sin(TAU * float(i) / float(maxi(count, 1)))) * TILE
		var s = world.spawn_summon(caster, ability, target_pos + offset)
		if s:
			spawned.append(s)
	_fx(world, "summon", target_pos, TILE * 1.5, 0.8)
	return {"ok": true, "kind": "summon", "count": spawned.size()}


static func _teleport(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var mode := str(ability.get("mode", "blink"))
	var dest := target_pos
	if mode == "random":
		var dist := minf(float(ability.get("distance", 8.0)) * TILE, 12.0 * TILE)
		dest = caster.position + Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(TILE, dist)
	if world and world.has_method("is_walkable") and not world.is_walkable(dest):
		return {"ok": false, "reason": "blocked"}
	if world and world.has_method("move_actor_to"):
		world.move_actor_to(caster, dest)
	_fx(world, "teleport", dest, TILE, 0.5)
	return {"ok": true, "kind": "teleport", "to": dest}


static func _divination(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var reveal := str(ability.get("reveal", "lore"))
	var accuracy := float(ability.get("accuracy", 0.8))
	var lines: Array = []
	if world and world.has_method("divine"):
		lines = world.divine(caster, reveal, accuracy)
	return {"ok": true, "kind": "divination", "reveal": reveal, "lines": lines}


static func _stealth(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	caster.add_status({
		"id": str(ability.get("id", "stealth")),
		"name": str(ability.get("name", "潜行")),
		"kind": "stealth",
		"duration": float(ability.get("duration", 8.0)),
		"mods": [{"stat": "dodge", "mode": "pct", "value": 0.35}],
	})
	caster.modulate = Color(1, 1, 1, 0.45)
	_fx(world, "stealth", caster.position, TILE, 0.4)
	return {"ok": true, "kind": "stealth"}


static func _transform(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var bonus := float(ability.get("bonus", 0.3))
	caster.add_status({
		"id": str(ability.get("id", "transform")),
		"name": str(ability.get("name", "变身")),
		"kind": "transform",
		"duration": float(ability.get("duration", 30.0)),
		"mods": [
			{"stat": "atk", "mode": "pct", "value": bonus},
			{"stat": "hp", "mode": "pct", "value": bonus * 0.5},
			{"stat": "speed", "mode": "pct", "value": bonus * 0.4},
		],
	})
	var disguise := str(ability.get("disguise", "beast"))
	caster.visual_shape = "beast" if disguise in ["werewolf", "beast", "mutant"] else "spirit"
	caster.queue_redraw()
	_fx(world, "transform", caster.position, TILE * 2.0, 0.9)
	return {"ok": true, "kind": "transform"}


static func _mind(caster, ability: Dictionary, target_pos: Vector2, world, kind: String) -> Dictionary:
	var targets := _targets(caster, ability, target_pos, world, false)
	var effect := str(ability.get("effect", "fear" if kind == "mind" else "sleep"))
	var special := str(ability.get("special", ""))
	for t in targets:
		var st := {
			"id": str(ability.get("id", kind)),
			"name": str(ability.get("name", "精神干涉")),
			"kind": "control",
			"effect": effect,
			"duration": float(ability.get("duration", 6.0)),
			"mods": [{"stat": "def", "mode": "pct", "value": -0.2}],
		}
		if special == "nightmare" or special == "dream_construct":
			st["effect"] = "sleep"
			st["tag"] = "mind"
			st["tick_interval"] = 1.2
			st["dot"] = caster.get_effective_stat("atk") * float(ability.get("power", 1.2)) * 0.22
			st["element"] = "mind"
			st["wake_fear"] = true
		t.add_status(st)
	_fx(world, "dream" if kind == "dream" else "mind", target_pos, maxf(_radius_px(ability), TILE * 1.8), 1.0)
	return {"ok": true, "kind": kind, "count": targets.size(), "special": special}


static func _curse(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var targets := _targets(caster, ability, target_pos, world, false)
	var power := float(ability.get("power", 1.0))
	for t in targets:
		t.add_status({
			"id": str(ability.get("id", "curse")),
			"name": str(ability.get("name", "诅咒")),
			"kind": "curse",
			"duration": float(ability.get("duration", 12.0)),
			"tick_interval": 1.5,
			"dot": caster.get_effective_stat("atk") * power * 0.28,
			"element": "shadow",
			"mods": [{"stat": "def", "mode": "pct", "value": -0.25}],
			"tag": "curse",
		})
	_fx(world, "curse", target_pos, maxf(_radius_px(ability), TILE * 1.2), 0.9)
	return {"ok": true, "kind": "curse", "count": targets.size()}


static func _aura(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	if world and world.has_method("spawn_aura"):
		world.spawn_aura(caster, ability)
	_fx(world, "aura", caster.position, maxf(_radius_px(ability), TILE * 2.0), 1.0)
	return {"ok": true, "kind": "aura"}


static func _control(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var targets := _targets(caster, ability, target_pos, world, false)
	var effect := str(ability.get("effect", "root"))
	var duration := float(ability.get("duration", 4.0))
	for t in targets:
		# 序列压制：目标序列高于施法者两级以上时，控制时间减半
		var d := duration
		if t.get("sequence") != null and caster.get("sequence") != null:
			if int(t.sequence) < int(caster.sequence) - 1:
				d *= 0.5
		t.add_status({
			"id": str(ability.get("id", "control")),
			"name": str(ability.get("name", "控制")),
			"kind": "control",
			"effect": effect,
			"duration": d,
		})
	_fx(world, "control", target_pos, maxf(_radius_px(ability), TILE * 1.5), 0.9)
	return {"ok": true, "kind": "control", "effect": effect, "count": targets.size()}


static func _steal(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var special := str(ability.get("special", ""))
	if special == "record":
		var last: Dictionary = world.get_meta("last_ability", {}) if world else {}
		if last.is_empty():
			return {"ok": false, "reason": "nothing_recorded"}
		caster.set_meta("recorded_ability", last.duplicate(true))
		if world:
			world.notify("记录下了一段非凡波动：%s" % str(last.get("name", "")), "ability")
		return {"ok": true, "kind": "record", "recorded": str(last.get("name", ""))}
	if special == "replay":
		var rec2: Dictionary = caster.get_meta("recorded_ability", {})
		if rec2.is_empty():
			return {"ok": false, "reason": "nothing_recorded"}
		var copy: Dictionary = rec2.duplicate(true)
		copy.erase("params")
		copy["id"] = str(rec2.get("id", "replay")) + "_replay"
		return execute(caster, copy, target_pos, world)
	var targets := _targets(caster, ability, target_pos, world, false)
	var got := ""
	if not targets.is_empty():
		var t = targets[0]
		var chance := float(ability.get("chance", 0.6))
		if randf() <= chance:
			if t.has_method("on_stolen") and t.on_stolen(caster):
				got = "成功"
			else:
				got = "落空"
		else:
			got = "被察觉"
			t.add_status({"id": "alert", "name": "警觉", "kind": "buff", "duration": 6.0,
				"mods": [{"stat": "atk", "mode": "pct", "value": 0.15}]})
	_fx(world, "steal", target_pos, TILE, 0.5)
	return {"ok": true, "kind": "steal", "result": got}


static func _ritual(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var power := float(ability.get("power", 1.0))
	var radius := maxf(_radius_px(ability), TILE * 2.0)
	for t in _alive_in_radius(world, caster.position, radius):
		if _is_hostile(caster, t):
			var res := Combat.calc_damage(caster, t, power * 2.0, "arcane")
			t.take_damage(res["amount"], "arcane", caster)
			if world:
				world.float_text(t.position + Vector2(0, -20), str(int(res["amount"])), Color(0.85, 0.6, 1.0))
	_fx(world, "ritual", caster.position, radius, 1.4)
	if world:
		world.notify("仪式完成：「%s」" % str(ability.get("name", "仪式")), "ritual")
	return {"ok": true, "kind": "ritual"}


static func _resource(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var amount := float(ability.get("amount", 20.0))
	caster.spirit = minf(caster.spirit_max, caster.spirit + amount)
	return {"ok": true, "kind": "resource", "spirit": caster.spirit}


static func _terrain(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	if world and world.has_method("spawn_zone"):
		world.spawn_zone(caster, ability, target_pos)
	_fx(world, "terrain", target_pos, maxf(_radius_px(ability), TILE * 2.0), 1.2)
	return {"ok": true, "kind": "terrain"}


static func _movement(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var dir: Vector2 = (target_pos - caster.position)
	if dir.length() < 1.0:
		dir = caster.facing
	var dist := minf(float(ability.get("distance", 4.0)) * TILE, 6.0 * TILE)
	var dest: Vector2 = caster.position + dir.normalized() * dist
	if world and world.has_method("is_walkable") and not world.is_walkable(dest):
		dest = caster.position + dir.normalized() * dist * 0.5
	if world and world.has_method("move_actor_to"):
		world.move_actor_to(caster, dest)
	_fx(world, "movement", dest, TILE, 0.35)
	return {"ok": true, "kind": "movement"}


static func _luck(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	caster.add_status({
		"id": str(ability.get("id", "luck")),
		"name": str(ability.get("name", "幸运")),
		"kind": "buff",
		"duration": float(ability.get("duration", 10.0)),
		"mods": [
			{"stat": "crit", "mode": "flat", "value": float(ability.get("value", 0.2))},
			{"stat": "dodge", "mode": "flat", "value": float(ability.get("value", 0.2)) * 0.5},
		],
	})
	_fx(world, "luck", caster.position, TILE, 0.6)
	return {"ok": true, "kind": "luck"}


static func _revive(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var ratio := float(ability.get("hp_ratio", 0.4))
	caster.heal(caster.hp_max * ratio)
	caster.add_status({"id": "invuln", "name": "命运庇护", "kind": "buff", "duration": 3.0,
		"mods": [{"stat": "def", "mode": "pct", "value": 1.0}]})
	_fx(world, "revive", caster.position, TILE * 2.0, 1.2)
	return {"ok": true, "kind": "revive"}


static func _clone(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	if world and world.has_method("spawn_clone"):
		world.spawn_clone(caster, ability)
	_fx(world, "clone", caster.position, TILE, 0.6)
	return {"ok": true, "kind": "clone"}


static func _mark(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var targets := _targets(caster, ability, target_pos, world, false)
	var bonus := float(ability.get("bonus", 0.25))
	for t in targets:
		t.add_status({
			"id": str(ability.get("id", "mark")),
			"name": str(ability.get("name", "标记")),
			"kind": "debuff",
			"duration": float(ability.get("duration", 12.0)),
			"mods": [{"stat": "def", "mode": "pct", "value": -bonus}],
			"tag": "mark",
		})
	_fx(world, "mark", target_pos, maxf(_radius_px(ability), TILE * 1.2), 0.6)
	return {"ok": true, "kind": "mark", "count": targets.size()}


static func _drain(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var targets := _targets(caster, ability, target_pos, world, false)
	var healed := 0.0
	var ratio := float(ability.get("heal_ratio", 0.5))
	for t in targets:
		var res := Combat.calc_damage(caster, t, float(ability.get("power", 1.5)), "blood")
		var dealt: float = t.take_damage(res["amount"], "blood", caster)
		healed += dealt * ratio
		if world:
			world.float_text(t.position + Vector2(0, -20), str(int(dealt)), Color(0.85, 0.25, 0.35))
	caster.heal(healed)
	_fx(world, "drain", target_pos, maxf(_radius_px(ability), TILE * 1.5), 0.8)
	return {"ok": true, "kind": "drain", "healed": healed}


static func _dispel(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var radius := maxf(_radius_px(ability), TILE * 2.0)
	var removed := 0
	for a in _alive_in_radius(world, target_pos, radius):
		for i in range(a.statuses.size() - 1, -1, -1):
			var s: Dictionary = a.statuses[i]
			if s.get("kind", "") in ["buff", "shield", "curse", "dot", "control"]:
				a.statuses.remove_at(i)
				removed += 1
	_fx(world, "dispel", target_pos, radius, 0.7)
	return {"ok": true, "kind": "dispel", "removed": removed}


static func _puppeteer(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	var special := str(ability.get("special", ""))
	var targets := _targets(caster, ability, target_pos, world, false)
	var dominated: Array = []
	for t in targets:
		if special == "make_puppet" and t.hp / maxf(1.0, t.hp_max) < 0.35:
			# 濒死者被直接做成秘偶
			t.take_damage(t.hp + 10.0, "death", caster)
			if world and world.has_method("spawn_signature_summon"):
				var puppet = world.spawn_signature_summon(caster, ability, t.position, "puppet_from", t)
				if puppet:
					dominated.append(puppet)
			continue
		t.add_status({
			"id": str(ability.get("id", "puppet")),
			"name": "被操控",
			"kind": "control",
			"effect": "puppet",
			"duration": float(ability.get("duration", 8.0)),
			"source_team": t.team,
		})
		t.team = caster.team
		dominated.append(t)
	_fx(world, "puppeteer", target_pos, maxf(_radius_px(ability), TILE * 1.5), 1.0)
	return {"ok": true, "kind": "puppeteer", "count": dominated.size(), "special": special}


static func _craft(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	if world and world.has_method("craft_action"):
		return world.craft_action(caster, ability)
	return {"ok": true, "kind": "craft"}


static func _utility(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	if world and world.has_method("utility_action"):
		return world.utility_action(caster, ability, target_pos)
	return {"ok": true, "kind": "utility"}


# ---------------------------------------------------------------- 被动

static func apply_passives(actor) -> void:
	"""把 type=passive 的能力折算进基础属性；id 幂等，可重复调用。"""
	if actor == null:
		return
	if not ("passive_applied" in actor):
		return
	if actor.passive_applied:
		return
	for a in actor.abilities:
		if str(a.get("type", a.get("atype", ""))) != "passive":
			continue
		var stat := str(a.get("stat", ""))
		var value := float(a.get("value", 0.0))
		if stat == "" or value == 0.0:
			continue
		match stat:
			"hp":
				actor.hp_max *= (1.0 + value)
				actor.hp = actor.hp_max
			"atk":
				actor.base_atk *= (1.0 + value)
			"def":
				actor.base_def *= (1.0 + value)
			"speed":
				actor.base_speed *= (1.0 + value)
			"crit":
				actor.crit_chance += value
			"dodge":
				actor.dodge += value
			"precision":
				actor.crit_chance += value * 0.5
				actor.dodge += value * 0.3
			_:
				pass
	actor.passive_applied = true


# ------------------------------------------------------------------ 扩展参数
# 封印物与高位能力写在 params 里的附加效果，统一在这里落地，保证「写了就有反馈」。

static func _extras(caster, ability: Dictionary, target_pos: Vector2, world, res: Dictionary) -> void:
	if world == null or not bool(res.get("ok", false)):
		return
	var power := float(ability.get("power", 0.0))
	var hostile := _targets(caster, ability, target_pos, world, false)
	var friends := _targets(caster, ability, target_pos, world, true)
	var col: Color = ELEMENT_COLORS.get(str(ability.get("element", "")), Color(0.85, 0.85, 0.95))
	if bool(ability.get("purify", false)) or bool(ability.get("burn_undead", false)):
		for t in hostile:
			if str(t.creature_type) in ["undead", "spirit", "demon"]:
				t.take_damage(t.hp_max * 0.25 + power * 0.5, "holy", caster)
				if world.has_method("spawn_effect"):
					world.spawn_effect("holy", t.position, 30.0, Color(1.0, 0.95, 0.7), 0.5)
		world.notify("净化之力扫过亡灵与邪祟。", "good")
	if bool(ability.get("seal", false)):
		for t in hostile:
			t.add_status({"id": "sealed", "name": "被封印", "kind": "debuff", "duration": 8.0,
				"remaining": 8.0, "mods": [{"stat": "atk", "mode": "pct", "value": -0.4},
					{"stat": "def", "mode": "pct", "value": -0.2}]})
		world.notify("目标的力量被短暂封印。", "good")
	if bool(ability.get("eye_kill", false)):
		for t in hostile:
			if t.is_boss:
				t.take_damage(t.hp_max * 0.12, "mind", caster)
			elif t.hp < t.hp_max * 0.35:
				t.take_damage(t.hp, "mind", caster)
		world.notify("那道目光带走了弱者的性命。", "danger")
	if bool(ability.get("storm", false)) or bool(ability.get("quake", false)):
		var rad := maxf(_radius_px(ability), TILE * 3.0)
		for t in _alive_in_radius(world, target_pos, rad):
			if _is_hostile(caster, t):
				t.take_damage(power * 0.6 + 12.0, "lightning" if bool(ability.get("storm", false)) else "physical", caster)
		if world.has_method("spawn_effect"):
			world.spawn_effect("storm" if bool(ability.get("storm", false)) else "quake",
				target_pos, rad, col, 0.8)
	if bool(ability.get("rot", false)):
		for t in hostile:
			t.add_status({"id": "rot", "name": "腐烂", "kind": "dot", "element": "poison",
				"duration": 8.0, "remaining": 8.0, "power": maxf(0.03, power * 0.02)})
	if bool(ability.get("weak_point", false)):
		for t in hostile:
			t.add_status({"id": "weak_point", "name": "弱点暴露", "kind": "debuff", "duration": 12.0,
				"remaining": 12.0, "mods": [{"stat": "def", "mode": "pct", "value": -0.35}]})
	if bool(ability.get("curse_target", false)):
		for t in hostile:
			t.add_status({"id": "misfortune", "name": "厄运", "kind": "debuff", "duration": 20.0,
				"remaining": 20.0, "mods": [{"stat": "crit", "mode": "flat", "value": -0.25}]})
	if bool(ability.get("regen", false)) or bool(ability.get("feed", false)):
		caster.heal(caster.hp_max * (0.25 if bool(ability.get("feed", false)) else 0.12))
	if bool(ability.get("drain", false)):
		var total := 0.0
		for t in hostile:
			var d := power * 0.5 + 6.0
			t.take_damage(d, "blood", caster)
			total += d
		if total > 0.0:
			caster.heal(total * 0.5)
	if bool(ability.get("stealth_self", false)) or bool(ability.get("ghost", false)):
		caster.add_status({"id": "extra_stealth", "name": "隐匿", "kind": "buff", "duration": 6.0,
			"remaining": 6.0, "mods": [{"stat": "stealth", "mode": "flat", "value": 40}]})
	if bool(ability.get("silent", false)):
		world.notify("四周的声音被压了下去。", "mystic")
	if bool(ability.get("spirit_talk", false)):
		world.notify("你听见了灵界传来的低语。", "divination")
	if bool(ability.get("identify", false)) and not hostile.is_empty():
		var t0 = hostile[0]
		world.notify("鉴定：%s（%s），生命 %d/%d。" % [t0.display_name, str(t0.creature_type),
			int(t0.hp), int(t0.hp_max)], "divination")
	if bool(ability.get("revive", false)):
		for f in world.actors:
			if is_instance_valid(f) and f.is_dead and f.is_player == false and f.is_ally:
				f.revive(f.hp_max * 0.4)
				world.notify("%s 被拉了回来。" % f.display_name, "good")
				break
	if bool(ability.get("travel", false)) and caster.is_player:
		caster.position = target_pos
		if world.has_method("spawn_effect"):
			world.spawn_effect("portal", target_pos, 40.0, col, 0.6)
	if int(ability.get("count", 1)) > 1 and str(ability.get("kind", "")) in ["heal", "terrain"]:
		for i in range(1, mini(4, int(ability.get("count", 1)))):
			caster.heal(caster.hp_max * 0.06)


static func _copy(caster, ability: Dictionary, target_pos: Vector2, world) -> Dictionary:
	"""博学者「解析 + 模仿」：解析最近敌人的一个非凡能力并以削弱版施放。
	原著：同序列模仿出来的能力始终不如原版，对手越强失败可能越高。"""
	var best = null
	var best_d := 1e9
	var reach := maxf(_radius_px(ability, "range"), 6.0 * TILE)
	if world:
		for a in world.actors:
			if a.is_dead or a.team == caster.team:
				continue
			var d: float = a.position.distance_to(caster.position)
			if d < best_d and d <= reach:
				best = a
				best_d = d
	if best == null:
		if world:
			world.notify("解析失败：范围内没有可模仿的目标", "warn")
		return {"ok": false, "reason": "no_target", "kind": "copy"}
	var pool: Array = []
	for ab in best.abilities:
		var k := str(ab.get("kind", "utility"))
		if k == "passive" or k == "copy":
			continue
		pool.append(ab)
	if pool.is_empty():
		if world:
			world.notify("解析失败：目标没有可模仿的非凡能力", "warn")
		return {"ok": false, "reason": "no_ability", "kind": "copy"}
	# 对手越强，模仿失败概率越高
	var fail_chance := clampf(0.15 + float(best.level - caster.level) * 0.04, 0.05, 0.75)
	if randf() < fail_chance:
		if world:
			world.notify("解析「%s」失败：未能理解其原理" % str(best.display_name), "warn")
		return {"ok": false, "reason": "parse_fail", "kind": "copy"}
	var src: Dictionary = flatten(pool[randi() % pool.size()])
	var mimic: Dictionary = src.duplicate(true)
	mimic["name"] = "模仿·" + str(src.get("name", "?"))
	if mimic.has("power"):
		mimic["power"] = float(src.get("power", 1.0)) * 0.8
	mimic["cost"] = 0.0
	if world:
		world.notify("解析成功，模仿了「%s」（威力约为原版八成）" % str(src.get("name", "?")), "ability")
	var res: Dictionary = _dispatch(str(mimic.get("kind", "utility")), caster, mimic, best.position, world)
	res["copied"] = str(src.get("name", ""))
	return res


static func mastery_info(caster, ability: Dictionary) -> Dictionary:
	## 原著规则：能力威力随「魔药消化进度」和「本身序列发展」提升（魔术师「空气弹」条目原文）。
	## 当前序列魔药：消化度越高威力/范围越大、冷却/灵性消耗越低；
	## 已掌握的过往序列能力：随当前序列晋升获得层面提升，完全消化过的序列额外保留精通加成。
	var neutral := {"power_pct": 0.0, "radius_pct": 0.0, "range_pct": 0.0, "cd_pct": 0.0, "cost_pct": 0.0,
		"is_current": true, "origin_seq": 10}
	if caster == null or not bool(caster.get("is_player")) or GameState == null or GameState == null:
		return neutral
	var cur_seq := int(GameState.sequence)
	var origin := int(ability.get("origin_seq", ability.get("seq", cur_seq)))
	if origin < cur_seq:
		return neutral
	var d := clampf(float(GameState.digestion) / 100.0, 0.0, 1.0)
	if origin == cur_seq:
		return {"power_pct": 0.45 * d, "radius_pct": 0.22 * d, "range_pct": 0.15 * d,
			"cd_pct": 0.22 * d, "cost_pct": 0.20 * d, "is_current": true, "origin_seq": origin}
	var gap := maxi(0, origin - cur_seq)
	var tier_g := minf(1.1, 0.16 * float(gap))
	var mastered: Dictionary = GameState.flags.get("digested_seq", {})
	var mast_bonus := 0.22 if bool(mastered.get(str(origin), false)) else 0.10 * d
	return {"power_pct": tier_g + mast_bonus, "radius_pct": 0.06 * float(gap),
		"range_pct": 0.05 * float(gap), "cd_pct": minf(0.3, 0.035 * float(gap)),
		"cost_pct": 0.0, "is_current": false, "origin_seq": origin}


static func scale_for_caster(caster, ability: Dictionary) -> Dictionary:
	var out := ability.duplicate(true)
	var info := mastery_info(caster, ability)
	var pm := 1.0 + float(info.get("power_pct", 0.0))
	var rm := 1.0 + float(info.get("radius_pct", 0.0))
	var rgm := 1.0 + float(info.get("range_pct", 0.0))
	if out.has("power") or str(out.get("kind", "")) in ["damage", "dot", "drain"]:
		out["power"] = float(out.get("power", 1.0)) * pm
	if float(out.get("radius", 0.0)) > 0.0:
		out["radius"] = float(out.get("radius", 0.0)) * rm
	if out.has("params") and out["params"] is Dictionary and (out["params"] as Dictionary).has("radius"):
		out["params"]["radius"] = float(out["params"].get("radius", 0.0)) * rm
	if float(out.get("range", 0.0)) > 0.0:
		out["range"] = float(out.get("range", 0.0)) * rgm
	if float(out.get("cooldown", 0.0)) > 0.0:
		out["cooldown"] = maxf(0.8, float(out.get("cooldown", 0.0)) * (1.0 - float(info.get("cd_pct", 0.0))))
	if float(out.get("cost", 0.0)) > 0.0:
		out["cost"] = maxf(0.0, float(out.get("cost", 0.0)) * (1.0 - float(info.get("cost_pct", 0.0))))
	# 源质印记的专属权柄加成（与源质面板的「恩惠」说明一一对应）
	if caster != null and bool(caster.get("is_player")) and GameState != null:
		var owned: Dictionary = GameState.flags.get("sefirah_claimed", {})
		var el2 := str(out.get("element", ""))
		var kind2 := str(out.get("kind", ""))
		if owned.has("chaos_sea") and el2 in ["holy", "lightning"] and kind2 in ["damage", "dot"]:
			out["power"] = float(out.get("power", 1.0)) * 1.2
		if owned.has("calamity") and (el2 == "fire" or kind2 == "curse"):
			out["power"] = float(out.get("power", 1.0)) * 1.2
		if owned.has("castle") and (kind2 in ["teleport", "divination"] or str(out.get("name", "")).contains("占卜")):
			out["cooldown"] = maxf(0.8, float(out.get("cooldown", 5.0)) * 0.85)
		if owned.has("light_key") and kind2 in ["luck", "divination"]:
			out["cooldown"] = maxf(0.8, float(out.get("cooldown", 5.0)) * 0.8)
	return out
