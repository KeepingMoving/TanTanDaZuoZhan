extends Node2D
## One offline ball and a fixed drum bank. The match owns time, shots and scores.

signal drum_hit(drum_index: int)

const Surface = preload("res://arena/court_surface.gd")
const Drum = preload("res://arena/drum_token.gd")
const ToyBall = preload("res://ball/milk_ball.gd")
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
		add_child(_ball)
	reset_court()


func reset_court() -> void:
	ball_position = court_size * 0.5
	ball_velocity = Vector2.ZERO
	_touching.resize(drum_positions.size())
	_touching.fill(0)
	set_ice(false)
	_ball.reset(ball_position, ball_radius)
	for drum in _drums:
		drum.reset()


func set_ice(enabled: bool) -> void:
	ice = enabled
	drum_radius = _base_drum_radius * (_ice_scale if enabled else 1.0)
	_surface.set_ice(enabled)
	for drum in _drums:
		drum.set_radius(drum_radius)
	# The layout leaves clearance even at maximum radius, so a radial
	# separation cannot push the ball into another drum or through a wall.
	for index in drum_positions.size():
		var offset := ball_position - drum_positions[index]
		var clearance := ball_radius + drum_radius
		if offset.length_squared() <= clearance * clearance:
			var outward := offset.normalized() if not offset.is_zero_approx() else Vector2.UP
			ball_position = drum_positions[index] + outward * (clearance + SEPARATION)
			var inward_speed := ball_velocity.dot(outward)
			if inward_speed < 0.0:
				ball_velocity -= inward_speed * outward
			_touching[index] = 1
	_ball.position = ball_position


func launch(direction: Vector2, speed: float) -> void:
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
	if not ball_velocity.is_zero_approx():
		var drag := _ice_drag if ice else _floor_drag
		var speed := ball_velocity.length()
		var moving_time := minf(delta, speed / drag) if drag > 0.0 else delta
		# Integrate to the midpoint for exact free-slide stopping distance.
		ball_velocity = ball_velocity.move_toward(Vector2.ZERO, drag * moving_time * 0.5)
		_sweep(moving_time)
		ball_velocity = ball_velocity.move_toward(Vector2.ZERO, drag * moving_time * 0.5)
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
