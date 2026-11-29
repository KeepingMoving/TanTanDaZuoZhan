extends Node2D
## One offline ball and a fixed drum bank. The match owns time, shots and scores.

signal drum_hit(drum_index: int)
signal item_collected(kind: StringName)
signal effects_changed(grow_seconds: int, speed_seconds: int)

const Surface = preload("res://arena/court_surface.gd")
const Drum = preload("res://arena/drum_token.gd")
const ToyBall = preload("res://ball/milk_ball.gd")
const Pickups = preload("res://items/pickup_field.gd")
const Tuning = preload("res://modes/drum/drum_tuning.gd")
const SEPARATION := 0.02
const RELEASE_GAP := 0.35
const MAX_CONTACTS_PER_STEP := 8

var court_size := Vector2(1480, 840)
var drum_positions := PackedVector2Array([
	Vector2(548, 420), Vector2(932, 420),
	Vector2(255, 195), Vector2(740, 155), Vector2(1225, 195),
	Vector2(255, 645), Vector2(740, 685), Vector2(1225, 645)
])
var ball_position := Vector2(740, 420)
var ball_velocity := Vector2.ZERO
var ball_radius: float
var drum_radius: float
var ice := false
var pickups := Pickups.new()
var grow_left := 0.0
var speed_left := 0.0
var mass_multiplier: float:
	get:
		return _config.grow_mass_scale if grow_left > 0.0 else 1.0

var _config: Tuning
var _base_drum_radius: float
var _ice_scale: float
var _floor_drag: float
var _ice_drag: float
var _restitution: float
var _touching := PackedByteArray()
var _surface := Surface.new()
var _drums: Array[Drum] = []
var _ball := ToyBall.new()


func configure(tuning: Resource) -> void:
	_config = tuning
	ball_radius = tuning.get(&"ball_radius")
	_base_drum_radius = tuning.get(&"drum_radius")
	_ice_scale = tuning.get(&"drum_ice_scale")
	_floor_drag = tuning.get(&"floor_drag")
	_ice_drag = tuning.get(&"ice_drag")
	_restitution = tuning.get(&"bounce_retention")
	if _surface.get_parent() == null:
		_surface.size = court_size
		add_child(_surface)
		for center in drum_positions:
			var drum := Drum.new()
			drum.position = center
			_drums.append(drum)
			add_child(drum)
		add_child(pickups)
		add_child(_ball)
	reset_court()


func reset_court(seed_value: int = -1) -> void:
	ball_position = court_size * 0.5
	ball_velocity = Vector2.ZERO
	grow_left = 0.0
	speed_left = 0.0
	ball_radius = _config.ball_radius
	_touching.resize(drum_positions.size())
	_touching.fill(0)
	set_ice(false)
	_ball.reset(ball_position, ball_radius)
	for drum in _drums:
		drum.reset()
	pickups.reset(_config, seed_value)
	pickups.spawn_near(ball_position, _can_spawn_pickup)
	effects_changed.emit(0, 0)


func set_ice(enabled: bool) -> void:
	ice = enabled
	drum_radius = _base_drum_radius * (_ice_scale if enabled else 1.0)
	_surface.set_ice(enabled)
	for drum in _drums:
		drum.set_radius(drum_radius)
	for index in drum_positions.size():
		var offset := ball_position - drum_positions[index]
		var clearance := ball_radius + drum_radius
		if offset.length_squared() <= clearance * clearance:
			var outward := offset.normalized() if not offset.is_zero_approx() else Vector2.UP
			ball_position = _separate_from_drum(drum_positions[index], outward, clearance)
			var contact_normal := (ball_position - drum_positions[index]).normalized()
			var inward_speed := ball_velocity.dot(contact_normal)
			if inward_speed < 0.0:
				ball_velocity -= inward_speed * contact_normal
			_touching[index] = 1
	_ball.position = ball_position


func launch(direction: Vector2, speed: float) -> void:
	if grow_left > 0.0:
		speed *= _config.grow_launch_scale
	if speed_left > 0.0:
		speed *= _config.speed_launch_scale
	ball_velocity = direction.normalized() * maxf(0.0, speed)
	_ball.kick(direction)


func set_aim(direction: Vector2, power: float, charge: float) -> void:
	_ball.set_aim(direction, power, charge)


func show_cooldown(remaining_ratio: float) -> void:
	_ball.set_cooldown(remaining_ratio)


func show_hit(drum_index: int, combo: int, points: int) -> void:
	if drum_index >= 0 and drum_index < _drums.size():
		_drums[drum_index].show_points(combo, points)


func step(delta: float) -> void:
	if delta <= 0.0:
		return
	_advance_effects(delta)
	pickups.advance(delta, ball_position, _can_spawn_pickup)
	if not ball_velocity.is_zero_approx():
		var drag := _ice_drag if ice else _floor_drag
		var speed := ball_velocity.length()
		var moving_time := minf(delta, speed / drag) if drag > 0.0 else delta
		# Integrate to the midpoint for exact free-slide stopping distance.
		ball_velocity = ball_velocity.move_toward(Vector2.ZERO, drag * moving_time * 0.5)
		_sweep(moving_time)
		ball_velocity = ball_velocity.move_toward(Vector2.ZERO, drag * moving_time * 0.5)
	else:
		var resting_touch := pickups.first_contact(ball_position, Vector2.ZERO, 0.0,
				ball_radius, _can_take_pickup)
		if resting_touch != null:
			_take_pickup(resting_touch.index)
	_ball.advance(ball_position, ball_velocity, delta)
	for drum in _drums:
		drum.advance(delta)


