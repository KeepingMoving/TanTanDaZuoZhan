extends RefCounted
## Observes the drum court from one seat. Only the shared match can accept a shot.

signal aim_changed(direction: Vector2, power: float, charge: float)
signal released(direction: Vector2, power: float, charge: float)

const Profile := preload("res://bots/drum_bot_profile.gd")
const Layout := preload("res://arena/arena_layout.gd")
const Contact := preload("res://arena/sweep_contact.gd")
const PRESETS := [preload("res://bots/easy.tres"), preload("res://bots/normal.tres"), preload("res://bots/hard.tres")]

class Observation:
	var origin: Vector2
	var bounds: Rect2
	var view: Rect2
	var drum_reach: float
	var own_radius: float
	var launch_scale: float
	var drag: float
	var drums := PackedVector2Array()
	var rivals: Array[Vector3] = []  # Center x/y and combined contact radius.
	var drops := PackedVector2Array()
	var geometry: Layout
	var rail_hit := Contact.new()

	func can_travel(start: Vector2, end: Vector2) -> bool:
		if not bounds.has_point(end):
			return false
		if geometry == null or geometry.rectangular:
			return true
		rail_hit.reset(1.0)
		geometry.sweep(rail_hit, start, end - start, own_radius, 0)
		return rail_hit.kind == Contact.Kind.NONE

var profile: Profile
var _seat: int
var _config: Resource
var _random := RandomNumberGenerator.new()
var _wait := 0.0
var _aiming := false
var _elapsed := 0.0
var _power := 1.0
var _charge_goal := 0.0
var _aim_at := Vector2.ZERO
var _item_target := Vector2.INF
var _error := 0.0


func configure(seat: int, difficulty: int, seed_value: int, tuning: Resource) -> void:
	_seat = seat
	_config = tuning
	profile = PRESETS[clampi(difficulty, 0, PRESETS.size() - 1)]
	_random.seed = seed_value + seat * 7919
	_aiming = false
	_wait = _reaction_delay()


func step(delta: float, court: Object, can_launch: bool, combo: int, visible_size: Vector2) -> void:
	if not can_launch:
		if _aiming:
			_cancel()
		_wait = maxf(0.0, _wait - delta)
		return
	if _aiming:
		_advance_pull(delta, court, visible_size)
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = _reaction_delay()
	var scene := _observe(court, visible_size)
	var velocity: Vector2 = court.velocity_of(_seat)
	# A live combo is worth preserving if the current trajectory has another hit.
	if profile.contact_budget > 1 and combo > 0 and velocity.length() > 100.0:
		var glide := velocity.length_squared() / (2.0 * scene.drag)
		if _route_value(scene, velocity.normalized(), glide) >= 8.0:
			return
	_choose_shot(scene)
	_elapsed = 0.0
	_aiming = true
	aim_changed.emit(Vector2.ZERO, 0.0, 0.0)


func _reaction_delay() -> float:
	return profile.reaction_seconds * _random.randf_range(0.8, 1.35)


func _observe(court: Object, visible_size: Vector2) -> Observation:
	var scene := Observation.new()
	scene.origin = court.position_of(_seat)
	scene.own_radius = court.radius_of(_seat)
	scene.launch_scale = court.launch_multiplier_of(_seat)
	scene.bounds = Rect2(Vector2.ONE * scene.own_radius,
			Vector2(court.court_size) - Vector2.ONE * 2.0 * scene.own_radius)
	scene.geometry = court.get("geometry")
	scene.view = Rect2(scene.origin - visible_size * 0.5, visible_size)
	scene.drum_reach = scene.own_radius + float(court.drum_radius)
	scene.drag = float(_config.ice_drag) if court.ice else float(_config.floor_drag)
	for center: Vector2 in court.drum_positions:
		if scene.view.has_point(center):
			scene.drums.append(center)
	for seat in court.seat_count():
		if seat != _seat:
			var center: Vector2 = court.position_of(seat)
			if scene.view.has_point(center):
				scene.rivals.append(Vector3(center.x, center.y, scene.own_radius + float(court.radius_of(seat))))
	for drop in court.pickups.drops:
		if scene.view.has_point(drop.position):
			scene.drops.append(drop.position)
	return scene


