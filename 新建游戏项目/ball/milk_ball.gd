extends Node2D
## Visual shell of the player. All movement and collision dimensions belong to the court.

const INK := Color("#424b42")
const CREAM := Color("#fff1ce")
const PEACH := Color("#f29d80")
const TEAL := Color("#247567")
var _radius := 22.0
var _aim_direction := Vector2.ZERO
var _power := 0.0
var _charge := 0.0
var _cooldown := 0.0
var _kick := 0.0
var _kick_direction := Vector2.RIGHT
var _trail := PackedVector2Array()


func reset(spawn: Vector2, radius: float) -> void:
	position = spawn
	_radius = radius
	_trail.clear()
	_power = 0.0
	_charge = 0.0
	_cooldown = 0.0
	_aim_direction = Vector2.ZERO
	_kick = 0.0
	queue_redraw()


func set_aim(direction: Vector2, power: float, charge: float) -> void:
	if _aim_direction == direction and _power == power and _charge == charge:
		return
	_aim_direction = direction.normalized()
	_power = clampf(power, 0.0, 1.0)
	_charge = clampf(charge, 0.0, 1.0)
	queue_redraw()


func kick(direction: Vector2) -> void:
	_kick_direction = direction.normalized()
	_kick = 1.0
	queue_redraw()


func set_cooldown(remaining_ratio: float) -> void:
	_cooldown = clampf(remaining_ratio, 0.0, 1.0)
	queue_redraw()


func advance(center: Vector2, velocity: Vector2, delta: float) -> void:
	if center == position and is_zero_approx(_kick) and _trail.is_empty():
		return
	if velocity.length_squared() > 180.0 * 180.0:
		_trail.append(position)
		if _trail.size() > 7:
			_trail.remove_at(0)
	elif not _trail.is_empty():
		_trail.remove_at(0)
	position = center
	_kick = move_toward(_kick, 0.0, delta * 5.5)
	queue_redraw()


func _draw() -> void:
	for i in _trail.size():
		var fraction := float(i + 1) / 8.0
		draw_circle(_trail[i] - position, _radius * (0.15 + 0.55 * fraction),
			Color(1.0, 0.97, 0.76, 0.24 * fraction), true, -1.0, true)
	if _power > 0.0:
		_draw_arrow()
	var unit := _radius / 22.0
	draw_set_transform(Vector2(1, 5) * unit, 0.0, Vector2(1, 0.78) * unit)
	draw_circle(Vector2.ZERO, 22, Color("#335e584b"), true, -1.0, true)
	var axis := _aim_direction if _power > 0.0 else _kick_direction
	var compression := _power * 0.11 + _kick * 0.14
	var side := axis.orthogonal()
	var right := axis * axis.x * (1.0 - compression) + side * side.x * (1.0 + compression)
	var down := axis * axis.y * (1.0 - compression) + side * side.y * (1.0 + compression)
	var pose := Transform2D(right * unit, down * unit, Vector2.ZERO)
	if axis.is_zero_approx():
		pose = Transform2D(0.0, Vector2.ONE * unit, 0.0, Vector2.ZERO)
	draw_set_transform_matrix(pose)
	draw_circle(Vector2.ZERO, 22, INK, true, -1.0, true)
	draw_circle(Vector2.ZERO, 20.3, Color("#ebc590"), true, -1.0, true)
	draw_circle(Vector2(0, -1.8), 18.7, CREAM, true, -1.0, true)
	draw_arc(Vector2(0, -1), 16.6, 3.55, 4.64, 16, Color("#fffaf0"), 2.9, true)
	# A tiny curl, rosy cheeks and two ink eyes make 奶娃 identifiable in motion.
	draw_arc(Vector2(0, -12), 3.0, -2.45, 1.3, 13, Color("#c89767"), 1.8, true)
	for sign_x in [-1, 1]:
		var eye := Vector2(sign_x * 7.1, -0.5)
		draw_circle(eye, 2.7, INK, true, -1.0, true)
		draw_circle(eye + Vector2(-0.65, -0.9), 0.8, Color.WHITE, true, -1.0, true)
		draw_line(Vector2(sign_x * 10.8, 4.5), Vector2(sign_x * 13.4, 4.2), PEACH, 3.4, true)
	draw_arc(Vector2(0.0, 3.0), 3.6, 0.2, PI - 0.2, 16, INK, 1.8, true)
	draw_set_transform(Vector2.ZERO)
	if _cooldown > 0.0:
		draw_arc(Vector2.ZERO, _radius + 5.0, -PI * 0.5,
			-PI * 0.5 + TAU * _cooldown, 40, Color("#368878"), 2.5, true)
	if _charge > 0.0:
		draw_arc(Vector2.ZERO, _radius + 6.0, -PI * 0.5,
			-PI * 0.5 + TAU * _charge, 48, Color("#ffcb58"), 3.4, true)


func _draw_arrow() -> void:
	var reach := _radius + 24.0 + _power * 88.0
	var head := _aim_direction * reach
	var normal := _aim_direction.orthogonal()
	var accent := Color("#ed9759") if _charge >= 1.0 else TEAL
	draw_line(_aim_direction * _radius, head - _aim_direction * 7.0, CREAM, 8.0, true)
	draw_line(_aim_direction * _radius, head - _aim_direction * 7.0, accent, 4.4, true)
	var shoulder := head - _aim_direction * 16.0
	var arrow := PackedVector2Array([head, shoulder + normal * 7.0, shoulder - normal * 7.0])
	draw_colored_polygon(arrow, accent)
	draw_polyline(PackedVector2Array([arrow[1], head, arrow[2]]), CREAM, 2.0, true)
