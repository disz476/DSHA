extends Control
## 极光会神性试炼时机条：指针往复移动，玩家在它进入金色区域时按下「定住」。

var pos: float = 0.1
var dir: float = 1.0
var speed: float = 1.2
var zone_start: float = 0.4
var zone_w: float = 0.22
var active: bool = true
var flash_t: float = 0.0
var flash_ok: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(460, 64)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if active and is_visible_in_tree():
		pos += dir * speed * delta
		if pos >= 1.0:
			pos = 1.0
			dir = -1.0
		elif pos <= 0.0:
			pos = 0.0
			dir = 1.0
	if flash_t > 0.0:
		flash_t = maxf(0.0, flash_t - delta)
	queue_redraw()


func hit() -> bool:
	var ok := pos >= zone_start and pos <= zone_start + zone_w
	flash_ok = ok
	flash_t = 0.4
	queue_redraw()
	return ok


func _draw() -> void:
	var y := 18.0
	var h := 28.0
	draw_rect(Rect2(0, y, size.x, h), Color(0.1, 0.08, 0.12))
	# 红棕边缘区
	draw_rect(Rect2(0, y, size.x, h), Color(0.28, 0.10, 0.12, 0.7), false)
	# 金色神性区域
	draw_rect(Rect2(zone_start * size.x, y, zone_w * size.x, h), Color(0.85, 0.62, 0.2, 0.92))
	draw_rect(Rect2(zone_start * size.x, y, zone_w * size.x, h), Color(1.0, 0.88, 0.5), false, 2.0)
	# 指针
	var px := clampf(pos, 0.0, 1.0) * size.x
	draw_rect(Rect2(px - 3.0, y - 10, 6.0, h + 20.0), Color(1.0, 0.98, 0.92))
	draw_circle(Vector2(px, y - 10), 6.0, Color(1.0, 0.88, 0.4))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.45, 0.38, 0.25), false, 2.0)
	if flash_t > 0.0:
		draw_rect(Rect2(0, y, size.x, h), Color(0.3, 1.0, 0.5, flash_t * 1.2) if flash_ok else Color(1.0, 0.15, 0.2, flash_t * 1.2))