func _choose_shot(scene: Observation) -> void:
	var targets: Array[Vector2] = []
	for center in scene.drums:
		targets.append(center)
	targets.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return scene.origin.distance_squared_to(a) < scene.origin.distance_squared_to(b))
	_power = _random.randf_range(profile.minimum_power, 1.0)
	_charge_goal = 0.0
	if _random.randf() < 0.25 + 0.10 * profile.contact_budget:
		_power = 1.0
		_charge_goal = _random.randf_range(0.45, 1.0)
	var speed := _power * float(_config.max_speed) * scene.launch_scale * (1.0 + _charge_goal * float(_config.charge_bonus))
	var reach := speed * speed / (2.0 * scene.drag)
	var candidates := PackedVector2Array()
	for index in mini(targets.size(), profile.target_budget):
		var target := targets[index]
		candidates.append(target)
		if profile.contact_budget > 1:
			_append_wall_aims(candidates, target, scene)
		if profile.contact_budget >= 3:
			# Offset impact points change the outgoing normal and open two-drum routes.
			var side := scene.origin.direction_to(target).orthogonal() * scene.drum_reach * 0.48
			candidates.append(target + side)
			candidates.append(target - side)
	if profile.contact_budget > 1 or candidates.is_empty():
		candidates.append_array(scene.drops)
	var best := -INF
	_item_target = Vector2.INF
	for target in candidates:
		var direction := scene.origin.direction_to(target)
		if direction.is_zero_approx():
			continue
		var value := _route_value(scene, direction, reach)
		# Prefer nearby opportunities when projected yields are equal.
		value -= minf(2.0, scene.origin.distance_to(target) / 1200.0)
		if value > best:
			best = value
			_aim_at = target
	if best == -INF:
		var inward := scene.origin.direction_to(scene.bounds.get_center())
		if inward.is_zero_approx():
			inward = Vector2.RIGHT
		_aim_at = scene.origin + inward.rotated(_random.randf_range(-0.65, 0.65)) * 230.0
	elif scene.drops.has(_aim_at):
		_item_target = _aim_at
	_error = deg_to_rad(profile.error_degrees) * _random.randf_range(-1.0, 1.0)


func _append_wall_aims(candidates: PackedVector2Array, target: Vector2, scene: Observation) -> void:
	if scene.geometry != null and not scene.geometry.rectangular:
		var rails := scene.geometry
		for i in rails.points.size():
			var normal := rails.inward[i]
			var start := rails.points[i] + normal * scene.own_radius
			var depth := (target - start).dot(normal)
			var mirror := target - normal * 2.0 * depth
			var denominator := (scene.origin - mirror).dot(normal)
			if depth <= 0.0 or denominator <= 0.0:
				continue
			var fraction := (scene.origin - start).dot(normal) / denominator
			var bank := scene.origin.lerp(mirror, fraction)
			var along := (bank - start).dot(normal.orthogonal())
			if fraction > 0.0 and fraction < 1.0 and along >= 0.0 and along <= rails.lengths[i] and scene.view.has_point(bank):
				candidates.append(mirror)
		return
	for axis in 2:
		for wall: float in [scene.bounds.position[axis], scene.bounds.end[axis]]:
			var mirror := target
			mirror[axis] = 2.0 * wall - target[axis]
			var span := mirror[axis] - scene.origin[axis]
			if absf(span) < 0.01:
				continue
			var t := (wall - scene.origin[axis]) / span
			var bank := scene.origin.lerp(mirror, t)
			if t > 0.0 and t < 1.0 and scene.view.has_point(bank) and scene.bounds.grow(0.1).has_point(bank):
				candidates.append(mirror)


