extends Node2D
## Advances every seat on one clock. The match consumes attributed hits and owns scores.

signal seat_drum_hit(seat: int, drum_index: int)
signal seat_item_collected(seat: int, kind: StringName)
signal drum_hit(drum_index: int)
signal item_collected(kind: StringName)
signal effects_changed(grow_seconds: int, speed_seconds: int)
signal motion_segment(seat: int, origin: Vector2, destination: Vector2, radius: float)
signal seat_exited(seat: int)
signal transient_drum_hit(seat: int, point: Vector2)
signal impact_resolved(seat: int, point: Vector2, normal: Vector2)
signal pair_bumped(first: int, second: int, closing_speed: float)

const Surface := preload("res://arena/court_surface.gd")
const Layout := preload("res://arena/arena_layout.gd")
const Drum := preload("res://arena/drum_token.gd")
const Ball := preload("res://ball/court_ball_state.gd")
const Contact := preload("res://arena/sweep_contact.gd")
const Pickups := preload("res://items/pickup_field.gd")
const Tuning := preload("res://modes/drum/drum_tuning.gd")
const RespawnSpace := preload("res://arena/respawn_space.gd")
const Catalog := preload("res://cosmetics/catalog.tres")
const SEPARATION := 0.02
const RELEASE_GAP := 0.35
const MAX_CONTACTS_PER_SEAT := 8
const IMPACT_INTERVAL := 0.10
const MIN_IMPACT_SPEED := 65.0
const OPENING_OFFSETS := [Vector2(-320, -190), Vector2(320, 190), Vector2(0, -145),
		Vector2(-320, 190), Vector2(320, -190), Vector2(0, 145)]

var layout_index := 0
var court_size := Layout.ORIGINAL_SIZE
var geometry := Layout.new(0, court_size)
var outline: PackedVector2Array:
	get: return geometry.points
var render_vfx := true
var _impact_wait := PackedFloat32Array()
var _impact_clock := 0.0
var _last_pair_bump: Dictionary[Vector2i, float] = {}
const FIXED_DRUMS := [
	Vector2(548, 420), Vector2(932, 420),
	Vector2(255, 195), Vector2(740, 155), Vector2(1225, 195),
	Vector2(255, 645), Vector2(740, 685), Vector2(1225, 645)
]
var drum_positions := PackedVector2Array(FIXED_DRUMS)
var drum_radius: float
var ice := false
var appearance_mode := "drum"
var pickups := Pickups.new()

# Player-facing camera, HUD and existing solo callers address seat zero.
var ball_position: Vector2:
	get: return _balls[0].center
	set(value): _balls[0].center = value
var ball_velocity: Vector2:
	get: return _balls[0].velocity
	set(value): _balls[0].velocity = value
var ball_radius: float:
	get: return _balls[0].radius
var grow_left: float:
	get: return _balls[0].grow_left
var speed_left: float:
	get: return _balls[0].speed_left
var mass_multiplier: float:
	get: return mass_of(0)

var _config: Tuning
var _surface := Surface.new()
var _drums: Array[Drum] = []
var _balls: Array[Ball] = []
var _active_balls: Array[Ball] = []
var _contact := Contact.new()
var _shared_spawns := false
var _spawn_clock := 0.0
var _spawn_origin := 0
var _single_use := false
var _drum_clock := 0.0
var _drum_rng := RandomNumberGenerator.new()
var _zone_center := Vector2.ZERO
var _zone_radius := -1.0


func configure(tuning: Tuning) -> void:
	_config = tuning
	if _surface.get_parent() == null:
		_surface.size = court_size
		_surface.z_index = -4
		add_child(_surface)
		add_child(pickups)
	reset_court()


