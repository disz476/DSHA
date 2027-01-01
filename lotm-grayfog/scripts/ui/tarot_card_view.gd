class_name TarotCardView
extends Control
## 塔罗牌视觉控件：紫金占星牌背、翻牌缩放过渡、牌面几何象征图案与正逆位标识。

const FONT: Font = preload("res://assets/fonts/NotoSansCJKsc-Regular.otf")

var card_name: String = ""
var reversed: bool = false
var face_up: bool = false
var _t: float = 0.0
var _flip: float = 1.0  # 0.0 收拢 -> 1.0 完全展开
var _was_up: bool = false


func setup_card(nm: String, rev: bool, up: bool) -> void:
	card_name = nm
	reversed = rev
	if up != face_up:
		_was_up = face_up
		_flip = 0.08
	face_up = up
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	if _flip < 1.0:
		_flip = minf(1.0, _flip + delta * 6.0)
		pivot_offset = size * 0.5
		scale = Vector2(maxf(0.08, absf(cos((1.0 - _flip) * PI * 0.5)) if _flip < 0.5 else 1.0), 1.0)
		if _flip >= 0.5 and not _was_up:
			_was_up = face_up
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	pivot_offset = Vector2(w, h) * 0.5
	var rect := Rect2(0, 0, w, h)
	if not face_up:
		draw_rect(rect, Color(0.15, 0.1, 0.26))
		draw_rect(rect.grow(-3), Color(0.7, 0.54, 0.24), false, 2.0)
		draw_rect(rect.grow(-8), Color(0.55, 0.42, 0.2, 0.8), false, 1.0)
		var c := Vector2(w, h) * 0.5
		draw_arc(c, 24.0, _t * 0.6, _t * 0.6 + TAU, 40, Color(0.88, 0.74, 0.4), 1.6)
		for i in range(8):
			var a := _t * 0.4 + TAU * float(i) / 8.0
			draw_line(c + Vector2(cos(a), sin(a)) * 8.0, c + Vector2(cos(a), sin(a)) * 22.0, Color(0.85, 0.7, 0.36), 1.4)
		draw_circle(c, 4.0, Color(0.9, 0.78, 0.45))
		return

	# 牌面（羊皮纸金边）
	draw_rect(rect, Color(0.92, 0.85, 0.68))
	draw_rect(rect.grow(-3), Color(0.48, 0.32, 0.16), false, 2.4)
	draw_rect(Rect2(4, 4, w - 8, 24), Color(0.22, 0.15, 0.26))
	draw_string(FONT, Vector2(8, 21), card_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.96, 0.86, 0.56))

	# 象征图案（按牌名选几何意象）
	var c := Vector2(w * 0.5, h * 0.48)
	var ink := Color(0.28, 0.2, 0.4)
	var gold := Color(0.75, 0.52, 0.16)
	if card_name in ["太阳", "世界"]:
		draw_circle(c, 22.0, Color(0.92, 0.7, 0.2, 0.55))
		draw_arc(c, 22.0, 0, TAU, 40, gold, 3.0)
		draw_circle(c, 9.0, gold)
		for i in range(12):
			var a := TAU * float(i) / 12.0
			draw_line(c + Vector2(cos(a), sin(a)) * 25.0, c + Vector2(cos(a), sin(a)) * 33.0, gold, 2.0)
	elif card_name == "月亮":
		draw_circle(c, 22.0, Color(0.55, 0.6, 0.78))
		draw_circle(c + Vector2(9, -5), 19.0, Color(0.92, 0.85, 0.68))
		draw_circle(c + Vector2(-14, 22), 2.5, gold)
	elif card_name == "星星":
		var pts := PackedVector2Array()
		for i in range(16):
			var r := 28.0 if i % 2 == 0 else 11.0
			var a := -PI * 0.5 + float(i) * PI / 8.0
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, gold)
	elif card_name == "高塔":
		draw_rect(Rect2(c.x - 12, c.y - 20, 24, 44), Color(0.42, 0.38, 0.36))
		draw_rect(Rect2(c.x - 16, c.y - 25, 32, 7), ink)
		draw_line(c + Vector2(28, -32), c + Vector2(-4, 4), Color(0.95, 0.65, 0.15), 3.5)
	elif card_name.begins_with("圣杯"):
		draw_arc(c + Vector2(0, -6), 15.0, 0.0, PI, 24, ink, 3.0)
		draw_line(c + Vector2(-15, -6), c + Vector2(15, -6), ink, 2.0)
		draw_line(c + Vector2(0, 9), c + Vector2(0, 22), ink, 3.0)
		draw_line(c + Vector2(-10, 22), c + Vector2(10, 22), ink, 3.0)
	elif card_name.begins_with("宝剑"):
		draw_line(c + Vector2(0, -28), c + Vector2(0, 24), ink, 3.0)
		draw_line(c + Vector2(-14, 10), c + Vector2(14, 10), gold, 4.0)
	else:
		# 星币/愚人/恋人/审判/节制/命运之轮/女祭司/恶魔等：蔷薇十字与五芒星徽
		draw_arc(c, 25.0, 0, TAU, 36, gold, 2.4)
		var star := PackedVector2Array()
		for i in range(11):
			var a := -PI * 0.5 + float(i) * PI * 2.0 / 5.0
			star.append(c + Vector2(cos(a), sin(a)) * (20.0 if i % 2 == 0 else 10.0))
		for i in range(star.size() - 1):
			draw_line(star[i], star[i + 1], ink, 1.8)

	var rt := "逆位" if reversed else "正位"
	var rc := Color(0.68, 0.14, 0.14) if reversed else Color(0.14, 0.45, 0.2)
	draw_rect(Rect2(4, h - 28, w - 8, 24), Color(rc.r, rc.g, rc.b, 0.14))
	draw_string(FONT, Vector2(w * 0.5 - 14, h - 10), rt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, rc)
