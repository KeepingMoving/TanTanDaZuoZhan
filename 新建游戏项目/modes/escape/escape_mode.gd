extends RefCounted
## The court suspends crossing balls at the boundary. Resolve all those seats together.
const EscapeTuning := preload("res://modes/escape/escape_tuning.gd")
const DefaultTuning := preload("res://modes/escape/escape_tuning.tres")
const EscapeBot := preload("res://modes/escape/escape_bot.gd")

var settings: EscapeTuning = DefaultTuning
var center := Vector2.ZERO
var size := Vector2.ZERO
var radius := 0.0
var initial_radius := 0.0
var lives := PackedInt32Array()
var respawns := PackedInt32Array()
var protected_left := PackedFloat32Array()
var survival := PackedFloat64Array()
var reason := ""
var elapsed := 0.0
var duration: int
var _targets := PackedVector2Array()
var _pending := PackedByteArray()
var _pre_clear_lives := PackedInt32Array()

func _init(config: Resource, seat_count: int) -> void:
	duration = maxi(1, mini(config.round_seconds, settings.round_seconds))
	lives.resize(seat_count)
	respawns.resize(seat_count)
	protected_left.resize(seat_count)
	survival.resize(seat_count)
	_pending.resize(seat_count)

func start(court: Node2D, seed_value: int) -> void:
	size = court.court_size
	center = size * 0.5
	initial_radius = 0.0
	for vertex: Vector2 in court.outline:
		initial_radius = maxf(initial_radius, center.distance_to(vertex))
	_targets = PackedVector2Array([Vector2(0, initial_radius)])
	for point in settings.intermediate_targets:
		var target := Vector2(point.x, point.y * initial_radius)
		if target.x > _targets[-1].x and target.x < settings.round_seconds and target.y > 0 and target.y < _targets[-1].y:
			_targets.append(target)
	_targets.append(Vector2(settings.round_seconds, 0))
	radius = initial_radius
	elapsed = 0
	reason = ""
	lives.fill(settings.starting_lives)
	respawns.fill(0)
	protected_left.fill(0.0)
	survival.fill(0.0)
	_pending.fill(0)
	_pre_clear_lives.clear()
	court.set_exit_circle(center, radius)
	court.start_transient_drums(seed_value)
	if not court.seat_exited.is_connected(_on_crossing):
		court.seat_exited.connect(_on_crossing)
	for seat in lives.size():
		if center.distance_to(court.position_of(seat)) + court.radius_of(seat) > radius:
			var point: Vector2 = court.find_respawn(seat, center, radius)
			if point.is_finite():
				court.respawn_seat(seat, point, 0.0)
			else:
				lives[seat] = 0
				court.withdraw_seat(seat)

func _timeline_time(time: float) -> float:
	return time * settings.round_seconds / (duration * settings.close_fraction)

func _target_at(timeline_time: float) -> int:
	for i in range(1, _targets.size() - 1):
		if timeline_time < _targets[i].x:
			return i
	return _targets.size() - 1

func radius_at(time: float) -> float:
	var timeline_time := _timeline_time(time)
	var stage := _target_at(timeline_time)
	var start := _targets[stage - 1]
	var end := _targets[stage]
	return lerpf(start.y, end.y, clampf(inverse_lerp(start.x, end.x, timeline_time), 0.0, 1.0))

func before_step(court: Node2D, _delta: float, time: float, _left: float) -> void:
	if finished():
		return
	elapsed = time
	radius = radius_at(time)
	for seat in lives.size():
		if lives[seat] > 0:
			survival[seat] = time
	if radius <= 0.0 or _zone_is_solid(court):
		_pre_clear_lives = lives.duplicate()
		for seat in lives.size():
			if can_play(seat):
				court.withdraw_seat(seat)
		lives.fill(0)
		protected_left.fill(0.0)
		reason = "zone_closed"
		return
	court.set_exit_circle(center, radius)

func _zone_is_solid(court: Node2D) -> bool:
	# When the circle is small enough to fit inside a bumper it lies completely
	# within the arena. Our solid bumpers never overlap.
	if radius > court.drum_radius:
		return false
	for drum: Vector2 in court.drum_positions:
		if center.distance_to(drum) + radius <= court.drum_radius:
			return true
	return false

func _on_crossing(seat: int) -> void:
	if can_play(seat):
		_pending[seat] = 1

func after_step(court: Node2D, _delta: float, _time: float, left: float) -> void:
	if finished():
		return
	if left <= 0:
		reason = "time_up"
		return
	# Deduct the entire batch before searching for any respawn or declaring a winner.
	for seat in lives.size():
		if _pending[seat] and can_play(seat):
			lives[seat] -= 1
			if lives[seat] == 0:
				court.withdraw_seat(seat)
	for seat in lives.size():
		if _pending[seat] and can_play(seat):
			var point: Vector2 = court.find_respawn(seat, center, radius)
			if point.is_finite():
				court.respawn_seat(seat, point, settings.protection_seconds)
				respawns[seat] += 1
			else:
				lives[seat] = 0
				court.withdraw_seat(seat)
		protected_left[seat] = court.protection_of(seat) if can_play(seat) else 0.0
	_pending.fill(0)
	var alive := 0
	for remaining in lives:
		if remaining > 0:
			alive += 1
	if alive == 0:
		reason = "all_out"
	elif alive == 1 and lives.size() > 1:
		reason = "last_survivor"

func withdraw_seat(seat: int) -> void:
	if can_play(seat):
		lives[seat] = 0
		protected_left[seat] = 0.0
		_pending[seat] = 0

func can_play(seat: int) -> bool:
	return seat >= 0 and seat < lives.size() and lives[seat] > 0

func finished() -> bool:
	return not reason.is_empty()

func standings() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for seat in lives.size():
		var rank_lives := _pre_clear_lives[seat] if not _pre_clear_lives.is_empty() else lives[seat]
		rows.append({"seat": seat, "name": "选手 %d" % (seat + 1), "score": lives[seat],
				"best_combo": 0, "rank_lives": rank_lives, "survival": survival[seat],
				"eliminated": not can_play(seat)})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.rank_lives != b.rank_lives:
			return a.rank_lives > b.rank_lives
		if finished() and a.survival != b.survival:
			return a.survival > b.survival
		return a.seat < b.seat)
	var rank := 1
	for i in rows.size():
		if i > 0 and (rows[i].rank_lives != rows[i - 1].rank_lives
				or (finished() and rows[i].survival != rows[i - 1].survival)):
			rank = i + 1
		rows[i].rank = rank
	return rows

func snapshot(_full: bool = true) -> Dictionary:
	var stage := _target_at(_timeline_time(elapsed))
	return {"center": center, "radius": radius, "size": size, "initial_radius": initial_radius,
			"phase": "shrinking", "stage": stage, "next_radius": _targets[stage].y, "lives": lives.duplicate(),
			"respawns": respawns.duplicate(), "protected_left": protected_left.duplicate(),
			"survival": survival.duplicate(), "reason": reason}

func make_bot(seat: int, difficulty: int, seed_value: int, tuning: Resource) -> RefCounted:
	var bot := EscapeBot.new()
	bot.configure(seat, difficulty, seed_value, tuning, self)
	return bot
