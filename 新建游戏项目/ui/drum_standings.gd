extends Control
## Renders only the leaders and local seat during play; the results scroll shows every entrant.
const Ball := preload("res://ball/milk_ball.gd")
const INK := Color("#47374a")
const MUTED := Color("#695c62")
const BLUE := Color("#185b8b")
const GOLD := Color("#9a501d")
const SEAT_MEDALS := [Color("#ffd173"), Color("#cee0de"), Color("#edb791")]
const STATE_TEXT := {"withdrawn": "中退", "disconnected": "掉线", "eliminated": "淘汰"}
const SWAP_SECONDS := 0.20
const RESULT_ROW_HEIGHT := 25.0

var rows: Array[Dictionary] = []
var final_board := false
var my_seat := 0:
	set(value):
		my_seat = value
		queue_redraw()
var unit := "分":
	set(value):
		unit = value
		queue_redraw()
var regular: Font
var bold: Font

var _seats := PackedInt32Array()
var _displayed_values := []
var _starts := {}
var _elapsed := SWAP_SECONDS
var _name_lines := {}
var _name_styles := {}
var _fanfare_left := 0.0

func celebrate() -> void:
	_fanfare_left = 1.45
	set_process(true)
	queue_redraw()

func configure(is_final: bool, regular_font: Font, bold_font: Font) -> void:
	final_board = is_final
	regular = regular_font
	bold = bold_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	visibility_changed.connect(_finish_hidden_motion)

func set_standings(ordered: Array[Dictionary]) -> void:
	var visible_rows: Array[Dictionary] = []
	var seats := PackedInt32Array()
	var values := []
	for row in ordered:
		if final_board or visible_rows.size() < 3 or row.seat == my_seat:
			visible_rows.append(row)
			seats.append(row.seat)
			values.append([row.seat, row.rank, row.name, _points(row), row.get("color"), row.get("status", "")])
	if seats != _seats:
		_start_reorder(seats)
	rows = visible_rows
	if final_board:
		custom_minimum_size.y = 36 + RESULT_ROW_HEIGHT * rows.size()
	# Snapshots also carry survival time and combo history. Neither changes these rows.
	if values != _displayed_values:
		_displayed_values = values
		queue_redraw()

func _points(row: Dictionary) -> int:
	return int(row.get("rank_lives", row.score) if final_board else row.score)

func _start_reorder(next: PackedInt32Array) -> void:
	var starts := {}
	if not final_board and not _seats.is_empty() and not next.is_empty() and is_visible_in_tree():
		for index in next.size():
			var seat := next[index]
			var old_index := _seats.find(seat)
			if old_index >= 0:
				starts[seat] = _lane(seat, old_index)
	_elapsed = 0.0 if not starts.is_empty() else SWAP_SECONDS
	_starts = starts
	_seats = next
	set_process(_elapsed < SWAP_SECONDS)

func _lane(seat: int, index: int) -> float:
	if _elapsed >= SWAP_SECONDS:
		return float(index)
	var start := float(_starts.get(seat, index))
	var t := _elapsed / SWAP_SECONDS
	return lerpf(start, index, 1.0 - pow(1.0 - t, 3.0))

func _process(delta: float) -> void:
	if final_board:
		_fanfare_left = maxf(0.0, _fanfare_left - delta)
		set_process(_fanfare_left > 0)
		queue_redraw()
		return
	_elapsed = minf(SWAP_SECONDS, _elapsed + delta)
	if _elapsed >= SWAP_SECONDS:
		_starts.clear()
		set_process(false)
	queue_redraw()

func _finish_hidden_motion() -> void:
	if not is_visible_in_tree():
		_fanfare_left = 0.0
		_elapsed = SWAP_SECONDS
		_starts.clear()
		set_process(false)

func _draw() -> void:
	if not bold or size.x < 50 or size.y < 12:
		return
	var pad := 8.0 if size.x < 170 else 11.0
	var top := 33.0 if final_board else 0.0
	var compact := size.x < 165
	if final_board:
		_draw_heading(pad, top)
	var row_h := RESULT_ROW_HEIGHT if final_board else minf(23.0, (size.y - top - 3.0) / maxi(1, rows.size()))
	if row_h <= 0:
		return
	for i in rows.size():
		var row := rows[i]
		var y := top + row_h * _lane(int(row.seat), i)
		var is_moving := _starts.has(row.seat) and not is_equal_approx(float(_starts[row.seat]), float(i))
		_draw_entry(row, Rect2(pad, y, size.x - pad * 2, row_h), compact, is_moving)

