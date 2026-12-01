extends RefCounted
## Shared fixed-step authority for local practice and hosted matches.
signal drum_scored(seat: int, drum: int, combo: int, points: int)
signal unscored_drum_struck(seat: int, point: Vector2)
const Court := preload("res://arena/drum_court.gd")
const Rules := preload("res://modes/drum/drum_round.gd")
const Tuning := preload("res://modes/drum/drum_tuning.gd")
const Modes := preload("res://modes/match_modes.gd")
const DrumBot := preload("res://bots/drum_bot.gd")

var court: Court
var mode: String
var variant_rules: RefCounted
var _owns_court: bool
var rules: Rules
var ready_ticks: int
var launch_revision := 0
var automatic_spawns := true
var tuning: Tuning
var _recent_hits: Array[Dictionary] = []
var _event_serial := 0
var _recent_impacts: Array[Array] = []
var _impact_serial := 0
var _recent_cues: Array[Dictionary] = []
var _cue_serial := 0
var _roster := PackedStringArray()
var quick_bots: Array[RefCounted] = []
var _first_bot := 0
var _bump_rng := RandomNumberGenerator.new()
var _next_bump_tick := 0

const BOT_VIEW := Vector2(1152, 648)

func _init(config: Tuning, seats: int, seed_value: int, tick_rate: int = 60,
		mode_id: String = "drum", existing_court: Court = null, layout_index := 0) -> void:
	tuning = config
	mode = mode_id
	_owns_court = existing_court == null
	court = Court.new() if _owns_court else existing_court
	if _owns_court:
		court.render_vfx = false
		court.configure(config)
		court.impact_resolved.connect(_on_impact)
		court.pair_bumped.connect(_on_pair_bump)
		court.seat_item_collected.connect(_on_pickup)
	court.reset_court(seed_value, seats - 1, layout_index, mode == "drum")
	if _owns_court:
		court.distribute_online_pickups(seed_value)
	rules = Rules.new(config, tick_rate, seats)
	ready_ticks = config.ready_seconds * tick_rate
	variant_rules = Modes.make_rules(mode, config, seats)
	if mode == "escape":
		rules.round_seconds = variant_rules.duration
	if variant_rules != null:
		variant_rules.start(court, seed_value)
		court.transient_drum_hit.connect(_on_transient_hit)
	else:
		court.seat_drum_hit.connect(_on_hit)
		if rules.is_ice():
			court.set_ice(true)

func make_bot(seat: int, difficulty: int, seed_value: int) -> RefCounted:
	if variant_rules != null:
		return variant_rules.make_bot(seat, difficulty, seed_value, tuning)
	var bot := DrumBot.new()
	bot.configure(seat, difficulty, seed_value, tuning)
	return bot

func configure_quick_bots(first_seat: int, match_seed: int) -> void:
	_first_bot = first_seat
	_bump_rng.seed = match_seed
	for seat in range(first_seat, rules.seats.size()):
		var expert := seat == first_seat
		var bot := make_bot(seat, 2 if expert else 1, match_seed + seat * 104729)
		if expert:
			# Keep the deeper route search, but give others time and space to react.
			bot.profile = bot.profile.duplicate()
			bot.profile.reaction_seconds *= 1.45
			bot.profile.error_degrees = 6.0
		bot.released.connect(_release_bot.bind(seat))
		quick_bots.append(bot)

func _step_quick_bots(delta: float) -> void:
	for index in quick_bots.size():
		var seat := _first_bot + index
		quick_bots[index].step(delta, court, can_launch(seat), rules.seats[seat].combo, BOT_VIEW)

func _release_bot(direction: Vector2, power: float, charge: float, seat: int) -> void:
	if seat == _first_bot + 1 and rules.tick >= _next_bump_tick:
		# An occasional nearby nudge instead of another perfect scoring shot.
		if _bump_rng.randf() < 0.28:
			var bump := _nearby_bump(seat, direction)
			if not bump.is_zero_approx():
				direction = bump
				power = minf(power, 0.78)
				charge = 0.0
				_next_bump_tick = rules.tick + 7 * rules.ticks_per_second
	submit_shot(seat, direction, power, charge)