func reset_court(seed_value: int = -1, bot_count: int = 0, selected_layout: int = 0, scoring_drums := true) -> void:
	layout_index = selected_layout if selected_layout >= 0 and selected_layout < Layout.COUNT else 0
	court_size = Layout.size_for(layout_index)
	geometry = Layout.new(layout_index, court_size)
	_surface.size = court_size
	_surface.layout_index = layout_index
	set_appearance_mode("drum")
	_active_balls.clear()
	_shared_spawns = false
	_spawn_origin = 0
	_spawn_clock = 0.0
	_zone_radius = -1.0
	_single_use = false
	drum_radius = _config.drum_radius
	var positions := PackedVector2Array(FIXED_DRUMS) if layout_index == 0 else geometry.fixed_drums(layout_index)
	if layout_index == Layout.STAR and scoring_drums:
		positions.append(court_size * 0.5)
	_replace_drums(positions)
	var count := maxi(1, 1 + bot_count)
	# Six simultaneous trails share one drawing budget. The browser may not expose
	# its refresh rate; use the same budget for smaller online Web matches too.
	var compact_effects := count >= 6 or OS.has_feature("mobile") or OS.has_feature("web")
	if render_vfx and not compact_effects and is_inside_tree() and DisplayServer.get_name() != "headless":
		compact_effects = DisplayServer.screen_get_refresh_rate(get_window().current_screen) >= 90.0
	_impact_wait.resize(count)
	_impact_wait.fill(0.0)
	_impact_clock = 0.0
	_last_pair_bump.clear()
	while _balls.size() > count:
		var removed: Ball = _balls.pop_back()
		removed.view.free()
	for seat in count:
		var spawn := _spawn_for(seat)
		if not spawn.is_finite():
			push_warning("Court has no free starting position for seat %d" % seat)
			break
		if seat == _balls.size():
			var added := Ball.new()
			_balls.append(added)
			add_child(added.view)
		_balls[seat].view.display_name = ""
		_balls[seat].view.render_vfx = render_vfx
		_balls[seat].view.online_seat = -1
		_balls[seat].view.set_outfit()
		_balls[seat].reset(seat, spawn, _config.ball_radius, drum_positions.size())
		_balls[seat].view.vfx.compact = compact_effects
		_active_balls.append(_balls[seat])
	set_ice(false)
	for drum in _drums:
		drum.reset()
	pickups.reset(_config, seed_value)
	pickups.spawn_near(ball_position, _can_spawn_pickup)
	effects_changed.emit(0, 0)


func _spawn_for(seat: int) -> Vector2:
	var center := court_size * 0.5
	if seat == 0 and _fits(center, _config.ball_radius, drum_radius * _config.drum_ice_scale):
		return center
	if layout_index == 0 and seat <= OPENING_OFFSETS.size():
		return center + Vector2(OPENING_OFFSETS[seat - 1])
	if layout_index != 0:
		# Alternate sides and fan around two concentric rings. Test the largest
		# opening drum size so countdown spawns are also valid in short ice rounds.
		var angle := (seat - 1) * 2.399963
		for distance: float in [0.27, 0.20, 0.34]:
			for attempt in 16:
				var direction := Vector2.from_angle(angle + TAU * attempt / 16.0)
				var point := center + direction * court_size.x * distance
				if _fits(point, _config.ball_radius, drum_radius * _config.drum_ice_scale) and _clear_of_balls(point, _config.ball_radius + 12.0, null, 0.0):
					return point
	# Keep the opening drum lane clear when a practice preset adds more seats.
	for row in range(1, 8):
		for column in range(1, 14):
			var point := Vector2(column * court_size.x / 14.0, row * court_size.y / 8.0)
			if absf(point.y - center.y) < 65.0 or not _fits(point, _config.ball_radius, drum_radius):
				continue
			var free_space := true
			for previous in seat:
				if point.distance_squared_to(_balls[previous].center) < (2.0 * _config.ball_radius + 20.0) ** 2:
					free_space = false
					break
			if free_space:
				return point
	return Vector2.INF


func seat_count() -> int:
	return _balls.size()


