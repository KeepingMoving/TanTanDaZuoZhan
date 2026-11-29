extends RefCounted

const Court := preload("res://arena/drum_court.gd")
const TUNING := preload("res://modes/drum/drum_tuning.tres")
const STEP := 1.0 / 60.0


static func run() -> PackedStringArray:
	var errors := PackedStringArray()
	var court := Court.new()
	court.configure(TUNING)
	var hits: Array[int] = []
	court.drum_hit.connect(func(index: int) -> void: hits.append(index))
	var charged_speed: float = TUNING.max_speed * (1.0 + TUNING.charge_bonus)

	# A single launch must reach one drum, cross the lane, and return to the first.
	for side in [Vector2.RIGHT, Vector2.LEFT]:
		court.reset_court()
		hits.clear()
		court.launch(side, charged_speed)
		for tick in 180:
			court.step(STEP)
		var first := 1 if side == Vector2.RIGHT else 0
		if hits.size() < 3 or hits[0] != first or hits[1] == first or hits[2] != first:
			errors.append("horizontal opening route failed to hit A, B, A: %s" % [hits])

	# On an empty lane every wall contact must reverse the velocity into the rink.
	court.reset_court()
	hits.clear()
	court.ball_position = Vector2(court.ball_radius + 12.0, court.ball_radius + 3.0)
	court.launch(Vector2.LEFT, 600.0)
	for tick in 5:
		court.step(STEP)
	if court.ball_velocity.x <= 0.0 or court.ball_position.x < court.ball_radius or not hits.is_empty():
		errors.append("left wall containment, reflection or phantom drum hit")

	var normal_distance := _free_slide(court, false)
	var ice_distance := _free_slide(court, true)
	var normal_expected: float = 400.0 * 400.0 / (2.0 * TUNING.floor_drag)
	var ice_expected: float = 400.0 * 400.0 / (2.0 * TUNING.ice_drag)
	if ice_distance <= normal_distance or absf(normal_distance - normal_expected) > 1.0 or absf(ice_distance - ice_expected) > 1.0:
		errors.append("free slide differs from configured drag")
	print("400 px/s free slide: normal %.2f px, ice %.2f px" % [normal_distance, ice_distance])

	# Expansion itself separates the body. A resting body and an inward nudge
	# before separation must not score; moving away and striking again should.
	court.reset_court()
	hits.clear()
	var center: Vector2 = court.drum_positions[0]
	var normal_radius: float = court.drum_radius
	court.ball_position = center + Vector2.RIGHT * (normal_radius + court.ball_radius + 4.0)
	court.set_ice(true)
	for tick in 10:
		court.step(STEP)
	if not is_equal_approx(court.drum_radius, normal_radius * TUNING.drum_ice_scale) or court.ball_position.distance_to(center) < court.drum_radius + court.ball_radius:
		errors.append("ice collider size or overlap correction")
	court.launch(Vector2.LEFT, 120.0)
	court.step(STEP)
	if not hits.is_empty():
		errors.append("drum expansion or continuous contact awarded a hit")
	court.launch(Vector2.RIGHT, 240.0)
	for tick in 5:
		court.step(STEP)
	court.launch(Vector2.LEFT, 360.0)
	for tick in 8:
		court.step(STEP)
	if hits.size() != 1 or hits[0] != 0:
		errors.append("drum could not be hit again after actual separation")

	court.free()
	return errors


static func _free_slide(court: Court, ice: bool) -> float:
	court.reset_court()
	court.set_ice(ice)
	var start := Vector2(100, court.ball_radius + 3.0)
	court.ball_position = start
	court.launch(Vector2.RIGHT, 400.0)
	for tick in 240:
		court.step(STEP)
	return court.ball_position.distance_to(start)
