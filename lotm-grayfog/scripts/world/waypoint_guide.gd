extends Node2D
## 地面引路光轨：替代菜单瞬移，用金色虚线指引玩家自己走到目标点。

var target: Vector2 = Vector2.ZERO
var player_ref = null
var world_ref = null


func _process(_delta: float) -> void:
	if player_ref == null or not is_instance_valid(player_ref):
		queue_free()
		return
	if player_ref.position.distance_to(target) < 56.0:
		if world_ref and world_ref.has_method("notify"):
			world_ref.notify("已抵达引路目标附近。", "info")
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if player_ref == null or not is_instance_valid(player_ref):
		return
	var a := to_local(player_ref.position)
	var b := to_local(target)
	var diff := b - a
	var dist := diff.length()
	if dist < 1.0:
		return
	var dir := diff / dist
	var t := 18.0
	while t < dist:
		draw_circle(a + dir * t, 3.2, Color(1.0, 0.82, 0.36, 0.78))
		t += 22.0
	# 终点标记：金色圆环与菱形路标
	draw_arc(b, 22.0, 0.0, TAU, 32, Color(1.0, 0.84, 0.38, 0.9), 3.0)
	draw_colored_polygon(PackedVector2Array([b + Vector2(0, -14), b + Vector2(9, 0), b + Vector2(0, 14), b + Vector2(-9, 0)]), Color(1.0, 0.86, 0.42, 0.95))
	var f := ThemeDB.fallback_font
	draw_string_outline(f, b + Vector2(-34, -26), "引路终点", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0, 0, 0, 0.9))
	draw_string(f, b + Vector2(-34, -26), "引路终点", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.88, 0.5))
