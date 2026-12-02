extends RefCounted
## Short, contact-limited visual motion. Game rules always use host snapshots.
const Court := preload("res://arena/drum_court.gd")
const Contact := preload("res://arena/sweep_contact.gd")
const Tuning := preload("res://modes/drum/drum_tuning.gd")
const SAMPLE_HORIZON := 0.30
const MAX_SAMPLE_LEAD := 0.16
const ACK_TIMEOUT := 0.45
const CORRECTION_RATE := 14.0

var active := false
var _pending_seq := 0
var _launches_before := 0
var _age := 0.0
var _sample_lead := 0.0
var _sample_tick := -1
var _origin := Vector2.ZERO
var _velocity := Vector2.ZERO
var _drag := 0.0
var _offset := Vector2.ZERO
var _contact := Contact.new()
var _rebound_origin := Vector2.ZERO
var _rebound_velocity := Vector2.ZERO
var _next_contact := Contact.new()

func clear() -> void:
	active = false
	_pending_seq = 0
	_sample_lead = 0.0
	_sample_tick = -1

func release(court: Court, seat: int, frame: Dictionary, tuning: Tuning,
		seq: int, direction: Vector2, power: float, charge: float) -> void:
	var mine: Dictionary = frame.seats[seat]
	active = true
	_pending_seq = seq
	_sample_lead = 0.0
	_sample_tick = int(frame.tick)
	_launches_before = mine.launches
	var speed := tuning.shot_speed(power, charge) * tuning.launch_scale(mine.grow > 0.0, mine.speed > 0.0)
	_rebase(court, seat, frame, tuning, court.position_of(seat), direction.normalized() * speed)

func observe(court: Court, seat: int, frame: Dictionary, tuning: Tuning) -> void:
	if not active:
		return
	if frame.finished or not court.is_seat_active(seat):
		clear()
		return
	var mine: Dictionary = frame.seats[seat]
	if _pending_seq != 0:
		# Hosts echo the consumed sequence even when cooldown rejected the request.
		# Older replays without sequences can still confirm a successful launch.
		var acknowledged: bool = frame.has("last_seq") and frame.last_seq[seat] >= _pending_seq
		if not acknowledged and mine.launches <= _launches_before and _age < ACK_TIMEOUT:
			return
		var velocity: Vector2 = mine.vel
		if mine.launches > _launches_before and not velocity.is_zero_approx():
			# The cooldown field dates the accepted shot even if it already bounced.
			var hz := Engine.physics_ticks_per_second
			var launch_tick := int(mine.next) - ceili(tuning.cooldown_seconds * hz)
			_sample_lead = clampf(_age - maxf(0.0, (frame.tick - launch_tick) / float(hz)), 0.0, MAX_SAMPLE_LEAD)
		_pending_seq = 0
	elif _sample_tick >= 0:
		# Packet delivery can alternate between a pause and several samples in
		# the same render. Advance from their simulation timestamps, so an older
		# packet doesn't rewind the flight clock on an otherwise smooth slide.
		var tick_seconds := (int(frame.tick) - _sample_tick) / float(Engine.physics_ticks_per_second)
		_sample_lead = clampf(_age - tick_seconds, 0.0, SAMPLE_HORIZON)
	var expected := _rebound_velocity if _age >= _contact.time and not _rebound_velocity.is_zero_approx() else _velocity
	if Vector2(mine.vel).is_zero_approx() or (expected.dot(Vector2(mine.vel)) <= 0.0 and _velocity.dot(Vector2(mine.vel)) <= 0.0):
		_sample_lead = 0.0
	_sample_tick = int(frame.tick)
	_rebase(court, seat, frame, tuning, mine.pos, mine.vel)

func follow_launch() -> void:
	active = true
	_pending_seq = 0
	_sample_lead = 0.0
	_sample_tick = -1

