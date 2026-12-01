extends SceneTree
## Drive both real authority entry points, delay transport by ticks, and sample
## the receiving client's visible ball through the normal render callback.
const Fixture := preload("res://tests/test_drum_server.gd")
const Game := preload("res://app/drum_game.gd")
const Main := preload("res://app/drum_game.tscn")
const Remote := preload("res://network/remote_drum_play.gd")
const STEP := 1.0 / 60.0
var failures := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for mode: String in ["drum", "paint", "escape"]:
		for quick: bool in [true, false]:
			_measure(mode, quick, false)
			_measure(mode, quick, true)
	for failure in failures:
		printerr(failure)
	quit(0 if failures.is_empty() else 1)

func _measure(mode: String, quick: bool, mobile_link: bool) -> void:
	seed(42)
	var lobby := Fixture.Lobby.new()
	if quick:
		for peer in [2, 3]:
			lobby.request(peer, "quick_join", {"mode": mode})
		lobby.tick(30)
	else:
		lobby.request(2, "room_create", {"mode": mode})
		lobby.request(3, "room_join", {"code": lobby.wire.last(2, "room").code})
		lobby.request(3, "room_ready", {"ready": true})
		lobby.request(2, "room_start")
	var info := lobby.wire.last(2, "match")
	var rival: int = lobby.wire.last(3, "match").seat
	var game: Game = Main.instantiate()
	game.account.storage = "user://test_runs/opponent_%d" % OS.get_process_id()
	# Keep the cost of music decoding and mixing out of the input microbenchmark.
	game.get_node("GameMusic")._waiting_for_gesture = true
	root.add_child(game)
	game.set_physics_process(false)
	game.remote_play = Remote.new(null, game.court, game.hud, game.tuning)
	game._start_network_match(info)
	game.suspended = false
	var start := game.court.position_of(rival)
	var sent := 22
	var uplink := 3 if mobile_link else 0
	var downlink := 3 if mobile_link else 0
	var seen := -1
	var first_packet := -1
	var emitted := -1
	var arrivals: Array[Array] = []
	var last_delivery := 0
	for tick in range(1, 72):
		if tick == sent + uplink:
			lobby.request(3, "shot", {"id": info.id, "seq": 1, "direction": Vector2.RIGHT, "power": 0.45, "charge": 0.0})
		lobby.tick(1)
		if lobby.wire.frames.has(2):
			var sample: Dictionary = lobby.wire.frames[2]
			lobby.wire.frames.clear()
			if sample.seats[rival].launches > 0 and emitted < 0:
				emitted = tick
			var jitter := (tick % 3) if mobile_link else 0
			last_delivery = maxi(last_delivery, tick + downlink + jitter)
			arrivals.append([last_delivery, sample])
		while not arrivals.is_empty() and arrivals[0][0] <= tick:
			var frame: Dictionary = arrivals.pop_front()[1]
			game._accept_network_frame(frame)
			if frame.seats[rival].launches > 0 and first_packet < 0:
				first_packet = tick
		game.remote_play.advance(STEP)
		if tick >= sent and seen < 0 and game.court.position_of(rival).distance_to(start) > 1.0:
			seen = tick
	var baseline := "--baseline" in OS.get_cmdline_user_args()
	if emitted < sent or first_packet < emitted or seen < first_packet:
		failures.append("unexpected shot or stale sample in %s/%s" % [mode, quick])
	elif not baseline and (emitted != sent + uplink or seen != first_packet):
		failures.append("rival launch waited for an extra tick or playout buffer in %s/%s" % [mode, quick])
	var route := "quick" if quick else "room"
	print("RIVAL %s %s delayed_jitter=%s release_to_rival_ms=%.1f authority_to_rival_ms=%.1f first_packet_to_rival_ms=%.1f" %
			[mode, route, mobile_link, (seen - sent + 1) * STEP * 1000.0,
			(seen - sent - uplink + 1) * STEP * 1000.0, (seen - first_packet + 1) * STEP * 1000.0])
	if not mobile_link:
		_measure_drag(game, mode, route)
	game.free()
	lobby.close()

func _measure_drag(game: Game, mode: String, route: String) -> void:
	var anchor := root.get_visible_rect().size * Vector2(0.45, 0.57)
	var press := InputEventScreenTouch.new()
	press.pressed = true
	press.position = anchor
	game._input(press)
	if not game.sling.is_dragging():
		failures.append("touch fixture did not start")
		return
	var drag := InputEventScreenDrag.new()
	var timings: Array[float] = []
	for sample in 21:
		var before := Time.get_ticks_usec()
		for i in 400:
			drag.position = anchor + Vector2(25.0 + i % 25, 30.0)
			game._input(drag)
		timings.append((Time.get_ticks_usec() - before) / 400.0)
	timings.sort()
	print("DRAG %s %s cpu_us_p50=%.2f cpu_us_p95=%.2f" % [mode, route, timings[10], timings[19]])
	game.sling.cancel()
