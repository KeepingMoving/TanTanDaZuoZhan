extends "res://tests/test_drum_game.gd"
## Exercise all six new mode/difficulty combinations through the normal main scene.
const Modes := preload("res://modes/match_modes.gd")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1152, 648)
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	game.account.storage = "user://test_runs/bot_modes_%d" % OS.get_process_id()
	game.tuning = game.tuning.duplicate()
	game.tuning.practice_seed = 7741
	root.add_child(game)
	current_scene = game
	game.set_physics_process(false)
	for id: String in ["paint", "escape"]:
		for level in 3:
			if not await _play(id, level):
				break
	print("PRACTICE_MODES_ERRORS=", errors.size())
	await _finish()

func _play(id: String, level: int) -> bool:
	var previous_best := game.record.score
	var title := Modes.title(id)
	if not await _press_action(title) or not await _press_action(["低难度","中难度","高难度"][level]):
		return false
	_check(game.hud.selected_mode == id and game.hud.selected_difficulty == level, "mode and difficulty selector")
	_check(game.hud._practice_art._title == game.hud.Lettering.texture_for(id) and game.hud.start_button.text == "开始" + title,
			"start lettering and accessible caption follow the selected mode")
	if resize_check and level == 1:
		var original := root.size
		for extent: Vector2i in [Vector2i(960, 432), Vector2i(720, 450), Vector2i(480, 720), original]:
			await _resize_window(extent)
			var card := game.hud.modal_card.get_global_rect()
			_check(root.get_visible_rect().encloses(card), "setup clipped after resize")
			_check(card.encloses(game.hud.start_button.get_global_rect()), "start outside setup")
			for tab: Button in game.hud._mode_buttons.get_children():
				_check(card.encloses(tab.get_global_rect()), "mode selector outside setup")
			if extent == Vector2i(720, 450) or extent == Vector2i(480, 720):
				await _capture("%s_setup_%dx%d" % [id, extent.x, extent.y])
	if level == 1:
		await _capture(id + "_setup")
	if not await _press_action("开始" + title):
		return false
	game.suspended = false
	_finish_countdown()
	if game.screen != Game.Screen.PLAY:
		return false
	_check(game.court.seat_count() == 7 and game.bots.size() == 6 and game.simulation.mode == id, "seven correct seats")
	var limit := 90 if id == "escape" else 180
	_check(game.round_state.seconds_left() == limit and game.hud._pause_progress.max_value == limit, "mode clock and pause progress")
	if id == "escape":
		_check(game.hud._time.text == "01:30" and game.hud._phase.text == "安全圈收缩", "逃生开场时钟和缩圈提示")
	var bot_outfits := _check_practice_outfits(game.account.profile.equipped)
	var origin := root.get_visible_rect().size * Vector2(0.48, 0.6)
	_touch(origin, true)
	_touch(origin - Vector2(root.get_visible_rect().size.y * 0.22, 0), false)
	_check(game.round_state.has_launched, "normal touchscreen launch")
	var watched := false
	for step in limit * 60:
		if game.screen == Game.Screen.RESULT:
			break
		game._physics_process(STEP)
		if level == 1 and step == 1100:
			await _capture(id + "_practice")
		if id == "escape" and level == 1:
			if step == 1:
				await _capture("escape_next_ring")
			elif step == 8 * 60:
				await _capture("escape_first_shrink")
			elif step == 42 * 60:
				await _capture("escape_cloud_bank")
		if step == 119:
			await _press_action("暂停")
			var stamp := game.round_state.tick
			game._physics_process(STEP)
			_check(game.round_state.tick == stamp and game.manual_pause, "pause preserves both clocks")
			await _press_action("继续对局")
		if step == 9000 and id == "paint":
			_check(not game.court.ice and game.simulation.variant_rules.award == 2, "double value without changing floor")
			if level == 1:
				await _capture("paint_final_phase")
		if id == "escape" and not game.own_alive and game.screen == Game.Screen.PLAY:
			watched = true
			_check(not game.simulation.can_launch(0) and game.focus_seat != 0, "spectator controls or camera")
		# Repeated deliberate exits at the low difficulty exercise actual spectator transition.
		if id == "escape" and level == 0 and step % 85 == 0 and game.simulation.can_launch(0):
			var outward: Vector2 = game.simulation.variant_rules.center.direction_to(game.court.ball_position)
			if outward.is_zero_approx():
				outward = Vector2.RIGHT
			_touch(origin, true)
			_touch(origin - outward * root.get_visible_rect().size.y * 0.23, false)
	var table := game.simulation.standings()
	var expected_best := maxi(previous_best, game._my_score(table)) if id == "paint" else previous_best
	_check(game.record.score == expected_best, "practice record uses the player's final points and excludes survival lives")
	_check(_check_practice_outfits(game.account.profile.equipped) == bot_outfits, "bot outfits must survive the whole " + id + " match")
	_check(game.screen == Game.Screen.RESULT and table.size() == 7 and game.hud._final_board.rows == table, "full final leaderboard")
	for seat in range(1, 7):
		_check(game.round_state.seats[seat].launches > 0, "bot never launched")
	if id == "paint":
		_check(game.round_state.tick == 10800 and table[0].score > 0 and game.world.layer.version > 0, "paint final state")
	else:
		_check(not game.simulation.variant_rules.reason.is_empty(), "escape end reason")
		for seat in 7:
			_check(not game.simulation.can_launch(seat), "finished escape match still accepts launch")
	print("Offline %s level %d, elapsed %.2fs, leader %d, spectator=%s" % [
			id, level, game.round_state.tick / 60.0, table[0].score, watched])
	if level == 1:
		await _capture(id + "_results")
	await _press_action("返回大厅")
	_check(game.screen == Game.Screen.INTRO and game.world.layer == null and game.court.seat_count() == 1, "old round leaked into setup")
	return true