func is_seat_active(seat: int) -> bool:
	return seat >= 0 and seat < _balls.size() and _balls[seat].active


func withdraw_seat(seat: int) -> void:
	if not is_seat_active(seat):
		return
	var ball := _balls[seat]
	ball.active = false
	ball.velocity = Vector2.ZERO
	ball.view.hide()
	_active_balls.erase(ball)
	if _spawn_origin == seat:
		_advance_spawn_origin()


func _advance_spawn_origin() -> void:
	for offset in range(1, _balls.size() + 1):
		var candidate := (_spawn_origin + offset) % _balls.size()
		if _balls[candidate].active:
			_spawn_origin = candidate
			return


func position_of(seat: int) -> Vector2:
	return _balls[seat].center


func velocity_of(seat: int) -> Vector2:
	return _balls[seat].velocity


func radius_of(seat: int) -> float:
	return _balls[seat].radius

func effects_of(seat: int) -> Vector2:
	return Vector2(_balls[seat].grow_left, _balls[seat].speed_left)

func set_seat_colors(colors: PackedColorArray) -> void:
	for seat in _balls.size():
		_balls[seat].view.identity_color = colors[seat] if seat < colors.size() else Color.TRANSPARENT
		_balls[seat].view.queue_redraw()

func set_seat_name(seat: int, value: String) -> void:
	if seat >= 0 and seat < _balls.size():
		_balls[seat].view.display_name = value

func set_appearance_mode(mode: String) -> void:
	if appearance_mode == mode:
		return
	appearance_mode = mode
	_surface.mode = mode
	for drum in _drums:
		drum.set_appearance(mode, ice)

func set_seat_outfit(seat: int, skin_id: String, trail_id: String, impact_id: String = Catalog.DEFAULT_IMPACT) -> void:
	if seat >= 0 and seat < _balls.size():
		_balls[seat].view.set_outfit(skin_id, trail_id, impact_id)

func present_impact(seat: int, point: Vector2, normal: Vector2) -> void:
	if is_seat_active(seat):
		_balls[seat].view.play_impact(point, normal)

func set_exit_circle(center: Vector2, radius: float) -> void:
	_zone_center = center
	_zone_radius = maxf(0.0, radius)
	if _single_use:
		for i in range(drum_positions.size() - 1, -1, -1):
			if not _in_zone(drum_positions[i], 0.0):
				_remove_drum(i)
		for i in range(pickups.drops.size() - 1, -1, -1):
			if not _in_zone(pickups.drops[i].position, 0.0):
				pickups.take(i)

func find_respawn(seat: int, center: Vector2, radius: float) -> Vector2:
	var own_radius := radius_of(seat)
	var obstacles: Array[Vector3] = []
	for point in drum_positions:
		obstacles.append(Vector3(point.x, point.y, drum_radius + own_radius))
	var others: Array[Vector3] = []
	for ball in _active_balls:
		if ball.seat != seat and not ball.exited:
			others.append(Vector3(ball.center.x, ball.center.y, ball.radius + own_radius))
	return RespawnSpace.choose(court_size, own_radius, center, radius, obstacles, others, seat, seat_count(), geometry)

func respawn_seat(seat: int, point: Vector2, protection_seconds: float) -> void:
	var ball := _balls[seat]
	if not ball.active or not point.is_finite():
		return
	ball.exited = false
	ball.center = point
	ball.velocity = Vector2.ZERO
	ball.touching.fill(0)
	ball.view.reset(point, ball.radius)
	present_protection(seat, protection_seconds)

func protection_of(seat: int) -> float:
	return _balls[seat].protection

func present_protection(seat: int, seconds: float) -> void:
	var ball := _balls[seat]
	var visible_before := ball.protection > 0.0
	ball.protection = maxf(0.0, seconds)
	ball.view.protection = ball.protection
	if visible_before != (ball.protection > 0.0):
		ball.view.queue_redraw()

