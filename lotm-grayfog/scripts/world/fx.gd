class_name FX
extends Node2D
## 技能特效：每种 kind 有独立的可辨识演出（弹道、符阵、锁链、雾、羽毛……），
## 不依赖外部贴图，全部程序化绘制。origin 给定时会画一条从施法者飞向目标的弹道。

var color: Color = Color(0.9, 0.5, 0.4)
var radius: float = 32.0
var life: float = 0.5
var max_life: float = 0.5
var kind: String = "damage"
var origin: Vector2 = Vector2.INF
var particles: Array = []
var seed_rot: float = 0.0


func setup(p_kind: String, p_pos: Vector2, p_radius: float, p_color: Color, p_life: float,
		p_origin: Vector2 = Vector2.INF) -> void:
	kind = p_kind
	position = p_pos
	radius = p_radius
	color = p_color
	life = p_life
	max_life = maxf(0.05, p_life)
	origin = p_origin
	seed_rot = randf() * TAU
	particles.clear()
	var n := int(clampf(p_radius / (8.0 if bool(GameState.flags.get("fx_low", false)) else 5.0), 4.0, 16.0 if bool(GameState.flags.get("fx_low", false)) else 26.0))
	for i in range(n):
		var ang := TAU * float(i) / float(n) + randf() * 0.5
		particles.append({
			"dir": Vector2(cos(ang), sin(ang)),
			"speed": randf_range(30.0, 110.0),
			"size": randf_range(1.2, 3.2),
		})
	z_index = 60


func _process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	queue_redraw()


func _c(a: float, tint: float = 0.0) -> Color:
	var c := color.lerp(Color(1, 1, 1), tint)
	return Color(c.r, c.g, c.b, clampf(a, 0.0, 1.0))


func _poly(points: PackedVector2Array, col: Color, width: float = 1.6) -> void:
	if points.size() >= 2:
		draw_polyline(points, col, width, true)


func _ring(r: float, col: Color, width: float = 2.0, a0: float = 0.0, a1: float = TAU, seg: int = 40) -> void:
	draw_arc(Vector2.ZERO, maxf(0.5, r), a0, a1, seg, col, width, true)


func _star(r: float, points_n: int, skip: int, rot: float, col: Color, width: float = 1.6) -> void:
	var pts := PackedVector2Array()
	for i in range(points_n + 1):
		var ang := rot + TAU * float(i * skip % points_n) / float(points_n)
		pts.append(Vector2(cos(ang), sin(ang)) * r)
	_poly(pts, col, width)


func _draw() -> void:
	if kind.begins_with("projectile_"):
		element_hint = kind.substr(11)
		_draw_projectile(clampf(1.0 - life / max_life, 0.0, 1.0))
		return
	var t: float = clampf(1.0 - life / max_life, 0.0, 1.0)
	var fade: float = 1.0 - t
	if kind == "telegraph":
		_draw_telegraph(t)
		return
	if kind == "domain":
		_draw_domain(t)
		return
	if kind == "dodge":
		_ring(radius * (0.5 + t * 0.8), _c(fade * 0.55), 1.5, 0, TAU, 24)
		draw_circle(Vector2.ZERO, radius * 0.35 * fade, _c(fade * 0.12))
		return
	# 弹道：从施法者飞向目标的一束光，头部到达后爆开
	if origin != Vector2.INF and kind in ["damage", "dot", "curse", "drain", "steal", "mark", "mind", "dream", "control", "dispel"]:
		_draw_projectile(t)
	match kind:
		"damage", "crit":
			_draw_impact(t, fade)
		"dot", "poison":
			_draw_pool(t, fade)
		"heal":
			_draw_heal(t, fade)
		"buff":
			_draw_buff(t, fade)
		"debuff":
			_draw_debuff(t, fade)
		"shield":
			_draw_shield(t, fade)
		"summon", "summon_minion":
			_draw_summon(t, fade)
		"teleport":
			_draw_teleport(t, fade)
		"stealth":
			_draw_smoke(t, fade)
		"transform":
			_draw_transform(t, fade)
		"mind", "dream":
			_draw_mind(t, fade)
		"curse":
			_draw_curse(t, fade)
		"aura":
			_draw_aura(t, fade)
		"control":
			_draw_control(t, fade)
		"steal":
			_draw_steal(t, fade)
		"ritual":
			_draw_ritual(t, fade)
		"terrain":
			_draw_terrain(t, fade)
		"movement":
			_draw_dash(t, fade)
		"luck":
			_draw_luck(t, fade)
		"revive":
			_draw_revive(t, fade)
		"clone":
			_draw_clone(t, fade)
		"mark":
			_draw_mark(t, fade)
		"drain":
			_draw_drain(t, fade)
		"dispel":
			_draw_dispel(t, fade)
		"puppeteer":
			_draw_puppeteer(t, fade)
		"divination":
			_draw_divination(t, fade)
		"intuition":
			_draw_intuition(t, fade)
		"echo_pulse":
			_draw_echo_pulse(t, fade)
		"anchor":
			_draw_anchor(t, fade)
		"resource", "craft", "utility", "passive", "ability":
			_draw_sparkle(t, fade)
		"cast":
			_draw_cast(t, fade)
		"holy":
			_draw_holy(t, fade)
		"storm":
			_draw_storm(t, fade)
		"quake":
			_draw_quake(t, fade)
		"portal":
			_draw_portal(t, fade)
		"range":
			_draw_range(t, fade)
		"reach":
			_draw_reach(t, fade)
		_:
			_ring(radius * (0.35 + t * 0.85), _c(fade * 0.9), 2.0 * fade + 0.6)
			for p in particles:
				draw_circle(p["dir"] * (float(p["speed"]) * t), float(p["size"]) * (1.0 - t * 0.6), _c(fade * 0.9))


