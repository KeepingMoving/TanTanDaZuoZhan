extends SceneTree
## Real authority and client presenters; replay a delayed uplink and paired snapshots.
const Match := preload("res://network/hosted_drum_match.gd")
const Remote := preload("res://network/remote_drum_play.gd")
const Wire := preload("res://network/drum_wire.gd")
const Court := preload("res://arena/drum_court.gd")
const Hud := preload("res://ui/drum_hud.gd")
const Tuning := preload("res://modes/drum/drum_tuning.tres")
const STEP := 1.0 / 60.0
var failures := 0

class Endpoint extends Wire:
	var shot: Dictionary

	func send_request(verb: String, payload: Dictionary = {}) -> void:
		if verb == "shot":
			shot = payload

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", detail)

func _run() -> void:
	_measure(6, 0, "drum", false)
	_measure(2, 1, "escape", false)
	_measure(2, 1, "paint", true)
	_bound_preview("rail")
	_bound_preview("drum")
	_bound_preview("rival")
	_bound_preview("ring")
	for render_step: int in [1, 2, 3]:
		_honey_rebound(render_step)
	print("LOCAL_SHOT_ERRORS=", failures)
	quit(1 if failures else 0)

func _measure(count: int, seat: int, mode: String, reject: bool) -> void:
	var host := Match.new(Tuning, count, 14, 60, mode)
	host.ready_ticks = 0
	host.automatic_spawns = false
	var endpoint := Endpoint.new()
	var court := Court.new()
	root.add_child(court)
	court.configure(Tuning)
	var hud := Hud.new()
	root.add_child(hud)
	var remote := Remote.new(endpoint, court, hud)
	var initial := host.snapshot()
	var sequences := PackedInt32Array()
	sequences.resize(count)
	initial.last_seq = sequences.duplicate()
	var id := "latency-" + mode
	remote.begin({"id":id, "seat":seat, "count":count, "mode":mode, "snapshot":initial})
	var origin := court.position_of(seat)
	var direction := Vector2.DOWN if seat == 0 else Vector2.RIGHT
	var send_at := 30
	var frames: Array[Dictionary] = []
	var first_motion := -1
	var acknowledged := -1
	var next_aim := -1
	var previous_travel := 0.0
	var backstep := 0.0
	var min_ack_speed_ratio := 1.0
	for tick in range(1, 160):
		if tick == send_at:
			remote.shoot(direction, 0.42, 0.0, Tuning.cooldown_seconds)
			_check(endpoint.shot.get("seq", 0) == 1, mode + " sends one input")
		if tick == send_at + 6:
			sequences[seat] = endpoint.shot.seq
			if not reject:
				_check(host.submit_shot(seat, endpoint.shot.direction, endpoint.shot.power, endpoint.shot.charge), mode + " authority accepted")
		host.advance(STEP)
		if tick % 3 == 0:
			var frame := host.snapshot(false)
			frame.last_seq = sequences.duplicate()
			frames.append(frame)
		if tick % 6 == 0:
			while not frames.is_empty() and frames.front().tick <= tick - 6:
				remote.accept(frames.pop_front())
		remote.advance(STEP)
		if tick < send_at:
			continue
		var travel := (court.position_of(seat) - origin).dot(direction)
		if first_motion < 0 and travel > 1.0:
			first_motion = tick - send_at + 1
		if mode == "drum" and tick > send_at + 9 and acknowledged < 0 and remote.latest.last_seq[seat] == 0:
			_check(travel > previous_travel + 0.1, "open lane froze while awaiting acknowledgement")
		if acknowledged < 0 and remote.latest.last_seq[seat] != 0:
			acknowledged = tick - send_at + 1
		if mode == "drum" and acknowledged >= 0 and tick - send_at + 1 < acknowledged + 5:
			var expected_speed := Tuning.shot_speed(0.42, 0.0) - Tuning.floor_drag * (tick - send_at) * STEP
			min_ack_speed_ratio = minf(min_ack_speed_ratio, (travel - previous_travel) / (expected_speed * STEP))
		if tick == send_at + 1:
			_check(remote.can_aim() and not remote.can_launch(), mode + " allows pre-aim but not a second launch during cooldown")
			remote.shoot(direction, 0.42, 0.0, Tuning.cooldown_seconds)
			_check(endpoint.shot.seq == 1, mode + " early release never queues a second input")
		if next_aim < 0 and remote.can_launch():
			next_aim = tick - send_at + 1
		if tick < send_at + 25:
			backstep = maxf(backstep, previous_travel - travel)
		previous_travel = travel
		if acknowledged < 0:
			_check(remote.latest.seats[seat].launches == 0, mode + " never credits a speculative launch")
	var error := court.position_of(seat).distance_to(host.court.position_of(seat))
	if mode == "drum":
		print("ACK_MIN_SPEED_RATIO=", min_ack_speed_ratio)
		_check(min_ack_speed_ratio >= 0.70, "confirmed shot keeps its forward speed through the first five acknowledgement frames")
	print("LATENCY mode=%s seats=%d own=%d reject=%s release_to_motion_ms=%.1f server_seq_seen_ms=%.1f next_aim_ms=%.1f max_backstep=%.2f settled_error=%.2f" %
			[mode, count, seat, reject, first_motion * STEP * 1000, acknowledged * STEP * 1000, next_aim * STEP * 1000, backstep, error])
	_check(first_motion == 1 and acknowledged > 10, mode + " local movement before the delayed acknowledgement")
	_check(error < 0.5, mode + " settles to the authority after accepted or rejected input")
	if not reject:
		_check(backstep < 0.5, mode + " keeps moving forward across delayed acknowledgement")
		_check(absf(next_aim * STEP - Tuning.cooldown_seconds) < STEP * 1.1, mode + " accepted cooldown follows the local release clock")
	else:
		_check(next_aim == acknowledged, mode + " rejected shot releases the speculative cooldown")
	host.dispose()
	endpoint.free()
	court.free()
	hud.free()