func set_viewer(seat: int) -> void:
	for ball in _balls:
		ball.view.online_seat = seat
		ball.view.z_index = 2 if ball.seat == seat else 1
		ball.view.queue_redraw()

# Online clients display the authority's samples. Only the host calls step().
func present_ball(seat: int, center: Vector2, velocity: Vector2, radius: float, delta: float) -> void:
	if not is_seat_active(seat):
		return
	var ball := _balls[seat]
	ball.center = center
	ball.velocity = velocity
	ball.radius = radius
	ball.view.set_radius(radius)
	ball.view.advance(center, velocity, delta)

func present_drops(data: Array) -> void:
	pickups.drops.clear()
	for entry: Array in data:
		var drop := Pickups.Drop.new()
		drop.position = entry[0]
		drop.kind = StringName(entry[1])
		pickups.drops.append(drop)
	pickups.queue_redraw()

func animate_drums(delta: float) -> void:
	for drum in _drums:
		drum.advance(delta)

func start_transient_drums(seed_value: int) -> void:
	_single_use = true
	_replace_drums(PackedVector2Array())
	_drum_clock = 0.0
	_drum_rng.seed = seed_value
	distribute_online_pickups(seed_value)
	var anchors := geometry.fixed_drums(layout_index)
	var offset := posmod(seed_value, anchors.size()) if not anchors.is_empty() else 0
	for i in mini(_config.initial_transient_drums, _config.transient_drum_capacity):
		var anchor := Vector2.INF if anchors.is_empty() else anchors[(offset + i) % anchors.size()]
		_spawn_drum(anchor)

func present_transient_drums(positions: PackedVector2Array) -> void:
	if not _single_use or drum_positions != positions:
		_single_use = true
		_replace_drums(positions)

func _replace_drums(positions: PackedVector2Array) -> void:
	while _drums.size() > positions.size():
		var removed: Drum = _drums.pop_back()
		removed.free()
	while _drums.size() < positions.size():
		var drum := Drum.new()
		_drums.append(drum)
		add_child(drum)
	for index in positions.size():
		var drum := _drums[index]
		drum.position = positions[index]
		drum.set_appearance(appearance_mode, ice)
		drum.set_radius(drum_radius)
		drum.reset()
	drum_positions = positions.duplicate()
	for ball in _balls:
		ball.touching.resize(positions.size())
		ball.touching.fill(0)

func _remove_drum(index: int) -> void:
	_drums[index].free()
	_drums.remove_at(index)
	drum_positions.remove_at(index)
	for ball in _balls:
		ball.touching.remove_at(index)

func _in_zone(point: Vector2, radius: float) -> bool:
	return _zone_radius < 0.0 or (radius <= _zone_radius and point.distance_squared_to(_zone_center) <= (_zone_radius - radius + Contact.ZONE_EPSILON) ** 2)

func _pickup_fallback_area() -> Rect2:
	if _zone_radius <= Pickups.RADIUS:
		return Rect2()
	var span := Vector2.ONE * (_zone_radius - Pickups.RADIUS)
	return Rect2(_zone_center - span, span * 2.0).intersection(Rect2(Vector2.ZERO, court_size))

func _spawn_drum(anchor: Vector2 = Vector2.INF) -> void:
	if drum_positions.size() >= _config.transient_drum_capacity:
		return
	var padding := drum_radius + 8.0
	var lo := Vector2.ONE * padding
	var hi := court_size - lo
	if _zone_radius >= 0.0:
		if _zone_radius <= padding:
			return
		var span := Vector2.ONE * (_zone_radius - padding)
		lo = lo.max(_zone_center - span)
		hi = hi.min(_zone_center + span)
	for attempt in 36:
		var point := anchor if attempt == 0 and anchor.is_finite() else Vector2(
				_drum_rng.randf_range(lo.x, hi.x), _drum_rng.randf_range(lo.y, hi.y))
		if not _in_zone(point, padding) or not _fits(point, padding, drum_radius):
			continue
		if not _clear_of_balls(point, padding + 5.0, null, 0.0):
			continue
		var near_pickup := false
		for drop in pickups.drops:
			if point.distance_squared_to(drop.position) < (Pickups.RADIUS + padding + 5.0) ** 2:
				near_pickup = true
				break
		if near_pickup:
			continue
		var drum := Drum.new()
		drum.set_appearance(appearance_mode, ice)
		drum.position = point
		drum.set_radius(drum_radius)
		drum_positions.append(point)
		_drums.append(drum)
		add_child(drum)
		for ball in _balls:
			ball.touching.append(0)
		return

