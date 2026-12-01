extends SceneTree
## Run with --headless --script res://tests/test_drum_game.gd.
## With a real renderer, -- --capture-dir=... saves gameplay frames.
## Add --resize-check after -- to exercise live resizing of the same desktop window.

const Game := preload("res://app/drum_game.gd")
const LobbyFixture := preload("res://tests/lobby_fixture.gd")
const ModeCatalog := preload("res://modes/match_modes.gd")
const PersonalRecord := preload("res://profile/personal_record.gd")
const RoundState := preload("res://modes/drum/drum_round.gd")
const Settings := preload("res://modes/drum/drum_tuning.tres")
const SlingTests := preload("res://tests/test_sling.gd")
const CourtTests := preload("res://tests/test_drum_court.gd")
const ItemTests := preload("res://tests/test_drum_items.gd")
const LayoutTests := preload("res://tests/test_adaptive_hud.gd")
const BotTests := preload("res://tests/test_drum_bot.gd")
const MultiBallTests := preload("res://tests/test_multiball.gd")
const Catalog := preload("res://cosmetics/catalog.tres")
const STEP := 1.0 / 60.0

var errors := PackedStringArray()
var capture_dir := ""
var resize_check := false
var game: Game


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			capture_dir = arg.trim_prefix("--capture-dir=")
		elif arg == "--resize-check":
			resize_check = true
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1152, 648)
	errors.append_array(SlingTests.run())
	errors.append_array(CourtTests.run())
	errors.append_array(ItemTests.run())
	errors.append_array(BotTests.run())
	errors.append_array(MultiBallTests.run())
	errors.append_array(await LayoutTests.run(self))
	_test_round_rules()
	var main: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	game = main.instantiate()
	game.account.storage = "user://test_runs/bot_drum_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	# Isolate the original aiming and scoring fixtures from other competitors.
	game.tuning = game.tuning.duplicate()
	_check(game.tuning.practice_difficulty == 1, "practice defaults to medium AI")
	game.tuning.practice_bot_count = 0
	game.tuning.practice_seed = 1
	LobbyFixture.open(self, game)
	# Drive the same fixed-step callback explicitly to test all 10,800 ticks in seconds.
	game.set_physics_process(false)
	await process_frame
	await process_frame
	var button := game.hud.start_button
	if resize_check:
		var initial_size := root.size
		for size_to_test: Vector2i in [Vector2i(1440, 810), Vector2i(960, 432),
				Vector2i(720, 450), Vector2i(480, 720), initial_size]:
			await _resize_window(size_to_test)
			_check(root.get_visible_rect().encloses(button.get_global_rect()), "start button clipped after live resize")
			var card := game.hud.modal_card
			var bottom_gap := card.get_global_rect().end.y - button.get_global_rect().end.y
			_check(bottom_gap * root.size.y / root.get_visible_rect().size.y >= 10.0,
					"button overflows card padding at %s" % size_to_test)
			await _capture("intro_%dx%d" % [size_to_test.x, size_to_test.y])
	_check(button.is_visible_in_tree(), "intro must contain a visible start button")
	if not await _start_trial_from_shop():
		_finish()
		return
	game.suspended = false
	_finish_countdown()
	_check(game.screen == Game.Screen.PLAY, "wardrobe trial did not enter play")
	if game.screen != Game.Screen.PLAY:
		_finish()
		return
	game.suspended = false
	game.court.reset_court(1)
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
	_check(game.record.score == 0 and normal_score > 0, "a live match has not yet set a record")
	for i in range(game.round_state.tick, 8999):
		game._physics_process(STEP)
	_check(not game.court.ice and game.round_state.seconds_left() == 31, "early ice transition")
	game._physics_process(STEP)
	_check(game.court.ice and game.round_state.seconds_left() == 30, "missing 150-second ice transition")
	_check(game.hud._pickup_box.is_visible_in_tree() and "狂欢时刻" in game.hud._pickup.text
			and "鼓变大" in game.hud._pickup.text and "地更滑" in game.hud._pickup.text, "live ice entry explains the new surface and drums")
	await _capture("03_狂欢时刻")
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
	_check(game.account.profile.coins == 0 and not game.hud._earnings.visible, "offline trial completion leaves the wallet unchanged and shows no reward")
	var seal := game.round_state.score
	var second_window := PersonalRecord.new(game.account.storage)
	_check(seal > 0 and second_window.score == seal and game.record.score == seal, "completed drum score survives reopening")
	second_window.finish("paint", seal + 15)
	game.record.finish("drum", seal + 5)
	game.record.finish("escape", seal + 1000)
	_check(game.record.score == seal + 15 and PersonalRecord.new(game.account.storage).score == seal + 15,
			"another window's higher score survives a stale finish and escape lives")
	_click(Vector2(5, 5))
	game._physics_process(STEP)
	_check(game.round_state.score == seal and game.round_state.tick == 10800, "result mutated after the deadline")
	await _capture("04_result")
	await process_frame
	await process_frame
	_click(button.get_global_rect().get_center())
	_finish_countdown()
	_check(game.screen == Game.Screen.PLAY and game.round_state.score == 0
			and not game.court.ice and game.round_state.best_combo == 0, "restart must reset the session")
	print("Opening chain: %d hits / %d points. End-to-end result: %d points." % [normal_hits, normal_score, seal])
	await _check_pickup_and_resize()
	await _test_competitions()
	_finish()

