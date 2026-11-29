extends Node2D
## Visual shell of the player. All movement and collision dimensions belong to the court.

const FROG: Texture2D = preload("res://cosmetics/milk_frog/portrait.tres")
const CREAM := Color("#fff1ce")
const SEAT_COLORS := [Color("#17695f"), Color("#bd5150"), Color("#356da4"),
	Color("#8360a8"), Color("#9b692a"), Color("#347a47"), Color("#ac537d")]
static var _badge_font := SystemFont.new()
var seat := 0
var online_seat := -1
var identity_color := Color.TRANSPARENT
var protection := 0.0
var _radius := 22.0
var _aim_direction := Vector2.ZERO
var _power := 0.0
var _charge := 0.0
var _cooldown := 0.0
var _kick := 0.0
var _kick_direction := Vector2.RIGHT
var _trail := PackedVector2Array()


func reset(spawn: Vector2, radius: float) -> void:
	if _badge_font.font_names.is_empty():
		_badge_font.font_names = PackedStringArray(["Microsoft YaHei UI", "PingFang SC", "Noto Sans CJK SC", "Droid Sans Fallback"])
		_badge_font.font_weight = 700
	z_index = 2 if _mine() else 1
	position = spawn
	_radius = radius
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_trail.clear()
	_power = 0.0
	_charge = 0.0
	_cooldown = 0.0
	_aim_direction = Vector2.ZERO
	_kick = 0.0
	protection = 0.0
	queue_redraw()


func set_radius(value: float) -> void:
	if is_equal_approx(_radius, value):
		return
	_radius = value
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
	var tint := _tint()
	for i in _trail.size():
		var fraction := float(i + 1) / 8.0
		draw_circle(_trail[i] - position, _radius * (0.13 + 0.51 * fraction),
			Color(tint, 0.29 * fraction), true, -1.0, true)
	if _power > 0.0:
		_draw_arrow()
	draw_set_transform(Vector2(0.03, 0.67) * _radius, 0.0, Vector2(0.78, 0.24))
	draw_circle(Vector2.ZERO, _radius, Color("#335e5859"), true, -1.0, true)
	var axis := _aim_direction if _power > 0.0 else _kick_direction
	var compression := _power * 0.11 + _kick * 0.14
	var side := axis.orthogonal()
	var right := axis * axis.x * (1.0 - compression) + side * side.x * (1.0 + compression)
	var down := axis * axis.y * (1.0 - compression) + side * side.y * (1.0 + compression)
	var pose := Transform2D(right, down, Vector2.ZERO)
	draw_set_transform_matrix(Transform2D.IDENTITY if axis.is_zero_approx() else pose)
	var native_size := FROG.get_size()
	var body_size := native_size * (2.04 * _radius / maxf(native_size.x, native_size.y))
	draw_texture_rect(FROG, Rect2(-body_size * 0.5, body_size), false)
	draw_set_transform(Vector2.ZERO)
	var badge := Vector2(_radius * 0.65, -_radius * 0.68)
	draw_circle(badge, 10.5, CREAM, true, -1.0, true)
	draw_circle(badge, 8.9, tint, true, -1.0, true)
	var marker := "我" if _mine() else str(seat + 1 if online_seat >= 0 else seat)
	draw_string(_badge_font, badge + Vector2(-9, 4.5), marker,
			HORIZONTAL_ALIGNMENT_CENTER, 18, 12, Color.WHITE)
	if _cooldown > 0.0:
		draw_arc(Vector2.ZERO, _radius + 5.0, -PI * 0.5,
			-PI * 0.5 + TAU * _cooldown, 40, Color("#368878"), 2.5, true)
	if _charge > 0.0:
		draw_arc(Vector2.ZERO, _radius + 6.0, -PI * 0.5,
			-PI * 0.5 + TAU * _charge, 48, Color("#ffcb58"), 3.4, true)
	if protection > 0.0:
		draw_arc(Vector2.ZERO, _radius + 9.0, 0.0, TAU, 48, Color("#1b596e"), 5.0, true)
		draw_arc(Vector2.ZERO, _radius + 9.0, 0.0, TAU, 48, Color("#bcffff"), 2.8, true)


func _draw_arrow() -> void:
	var reach := _radius + 24.0 + _power * (88.0 if _mine() else 38.0)
	var head := _aim_direction * reach
	var normal := _aim_direction.orthogonal()
	var accent := Color("#ed9759") if _charge >= 1.0 else _tint()
	draw_line(_aim_direction * _radius, head - _aim_direction * 7.0, CREAM, 8.0, true)
	draw_line(_aim_direction * _radius, head - _aim_direction * 7.0, accent, 4.4, true)
	var shoulder := head - _aim_direction * 16.0
	var arrow := PackedVector2Array([head, shoulder + normal * 7.0, shoulder - normal * 7.0])
	draw_colored_polygon(arrow, accent)
	draw_polyline(PackedVector2Array([arrow[1], head, arrow[2]]), CREAM, 2.0, true)


static func seat_color(id: int) -> Color:
	return SEAT_COLORS[posmod(id, SEAT_COLORS.size())]

func _mine() -> bool:
	return seat == maxi(0, online_seat)

func _tint() -> Color:
	return identity_color if identity_color.a > 0.0 else seat_color(seat)
