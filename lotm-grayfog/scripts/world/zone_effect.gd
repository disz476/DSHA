class_name ZoneEffect
extends Node2D
## 领域/地形/光环：一段时间内持续影响范围内的单位。由「地形类」「光环类」技能生成。

var caster = null
var ability: Dictionary = {}
var radius_px: float = 96.0
var duration: float = 10.0
var life: float = 10.0
var zone_type: String = "corruption"
var color: Color = Color(0.4, 0.7, 0.5)
var tick_timer: float = 0.0
var triggered: bool = false
var world = null
var follow_caster: bool = false

const TYPE_COLORS := {
	"corruption": Color(0.35, 0.6, 0.3),
	"calamity": Color(0.7, 0.3, 0.25),
	"chaos": Color(0.6, 0.4, 0.8),
	"profane": Color(0.55, 0.2, 0.35),
	"eternal_prison": Color(0.35, 0.35, 0.45),
	"hidden_realm": Color(0.3, 0.35, 0.5),
	"wisdom": Color(0.4, 0.6, 0.9),
	"lecture_hall": Color(0.5, 0.65, 0.9),
	"truth_realm": Color(0.9, 0.9, 0.75),
	"perfect_realm": Color(0.85, 0.8, 0.6),
	"mechanical_trap": Color(0.7, 0.6, 0.4),
	"seal": Color(0.6, 0.55, 0.85),
}


func setup(p_caster, p_ability: Dictionary, p_pos: Vector2, p_radius: float, p_duration: float, p_world) -> void:
	caster = p_caster
	ability = p_ability
	position = p_pos
	radius_px = p_radius
	duration = p_duration
	life = p_duration
	world = p_world
	zone_type = str(p_ability.get("type", "corruption"))
	color = TYPE_COLORS.get(zone_type, Color(0.5, 0.6, 0.5))
	z_index = -5
	follow_caster = bool(p_ability.get("follow", false))


func _process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	if follow_caster and is_instance_valid(caster):
		position = caster.position
	tick_timer -= delta
	if tick_timer <= 0.0:
		tick_timer = 0.7
		_tick()
	queue_redraw()


func _tick() -> void:
	if world == null:
		return
	for a in world.actors:
		if a.is_dead or a == caster:
			continue
		if a.position.distance_to(position) > radius_px:
			continue
		var hostile: bool = a.team != caster.team
		match zone_type:
			"corruption", "calamity", "profane", "chaos":
				if hostile:
					a.take_damage(a.hp_max * 0.02 + caster.get_effective_stat("atk") * 0.15, "shadow", caster)
			"eternal_prison":
				if hostile and not a.has_status("prisoned"):
					a.add_status({"id": "prisoned", "name": "囚禁", "kind": "control",
						"effect": "root", "duration": 1.2})
			"hidden_realm":
				if a == caster:
					a.modulate = Color(1, 1, 1, 0.35)
			"wisdom", "lecture_hall", "truth_realm", "perfect_realm":
				if not hostile:
					a.heal(a.hp_max * 0.012)
					a.spirit = minf(a.spirit_max, a.spirit + a.spirit_max * 0.03)
			"mechanical_trap":
				if hostile and not triggered:
					triggered = true
					a.take_damage(caster.get_effective_stat("atk") * 2.2, "physical", caster)
					if world:
						world.spawn_effect("damage", position, radius_px, Color(1, 0.6, 0.3), 0.5)
					life = 0.0


func _draw() -> void:
	var a: float = clampf(life / maxf(duration, 0.01), 0.0, 1.0)
	draw_circle(Vector2.ZERO, radius_px, Color(color.r, color.g, color.b, 0.1 * a + 0.03))
	draw_arc(Vector2.ZERO, radius_px, 0.0, TAU, 40, Color(color.r, color.g, color.b, 0.55 * a), 1.5)
	for i in range(6):
		var ang := TAU * float(i) / 6.0 + life * 0.3
		draw_circle(Vector2(cos(ang), sin(ang)) * radius_px, 2.0, Color(color.r, color.g, color.b, 0.5 * a))