func distribute_online_pickups(seed_value: int) -> void:
	# Use different player neighborhoods instead of always favoring the first seat.
	_shared_spawns = true
	_spawn_origin = posmod(seed_value, seat_count())
	pickups.reset(_config, seed_value)
	pickups.spawn_near(position_of(_spawn_origin), _can_spawn_pickup, _pickup_fallback_area())

func present_hit(index: int, combo: int, points: int) -> void:
	_drums[index].strike()
	show_hit(index, combo, points)


func mass_of(seat: int) -> float:
	return _config.grow_mass_scale if _balls[seat].grow_left > 0.0 else 1.0


func launch_multiplier_of(seat: int) -> float:
	var ball := _balls[seat]
	return _config.launch_scale(ball.grow_left > 0.0, ball.speed_left > 0.0)


func launch_seat(seat: int, direction: Vector2, speed: float) -> void:
	if not is_seat_active(seat):
		return
	var ball := _balls[seat]
	ball.velocity = direction.normalized() * maxf(0.0, speed) * launch_multiplier_of(seat)
	ball.view.kick(direction)


func launch(direction: Vector2, speed: float) -> void:
	launch_seat(0, direction, speed)


func aim_seat(seat: int, direction: Vector2, power: float, charge: float) -> void:
	_balls[seat].view.set_aim(direction, power, charge)


func set_aim(direction: Vector2, power: float, charge: float) -> void:
	aim_seat(0, direction, power, charge)


func show_cooldown(remaining_ratio: float, seat: int = 0) -> void:
	_balls[seat].view.set_cooldown(remaining_ratio)


func show_hit(drum_index: int, combo: int, points: int) -> void:
	if drum_index >= 0 and drum_index < _drums.size():
		_drums[drum_index].show_points(combo, points)


func set_ice(enabled: bool) -> void:
	ice = enabled
	drum_radius = _config.drum_radius * (_config.drum_ice_scale if enabled else 1.0)
	_surface.set_ice(enabled)
	for drum in _drums:
		drum.set_appearance(appearance_mode, enabled)
		drum.set_radius(drum_radius)
	for ball in _active_balls:
		for index in drum_positions.size():
			var center := drum_positions[index]
			var offset := ball.center - center
			var clearance := ball.radius + drum_radius
			if offset.length_squared() > clearance * clearance:
				continue
			var outward := offset.normalized() if not offset.is_zero_approx() else Vector2.UP
			ball.center = _separate_from_drum(ball, center, outward, clearance)
			var normal := center.direction_to(ball.center)
			ball.velocity -= minf(0.0, ball.velocity.dot(normal)) * normal
			ball.touching[index] = 1
		if ball.view.position != ball.center:
			ball.view.place(ball.center)


