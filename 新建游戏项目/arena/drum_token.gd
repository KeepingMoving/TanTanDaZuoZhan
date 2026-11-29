extends Node2D

const INK := Color("#633e39")
const CORAL := Color("#ed825d")
const CREAM := Color("#ffe7b0")
const SKIN := Color("#fbcba0")
var radius := 29.0
var single_use := false
var _impact := 0.0
var _label_time := 0.0
var _points := 0
var _combo := 0


func reset() -> void:
	_impact = 0.0
	_label_time = 0.0
	queue_redraw()


func set_radius(value: float) -> void:
	radius = value
	queue_redraw()


func strike() -> void:
	_impact = 1.0
	queue_redraw()


func show_points(combo: int, points: int) -> void:
	_label_time = 0.66
	_points = points
	_combo = combo
	queue_redraw()


func advance(delta: float) -> void:
	if _impact > 0.0 or _label_time > 0.0:
		_impact = move_toward(_impact, 0.0, delta * 4.0)
		_label_time = maxf(0.0, _label_time - delta)
		queue_redraw()


func _draw() -> void:
	if _impact > 0.0:
		draw_arc(Vector2.ZERO, radius + (1.0 - _impact) * 20.0, 0, TAU, 64,
			Color(1.0, 0.96, 0.74, _impact), 3.5 * _impact, true)
	var scale_factor := radius / 29.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * scale_factor)
	if single_use:
		draw_arc(Vector2(0, 8), 31.0, 0.11 * PI, 0.89 * PI, 28, Color("#75a6a2"), 2.5, true)
		for side in [-1, 1]:
			var wing := Vector2(28.0 * side, -2.0)
			draw_line(wing, wing + Vector2(9.0 * side, -7.0), CREAM, 4.0, true)
	draw_circle(Vector2(1, 4), 30, Color("#406f614b"), true, -1.0, true)
	# The bottom rim stays fixed while the leather head compresses on impact.
	draw_circle(Vector2.ZERO, 29, INK, true, -1.0, true)
	draw_circle(Vector2(0, 0.4), 26.8, Color("#d5714e"), true, -1.0, true)
	for i in 10:
		var rim := Vector2.from_angle(TAU * i / 10)
		draw_line(rim * 24 + Vector2(-rim.y, rim.x) * 1.4, rim * 26.8, CREAM, 2.5, true)
	var head := Vector2(0, -2.6 + 3.7 * _impact)
	draw_circle(head, 24.9, INK, true, -1.0, true)
	draw_circle(head, 23.6, CREAM, true, -1.0, true)
	draw_circle(head, 20.9, CORAL, true, -1.0, true)
	draw_circle(head, 19.3, SKIN.lerp(Color.WHITE, _impact * 0.5), true, -1.0, true)
	draw_arc(head, 16.8, PI + 0.1, TAU - 0.55, 24, Color("#ffe1b9"), 1.4, true)
	for i in 12:
		var rivet := head + Vector2.from_angle(TAU * i / 12) * 22.1
		draw_circle(rivet, 0.85, Color("#ad7155"), true, -1.0, true)
	# Twin mallets distinguish a drum from a pickup even at the smallest zoom.
	for side in [-1, 1]:
		var tip := head + Vector2(side * 7.0, -6.0)
		draw_line(head + Vector2(-side * 6.5, 7.0), tip, Color("#a75c43"), 2.4, true)
		draw_circle(tip, 3.1, Color("#a75c43"), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	if _label_time > 0.0:
		var caption := "+%d" % _points
		var font := ThemeDB.fallback_font
		var font_size := 23 if _combo > 1 else 20
		var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var origin := Vector2(-width * 0.5, -radius - 5 - (0.66 - _label_time) * 22)
		var opacity := minf(1.0, _label_time * 6.0)
		draw_string_outline(font, origin, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5,
			Color(0.18, 0.31, 0.28, opacity))
		draw_string(font, origin, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
			Color(1.0, 0.95, 0.75, opacity))
