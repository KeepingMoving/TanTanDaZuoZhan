extends RefCounted

const Court := preload("res://arena/drum_court.gd")
const Field := preload("res://items/pickup_field.gd")
const TUNING := preload("res://modes/drum/drum_tuning.tres")
const STEP := 1.0 / 60.0


static func run() -> PackedStringArray:
	var errors := PackedStringArray()
	var court := Court.new()
	court.configure(TUNING)
	_check_spawning(court, errors)
	_check_effects(court, errors)
	_check_sweep_and_fit(court, errors)
	court.free()
	return errors


static func _check_spawning(court: Court, errors: PackedStringArray) -> void:
	var kinds := {}
	var positions := {}
	for seed_value in 32:
		court.reset_court(seed_value)
		if court.pickups.drops.size() != 1:
			errors.append("expected one opening pickup")
			return
		var first := court.pickups.drops[0]
		kinds[first.kind] = true
		positions[first.position] = true
		if first.position.distance_to(court.ball_position) > 270.0 or absf(first.position.y - court.ball_position.y) < 80.0:
			errors.append("opening pickup is off camera or blocks the opening drum lane")
			return
		court.reset_court(seed_value)
		var same := court.pickups.drops[0]
		if same.kind != first.kind or same.position != first.position:
			errors.append("same seed produced a different opening pickup")
			return
	if kinds.size() != 2 or positions.size() < 2:
		errors.append("pickup type and position should vary across seeds")
	var original := court.pickups.drops[0]
	for tick in 16 * 60:
		court.step(STEP)
	if court.pickups.drops.size() != 3 or not court.pickups.drops.has(original):
		errors.append("spawn interval or cap at 16 seconds")
	for tick in 4 * 60:
		court.step(STEP)
	if court.pickups.drops.has(original) or court.pickups.drops.size() != 2:
		errors.append("unclaimed opening pickup must expire at 20 seconds")
	court.set_ice(true)
	for tick in 4 * 60:
		court.step(STEP)
	if court.pickups.drops.size() != 3:
		errors.append("ice should preserve drops and the global spawn clock")


static func _check_effects(court: Court, errors: PackedStringArray) -> void:
	court.reset_court(22)
	var first := court.pickups.drops[0]
	court.launch(court.ball_position.direction_to(first.position), 700.0)
	for tick in 40:
		court.step(STEP)
	if court.pickups.drops.has(first) or (court.grow_left == 0.0 and court.speed_left == 0.0):
		errors.append("the visible opening pickup could not be reached by a straight shot")

	court.reset_court(33)
	court.pickups.drops.clear()
	_place(court, Field.GROW, court.ball_position)
	court.step(STEP)
	if court.ball_radius != TUNING.ball_radius * TUNING.grow_size_scale or court.mass_multiplier != TUNING.grow_mass_scale:
		errors.append("grow pickup radius or mass")
	court.launch(Vector2.RIGHT, 400.0)
	if not is_equal_approx(court.ball_velocity.length(), 400.0 * TUNING.grow_launch_scale):
		errors.append("grow launch speed")
	court.ball_velocity = Vector2.ZERO
	for tick in 180:
		court.step(STEP)
	_place(court, Field.GROW, court.ball_position)
	court.step(STEP)
	if not is_equal_approx(court.grow_left, TUNING.effect_duration) or court.ball_radius != TUNING.ball_radius * TUNING.grow_size_scale:
		errors.append("repeated grow should refresh duration without stacking diameter")
	_place(court, Field.SPEED, court.ball_position)
	court.step(STEP)
	court.launch(Vector2.RIGHT, 400.0)
	if not is_equal_approx(court.ball_velocity.length(), 400.0 * TUNING.grow_launch_scale * TUNING.speed_launch_scale):
		errors.append("simultaneous launch multipliers")
	court.ball_velocity = Vector2.ZERO
	for tick in 8 * 60:
		court.step(STEP)
	if court.ball_radius != TUNING.ball_radius or court.mass_multiplier != 1.0 or court.speed_left > 0.0 or court.grow_left > 0.0:
		errors.append("effect expiry should restore the ordinary ball")
	_place(court, Field.SPEED, court.ball_position)
	court.step(STEP)
	court.reset_court(44)
	if court.speed_left > 0.0 or court.grow_left > 0.0 or court.pickups.drops.size() != 1:
		errors.append("new round should start without inherited effects or drops")


static func _check_sweep_and_fit(court: Court, errors: PackedStringArray) -> void:
	court.reset_court(5)
	court.pickups.drops.clear()
	court.ball_position = Vector2(350, 290)
	_place(court, Field.SPEED, court.ball_position + Vector2(110, 0))
	court.launch(Vector2.RIGHT, 12000.0)
	court.step(STEP)
	if court.speed_left <= 0.0 or not court.pickups.drops.is_empty():
		errors.append("high speed segment skipped a pickup between its endpoints")

	court.reset_court(6)
	court.pickups.drops.clear()
	var hits: Array[int] = []
	court.drum_hit.connect(func(index: int) -> void: hits.append(index))
	court.ball_position = Vector2(24, 120)
	_place(court, Field.GROW, Vector2(35, 120))
	court.step(STEP)
	if court.pickups.drops.size() != 1 or court.grow_left > 0.0:
		errors.append("grow consumed when the wall prevents enlargement")
	court.ball_position = Vector2(70, 120)
	court.step(STEP)
	if court.grow_left <= 0.0 or not court.pickups.drops.is_empty():
		errors.append("a blocked grow pickup must remain available from a safe approach")
	court.ball_position = Vector2(780, 66)
	court.set_ice(true)
	if court.ball_position.y < court.ball_radius or court.ball_position.distance_to(court.drum_positions[3]) < court.ball_radius + court.drum_radius:
		errors.append("expanding drum trapped a grown ball between the drum and rail")
	if not hits.is_empty():
		errors.append("ball or drum growth emitted a scoring hit")


static func _place(court: Court, kind: StringName, point: Vector2) -> void:
	var drop := Field.Drop.new()
	drop.position = point
	drop.kind = kind
	drop.expires_at = 1000.0
	court.pickups.drops.append(drop)