# Trace a small number of geometric contacts against currently visible circles.
# This only ranks ideas; actual movement always uses the court's physics.
func _route_value(scene: Observation, direction: Vector2, remaining: float) -> float:
	var pos := scene.origin
	var value := 0.0
	var hits := 0
	var rewarded_drop := false
	for contact in profile.contact_budget:
		var distance := remaining
		var normal := Vector2.ZERO
		var drum := false
		if scene.geometry != null and not scene.geometry.rectangular:
			scene.rail_hit.reset(distance)
			scene.geometry.sweep(scene.rail_hit, pos, direction, scene.own_radius, 0)
			if scene.rail_hit.kind == Contact.Kind.WALL and scene.view.has_point(pos + direction * scene.rail_hit.time):
				distance = scene.rail_hit.time
				normal = scene.rail_hit.normal
		else:
			for axis in 2:
				if absf(direction[axis]) < 0.0001:
					continue
				var wall := scene.bounds.end[axis] if direction[axis] > 0.0 else scene.bounds.position[axis]
				var travel := (wall - pos[axis]) / direction[axis]
				if travel >= 0.0 and travel < distance and scene.view.has_point(pos + direction * travel):
					distance = travel
					normal = Vector2.ZERO
					normal[axis] = -signf(direction[axis])
		for center in scene.drums:
			var travel := _circle_distance(pos, direction, center, scene.drum_reach)
			if travel < distance:
				distance = travel
				normal = (pos + direction * travel - center).normalized()
				drum = true
		var end := pos + direction * distance
		var blocked := false
		for rival in scene.rivals:
			var travel := _circle_distance(pos, direction, Vector2(rival.x, rival.y), rival.z)
			if travel < distance:
				distance = travel
				end = pos + direction * distance
				blocked = true
		if not rewarded_drop:
			for pickup in scene.drops:
				if _circle_distance(pos, direction, pickup, scene.own_radius + 23.0) <= distance:
					value += 6.0
					rewarded_drop = true
					break
		if blocked:
			return value - 3.0
		if normal == Vector2.ZERO:
			break
		if drum:
			hits += 1
			value += 10.0 * hits
		direction = direction.bounce(normal)
		pos = end + normal * 0.1
		remaining = (remaining - distance) * float(_config.bounce_retention) ** 2
	return value


func _circle_distance(origin: Vector2, direction: Vector2, center: Vector2, radius: float) -> float:
	var offset := center - origin
	var along := offset.dot(direction)
	var discriminant := radius * radius - offset.length_squared() + along * along
	if along <= 0.0 or discriminant <= 0.0:
		return INF
	return maxf(0.0, along - sqrt(discriminant))


func _advance_pull(delta: float, court: Object, visible_size: Vector2) -> void:
	var origin: Vector2 = court.position_of(_seat)
	_elapsed += delta
	var power := _power * minf(_elapsed / profile.pull_seconds, 1.0)
	var charge := 0.0
	if _power == 1.0:
		charge = clampf((_elapsed - profile.pull_seconds) / float(_config.charge_seconds), 0.0, _charge_goal)
	var direction := origin.direction_to(_aim_at).rotated(_error)
	aim_changed.emit(direction, power, charge)
	if _elapsed < profile.pull_seconds + _charge_goal * float(_config.charge_seconds):
		return
	if _item_target != Vector2.INF:
		var visible := Rect2(origin - visible_size * 0.5, visible_size)
		var available := false
		for drop in court.pickups.drops:
			if visible.has_point(drop.position) and drop.position == _item_target:
				available = true
				break
		if not available:
			_cancel()
			return
	_cancel()
	if not direction.is_zero_approx():
		released.emit(direction, power, charge)


func _cancel() -> void:
	_aiming = false
	aim_changed.emit(Vector2.ZERO, 0.0, 0.0)