func _honey_rebound(render_step: int) -> void:
	var host := Match.new(Tuning, 6, 42, 60, "drum", null, 5)
	host.ready_ticks = 0
	host.automatic_spawns = false
	var origin: Vector2 = host.court.drum_positions[0] - Vector2.RIGHT * (Tuning.ball_radius + host.court.drum_radius + 22.0)
	host.court.respawn_seat(0, origin, 0.0)
	var endpoint := Endpoint.new()
	var court := Court.new()
	root.add_child(court)
	court.configure(Tuning)
	var hud := Hud.new()
	root.add_child(hud)
	var remote := Remote.new(endpoint, court, hud)
	remote.begin({"id":"honey", "seat":0, "count":6, "snapshot":host.snapshot()})
	remote.shoot(Vector2.RIGHT, 0.56, 0.0, Tuning.cooldown_seconds)
	var queue: Array[Dictionary] = []
	var previous := origin.x
	var stalls := 0
	for tick in range(1, 19):
		if tick == 7:
			_check(host.submit_shot(0, Vector2.RIGHT, 0.56, 0.0), "authority accepted the near-drum launch")
		host.advance(STEP)
		if tick % 3 == 0:
			var frame := host.snapshot(false)
			frame.last_seq = [1 if tick >= 7 else 0, 0, 0, 0, 0, 0]
			queue.append(frame)
		if tick % 6 == 0:
			while not queue.is_empty() and queue[0].tick <= tick - 6:
				remote.accept(queue.pop_front())
		if tick % render_step == 0:
			remote.advance(STEP * render_step)
			var x := court.position_of(0).x
			if tick > 3 and absf(x - previous) < 0.05:
				stalls += 1
			_check(x <= origin.x + 22.02, "visual never crosses the drum face")
			_check(remote.latest.seats[0].score == (10 if tick == 18 else 0), "only confirmed hits score")
			previous = x
	print("HONEY_REBOUND fps=%d stalls=%d" % [roundi(60.0 / render_step), stalls])
	_check(stalls == 0 and previous < origin.x - 50.0, "shot travels away from drum across the delayed acknowledgement")
	host.dispose()
	endpoint.free()
	court.free()
	hud.free()

func _bound_preview(obstacle: String) -> void:
	var mode := "escape" if obstacle == "ring" else "drum"
	var host := Match.new(Tuning, 2, 29, 60, mode, null, 3)
	host.ready_ticks = 0
	var endpoint := Endpoint.new()
	var court := Court.new()
	root.add_child(court)
	court.configure(Tuning)
	var hud := Hud.new()
	root.add_child(hud)
	var initial := host.snapshot()
	var direction := Vector2.RIGHT
	var origin: Vector2
	match obstacle:
		"rail":
			var rails := host.court.geometry
			direction = -rails.inward[0]
			origin = rails.points[0].lerp(rails.points[1], 0.5) - direction * (Tuning.ball_radius + 12.0)
		"drum":
			origin = host.court.drum_positions[0] - direction * (Tuning.ball_radius + host.court.drum_radius + 12.0)
		"rival":
			origin = initial.seats[1].pos - direction * (Tuning.ball_radius * 2.0 + 12.0)
		"ring":
			origin = initial.mode_state.center + direction * (float(initial.mode_state.radius) - 12.0)
	initial.seats[0].pos = origin
	var remote := Remote.new(endpoint, court, hud)
	remote.begin({"id":"bounded", "seat":0, "count":2, "mode":mode, "snapshot":initial})
	remote.shoot(direction, 1.0, 0.0, Tuning.cooldown_seconds)
	var furthest := 0.0
	var stalled_frames := 0
	var previous := 0.0
	for i in 7:
		remote.advance(STEP)
		var progress := (court.position_of(0) - origin).dot(direction)
		furthest = maxf(furthest, progress)
		if absf(progress - previous) < 0.05:
			stalled_frames += 1
		previous = progress
	var travelled := (court.position_of(0) - origin).dot(direction)
	if obstacle in ["ring", "rival"]:
		_check(travelled > 10.0 and travelled <= 12.02, obstacle + " waits at the first possible exit")
	else:
		_check(furthest <= 12.02 and travelled < -20.0, obstacle + " reflects without crossing the surface")
		_check(stalled_frames == 0, obstacle + " does not park the ball while awaiting confirmation")
	print("CONTACT_PREVIEW ", obstacle, " stalled_frames=", stalled_frames, "/7")
	_check(remote.latest.seats[0].score == initial.seats[0].score and remote.latest.seats[0].launches == 0, obstacle + " grants no local result")
	if mode == "escape":
		var spawn := initial.duplicate(true)
		spawn.tick += 3
		spawn.mode_state.respawns[0] += 1
		spawn.seats[0].pos = spawn.mode_state.center
		remote.accept(spawn)
		remote.advance(STEP)
		_check(court.position_of(0).distance_to(spawn.seats[0].pos) < 0.01, "respawn discards pending visual shot immediately")
	else:
		# An unanswered input must return home even if the socket delivers no frames.
		for i in 70:
			remote.advance(STEP)
		_check(court.position_of(0).distance_to(origin) < 0.1, obstacle + " returns to the last authority pose on timeout")
	host.dispose()
	endpoint.free()
	court.free()
	hud.free()
