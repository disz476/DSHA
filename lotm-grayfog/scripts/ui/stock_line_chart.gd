class_name StockLineChart
extends Control
## 股票价格 48 点走势折线图（含网格、最高/最低刻度、涨跌配色与面积填充）

const FONT: Font = preload("res://assets/fonts/NotoSansCJKsc-Regular.otf")

var sid: String = "stock_bsc"


func setup(stock_id: String) -> void:
	sid = stock_id
	custom_minimum_size = Vector2(780, 150)
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := maxf(size.y, 150.0)
	draw_rect(Rect2(0, 0, w, h), Color(0.08, 0.09, 0.12, 0.95))
	draw_rect(Rect2(0, 0, w, h), Color(0.55, 0.45, 0.25, 0.5), false, 1.5)
	var pts_data: Array = EconomicLife.price_series(sid)
	if pts_data.size() < 2:
		draw_string(FONT, Vector2(16, 30), "暂无走势数据", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.7, 0.7, 0.7))
		return
	var mn := 1e18
	var mx := -1e18
	for v in pts_data:
		mn = minf(mn, float(v))
		mx = maxf(mx, float(v))
	if mx - mn < 0.5:
		mx += 1.0
		mn -= 1.0
	# 网格与刻度
	for i in range(1, 4):
		var gy := h * float(i) / 4.0
		draw_line(Vector2(0, gy), Vector2(w, gy), Color(0.3, 0.32, 0.4, 0.3), 1.0)
	draw_string(FONT, Vector2(w - 110, 18), "高 %.1f" % mx, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.65, 0.85, 0.65))
	draw_string(FONT, Vector2(w - 110, h - 8), "低 %.1f" % mn, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.85, 0.65, 0.65))
	var up: bool = float(pts_data[pts_data.size() - 1]) >= float(pts_data[0])
	var col := Color(0.45, 0.9, 0.52) if up else Color(0.95, 0.45, 0.4)
	var line_pts := PackedVector2Array()
	for i in range(pts_data.size()):
		var x := 12.0 + float(i) / float(pts_data.size() - 1) * (w - 130.0)
		var y := h - 22.0 - ((float(pts_data[i]) - mn) / (mx - mn)) * (h - 52.0)
		line_pts.append(Vector2(x, y))
	for i in range(line_pts.size() - 1):
		draw_line(line_pts[i], line_pts[i + 1], col, 2.2)
	var last_p := line_pts[line_pts.size() - 1]
	draw_circle(last_p, 3.8, col)
	draw_string(FONT, Vector2(14, h - 6), "最新 %.2f 便士（区间走势 %.1f ~ %.1f）" % [float(pts_data[pts_data.size() - 1]), mn, mx], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col.lightened(0.15))
