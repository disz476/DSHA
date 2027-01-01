extends Node2D
## 餐桌上的一盘热菜（真实世界内节点）：随吃的口数逐渐减少，持续冒热气，吃一口有碎屑跳动。

var item_id: String = ""
var bites_left: int = 5
var steam_t: float = 0.0
var pulse: float = 0.0


func _ready() -> void:
	z_index = 6


func _process(delta: float) -> void:
	steam_t += delta
	pulse = maxf(0.0, pulse - delta * 3.2)
	queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(0.62, 0.62))
	# 桌面小暖光
	draw_circle(Vector2.ZERO, 48.0, Color(1.0, 0.72, 0.34, 0.08))
	# 瓷盘与外圈
	_ellipse(Vector2.ZERO, Vector2(36, 22), Color(0.2, 0.14, 0.1, 0.45))
	_ellipse(Vector2(0, -2), Vector2(33, 20), Color(0.9, 0.89, 0.84, 1))
	_ellipse(Vector2(0, -2), Vector2(27, 15.5), Color(0.82, 0.82, 0.78, 1))
	var frac := clampf(float(bites_left) / 5.0, 0.0, 1.0)
	var nm := str(GameData.item(item_id).get("name", item_id))
	if "茶" in nm:
		# 茶杯 + 液面下降
		_ellipse(Vector2(0, -1), Vector2(15, 11), Color(0.95, 0.95, 0.92, 1))
		var col := Color(0.62, 0.28, 0.12, 1).lerp(Color(0.9, 0.9, 0.88, 0.2), 1.0 - frac)
		_ellipse(Vector2(0, -2), Vector2(12 * maxf(0.35, frac), 8.5 * maxf(0.35, frac)), col)
	else:
		if "汤" in nm:
			_ellipse(Vector2(0, -1), Vector2(23 * frac + 3, 14 * frac + 2), Color(0.92, 0.86, 0.68, 1))
			for i in range(5):
				if float(i) / 5.0 <= frac:
					var a := float(i) * 1.3
					_ellipse(Vector2(cos(a) * 9, -2 + sin(a) * 5), Vector2(2.5, 1.8), Color(0.5, 0.72, 0.3, 1))
		elif "蛋糕" in nm or "吐司" in nm:
			var pieces := int(ceil(frac * 4.0))
			for i in range(pieces):
				var ox := -12.0 + float(i) * 8.0
				var col := Color(0.97, 0.78, 0.32, 1) if "蛋糕" in nm else Color(0.76, 0.48, 0.2, 1)
				draw_rect(Rect2(Vector2(ox, -9 + (i % 2) * 4), Vector2(7, 12)), col)
				draw_rect(Rect2(Vector2(ox, -9 + (i % 2) * 4), Vector2(7, 3)), Color(1, 0.94, 0.72, 1))
		else:
			# 肉块/鱼柳 + 薯条/配菜随口数减少
			var chunks := int(ceil(frac * 6.0))
			for i in range(chunks):
				var row := i % 3
				var col_i := i / 3
				var base := Vector2(-13 + col_i * 13, -8 + row * 7)
				draw_circle(base, 4.6, Color(0.72, 0.42, 0.2, 1))
				draw_circle(base + Vector2(-1, -1.5), 2.4, Color(0.86, 0.6, 0.32, 1))
			for f in range(int(ceil(frac * 5.0))):
				draw_rect(Rect2(Vector2(8 + (f % 3) * 4, -10 + int(f / 3) * 8), Vector2(3, 11)), Color(0.96, 0.8, 0.34, 1))
	# 刀叉在盘子两侧
	draw_line(Vector2(-40, -14), Vector2(-40, 14), Color(0.84, 0.86, 0.9, 1), 2.0)
	draw_line(Vector2(40, -14), Vector2(40, 14), Color(0.84, 0.86, 0.9, 1), 3.0)
	# 吃一口的碎屑飞溅
	if pulse > 0.01:
		for i in range(8):
			var ang := TAU * float(i) / 8.0 + pulse * 2.0
			var dist := (1.0 - pulse) * 26.0 + 6.0
			draw_circle(Vector2.from_angle(ang) * dist, 2.2 * pulse + 0.6, Color(0.96, 0.78, 0.38, pulse))
	# 持续上升的热气（3 缕）
	for i in range(3):
		var ph := fmod(steam_t * 0.75 + float(i) * 0.33, 1.0)
		var bx := -8.0 + float(i) * 8.0 + sin(steam_t * 3.0 + float(i)) * 3.0
		var by := -10.0 - ph * 34.0
		draw_circle(Vector2(bx, by), 4.0 + ph * 4.0, Color(1.0, 0.97, 0.92, (1.0 - ph) * 0.32))


func _ellipse(c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(28):
		var a := TAU * float(i) / 28.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, col)
