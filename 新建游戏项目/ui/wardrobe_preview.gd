extends Control
## Display the same ball and trail used on the court, with repeatable demo motions.

const Ball := preload("res://ball/milk_ball.gd")
const Catalog := preload("res://cosmetics/catalog.tres")
const STEP := 1.0 / 60.0
var ball := Ball.new()
var title_space := 0.0
var platform: Texture2D
var _skin := "milk_frog"
var _trail := "basic"
var _pose := "still"
var _age := 0.0
var _accumulator := 0.0
var _bounce_side := 0
var _glow := GradientTexture2D.new()
var _arrival: Tween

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
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var light := Gradient.new()
	light.offsets = PackedFloat32Array([0.0, 0.57, 1.0])
	light.colors = PackedColorArray([Color("#fffcdfdc"), Color("#fff5c59a"), Color("#fff2a600")])
	_glow.gradient = light
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	_glow.width = 192
	_glow.height = 192
	add_child(ball)
	resized.connect(_reset_motion)
	_reset_motion()

func outfit(skin: String, trail: String) -> void:
	if skin == _skin and trail == _trail:
		return
	_skin = skin
	_trail = trail
	ball.set_outfit(skin, trail)
	if is_visible_in_tree() and is_inside_tree():
		if _arrival:
			_arrival.kill()
		ball.modulate.a = 0.70
		ball.scale = Vector2.ONE * 0.93
		_arrival = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_arrival.tween_property(ball, "modulate:a", 1.0, 0.16)
		_arrival.tween_property(ball, "scale", Vector2.ONE, 0.23)
	_reset_motion()
	queue_redraw()

func motion(id: String) -> void:
	_pose = id
	_reset_motion()

func _display_radius() -> float:
	return minf(size.x * 0.25, maxf(0, size.y - title_space) * 0.32)

func _radius() -> float:
	return _display_radius() * 0.56 if _pose in ["roll", "bounce"] else _display_radius()

func _origin() -> Vector2:
	if platform:
		var lift := (_display_radius() - _radius()) * 0.91
		return Vector2(size.x * 0.5, title_space + (size.y - title_space) * 0.45 + lift)
	return Vector2(size.x * 0.50, title_space + (size.y - title_space) * 0.54)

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
	var span := size.x * (0.26 if platform else 0.30)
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
	if size.x < 1.0 or size.y <= title_space:
		return
	var tint: Color = Catalog.item(ball.skin_id).preview_color
	var center := _origin()
	var orbit := minf(size.x * 0.40, (size.y - title_space) * 0.48)
	var halo_center := center - Vector2(0, orbit * 0.08)
	if platform:
		halo_center.y = title_space + (size.y - title_space) * 0.42
	draw_texture_rect(_glow, Rect2(halo_center - Vector2.ONE * orbit * 1.45, Vector2.ONE * orbit * 2.9), false)
	draw_arc(halo_center, orbit, 0, TAU, 96, Color("#fffde07a"), 2, true)
	draw_arc(halo_center, orbit * 1.06, -0.81 * PI, 0.15 * PI, 64, Color("#ffffffaa"), 1.4, true)
	for offset: Vector2 in [Vector2(-0.91, -0.50), Vector2(0.90, -0.64), Vector2(1.10, 0.08)]:
		var spark := halo_center + orbit * offset
		var r := clampf(orbit * 0.052, 3.0, 8.0)
		var points := PackedVector2Array([spark + Vector2.UP * r, spark + Vector2(r * 0.22, -r * 0.23),
			spark + Vector2.RIGHT * r * 0.8, spark + Vector2(r * 0.22, r * 0.23), spark + Vector2.DOWN * r,
			spark + Vector2(-r * 0.22, r * 0.23), spark + Vector2.LEFT * r * 0.8, spark + Vector2(-r * 0.22, -r * 0.23)])
		draw_colored_polygon(points, Color("#fffcea"))
	var base := center + Vector2(0, _radius() * 0.93)
	var radius := minf(size.x * 0.36, orbit * 1.05)
	if platform:
		var stand_width := minf(size.x * 0.75, (size.y - base.y) * 5.6)
		var extent := platform.get_size() * (stand_width / platform.get_width())
		draw_set_transform(base + Vector2(0, extent.y * 0.43), 0.0, Vector2(1, 0.12))
		draw_circle(Vector2.ZERO, stand_width * 0.43, Color("#47342229"), true, -1, true)
		draw_set_transform(Vector2.ZERO)
		draw_texture_rect(platform, Rect2(base - Vector2(extent.x * 0.5, extent.y * 0.43), extent), false)
		return
	draw_set_transform(base + Vector2(0, 8), 0.0, Vector2(1, 0.16))
	draw_circle(Vector2.ZERO, radius, Color("#378f95"), true, -1, true)
	draw_set_transform(base + Vector2(0, 4), 0.0, Vector2(1, 0.16))
	draw_circle(Vector2.ZERO, radius, Color("#6de6d4"), true, -1, true)
	draw_set_transform(base, 0.0, Vector2(1, 0.16))
	draw_circle(Vector2.ZERO, radius, Color("#f4fff0"), true, -1, true)
	draw_circle(Vector2.ZERO, radius * 0.92, tint.lightened(0.20), true, -1, true)
	draw_set_transform(Vector2.ZERO)
