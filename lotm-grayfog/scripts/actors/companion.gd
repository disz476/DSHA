extends "res://scripts/actors/actor.gd"
class_name Companion
## 随行同伴：跟随玩家、攻击敌对目标、会使用自己的技能，濒死时退场而非死亡。

var companion_id: String = ""
var owner_player = null
var attack_range: float = 64.0
var aggro_range: float = 280.0
var attack_cd: float = 0.0
var downed_timer: float = 0.0
var affinity: int = 0
var hold_pos: Vector2 = Vector2.ZERO


func setup_from_def(cid: String) -> void:
	var d := CompanionSystem.def(cid)
	companion_id = cid
	if d.is_empty():
		return
	display_name = str(d.get("name", cid))
	team = Team.PLAYER
	creature_type = "human"
	configure(display_name, Team.PLAYER, float(d.get("hp", 120)), float(d.get("atk", 12)), 1.5, 130.0)
	visual_color = Color(0.55, 0.75, 0.95)
	sprite_key = str(d.get("portrait", "npc_female"))
	sprite_height = 52.0
	refresh_sprite()
	creature_type = "human"
	affinity = CompanionSystem.affinity(cid)
	# 同伴携带两个本途径的低阶能力，按技能表自动挑选主动技
	var abs_list: Array = []
	var pid := str(d.get("pathway", ""))
	if pid != "" and not pid.begins_with("pathway_"):
		var amap := {"fool": "pathway_fool", "spectator": "pathway_spectator", "darkness": "pathway_darkness",
			"error": "pathway_error", "hunter": "pathway_priest", "sailor": "pathway_tyrant", "sun": "pathway_sun"}
		pid = str(amap.get(pid, "pathway_" + pid))
	var seq := int(d.get("seq", 9))
	if pid != "" and GameData.pathways.has(pid):
		for a in GameData.unlocked_active_skills(pid, seq).slice(0, 3):
			if str(a.get("type", "active")) == "active":
				abs_list.append(a)
	if abs_list.is_empty():
		abs_list.append({"id": cid + "_strike", "name": "熟练一击", "kind": "damage",
			"type": "active", "cooldown": 3.0, "cost": 0.0, "params": {"power": 1.2, "range": 2}})
	set_abilities(abs_list)
	add_to_group("companions")
	set_meta("companion", true)


func ai_update(delta: float, player) -> void:
	if is_dead:
		if downed_timer > 0.0:
			downed_timer -= delta
			if downed_timer <= 0.0:
				revive_after_downed()
		return
	owner_player = player
	if player == null or player.is_dead:
		return
	attack_cd = maxf(0.0, attack_cd - delta)
	var order := CompanionSystem.order
	if order != "hold":
		hold_pos = Vector2.ZERO
	var nearest = null
	var best := 99999.0
	var reach := aggro_range
	if order == "focus":
		reach = 520.0
	elif order == "hold":
		reach = 220.0
	elif order == "retreat":
		reach = 0.0
	if order == "focus" and player.locked_target != null and is_instance_valid(player.locked_target) and not player.locked_target.is_dead:
		nearest = player.locked_target
		best = position.distance_to(nearest.position)
	elif world:
		for e in world.enemies:
			if e.is_dead:
				continue
			var d: float = position.distance_to(e.position)
			if d < best:
				best = d
				nearest = e
	if nearest != null and best < reach:
		if best > attack_range:
			move_by((nearest.position - position).normalized() * get_effective_stat("speed") * delta)
		else:
			_try_skill(nearest)
			if attack_cd <= 0.0:
				attack_cd = 1.1
				var res := Combat.calc_damage(self, nearest, 1.0, "physical")
				nearest.take_damage(res["amount"], "physical", self)
	elif order == "hold":
		if hold_pos == Vector2.ZERO:
			hold_pos = position
		var hd := position.distance_to(hold_pos)
		if hd > 26.0:
			move_by((hold_pos - position).normalized() * get_effective_stat("speed") * delta)
	else:
		var gap := 56.0 if order == "retreat" else 80.0
		var target: Vector2 = player.position + Vector2(-48.0 if companion_id.hash() % 2 == 0 else 48.0, 36.0)
		var dist := position.distance_to(target)
		if dist > gap:
			move_by((target - position).normalized() * get_effective_stat("speed") * delta)


func _try_skill(target) -> void:
	for i in range(abilities.size()):
		var a: Dictionary = abilities[i]
		if str(a.get("type", "active")) == "passive":
			continue
		if not ability_ready(a):
			continue
		if randf() < 0.35:
			cast_slot(i, target.position)
			return


func take_damage(amount: float, kind: String = "physical", source = null) -> float:
	var got: float = super.take_damage(amount, kind, source)
	if is_dead:
		hp = 0.0
		downed_timer = 25.0
		visible = false
		if world:
			world.notify("%s 倒下了，稍后会自行归队。" % display_name, "warn")
	return got


func revive_after_downed() -> void:
	is_dead = false
	hp = hp_max * 0.35
	visible = true
	if owner_player != null:
		position = owner_player.position + Vector2(randf_range(-30, 30), randf_range(-30, 30))
	if world:
		world.notify("%s 重新站了起来。" % display_name, "good")
