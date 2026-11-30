extends Control
## Each lit position is one player counted by the server's current mode queue.

const GOLD := Color("#ffe1a2")
const MINT := Color("#77edd4")
const RAIL := Color("#50838b")
var _count := 0
var _capacity := 6
var _phase := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0, 162)
	visibility_changed.connect(func(): set_process(is_visible_in_tree()))

func configure(count: int, capacity: int) -> void:
	_capacity = maxi(1, capacity)
	_count = clampi(count, 0, _capacity)
	queue_redraw()

func _process(delta: float) -> void:
	_phase = fmod(_phase + delta, 3.0)
	queue_redraw()

func _draw() -> void:
	var centre := Vector2(size.x * 0.5, size.y * 1.07)
	var radius := minf(141.0, size.x * 0.38)
	var start := -PI * 0.91
	var end := -PI * 0.09
	draw_arc(centre, radius, start, end, 80, RAIL, 1.4, true)
	draw_arc(centre, radius - 9.0, start, end, 80, Color("#345761"), 1.0, true)
	for tick in range(41):
		var ray := Vector2.from_angle(lerpf(start, end, tick / 40.0))
		var length := 6.0 if tick % 5 == 0 else 2.0
		draw_line(centre + ray * (radius + 5), centre + ray * (radius + 5 + length), RAIL, 1, true)
	for i in range(_capacity):
		var angle := lerpf(start, end, (i + 0.5) / _capacity)
		var point := centre + Vector2.from_angle(angle) * radius
		var filled := i < _count
		var ink := MINT if filled else RAIL
		if filled:
			draw_circle(point, 16.0 + 1.8 * sin(_phase * TAU / 3.0), Color("#79ffdc19"), true, -1, true)
		draw_circle(point, 9.0, Color("#102a36"), true, -1, true)
		draw_arc(point, 9.0, 0.0, TAU, 28, ink, 1.3, true)
		if filled:
			draw_colored_polygon(PackedVector2Array([point + Vector2(0,-6), point + Vector2(4,0),
					point + Vector2(0,6), point + Vector2(-4,0)]), GOLD if i == 0 else MINT)
