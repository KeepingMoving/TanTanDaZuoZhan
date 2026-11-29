extends Node2D
## Baked by CanvasItem until the court changes surface.

const INK := Color("#275c56")
const CREAM := Color("#fff4d4")
const CORAL := Color("#ea8564")
var size := Vector2(1480, 840)
var ice := false


func set_ice(enabled: bool) -> void:
	ice = enabled
	queue_redraw()


func _draw() -> void:
	var face := Color("#b6dfca") if not ice else Color("#b9e8ee")
	var line := Color("#85bfac") if not ice else Color("#89c9d9")
	var light := Color("#e9f1d6") if not ice else Color("#efffff")
	var outline := Rect2(Vector2.ZERO, size)
	draw_rect(outline.grow(600), Color("#34716c"))
	draw_rect(outline.grow(23), Color("#214c48"))
	draw_rect(outline.grow(19), Color("#6d9f91"))
	draw_rect(outline.grow(12), CREAM)
	draw_rect(outline.grow(5), INK)
	draw_rect(outline, face)
	draw_rect(outline.grow(-20), line, false, 2.0, true)
	draw_rect(outline.grow(-26), light, false, 2.0, true)

	var center := size * 0.5
	# The fine screen-printed dot pattern stays quiet behind the drum bank.
	for y in range(48, int(size.y) - 28, 46):
		for x in range(48, int(size.x) - 28, 46):
			draw_circle(Vector2(x, y), 1.45, Color(line, 0.69), true, -1.0, true)
	for x in [center.x - 360, center.x + 360]:
		draw_dashed_line(Vector2(x, 34), Vector2(x, size.y - 34), line, 2, 12, true, true)
	draw_dashed_line(Vector2(28, center.y), Vector2(size.x - 28, center.y), light, 2, 11, true, true)
	draw_arc(center, 83, 0, TAU, 100, light, 4.0, true)
	draw_arc(center, 90, 0, TAU, 100, line, 2.0, true)
	for index in 28:
		var tick := Vector2.from_angle(TAU * index / 28)
		draw_line(center + tick * 93, center + tick * 99, line, 2.0, true)
	for side in [-1, 1]:
		var gate := Vector2(31 if side == -1 else size.x - 31, center.y)
		var start := -PI * 0.5 if side == -1 else PI * 0.5
		draw_arc(gate, 119, start, start + PI, 52, light, 3, true)
		draw_arc(gate, 137, start, start + PI, 56, line, 2, true)
		for offset in [-1, 0, 1]:
			var mark := gate + Vector2(-side * (53 + offset * 13), 0)
			draw_polyline(PackedVector2Array([
				mark + Vector2(side * 5, -6), mark, mark + Vector2(side * 5, 6)
			]), line, 2.4, true)

	# Insets and rivets are on the wooden surround outside the collision plane.
	for x in range(36, int(size.x) - 26, 58):
		var accent := CORAL if (x - 36) % 174 == 0 else Color("#6ca997")
		for y in [-8.5, size.y + 8.5]:
			draw_line(Vector2(x, y), Vector2(x + 25, y), accent, 4.0, true)
	for y in range(36, int(size.y) - 26, 58):
		for x in [-8.5, size.x + 8.5]:
			draw_line(Vector2(x, y), Vector2(x, y + 25), Color("#6ca997"), 4.0, true)
	for corner in [Vector2(0, 0), Vector2(size.x, 0), Vector2(0, size.y), size]:
		draw_circle(corner, 9, INK, true, -1.0, true)
		draw_circle(corner, 5.5, CREAM, true, -1.0, true)
		draw_line(corner - Vector2(2, -2), corner + Vector2(2, -2), INK, 1.6, true)
	if ice:
		for cluster in [Vector2(175, 330), Vector2(440, 125), Vector2(1035, 600), Vector2(595, 655), Vector2(1100, 255)]:
			draw_polyline(PackedVector2Array([cluster, cluster + Vector2(32, -12),
				cluster + Vector2(45, -8), cluster + Vector2(95, -37)]), light, 3.0, true)
			draw_polyline(PackedVector2Array([cluster + Vector2(32, -12),
				cluster + Vector2(41, -29), cluster + Vector2(55, -36)]), light, 1.8, true)
