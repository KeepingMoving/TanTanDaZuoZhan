extends RefCounted
## Short, contact-limited visual motion. Game rules always use host snapshots.
const Court := preload("res://arena/drum_court.gd")
const Contact := preload("res://arena/sweep_contact.gd")
const Tuning := preload("res://modes/drum/drum_tuning.gd")
const SAMPLE_HORIZON := 0.16
const ACK_TIMEOUT := 0.45
const CORRECTION_RATE := 14.0

var active := false
var _pending_seq := 0
var _launches_before := 0
var _age := 0.0
var _sample_lead := 0.0
var _origin := Vector2.ZERO
var _velocity := Vector2.ZERO
var _drag := 0.0
var _offset := Vector2.ZERO
var _contact := Contact.new()

func clear() -> void:
	active = false
	_pending_seq = 0
	_sample_lead = 0.0

func release(court: Court, seat: int, frame: Dictionary, tuning: Tuning,
		seq: int, direction: Vector2, power: float, charge: float) -> void:
	var mine: Dictionary = frame.seats[seat]
	active = true
	_pending_seq = seq
	_sample_lead = 0.0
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
			# Keep the forward time already shown while the accepted input was in flight.
			var distance := court.position_of(seat) - Vector2(mine.pos)
			_sample_lead = clampf(distance.dot(velocity) / velocity.length_squared(), 0.0, SAMPLE_HORIZON)
		_pending_seq = 0
	if Vector2(mine.vel).is_zero_approx() or _velocity.dot(Vector2(mine.vel)) <= 0.0:
		_sample_lead = 0.0
	_rebase(court, seat, frame, tuning, mine.pos, mine.vel)

func follow_launch() -> void:
	active = true
	_pending_seq = 0
	_sample_lead = 0.0

func _rebase(court: Court, seat: int, frame: Dictionary, tuning: Tuning,
		origin: Vector2, velocity: Vector2) -> void:
	_age = _sample_lead
	_offset = court.position_of(seat) - origin
	_origin = origin
	_velocity = velocity
	_drag = tuning.ice_drag if court.ice else tuning.floor_drag
	_contact.reset(ACK_TIMEOUT if _pending_seq else SAMPLE_HORIZON + _sample_lead)
	if velocity.is_zero_approx():
		return
	var radius: float = frame.seats[seat].radius
	court.geometry.sweep(_contact, origin, velocity, radius, seat)
	for center in court.drum_positions:
		_contact.circle(origin - center, velocity, radius + court.drum_radius, Contact.Kind.DRUM, seat, -1)
	for other in frame.seats.size():
		if other != seat and court.is_seat_active(other):
			var rival: Dictionary = frame.seats[other]
			_contact.circle(origin - Vector2(rival.pos), velocity - Vector2(rival.vel),
					radius + float(rival.radius), Contact.Kind.BALL, seat, other)
	if frame.get("mode", "") == "escape":
		var zone: Dictionary = frame.mode_state
		_contact.exit_circle(origin - Vector2(zone.center), velocity, zone.radius, seat)
	_offset -= velocity.normalized() * _travel(velocity.length(), minf(_age, _contact.time))

func _travel(speed: float, duration: float) -> float:
	var moving_time := minf(duration, speed / _drag)
	return (speed - 0.5 * _drag * moving_time) * moving_time

func present(court: Court, seat: int, frame: Dictionary, tuning: Tuning, delta: float) -> void:
	_age += delta
	if _pending_seq != 0 and _age >= ACK_TIMEOUT:
		# Also release a rejected prediction when the transport stops delivering.
		observe(court, seat, frame, tuning)
	var speed := _velocity.length()
	var duration := minf(_age, _contact.time)
	var end_speed := maxf(0.0, speed - _drag * duration)
	var travel := _travel(speed, duration)
	var direction := _velocity.normalized()
	var position := _origin + direction * travel
	var correction := _offset * (1.0 - exp(-CORRECTION_RATE * delta))
	if end_speed > 0.0:
		# A delayed acknowledgement can be behind the visible shot. Slow down
		# until they converge instead of visibly reversing a still-forward shot.
		var moving_time := clampf(_contact.time - (_age - delta), 0.0, delta)
		var forward_budget := 0.8 * end_speed * moving_time
		correction -= direction * maxf(0.0, correction.dot(direction) - forward_budget)
	_offset -= correction
	if _contact.kind != Contact.Kind.NONE and _age >= _contact.time:
		# Only the authority decides rebounds, losses, pickups and scoring.
		_offset -= _contact.normal * minf(_offset.dot(_contact.normal), 0.0)
	if _age >= _contact.time:
		end_speed = 0.0
	court.present_ball(seat, position + _offset, direction * end_speed, frame.seats[seat].radius, delta)
