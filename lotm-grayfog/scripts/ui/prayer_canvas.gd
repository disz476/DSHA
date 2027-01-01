extends Control
## 祈祷手势画板：
##  - night：顺时针在胸口点四下构成绯红之月（上→右→下→左，按顺序点中圆圈）
##  - steam：在胸口点三下构成三角圣徽（上→左下→右下）
##  - earth：双手十指交触、掌心虚含摆在嘴鼻前（按住「双掌圣印」拖动到嘴鼻前的金色光环中）

signal completed
signal progress_note(text: String, ok: bool)

var mode: String = "night"
var points: Array = []       # Vector2 圆心
var labels: Array = []       # 提示文字（上、右…）
var step: int = 0
var done: bool = false
var bad_t: float = 0.0
var drag_palm: Vector2 = Vector2(195, 200)
var dragging: bool = false
var palm_home: Vector2 = Vector2(195, 200)
var palm_target: Vector2 = Vector2(195, 105)
var _t: float = 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(390, 245)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_mode(mode)


func set_mode(m: String) -> void:
	mode = m
	step = 0
	done = false
	bad_t = 0.0
	dragging = false
	drag_palm = palm_home
	if mode == "night":
		points = [Vector2(195, 54), Vector2(255, 104), Vector2(195, 154), Vector2(135, 104)]
		labels = ["1", "2", "3", "4"]
	elif mode == "steam":
		points = [Vector2(195, 52), Vector2(135, 136), Vector2(255, 136)]
		labels = ["1", "2", "3"]
	else:
		points = [palm_target]
		labels = ["嘴鼻前"]
	drag_palm = palm_home
	palm_home = Vector2(195, 205)
	drag_palm = palm_home
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	if bad_t > 0.0:
		bad_t = maxf(0.0, bad_t - delta)
	queue_redraw()


func _accent() -> Color:
	if mode == "night":
		return Color(0.95, 0.2, 0.3)
	if mode == "steam":
		return Color(1.0, 0.78, 0.26)
	return Color(0.42, 0.92, 0.58)


func _draw() -> void:
	# 深绒背景与哥特拱顶轮廓
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.06, 0.09, 0.96))
	draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(0.4, 0.32, 0.2), false, 2.0)
	# 拱窗纹理
	for ax in [65, 325]:
		draw_arc(Vector2(ax, 105), 38.0, PI, TAU, 24, Color(0.24, 0.2, 0.26, 0.6), 1.5)
	# 胸口轮廓线
	draw_arc(Vector2(195, 120), 92.0, PI * 0.85, PI * 2.15, 36, Color(0.35, 0.3, 0.36, 0.5), 2.0)

	if mode == "earth":
		# 目标金色光环：嘴鼻前
		var pulse := 1.0 + sin(_t * 4.0) * 0.06
		draw_arc(palm_target, 42.0 * pulse, 0, TAU, 48, Color(1.0, 0.84, 0.4, 0.85), 3.0)
		draw_arc(palm_target, 32.0, 0, TAU, 40, Color(0.42, 0.92, 0.58, 0.4), 2.0)
		# 从起点到目标的虚线导引
		for i in range(8):
			var p := palm_home.lerp(palm_target, float(i) / 8.0)
			draw_circle(p, 2.5, Color(0.7, 0.85, 0.7, 0.45))
		_draw_palms(drag_palm, dragging or done)
		if done:
			_draw_halo(palm_target)
		return

	var col := _accent()
	# 目标路径虚线（把圣徽几何连出来）
	for i in range(points.size() - 1):
		_dashed_line(points[i], points[i + 1], Color(0.55, 0.5, 0.58, 0.38))
	if mode == "steam":
		_dashed_line(points[2], points[0], Color(0.55, 0.5, 0.58, 0.38))

	# 已点亮的圣徽轨迹
	if step >= 2:
		for i in range(step - 1):
			draw_line(points[i], points[i + 1], col, 5.0)
	if mode == "steam" and done:
		draw_line(points[2], points[0], col, 5.0)
		draw_arc(Vector2(195, 110), 66.0, 0, TAU, 48, Color(col.r, col.g, col.b, 0.55), 2.5)
	if mode == "night" and done:
		# 绯红之月圆环
		draw_arc(Vector2(195, 104), 72.0, 0, TAU, 64, col, 6.0)
		draw_arc(Vector2(195, 104), 80.0, 0, TAU, 64, Color(col.r, col.g, col.b, 0.35), 2.0)

	# 点位圆圈
	for i in range(points.size()):
		var p: Vector2 = points[i]
		var is_done := i < step
		var is_next := i == step and not done
		var r := 25.0
		if is_next:
			r += sin(_t * 5.0) * 2.5
		draw_circle(p, r, Color(col.r, col.g, col.b, 0.26) if is_next else Color(0.12, 0.1, 0.15, 0.95))
		draw_arc(p, r, 0, TAU, 36, col if (is_done or is_next) else Color(0.55, 0.5, 0.45, 0.7), 3.0 if is_next else 2.0)
		var f := ThemeDB.fallback_font
		var txt := str(labels[i])
		if is_done:
			txt = "✦"
		draw_string_outline(f, p + Vector2(-8, 7), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 4, Color(0, 0, 0, 0.9))
		draw_string(f, p + Vector2(-8, 7), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1.0, 0.95, 0.85) if is_done else col)
	if bad_t > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.9, 0.1, 0.1, bad_t * 0.6))


