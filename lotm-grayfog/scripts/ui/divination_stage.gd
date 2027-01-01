extends Control
## 占卜台可视化：灵摆 / 星灵体 / 梦境 / 灰雾四种占卜的实时动画。

var method: String = "pendulum"
var busy: bool = false
var _t: float = 0.0
var _done_flash: float = 0.0
var grade: String = ""


func _ready() -> void:
	custom_minimum_size = Vector2(0, 150)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func start(m: String) -> void:
	method = m
	busy = true
	grade = ""
	_done_flash = 0.0
	queue_redraw()


func finish(g: String) -> void:
	busy = false
	grade = g
	_done_flash = 1.0
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	if _done_flash > 0.0:
		_done_flash = maxf(0.0, _done_flash - delta * 0.8)
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.42
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.05, 0.08, 0.85), true)
	draw_circle(c, r + 6.0, Color(0.10, 0.09, 0.14, 0.9))
	draw_arc(c, r + 6.0, 0.0, TAU, 48, Color(0.55, 0.47, 0.28, 0.6), 1.5)
	var col := Color(0.85, 0.75, 0.45)
	match method:
		"pendulum":
			var ang := sin(_t * (5.5 if busy else 1.2)) * (0.9 if busy else 0.25)
			var top := c + Vector2(0, -r)
			var tip := top + Vector2(sin(ang), cos(ang)) * (r * 1.5)
			draw_line(top, tip, Color(0.8, 0.8, 0.85, 0.8), 1.5)
			draw_circle(tip, 9.0, col)
			draw_arc(c, r * 0.6, PI * 0.5 - 0.9, PI * 0.5 + 0.9, 24, Color(col, 0.35), 1.0)
		"astral":
			for i in range(12):
				var a := _t * (1.4 if busy else 0.25) + float(i) * TAU / 12.0
				var p := c + Vector2(cos(a), sin(a)) * (r * (0.55 + 0.35 * sin(_t * 2.0 + float(i))))
				draw_circle(p, 3.0 if i % 3 else 5.0, Color(0.65, 0.8, 1.0, 0.9))
			draw_arc(c, r * 0.8, _t, _t + PI * 1.3, 32, Color(0.6, 0.75, 1.0, 0.55), 2.0)
			draw_circle(c, 7.0, Color(0.85, 0.92, 1.0))
		"dream":
			for i in range(7):
				var a := _t * 0.6 + float(i) * TAU / 7.0
				var p := c + Vector2(cos(a) * r * 0.7, sin(a * 1.3) * r * 0.35)
				draw_circle(p, 10.0 + 3.0 * sin(_t * 2.0 + float(i)), Color(0.62, 0.5, 0.95, 0.28))
			draw_arc(c, r * 0.55, PI, TAU, 32, Color(0.75, 0.65, 1.0, 0.6), 2.0)
		"fog":
			for i in range(9):
				var off := Vector2(sin(_t * 0.4 + float(i)) * r, cos(_t * 0.3 + float(i) * 1.7) * r * 0.5)
				draw_circle(c + off, 22.0, Color(0.72, 0.72, 0.76, 0.10))
			for i in range(5):
				var a := _t * 0.2 + float(i) * TAU / 5.0
				draw_circle(c + Vector2(cos(a), sin(a)) * r * 0.75, 4.0, Color(0.85, 0.2, 0.25, 0.9))
	if busy:
		var prog := fmod(_t, 1.0)
		draw_arc(c, r + 12.0, -PI * 0.5, -PI * 0.5 + TAU * prog, 40, Color(0.95, 0.85, 0.55, 0.8), 2.0)
	if grade != "":
		var gc := Color(0.5, 0.9, 0.6)
		if grade == "vague":
			gc = Color(0.85, 0.8, 0.45)
		elif grade == "fail":
			gc = Color(0.6, 0.6, 0.65)
		elif grade == "backlash":
			gc = Color(0.9, 0.3, 0.35)
		draw_arc(c, r + 12.0, 0.0, TAU, 48, Color(gc, 0.4 + _done_flash * 0.6), 3.0)