func _sweep(time_left: float) -> void:
	for iteration in MAX_CONTACTS_PER_STEP:
		var speed := ball_velocity.length()
		if time_left <= 0.0 or speed < 0.0001:
			return
		var direction := ball_velocity / speed
		var distance := speed * time_left
		var normal := Vector2.ZERO
		var drum_index := -1
		# Clip the segment against the four planes offset by the ball radius.
		for axis in 2:
			var component := direction[axis]
			if absf(component) < 0.00001:
				continue
			var limit := court_size[axis] - ball_radius if component > 0.0 else ball_radius
			var wall_distance := (limit - ball_position[axis]) / component
			if wall_distance >= -SEPARATION and wall_distance <= distance:
				distance = maxf(wall_distance, 0.0)
				normal = Vector2.ZERO
				normal[axis] = -signf(component)
		var clearance := ball_radius + drum_radius
		for index in drum_positions.size():
			var offset := ball_position - drum_positions[index]
			if offset.length_squared() > (clearance + RELEASE_GAP) ** 2:
				_touching[index] = 0
			var toward := -offset.dot(direction)
			if toward <= 0.0:
				continue
			var discriminant := toward * toward - (offset.length_squared() - clearance * clearance)
			if discriminant <= 0.00001:
				continue
			var contact_distance := toward - sqrt(discriminant)
			if contact_distance < -SEPARATION or contact_distance > distance:
				continue
			distance = maxf(0.0, contact_distance)
			drum_index = index
			normal = (offset + direction * distance).normalized()
		var pickup_touch := pickups.first_contact(ball_position, direction, distance,
				ball_radius, _can_take_pickup)
		if pickup_touch != null:
			ball_position += direction * pickup_touch.distance
			time_left -= pickup_touch.distance / speed
			_take_pickup(pickup_touch.index)
			continue # A new ball radius changes the rest of this step's sweep.
		ball_position += direction * distance
		if normal == Vector2.ZERO:
			return
		time_left -= distance / speed
		ball_position += normal * SEPARATION
		ball_velocity = ball_velocity.bounce(normal) * _restitution
		_ball.kick(normal)
		if drum_index >= 0 and _touching[drum_index] == 0:
			_touching[drum_index] = 1
			_drums[drum_index].strike()
			drum_hit.emit(drum_index)


func _advance_effects(delta: float) -> void:
	if grow_left <= 0.0 and speed_left <= 0.0:
		return
	var previous_grow := ceili(grow_left)
	var previous_speed := ceili(speed_left)
	grow_left = snappedf(maxf(0.0, grow_left - delta), 0.0000001)
	speed_left = snappedf(maxf(0.0, speed_left - delta), 0.0000001)
	if previous_grow > 0 and grow_left <= 0.0:
		ball_radius = _config.ball_radius
		_ball.set_radius(ball_radius)
	if previous_grow != ceili(grow_left) or previous_speed != ceili(speed_left):
		effects_changed.emit(ceili(grow_left), ceili(speed_left))


func _can_spawn_pickup(point: Vector2) -> bool:
	if point.distance_to(ball_position) <= ball_radius + Pickups.RADIUS:
		return false
	# Leave space for drum expansion so existing drops survive the phase change.
	return _fits(point, Pickups.RADIUS + 5.0, _base_drum_radius * _ice_scale)


func _can_take_pickup(kind: StringName, point: Vector2) -> bool:
	return kind != Pickups.GROW or grow_left > 0.0 or _fits(point,
			_config.ball_radius * _config.grow_size_scale + SEPARATION, drum_radius)


func _fits(point: Vector2, radius: float, obstacle_radius: float) -> bool:
	if point.x < radius or point.y < radius or point.x > court_size.x - radius or point.y > court_size.y - radius:
		return false
	for center in drum_positions:
		if point.distance_squared_to(center) < (radius + obstacle_radius) ** 2:
			return false
	return true


func _separate_from_drum(center: Vector2, outward: Vector2, clearance: float) -> Vector2:
	# When a large ball is caught between an expanding drum and a wall,
	# choose the nearest legal side instead of pushing it beyond the rail.
	var offset := outward * (clearance + SEPARATION)
	var preferred := center + offset
	if _fits(preferred, ball_radius, drum_radius):
		return preferred
	for turn in range(1, 33):
		for side in [-1.0, 1.0]:
			var candidate := center + offset.rotated(float(side) * turn * PI / 32.0)
			if _fits(candidate, ball_radius, drum_radius):
				return candidate
	return ball_position


func _take_pickup(index: int) -> void:
	var kind := pickups.take(index)
	if kind == Pickups.GROW:
		grow_left = _config.effect_duration
		ball_radius = _config.ball_radius * _config.grow_size_scale
		_ball.set_radius(ball_radius)
	else:
		speed_left = _config.effect_duration
	item_collected.emit(kind)
	effects_changed.emit(ceili(grow_left), ceili(speed_left))
