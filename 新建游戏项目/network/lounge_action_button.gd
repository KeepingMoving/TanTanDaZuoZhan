extends Button
## Small enamel pictograms for the room's main actions. The Button owns focus and input.

const MARKS := ["create", "open_join", "join", "start", "ready", "queue"]

func _draw() -> void:
	if str(name) not in MARKS:
		return
	var font := get_theme_font("font")
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size")).x
	var gutter := (size.x - text_width) * 0.5
	if gutter < 43.0:
		return
	var ink := get_theme_color("font_disabled_color" if disabled else "font_color")
	var center := Vector2(minf(27.0, gutter * 0.52), size.y * 0.5)
	draw_circle(center, 12, Color(ink, 0.10), true, -1, true)
	draw_arc(center, 12, 0, TAU, 40, Color(ink, 0.34), 1, true)
	draw_set_transform(center)
	match str(name):
		"create":
			draw_line(Vector2(-5, 0), Vector2(5, 0), ink, 2, true)
			draw_line(Vector2(0, -5), Vector2(0, 5), ink, 2, true)
		"start":
			draw_colored_polygon(PackedVector2Array([Vector2(-3,-6), Vector2(6,0), Vector2(-3,6)]), ink)
		"ready":
			draw_polyline(PackedVector2Array([Vector2(-6,0), Vector2(-1,4), Vector2(6,-4)]), ink, 2, true)
		"queue":
			draw_colored_polygon(PackedVector2Array([Vector2(2,-8), Vector2(-6,1), Vector2(-1,1),
					Vector2(-3,8), Vector2(6,-2), Vector2(1,-2)]), ink)
		"join", "open_join":
			draw_polyline(PackedVector2Array([Vector2(0,-6),Vector2(5,-6),Vector2(5,6),Vector2(0,6)]), ink, 1.5, true)
			draw_line(Vector2(-7,0), Vector2(1,0), ink, 1.5, true)
			draw_polyline(PackedVector2Array([Vector2(-2,-3),Vector2(1,0),Vector2(-2,3)]), ink, 1.5, true)
