extends RefCounted
## Presentation and local input for one assigned seat. Scores and positions come from the host.
const Court := preload("res://arena/drum_court.gd")
const Hud := preload("res://ui/drum_hud.gd")
const Wire := preload("res://network/drum_wire.gd")

var wire: Wire
var court: Court
var hud: Hud
var match_id := ""
var seat := 0
var latest: Dictionary = {}
var _from := PackedVector2Array()
var _elapsed := 0.0
var _interval := 1.0 / 20.0
var _next_seq := 1
var _full_pull := false
var _local_wait := 0.0
var _cooldown := 0.8
var _seen_hit := 0

func _init(endpoint: Wire, field: Court, overlay: Hud) -> void:
	wire = endpoint
	court = field
	hud = overlay

func begin(info: Dictionary) -> void:
	match_id = info.id
	seat = info.seat
	_next_seq = int(info.get("last_seq", 0)) + 1
	_seen_hit = 0
	_full_pull = false
	_local_wait = 0.0
	latest.clear()
	_from.clear()
	court.reset_court(0, int(info.count) - 1)
	court.set_viewer(seat)
	court.present_drops([])
	hud.set_online_seat(seat)
	hud.show_play()
	hud.update_standings([])
	hud.show_countdown(3)
	if info.has("snapshot"):
		accept(info.snapshot)

func accept(frame: Dictionary) -> bool:
	if match_id.is_empty() or frame.get("id", match_id) != match_id:
		return false
	var players: Array = frame.seats
	if players.size() != court.seat_count() or (not latest.is_empty() and frame.tick < latest.tick):
		return false
	var first := latest.is_empty()
	for departed: int in frame.get("withdrawn", []):
		court.withdraw_seat(departed)
	_from.resize(players.size())
	for index in players.size():
		_from[index] = players[index].pos if first else court.position_of(index)
	if not first:
		_interval = clampf((int(frame.tick) - int(latest.tick)) / float(Engine.physics_ticks_per_second), 1.0 / 60.0, 0.15)
	var mine: Dictionary = players[seat]
	if not first:
		var previous: Dictionary = latest.seats[seat]
		if float(mine.grow) > float(previous.grow) + 0.01:
			hud.show_pickup(&"grow")
		if float(mine.speed) > float(previous.speed) + 0.01:
			hud.show_pickup(&"speed")
	if bool(frame.ice) != court.ice:
		court.set_ice(frame.ice)
	court.present_drops(frame.drops)
	var rows: Array[Dictionary] = []
	rows.assign(frame.standings)
	hud.update_standings(rows)
	hud.update_status(frame.left, mine.score, mine.combo, mine.best_combo, frame.ice)
	hud.update_items(mine.grow, mine.speed)
	hud.show_countdown(frame.ready)
	for hit: Dictionary in frame.hits:
		if hit.serial <= _seen_hit:
			continue
		_seen_hit = hit.serial
		if first or int(frame.tick) - int(hit.tick) > 20:
			continue
		court.present_hit(hit.drum, hit.combo, hit.points)
		if hit.seat == seat:
			hud.hit_feedback(hit.combo, hit.points)
		else:
			var distance := Vector2(mine.pos).distance_to(court.drum_positions[hit.drum])
			if distance < 580.0:
				hud.other_drum_hit(hit.combo, 1.0 - distance / 580.0)
	latest = frame
	_elapsed = 0.0
	if first:
		advance(0.0)
	return true

func advance(delta: float) -> void:
	_local_wait = maxf(0.0, _local_wait - delta)
	if latest.is_empty():
		return
	var server_wait := maxf(0.0, (int(latest.seats[seat].next) - int(latest.tick)) / float(Engine.physics_ticks_per_second) - _elapsed)
	court.show_cooldown(clampf(maxf(server_wait, _local_wait) / maxf(_cooldown, 0.001), 0.0, 1.0), seat)
	_elapsed += delta
	var blend := clampf(_elapsed / _interval, 0.0, 1.0)
	for index in _from.size():
		var data: Dictionary = latest.seats[index]
		court.present_ball(index, _from[index].lerp(data.pos, blend), data.vel, data.radius, delta)
	court.animate_drums(delta)

func can_aim() -> bool:
	return not latest.is_empty() and latest.ready == 0 and not latest.finished and _local_wait <= 0.0 and latest.tick >= latest.seats[seat].next

func aim(direction: Vector2, power: float, charge: float) -> void:
	court.aim_seat(seat, direction, power, charge)
	if is_equal_approx(power, 1.0) and not _full_pull:
		_full_pull = true
		wire.send_request("pull_full", {"id": match_id, "seq": _next_seq})
	elif power < 1.0 and _full_pull:
		# Sling clears its arrow before emitting release in the same event.
		# A completed shot consumes this sequence before the deferred cancel runs.
		_full_pull = false
		_cancel_full.call_deferred(_next_seq, match_id)

func _cancel_full(seq: int, id: String) -> void:
	if seq == _next_seq and id == match_id and not _full_pull:
		wire.send_request("pull_cancel", {"id": id, "seq": seq})

func shoot(direction: Vector2, power: float, charge: float, cooldown: float) -> void:
	if not can_aim():
		return
	wire.send_request("shot", {"id": match_id, "seq": _next_seq, "direction": direction, "power": power, "charge": charge})
	_next_seq += 1
	_full_pull = false
	_cooldown = cooldown
	_local_wait = cooldown
	hud.play_launch()
