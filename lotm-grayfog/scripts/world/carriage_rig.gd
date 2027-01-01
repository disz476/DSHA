extends Node2D
## 玩家私人载具的车驾视觉体：双轮私人马车（两匹马+车厢+旋转辐条车轮+铜灯）、
## 自行车、蒸汽汽车（蒸汽锅炉烟囱白烟与铜管）。随玩家朝向平滑转向并朝移动方向牵引。

var ride_kind: String = "car_hansom"
var heading: float = 0.0
var wheel_phase: float = 0.0
var moving: bool = false
var _steam_puffs: Array = []
var _dust: Array = []
var _anim_t: float = 0.0


func _ready() -> void:
	z_index = 4


func tick_at(pos: Vector2, face: Vector2, is_moving: bool, delta: float) -> void:
	position = pos
	moving = is_moving
	_anim_t += delta
	if face.length() > 0.05:
		heading = lerp_angle(heading, face.angle(), minf(1.0, delta * 7.5))
	if moving:
		wheel_phase += delta * 9.0
		if randf() < delta * 9.0:
			var back := Vector2.from_angle(heading + PI)
			var side := Vector2.from_angle(heading + PI * 0.5)
			_dust.append({"p": back.rotated(heading) * 0.0 + back * 30.0 + side * randf_range(-14, 14), "r": randf_range(3.0, 6.0), "life": 0.8})
	if ride_kind == "car_steam" and randf() < delta * 12.0:
		_steam_puffs.append({"p": Vector2(-12, 0).rotated(heading), "r": 4.0, "life": 1.0})
	rotation = heading
	for i in range(_dust.size() - 1, -1, -1):
		_dust[i]["life"] = float(_dust[i]["life"]) - delta * 1.4
		_dust[i]["r"] = float(_dust[i]["r"]) + delta * 8.0
		if float(_dust[i]["life"]) <= 0.0:
			_dust.remove_at(i)
	for i in range(_steam_puffs.size() - 1, -1, -1):
		_steam_puffs[i]["life"] = float(_steam_puffs[i]["life"]) - delta * 1.6
		_steam_puffs[i]["r"] = float(_steam_puffs[i]["r"]) + delta * 16.0
		_steam_puffs[i]["p"] = (_steam_puffs[i]["p"] as Vector2) + Vector2(-12, -18) * delta
		if float(_steam_puffs[i]["life"]) <= 0.0:
			_steam_puffs.remove_at(i)
	queue_redraw()


func _draw_wheel(center: Vector2, rad: float) -> void:
	draw_circle(center, rad + 1.5, Color(0.12, 0.09, 0.07, 0.9))
	draw_arc(center, rad, 0, TAU, 24, Color(0.42, 0.32, 0.2, 1), 2.4)
	for k in range(6):
		var a := wheel_phase + TAU * float(k) / 6.0
		draw_line(center, center + Vector2.from_angle(a) * (rad - 1.0), Color(0.56, 0.44, 0.28, 1), 1.2)
	draw_circle(center, 2.4, Color(0.78, 0.62, 0.3, 1))