func step(delta: float, automatic_spawns := true) -> void:
	if delta <= 0.0 or _active_balls.is_empty():
		return
	_impact_clock += delta
	var half_drag := (_config.ice_drag if ice else _config.floor_drag) * delta * 0.5
	for ball in _active_balls:
		_impact_wait[ball.seat] = maxf(0.0, _impact_wait[ball.seat] - delta)
		if _zone_radius >= 0.0 and not ball.exited and not _in_zone(ball.center, 0.0):
			_exit_ball(ball)
		_advance_effects(ball, delta)
		ball.velocity = ball.velocity.move_toward(Vector2.ZERO, half_drag)
	if automatic_spawns and _shared_spawns:
		_spawn_clock += delta
		if _spawn_clock + 0.000001 >= _config.pickup_interval:
			_spawn_clock -= _config.pickup_interval
			_advance_spawn_origin()
	if automatic_spawns:
		pickups.advance(delta, position_of(_spawn_origin), _can_spawn_pickup, _pickup_fallback_area())
	if automatic_spawns and _single_use:
		_drum_clock += delta
		if _drum_clock + 0.000001 >= _config.transient_drum_interval:
			_drum_clock -= _config.transient_drum_interval
			_spawn_drum()
	_sweep(delta)
	for ball in _active_balls:
		ball.velocity = ball.velocity.move_toward(Vector2.ZERO, half_drag)
		if ball.protection > 0.0:
			var left := ball.protection - delta
			present_protection(ball.seat, left if left > 0.000001 else 0.0)
		ball.view.advance(ball.center, ball.velocity, delta)
	for drum in _drums:
		drum.advance(delta)


func _sweep(duration: float) -> void:
	var remaining := duration
	for iteration in MAX_CONTACTS_PER_SEAT * _active_balls.size():
		_contact.reset(remaining)
		for ball in _active_balls:
			if not ball.exited:
				_find_contacts(ball)
		for ball in _active_balls:
			var origin := ball.center
			ball.center += ball.velocity * _contact.time
			if _single_use and origin != ball.center:
				motion_segment.emit(ball.seat, origin, ball.center, ball.radius)
		if _contact.kind == Contact.Kind.NONE:
			return
		remaining -= _contact.time
		var actor := _balls[_contact.seat]
		match _contact.kind:
			Contact.Kind.EXIT:
				_exit_ball(actor)
			Contact.Kind.BALL:
				_bounce_pair(actor, _balls[_contact.target], _contact.normal)
			Contact.Kind.PICKUP:
				_take_pickup(actor, _contact.target)
			_:
				if _contact.kind == Contact.Kind.WALL or actor.touching[_contact.target] == 0:
					_contact_effect(actor, _contact.normal, -actor.velocity.dot(_contact.normal))
				# At an acute tip an inward nudge from one rail can cross the other.
				# The reflected velocity already releases a swept wall contact.
				if _contact.kind != Contact.Kind.WALL or geometry.rectangular:
					actor.center += _contact.normal * SEPARATION
				actor.velocity = actor.velocity.bounce(_contact.normal) * _config.bounce_retention
				actor.view.kick(_contact.normal)
				if _contact.kind == Contact.Kind.DRUM and actor.touching[_contact.target] == 0:
					if _single_use:
						var point := drum_positions[_contact.target]
						_remove_drum(_contact.target)
						transient_drum_hit.emit(actor.seat, point)
						continue
					actor.touching[_contact.target] = 1
					_drums[_contact.target].strike()
					seat_drum_hit.emit(actor.seat, _contact.target)
					if actor.seat == 0:
						drum_hit.emit(_contact.target)
		# A second seat may reach a different target at this exact tick boundary.
		# At zero remaining time the next search only accepts simultaneous contacts.

func _exit_ball(ball: Ball) -> void:
	ball.exited = true
	ball.velocity = Vector2.ZERO
	seat_exited.emit(ball.seat)