func _nearby_bump(seat: int, intended: Vector2) -> Vector2:
	var origin := court.position_of(seat)
	if mode == "escape" and origin.distance_to(variant_rules.center) > variant_rules.radius * 0.62:
		return Vector2.ZERO
	var closest := 200.0
	var direction := Vector2.ZERO
	for rival in court.seat_count():
		if rival == seat or not court.is_seat_active(rival) or court.protection_of(rival) > 0.0:
			continue
		var offset := court.position_of(rival) - origin
		var distance := offset.length()
		if distance > 0.0 and distance < closest and intended.dot(offset / distance) > 0.55:
			closest = distance
			direction = offset / distance
	return direction

func can_launch(seat: int) -> bool:
	return can_aim(seat) and rules.can_launch(seat)

func can_aim(seat: int) -> bool:
	return ready_ticks == 0 and not finished() and court.is_seat_active(seat) and (variant_rules == null or variant_rules.can_play(seat))

## A guided match can hold the mode clock at a playable moment while physics,
## cooldowns and every participant's inputs continue on the normal fixed tick.
func advance(delta: float, handle_controls: Callable = Callable(), mode_time := -1.0) -> void:
	if ready_ticks > 0:
		ready_ticks -= 1
		return
	if finished():
		return
	rules.advance_tick()
	var elapsed := mode_time if mode_time >= 0.0 else float(rules.tick) / rules.ticks_per_second
	var left := maxf(0.0, rules.round_seconds - elapsed)
	if variant_rules != null:
		variant_rules.before_step(court, delta, elapsed, left)
	if not rules.finished():
		if mode == "drum" and court.ice != rules.is_ice():
			court.set_ice(rules.is_ice())
		if handle_controls.is_valid():
			handle_controls.call(delta)
		_step_quick_bots(delta)
		court.step(delta, automatic_spawns)
	if variant_rules != null:
		variant_rules.after_step(court, delta, elapsed, left)

func submit_shot(seat: int, dir: Vector2, power: float, charge: float) -> bool:
	if not can_launch(seat) or not dir.is_finite() or dir.is_zero_approx() or not is_finite(power) or not is_finite(charge):
		return false
	if power <= 0.0 or power > 1.0 or charge < 0.0 or charge > 1.0 or not rules.begin_launch(seat):
		return false
	court.launch_seat(seat, dir.normalized(), tuning.shot_speed(power, charge))
	launch_revision += 1
	return true

func finished() -> bool:
	return rules.finished() or (variant_rules != null and variant_rules.finished())

func withdraw(seat: int) -> void:
	court.withdraw_seat(seat)
	if variant_rules != null:
		variant_rules.withdraw_seat(seat)

func set_roster(names: PackedStringArray) -> void:
	_roster = names.duplicate()
	for seat in _roster.size():
		court.set_seat_name(seat, _roster[seat])

func standings() -> Array[Dictionary]:
	var rows: Array[Dictionary] = rules.standings() if variant_rules == null else variant_rules.standings()
	for row in rows:
		if row.seat < _roster.size():
			row.name = _roster[row.seat]
		if row.get("eliminated", false) and (not finished() or row.get("rank_lives", 0) == 0):
			row.status = "eliminated"
	return rows

func _on_transient_hit(seat: int, point: Vector2) -> void:
	unscored_drum_struck.emit(seat, point)
	_event_serial += 1
	_recent_hits.append({"serial": _event_serial, "tick": rules.tick, "seat": seat, "pos": point})
	if _recent_hits.size() > 12:
		_recent_hits.pop_front()