func _draw_horse(cx: float, cy: float, col: Color) -> void:
	# 3/4 俯视马：躯干 + 修长脖颈 + 马头双耳 + 鬃毛 + 四肢迈步 + 马尾 + 鞍具
	var stride := sin(wheel_phase * 1.6 + (0.0 if cy < 0.0 else PI)) * (5.0 if moving else 0.6)
	var hoof := Color(0.12, 0.08, 0.06, 1)
	var dark_h := col.darkened(0.48)
	# 四条腿（外张迈步，马蹄深黑）
	var legs := [Vector2(-9, -3), Vector2(-7, 4), Vector2(9, -3), Vector2(7, 4)]
	for i in range(4):
		var lp: Vector2 = legs[i]
		var s: float = stride if i % 2 == 0 else -stride
		var hip := Vector2(cx + lp.x, cy + lp.y * 0.5)
		var foot := Vector2(cx + lp.x + s + (3.0 if i < 2 else -2.0), cy + lp.y + 8.5)
		draw_line(hip, foot, dark_h, 2.8)
		draw_circle(foot, 1.7, hoof)
	# 尾巴
	draw_line(Vector2(cx - 14, cy - 1), Vector2(cx - 22 - stride * 0.4, cy + 4), dark_h, 3.0)
	# 躯干与高光脊背
	_oval(Rect2(Vector2(cx - 15, cy - 6.5), Vector2(30, 13)), col)
	_oval(Rect2(Vector2(cx - 11, cy - 5.2), Vector2(20, 4.5)), col.lightened(0.14))
	# 鞍座皮革带
	draw_line(Vector2(cx - 4, cy - 6), Vector2(cx - 4, cy + 6), Color(0.24, 0.13, 0.08, 1), 3.0)
	# 前倾脖颈
	_poly_local([Vector2(cx + 7, cy - 5), Vector2(cx + 21, cy - 13), Vector2(cx + 26, cy - 8), Vector2(cx + 14, cy + 3)], col)
	# 鬃毛沿颈背
	draw_line(Vector2(cx + 7, cy - 5), Vector2(cx + 21, cy - 13), dark_h, 3.5)
	# 长椭圆形马头与双耳
	_oval(Rect2(Vector2(cx + 20, cy - 17), Vector2(11, 10)), col.lightened(0.06))
	_poly_local([Vector2(cx + 21, cy - 16), Vector2(cx + 19, cy - 21), Vector2(cx + 25, cy - 17)], dark_h)
	_poly_local([Vector2(cx + 26, cy - 16), Vector2(cx + 27, cy - 21), Vector2(cx + 30, cy - 16)], dark_h)
	draw_circle(Vector2(cx + 27, cy - 12), 1.1, Color(0.05, 0.04, 0.04, 1))
	# 缰绳连回车夫手的位置
	draw_line(Vector2(cx + 22, cy - 10), Vector2(14, -4 if cy < 0 else 4), Color(0.3, 0.18, 0.1, 0.85), 1.0)


