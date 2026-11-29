extends Control

const Ball = preload("res://ball/milk_ball.gd")
const INK := Color("#234943")
const MUTED := Color("#45665e")
const SELF_INK := Color("#1167a4")
const STATE_TEXT := {"withdrawn": "中退", "disconnected": "掉线", "eliminated": "淘汰"}

var rows: Array[Dictionary] = []
var final_board := false
var my_seat := 0
var unit := "分"
var regular: Font
var bold: Font

func configure(is_final: bool, regular_font: Font, bold_font: Font) -> void:
	final_board = is_final
	regular = regular_font
	bold = bold_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_standings(ordered: Array[Dictionary]) -> void:
	rows.clear()
	for row in ordered:
		if final_board or rows.size() < 3 or row.seat == my_seat:
			rows.append(row)
	# The final board's ScrollContainer can accommodate larger practice rosters.
	if final_board:
		custom_minimum_size.y = 29 + 18 * rows.size()
	queue_redraw()

func _draw() -> void:
	if not bold:
		return
	var pad := 10.0 if size.x >= 145 else 5.0
	var heading_size := 16 if final_board else 13
	var heading := "最终排名" if final_board else "实时排名"
	var available := size.x - 2 * pad
	draw_string(bold, Vector2(pad, 19), heading, HORIZONTAL_ALIGNMENT_LEFT, available, heading_size, INK)
	draw_string(regular, Vector2(pad, 19), unit, HORIZONTAL_ALIGNMENT_RIGHT, available, 12, MUTED)
	var count := maxi(rows.size(), 1)
	var row_h := minf(32 if final_board else 20, (size.y - 27) / count)
	var y := 24.0
	for row in rows:
		var seat := int(row.seat)
		var ink: Color = row.get("color", Ball.seat_color(seat))
		var status: String = row.get("status", "")
		var center_y := y + row_h * 0.5
		var font_size := 12 if size.x < 143 or row_h < 20 else 15
		var base_y := center_y + (regular.get_ascent(font_size) - regular.get_descent(font_size)) * 0.5
		if seat == my_seat:
			draw_rect(Rect2(2, y, size.x - 4, row_h), Color("#5abeff25"))
		draw_string(bold, Vector2(pad, base_y), str(row.rank), HORIZONTAL_ALIGNMENT_LEFT, 20, font_size, INK)
		var dot_x := pad + 20
		draw_circle(Vector2(dot_x, center_y), 3.5, ink, true, -1, true)
		var score := str(row.get("rank_lives", row.score)) if final_board else str(row.score)
		var score_w := ceilf(bold.get_string_size(score, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
		var name_x := dot_x + 8
		var name_width := size.x - pad - score_w - 5 - name_x
		var display_name := str(row.name)
		if STATE_TEXT.has(status):
			var state_font_size := mini(font_size, 11)
			var state_text: String = STATE_TEXT[status]
			var state_width := regular.get_string_size(state_text, HORIZONTAL_ALIGNMENT_LEFT, -1, state_font_size).x
			draw_string(regular, Vector2(name_x, base_y), state_text, HORIZONTAL_ALIGNMENT_RIGHT,
					name_width, state_font_size, MUTED)
			name_width -= state_width + 3
		var text_color := SELF_INK if seat == my_seat else (MUTED if not status.is_empty() else INK)
		if name_width > 0:
			if regular.get_string_size(display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > name_width:
				while not display_name.is_empty() and regular.get_string_size(display_name + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > name_width:
					display_name = display_name.left(-1)
				display_name += "…"
			draw_string(regular, Vector2(name_x, base_y), display_name, HORIZONTAL_ALIGNMENT_LEFT,
					name_width, font_size, text_color)
		draw_string(bold, Vector2(pad, base_y), score, HORIZONTAL_ALIGNMENT_RIGHT, available, font_size, INK)
		y += row_h