var element_hint: String = ""


func _draw_projectile(t: float) -> void:
	var rel := origin - position
	var head_t := clampf(t * 3.2, 0.0, 1.0)
	var head := rel * (1.0 - head_t)
	var tail := rel * (1.0 - clampf(head_t - 0.28, 0.0, 1.0))
	var col := color.lerp(Color(1, 1, 1), 0.25)
	if element_hint == "lightning" or element_hint == "electric":
		# 折线电弧：多段分叉闪击
		var pts := PackedVector2Array()
		var steps := 8
		for i in range(steps + 1):
			var u := float(i) / float(steps)
			var base_p := rel * u
			var jitter := Vector2(-rel.y, rel.x).normalized() * (12.0 if i % 2 == 0 else -14.0) * (1.0 - t * 0.5)
			if i == 0 or i == steps:
				jitter = Vector2.ZERO
			pts.append(base_p + jitter)
		draw_polyline(pts, Color(col.r, col.g, col.b, 0.85 * (1.0 - t)), 2.6, true)
		return
	if element_hint in ["fire", "holy", "light", "lightning_fire"]:
		for i in range(7):
			var u := float(i) / 7.0
			var p := rel * lerpf(u, u * 0.85, head_t) * head_t
			var rr := (10.0 - float(i)) * (1.0 - t * 0.5)
			draw_circle(p, maxf(2.0, rr), Color(col.r, col.g, col.b, 0.45 * (1.0 - t)))
	elif element_hint in ["ice", "frost"]:
		for i in range(5):
			var u := (float(i) + head_t) / 6.0
			var p := rel * u
			draw_colored_polygon(PackedVector2Array([p + Vector2(7, 0), p + Vector2(0, 4), p - Vector2(7, 0), p - Vector2(0, 4)]), Color(col.r, col.g, col.b, 0.85 * (1.0 - t)))
	else:
		draw_line(tail, head, _c(0.55 * (1.0 - t), 0.3), 3.4)
		draw_line(tail, head, _c(0.9 * (1.0 - t), 0.8), 1.4)
	if head_t < 1.0:
		draw_circle(head, 4.5, _c(0.95, 0.7))
		draw_circle(head, 9.0, _c(0.25, 0.2))


func _draw_holy(t: float, fade: float) -> void:
	draw_circle(Vector2.ZERO, radius * (0.8 + t * 0.4), _c(fade * 0.18))
	for i in range(12):
		var a := TAU * float(i) / 12.0 + seed_rot * 0.2
		draw_line(Vector2(cos(a), sin(a)) * radius * 0.2, Vector2(cos(a), sin(a)) * radius * (0.6 + t * 0.5), _c(fade * 0.9), 2.2)
	_ring(radius * (0.3 + t * 0.7), _c(fade), 2.5)


func _draw_storm(t: float, fade: float) -> void:
	_ring(radius * (0.4 + t * 0.6), _c(fade * 0.6), 2.0)
	for i in range(9):
		var a := seed_rot + TAU * float(i) / 9.0
		var base := Vector2(cos(a), sin(a)) * radius * 0.8
		var pts := PackedVector2Array([base + Vector2(0, -30), base + Vector2(6, -12), base + Vector2(-5, 2), base + Vector2(3, 16)])
		draw_polyline(pts, Color(0.85, 0.92, 1.0, fade), 2.2, true)


