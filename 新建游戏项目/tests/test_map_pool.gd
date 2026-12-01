extends "res://tests/test_drum_game.gd"
## Exercise the lobby, rematch and all seeded maps through short seven-seat rounds.

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1152, 648)
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	game.account.storage = "user://test_runs/maps_%d" % OS.get_process_id()
	game.tuning = game.tuning.duplicate()
	game.tuning.round_seconds = 5
	game.tuning.ice_seconds = 1
	game.tuning.ready_seconds = 1
	LobbyFixture.open(self, game)
	game.set_physics_process(false)
	_check_clipped_art()
	await _capture("大厅")
	await _check_random_rounds()
	for mode: String in ModeCatalog.ENTRIES:
		if not await _press_action(ModeCatalog.title(mode)):
			break
		for index in ModeCatalog.MAPS[mode].size():
			game.tuning.practice_seed = index
			if not await _start_trial_from_shop():
				break
			if not _check_opening(mode, index):
				break
			_finish_countdown()
			if not capture_dir.is_empty() and index > 0:
				await _capture_floor(mode, index)
			_play_to_result()
			_check(game.screen == Game.Screen.RESULT and game.hud._final_board.rows.size() == 7,
					"%s map %d completed into the seven-seat ranking" % [mode, index])
			if index == 4:
				await _capture("%s_七人结算" % mode)
			if not await _press_action("返回大厅"):
				break
	print("MAP_POOL_ERRORS=", errors.size())
	for failure in errors:
		printerr("FAIL: ", failure)
	game.queue_free()
	await create_timer(0.2).timeout
	quit(0 if errors.is_empty() else 1)

func _check_clipped_art() -> void:
	var field := game.court
	var tile := preload("res://modes/paint/paint_view.gd").Patch.new()
	tile.texture = ImageTexture.create_from_image(Image.create_empty(8, 8, false, Image.FORMAT_RGBA8))
	tile.scale_px = 1
	for index in range(1, field.geometry.COUNT):
		var size := field.geometry.size_for(index)
		var outline := field.geometry.outline(index, size)
		var floor_area := _polygon_area(outline)
		var surface := field._surface
		surface.layout_index = index
		surface.size = size
		surface._fit_sky(outline, Color.WHITE)
		var exterior := 0.0
		for face in surface._sky_faces:
			exterior += _polygon_area(face)
		var sky := Rect2(Vector2.ZERO, size).grow(maxf(size.x, size.y))
		_check(absf(sky.get_area() - exterior - floor_area) < 2, "云海与地板无重叠、无空洞：地图 %d" % index)
		var painted := 0.0
		for y in 4:
			for x in 4:
				tile.span = size * 0.25
				tile.position = Vector2(x, y) * tile.span
				tile.fit_outline(outline)
				for face in tile.faces:
					painted += _polygon_area(face)
		_check(absf(painted - floor_area) < 2, "墨迹覆盖完整可玩轮廓：地图 %d" % index)
	tile.free()
	field._surface.layout_index = field.layout_index
	field._surface.size = field.court_size

func _polygon_area(points: PackedVector2Array) -> float:
	var twice := 0.0
	for i in points.size():
		twice += points[i - 1].cross(points[i])
	return absf(twice) * 0.5

func _check_random_rounds() -> void:
	_check(game.tuning.practice_seed < 0 and game.tuning.practice_difficulty == 1, "default random map and medium AI")
	var mode := game.hud.selected_mode
	var previous_index := -1
	var fixture_seed := 0
	for round_no in 3:
		await process_frame
		await process_frame
		# Choose a known global RNG state so this check can distinguish a redraw from a cached map.
		var expected := previous_index
		while expected == previous_index:
			fixture_seed += 1
			seed(fixture_seed)
			expected = posmod(randi(), ModeCatalog.MAPS[mode].size())
		seed(fixture_seed)
		if game.screen == Game.Screen.RESULT:
			_click(game.hud.start_button.get_global_rect().get_center())
		elif not await _start_trial_from_shop():
			return
		if not _check_opening(mode, expected):
			return
		_finish_countdown()
		_play_to_result()
		previous_index = expected
		if round_no > 0 and not await _press_action("返回大厅"):
			return

func _play_to_result() -> void:
	for tick in 330:
		game._physics_process(STEP)
		if game.screen == Game.Screen.RESULT:
			break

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