func _find_contacts(ball: Ball) -> void:
	if _zone_radius >= 0.0:
		_contact.exit_circle(ball.center - _zone_center, ball.velocity, _zone_radius, ball.seat)
	if geometry.rectangular:
		for axis in 2:
			var component := ball.velocity[axis]
			if is_zero_approx(component):
				continue
			var limit := court_size[axis] - ball.radius if component > 0.0 else ball.radius
			var at := maxf((limit - ball.center[axis]) / component, 0.0)
			var normal := Vector2.ZERO
			normal[axis] = -signf(component)
			_contact.consider(at, Contact.Kind.WALL, ball.seat, -1, normal)
	else:
		geometry.sweep(_contact, ball.center, ball.velocity, ball.radius, ball.seat)
	var clearance := ball.radius + drum_radius
	for index in drum_positions.size():
		var offset := ball.center - drum_positions[index]
		if ball.touching[index] and offset.length_squared() > (clearance + RELEASE_GAP) ** 2:
			ball.touching[index] = 0
		_contact.circle(offset, ball.velocity, clearance, Contact.Kind.DRUM, ball.seat, index)
	for other_seat in range(ball.seat + 1, _balls.size()):
		var other := _balls[other_seat]
		if not other.active or other.exited or (ball.protection > 0.0 and other.protection > 0.0):
			continue
		_contact.circle(ball.center - other.center, ball.velocity - other.velocity,
				ball.radius + other.radius, Contact.Kind.BALL, ball.seat, other_seat)
	if pickups.drops.is_empty():
		return
	var speed := ball.velocity.length()
	var direction := ball.velocity / speed if speed > 0.0 else Vector2.ZERO
	var touch := pickups.first_contact(ball.center, direction, speed * _contact.time,
			ball.radius, _can_take_pickup.bind(ball, speed))
	if touch != null:
		var at := touch.distance / speed if speed > 0.0 else 0.0
		_contact.consider(at, Contact.Kind.PICKUP, ball.seat, touch.index, Vector2.ZERO)


func _bounce_pair(a: Ball, b: Ball, normal: Vector2) -> void:
	# One flash belongs to the player moving furthest into the contact.
	var speed_a := -a.velocity.dot(normal)
	var speed_b := b.velocity.dot(normal)
	# A sliding graze sounds softer. A pinched pair can collide repeatedly in one solve.
	var pair := Vector2i(a.seat, b.seat)
	if _impact_clock - float(_last_pair_bump.get(pair, -1.0)) >= IMPACT_INTERVAL:
		_last_pair_bump[pair] = _impact_clock
		pair_bumped.emit(a.seat, b.seat, speed_a + speed_b)
	if speed_a >= speed_b:
		_contact_effect(a, normal, speed_a + speed_b)
	else:
		_contact_effect(b, -normal, speed_a + speed_b)
	var bounce := 1.0 + _config.bounce_retention
	if a.protection > 0.0 or b.protection > 0.0:
		# Reflect each approaching body's own movement. A resting protected body
		# stays put; a moving shield can rebound even if its target is against a wall.
		a.velocity -= minf(a.velocity.dot(normal), 0.0) * bounce * normal
		b.velocity -= maxf(b.velocity.dot(normal), 0.0) * bounce * normal
	else:
		var inv_a := 1.0 / mass_of(a.seat)
		var inv_b := 1.0 / mass_of(b.seat)
		var closing := (a.velocity - b.velocity).dot(normal)
		var impulse := -bounce * minf(closing, 0.0) / (inv_a + inv_b)
		a.velocity += impulse * inv_a * normal
		b.velocity -= impulse * inv_b * normal
	# At the instant of contact velocities point apart. Avoid a positional
	# nudge here: a resting ball may be pressed against a wall or drum.
	a.view.kick(normal)
	b.view.kick(-normal)

func _contact_effect(actor: Ball, normal: Vector2, closing_speed: float) -> void:
	if closing_speed < MIN_IMPACT_SPEED or _impact_wait[actor.seat] > 0.00001:
		return
	_impact_wait[actor.seat] = IMPACT_INTERVAL
	var point := actor.center - normal * actor.radius
	if render_vfx:
		present_impact(actor.seat, point, normal)
	impact_resolved.emit(actor.seat, point, normal)


