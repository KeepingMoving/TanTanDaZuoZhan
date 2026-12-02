extends RefCounted
## Presentation and local input for one assigned seat. Scores and positions come from the host.
const Court := preload("res://arena/drum_court.gd")
const Catalog := preload("res://cosmetics/catalog.tres")
const Hud := preload("res://ui/drum_hud.gd")
const Wire := preload("res://network/drum_wire.gd")
const ModeWorld := preload("res://modes/mode_world.gd")
const LocalShotMotion := preload("res://network/local_shot_motion.gd")
const Tuning := preload("res://modes/drum/drum_tuning.gd")
const DefaultTuning := preload("res://modes/drum/drum_tuning.tres")
signal seat_reset

# The authority normally sends a sample every three ticks. A short playout
# buffer preserves both sides of a bounce when WebSocket delivers packets together.
const MOTION_BUFFER_SECONDS := 0.10
const MOTION_RESET_SECONDS := 0.30
var wire: Wire
var court: Court
var hud: Hud
var match_id := ""
var seat := 0
var mode := "drum"
var world := ModeWorld.new()
var focus_seat := 0
var _awaiting_board := false
var latest: Dictionary = {}
var _motion_frames: Array[Dictionary] = []
var _motion_tick := 0.0
var _motion_delay := MOTION_BUFFER_SECONDS
var _respawn_ticks := PackedInt64Array()
var _elapsed := 0.0
var _next_seq := 1
var _full_pull := false
var _local_wait := 0.0
var _cooldown := 0.8
var _launches_at_release := -1
var _seen_hit := 0
var _seen_impact := 0
var _seen_cue := 0
var _tuning: Tuning
var _local_motion := LocalShotMotion.new()
var _seat_motion: Array[LocalShotMotion] = []

func _init(endpoint: Wire, field: Court, overlay: Hud, config: Tuning = DefaultTuning) -> void:
	wire = endpoint
	court = field
	hud = overlay
	_tuning = config