# Short overlap across snapshots lets a lost packet recover without replaying old bursts.
func _on_impact(seat: int, point: Vector2, normal: Vector2) -> void:
	_impact_serial += 1
	_recent_impacts.append([_impact_serial, rules.tick, seat, point, normal])
	if _recent_impacts.size() > 12:
		_recent_impacts.pop_front()

func _on_pair_bump(first: int, second: int, speed: float) -> void:
	_record_cue({"seat": first, "other": second, "speed": roundi(speed)})

func _on_pickup(seat: int, kind: StringName) -> void:
	_record_cue({"seat": seat, "pickup": String(kind)})

func _record_cue(cue: Dictionary) -> void:
	_cue_serial += 1
	cue.serial = _cue_serial
	cue.tick = rules.tick
	_recent_cues.append(cue)
	if _recent_cues.size() > 48:
		_recent_cues.pop_front()

func _on_hit(seat: int, drum: int) -> void:
	if not court.is_seat_active(seat):
		return
	var points := rules.record_hit(seat)
	if points > 0:
		_event_serial += 1
		drum_scored.emit(seat, drum, rules.seats[seat].combo, points)
		_recent_hits.append({"serial": _event_serial, "tick": rules.tick, "seat": seat, "drum": drum,
				"combo": rules.seats[seat].combo, "points": points, "ice": rules.is_ice(),
				"launch": rules.seats[seat].launches})
		if _recent_hits.size() > 12:
			_recent_hits.pop_front()
	else:
		_on_transient_hit(seat, court.drum_positions[drum])

func snapshot(full: bool = true) -> Dictionary:
	while not _recent_hits.is_empty() and rules.tick - int(_recent_hits[0].tick) > rules.ticks_per_second:
		_recent_hits.pop_front()
	while not _recent_cues.is_empty() and rules.tick - int(_recent_cues[0].tick) > rules.ticks_per_second * 0.5:
		_recent_cues.pop_front()
	var seats: Array[Dictionary] = []
	for id in rules.seats.size():
		var score := rules.seats[id]
		var effects := court.effects_of(id)
		seats.append({"pos": court.position_of(id), "vel": court.velocity_of(id), "radius": court.radius_of(id),
				"grow": effects.x, "speed": effects.y, "score": score.score, "combo": score.combo,
				"best_combo": score.best_combo, "launches": score.launches, "next": score.next_launch_tick})
	var drops: Array = []
	for drop in court.pickups.drops:
		drops.append([drop.position, String(drop.kind)])
	var table := standings()
	for row in table:
		seats[row.seat].score = row.score
	var frame := {"mode": mode, "tick": rules.tick, "ready": ceili(float(ready_ticks) / rules.ticks_per_second),
			"left": rules.seconds_left(), "ice": court.ice, "finished": finished(), "seats": seats,
			"standings": table, "drops": drops, "hits": _recent_hits.duplicate(), "cues": _recent_cues.duplicate()}
	if full:
		frame["layout_index"] = court.layout_index
		if mode == "drum":
			frame["ice_multiplier"] = tuning.ice_multiplier
	while not _recent_impacts.is_empty() and rules.tick - int(_recent_impacts[0][1]) > rules.ticks_per_second * 0.25:
		_recent_impacts.pop_front()
	if not _recent_impacts.is_empty():
		frame["impacts"] = _recent_impacts.duplicate()
	if variant_rules != null:
		frame["drums"] = court.drum_positions.duplicate()
		if mode == "escape" or full:
			frame["mode_state"] = variant_rules.snapshot(true)
		frame["frenzy"] = mode == "paint" and rules.is_ice()
	return frame

func dispose() -> void:
	quick_bots.clear()
	if is_instance_valid(court) and court.transient_drum_hit.is_connected(_on_transient_hit):
		court.transient_drum_hit.disconnect(_on_transient_hit)
	if is_instance_valid(court) and court.seat_drum_hit.is_connected(_on_hit):
		court.seat_drum_hit.disconnect(_on_hit)
	variant_rules = null
	if _owns_court and is_instance_valid(court):
		court.free()
