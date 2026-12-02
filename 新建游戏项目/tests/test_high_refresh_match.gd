extends SceneTree
## Sample the player scene twice per authoritative tick, including its follow camera.
const Game := preload("res://app/drum_game.gd")
const Main := preload("res://app/drum_game.tscn")
const Match := preload("res://network/hosted_drum_match.gd")
const Remote := preload("res://network/remote_drum_play.gd")
const Wire := preload("res://network/drum_wire.gd")
const FRAME := 1.0 / 120.0
var failures := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game: Game = Main.instantiate()
	game.account.storage = "user://test_runs/high_refresh_%d" % OS.get_process_id()
	game.get_node("GameMusic")._waiting_for_gesture = true
	root.add_child(game)
	game.wire = Wire.new()
	root.add_child(game.wire)
	game.remote_play = Remote.new(game.wire, game.court, game.hud, game.tuning)
	var host := Match.new(game.tuning, 6, 14)
	host.ready_ticks = 0
	var initial := host.snapshot()
	var origin := Vector2(620.0, 85.0)
	initial.seats[0].pos = origin
	game._start_network_match({"id":"fast", "seat":0, "count":6, "snapshot":initial})
	game.coach.stop()
	game.suspended = false
	_check_charge(game)
	var moving := initial.duplicate(true)
	moving.seats[0].vel = Vector2.RIGHT * 540.0
	# The authority can push the local ball before the player has ever shot.
	moving.tick = 3
	game._accept_network_frame(moving)
	_check_motion(game, "shove")
	# A discontinuity restarts the snapshot queue while the ball is in flight.
	moving = moving.duplicate(true)
	moving.tick = 90
	moving.seats[0].pos = origin + Vector2.RIGHT * 70.0
	game._accept_network_frame(moving)
	_check_motion(game, "resync")
	# A rejoining player's very first sample can already carry velocity.
	game._start_network_match({"id":"fast", "seat":0, "count":6, "snapshot":moving})
	_check_motion(game, "rejoin")
	game._start_network_match({"id":"fresh", "seat":0, "count":6, "snapshot":initial})
	game.coach.stop()
	_check_release(game)
	_check_camera(game)
	host.dispose()
	game.free()
	for problem in failures:
		push_error(problem)
	quit(0 if failures.is_empty() else 1)

func _check_charge(game: Game) -> void:
	var release := _drag_to_full(game)
	var updates := 0
	for frame in 12:
		var before := game.sling._charge
		if frame % 2 == 0:
			game._physics_process(2.0 * FRAME)
		game._process(FRAME)
		if game.sling._charge > before:
			updates += 1
	print("120HZ charge_updates=%d/12" % updates)
	if updates != 12 or not is_equal_approx(game.sling._charge, 12.0 * FRAME / game.tuning.charge_seconds):
		failures.append("full pull did not progress once per render frame")
	release.canceled = true
	game._input(release)

func _drag_to_full(game: Game) -> InputEventScreenTouch:
	var view := game.get_viewport_rect().size
	var touch := InputEventScreenTouch.new()
	touch.position = view * Vector2(0.45, 0.57)
	touch.pressed = true
	game._input(touch)
	var drag := InputEventScreenDrag.new()
	drag.position = touch.position - Vector2.RIGHT * minf(view.x, view.y) * 0.25
	game._input(drag)
	touch.position = drag.position
	touch.pressed = false
	return touch

func _check_release(game: Game) -> void:
	var before := game.court.position_of(0)
	var release := _drag_to_full(game)
	game._input(release)
	game._process(FRAME)
	var travel := game.court.position_of(0).x - before.x
	print("120HZ release_first_frame_world=%.2f authoritative_launches=%d" %
			[travel, game.remote_play.latest.seats[0].launches])
	if travel <= 1.0 or game.remote_play.latest.seats[0].launches != 0:
		failures.append("touch release waited for an acknowledgement or changed the authoritative result")

func _check_motion(game: Game, event: String) -> void:
	var updates := 0
	# Six visible frames go by before the next regular 20 Hz sample arrives.
	for frame in 6:
		var before := game.court.position_of(0).x
		game._process(FRAME)
		if game.court.position_of(0).x > before + 1.0:
			updates += 1
	print("120HZ %s moving_frames=%d/6" % [event, updates])
	if updates != 6:
		failures.append("%s waited for another authority sample" % event)

func _check_camera(game: Game) -> void:
	var start := game.court.court_size * 0.5 - Vector2.RIGHT * 110.0
	var radius := game.court.radius_of(0)
	var velocity := Vector2.RIGHT * 600.0
	game.court.present_ball(0, start, velocity, radius, 0.0)
	game._frame_court(0.0, true)
	var at := start
	for frame in 44:
		at += velocity * FRAME
		game.court.present_ball(0, at, velocity, radius, FRAME)
		game._frame_court(FRAME, false)
	var lag_ms := (at.x - game.camera.position.x) / velocity.x * 1000.0
	var pan_before := game.camera.position.x
	at -= velocity * FRAME
	game.court.present_ball(0, at, -velocity, radius, FRAME)
	game._frame_court(FRAME, false)
	print("120HZ camera_lag_ms=%.1f first_rebound_pan=%.2f" % [lag_ms, game.camera.position.x - pan_before])
	if lag_ms < 0.0 or lag_ms > 55.0 or game.camera.position.x >= pan_before:
		failures.append("camera trailed the moving ball or kept panning away after its rebound")