func begin(info: Dictionary) -> void:
	match_id = info.id
	seat = info.seat
	mode = info.get("mode", "drum")
	focus_seat = seat
	_awaiting_board = false
	_next_seq = int(info.get("last_seq", 0)) + 1
	_seen_hit = 0
	_seen_impact = 0
	_seen_cue = 0
	_full_pull = false
	_local_wait = 0.0
	_launches_at_release = -1
	_local_motion.clear()
	_seat_motion.clear()
	for index in int(info.count):
		_seat_motion.append(_local_motion if index == seat else LocalShotMotion.new())
	latest = {}
	_motion_frames.clear()
	_motion_delay = MOTION_BUFFER_SECONDS
	_respawn_ticks.resize(int(info.count))
	_respawn_ticks.fill(-1)
	var layout_index := int(info.get("snapshot", {}).get("layout_index", 0))
	court.reset_court(0, int(info.count) - 1, layout_index, mode == "drum")
	court.set_viewer(seat)
	world.attach(court, mode)
	court.present_drops([])
	hud.set_online_seat(seat)
	hud.set_playing_mode(mode)
	hud.show_play(court.layout_index)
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
	if frame.has("ice_multiplier"):
		hud.ice_multiplier = frame.ice_multiplier
	if first:
		for row: Dictionary in frame.standings:
			court.set_seat_name(int(row.seat), row.name)
	if frame.has("appearances"):
		var outfits: Array = frame.appearances
		for index in mini(outfits.size(), players.size()):
			var outfit: Dictionary = outfits[index]
			court.set_seat_outfit(index, outfit.skin, outfit.trail, outfit.get("impact", Catalog.DEFAULT_IMPACT))
		if seat < outfits.size():
			hud.set_outfit(outfits[seat].skin, outfits[seat].trail)
	if frame.has("drums"):
		court.present_transient_drums(frame.drums)
	var state: Dictionary = frame.get("mode_state", {})
	if mode == "paint" and not state.is_empty():
		accept_board(state)
	elif mode == "escape":
		world.apply(state)
		focus_seat = seat
		if state.lives[seat] <= 0:
			for index in players.size():
				if state.lives[index] > 0:
					focus_seat = index
					break
	for departed: int in frame.get("withdrawn", []):
		court.withdraw_seat(departed)
	if mode == "escape":
		for index in players.size():
			var alive: bool = state.lives[index] > 0
			if not alive:
				court.withdraw_seat(index)
			court.present_protection(index, state.protected_left[index])
			if not first and (state.respawns[index] != latest.mode_state.respawns[index] or alive != (latest.mode_state.lives[index] > 0)):
				_respawn_ticks[index] = frame.tick
				_seat_motion[index].clear()
				if alive:
					court.respawn_seat(index, players[index].pos, state.protected_left[index])
				if index == seat:
					_launches_at_release = -1
					_local_wait = 0.0
					seat_reset.emit()
					if alive:
						hud.show_respawn()
	var mine: Dictionary = players[seat]
	if _launches_at_release == mine.launches and frame.has("last_seq") and frame.last_seq[seat] >= _next_seq - 1:
		# The server consumed this input but rejected it (for example on respawn).
		# Show the host's remaining cooldown instead of a full, speculative one.
		_launches_at_release = -1
		_local_wait = 0.0
	if not first and not frame.has("cues"):
		# Older hosts only expose the remaining effect durations.
		var previous: Dictionary = latest.seats[seat]
		if float(mine.grow) > float(previous.grow) + 0.01:
			hud.show_pickup(&"grow")
		if float(mine.speed) > float(previous.speed) + 0.01:
			hud.show_pickup(&"speed")
	if bool(frame.ice) != court.ice:
		court.set_ice(frame.ice)
	if first or frame.drops != latest.drops:
		court.present_drops(frame.drops)
	if first or frame.standings != latest.standings:
		var rows: Array[Dictionary] = []
		rows.assign(frame.standings)
		hud.update_standings(rows, not first and not frame.get("finished", false) and not state.get("full", false))
	hud.update_status(frame.left, mine.score, mine.combo, mine.best_combo, frame.ice or frame.get("frenzy", false))
	if mode == "escape":
		hud.escape_status(state, seat)
	hud.update_items(mine.grow, mine.speed)
	hud.show_countdown(frame.ready)
	for cue: Dictionary in frame.get("cues", []):
		if cue.serial <= _seen_cue:
			continue
		_seen_cue = cue.serial
		if first or int(frame.tick) - int(cue.tick) > Engine.physics_ticks_per_second * 0.5:
			continue
		if cue.has("pickup") and cue.seat == seat:
			hud.show_pickup(StringName(cue.pickup))
		elif cue.has("other") and (cue.seat == seat or cue.other == seat):
			hud.ball_bump(cue.speed)
	for event: Array in frame.get("impacts", []):
		var serial := int(event[0])
		if serial <= _seen_impact:
			continue
		_seen_impact = serial
		if not first and int(frame.tick) - int(event[1]) <= Engine.physics_ticks_per_second * 0.25:
			court.present_impact(event[2], event[3], event[4])
	for hit: Dictionary in frame.hits:
		if hit.serial <= _seen_hit:
			continue
		_seen_hit = hit.serial
		if first or int(frame.tick) - int(hit.tick) > 20:
			continue
		if hit.has("pos"):
			if hit.seat == seat:
				hud.local_drum_hit()
				continue
			var proximity := clampf(1.0 - Vector2(mine.pos).distance_to(hit.pos) / 580.0, 0.0, 1.0)
			if proximity > 0.0:
				hud.other_drum_hit(1, proximity)
			continue
		court.present_hit(hit.drum, hit.combo, hit.points)
		if hit.seat == seat:
			hud.hit_feedback(hit.combo, hit.points)
		else:
			var distance := Vector2(mine.pos).distance_to(court.drum_positions[hit.drum])
			if distance < 580.0:
				hud.other_drum_hit(hit.combo, 1.0 - distance / 580.0)
	if mode == "drum" and not first and not latest.ice and frame.ice and not frame.get("finished", false):
		hud.show_drum_finale()
	_record_motion(frame)
	for index in players.size():
		var motion := _seat_motion[index]
		# The first moving sample is enough, including a shove of the local
		# player or a reconnect in mid-flight. Keep any pending local sequence.
		if not motion.active and _respawn_ticks[index] != frame.tick and not Vector2(players[index].vel).is_zero_approx():
			motion.follow_launch()
		motion.observe(court, index, frame, _tuning)
	latest = frame
	_elapsed = 0.0
	return true