func _draw_quake(t: float, fade: float) -> void:
	for i in range(6):
		var a := TAU * float(i) / 6.0 + seed_rot
		var p1 := Vector2(cos(a), sin(a)) * 8.0
		var p2 := Vector2(cos(a + 0.2), sin(a + 0.2)) * radius * 0.55
		var p3 := Vector2(cos(a - 0.1), sin(a - 0.1)) * radius * (0.7 + t * 0.4)
		draw_polyline(PackedVector2Array([p1, p2, p3]), _c(fade), 3.0, true)
	_ring(radius * (0.5 + t * 0.7), _c(fade * 0.7), 3.0)


func _draw_portal(t: float, fade: float) -> void:
	_ring(radius * (0.4 + t * 0.8), _c(fade), 3.0)
	_ring(radius * (0.65 + t * 0.4), _c(fade * 0.7), 1.6, t * 4.0, t * 4.0 + PI * 1.5, 28)
	_star(radius * (0.55 + t * 0.3), 6, 2, -t * 3.0 + seed_rot, _c(fade * 0.85), 1.5)


func _draw_impact(t: float, fade: float) -> void:
	var r := radius * (0.3 + t * 0.9)
	draw_circle(Vector2.ZERO, r * 0.55, _c(fade * 0.22))
	draw_circle(Vector2.ZERO, r * 0.22, _c(fade * 0.9, 0.6))
	_ring(r, _c(fade * 0.9), 2.6 * fade + 0.6)
	for i in range(8):
		var ang := seed_rot + TAU * float(i) / 8.0
		var d := Vector2(cos(ang), sin(ang))
		draw_line(d * r * 0.45, d * r * (0.9 + 0.35 * t), _c(fade * 0.95, 0.35), 2.0)
	for p in particles:
		var pos: Vector2 = p["dir"] * (float(p["speed"]) * t * 1.4)
		draw_rect(Rect2(pos - Vector2(1.5, 1.5), Vector2(3, 3) * (1.0 - t * 0.5)), _c(fade * 0.85))


func _draw_pool(t: float, fade: float) -> void:
	draw_circle(Vector2.ZERO, radius * 0.8, _c(fade * 0.16))
	_ring(radius * 0.8, _c(fade * 0.5), 1.4)
	for i in range(9):
		var ang := seed_rot + TAU * float(i) / 9.0
		var base := Vector2(cos(ang), sin(ang)) * radius * 0.55
		var rise := Vector2(0, -18.0 * t - float(i % 3) * 5.0)
		draw_circle(base + rise, 2.6 + 1.4 * sin(t * 9.0 + float(i)), _c(fade * 0.85))
		draw_arc(base + rise, 4.5, 0, TAU, 10, _c(fade * 0.4), 1.0)


func _draw_heal(t: float, fade: float) -> void:
	draw_circle(Vector2.ZERO, radius * 0.7, _c(fade * 0.14))
	for i in range(3):
		var rr := radius * (0.35 + 0.2 * float(i))
		_ring(rr, _c(fade * 0.7), 1.6, -PI * 0.5, PI * 0.5, 14)
		_ring(rr, _c(fade * 0.7), 1.6, PI * 0.5, PI * 1.5, 14)
	for i in range(6):
		var ang := seed_rot + TAU * float(i) / 6.0
		var base := Vector2(cos(ang), sin(ang)) * radius * 0.5
		var up := base + Vector2(0, -34.0 * t)
		draw_line(up + Vector2(-5, 0), up + Vector2(5, 0), _c(fade * 0.95, 0.5), 2.0)
		draw_line(up + Vector2(0, -5), up + Vector2(0, 5), _c(fade * 0.95, 0.5), 2.0)


func _draw_buff(t: float, fade: float) -> void:
	for i in range(3):
		var y := -radius * 0.5 + float(i) * 14.0 - 26.0 * t
		var w := radius * (0.5 - 0.08 * float(i))
		_poly(PackedVector2Array([Vector2(-w, y + 8), Vector2(0, y), Vector2(w, y + 8)]), _c(fade * (0.9 - 0.2 * float(i)), 0.3), 2.0)
	_ring(radius * 0.75, _c(fade * 0.55), 1.4, seed_rot + t * 2.0, seed_rot + t * 2.0 + PI * 1.2, 20)
	_ring(radius * 0.75, _c(fade * 0.55), 1.4, seed_rot + PI + t * 2.0, seed_rot + PI + t * 2.0 + PI * 1.2, 20)