func _dashed_line(a: Vector2, b: Vector2, c: Color) -> void:
	var d := b - a
	var l := d.length()
	if l < 1.0:
		return
	var dir := d / l
	var t := 0.0
	while t < l:
		draw_line(a + dir * t, a + dir * minf(t + 7.0, l), c, 1.5)
		t += 13.0


func _draw_palms(center: Vector2, lit: bool) -> void:
	var c := Color(1.0, 0.86, 0.45) if lit else Color(0.85, 0.72, 0.5)
	# 双掌虚合的简化图形：两个对称弧掌 + 之间空隙
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-26, 14), center + Vector2(-8, -22), center + Vector2(-2, -20), center + Vector2(-3, 14)]), c)
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(26, 14), center + Vector2(8, -22), center + Vector2(2, -20), center + Vector2(3, 14)]), c)
	draw_arc(center, 30.0, 0, TAU, 32, Color(c.r, c.g, c.b, 0.35), 2.0)


func _draw_halo(center: Vector2) -> void:
	for i in range(12):
		var ang := TAU * float(i) / 12.0 + _t * 0.5
		var a := center + Vector2(cos(ang), sin(ang)) * 44.0
		var b := center + Vector2(cos(ang), sin(ang)) * 56.0
		draw_line(a, b, Color(0.5, 1.0, 0.65, 0.85), 3.0)


func _gui_input(event: InputEvent) -> void:
	if done:
		return
	if mode == "earth":
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and drag_palm.distance_to(event.position) < 46.0:
				dragging = true
			elif not event.pressed and dragging:
				dragging = false
				_check_palm_drop(event.position)
		elif event is InputEventMouseMotion and dragging:
			drag_palm = (event.position as Vector2).clamp(Vector2(24, 24), size - Vector2(24, 24))
			_check_palm_live()
		elif event is InputEventScreenTouch:
			if event.pressed and drag_palm.distance_to(event.position) < 52.0:
				dragging = true
			elif not event.pressed and dragging:
				dragging = false
				_check_palm_drop(event.position)
		elif event is InputEventScreenDrag and dragging:
			drag_palm = (event.position as Vector2).clamp(Vector2(24, 24), size - Vector2(24, 24))
			_check_palm_live()
		return
	var clicked := false
	var pos := Vector2.ZERO
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked = true
		pos = event.position
	elif event is InputEventScreenTouch and event.pressed:
		clicked = true
		pos = event.position
	if clicked:
		tap_at(pos)


func tap_at(pos: Vector2) -> void:
	if done:
		return
	if step < points.size() and Vector2(points[step]).distance_to(pos) <= 34.0:
		step += 1
		Sfx.play("ui", 0.5)
		Sfx.haptic("tap")
		progress_note.emit("很好，继续下一步（%d/%d）。" % [step, points.size()], true)
		if step >= points.size():
			_finish()
		return
	# 点错位置：不苛责直接失败重来，只退回当前这一步之前清空，给明确提示
	bad_t = 0.45
	step = 0
	Sfx.play("error", 0.6)
	Sfx.haptic("warn")
	progress_note.emit("顺序乱了，圣徽散开了——静下心来，从第 1 点重新开始。", false)


func _check_palm_live() -> void:
	if not done and palm_target.distance_to(drag_palm) < 22.0:
		_finish()


func _check_palm_drop(pos: Vector2) -> void:
	if palm_target.distance_to(pos) < 34.0:
		_finish()
	else:
		bad_t = 0.35
		drag_palm = palm_home
		Sfx.play("error", 0.4)
		progress_note.emit("双掌还未到嘴鼻前，把掌心圣印再往上托稳一些。", false)


func _finish() -> void:
	done = true
	drag_palm = palm_target
	Sfx.play("e_holy", 0.95)
	Sfx.haptic("crit")
	progress_note.emit("圣徽成形！你感觉到一缕清凉的灵性顺着脊背流过。", true)
	completed.emit()
	queue_redraw()
