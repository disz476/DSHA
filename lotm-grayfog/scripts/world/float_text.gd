class_name FloatingText
extends Node2D
## 飘字：伤害、治疗、拾取提示。

const FONT: Font = preload("res://assets/fonts/NotoSansCJKsc-Regular.otf")

var text: String = ""
var color: Color = Color.WHITE
var life: float = 0.9
var max_life: float = 0.9
var drift: Vector2 = Vector2(0, -34)
var font_size: int = 15


func setup(p_text: String, p_pos: Vector2, p_color: Color, p_size: int = 15) -> void:
	text = p_text
	position = p_pos
	color = p_color
	font_size = p_size
	life = 0.9
	max_life = 0.9
	z_index = 90


func _process(delta: float) -> void:
	life -= delta
	position += drift * delta
	if life <= 0.0:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var a: float = clampf(life / max_life, 0.0, 1.0)
	var w := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(FONT, Vector2(-w * 0.5 + 1.0, 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		Color(0, 0, 0, a * 0.75))
	draw_string(FONT, Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		Color(color.r, color.g, color.b, a))