func _rebase(court: Court, seat: int, frame: Dictionary, tuning: Tuning,
		origin: Vector2, velocity: Vector2) -> void:
	_age = _sample_lead
	_offset = court.position_of(seat) - origin
	_origin = origin
	_velocity = velocity
	_drag = tuning.ice_drag if court.ice else tuning.floor_drag
	var horizon := ACK_TIMEOUT if _pending_seq else SAMPLE_HORIZON + _sample_lead
	_contact.reset(horizon)
	_rebound_velocity = Vector2.ZERO
	if velocity.is_zero_approx():
		return
	_sweep(_contact, court, seat, frame, origin, velocity, 0.0)
	# Only preview one deterministic rebound. Consumable drums, moving players
	# and the exit line can change independently while a packet is in flight.
	if _contact.kind == Contact.Kind.WALL or (_contact.kind == Contact.Kind.DRUM and frame.get("mode", "drum") == "drum"):
		var speed := velocity.length()
		var distance := _contact.time * speed
		if distance < _travel(speed, horizon):
			var hit_speed := sqrt(maxf(0.0, speed * speed - 2.0 * _drag * distance))
			_contact.time = 2.0 * distance / (speed + hit_speed)
			_rebound_origin = origin + velocity.normalized() * distance
			_rebound_velocity = velocity.normalized().bounce(_contact.normal) * hit_speed * tuning.bounce_retention
			_next_contact.reset(horizon - _contact.time)
			_sweep(_next_contact, court, seat, frame, _rebound_origin, _rebound_velocity, _contact.time)
		else:
			_contact.reset(horizon)
	if _age > _contact.time and not _rebound_velocity.is_zero_approx():
		_offset = court.position_of(seat) - _rebound_origin - _rebound_velocity.normalized() * _travel(
				_rebound_velocity.length(), minf(_age - _contact.time, _next_contact.time))
	else:
		_offset -= velocity.normalized() * _travel(velocity.length(), minf(_age, _contact.time))

func _sweep(contact: Contact, court: Court, seat: int, frame: Dictionary, origin: Vector2,
		velocity: Vector2, elapsed: float) -> void:
	var radius: float = frame.seats[seat].radius
	court.geometry.sweep(contact, origin, velocity, radius, seat)
	for center in court.drum_positions:
		contact.circle(origin - center, velocity, radius + court.drum_radius, Contact.Kind.DRUM, seat, -1)
	for other in frame.seats.size():
		if other != seat and court.is_seat_active(other):
			var rival: Dictionary = frame.seats[other]
			var rival_pos := Vector2(rival.pos) + Vector2(rival.vel) * elapsed
			contact.circle(origin - rival_pos, velocity - Vector2(rival.vel),
					radius + float(rival.radius), Contact.Kind.BALL, seat, other)
	if frame.get("mode", "") == "escape":
		var zone: Dictionary = frame.mode_state
		contact.exit_circle(origin - Vector2(zone.center), velocity, zone.radius, seat)

func _travel(speed: float, duration: float) -> float:
	var moving_time := minf(duration, speed / _drag)
	return (speed - 0.5 * _drag * moving_time) * moving_time

func present(court: Court, seat: int, frame: Dictionary, tuning: Tuning, delta: float) -> void:
	_age += delta
	if _pending_seq != 0 and _age >= ACK_TIMEOUT:
		# Also release a rejected prediction when the transport stops delivering.
		observe(court, seat, frame, tuning)
	var rebounding := _age >= _contact.time and not _rebound_velocity.is_zero_approx()
	var origin := _rebound_origin if rebounding else _origin
	var velocity := _rebound_velocity if rebounding else _velocity
	var contact := _next_contact if rebounding else _contact
	var age := _age - _contact.time if rebounding else _age
	var speed := velocity.length()
	var duration := minf(age, contact.time)
	var end_speed := maxf(0.0, speed - _drag * duration)
	var travel := _travel(speed, duration)
	var direction := velocity.normalized()
	var position := origin + direction * travel
	var correction := _offset * (1.0 - exp(-CORRECTION_RATE * delta))
	if end_speed > 0.0:
		# A delayed acknowledgement can be behind the visible shot. Slow down
		# until they converge instead of visibly reversing a still-forward shot.
		var moving_time := clampf(contact.time - (age - delta), 0.0, delta)
		var forward_budget := 0.8 * end_speed * moving_time
		correction -= direction * maxf(0.0, correction.dot(direction) - forward_budget)
	_offset -= correction
	if rebounding:
		# Reconciliation cannot push the displayed center through the face we hit.
		var clearance := (position + _offset - origin).dot(_contact.normal)
		_offset -= _contact.normal * minf(clearance, 0.0)
	if contact.kind != Contact.Kind.NONE and age >= contact.time:
		_offset -= contact.normal * minf(_offset.dot(contact.normal), 0.0)
	if age >= contact.time:
		end_speed = 0.0
	court.present_ball(seat, position + _offset, direction * end_speed, frame.seats[seat].radius, delta)