func _finish_countdown() -> void:
	_check(game.screen == Game.Screen.COUNTDOWN, "expected ready countdown, got screen %d, paused=%s, difficulty=%d" %
			[game.screen, game.manual_pause, game.tuning.practice_difficulty])
	if game.screen != Game.Screen.COUNTDOWN:
		return
	# The desktop runner may lose focus to a second Godot process between rounds.
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	var start := game.court.position_of(0)
	_touch(Vector2(300, 290), true)
	_touch(Vector2(180, 290), false)
	for i in game.tuning.ready_seconds * Engine.physics_ticks_per_second:
		game._physics_process(STEP)
	_check(game.screen == Game.Screen.PLAY and game.round_state.tick == 0
			and game.court.position_of(0) == start and not game.round_state.has_launched,
			"countdown ended in screen %d with %d ready ticks, game tick %d, launched=%s" %
			[game.screen, game.countdown_ticks, game.round_state.tick, game.round_state.has_launched])

func _press_action(label: String) -> bool:
	# Container layout settles on idle frames after switching cards.
	await process_frame
	await process_frame
	for button: Button in game.hud.find_children("*", "Button", true, false):
		if button.text == label and button.is_visible_in_tree():
			_click(button.get_global_rect().get_center())
			return true
	errors.append("missing action: " + label)
	return false

func _start_trial_from_shop() -> bool:
	if not await _press_action("商店与衣柜"):
		return false
	await process_frame
	await process_frame
	# The shop opens on a new offer. Switch to the closet to practise in the equipped outfit.
	var closet := game.wardrobe.find_child("Page_closet", true, false) as Button
	_click(closet.get_global_rect().get_center())
	await process_frame
	var trial := game.wardrobe.find_child("Trial", true, false) as Button
	if trial == null or not trial.is_visible_in_tree():
		errors.append("wardrobe trial button unavailable")
		return false
	_click(trial.get_global_rect().get_center())
	_check(game.screen == Game.Screen.COUNTDOWN, "wardrobe trial started the selected mode")
	return game.screen == Game.Screen.COUNTDOWN

