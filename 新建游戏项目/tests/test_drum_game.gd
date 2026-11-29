extends SceneTree
## Run with --headless --script res://tests/test_drum_game.gd.
## With a real renderer, -- --capture-dir=... also saves four gameplay frames.

const Game := preload("res://app/drum_game.gd")
const RoundState := preload("res://modes/drum/drum_round.gd")
const Settings := preload("res://modes/drum/drum_tuning.tres")
const SlingTests := preload("res://tests/test_sling.gd")
const CourtTests := preload("res://tests/test_drum_court.gd")
const STEP := 1.0 / 60.0

var errors := PackedStringArray()
var capture_dir := ""
var game: Game


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			capture_dir = arg.trim_prefix("--capture-dir=")
	_run.call_deferred()


func _run() -> void:
	errors.append_array(SlingTests.run())
	errors.append_array(CourtTests.run())
	_test_round_rules()
	var main: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	game = main.instantiate()
	root.add_child(game)
	current_scene = game
	# Drive the same fixed-step callback explicitly to test all 10,800 ticks in seconds.
	game.set_physics_process(false)
	await process_frame
	await process_frame
	await _capture("01_intro")
	var button: Button = game.hud.find_children("*", "Button", true, false).front()
	_check(button.is_visible_in_tree(), "intro must contain a visible start button")
	_click(button.get_global_rect().get_center())
	_check(game.screen == Game.Screen.PLAY, "start button did not enter play")
	if game.screen != Game.Screen.PLAY:
		_finish()
		return
	game.suspended = false
	var origin := root.get_visible_rect().size * Vector2(0.46, 0.62)
	var drag_to := origin - Vector2(0.26 * root.get_visible_rect().size.y, 0)
	_mouse_button(origin, true)
	_mouse_motion(drag_to)
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	game._physics_process(STEP)
	_check(game.round_state.tick == 0, "offline clock advanced while unfocused")
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_mouse_button(drag_to, false)
	_check(not game.round_state.has_launched, "focus loss retained an armed shot")
	_mouse_button(origin, true)
	_mouse_motion(drag_to)
	for i in 38:
		game._physics_process(STEP)
	await _capture("02_aim")
	_mouse_button(drag_to, false)
	_check(game.court.ball_velocity.x > Settings.max_speed * 1.29, "real mouse gesture should launch a fully charged shot")
	for i in 180:
		game._physics_process(STEP)
	_check(game.round_state.best_combo >= 3 and game.round_state.score >= 60, "real collisions should reach the score and HUD")

	var normal_hits := game.round_state.combo
	var normal_score := game.round_state.score
	for i in range(game.round_state.tick, 8999):
		game._physics_process(STEP)
	_check(not game.court.ice and game.round_state.seconds_left() == 31, "early ice transition")
	game._physics_process(STEP)
	_check(game.court.ice and game.round_state.seconds_left() == 30, "missing 150-second ice transition")
	_check(game.round_state.score == normal_score and game.round_state.combo == normal_hits, "phase transition generated a hit or reset the chain")

	# Hit an expanded drum from an actual touch release.
	var direction := game.court.ball_position.direction_to(game.court.drum_positions[0])
	_touch(origin, true)
	_touch(origin - direction * (root.get_visible_rect().size.y * 0.25), false)
	_check(game.round_state.combo == 0, "new touch launch should reset combo")
	var score_before := game.round_state.score
	for i in 180:
		game._physics_process(STEP)
		if game.round_state.combo > 0:
			break
	_check(game.round_state.score - score_before == 20, "first new ice hit must award 20")
	await _capture("03_ice")
	for i in range(game.round_state.tick, 10800):
		game._physics_process(STEP)
	_check(game.screen == Game.Screen.RESULT and game.round_state.seconds_left() == 0, "180-second result missing")
	var seal := game.round_state.score
	_click(Vector2(5, 5))
	game._physics_process(STEP)
	_check(game.round_state.score == seal and game.round_state.tick == 10800, "result mutated after the deadline")
	await _capture("04_result")
	_click(button.get_global_rect().get_center())
	_check(game.screen == Game.Screen.PLAY and game.round_state.score == 0
			and not game.court.ice and game.round_state.best_combo == 0, "restart must reset the session")
	print("Opening chain: %d hits / %d points. End-to-end result: %d points." % [normal_hits, normal_score, seal])
	_finish()


func _test_round_rules() -> void:
	var state := RoundState.new(Settings, 60)
	_check(state.record_hit() == 0 and state.begin_launch(), "first launch eligibility")
	_check(not state.begin_launch(), "cooldown must reject duplicate release")
	_check(state.record_hit() == 10 and state.record_hit() == 20, "ordinary combo points")
	for i in 47:
		state.advance_tick()
	_check(not state.can_launch(), "cooldown shorter than 0.8 seconds")
	state.advance_tick()
	_check(state.can_launch(), "cooldown exceeds 0.8 seconds")
	while state.tick < 9000:
		state.advance_tick()
	_check(state.record_hit() == 60 and state.score == 90, "cross-phase combo 10 + 20 + 60")
	_check(state.begin_launch() and state.record_hit() == 20 and state.best_combo == 3, "relaunch should retain best combo")
	while not state.finished():
		state.advance_tick()
	_check(state.record_hit() == 0 and not state.begin_launch(), "sealed round accepted new input")


func _click(point: Vector2) -> void:
	_mouse_motion(point)
	_mouse_button(point, true)
	_mouse_button(point, false)


func _mouse_button(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	root.push_input(event, true)


func _mouse_motion(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	root.push_input(event, true)


func _touch(point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.index = 0
	event.pressed = pressed
	root.push_input(event, true)


func _capture(label: String) -> void:
	if capture_dir.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png(capture_dir.path_join(label + ".png")) == OK, "could not capture " + label)


func _check(condition: bool, reason: String) -> void:
	if not condition:
		errors.append(reason)


func _finish() -> void:
	# The accelerated round can submit an entire series of hits in one audio buffer.
	# Release the game and allow the mixer to retire those voices before shutting down.
	game.queue_free()
	await create_timer(0.4).timeout
	for message in errors:
		printerr("FAIL: " + message)
	if errors.is_empty():
		print("PASS: input, court physics, round rules, main scene, HUD buttons, ice and restart.")
	quit(0 if errors.is_empty() else 1)