func _advance_effects(ball: Ball, delta: float) -> void:
	if ball.grow_left <= 0.0 and ball.speed_left <= 0.0:
		return
	var previous_grow := ceili(ball.grow_left)
	var previous_speed := ceili(ball.speed_left)
	ball.grow_left = snappedf(maxf(0.0, ball.grow_left - delta), 0.0000001)
	ball.speed_left = snappedf(maxf(0.0, ball.speed_left - delta), 0.0000001)
	if previous_grow > 0 and ball.grow_left <= 0.0:
		ball.radius = _config.ball_radius
		ball.view.set_radius(ball.radius)
	if ball.seat == 0 and (previous_grow != ceili(ball.grow_left) or previous_speed != ceili(ball.speed_left)):
		effects_changed.emit(ceili(ball.grow_left), ceili(ball.speed_left))


func _can_spawn_pickup(point: Vector2) -> bool:
	if not _in_zone(point, Pickups.RADIUS):
		return false
	for ball in _active_balls:
		if not ball.exited and point.distance_squared_to(ball.center) <= (ball.radius + Pickups.RADIUS) ** 2:
			return false
	var obstacle_radius := drum_radius if _single_use else _config.drum_radius * _config.drum_ice_scale
	return _fits(point, Pickups.RADIUS + 5.0, obstacle_radius)


func _can_take_pickup(kind: StringName, point: Vector2, ball: Ball, speed: float) -> bool:
	if kind != Pickups.GROW or ball.grow_left > 0.0:
		return true
	var radius := _config.ball_radius * _config.grow_size_scale + SEPARATION
	var at := ball.center.distance_to(point) / speed if speed > 0.0 else 0.0
	return _fits(point, radius, drum_radius) and _clear_of_balls(point, radius, ball, at)


func _clear_of_balls(point: Vector2, radius: float, own: Ball, at: float) -> bool:
	for other in _active_balls:
		if other != own and not other.exited and point.distance_squared_to(other.center + other.velocity * at) < (radius + other.radius + SEPARATION) ** 2:
			return false
	return true


func _fits(point: Vector2, radius: float, obstacle_radius: float) -> bool:
	if not geometry.contains_disk(point, radius):
		return false
	for center in drum_positions:
		if point.distance_squared_to(center) < (radius + obstacle_radius) ** 2:
			return false
	return true


func _separate_from_drum(ball: Ball, center: Vector2, outward: Vector2, clearance: float) -> Vector2:
	var offset := outward * (clearance + SEPARATION)
	# A large ball caught between a drum and the rail may need another exit angle.
	for turn in range(0, 33):
		for side: float in [-1.0, 1.0]:
			var candidate := center + offset.rotated(side * turn * PI / 32.0)
			if _fits(candidate, ball.radius, drum_radius) and _clear_of_balls(candidate, ball.radius, ball, 0.0):
				return candidate
	# For a crowded ring, place the body in the nearest free pocket.
	var best := Vector2.INF
	for row in range(1, ceili(court_size.y / 32.0)):
		for col in range(1, ceili(court_size.x / 32.0)):
			var point := Vector2(col * 32, row * 32)
			if point.distance_squared_to(ball.center) < best.distance_squared_to(ball.center) and _fits(point, ball.radius, drum_radius) and _clear_of_balls(point, ball.radius, ball, 0.0):
				best = point
	return best if best.is_finite() else ball.center


func _take_pickup(ball: Ball, index: int) -> void:
	var kind := pickups.take(index)
	if kind == Pickups.GROW:
		ball.grow_left = _config.effect_duration
		ball.radius = _config.ball_radius * _config.grow_size_scale
		ball.view.set_radius(ball.radius)
	else:
		ball.speed_left = _config.effect_duration
	seat_item_collected.emit(ball.seat, kind)
	if ball.seat == 0:
		item_collected.emit(kind)
		effects_changed.emit(ceili(ball.grow_left), ceili(ball.speed_left))