func _test_competitions() -> void:
	game.tuning.practice_bot_count = Settings.practice_bot_count
	game.tuning.practice_seed = 24371
	game._bot_skin_rng.seed = 40097
	game._bot_trail_rng.seed = 3951
	game._bot_impact_rng.seed = 8221
	var saved_profile := game.account.profile.duplicate(true)
	await _press_action("暂停")
	await _press_action("返回大厅")
	var original_size := root.size
	for level in 3:
		await process_frame
		var label: String = ["低难度", "中难度", "高难度"][level]
		if level == 0:
			await _capture("practice_setup")
		game.tuning.practice_difficulty = level
		var player_outfit: Dictionary = saved_profile.equipped
		if level == 0:
			player_outfit = {"skin": "milk_mouse", "trail": "stars", "impact": "prism"}
			game._open_wardrobe()
			game._shop_action("try", player_outfit)
		elif not await _start_trial_from_shop():
			return
		game.suspended = false
		_check(game.bots[0].profile == game.bots[0].PRESETS[level], "incorrect AI profile for " + label)
		_finish_countdown()
		if game.screen != Game.Screen.PLAY:
			return
		_check(game.bots.size() == 6 and game.court.seat_count() == 7, "wrong default roster")
		var outfits := _check_practice_outfits(player_outfit)
		# Exercise a real human shot while the six brains control their own seats.
		var finger := root.get_visible_rect().size * Vector2(0.47, 0.61)
		_touch(finger, true)
		_touch(finger - Vector2.RIGHT * root.get_visible_rect().size.y * 0.22, false)
		_check(game.round_state.has_launched, "human input failed with six bots present")
		_touch(finger, true)
		_touch(finger - Vector2.RIGHT * root.get_visible_rect().size.y * 0.22, false)
		_check(game.round_state.seats[0].launches == 1, "releasing during cooldown must not queue a launch")
		for i in 44:
			game._physics_process(STEP)
		_touch(finger, true)
		_check(game.sling.is_dragging(), "a touch starting late in cooldown should retain its anchor")
		for i in 6:
			game._physics_process(STEP)
		_touch(finger - Vector2.RIGHT * root.get_visible_rect().size.y * 0.22, false)
		_check(game.round_state.seats[0].launches == 2, "a gesture spanning cooldown launches on eligible release")
		for i in 40:
			game._physics_process(STEP)
		await _press_action("暂停")
		var tick_before := game.round_state.tick
		var pos_before := game.court.position_of(3)
		for i in 75:
			game._physics_process(STEP)
		_check(game.manual_pause and game.round_state.tick == tick_before and game.court.position_of(3) == pos_before,
				"pause advanced the clock or moved a rival")
		await _press_action("继续对局")
		if level == 1:
			await _capture("practice_match")
		for i in range(game.round_state.tick, 9000):
			game._physics_process(STEP)
		_check(game.court.ice and game.round_state.seconds_left() == 30, "seven-seat ice transition")
		if level == 1:
			await _capture("practice_ice")
		for i in range(game.round_state.tick, 10800):
			game._physics_process(STEP)
		if game.screen != Game.Screen.RESULT:
			errors.append("match did not finish at three minutes on " + label)
			return
		_check(_check_practice_outfits(player_outfit) == outfits, "bot outfits changed during drum practice")
		_check(game.account.profile == saved_profile, "practice or trial altered the saved account")
		var rows := game.round_state.standings()
		var scores := PackedInt32Array()
		for seat in range(1, game.round_state.seats.size()):
			var rival := game.round_state.seats[seat]
			_check(rival.score > 0 and rival.launches > 1, "inactive bot %d on %s" % [seat, label])
			scores.append(rival.score)
		for index in range(1, rows.size()):
			_check(rows[index - 1].score >= rows[index].score, "standings out of order")
		print("Full match, %s, %d seats, scores by bot seat: %s" % [label, rows.size(), scores])
		if level == 1:
			await _capture("practice_results")
			if resize_check:
				for target: Vector2i in [Vector2i(960, 432), Vector2i(480, 720), original_size]:
					await _resize_window(target)
					_check(root.get_visible_rect().encloses(game.hud.start_button.get_global_rect()), "restart clipped")
					await _capture("results_%dx%d" % [target.x, target.y])
		if level < 2:
			await _press_action("返回大厅")
			_check(game.screen == Game.Screen.INTRO and game.bots.is_empty(), "old bots survived return to setup")
		else:
			await _press_action("再来一局")
			_check(game.bots.size() == 6 and game.bots[0].profile == game.bots[0].PRESETS[level], "rematch changed roster or level")
			_check(_check_practice_outfits(saved_profile.equipped) != outfits, "seeded rematch kept the same six bot outfits in seat order")
			_finish_countdown()
			for player in game.round_state.seats:
				_check(player.score == 0 and player.launches == 0, "rematch carried previous results")