func _draw_debuff(t: float, fade: float) -> void:
	var r := radius * (1.05 - 0.45 * t)
	_star(r, 7, 3, seed_rot - t * 1.5, _c(fade * 0.8), 1.6)
	_ring(r * 0.5, _c(fade * 0.5), 1.2)
	for i in range(5):
		var ang := seed_rot + TAU * float(i) / 5.0
		var d := Vector2(cos(ang), sin(ang))
		draw_line(d * r, d * r * 0.62 + Vector2(0, 16.0 * t), _c(fade * 0.8), 1.6)


func _draw_shield(t: float, fade: float) -> void:
	var r := radius * (0.75 + 0.12 * sin(t * 8.0))
	for i in range(6):
		var a0 := seed_rot + TAU * float(i) / 6.0
		var a1 := a0 + TAU / 6.0 - 0.16
		draw_arc(Vector2.ZERO, r, a0, a1, 8, _c(fade * 0.9, 0.25), 2.6)
		draw_arc(Vector2.ZERO, r * 0.86, a0 + 0.12, a1 - 0.12, 6, _c(fade * 0.4), 1.2)
	draw_circle(Vector2.ZERO, r * 0.8, _c(fade * 0.08))


func _draw_summon(t: float, fade: float) -> void:
	var r := radius * 0.9
	_ring(r, _c(fade * 0.9), 2.0)
	_star(r * 0.9, 5, 2, seed_rot + t * 1.4, _c(fade * 0.85), 1.5)
	var w := radius * 0.34 * (1.0 - t * 0.6)
	draw_rect(Rect2(-w, -radius * 2.4, w * 2.0, radius * 2.6), _c(fade * 0.2, 0.4))
	draw_rect(Rect2(-w * 0.4, -radius * 2.6, w * 0.8, radius * 2.8), _c(fade * 0.35, 0.7))
	for i in range(8):
		var ang := seed_rot + TAU * float(i) / 8.0
		var base := Vector2(cos(ang), sin(ang)) * r
		draw_circle(base + Vector2(0, -40.0 * t), 2.4, _c(fade, 0.5))


func _draw_teleport(t: float, fade: float) -> void:
	var r := radius * (1.2 - 0.8 * t)
	_ring(r, _c(fade * 0.95, 0.4), 2.4)
	_ring(r * 0.6, _c(fade * 0.7, 0.6), 1.4, seed_rot, seed_rot + TAU * t, 24)
	for i in range(10):
		var ang := seed_rot + TAU * float(i) / 10.0
		var d := Vector2(cos(ang), sin(ang))
		draw_line(d * r, d * r * 0.4, _c(fade * 0.8, 0.5), 1.4)
	draw_circle(Vector2.ZERO, 5.0 * fade, _c(fade, 0.8))


func _draw_smoke(t: float, fade: float) -> void:
	for i in range(7):
		var ang := seed_rot + TAU * float(i) / 7.0
		var off := Vector2(cos(ang), sin(ang)) * radius * (0.25 + 0.5 * t)
		draw_circle(off, 12.0 * (1.0 - t * 0.5), _c(fade * 0.3))
		draw_circle(off + Vector2(4, -3), 8.0 * (1.0 - t * 0.5), _c(fade * 0.22))


func _draw_transform(t: float, fade: float) -> void:
	for i in range(18):
		var tt := float(i) / 17.0
		var ang := seed_rot + tt * TAU * 2.0 + t * 3.0
		draw_circle(Vector2(cos(ang), sin(ang)) * (radius * (0.3 + tt * 0.7)), 2.2 + tt * 2.0, _c(fade * 0.85, tt * 0.4))
	_ring(radius * (0.4 + 0.6 * t), _c(fade * 0.7), 2.0)


func _draw_mind(t: float, fade: float) -> void:
	for i in range(4):
		var rr := radius * (0.25 + 0.22 * float(i)) * (0.6 + 0.6 * t)
		_ring(rr, _c(fade * (0.85 - 0.15 * float(i))), 1.8, seed_rot + t * (1.0 + float(i)), seed_rot + t * (1.0 + float(i)) + PI * 1.5, 26)
	var eye_w := radius * 0.42
	var eye_h := radius * 0.22 * (0.4 + 0.6 * fade)
	_poly(PackedVector2Array([Vector2(-eye_w, 0), Vector2(0, -eye_h), Vector2(eye_w, 0), Vector2(0, eye_h), Vector2(-eye_w, 0)]), _c(fade * 0.9, 0.3), 1.8)
	draw_circle(Vector2.ZERO, eye_h * 0.55, _c(fade * 0.95, 0.6))