func _record_motion(frame: Dictionary) -> void:
	var tick: int = frame.tick
	var hz := Engine.physics_ticks_per_second
	# The playout cursor deliberately trails the host. Measure missing source
	# ticks between samples so a slow render frame cannot manufacture an outage.
	if _motion_frames.is_empty() or tick - int(_motion_frames.back().tick) > hz * MOTION_RESET_SECONDS:
		_motion_frames.clear()
		for motion in _seat_motion:
			motion.clear()
		_motion_delay = MOTION_BUFFER_SECONDS
		_motion_tick = tick - hz * MOTION_BUFFER_SECONDS
		for index in frame.seats.size():
			var player: Dictionary = frame.seats[index]
			court.present_ball(index, player.pos, player.vel, player.radius, 0.0)
	elif tick == int(_motion_frames.back().tick):
		_motion_frames.pop_back()
	elif _elapsed > 0.0:
		# Follow actual arrival gaps: one sample plus a small render margin on a
		# steady link, two samples for a player receiving 100 ms WebSocket bursts.
		var gap := clampf(_elapsed + 0.5 / hz, 0.05, 0.15)
		_motion_delay = maxf(gap, _motion_delay - _elapsed * 0.06)
	# After a long WebSocket burst, discard stale interpolation time without
	# moving seats that are already advancing from a velocity sample.
	if tick - _motion_tick > hz * MOTION_RESET_SECONDS:
		_motion_tick = tick - hz * _motion_delay
	_motion_frames.append(frame)

func accept_board(data: Dictionary) -> void:
	if mode != "paint" or world.layer == null:
		return
	if data.get("full", false):
		court.set_seat_colors(data.colors)
		_awaiting_board = false
	if not world.apply(data) and not _awaiting_board:
		_awaiting_board = true
		wire.send_request("board_sync", {"id": match_id})

func advance(delta: float) -> void:
	_local_wait = maxf(0.0, _local_wait - delta)
	if latest.is_empty():
		return
	court.show_cooldown(clampf(_cooldown_left() / maxf(_cooldown, 0.001), 0.0, 1.0), seat)
	_elapsed += delta
	if _motion_frames.size() > 1:
		var hz := Engine.physics_ticks_per_second
		var lead := (float(latest.tick) - _motion_tick) / hz + _elapsed
		var rate := clampf(1.0 + (lead - _motion_delay) * 2.0, 0.90, 1.10)
		_motion_tick = minf(latest.tick, _motion_tick + delta * hz * rate)
		while _motion_frames.size() > 2 and _motion_frames[1].tick <= _motion_tick:
			_motion_frames.pop_front()
	var left := _motion_frames[0]
	var right := _motion_frames[1] if _motion_frames.size() > 1 else left
	var blend := clampf((_motion_tick - float(left.tick)) / maxf(1.0, right.tick - left.tick), 0, 1)
	for index in left.seats.size():
		var motion := _seat_motion[index]
		if motion.active:
			motion.present(court, index, latest, _tuning, delta)
			continue
		var start: Dictionary = left.seats[index]
		if int(left.tick) < _respawn_ticks[index]:
			# The life change has already placed this player at the new spawn.
			continue
		var end: Dictionary = right.seats[index]
		court.present_ball(index, Vector2(start.pos).lerp(end.pos, blend), end.vel, end.radius, delta)
	court.animate_drums(delta)

func can_aim() -> bool:
	return not latest.is_empty() and court.is_seat_active(seat) and latest.ready == 0 and not latest.finished

func can_launch() -> bool:
	return can_aim() and _cooldown_left() <= 0.0

func _cooldown_left() -> float:
	var mine: Dictionary = latest.seats[seat]
	if _launches_at_release >= 0 and mine.launches > _launches_at_release:
		# Once our previous shot is accepted, the next input travels the same
		# uplink. The local release clock avoids imposing a second network wait.
		return _local_wait
	var sampled_wait := (int(mine.next) - int(latest.tick)) / float(Engine.physics_ticks_per_second)
	return maxf(_local_wait, sampled_wait - minf(_elapsed, MOTION_BUFFER_SECONDS))

func aim(direction: Vector2, power: float, charge: float) -> void:
	court.aim_seat(seat, direction, power, charge)
	if is_equal_approx(power, 1.0) and not _full_pull and can_launch():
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
	if not can_launch() or not direction.is_finite() or direction.is_zero_approx():
		return
	if not is_finite(power) or power <= 0.0 or power > 1.0 or not is_finite(charge) or charge < 0.0 or charge > 1.0:
		return
	wire.send_request("shot", {"id": match_id, "seq": _next_seq, "direction": direction, "power": power, "charge": charge})
	_local_motion.release(court, seat, latest, _tuning, _next_seq, direction, power, charge)
	_launches_at_release = latest.seats[seat].launches
	_next_seq += 1
	_full_pull = false
	_cooldown = cooldown
	_local_wait = cooldown
	hud.play_launch()
