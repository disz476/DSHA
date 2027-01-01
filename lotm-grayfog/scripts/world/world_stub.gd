extends Node2D
## 测试用最小世界：只提供 AbilityEngine 需要的胶水接口。

var actors: Array = []
var notices: Array = []


func notify(text: String, kind: String = "info") -> void:
	notices.append({"text": text, "kind": kind})


func spawn_effect(kind: String, pos: Vector2, radius: float, color: Color, duration: float = 0.5,
		origin: Vector2 = Vector2.INF) -> void:
	notices.append({"fx": kind, "pos": pos, "radius": radius})


func float_text(pos: Vector2, text: String, color: Color, size: int = 15) -> void:
	notices.append({"float": text, "pos": pos})


func add_madness(amount: float) -> void:
	pass