func _draw_curse(t: float, fade: float) -> void:
	var r := radius * (0.5 + 0.5 * t)
	_star(r, 6, 2, seed_rot - t * 1.2, _c(fade * 0.9), 1.8)
	_star(r * 0.6, 3, 1, -seed_rot + t * 2.0, _c(fade * 0.7), 1.4)
	for i in range(6):
		var ang := seed_rot + TAU * float(i) / 6.0
		var base := Vector2(cos(ang), sin(ang)) * r
		draw_line(base, base + Vector2(0, 14.0 + 16.0 * t), _c(fade * 0.8), 1.6)
	draw_circle(Vector2.ZERO, r * 0.25, _c(fade * 0.35))


func _draw_aura(t: float, fade: float) -> void:
	var r := radius
	_ring(r, _c(fade * 0.85), 2.2)
	_ring(r * 0.8, _c(fade * 0.45), 1.2)
	for i in range(12):
		var ang := seed_rot + TAU * float(i) / 12.0 + t * 0.8
		var d := Vector2(cos(ang), sin(ang))
		draw_line(d * r * 0.84, d * r * 0.98, _c(fade * 0.85, 0.3), 1.8)
	draw_circle(Vector2.ZERO, r, _c(fade * 0.07))


func _draw_control(t: float, fade: float) -> void:
	var r := radius * 0.75
	for i in range(4):
		var ang := seed_rot + TAU * float(i) / 4.0 + PI * 0.25
		var outer := Vector2(cos(ang), sin(ang)) * r * (1.5 - 0.6 * t)
		var inner := Vector2(cos(ang), sin(ang)) * r * 0.25
		var pts := PackedVector2Array()
		for k in range(7):
			var tt := float(k) / 6.0
			pts.append(outer.lerp(inner, tt) + Vector2(sin(tt * 12.0 + t * 8.0) * 3.0, cos(tt * 12.0) * 3.0))
		_poly(pts, _c(fade * 0.95, 0.25), 2.2)
		draw_circle(outer, 3.5, _c(fade * 0.9, 0.4))
	_ring(r * 0.3, _c(fade * 0.9), 2.0)


func _draw_steal(t: float, fade: float) -> void:
	if origin != Vector2.INF:
		var rel := origin - position
		for i in range(3):
			var tt := clampf(t * 1.4 - 0.12 * float(i), 0.0, 1.0)
			var pos := rel * tt + Vector2(0, -sin(tt * PI) * 18.0)
			_ring(4.5, _c(fade * 0.95, 0.6), 1.6, 0, TAU, 10)
			draw_circle(pos, 2.0, _c(fade, 0.8))
		return
	for i in range(3):
		var ox := -22.0 + i * 22.0
		_poly(PackedVector2Array([Vector2(ox, -12), Vector2(ox + 8, 0), Vector2(ox, 12), Vector2(ox - 8, 0), Vector2(ox, -12)]), _c(fade * 0.9, 0.5), 1.5)


func _draw_ritual(t: float, fade: float) -> void:
	var r := radius
	_ring(r, _c(fade * 0.95), 2.6)
	_ring(r * 0.78, _c(fade * 0.6), 1.4)
	_star(r * 0.78, 6, 2, seed_rot + t * 0.9, _c(fade * 0.9), 1.6)
	_star(r * 0.5, 3, 1, -seed_rot - t * 1.3, _c(fade * 0.7), 1.3)
	for i in range(12):
		var ang := seed_rot + TAU * float(i) / 12.0 + t * 0.5
		var d := Vector2(cos(ang), sin(ang))
		draw_line(d * r * 0.8, d * r * 0.97, _c(fade * 0.9, 0.3), 1.6)
	draw_circle(Vector2.ZERO, r, _c(fade * 0.07))
	draw_circle(Vector2.ZERO, r * 0.16, _c(fade * 0.5, 0.6))


func _draw_terrain(t: float, fade: float) -> void:
	var r := radius
	draw_circle(Vector2.ZERO, r, _c(fade * 0.12))
	for i in range(20):
		var a0 := TAU * float(i) / 20.0
		draw_arc(Vector2.ZERO, r, a0, a0 + TAU / 40.0, 4, _c(fade * 0.9), 2.2)
	draw_arc(Vector2.ZERO, r * 0.6, 0, TAU, 24, _c(fade * 0.4), 1.2)


