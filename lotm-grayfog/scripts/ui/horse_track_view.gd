class_name HorseTrackView
extends Control
## 赛马实时赛道动画：四条跑道、终点黑白格、奔马摆腿与骑师彩衣、实时冲线结算。

signal race_completed(r: Dictionary)

const FONT: Font = preload("res://assets/fonts/NotoSansCJKsc-Regular.otf")

var race: Dictionary = {}
var _t: float = 0.0
var _notified: bool = false


func _process(delta: float) -> void:
	if race.is_empty() or not bool(race.get("ok", false)):
		return
	_t += delta
	if not bool(race.get("finished", false)):
		EconomicLife.step_race(race, delta)
		if bool(race.get("finished", false)) and not _notified:
			_notified = true
			race_completed.emit(race)
	queue_redraw()


func start_data(r: Dictionary) -> void:
	race = r
	_notified = false
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := maxf(size.y, 196.0)
	# 外木框与草坪底色
	draw_rect(Rect2(0, 0, w, h), Color(0.22, 0.15, 0.09))
	draw_rect(Rect2(4, 4, w - 8, h - 8), Color(0.18, 0.34, 0.2))
	var lane_h := (h - 12.0) / 4.0
	var start_x := 28.0
	var finish_x := w - 38.0
	var span := finish_x - start_x
	# 跑道带与分道线
	for i in range(4):
		var ly := 6.0 + float(i) * lane_h
		var col := Color(0.25, 0.43, 0.24) if i % 2 == 0 else Color(0.21, 0.38, 0.21)
		draw_rect(Rect2(5, ly, w - 10, lane_h - 1.5), col)
		draw_line(Vector2(5, ly), Vector2(w - 5, ly), Color(0.9, 0.88, 0.78, 0.55), 1.5)
		# 左侧马匹编号签
		draw_rect(Rect2(6, ly + 3, 24, 16), Color(0.1, 0.14, 0.1, 0.75))
		draw_string(FONT, Vector2(12, ly + 15), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.95, 0.88, 0.6))
	# 终点黑白格线
	for gy in range(0, int(h - 12), 8):
		for gx in range(3):
			var c := Color(0.95, 0.95, 0.92) if (gx + gy / 8) % 2 == 0 else Color(0.12, 0.12, 0.12)
			draw_rect(Rect2(finish_x + float(gx) * 5.0, 6.0 + float(gy), 5, minf(8, h - 6 - float(gy))), c)
	# 起跑线
	draw_line(Vector2(start_x, 6), Vector2(start_x, h - 6), Color(0.95, 0.9, 0.7, 0.8), 2.0)

	var pos: Array = race.get("positions", [0.0, 0.0, 0.0, 0.0])
	for i in range(4):
		var p: float = float(pos[i]) if i < pos.size() else 0.0
		var x := start_x + span * clampf(p / 100.0, 0.0, 1.0)
		var y := 6.0 + float(i) * lane_h + lane_h * 0.56
		_draw_horse(Vector2(x, y), i, not bool(race.get("finished", false)) and p < 100.0)


func _draw_horse(c: Vector2, idx: int, moving: bool) -> void:
	var coat: Color = EconomicLife.HORSES[idx]["coat"]
	var leg_swing := sin(_t * 26.0 + float(idx) * 1.7) * 6.0 if moving else 2.0
	# 椭圆马身（用多边形近似，避免依赖自定义椭圆命名）
	var body_pts := PackedVector2Array()
	for k in range(18):
		var a := TAU * float(k) / 18.0
		body_pts.append(c + Vector2(cos(a) * 14.0, sin(a) * 6.0 - 4.0))
	draw_colored_polygon(body_pts, coat)
	# 四条腿摆动
	draw_line(c + Vector2(-8, 0), c + Vector2(-10 + leg_swing, 11), coat.darkened(0.35), 3.0)
	draw_line(c + Vector2(-4, 0), c + Vector2(-3 - leg_swing, 11), coat.darkened(0.2), 3.0)
	draw_line(c + Vector2(7, 0), c + Vector2(9 - leg_swing, 11), coat.darkened(0.35), 3.0)
	draw_line(c + Vector2(10, 0), c + Vector2(11 + leg_swing, 11), coat.darkened(0.15), 3.0)
	# 脖子与头
	draw_colored_polygon(PackedVector2Array([c + Vector2(8, -6), c + Vector2(13, -18), c + Vector2(18, -16), c + Vector2(14, -2)]), coat.lightened(0.08))
	draw_colored_polygon(PackedVector2Array([c + Vector2(12, -19), c + Vector2(24, -16), c + Vector2(22, -11), c + Vector2(13, -14)]), coat)
	# 马尾
	draw_line(c + Vector2(-13, -5), c + Vector2(-21, 2 + sin(_t * 18) * 3), coat.darkened(0.4), 3.0)
	# 骑师（彩衣与圆帽）
	var silks: Color = [Color(0.85, 0.25, 0.25), Color(0.25, 0.45, 0.88), Color(0.95, 0.78, 0.2), Color(0.6, 0.28, 0.8)][idx]
	draw_rect(Rect2(c.x - 4, c.y - 17, 8, 9), silks)
	draw_circle(Vector2(c.x, c.y - 21), 3.5, Color(0.92, 0.78, 0.62))
	draw_circle(Vector2(c.x, c.y - 22.5), 3.2, silks)
