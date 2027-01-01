extends Node2D
## 全部可进门阶的统一绘制层（单节点代替原来每扇门 3 个子节点，降低城市节点数与绘制开销）。

var world_ref = null


func _draw() -> void:
	if world_ref == null:
		return
	for d in world_ref.get("_building_doors"):
		var p: Vector2 = d.get("pos", Vector2.ZERO)
		# 石阶踏板 + 金色门环点
		draw_rect(Rect2(p + Vector2(-15, -6), Vector2(30, 12)), Color(0.36, 0.29, 0.21, 0.92))
		draw_rect(Rect2(p + Vector2(-15, -6), Vector2(30, 12)), Color(0.62, 0.5, 0.3, 0.7), false, 1.5)
		draw_circle(p + Vector2(0, -3), 2.6, Color(1.0, 0.84, 0.42, 0.95))