func _draw_dash(t: float, fade: float) -> void:
	for i in range(7):
		var y := -radius * 0.5 + float(i) * radius * 0.16
		var x0 := -radius * (0.3 + 0.9 * t)
		draw_line(Vector2(x0, y), Vector2(x0 - radius * 0.5, y), _c(fade * 0.85, 0.4), 1.8)


func _draw_luck(t: float, fade: float) -> void:
	for i in range(8):
		var ang := seed_rot + TAU * float(i) / 8.0 + t * 3.0
		var d := Vector2(cos(ang), sin(ang))
		var pos := d * radius * (0.5 + 0.3 * sin(t * 6.0 + float(i)))
		_poly(PackedVector2Array([pos + Vector2(0, -5), pos + Vector2(4, 0), pos + Vector2(0, 5), pos + Vector2(-4, 0), pos + Vector2(0, -5)]), _c(fade * 0.95, 0.6), 1.5)
	_ring(radius * 0.35, _c(fade * 0.7, 0.5), 1.6)


func _draw_revive(t: float, fade: float) -> void:
	for i in range(6):
		var ang := seed_rot + TAU * float(i) / 6.0
		var base := Vector2(cos(ang), sin(ang)) * radius * 0.5
		var up := base + Vector2(0, -radius * 1.4 * t)
		_poly(PackedVector2Array([up, up + Vector2(6, 10), up + Vector2(0, 22), up + Vector2(-6, 10), up]), _c(fade * 0.9, 0.6), 1.5)
	draw_circle(Vector2.ZERO, radius * 0.4, _c(fade * 0.35, 0.8))
	_ring(radius * (0.4 + 0.6 * t), _c(fade * 0.8, 0.5), 2.2)


func _draw_clone(t: float, fade: float) -> void:
	for i in range(5):
		var off := Vector2(cos(seed_rot + TAU * float(i) / 5.0), sin(seed_rot + TAU * float(i) / 5.0)) * radius * (0.2 + 0.8 * t)
		_poly(PackedVector2Array([off + Vector2(-8, -14), off + Vector2(8, -14), off + Vector2(4, 14), off + Vector2(-8, -14)]), _c(fade * 0.75, 0.5), 1.4)


func _draw_mark(t: float, fade: float) -> void:
	var r := radius * (1.1 - 0.5 * t)
	_ring(r, _c(fade * 0.95), 2.2)
	for i in range(4):
		var ang := seed_rot + TAU * float(i) / 4.0
		var d := Vector2(cos(ang), sin(ang))
		draw_line(d * r * 0.6, d * r * 1.35, _c(fade * 0.95, 0.3), 2.0)
	draw_circle(Vector2.ZERO, 3.0, _c(fade, 0.7))


func _draw_drain(t: float, fade: float) -> void:
	var dir_to_origin := Vector2.ZERO
	if origin != Vector2.INF:
		dir_to_origin = (origin - position).normalized()
	for i in range(6):
		var ang := seed_rot + TAU * float(i) / 6.0
		var from := Vector2(cos(ang), sin(ang)) * radius * 0.9
		var to := dir_to_origin * radius * 1.2 if dir_to_origin != Vector2.ZERO else Vector2.ZERO
		var pts := PackedVector2Array()
		for k in range(8):
			var tt := float(k) / 7.0
			pts.append(from.lerp(to, tt) + Vector2(sin(tt * 10.0 + t * 9.0) * 4.0, cos(tt * 10.0) * 4.0))
		_poly(pts, _c(fade * 0.9), 1.6)


func _draw_dispel(t: float, fade: float) -> void:
	var r := radius * (0.3 + 0.9 * t)
	_ring(r, _c(fade * 0.95, 0.7), 3.0 * fade + 0.6)
	_ring(r * 0.7, _c(fade * 0.6, 0.8), 1.4)
	for i in range(10):
		var ang := seed_rot + TAU * float(i) / 10.0
		var d := Vector2(cos(ang), sin(ang))
		draw_line(d * r * 0.8, d * r * 1.15, _c(fade * 0.9, 0.8), 1.6)


func _draw_puppeteer(t: float, fade: float) -> void:
	for i in range(5):
		var x := -radius * 0.5 + float(i) * radius * 0.25
		draw_line(Vector2(x, -radius * 2.2), Vector2(x * 0.4, 0), _c(fade * 0.75, 0.2), 1.2)
		draw_circle(Vector2(x * 0.4, 0), 3.0, _c(fade * 0.9, 0.4))
	_star(radius * 0.6, 5, 2, seed_rot + t, _c(fade * 0.6), 1.2)


