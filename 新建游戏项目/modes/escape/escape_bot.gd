extends RefCounted
const RailContact := preload("res://arena/sweep_contact.gd")
## A public ring forecast and objects inside this seat's own view are its only observations.
signal aim_changed(direction: Vector2, power: float, charge: float)
signal released(direction: Vector2, power: float, charge: float)

const PRESETS := [preload("res://bots/easy.tres"), preload("res://bots/normal.tres"), preload("res://bots/hard.tres")]
var last_decision := ""
var profile: Resource
var _mode: RefCounted
var _tuning: Resource
var _seat: int
var _level: int
var _rng := RandomNumberGenerator.new()
var _wait := 0.0
var _pull := -1.0
var _target := Vector2.ZERO
var _power := 0.0
var _error := 0.0
var _generation := 0
var _drop := Vector2.INF
var _bank := Vector2.INF

func configure(seat: int, difficulty: int, seed_value: int, tuning: Resource, mode: RefCounted) -> void:
	_seat = seat
	_level = clampi(difficulty, 0, 2)
	profile = PRESETS[_level]
	_rng.seed = seed_value + seat * 7919
	_tuning = tuning
	_mode = mode
	_wait = _delay()

func _delay() -> float:
	return profile.reaction_seconds * _rng.randf_range(0.8, 1.35)

func step(delta: float, court: Node2D, can_launch: bool, _combo: int, visible_size: Vector2) -> void:
	if _generation != int(_mode.respawns[_seat]):
		_generation = _mode.respawns[_seat]
		_cancel()
		_wait = _delay()
	if not can_launch or not _mode.can_play(_seat):
		_cancel()
		_wait = maxf(0.0, _wait - delta)
		return
	var pos: Vector2 = court.position_of(_seat)
	var view := Rect2(pos - visible_size * 0.5, visible_size)
	if _pull >= 0.0:
		_pull += delta
		var direction := pos.direction_to(_target).rotated(_error)
		var fraction := minf(1.0, _pull / float(profile.pull_seconds))
		aim_changed.emit(direction, fraction * _power, 0.0)
		if fraction < 1.0:
			return
		var available := _target_available(court, view)
		if _level > 0 and not _bank.is_finite():
			_power = minf(_power, _safe_power(court, pos, direction))
		_cancel()
		if available and not direction.is_zero_approx():
			released.emit(direction, _power, 0.0)
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = _delay()
	_plan(court, pos, view)
	if last_decision != "glide":
		_error = deg_to_rad(float(profile.error_degrees)) * _rng.randf_range(-1.0, 1.0)
		_pull = 0.0

func _cancel() -> void:
	if _pull >= 0.0:
		_pull = -1.0
		aim_changed.emit(Vector2.ZERO, 0.0, 0.0)

func _target_available(court: Node2D, view: Rect2) -> bool:
	if _bank.is_finite() and (not view.has_point(_bank) or not court.drum_positions.has(_bank)):
		return false
	if not _drop.is_finite():
		return true
	if view.has_point(_drop):
		for item in court.pickups.drops:
			if item.position == _drop:
				return true
	return false

func _plan(court: Node2D, pos: Vector2, view: Rect2) -> void:
	var center: Vector2 = _mode.center
	var velocity: Vector2 = court.velocity_of(_seat)
	var horizon := [0.0, 0.95, 1.45][_level] as float
	var radius: float = _mode.radius_at(_mode.elapsed + horizon)
	var speed := velocity.length()
	var drift_time := minf(horizon, speed / float(_tuning.floor_drag))
	var drift := velocity.normalized() * (speed * drift_time - 0.5 * float(_tuning.floor_drag) * drift_time * drift_time)
	var projected := pos + drift
	var margin := minf(radius * 0.35, court.radius_of(_seat) * (1.0 + 0.45 * _level))
	var risk := pos.distance_to(center) > radius - margin or projected.distance_to(center) > radius - margin
	_drop = Vector2.INF
	_bank = Vector2.INF
	if risk:
		last_decision = "return"
		var safe := center
		if _level == 2:
			# Try both flanks when the straight return is blocked by other balls.
			var offset := pos.direction_to(center).orthogonal() * minf(120.0, radius * 0.29)
			var best := -INF
			for point: Vector2 in [center, center + offset, center - offset]:
				var value := _lane_clearance(court, view, pos, point) - point.distance_to(center) * 0.20
				if value > best:
					best = value
					safe = point
		_take(court, pos, safe, pos.distance_to(safe) * (1.14 if _level == 0 else 0.91))
		if _level > 0:
			_try_bank(court, view, pos, safe)
		return
	if _level > 0 and speed > 120.0 and projected.distance_to(center) < radius * 0.62:
		last_decision = "glide"
		return
	# A push is attractive only from the inner side of an opponent, facing outward.
	var enemy := Vector2.INF
	var best_value := -INF
	for seat in court.seat_count():
		if seat == _seat or not court.is_seat_active(seat) or not _mode.can_play(seat):
			continue
		var other: Vector2 = court.position_of(seat)
		if not view.has_point(other):
			continue
		var away := center.direction_to(other)
		var outward := pos.direction_to(other).dot(away)
		var distance := pos.distance_to(other)
		if _level > 0 and (outward < 0.4 or court.protection_of(seat) > 0.0):
			continue
		var value := outward * 75.0 - distance
		if _level == 2:
			value += other.distance_to(center) * 0.75
			other += Vector2(court.velocity_of(seat)) * minf(distance / 1100.0, 0.22)
		if value > best_value and distance < minf(345.0, radius * 1.05) and other.distance_to(center) <= radius:
			enemy = other
			best_value = value
	if _level > 0 and (_level == 1 or not enemy.is_finite()):
		for item in court.pickups.drops:
			if view.has_point(item.position) and center.distance_to(item.position) < radius - margin * 1.5:
				if not _drop.is_finite() or pos.distance_squared_to(item.position) < pos.distance_squared_to(_drop):
					_drop = item.position
		if _drop.is_finite():
			last_decision = "pickup"
			_take(court, pos, _drop, pos.distance_to(_drop) + 20.0)
			return
	if enemy.is_finite():
		last_decision = "push"
		_take(court, pos, enemy, pos.distance_to(enemy) * (1.22 if _level > 0 else 1.38) + 8.0)
		return
	last_decision = "patrol"
	var patrol := center + Vector2.from_angle(_rng.randf_range(-PI, PI)) * radius * _rng.randf_range(0.18, 0.63)
	_take(court, pos, patrol, pos.distance_to(patrol))