func _check_practice_outfits(player_outfit: Dictionary) -> Array:
	var player := game.court._balls[0].view
	_check(player.skin_id == player_outfit.skin and player.trail_id == player_outfit.trail and player.impact_id == player_outfit.impact,
			"bot draw replaced player's equipped or trial outfit")
	var unlocked_only := true
	var skins := PackedStringArray()
	var outfits := []
	var seen_trails := {}
	var seen_impacts := {}
	var catalog_trails := Catalog.ids("trail")
	for seat in range(1, game.court.seat_count()):
		var view := game.court._balls[seat].view
		var product := Catalog.item(view.skin_id)
		_check(product != null and product.slot == "skin" and catalog_trails.has(view.trail_id), "bot got an invalid skin or trail")
		_check(view.skin_id != player.skin_id and not skins.has(view.skin_id), "avoidable duplicate practice skin")
		skins.append(view.skin_id)
		seen_trails[view.trail_id] = int(seen_trails.get(view.trail_id, 0)) + 1
		_check(view.impact_id in Catalog.ids("impact"), "bot got a non-catalog collision effect")
		seen_impacts[view.impact_id] = true
		outfits.append([view.skin_id, view.trail_id, view.impact_id])
		if view.skin_id not in game.account.profile.owned:
			unlocked_only = false
	_check(not unlocked_only, "practice bots were restricted to the starter inventory")
	_check(seen_impacts.size() == mini(Catalog.ids("impact").size(), outfits.size()), "available impact effects were skipped")
	_check(seen_trails.size() == mini(catalog_trails.size(), outfits.size()), "available trail varieties were skipped")
	if not catalog_trails.is_empty():
		var expected_min := floori(float(outfits.size()) / catalog_trails.size())
		var expected_max := ceili(float(outfits.size()) / catalog_trails.size())
		for trail in catalog_trails:
			var uses := int(seen_trails.get(trail, 0))
			_check(uses >= expected_min and uses <= expected_max, "one bot trail repeated before the other options")
	return outfits

func _resize_window(size_to_test: Vector2i) -> void:
	root.size = size_to_test
	await process_frame
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw


func _check_pickup_and_resize() -> void:
	# Strike a naturally generated grow pickup using a normal pointer gesture.
	for seed_value in 32:
		game.court.reset_court(seed_value)
		if game.court.pickups.drops[0].kind == &"grow":
			break
	var item := game.court.pickups.drops[0]
	var viewport_size := root.get_visible_rect().size
	var finger := viewport_size * Vector2(0.5, 0.63)
	var direction := game.court.ball_position.direction_to(item.position)
	_touch(finger, true)
	_touch(finger - direction * (minf(viewport_size.x, viewport_size.y) * 0.23), false)
	for i in 60:
		game._physics_process(STEP)
		if game.court.grow_left > 0.0:
			break
	_check(game.court.grow_left > 0.0 and game.court.ball_radius == Settings.ball_radius * 3.0,
			"visible first pickup did not grow the player through the main scene")
	await _capture("05_pickup")
	if resize_check:
		var original := root.size
		var tick_before := game.round_state.tick
		await _resize_window(Vector2i(480, 720))
		_check(game.screen == Game.Screen.PLAY and game.round_state.tick == tick_before
				and game.court.grow_left > 0.0, "resizing interrupted the current run")
		var world_view := root.get_visible_rect().size / game.camera.zoom
		_check(world_view.y <= game.court.court_size.y + 221.0, "excessive off-court space after portrait resize")
		await _capture("play_480x720")
		await _resize_window(original)

func _test_round_rules() -> void:
	var group := RoundState.new(Settings, 60, 3)
	_check(group.begin_launch(1) and group.begin_launch(2) and not group.begin_launch(1), "cooldowns shared between seats")
	_check(group.record_hit(0) == 0 and group.record_hit(1) == 10 and group.record_hit(2) == 10, "hit attributed to wrong ball")
	var tied := group.standings()
	_check(tied[0].seat == 1 and tied[1].seat == 2 and tied[0].rank == 1 and tied[1].rank == 1 and tied[2].rank == 3, "incorrect shared ranks")
	_check(group.record_hit(2) == 20 and group.seats[1].combo == 1, "rival combo changed another player's streak")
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


func _finish(success_message := "input, physics, pickups, responsive HUD, three difficulties, seven seats, full matches, pause and rematch.") -> void:
	# The accelerated round can submit an entire series of hits in one audio buffer.
	# Release the game and allow the mixer to retire those voices before shutting down.
	game.queue_free()
	await create_timer(0.4).timeout
	for message in errors:
		printerr("FAIL: " + message)
	if errors.is_empty():
		print("PASS: " + success_message)
	quit(0 if errors.is_empty() else 1)