func _draw_divination(t: float, fade: float) -> void:
	var swing := sin(t * PI * 3.0) * 0.6
	var tip := Vector2(sin(swing), cos(swing)) * radius * 0.9
	draw_line(Vector2(0, -radius * 0.9), tip, _c(fade * 0.8, 0.3), 1.4)
	draw_circle(tip, 6.0, _c(fade * 0.95, 0.6))
	_ring(radius * 0.5, _c(fade * 0.5, 0.5), 1.2, -PI * 0.5 - 0.7, -PI * 0.5 + 0.7, 12)


func _draw_sparkle(t: float, fade: float) -> void:
	for i in range(6):
		var ang := seed_rot + TAU * float(i) / 6.0 + t * 2.0
		var pos := Vector2(cos(ang), sin(ang)) * radius * (0.3 + 0.5 * t)
		draw_line(pos + Vector2(-4, 0), pos + Vector2(4, 0), _c(fade * 0.9, 0.7), 1.4)
		draw_line(pos + Vector2(0, -4), pos + Vector2(0, 4), _c(fade * 0.9, 0.7), 1.4)
	_ring(radius * 0.5, _c(fade * 0.6), 1.4)


func _draw_cast(t: float, fade: float) -> void:
	var r := radius * (1.3 - 0.9 * t)
	_ring(r, _c(fade * 0.9, 0.4), 2.0)
	_ring(r * 0.6, _c(fade * 0.5), 1.2, seed_rot, seed_rot + PI, 12)
	for i in range(4):
		var ang := seed_rot + TAU * float(i) / 4.0 + t * 3.0
		var d := Vector2(cos(ang), sin(ang))
		draw_line(d * r * 0.7, d * r * 1.15, _c(fade * 0.9, 0.5), 1.6)


func _draw_telegraph(t: float) -> void:
	var rr := radius
	draw_circle(Vector2.ZERO, rr, Color(0.75, 0.12, 0.12, 0.16 + 0.10 * (1.0 - t)))
	draw_arc(Vector2.ZERO, rr, 0, TAU, 48, Color(0.95, 0.25, 0.22, 0.85), 2.2)
	draw_arc(Vector2.ZERO, rr * (1.0 - t * 0.85), 0, TAU, 32, Color(1.0, 0.45, 0.32, 0.9), 1.6)
	draw_line(Vector2(-rr, 0), Vector2(rr, 0), Color(0.95, 0.25, 0.22, 0.18), 1.0)
	draw_line(Vector2(0, -rr), Vector2(0, rr), Color(0.95, 0.25, 0.22, 0.18), 1.0)


func _draw_domain(t: float) -> void:
	var pulse := 0.5 + 0.5 * sin(t * PI)
	draw_circle(Vector2.ZERO, radius * 0.55, Color(color.r, color.g, color.b, 0.035 * pulse))
	draw_arc(Vector2.ZERO, radius, 0, TAU, 56, Color(color.r, color.g, color.b, (1.0 - t) * 0.22), 1.0)
	draw_arc(Vector2.ZERO, radius * 0.72, 0, TAU, 40, Color(color.r, color.g, color.b, (1.0 - t) * 0.16), 1.6)
	for i in range(6):
		var ang := TAU * float(i) / 6.0 + t * 0.6
		var a0 := Vector2(cos(ang), sin(ang)) * radius * 0.82
		var a1 := Vector2(cos(ang), sin(ang)) * radius * 0.96
		draw_line(a0, a1, Color(color.r, color.g, color.b, (1.0 - t) * 0.28), 1.2)


## 作用范围圈：外环 + 内部旋转刻度，直观显示技能覆盖半径
func _draw_range(t: float, fade: float) -> void:
	var grow := 0.72 + 0.28 * minf(1.0, t * 3.2)
	var r := radius * grow
	_ring(r, _c(fade * 0.85), 2.4)
	_ring(r * 0.94, _c(fade * 0.35), 1.0)
	var segs := int(clampf(radius / 14.0, 8.0, 28.0))
	for i in range(segs):
		var a := seed_rot + TAU * float(i) / float(segs) + t * 0.8
		var d := Vector2(cos(a), sin(a))
		draw_line(d * (r * 0.86), d * r, _c(fade * 0.6), 1.4)
	draw_circle(Vector2.ZERO, radius * 0.06 * (1.0 - t), _c(fade * 0.5))