func _take(court: Node2D, pos: Vector2, point: Vector2, travel: float) -> void:
	_target = point
	if not court.geometry.rectangular:
		var contact := RailContact.new()
		contact.reset(1.0)
		court.geometry.sweep(contact, pos, point - pos, court.radius_of(_seat), _seat)
		if contact.kind == RailContact.Kind.WALL:
			_target = pos.lerp(point, contact.time * 0.90)
			travel = minf(travel, pos.distance_to(_target))
	if pos.distance_squared_to(point) < 0.01:
		_target += Vector2.from_angle(_rng.randf_range(-PI, PI)) * 2.0
	var required := sqrt(2.0 * float(_tuning.floor_drag) * maxf(1.0, travel))
	_power = clampf(required / (float(_tuning.max_speed) * float(court.launch_multiplier_of(_seat))), 0.06, 1.0)

func _safe_power(court: Node2D, origin: Vector2, direction: Vector2) -> float:
	# Reserve enough braking distance even if the intended opponent moves away during the pull.
	var reach: float = _mode.radius_at(_mode.elapsed + float(_tuning.cooldown_seconds))
	reach = maxf(reach * 0.65, reach - court.radius_of(_seat) * (1.0 if _level == 1 else 1.6))
	var offset: Vector2 = origin - Vector2(_mode.center)
	var radial := offset.dot(direction)
	var discriminant := radial * radial + reach * reach - offset.length_squared()
	if discriminant <= 0 or (offset.length() > reach and radial >= 0):
		return 0.06
	var travel := maxf(1.0, (-radial + sqrt(discriminant)) * 0.88)
	var speed := sqrt(2.0 * float(_tuning.floor_drag) * travel)
	return clampf(speed / (float(_tuning.max_speed) * float(court.launch_multiplier_of(_seat))), 0.06, 1.0)

func _lane_clearance(court: Node2D, view: Rect2, start: Vector2, end: Vector2) -> float:
	var clearance := 48.0
	for seat in court.seat_count():
		if seat == _seat or not court.is_seat_active(seat):
			continue
		var other: Vector2 = court.position_of(seat)
		if view.has_point(other):
			var near := Geometry2D.get_closest_point_to_segment(other, start, end)
			clearance = minf(clearance, other.distance_to(near) - court.radius_of(seat) - court.radius_of(_seat))
	return clearance

func _try_bank(court: Node2D, view: Rect2, origin: Vector2, target: Vector2) -> void:
	if origin.distance_squared_to(target) < 1.0:
		return
	var normal_reach: float = court.drum_radius + court.radius_of(_seat)
	for drum: Vector2 in court.drum_positions:
		if not view.has_point(drum):
			continue
		var closest := Geometry2D.get_closest_point_to_segment(drum, origin, target)
		if closest.distance_to(drum) >= normal_reach:
			continue
		var shortest := INF
		# Compare glancing hits on the visible near side. A disappearing bumper is
		# rechecked at release; actual collision and consumption belong to the court.
		for sample in 15:
			var normal := drum.direction_to(origin).rotated((sample - 7) * PI / 19.0)
			var point := drum + normal * normal_reach
			var direction := origin.direction_to(point)
			if direction.dot(normal) >= -0.02:
				continue
			var outgoing := direction.bounce(normal)
			var distance := maxf(0.0, (target - point).dot(outgoing))
			var miss := target.distance_to(point + outgoing * distance)
			if distance < 20.0 or miss >= shortest or miss > _mode.radius * 0.45:
				continue
			shortest = miss
			_bank = drum
			last_decision = "bank"
			_take(court, origin, point, origin.distance_to(point) + distance / pow(float(_tuning.bounce_retention), 2.0))
		return