func _draw_heading(pad: float, top: float) -> void:
	var middle := top * 0.53
	var crest := Vector2(pad, middle)
	draw_rect(Rect2(crest.x, crest.y - 1, 3, 6), GOLD)
	draw_rect(Rect2(crest.x + 4, crest.y - 6, 3, 11), GOLD)
	draw_rect(Rect2(crest.x + 8, crest.y - 3, 3, 8), GOLD)
	var label_x := pad + 17.0
	_draw_text(bold, "最终排名", Rect2(label_x, 0, size.x - label_x - pad, top), 15, INK)
	_draw_text(regular, "生命" if unit == "命" else "得分", Rect2(pad, 0, size.x - pad * 2, top), 11, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	if unit == "命":
		var heart := Vector2(size.x - pad - regular.get_string_size("生命", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x - 8, middle)
		var coral := Color("#b9585e")
		draw_circle(heart + Vector2(-2, -1.5), 2.6, coral, true, -1, true)
		draw_circle(heart + Vector2(2, -1.5), 2.6, coral, true, -1, true)
		draw_colored_polygon(PackedVector2Array([heart + Vector2(-4.5, -1), heart + Vector2(4.5, -1), heart + Vector2(0, 4.2)]), coral)
	draw_line(Vector2(pad, top-2), Vector2(size.x - pad, top-2), Color("#d5b587"), 1)

func _draw_entry(row: Dictionary, rect: Rect2, compact: bool, is_moving: bool) -> void:
	var seat := int(row.seat)
	var rank := int(row.rank)
	var mine := seat == my_seat
	var center := rect.get_center()
	var status: String = STATE_TEXT.get(row.get("status", ""), "")
	var text_size := 12 if compact or rect.size.y < 20 else 14
	var name_color := BLUE if mine else (MUTED if not status.is_empty() else INK)
	if mine or is_moving:
		# A solid moving strip keeps names legible as two rows cross.
		var strip_color := Color("#cbe7e5") if mine else Color("#fff1d2")
		_capsule(Rect2(rect.position.x - 3, rect.position.y + 1, rect.size.x + 6, rect.size.y - 2), strip_color)
	elif final_board:
		draw_line(Vector2(rect.position.x + 22, rect.end.y), Vector2(rect.end.x, rect.end.y), Color("#d6c39d6b"), 1)
	var radius := minf(8.4, rect.size.y * 0.36)
	var medal := Vector2(rect.position.x + radius, center.y)
	if final_board:
		_draw_finish_seal(rank, medal, radius)
	elif rank >= 1 and rank <= SEAT_MEDALS.size():
		draw_circle(medal, radius, SEAT_MEDALS[rank - 1], true, -1, true)
	_draw_text(bold, str(rank), Rect2(medal.x - radius, rect.position.y, 2 * radius, rect.size.y),
			11 if rank < 10 else 10, INK if rank <= 3 else MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	var dot := Vector2(medal.x + radius + 6, center.y)
	var color: Color = row.get("color", Ball.seat_color(seat))
	draw_circle(dot, 4.0, Color("#f0ffffb5"), true, -1, true)
	draw_circle(dot, 3.1, color, true, -1, true)
	var points := str(_points(row))
	var right := rect.end.x - 2
	var score_width := ceilf(bold.get_string_size(points, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x)
	_draw_text(bold, points, Rect2(right - score_width, rect.position.y, score_width, rect.size.y),
			text_size, GOLD if rank == 1 else INK, HORIZONTAL_ALIGNMENT_RIGHT)
	right -= score_width + 5
	if not status.is_empty():
		var status_width := regular.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		var status_box := Rect2(right - status_width - 5, center.y - 7, status_width + 5, 14)
		_capsule(status_box, Color("#f0d5bd"))
		_draw_text(regular, status, status_box, 10, Color("#763f3e"), HORIZONTAL_ALIGNMENT_CENTER)
		right = status_box.position.x - 3
	var name_x := dot.x + 7
	var name_width := floori(right - name_x)
	if name_width > 0:
		_draw_name(seat, str(row.name), Vector2(name_x, center.y), name_width, text_size, name_color)

func _draw_finish_seal(rank: int, at: Vector2, radius: float) -> void:
	if rank < 1 or rank > 3:
		draw_circle(at, radius - 1, Color("#dae9df"), true, -1, true)
		return
	var color: Color = SEAT_MEDALS[rank - 1]
	var phase := clampf((1.45 - _fanfare_left) / 1.45, 0.0, 1.0)
	var rim := [Color("#b7781f"), Color("#6287a0"), Color("#a35b44")][rank - 1] as Color
	draw_circle(at, radius + 0.6, rim, true, -1, true)
	draw_circle(at, radius - 0.6, color, true, -1, true)
	match rank:
		1:
			for i in 8:
				var ray := Vector2.from_angle(TAU * i / 8.0 + phase * PI * 0.5)
				draw_line(at + ray * (radius + 0.8), at + ray * (radius + 2.1), rim, 1.0, true)
		2:
			for i in 2:
				var angle := PI * i + phase * TAU * 0.75
				draw_arc(at, radius + 1.7, angle, angle + 1.4, 8, rim, 1.1, true)
		3:
			for side: float in [-1.0, 1.0]:
				var point := at + Vector2(side * radius * 0.54, radius - 0.6)
				draw_colored_polygon(PackedVector2Array([point + Vector2(-2.0, 0),
					point + Vector2(2.0, 0), point + Vector2(side * 1.5, 2.6 + sin(phase * PI) * 1.7)]), rim)

func _draw_name(seat: int, value: String, middle: Vector2, width: int, font_size: int, color: Color) -> void:
	# Let the text server measure graphemes and ellipsize once per text/width change.
	var style := [value, font_size, width, seat == my_seat]
	if _name_styles.get(seat) != style:
		var line := TextLine.new()
		line.add_string(value, bold if seat == my_seat else regular, font_size)
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.width = width
		_name_lines[seat] = line
		_name_styles[seat] = style
	var line: TextLine = _name_lines[seat]
	line.draw(get_canvas_item(), Vector2(middle.x, roundf(middle.y - line.get_size().y * 0.5)), color)

func _draw_text(font: Font, text: String, rect: Rect2, font_size: int, color: Color,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var baseline := rect.get_center().y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	draw_string(font, Vector2(rect.position.x, roundf(baseline)), text, align, rect.size.x, font_size, color)

func _capsule(rect: Rect2, color: Color) -> void:
	var r := minf(rect.size.y, rect.size.x) * 0.5
	var left := Vector2(rect.position.x + r, rect.get_center().y)
	var right := Vector2(rect.end.x - r, left.y)
	draw_rect(Rect2(left.x, rect.position.y, right.x - left.x, rect.size.y), color)
	draw_circle(left, r, color, true, -1, true)
	draw_circle(right, r, color, true, -1, true)
