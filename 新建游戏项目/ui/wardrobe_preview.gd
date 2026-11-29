extends Control
## Display the same ball and trail used on the court, with repeatable demo motions.

const Ball := preload("res://ball/milk_ball.gd")
const BACKDROPS := {"milk_frog": Color("#c5e6d7"), "chubby": Color("#f2d4d6"),
		"bean_bun": Color("#f1dfbd")}
const INK := Color("#264a42")
const STEP := 1.0 / 60.0
var ball := Ball.new()
var _skin := "milk_frog"
var _trail := "basic"
var _pose := "still"
var _age := 0.0
var _accumulator := 0.0
var _bounce_side := 0
var _back := StyleBoxFlat.new()

class TrailIcon extends Control:
	var stars := false

	func _draw() -> void:
		var center := size * 0.5
		var scale_factor := minf(size.x, size.y) / 36.0
		draw_set_transform(center, -0.25, Vector2.ONE * scale_factor)
		if stars:
			for point: Vector2 in [Vector2(-12, 5), Vector2(-4, 2), Vector2(7, -2)]:
				var radius := 2.5 + (point.x + 12.0) * 0.25
				var poly := PackedVector2Array()
				for corner in 10:
					var direction := Vector2.from_angle(-PI * 0.5 + corner * PI / 5.0)
					poly.append(point + direction * (radius if corner % 2 == 0 else radius * 0.48))
				draw_colored_polygon(poly, Color("#b88028"))
		else:
			for i in 5:
				draw_circle(Vector2(-13 + i * 6, 2 - i), 1.7 + 0.65 * i,
						Color("#4c8c80").lerp(Color("#b6d6c6"), (4 - i) * 0.18), true, -1.0, true)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.set_corner_radius_all(19)
	add_child(ball)
	ball.show_badge = false
	resized.connect(_reset_motion)
	_reset_motion()

func outfit(skin: String, trail: String) -> void:
	if skin == _skin and trail == _trail:
		return
	_skin = skin
	_trail = trail
	ball.set_outfit(skin, trail)
	_reset_motion()
	queue_redraw()

func motion(id: String) -> void:
	_pose = id
	_reset_motion()

func _radius() -> float:
	var display_radius := minf(size.x * 0.18, size.y * 0.245)
	return display_radius * 0.65 if _pose in ["roll", "bounce"] else display_radius

func _origin() -> Vector2:
	return Vector2(size.x * 0.50, size.y * 0.61)

func _reset_motion() -> void:
	_age = 0.0
	_accumulator = 0.0
	_bounce_side = 0
	if ball.is_inside_tree():
		ball.reset(_origin(), _radius())
		if _pose == "aim":
			ball.set_aim(Vector2(0.94, -0.28), 0.75, 0.0)
	queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree() or _pose == "still":
		return
	_accumulator += minf(delta, 0.10)
	while _accumulator >= STEP:
		_accumulator -= STEP
		_sample_motion()

func _sample_motion() -> void:
	_age += STEP
	var point := _origin()
	var span := size.x * 0.30
	match _pose:
		"roll":
			point.x += span * sin(_age * 4.1)
		"aim":
			var power := clampf(0.64 + 0.5 * sin(_age * 2.0), 0.20, 1.0)
			ball.set_aim(Vector2(0.94, -0.28), power, 1.0 if power >= 0.99 else 0.0)
		"bounce":
			var t := fmod(_age * 0.90 + 0.5, 2.0)
			var x := t if t < 1.0 else 2.0 - t
			point.x += span * (2.0 * x - 1.0)
			point.y -= _radius() * 0.38 * sin(x * PI)
			var side := floori(_age * 0.90 + 0.5)
			if side != _bounce_side:
				ball.kick(Vector2.RIGHT)
				_bounce_side = side
	ball.advance(point, (point - ball.position) / STEP, STEP)

func _draw() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	var tint: Color = BACKDROPS.get(_skin, BACKDROPS.milk_frog)
	_back.bg_color = tint
	draw_style_box(_back, Rect2(Vector2.ZERO, size))
	var r := _radius()
	var base := _origin() + Vector2(0, r * 0.84)
	var platform_width := minf(size.x * 0.37, r * 2.0)
	var surface := tint.lightened(0.25)
	draw_set_transform(base + Vector2(0, r * 0.09), 0.0, Vector2(1, 0.17))
	draw_circle(Vector2.ZERO, platform_width, tint.darkened(0.17), true, -1.0, true)
	draw_set_transform(base, 0.0, Vector2(1, 0.17))
	draw_circle(Vector2.ZERO, platform_width, surface, true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	# Floor markings echo the lines on the arena. The marks also reveal travel distance.
	for i in 9:
		var x := size.x * (0.30 + i * 0.05)
		var y := size.y * 0.925
		draw_line(Vector2(x, y), Vector2(x, y - (7 if i % 4 == 0 else 3)), Color(INK, 0.24), 1.5)
