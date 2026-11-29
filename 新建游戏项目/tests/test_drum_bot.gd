extends RefCounted

const Bot := preload("res://bots/drum_bot.gd")
const TUNING := preload("res://modes/drum/drum_tuning.tres")
const Field := preload("res://items/pickup_field.gd")
const DT := 1.0 / 60.0


class PickupList:
	var drops: Array[Field.Drop] = []


# The fixture deliberately exposes no launch, scoring or opponent-input methods.
class Court:
	var court_size := Vector2(1000, 600)
	var drum_radius := 29.0
	var ice := false
	var drum_positions := PackedVector2Array([Vector2(395, 210)])
	var positions := PackedVector2Array([Vector2(860, 540), Vector2(200, 210)])
	var velocity := Vector2.ZERO
	var pickups := PickupList.new()

	func position_of(seat: int) -> Vector2:
		return positions[seat]

	func velocity_of(_seat: int) -> Vector2:
		return velocity

	func radius_of(_seat: int) -> float:
		return 22.0

	func launch_multiplier_of(_seat: int) -> float:
		return 1.0

	func seat_count() -> int:
		return positions.size()

	func add_item(point: Vector2) -> void:
		var item := Field.Drop.new()
		item.kind = Field.SPEED
		item.position = point
		pickups.drops.append(item)


class Driver:
	var bot := Bot.new()
	var court := Court.new()
	var view := Vector2(520, 340)
	var tick := 0
	var pull_start := -1
	var full_pull := -1
	var release_tick := -1
	var cancel_tick := -1
	var shot := Vector4.ZERO

	func _init(difficulty: int, seed_value: int) -> void:
		bot.configure(1, difficulty, seed_value, TUNING)
		bot.aim_changed.connect(_aim)
		bot.released.connect(_release)

	func _aim(_direction: Vector2, power: float, _charge: float) -> void:
		if power == 0.0 and pull_start >= 0:
			cancel_tick = tick
		if power > 0 and pull_start < 0:
			pull_start = tick
		if is_equal_approx(power, 1.0) and full_pull < 0:
			full_pull = tick

	func _release(direction: Vector2, power: float, charge: float) -> void:
		release_tick = tick
		shot = Vector4(direction.x, direction.y, power, charge)

	func advance(frames: int, allowed: bool = true, combo: int = 0) -> void:
		for frame in frames:
			if release_tick >= 0:
				return
			tick += 1
			bot.step(DT, court, allowed, combo, view)


static func run() -> PackedStringArray:
	var errors := PackedStringArray()
	_check_input_timing(errors)
	_check_perception(errors)
	_check_route_choice(errors)
	_check_combo_and_pickup(errors)
	return errors


static func _check_input_timing(errors: PackedStringArray) -> void:
	var charged := false
	for seed_value in 12:
		var driver := Driver.new(1, seed_value)
		driver.advance(120, false)
		if driver.pull_start >= 0 or driver.release_tick >= 0:
			errors.append("bot aimed or shot while its launcher rejected input")
			return
		driver.advance(180)
		if driver.release_tick < 0 or driver.pull_start < 0:
			errors.append("ready bot failed to aim and release")
			return
		var elapsed := (driver.release_tick - driver.pull_start + 1) * DT
		if elapsed + DT < driver.bot.profile.pull_seconds or driver.shot.z <= 0.0 or driver.shot.z > 1.0:
			errors.append("bot bypassed physical pull duration or used invalid power")
			return
		if not is_equal_approx(Vector2(driver.shot.x, driver.shot.y).length(), 1.0):
			errors.append("bot shot must provide a unit direction")
			return
		if driver.shot.w > 0:
			charged = true
			var held_full := (driver.release_tick - driver.full_pull + 1) * DT
			if driver.full_pull < 0 or held_full + DT < driver.shot.w * TUNING.charge_seconds:
				errors.append("bot released charge without holding the full pull")
				return
	if not charged:
		errors.append("none of the seeded bot shots used charged input")


static func _check_perception(errors: PackedStringArray) -> void:
	for level in 3:
		var first := Driver.new(level, 889)
		var second := Driver.new(level, 889)
		first.court.drum_positions.append(Vector2(930, 400))
		second.court.drum_positions.append(Vector2(910, 460))
		second.court.add_item(Vector2(810, 330))
		second.court.positions[0] = Vector2(700, 310)
		first.advance(240)
		second.advance(240)
		if first.release_tick < 0 or first.release_tick != second.release_tick or first.shot != second.shot:
			errors.append("same seed and visible state must give identical shot despite hidden changes")


static func _check_route_choice(errors: PackedStringArray) -> void:
	for level in 3:
		var driver := Driver.new(level, 9)
		driver.view = Vector2(1000, 700)
		driver.court.court_size = Vector2(520, 400)
		driver.court.positions = PackedVector2Array([Vector2(200, 150), Vector2(100, 150)])
		driver.court.drum_positions = PackedVector2Array([Vector2(300, 150)])
		driver.advance(240)
		var direction := Vector2(driver.shot.x, driver.shot.y)
		var direct := absf(direction.angle()) <= deg_to_rad(20.0)
		if driver.release_tick < 0 or direct != (level == 0):
			errors.append("difficulty %d must choose the expected direct or banked approach" % level)


static func _check_combo_and_pickup(errors: PackedStringArray) -> void:
	for level in [1, 2]:
		var driver := Driver.new(level, 89)
		driver.court.velocity = Vector2(650, 0)
		driver.advance(240, true, 1)
		if driver.pull_start >= 0:
			errors.append("bot interrupted a viable scoring combo")
		driver.court.velocity = Vector2.ZERO
		driver.advance(180, true, 1)
		if driver.release_tick < 0:
			errors.append("bot kept waiting after its combo stopped moving")
	var item_driver := Driver.new(2, 91)
	item_driver.court.drum_positions.clear()
	item_driver.court.add_item(Vector2(380, 210))
	for frame in 180:
		item_driver.advance(1)
		if item_driver.pull_start >= 0:
			break
	item_driver.court.pickups.drops.clear()
	for frame in 120:
		item_driver.advance(1)
		if item_driver.cancel_tick >= 0:
			break
	if item_driver.pull_start < 0 or item_driver.cancel_tick < 0 or item_driver.release_tick >= 0:
		errors.append("bot released towards a pickup another seat already claimed")
	var interrupted := Driver.new(1, 25)
	for frame in 180:
		interrupted.advance(1)
		if interrupted.pull_start >= 0:
			break
	interrupted.advance(70, false)
	if interrupted.cancel_tick < 0 or interrupted.release_tick >= 0:
		errors.append("unavailable launcher did not interrupt a pull in progress")
