extends Control
## Original toy drum and player illustration for the entrance and result card.

const INK := Color("#294b48")
const CREAM := Color("#fff5d9")

func _draw() -> void:
	var factor := minf(size.x / 252.0, size.y / 244.0)
	var origin := (size - Vector2(252, 244) * factor) * 0.5
	draw_set_transform(origin, 0.0, Vector2.ONE * factor)
	_ellipse(Vector2(123, 199), Vector2(91, 11), Color("#94bfae"))
	# Bouncing arc connects the mascot and the drumhead.
	for i in range(10):
		var t := i / 10.0
		var dot_center := Vector2(31 + 44 * t, 151 - sin(t * PI * 0.6) * 69)
		draw_circle(dot_center, 2.1, Color("#61998a"), true, -1.0, true)
	# Drum barrel, lacing and double rim.
	var base := Vector2(136, 133)
	draw_set_transform(origin + base * factor, -0.14, Vector2.ONE * factor)
	var barrel := PackedVector2Array([Vector2(-66, -9), Vector2(66, -9), Vector2(61, 37), Vector2(-61, 37)])
	draw_colored_polygon(barrel, INK)
	_ellipse(Vector2(0, 36), Vector2(61, 19), INK)
	draw_colored_polygon(PackedVector2Array([Vector2(-63, -7), Vector2(63, -7), Vector2(58, 36), Vector2(-58, 36)]), Color("#e66b53"))
	_ellipse(Vector2(0, 34), Vector2(58, 17), Color("#e66b53"))
	var cord := PackedVector2Array([Vector2(-58, 2), Vector2(-47, 31), Vector2(-35, 9), Vector2(-22, 42), Vector2(-6, 15), Vector2(10, 44), Vector2(26, 12), Vector2(39, 37), Vector2(56, 3)])
	draw_polyline(cord, CREAM, 3.5, true)
	_ellipse(Vector2(0, -6), Vector2(68, 25), INK)
	_ellipse(Vector2(0, -7), Vector2(65, 22), Color("#edb56d"))
	_ellipse(Vector2(0, -12), Vector2(68, 24), INK)
	_ellipse(Vector2(0, -13), Vector2(65, 21), CREAM)
	_ellipse(Vector2(0, -13), Vector2(52, 15), Color("#efd5a5"))
	_ellipse(Vector2(0, -13), Vector2(50, 13.5), Color("#fff0cf"))
	# Round milk-ball in flight, with a small quiff and rosy cheeks.
	draw_set_transform(origin + Vector2(80, 68) * factor, -0.21, Vector2.ONE * factor)
	_ellipse(Vector2.ZERO, Vector2(32, 29), INK)
	_ellipse(Vector2(0, -1), Vector2(29, 26.5), CREAM)
	_ellipse(Vector2(-9, -22), Vector2(8, 5), CREAM)
	draw_arc(Vector2(-8, -24), 6, 3.55, 6.0, 12, INK, 2.0, true)
	draw_circle(Vector2(-8, 1), 2, INK, true, -1.0, true)
	draw_circle(Vector2(9, 1), 2, INK, true, -1.0, true)
	draw_arc(Vector2(1, 3), 4, 0.35, 2.75, 10, INK, 1.8, true)
	_ellipse(Vector2(-16, 5), Vector2(4.5, 2.5), Color("#efaa94"))
	_ellipse(Vector2(17, 5), Vector2(4.5, 2.5), Color("#efaa94"))
	draw_set_transform(origin, 0.0, Vector2.ONE * factor)
	_spark(Vector2(182, 70), 9)
	_spark(Vector2(207, 91), 5)
	_spark(Vector2(39, 185), 4)

func _ellipse(center: Vector2, radii: Vector2, color: Color) -> void:
	var outline := PackedVector2Array()
	for i in range(64):
		var angle := TAU * i / 64.0
		outline.append(center + Vector2(cos(angle), sin(angle)) * radii)
	draw_colored_polygon(outline, color)

func _spark(center: Vector2, length: float) -> void:
	var shape := PackedVector2Array()
	for i in range(8):
		var radius := length if i % 2 == 0 else length * 0.28
		shape.append(center + Vector2.from_angle(i * TAU / 8.0) * radius)
	draw_colored_polygon(shape, CREAM)
