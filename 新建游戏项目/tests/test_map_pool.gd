extends "res://tests/test_drum_game.gd"
## From the lobby, select every map, play a short seven-seat match and return from its results.

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1152, 648)
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	game.account.storage = "user://test_runs/maps_%d" % OS.get_process_id()
	game.tuning = game.tuning.duplicate()
	game.tuning.round_seconds = 5
	game.tuning.ice_seconds = 1
	game.tuning.ready_seconds = 1
	root.add_child(game)
	current_scene = game
	game.set_physics_process(false)
	for mode: String in ModeCatalog.ENTRIES:
		if not await _press_action(ModeCatalog.title(mode)):
			break
		var picker := game.hud._map_picker
		_check(picker.is_visible_in_tree() and picker.item_count == 7, "six maps and a random choice")
		for index in ModeCatalog.MAPS[mode].size():
			picker.select(index + 1)
			if not await _press_action("开始" + ModeCatalog.title(mode)):
				break
			if not _check_opening(mode, index):
				break
			_finish_countdown()
			if not capture_dir.is_empty() and index > 0:
				await _capture_floor(mode, index)
			for tick in 330:
				game._physics_process(STEP)
				if game.screen == Game.Screen.RESULT:
					break
			_check(game.screen == Game.Screen.RESULT and game.hud._final_board.rows.size() == 7,
					"%s map %d completed into the seven-seat ranking" % [mode, index])
			if index == 4:
				await _capture("%s_七人结算" % mode)
			if not await _press_action("返回大厅"):
				break
	if errors.is_empty():
		game.hud._map_picker.select(0)
		game.tuning.practice_seed = 11
		if await _press_action("开始" + ModeCatalog.title(game.hud.selected_mode)):
			_check_opening(game.hud.selected_mode, 5)
	print("MAP_POOL_ERRORS=", errors.size())
	for failure in errors:
		printerr("FAIL: ", failure)
	game.queue_free()
	await create_timer(0.2).timeout
	quit(0 if errors.is_empty() else 1)

func _check_opening(mode: String, index: int) -> bool:
	var title: String = ModeCatalog.MAPS[mode][index]
	var loaded := game.screen == Game.Screen.COUNTDOWN and game.court.layout_index == index
	_check(loaded, "lobby opened " + title)
	if not loaded:
		return false
	_check(game.hud._map_name.text == title and game.hud._map_name.is_visible_in_tree(), "countdown names " + title)
	_check(game.simulation.snapshot().layout_index == index and game.court.seat_count() == 7,
			"authoritative map and seven seats for " + title)
	_check(ModeCatalog.choose_map(mode, index) == index, "random selection can draw " + title)
	return true

func _capture_floor(mode: String, index: int) -> void:
	# Use the actual camera at normal scale, then pull back for the complete playable outline.
	game._submit_launch(Vector2(1, -0.35).normalized(), 0.85, 0.0, 0)
	for tick in 52:
		game._physics_process(STEP)
	await process_frame
	await RenderingServer.frame_post_draw
	var surface := game.court._surface
	var expected_path: String = surface.Gallery.TEXTURES[mode][index - 1]
	_check(surface._variant != null and surface._variant.resource_path == expected_path,
			"actual rendered floor uses " + expected_path)
	if index == 4:
		await _capture("%s_实机" % mode)
	var zoom := game.camera.zoom
	var focus := game.camera.position
	var room := root.get_visible_rect().size - Vector2(80, 80)
	var scale_factor := minf(room.x / game.court.court_size.x, room.y / game.court.court_size.y)
	game.camera.position = game.court.court_size * 0.5
	game.camera.zoom = Vector2.ONE * scale_factor
	game.hud.hide()
	await _capture("%s_%d" % [mode, index])
	game.hud.show()
	game.camera.position = focus
	game.camera.zoom = zoom
