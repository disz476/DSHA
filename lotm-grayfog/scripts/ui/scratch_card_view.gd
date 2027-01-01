class_name ScratchCardView
extends Control
## 刮刮乐彩票画布：银灰涂层用鼠标/手指真实涂抹擦除，刮开超过 42% 自动全开并结算奖金。

signal revealed(ticket: Dictionary)

const FONT: Font = preload("res://assets/fonts/NotoSansCJKsc-Regular.otf")
const COLS := 24
const ROWS := 8

var ticket: Dictionary = {}
var _erased: Array = []
var _dragging: bool = false
var _emitted: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(760, 230)
	mouse_filter = Control.MOUSE_FILTER_STOP
	for i in range(COLS * ROWS):
		_erased.append(false)


func setup_ticket(t: Dictionary) -> void:
	ticket = t
	_erased.clear()
	for i in range(COLS * ROWS):
		_erased.append(false)
	_emitted = false
	queue_redraw()


func _process(_delta: float) -> void:
	if not ticket.is_empty() and not bool(ticket.get("settled", false)):
		queue_redraw()


func _cell_rect() -> Rect2:
	return Rect2(34.0, 68.0, size.x - 68.0, size.y - 118.0)


func _erase_at(local_pos: Vector2) -> int:
	var r := _cell_rect()
	if not r.has_point(local_pos):
		return 0
	var cw := r.size.x / float(COLS)
	var ch := r.size.y / float(ROWS)
	var col := int((local_pos.x - r.position.x) / cw)
	var row := int((local_pos.y - r.position.y) / ch)
	var added := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx := col + dx
			var ny := row + dy
			if nx < 0 or nx >= COLS or ny < 0 or ny >= ROWS:
				continue
			var idx := ny * COLS + nx
			if not bool(_erased[idx]):
				_erased[idx] = true
				added += 1
	if added > 0 and not ticket.is_empty() and not bool(ticket.get("settled", false)):
		EconomicLife.mark_lottery_cells(ticket, added)
		if bool(ticket.get("settled", false)):
			_finish_reveal()
	queue_redraw()
	return added


func _finish_reveal() -> void:
	for i in range(_erased.size()):
		_erased[i] = true
	if not _emitted:
		_emitted = true
		revealed.emit(ticket)
	queue_redraw()


func force_reveal() -> void:
	if ticket.is_empty():
		return
	if not bool(ticket.get("settled", false)):
		EconomicLife.settle_lottery(ticket)
	_finish_reveal()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if event.pressed:
			_erase_at(event.position)
		accept_event()
	elif event is InputEventMouseMotion:
		if _dragging or (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_erase_at(event.position)
			accept_event()
	elif event is InputEventScreenTouch:
		_dragging = event.pressed
		if event.pressed:
			_erase_at(event.position)
		accept_event()
	elif event is InputEventScreenDrag:
		_dragging = true
		_erase_at(event.position)
		accept_event()


func _draw() -> void:
	var w := size.x
	var h := maxf(size.y, 230.0)
	# 牛皮纸金边票面
	draw_rect(Rect2(0, 0, w, h), Color(0.78, 0.64, 0.38))
	draw_rect(Rect2(4, 4, w - 8, h - 8), Color(0.94, 0.88, 0.72))
	draw_rect(Rect2(9, 9, w - 18, h - 18), Color(0.55, 0.16, 0.14), false, 2.5)
	# 顶部红金票头
	draw_rect(Rect2(12, 12, w - 24, 44), Color(0.52, 0.15, 0.13))
	draw_string(FONT, Vector2(24, 40), "罗塞尔彩票公司 · 幸运刮刮彩", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1.0, 0.88, 0.56))
	var sn := str(ticket.get("serial", "888888"))
	draw_string(FONT, Vector2(w - 180, 38), "NO." + sn, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.86, 0.52))

	# 奖区底色（未刮开时被银色涂层盖住）
	var r := _cell_rect()
	draw_rect(Rect2(r.position - Vector2(4, 4), r.size + Vector2(8, 8)), Color(0.45, 0.3, 0.12))
	draw_rect(r, Color(0.99, 0.95, 0.82))
	var prize := int(ticket.get("prize", 0))
	var ptxt := ("恭喜中彩 +%d 便士" % prize) if prize > 0 else "空门 · 再接再厉"
	if prize > 0:
		draw_string_outline(FONT, Vector2(r.position.x + 36, r.position.y + r.size.y * 0.58), ptxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 5, Color(0.35, 0.1, 0.05))
		draw_string(FONT, Vector2(r.position.x + 36, r.position.y + r.size.y * 0.58), ptxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(0.75, 0.12, 0.1))
		draw_string(FONT, Vector2(r.position.x + 38, r.position.y + r.size.y * 0.83), "折合 " + EconomicLife.fmt(prize) + "（%s）" % str(ticket.get("tag", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.38, 0.25, 0.12))
	else:
		draw_string(FONT, Vector2(r.position.x + 38, r.position.y + r.size.y * 0.56), ptxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(0.42, 0.34, 0.28))
		draw_string(FONT, Vector2(r.position.x + 40, r.position.y + r.size.y * 0.8), "好运在路上，下一注也许就是金库头奖。", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.45, 0.35, 0.25))

	# 银色涂层格子
	var cw := r.size.x / float(COLS)
	var ch := r.size.y / float(ROWS)
	for row in range(ROWS):
		for col in range(COLS):
			var idx := row * COLS + col
			if bool(_erased[idx]) and bool(ticket.get("settled", false)):
				continue
			if not bool(_erased[idx]):
				var shade := 0.66 if (row + col) % 2 == 0 else 0.7
				var cr := Rect2(r.position + Vector2(float(col) * cw, float(row) * ch), Vector2(cw + 0.4, ch + 0.4))
				draw_rect(cr, Color(shade, shade + 0.02, shade + 0.04))
				if (col + row * 3) % 5 == 0:
					draw_circle(cr.get_center(), 1.6, Color(0.52, 0.54, 0.56))

	var pct := 100 if bool(ticket.get("settled", false)) else int(round(float(int(ticket.get("cleared", 0))) / float(EconomicLife.LOTTERY_CELLS) * 100.0))
	var foot := "已刮开 %d%% ｜ 用手指或鼠标在银色区域来回涂抹刮开涂层，刮过四成即自动全开！" % pct if not bool(ticket.get("settled", false)) else "彩票已兑奖结算！点击面板下方「再买一张」继续。"
	draw_string(FONT, Vector2(28, h - 22), foot, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.3, 0.2, 0.12))
