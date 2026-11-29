extends RefCounted
## One authoritative round. The lobby owns participants, reconnects and RPC transport.
const Court := preload("res://arena/drum_court.gd")
const Rules := preload("res://modes/drum/drum_round.gd")
const Tuning := preload("res://modes/drum/drum_tuning.gd")

var court := Court.new()
var rules: Rules
var ready_ticks: int
var tuning: Tuning
var _recent_hits: Array[Dictionary] = []
var _event_serial := 0

func _init(config: Tuning, seats: int, seed_value: int, tick_rate: int = 60) -> void:
	tuning = config
	court.configure(config)
	court.reset_court(seed_value, seats - 1)
	court.distribute_online_pickups(seed_value)
	rules = Rules.new(config, tick_rate, seats)
	ready_ticks = config.ready_seconds * tick_rate
	court.seat_drum_hit.connect(_on_hit)
	if rules.is_ice():
		court.set_ice(true)

func advance(delta: float) -> void:
	if ready_ticks > 0:
		ready_ticks -= 1
		return
	if finished():
		return
	rules.advance_tick()
	if not finished():
		if court.ice != rules.is_ice():
			court.set_ice(rules.is_ice())
		court.step(delta)

func submit_shot(seat: int, dir: Vector2, power: float, charge: float) -> bool:
	if not court.is_seat_active(seat) or ready_ticks > 0 or not dir.is_finite() or dir.is_zero_approx() or not is_finite(power) or not is_finite(charge):
		return false
	if power <= 0.0 or power > 1.0 or charge < 0.0 or charge > 1.0 or not rules.begin_launch(seat):
		return false
	var speed := tuning.max_speed * power
	if is_equal_approx(power, 1.0):
		speed *= 1.0 + tuning.charge_bonus * charge
	court.launch_seat(seat, dir.normalized(), speed)
	return true

func finished() -> bool:
	return rules.finished()

func _on_hit(seat: int, drum: int) -> void:
	if not court.is_seat_active(seat):
		return
	var points := rules.record_hit(seat)
	if points > 0:
		_event_serial += 1
		_recent_hits.append({"serial": _event_serial, "tick": rules.tick, "seat": seat, "drum": drum,
				"combo": rules.seats[seat].combo, "points": points})
		if _recent_hits.size() > 12:
			_recent_hits.pop_front()

func snapshot() -> Dictionary:
	while not _recent_hits.is_empty() and rules.tick - int(_recent_hits[0].tick) > rules.ticks_per_second:
		_recent_hits.pop_front()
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
	var table := rules.standings()
	for row in table:
		row.name = "选手 %d" % (int(row.seat) + 1)
	return {"tick": rules.tick, "ready": ceili(float(ready_ticks) / rules.ticks_per_second),
			"left": rules.seconds_left(), "ice": court.ice, "finished": finished(), "seats": seats,
			"standings": table, "drops": drops, "hits": _recent_hits.duplicate()}

func dispose() -> void:
	if is_instance_valid(court):
		court.free()
