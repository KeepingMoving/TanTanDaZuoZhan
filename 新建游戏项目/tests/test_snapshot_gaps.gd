extends SceneTree
## Replay a moving ball with delayed WebSocket bursts on an otherwise open lane.
const Match := preload("res://network/hosted_drum_match.gd")
const Remote := preload("res://network/remote_drum_play.gd")
const Court := preload("res://arena/drum_court.gd")
const Hud := preload("res://ui/drum_hud.gd")
const Tuning := preload("res://modes/drum/drum_tuning.tres")
const STEP := 1.0 / 60.0
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for fps: int in [30, 60, 120]:
		_open_lane(fps, false)
		_open_lane(fps, true)
		for rebound: bool in [false, true]:
			_measure_speed(fps, rebound, false)
			_measure_speed(fps, rebound, true)
	_long_render()
	quit(1 if errors else 0)

func _open_lane(fps: int, coalesced: bool) -> void:
	var host := Match.new(Tuning, 6, 19)
	host.ready_ticks = 0
	host.automatic_spawns = false
	var origin := Vector2(250.0, 52.0)
	host.court.respawn_seat(0, origin, 0.0)
	for i in range(1, 6):
		host.court.respawn_seat(i, Vector2(140.0 * i, 740.0), 0.0)
	host.submit_shot(0, Vector2.RIGHT, 0.65, 0.0)
	var court := Court.new()
	root.add_child(court)
	court.configure(Tuning)
	var hud := Hud.new()
	root.add_child(hud)
	var remote := Remote.new(null, court, hud, Tuning)
	remote.begin({"id":"lane", "seat":0, "count":6, "snapshot":host.snapshot()})
	var pending: Array[Dictionary] = []
	var held_frames := 0
	var snap_distance := 0.0
	var render_stride := 120 / fps
	for half_tick in range(1, 81):
		if half_tick % 2 == 0:
			host.advance(STEP)
			var tick := half_tick / 2
			if tick % 3 == 0:
				var snapshot := host.snapshot(false)
				if tick <= 9 or tick >= 24 or coalesced:
					pending.append(snapshot)
				if tick <= 9 or tick >= 24:
					var previous := court.position_of(0)
					for frame: Dictionary in pending:
						remote.accept(frame)
					pending.clear()
					# A packet can update the target, but should not teleport a sliding ball.
					snap_distance = maxf(snap_distance, previous.distance_to(court.position_of(0)))
		if half_tick % render_stride == 0:
			var previous := court.position_of(0)
			remote.advance(1.0 / fps)
			if half_tick >= 22 and half_tick < 48 and court.position_of(0).x - previous.x < 0.1:
				held_frames += 1
	print("SNAPSHOT_GAP fps=%d coalesced=%s held=%d snap_distance=%.2f" % [fps, coalesced, held_frames, snap_distance])
	if held_frames != 0 or snap_distance > 0.1:
		errors += 1
	host.dispose()
	court.free()
	hud.free()

func _measure_speed(fps: int, rebound: bool, jitter: bool) -> void:
	var host := Match.new(Tuning, 6, 19)
	host.ready_ticks = 0
	host.automatic_spawns = false
	var origin := Vector2(250.0, 52.0)
	if rebound:
		origin = host.court.drum_positions[0] - Vector2.RIGHT * (Tuning.ball_radius + host.court.drum_radius + 125.0)
	host.court.respawn_seat(0, origin, 0.0)
	for i in range(1, 6):
		host.court.respawn_seat(i, Vector2(140.0 * i, 740.0), 0.0)
	host.submit_shot(0, Vector2.RIGHT, 0.76, 0.0)
	var court := Court.new()
	root.add_child(court)
	court.configure(Tuning)
	var hud := Hud.new()
	root.add_child(hud)
	var remote := Remote.new(null, court, hud, Tuning)
	remote.begin({"id":"jitter", "seat":0, "count":6, "snapshot":host.snapshot()})
	var pending: Array[Dictionary] = []
	var samples: Array[Dictionary] = [host.snapshot(false)]
	for tick in 61:
		host.advance(STEP)
		samples.append(host.snapshot(false))
	var speed_errors: Array[float] = []
	var biggest_error := 0.0
	var render_stride := 120 / fps
	var reverse_frames := 0
	for half_tick in range(1, 121):
		var tick := half_tick / 2
		if half_tick % 6 == 0:
			pending.append(samples[tick])
		# Two in-order packets arrive together, alternating with single delayed packets.
		if (jitter and half_tick % 24 in [6, 22]) or (not jitter and half_tick % 6 == 0):
			for frame: Dictionary in pending:
				remote.accept(frame)
			pending.clear()
		if half_tick % render_stride == 0:
			var previous := court.position_of(0)
			remote.advance(1.0 / fps)
			var velocity: float = samples[tick].seats[0].vel.x
			var speed := (court.position_of(0).x - previous.x) * fps
			# A sub-frame contact can fall on either side of the host's 60 Hz
			# sample. Measure each continuous direction outside that one tick.
			var before: float = samples[maxi(0, (half_tick - render_stride) / 2)].seats[0].vel.x
			var after: float = samples[tick + 1].seats[0].vel.x
			if half_tick >= 13 and absf(velocity) > 120.0 and before * after > 0.0:
				var ratio := absf(speed - velocity) / absf(velocity)
				speed_errors.append(ratio)
				biggest_error = maxf(biggest_error, ratio)
				if speed * velocity < 0.0:
					reverse_frames += 1
	speed_errors.sort()
	var p95 := speed_errors[floori(speed_errors.size() * 0.95)]
	print("SNAPSHOT_JITTER fps=%d rebound=%s jitter=%s speed_error_p95=%.1f%% max=%.1f%% wrong_direction=%d" %
			[fps, rebound, jitter, p95 * 100.0, biggest_error * 100.0, reverse_frames])
	if p95 > 0.14 or reverse_frames > 0:
		errors += 1
	host.dispose()
	court.free()
	hud.free()

func _long_render() -> void:
	var host := Match.new(Tuning, 2, 19)
	host.ready_ticks = 0
	host.court.respawn_seat(0, Vector2(250, 78), 0.0)
	host.submit_shot(0, Vector2.RIGHT, 0.65, 0.0)
	var court := Court.new()
	root.add_child(court)
	court.configure(Tuning)
	var hud := Hud.new()
	root.add_child(hud)
	var remote := Remote.new(null, court, hud, Tuning)
	remote.begin({"id":"slow", "seat":0, "count":2, "snapshot":host.snapshot()})
	for tick in range(1, 25):
		host.advance(STEP)
		if tick <= 9:
			if tick % 3 == 0:
				remote.accept(host.snapshot(false))
			remote.advance(STEP)
	var before := court.position_of(0)
	remote.accept(host.snapshot(false))
	var snap_distance := before.distance_to(court.position_of(0))
	if snap_distance > 0.1:
		errors += 1
	# A real outage must still stop the unconfirmed ball and restore authority.
	for tick in 60:
		remote.advance(STEP)
	var held := court.position_of(0)
	remote.advance(STEP)
	if held.distance_to(court.position_of(0)) > 0.1:
		errors += 1
	for tick in 60:
		host.advance(STEP)
	var restored := host.snapshot(false)
	remote.accept(restored)
	if court.position_of(0).distance_to(restored.seats[0].pos) > 0.1:
		errors += 1
	print("SLOW_RENDER packet_snap=%.2f recovery_x=%.2f" % [snap_distance, court.position_of(0).x])
	host.dispose()
	court.free()
	hud.free()