## 射程线：从施法者指向落点
func _draw_reach(t: float, fade: float) -> void:
	if origin == Vector2.INF:
		return
	var to := origin - position
	var dist := to.length()
	if dist < 4.0:
		return
	var dir := to / dist
	var head := minf(dist, radius)
	var step := 22.0
	var d := 0.0
	while d < head:
		var a := dir * d
		var b := dir * minf(d + step * 0.55, head)
		draw_line(a, b, _c(fade * 0.55), 1.6)
		d += step
	var tip := dir * head
	draw_circle(tip, 4.0 * (1.0 - t * 0.5), _c(fade * 0.9))

# ---- ATLAS 新增特效 ----
func _draw_intuition(t: float, fade: float) -> void:
	# 灵视之眼：杏仁眼框 + 瞳孔收缩 + 外圈警示环
	var w := radius * (0.7 + t * 0.5)
	var h := radius * 0.42 * (1.0 - t * 0.35)
	var pts := PackedVector2Array()
	for i in range(25):
		var a := TAU * float(i) / 24.0
		pts.append(Vector2(cos(a) * w, sin(a) * h))
	_poly(pts, _c(fade * 0.95, 0.25), 2.4)
	draw_circle(Vector2.ZERO, radius * 0.2 * (1.0 - t * 0.4), _c(fade, 0.55))
	draw_circle(Vector2.ZERO, radius * 0.08, Color(0.08, 0.04, 0.16, fade))
	_ring(radius * (0.9 + t * 0.7), _c(fade * 0.55), 1.8)
	for i in range(6):
		var a2 := seed_rot + TAU * float(i) / 6.0
		var d := Vector2(cos(a2), sin(a2))
		draw_line(d * radius * 1.05, d * radius * (1.25 + t * 0.3), _c(fade * 0.8, 0.3), 2.0)

func _draw_echo_pulse(t: float, fade: float) -> void:
	# 卜杖脉冲：三重扩散环 + 中心水晶菱形 + 上升光尘
	for i in range(3):
		var u: float = clampf(t * 1.25 - float(i) * 0.18, 0.0, 1.0)
		if u > 0.0:
			_ring(radius * (0.25 + u * 1.05), _c(fade * (0.85 - float(i) * 0.22), 0.2), 2.2 - float(i) * 0.4)
	var s := radius * 0.34 * (1.0 - t * 0.3)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -s), Vector2(s * 0.55, 0), Vector2(0, s), Vector2(-s * 0.55, 0)]), _c(fade * 0.9, 0.45))
	for p in particles:
		var pos: Vector2 = p["dir"] * radius * 0.5 + Vector2(0, -34.0 * t)
		draw_circle(pos, float(p["size"]) * 0.8, _c(fade * 0.75, 0.5))

func _draw_anchor(t: float, fade: float) -> void:
	# 扮演锚点：烛火环 + 上升金尘 + 中心锚形光纹
	_ring(radius * 0.82, _c(fade * 0.7, 0.2), 2.0)
	_ring(radius * 0.55, _c(fade * 0.45, 0.35), 1.4, t * 2.0, t * 2.0 + PI * 1.5, 30)
	for i in range(7):
		var a := TAU * float(i) / 7.0 + seed_rot * 0.15
		var base := Vector2(cos(a), sin(a)) * radius * 0.82
		var fh := 9.0 + 5.0 * sin(t * 14.0 + float(i) * 1.7)
		draw_circle(base + Vector2(0, -fh * 0.4), 3.2, _c(fade * 0.95, 0.55))
		draw_line(base, base + Vector2(0, -fh), _c(fade * 0.8, 0.3), 2.4)
	var ay := -radius * 0.1
	draw_line(Vector2(0, ay - radius * 0.34), Vector2(0, ay + radius * 0.3), _c(fade, 0.5), 3.0)
	draw_line(Vector2(-radius * 0.2, ay - radius * 0.12), Vector2(radius * 0.2, ay - radius * 0.12), _c(fade, 0.5), 2.6)
	draw_arc(Vector2(0, ay + radius * 0.08), radius * 0.3, PI * 0.08, PI * 0.92, 20, _c(fade, 0.5), 2.8)
	for p in particles:
		var pos2: Vector2 = p["dir"] * radius * 0.45 + Vector2(0, -52.0 * t)
		draw_circle(pos2, float(p["size"]) * 0.75, _c(fade * 0.8, 0.6))
