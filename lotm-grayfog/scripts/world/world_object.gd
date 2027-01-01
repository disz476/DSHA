class_name WorldObject
extends Node2D
## 场景交互物：资源点、宝箱、传送门、地点标记。

const FONT: Font = preload("res://assets/fonts/NotoSansCJKsc-Regular.otf")

var obj_id: String = ""
var obj_name: String = ""
var kind: String = "resource"   # resource / chest / portal / poi / run_exit
var data: Dictionary = {}
var charges: int = 3
var label_visible: bool = true
var color: Color = Color(0.6, 0.7, 0.5)
var _t: float = 0.0


func setup(p_kind: String, p_id: String, p_name: String, p_pos: Vector2, p_data: Dictionary = {}) -> void:
	kind = p_kind
	obj_id = p_id
	obj_name = p_name
	position = p_pos
	data = p_data
	z_index = 1
	match kind:
		"resource": color = Color(0.45, 0.65, 0.4)
		"chest": color = Color(0.8, 0.65, 0.3)
		"portal": color = Color(0.6, 0.4, 0.85)
		"run_exit": color = Color(0.4, 0.75, 0.9)
		"poi": color = Color(0.85, 0.8, 0.55)
		_: color = Color(0.7, 0.7, 0.7)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var pulse := 0.5 + 0.5 * sin(_t * 2.4)
	match kind:
		"resource":
			draw_circle(Vector2(0, 4), 7.0, Color(0.15, 0.2, 0.12))
			for i in range(3):
				var ang := -PI * 0.5 + (float(i) - 1.0) * 0.5
				draw_line(Vector2(0, 4), Vector2(cos(ang), sin(ang)) * 9.0 + Vector2(0, 4), color, 2.0)
		"chest":
			draw_rect(Rect2(-9, -4, 18, 12), color.darkened(0.35))
			draw_rect(Rect2(-9, -8, 18, 5), color)
			draw_rect(Rect2(-2, -6, 4, 6), Color(0.2, 0.15, 0.1))
		"portal":
			draw_circle(Vector2.ZERO, 13.0 + pulse * 2.0, Color(color.r, color.g, color.b, 0.18))
			draw_arc(Vector2.ZERO, 11.0, 0, TAU, 20, Color(color.r, color.g, color.b, 0.8), 2.0)
			for i in range(4):
				var a := _t * 1.6 + TAU * float(i) / 4.0
				draw_circle(Vector2(cos(a), sin(a)) * 11.0, 1.6, color)
		"run_exit":
			draw_rect(Rect2(-8, -12, 16, 24), Color(0.15, 0.15, 0.18))
			draw_rect(Rect2(-6, -10, 12, 20), Color(color.r, color.g, color.b, 0.5 + pulse * 0.3))
		"poi":
			if str(data.get("action", "")) == "secret_contact":
				var sc := Color(0.68, 0.36, 0.98)
				draw_circle(Vector2(0, -6), 20.0 + pulse * 3.0, Color(sc.r, sc.g, sc.b, 0.14))
				draw_arc(Vector2(0, -6), 16.0, -_t * 1.2, -_t * 1.2 + PI * 1.6, 28, sc, 2.2)
				draw_arc(Vector2(0, -6), 9.0, _t * 1.6, _t * 1.6 + PI * 1.3, 20, Color(0.92, 0.78, 1.0, 0.9), 2.0)
				draw_circle(Vector2(0, -6), 4.0 + pulse * 1.5, sc)
			elif str(data.get("action", "")) == "ground_loot":
				var gc := Color(1.0, 0.82, 0.28)
				draw_rect(Rect2(-5, -60, 10, 56), Color(gc.r, gc.g, gc.b, 0.10 + pulse * 0.08))
				draw_circle(Vector2(0, 4), 15.0 + pulse * 3.0, Color(gc.r, gc.g, gc.b, 0.16))
				draw_rect(Rect2(-10, -8, 20, 14), Color(0.38, 0.24, 0.12))
				draw_rect(Rect2(-10, -10, 20, 4), gc.darkened(0.2))
				draw_rect(Rect2(-2, -6, 4, 5), gc)
			elif str(data.get("action", "")) == "det_clue":
				var cc := Color(0.98, 0.86, 0.42)
				draw_circle(Vector2(0, -10), 19.0 + pulse * 4.0, Color(cc.r, cc.g, cc.b, 0.13))
				draw_arc(Vector2(0, -10), 13.0, 0, TAU, 32, cc, 2.4)
				draw_circle(Vector2(-3, -10), 8.5, Color(0.75, 0.92, 1.0, 0.22))
				draw_line(Vector2(9, -1), Vector2(17, 7), cc.darkened(0.25), 4.0)
				var sp := _t * 3.0
				draw_line(Vector2(cos(sp) * 20.0, -10 + sin(sp) * 20.0) - Vector2(2, 0), Vector2(cos(sp) * 20.0, -10 + sin(sp) * 20.0) + Vector2(2, 0), cc, 1.5)
			elif str(data.get("action", "")) == "det_target_pet":
				var pc_c := Color(0.95, 0.78, 0.4)
				draw_circle(Vector2(0, -6), 22.0 + pulse * 4.0, Color(pc_c.r, pc_c.g, pc_c.b, 0.15))
				draw_arc(Vector2(0, -6), 19.0, 0, TAU, 32, pc_c, 1.8)
				draw_circle(Vector2(0, -10), 6.0, Color(0.13, 0.13, 0.16))
				draw_colored_polygon(PackedVector2Array([Vector2(-6, -14), Vector2(-5, -20), Vector2(-1, -15)]), Color(0.13, 0.13, 0.16))
				draw_colored_polygon(PackedVector2Array([Vector2(6, -14), Vector2(5, -20), Vector2(1, -15)]), Color(0.13, 0.13, 0.16))
				draw_circle(Vector2(-2, -11), 1.2, Color(0.4, 0.95, 0.45))
				draw_circle(Vector2(2, -11), 1.2, Color(0.4, 0.95, 0.45))
			elif obj_id == "detective_office_gate" or (str(data.get("action", "")) == "enter_building" and str(data.get("poi", {}).get("enter_kind", "")) == "detective"):
				draw_circle(Vector2(0, -16), 26.0 + pulse * 3.0, Color(1.0, 0.76, 0.32, 0.12))
				draw_rect(Rect2(-15, -36, 30, 40), Color(0.28, 0.18, 0.11))
				draw_rect(Rect2(-11, -32, 22, 36), Color(0.12, 0.09, 0.08))
				draw_circle(Vector2(7, -14), 1.8, Color(0.92, 0.78, 0.32))
				draw_rect(Rect2(-13, -42, 26, 6), Color(0.55, 0.44, 0.22))
				draw_circle(Vector2(0, -44), 3.0 + pulse * 1.0, Color(1.0, 0.84, 0.42))
			elif str(data.get("action", "")) == "det_turnin":
				var tc2 := Color(0.5, 0.95, 0.6)
				draw_circle(Vector2(0, -6), 21.0 + pulse * 3.0, Color(tc2.r, tc2.g, tc2.b, 0.15))
				draw_arc(Vector2(0, -6), 16.0, 0, TAU, 28, tc2, 2.5)
				draw_circle(Vector2(0, -12), 4.5, tc2)
			elif str(data.get("action", "")) == "threat_site":
				var tc := Color(0.92, 0.24, 0.3)
				draw_circle(Vector2(0, -6), 18.0 + pulse * 4.0, Color(tc.r, tc.g, tc.b, 0.13))
				draw_arc(Vector2(0, -6), 15.0 + pulse * 2.0, _t, _t + PI * 1.5, 24, Color(tc.r, tc.g, tc.b, 0.85), 2.2)
				draw_arc(Vector2(0, -6), 10.0, -_t * 1.4, -_t * 1.4 + PI * 1.3, 18, Color(0.65, 0.3, 0.85, 0.8), 1.8)
				var ticon: Texture2D = Art.ability_icon({"icon": "ab_curse", "kind": "curse"})
				if ticon != null:
					draw_texture_rect(ticon, Rect2(-13, -19, 26, 26), false)
			else:
				var pc := _poi_color()
				draw_circle(Vector2(0, -8), 11.0, Color(0.08, 0.08, 0.12, 0.85))
				draw_arc(Vector2(0, -8), 11.0, 0, TAU, 20, pc, 1.8)
				draw_circle(Vector2(0, -8), 4.0 + pulse * 1.0, pc)
				var icon_tex := _poi_icon()
				if icon_tex != null:
					draw_texture_rect(icon_tex, Rect2(-11, -19, 22, 22), false, Color(1, 1, 1, 0.95))
		_:
			draw_circle(Vector2.ZERO, 8.0, color)
	if label_visible and obj_name != "":
		var lc := Color(0.95, 0.5, 0.45, 0.95) if str(data.get("action", "")) == "threat_site" else (Color(0.86, 0.72, 1.0, 0.95) if str(data.get("action", "")) == "secret_contact" else Color(0.9, 0.87, 0.78, 0.92))
		var ly_off := -22.0
		if obj_id == "detective_office_gate":
			ly_off = -54.0
		elif str(data.get("action", "")) in ["det_clue", "det_target_pet", "ground_loot", "det_turnin"]:
			ly_off = -38.0
		elif str(data.get("action", "")) == "threat_site":
			ly_off = -28.0
		var lpos := Vector2(-fw_half(obj_name) * 0.5, ly_off)
		draw_string_outline(FONT, lpos, obj_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, Color(0.04, 0.04, 0.07, 0.9))
		draw_string(FONT, lpos, obj_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, lc)


func fw_half(t: String) -> float:
	return FONT.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x


func _poi_color() -> Color:
	var a := str(data.get("action", ""))
	match a:
		"church", "deity": return Color(0.95, 0.86, 0.45)
		"shop": return Color(0.45, 0.85, 0.62)
		"tavern": return Color(0.95, 0.62, 0.3)
		"bank", "stock": return Color(0.88, 0.78, 0.38)
		"exit", "station", "domain_exit": return Color(0.45, 0.78, 0.95)
	return Color(0.85, 0.78, 0.58)


func _poi_icon() -> Texture2D:
	var a := str(data.get("action", ""))
	match a:
		"church", "deity": return Art.ability_icon({"icon": "ab_holy"})
		"shop": return Art.ability_icon({"icon": "ab_bag"})
		"tavern": return Art.ability_icon({"icon": "ab_fire"})
		"bank", "stock": return Art.ability_icon({"icon": "ab_dice"})
		"study": return Art.ability_icon({"icon": "ab_book"})
	return null
