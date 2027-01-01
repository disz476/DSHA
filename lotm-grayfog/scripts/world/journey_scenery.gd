extends Node2D
## 车窗 / 船窗外的流动风景：远山、树林、电报杆、海平线、蒸汽云随车厢行驶向后移动。

var kind: String = "train"  # train / carriage / ship
var windows: Array = []     # Array of Rect2（车厢墙面上的窗口区域）
var travel_px: float = 0.0
var anim_t: float = 0.0


func _process(delta: float) -> void:
	anim_t += delta
	# 不同交通工具窗外掠过的相对速度不同
	var spd := 135.0 if kind == "train" else (75.0 if kind == "carriage" else 28.0)
	travel_px += spd * delta
	queue_redraw()


func _draw() -> void:
	for r in windows:
		var rect: Rect2 = r
		# 裁剪到窗口内
		draw_rect(rect, Color(0.02, 0.02, 0.03))
		if kind == "ship":
			_draw_ship_window(rect)
		else:
			_draw_land_window(rect)
		# 窗框：外黑内铜，分成两扇
		draw_rect(rect, Color(0.16, 0.12, 0.09), false, 4.0)
		draw_rect(rect.grow(-3.0), Color(0.55, 0.42, 0.25), false, 2.0)
		var midx := rect.position.x + rect.size.x * 0.5
		draw_line(Vector2(midx, rect.position.y + 2), Vector2(midx, rect.end.y - 2), Color(0.2, 0.15, 0.1), 3.0)


func _draw_land_window(rect: Rect2) -> void:
	var sky_top := rect.position.y
	var h := rect.size.y
	# 天空与霞光渐变条
	for i in range(6):
		var c := Color(0.46, 0.60, 0.72).lerp(Color(0.86, 0.82, 0.68), float(i) / 5.0)
		draw_rect(Rect2(rect.position.x + 2, sky_top + 2 + h * float(i) / 6.0, rect.size.x - 4, h / 6.0 + 1.0), c)
	# 远山（视差慢速）
	var m_off := fmod(travel_px * 0.22, 90.0)
	var pts := PackedVector2Array()
	pts.append(Vector2(rect.position.x + 2, rect.end.y - 2))
	for x in range(0, int(rect.size.x) + 92, 18):
		var gx := rect.position.x + float(x) - m_off
		var peak := sin((float(x) + fmod(travel_px * 0.22, 9999.0)) * 0.03) * 6.0 + sin(float(x) * 0.08) * 3.0
		pts.append(Vector2(gx, sky_top + h * 0.52 + peak))
	pts.append(Vector2(rect.end.x - 2, rect.end.y - 2))
	_draw_clipped_poly(pts, rect, Color(0.36, 0.45, 0.50))
	# 近处田野
	draw_rect(Rect2(rect.position.x + 2, sky_top + h * 0.62, rect.size.x - 4, h * 0.38 - 2), Color(0.33, 0.45, 0.26))
	draw_rect(Rect2(rect.position.x + 2, sky_top + h * 0.80, rect.size.x - 4, h * 0.20 - 2), Color(0.24, 0.33, 0.20))
	# 树木与电报杆（快速移动）
	var t_off := fmod(travel_px, 56.0)
	for i in range(-1, int(rect.size.x / 56.0) + 2):
		var tx := rect.position.x + float(i) * 56.0 - t_off + 20.0
		if tx < rect.position.x + 6 or tx > rect.end.x - 6:
			continue
		var base_y := rect.end.y - 3.0
		draw_rect(Rect2(tx - 1.5, base_y - 15, 3, 15), Color(0.18, 0.13, 0.09))
		draw_circle(Vector2(tx, base_y - 17), 9.0, Color(0.19, 0.33, 0.22))
		draw_circle(Vector2(tx - 5, base_y - 13), 6.5, Color(0.22, 0.38, 0.25))
	# 蒸汽列车的电线杆与电线
	if kind == "train":
		var p_off := fmod(travel_px * 1.15, 110.0)
		for i in range(-1, int(rect.size.x / 110.0) + 2):
			var px := rect.position.x + float(i) * 110.0 - p_off + 30.0
			if px > rect.position.x + 4 and px < rect.end.x - 4:
				draw_rect(Rect2(px, rect.position.y + 3, 2.0, rect.size.y - 5), Color(0.17, 0.12, 0.09, 0.85))
				draw_rect(Rect2(px - 7, rect.position.y + 7, 16, 2), Color(0.17, 0.12, 0.09, 0.85))


func _draw_ship_window(rect: Rect2) -> void:
	var w := rect.size.x
	var h := rect.size.y
	draw_rect(Rect2(rect.position.x + 2, rect.position.y + 2, w - 4, h * 0.48), Color(0.48, 0.56, 0.66))
	# 远处海雾与礁岛
	var m_off := fmod(travel_px * 0.4, w + 80.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(rect.end.x - m_off - 30, rect.position.y + h * 0.48),
		Vector2(rect.end.x - m_off - 10, rect.position.y + h * 0.28),
		Vector2(rect.end.x - m_off + 16, rect.position.y + h * 0.48)]), Color(0.30, 0.34, 0.40))
	# 三层涌动的海浪
	for layer in range(3):
		var ly := rect.position.y + h * (0.50 + float(layer) * 0.17)
		var col: Color = [Color(0.16, 0.32, 0.46), Color(0.13, 0.27, 0.40), Color(0.10, 0.22, 0.33)][layer]
		var pts := PackedVector2Array([Vector2(rect.position.x + 2, rect.end.y - 2)])
		for x in range(0, int(w) + 12, 8):
			var yy := ly + sin((float(x) + travel_px * (0.8 + float(layer) * 0.25) + float(layer) * 30.0) * 0.05) * 3.5
			pts.append(Vector2(rect.position.x + float(x), yy))
		pts.append(Vector2(rect.end.x - 2, rect.end.y - 2))
		draw_colored_polygon(pts, col)


func _draw_clipped_poly(pts: PackedVector2Array, rect: Rect2, col: Color) -> void:
	# 用 Simple polygon 裁剪到窗口矩形，防止远山画出窗框
	var c: Rect2 = rect.grow(-2.0)
	var out := pts.duplicate()
	# 只保留在矩形附近的点并手动夹紧 x/y（点构造已按水平顺序，夹紧足够干净）
	for i in range(out.size()):
		out[i] = Vector2(clampf(out[i].x, c.position.x, c.end.x), clampf(out[i].y, c.position.y, c.end.y))
	draw_colored_polygon(out, col)
