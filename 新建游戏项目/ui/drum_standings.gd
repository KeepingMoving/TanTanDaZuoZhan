extends Control

const Ball = preload("res://ball/milk_ball.gd")
const INK := Color("#234943")
const MUTED := Color("#45665e")
const PAPER := Color("#fff9e9")

var rows: Array[Dictionary] = []
var final_board := false
var my_seat := 0
var online := false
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
		if status == "withdrawn":
			ink = MUTED
		var center_y := y + row_h * 0.5
		var font_size := 12 if size.x < 143 or row_h < 20 else 15
		var base_y := center_y + (regular.get_ascent(font_size) - regular.get_descent(font_size)) * 0.5
		if seat == my_seat:
			draw_rect(Rect2(2, y, size.x - 4, row_h), Color(0.10, 0.40, 0.35, 0.11))
		draw_string(bold, Vector2(pad, base_y), str(row.rank), HORIZONTAL_ALIGNMENT_LEFT, 20, font_size, INK)
		var badge_x := pad + (26 if final_board else 21)
		draw_circle(Vector2(badge_x, center_y), minf(row_h / 2 - 1, 10), ink, true, -1, true)
		var marker := str(seat + 1) if online else ("我" if seat == my_seat else str(seat))
		draw_string(bold, Vector2(badge_x - 12, center_y + (bold.get_ascent(11) - bold.get_descent(11)) * 0.5),
				marker, HORIZONTAL_ALIGNMENT_CENTER, 24, 11, PAPER)
		var score := str(row.get("rank_lives", row.score)) if final_board else str(row.score)
		var score_w := ceilf(bold.get_string_size(score, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
		var name_x := badge_x + 14
		var name_width := size.x - pad - score_w - 5 - name_x
		if name_width >= regular.get_string_size("人机", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x:
			var display_name := "我" if online and seat == my_seat else str(row.name)
			if seat != my_seat:
				display_name = display_name.trim_suffix(str(seat + 1 if online else seat)).strip_edges()
			if status == "withdrawn":
				display_name = "中退"
			elif status == "disconnected":
				display_name = "掉线"
			elif status == "eliminated":
				display_name = "淘汰"
			draw_string(regular, Vector2(name_x, base_y), display_name, HORIZONTAL_ALIGNMENT_LEFT, name_width, font_size, INK)
		draw_string(bold, Vector2(pad, base_y), score, HORIZONTAL_ALIGNMENT_RIGHT, available, font_size, INK)
		y += row_h