func _oval(r: Rect2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(24):
		var a := TAU * float(i) / 24.0
		pts.append(r.get_center() + Vector2(cos(a) * r.size.x * 0.5, sin(a) * r.size.y * 0.5))
	draw_colored_polygon(pts, col)


func _poly_local(pts: Array, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array(pts), col)


func _draw() -> void:
	# 地面阴影
	_oval(Rect2(Vector2(-42, -26), Vector2(104, 54)), Color(0, 0, 0, 0.22))
	if ride_kind == "car_private_hansom":
		# 牵引杆
		draw_line(Vector2(6, -8), Vector2(32, -8), Color(0.3, 0.2, 0.12, 1), 2.5)
		draw_line(Vector2(6, 8), Vector2(32, 8), Color(0.3, 0.2, 0.12, 1), 2.5)
		# 两匹马并排在前方
		_draw_horse(34.0, -11.0, Color(0.48, 0.31, 0.18, 1))
		_draw_horse(34.0, 11.0, Color(0.42, 0.27, 0.15, 1))
		# 四个车轮（双轮双轴马车）
		for wpos in [Vector2(-26, -18), Vector2(10, -18), Vector2(-26, 18), Vector2(10, 18)]:
			_draw_wheel(wpos, 9.5)
		# 车厢（深红木漆 + 黄铜包边）
		draw_rect(Rect2(Vector2(-34, -16), Vector2(48, 32)), Color(0.22, 0.09, 0.09, 1))
		draw_rect(Rect2(Vector2(-32, -14), Vector2(44, 28)), Color(0.36, 0.13, 0.12, 1))
		draw_rect(Rect2(Vector2(-34, -16), Vector2(48, 32)), Color(0.72, 0.56, 0.28, 1), false, 1.6)
		# 顶窗
		draw_rect(Rect2(Vector2(-22, -9), Vector2(18, 18)), Color(0.16, 0.13, 0.12, 1))
		draw_rect(Rect2(Vector2(-20, -7), Vector2(14, 14)), Color(0.52, 0.58, 0.66, 0.55))
		# 车夫座与车夫（外套肩膀、礼帽）
		draw_rect(Rect2(Vector2(7, -13), Vector2(11, 26)), Color(0.16, 0.11, 0.08, 1))
		draw_rect(Rect2(Vector2(11, -8), Vector2(9, 16)), Color(0.18, 0.19, 0.23, 1))
		draw_circle(Vector2(15, 0), 4.6, Color(0.8, 0.65, 0.5, 1))
		draw_circle(Vector2(15, -1.6), 5.4, Color(0.13, 0.13, 0.15, 1))
		draw_line(Vector2(10, -4), Vector2(20, -4), Color(0.1, 0.1, 0.12, 1), 2.0)
		# 后尾灯暖光
		draw_circle(Vector2(-36, 0), 10.0, Color(1.0, 0.72, 0.3, 0.14))
		draw_circle(Vector2(-36, 0), 3.0, Color(1.0, 0.82, 0.4, 1))
	elif ride_kind == "car_bicycle":
		_draw_wheel(Vector2(-18, 0), 11.0)
		_draw_wheel(Vector2(18, 0), 11.0)
		draw_line(Vector2(-18, 0), Vector2(-2, -10), Color(0.6, 0.62, 0.65, 1), 2.4)
		draw_line(Vector2(-2, -10), Vector2(12, 0), Color(0.6, 0.62, 0.65, 1), 2.4)
		draw_line(Vector2(-18, 0), Vector2(12, 0), Color(0.6, 0.62, 0.65, 1), 2.4)
		draw_line(Vector2(12, 0), Vector2(18, 0), Color(0.6, 0.62, 0.65, 1), 2.4)
		draw_rect(Rect2(Vector2(-6, -13), Vector2(10, 6)), Color(0.24, 0.14, 0.08, 1))
	elif ride_kind == "car_steam":
		# 蒸汽汽车（罗塞尔时代的烧煤蒸汽车，铜管与烟囱）
		for wpos in [Vector2(-22, -18), Vector2(20, -18), Vector2(-22, 18), Vector2(20, 18)]:
			_draw_wheel(wpos, 10.5)
		draw_rect(Rect2(Vector2(-34, -15), Vector2(66, 30)), Color(0.32, 0.2, 0.12, 1))
		draw_rect(Rect2(Vector2(-32, -13), Vector2(62, 26)), Color(0.5, 0.32, 0.16, 1))
		draw_rect(Rect2(Vector2(-32, -13), Vector2(62, 26)), Color(0.8, 0.62, 0.3, 1), false, 2.0)
		# 前部铜锅炉
		draw_rect(Rect2(Vector2(16, -11), Vector2(14, 22)), Color(0.72, 0.48, 0.2, 1))
		draw_circle(Vector2(30, 0), 5.0, Color(0.95, 0.75, 0.4, 1))
		# 烟囱
		draw_line(Vector2(8, -4), Vector2(-8, -4), Color(0.18, 0.16, 0.16, 1), 5.0)
		# 车夫软帽
		draw_circle(Vector2(-14, 0), 4.6, Color(0.8, 0.64, 0.5, 1))
		draw_circle(Vector2(-14, -1.4), 5.0, Color(0.2, 0.18, 0.16, 1))
	for p in _dust:
		var c := Color(0.58, 0.52, 0.44, 0.28 * float(p["life"]))
		draw_circle((p["p"] as Vector2).rotated(-heading), float(p["r"]), c)
	for s in _steam_puffs:
		var c2 := Color(0.92, 0.92, 0.94, 0.42 * float(s["life"]))
		draw_circle((s["p"] as Vector2).rotated(-heading), float(s["r"]), c2)
