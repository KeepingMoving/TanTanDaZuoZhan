extends Panel
## Enamel faces for the live scoreboard. Geometry follows the actual touch-sized control.
const BODY := Color("#153b48ee")
const RIM := Color("#a5c6b9")
const IVORY := Color("#fff6da")
const GOLD := Color("#ffd274")
const MINT := Color("#88ead2")
const BLUE := Color("#86dcff")
const PINK := Color("#ffabc8")
static var _bolt := PackedVector2Array([
	Vector2(2, -6), Vector2(-4, 1), Vector2(0, 1),
	Vector2(-2, 6), Vector2(5, -1), Vector2(1, -1)])
static var _spark := PackedVector2Array([
	Vector2(0, -6), Vector2(2, -2), Vector2(6, 0), Vector2(2, 2),
	Vector2(0, 6), Vector2(-2, 2), Vector2(-6, 0), Vector2(-2, -2)])

var kind: String
var accent := GOLD
var seconds := 0

func build(role: String, radius := 14) -> void:
	kind = role
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := StyleBoxFlat.new()
	face.bg_color = BODY
	face.border_color = RIM
	face.set_border_width_all(1)
	face.set_corner_radius_all(radius)
	face.shadow_color = Color("#10263e4d")
	face.shadow_size = 3
	face.shadow_offset = Vector2(0, 2)
	add_theme_stylebox_override("panel", face)

func update_dial(value: int, color: Color) -> void:
	if seconds == value and accent == color:
		return
	seconds = value
	accent = color
	queue_redraw()

func _draw() -> void:
	match kind:
		"pause":
			var mid := size * 0.5
			if seconds == 0:
				for side in [-3.2, 3.2]:
					draw_line(mid + Vector2(side,-5), mid + Vector2(side,5), IVORY, 3.0, true)
			else:
				for y: float in [-4.5, 0.0, 4.5]:
					draw_line(mid + Vector2(-5,y), mid + Vector2(5,y), IVORY, 1.8, true)
		"player":
			var center := Vector2(size.y * 0.47, size.y * 0.5)
			draw_circle(center, size.y * 0.34, Color("#102e38"), true, -1, true)
			draw_arc(center, size.y * 0.34, 0, TAU, 48, accent, 2.0, true)
			draw_arc(center, size.y * 0.39, PI * 0.91, PI * 1.48, 15, Color("#eff3d66b"), 1.0, true)
		"timer":
			var center := Vector2(size.y * 0.43, size.y * 0.5)
			var radius := minf(size.y * 0.25, 15.0)
			draw_circle(center, radius, Color("#0b2c38"), true, -1, true)
			draw_arc(center, radius, 0, TAU, 40, Color("#71969d"), 1.5, true)
			var hand := Vector2.UP.rotated((seconds % 60) * TAU / 60.0)
			for i in 4:
				var tick := Vector2.UP.rotated(i * PI * 0.5)
				draw_line(center + tick * (radius - 4), center + tick * (radius - 2), RIM, 1.4, true)
			draw_line(center, center + hand * (radius - 4), accent, 2.0, true)
			draw_circle(center, 2.2, accent, true, -1, true)
		"count":
			var mid := size * 0.5
			var radius := minf(mid.x, mid.y) - 5
			draw_arc(mid, radius, 0, TAU, 64, Color("#698688"), 1.6, true)
			for i in 3:
				var angle := -PI * 0.5 + i * TAU / 3.0 + 0.04
				var color := accent if i < clampi(seconds, 0, 3) else Color("#688687")
				draw_arc(mid, radius, angle, angle + TAU / 3.0 - 0.1, 20, color, 3.6, true)
		"grow", "speed", "notice", "combo":
			var center := Vector2(16, size.y * 0.5)
			draw_circle(center, 9, accent.darkened(0.65), true, -1, true)
			draw_set_transform(center)
			match kind:
				"grow":
					for sign_dir: float in [-1.0, 1.0]:
						var tip := Vector2(4.6, -4.6) * sign_dir
						draw_line(Vector2(0.8, -0.8) * sign_dir, tip, accent, 1.8, true)
						draw_polyline(PackedVector2Array([tip + Vector2(-3.6, 0) * sign_dir, tip, tip + Vector2(0, 3.6) * sign_dir]), accent, 1.8, true)
				"speed":
					draw_colored_polygon(_bolt, accent)
				"notice":
					draw_polyline(PackedVector2Array([Vector2(-4, 0), Vector2(-1, 3), Vector2(5, -3)]), accent, 1.8, true)
				"combo":
					draw_colored_polygon(_spark, accent)
