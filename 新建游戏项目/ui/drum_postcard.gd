extends Control
## Original toy drum and player illustration for the entrance and result card.

const INK := Color("#294b48")
const CREAM := Color("#fff5d9")
var portrait: Texture2D = preload("res://cosmetics/milk_frog/portrait.tres")
var mode := "drum"

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _draw() -> void:
	var space := Vector2(size.x, maxf(60.0, size.y - 38.0))
	var factor := minf(space.x / 252.0, space.y / 244.0)
	var origin := (space - Vector2(252, 244) * factor) * 0.5
	draw_set_transform(origin, 0.0, Vector2.ONE * factor)
	if mode != "drum":
		_draw_arena_card()
		return
	_ellipse(Vector2(139, 211), Vector2(85, 10), Color("#94bfae"))
	# Bouncing arc connects the mascot and the drumhead.
	for i in range(10):
		var t := i / 10.0
		var dot_center := Vector2(30 + 40 * t, 168 - sin(t * PI * 0.6) * 57)
		draw_circle(dot_center, 2.1, Color("#61998a"), true, -1.0, true)
	# Drum barrel, lacing and double rim.
	var base := Vector2(149, 151)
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
	draw_set_transform(origin, 0.0, Vector2.ONE * factor)
	var native_size := portrait.get_size()
	var portrait_size := native_size * minf(138.0 / native_size.x, 130.0 / native_size.y)
	draw_texture_rect(portrait, Rect2(Vector2(86, 75) - portrait_size * 0.5, portrait_size), false)
	_spark(Vector2(182, 70), 9)
	_spark(Vector2(207, 91), 5)
	_spark(Vector2(39, 185), 4)

func _ellipse(center: Vector2, radii: Vector2, color: Color) -> void:
	var outline := PackedVector2Array()
	for i in range(64):
		var angle := TAU * i / 64.0
		outline.append(center + Vector2(cos(angle), sin(angle)) * radii)
	draw_colored_polygon(outline, color)

func _draw_arena_card() -> void:
	var center := Vector2(126, 140)
	if mode == "paint":
		var polygon := PackedVector2Array([Vector2(36, 139), Vector2(121, 74), Vector2(215, 131), Vector2(145, 196), Vector2(81, 185)])
		draw_colored_polygon(polygon, Color("#80b6d6"))
		polygon.append(polygon[0])
		draw_polyline(polygon, Color("#377d9e"), 10, true)
		draw_polyline(PackedVector2Array([Vector2(24, 197), Vector2(73, 204), Vector2(116, 163)]), Color("#d87779"), 13, true)
	else:
		_ellipse(center, Vector2(104, 64), Color("#d59783"))
		_ellipse(center, Vector2(81, 50), Color("#fff1ba"))
		_ellipse(center, Vector2(76, 46), Color("#5ea696"))
		_ellipse(center, Vector2(46, 28), Color("#8abfaf"))
	var body := portrait.get_size() * (105.0 / portrait.get_size().y)
	draw_texture_rect(portrait, Rect2(center - Vector2(body.x * 0.52, body.y * 0.84), body), false)

func _spark(center: Vector2, length: float) -> void:
	var shape := PackedVector2Array()
	for i in range(8):
		var radius := length if i % 2 == 0 else length * 0.28
		shape.append(center + Vector2.from_angle(i * TAU / 8.0) * radius)
	draw_colored_polygon(shape, CREAM)
