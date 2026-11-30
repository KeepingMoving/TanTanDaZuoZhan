extends "res://tests/test_drum_game.gd"
## Exercise the first visit through the same viewport input used by real players.

const Lesson := preload("res://tutorial/first_shot.gd")
const Match := preload("res://network/hosted_drum_match.gd")

var profiles := "user://test_runs/first_shot_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var roster := PackedStringArray()


func _run() -> void:
	root.size = Vector2i(1152, 648)
	await _open("complete")
	await _play_lesson()
	await _reopen_in_lobby("complete")
	# A fresh player who skipped the opening match still needs every mode objective.
	await _open("novice")
	var opening_skip := _lesson().find_child("SkipLesson", true, false) as Button
	_click(opening_skip.get_global_rect().get_center())
	await process_frame
	for mode in ["drum", "paint", "escape"]:
		await _practice_lesson(mode)
		await _reopen_in_lobby("novice")
		_check(not game.account.needs_mode_lesson(mode), "mode completion survives a fresh scene: " + mode)
		if await _open_trial(mode):
			_check(game.screen == Game.Screen.COUNTDOWN and _lesson() == null, "repeat trial enters gameplay: " + mode)
		await _reopen_in_lobby("novice")
	await _open("skip")
	await _skip_lesson()
	await _reopen_in_lobby("skip")
	await _open("interrupted")
	_check(_lesson() != null, "a separate profile gets its own first visit")
	await _reopen_in_lobby("interrupted")

	var returning := profiles.path_join("returning")
	DirAccess.make_dir_recursive_absolute(returning)
	var nickname := FileAccess.open(returning.path_join("nickname.json"), FileAccess.WRITE)
	nickname.store_string(JSON.stringify({"name": "老朋友"}))
	nickname.close()
	await _open("returning")
	_check(_lesson() == null and game.screen == Game.Screen.INTRO and game.account.nickname == "老朋友",
			"an older profile with a saved name opens its existing lobby")
	# Old builds used this same marker for both completion and the explicit skip.
	DirAccess.make_dir_recursive_absolute(returning.path_join("mode_drum.seen"))
	if await _open_trial("drum"):
		_check(_lesson() == null and game.screen == Game.Screen.COUNTDOWN, "a completed or skipped old drum course stays dismissed")
	await _reopen_in_lobby("returning")
	if await _open_trial("paint"):
		_check(_lesson() != null and game.account.needs_mode_lesson("paint"), "legacy profiles can learn an unseen mode")
	await _reopen_in_lobby("returning")
	if await _open_trial("paint"):
		var resumed := _lesson()
		_check(resumed != null and resumed.step_index == 0, "interrupted mode restarts on its first objective")
		if resumed:
			await _launch_at_goal(resumed, true)
			_check(await _wait_for(func(): return game.account.mode_lesson_steps("paint") == 1, 3),
					"the completed loop is saved immediately, even during its celebration")
	await _reopen_in_lobby("returning")
	if await _open_trial("paint"):
		var resumed := _lesson()
		_check(resumed != null and resumed.step_index == 1, "after a restart, a previously learned step is not repeated")
		if resumed:
			var escape_key := InputEventKey.new()
			escape_key.keycode = KEY_ESCAPE
			escape_key.pressed = true
			root.push_input(escape_key, true)
			await process_frame
			_check(game.screen == Game.Screen.COUNTDOWN and not game.account.needs_mode_lesson("paint"),
					"Escape skips just the mode and resumes its wardrobe trial")
			_check(game.account.needs_mode_lesson("escape"), "skipping a paint lesson leaves escape available")
	var old_record := PersonalRecord.new(profiles.path_join("scored"))
	old_record.finish("paint", 450)
	await _open("scored")
	_check(_lesson() == null and game.screen == Game.Screen.INTRO and game.record.score == 450,
			"a returning player with a score but no nickname keeps the record and bypasses the lesson")
	await _close_game()
	# The last lobby track is released on the audio thread, after the scene is gone.
	await create_timer(0.4).timeout
	for error in errors:
		printerr("FAIL ", error)
	print("FIRST_SHOT_ERRORS=", errors.size())
	quit(0 if errors.is_empty() else 1)


func _open(slot: String) -> void:
	await _close_game()
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	game.account.storage = profiles.path_join(slot)
	root.add_child(game)
	current_scene = game
	await process_frame
	await process_frame


func _close_game() -> void:
	if is_instance_valid(game):
		game.queue_free()
		await process_frame
		await process_frame
		game = null


func _lesson() -> Lesson:
	return game.get_node_or_null("FirstShotLayer/FirstShot") as Lesson


func _reopen_in_lobby(slot: String) -> void:
	await _open(slot)
	_check(_lesson() == null and game.screen == Game.Screen.INTRO and game.hud.start_button.is_visible_in_tree(),
			"next launch goes directly to the lobby: " + slot)


func _play_lesson() -> void:
	var lesson := _lesson()
	_check(lesson != null and game.screen == Game.Screen.TUTORIAL, "fresh player starts in the lesson")
	if lesson == null:
		return
	var skip := lesson.find_child("SkipLesson", true, false) as Button
	var court := game.court
	if skip == null:
		_check(false, "lesson needs a skip button")
		return
	var match_before: Match = lesson._lane.match_state
	var local_ball := court._balls[0].view
	_check(match_before.court == court and court.is_visible_in_tree(), "first shot uses the visible main scene court")
	var bot_start := PackedVector2Array()
	for seat in range(1, court.seat_count()):
		bot_start.append(court.position_of(seat))
	var wallet := game.account.profile.duplicate(true)
	_check(skip.is_visible_in_tree(), "skipping is possible before the first shot")
	await _capture("01_第一次起手")
	var start := court.get_global_transform_with_canvas() * court.ball_position
	var pull := minf(root.get_visible_rect().size.x, root.get_visible_rect().size.y) * 0.20
	if await _wait_for(func(): return lesson._marks.assisted, 7.0):
		_check(lesson.phase == Lesson.Phase.AIM and lesson.step_index == 0,
				"an idle player receives a stronger visual hint without advancing")
	else:
		_check(false, "idle hint missing")
	_check_coaches(match_before, bot_start)
	await _capture("01b_等待时的示范与陪练")
	_click(start)
	await process_frame
	_check(lesson.phase == Lesson.Phase.AIM, "a tap without pulling leaves the lesson ready")
	var interrupted_pull := start - Vector2.RIGHT * pull
	_mouse_button(start, true)
	_mouse_motion(interrupted_pull)
	lesson.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	lesson.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_mouse_button(interrupted_pull, false)
	_check(lesson.phase == Lesson.Phase.AIM, "leaving the app while aiming cancels the armed shot")
	_mouse_button(start, true)
	_mouse_motion(start + Vector2.DOWN * pull)
	_mouse_button(start + Vector2.DOWN * pull, false)
	_check(lesson.phase == Lesson.Phase.FLIGHT, "a real off-target release moves the ball")
	# A coach's impact may arrive in the same physics step as the player's miss.
	match_before.drum_scored.emit(2, court.drum_positions.find(lesson.goal_point()), 1, 10)
	_check(lesson.phase == Lesson.Phase.FLIGHT, "another seat's impact never credits the local shot")
	await _wait_for_phase(lesson, Lesson.Phase.AIM, 3.0)
	_check(lesson.phase == Lesson.Phase.AIM and lesson.step_index == 0 and lesson._lane.match_state == match_before
			and match_before.rules.seats[0].launches >= 1, "a miss offers another shot in the same ongoing match")
	await _launch_at_goal(lesson, false)
	_check(lesson.phase == Lesson.Phase.FLIGHT, "completion waits for the physical impact")
	var suspended_at := court.ball_position
	var suspended_tick := match_before.rules.tick
	lesson.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	for frame in 20:
		lesson._physics_process(1.0 / Engine.physics_ticks_per_second)
	_check(lesson.phase == Lesson.Phase.FLIGHT and court.ball_position == suspended_at
			and match_before.rules.tick == suspended_tick, "backgrounding in flight suspends the whole practice match")
	lesson.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await _wait_for_phase(lesson, Lesson.Phase.HIT, 3.0)
	_check(lesson.phase == Lesson.Phase.HIT, "resuming the same flight reaches a real drum and triggers feedback")
	await _capture("02_第一声鼓点")
	if not await _wait_for(func(): return game.screen == Game.Screen.PLAY, 3.0):
		_check(false, "finishing the opening shot should lift the guide and continue an active warm-up")
		return
	_check(game.simulation == match_before and game.court._balls[0].view == local_ball and game.court.seat_count() == 4,
			"the first shot continues in place with the same match, player and three coaches")
	await _capture("03_原场自由热身")
	_check(await _wait_for(func(): return match_before.can_launch(0), 3.0), "control becomes available in free play")
	var launches := match_before.rules.seats[0].launches
	var anchor := root.get_visible_rect().size * Vector2(0.48, 0.57)
	_touch(anchor, true)
	_touch(anchor - Vector2(130, 0), false)
	_check(match_before.rules.seats[0].launches == launches + 1, "a real touch shot moves the same player in the warm-up")
	if await _wait_for(func(): return game.screen == Game.Screen.RESULT, 39.0):
		await _capture("04_热身结算")
		_check(game.hud._change.is_visible_in_tree() and game.hud._change.text == "返回大厅",
				"the player can return to the lobby from the warm-up result")
		if await _press_action("快速匹配"):
			var learned := _lesson()
			_check(game.screen == Game.Screen.TUTORIAL and learned != null and learned.lesson_mode == &"drum"
					and learned.step_index == 1,
					"quick match from warm-up resumes with charge after a real combo")
	else:
		_check(false, "the finite warm-up reaches its result after the final whistle")
	_check(game.wire == null and game.record.score == 0 and game.account.profile == wallet,
			"learning the shot has no wallet, record or network side effects")


func _check_coaches(match_state: Match, before: PackedVector2Array) -> void:
	var court := match_state.court
	_check(court.seat_count() == 4 and match_state.rules.seats.size() == 4,
			"each training match has the local player and three active coach seats")
	var names := PackedStringArray()
	var skins := PackedStringArray()
	var moving := 0
	for seat in range(1, court.seat_count()):
		var avatar := court._balls[seat].view
		if seat <= before.size() and court.position_of(seat).distance_to(before[seat - 1]) > 1.0 and match_state.rules.seats[seat].launches > 0:
			moving += 1
		_check(not avatar.display_name.is_empty() and not names.has(avatar.display_name),
				"each training opponent has a distinct displayed name")
		names.append(avatar.display_name)
		if not skins.has(avatar.skin_id):
			skins.append(avatar.skin_id)
	_check(moving >= 2, "at least two real coaches fired and moved while the player was idle")
	_check(skins.size() >= 2, "training opponents wear distinguishable outfits")
	if roster.is_empty():
		roster = names
	_check(names == roster, "the training roster is stable between visits and modes")


func _skip_lesson() -> void:
	var lesson := _lesson()
	if lesson == null:
		_check(false, "skip case starts on a new tutorial")
		return
	var old_anchor := root.get_visible_rect().size * Vector2(0.5, 0.55)
	_mouse_button(old_anchor, true)
	_mouse_motion(old_anchor - Vector2(140, 0))
	await _resize_window(Vector2i(640, 360))
	_mouse_button(root.get_visible_rect().size * 0.5, false)
	_check(lesson.phase == Lesson.Phase.AIM,
			"resizing mid-drag cancels the stale gesture instead of firing into the new view")
	var skip := lesson.find_child("SkipLesson", true, false) as Button
	if skip == null:
		_check(false, "skip action missing")
		return
	_check(root.get_visible_rect().encloses(skip.get_global_rect()), "skip remains on screen in a small window")
	var view := game.court.get_global_transform_with_canvas()
	for point: Vector2 in [game.court.ball_position, lesson.goal_point()]:
		var screen_point := view * point
		_check(root.get_visible_rect().has_point(screen_point) and not skip.get_global_rect().has_point(screen_point),
				"the player and current target stay visible and outside the skip hit area in a small viewport")
	await _capture("05_小屏场内引导")
	await _check_plaque_while_aiming(lesson)
	var point := root.get_visible_rect().size * Vector2(0.50, 0.57)
	_touch(point, true)
	_touch(point - Vector2(0.20 * root.get_visible_rect().size.y, 0), false)
	_check(lesson.phase == Lesson.Phase.FLIGHT, "a finger release launches in the lesson")
	_click(skip.get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(game.screen == Game.Screen.INTRO and game.wire == null and game.simulation == null,
			"a mid-flight skip exits without starting a match behind the tutorial")


func _check_plaque_while_aiming(lesson: Lesson) -> void:
	for window_size: Vector2i in [Vector2i(1152, 648), Vector2i(994, 577), Vector2i(640, 360)]:
		await _resize_window(window_size)
		if not lesson._marks.assisted:
			for tick in ceili(lesson.style.help_delay * Engine.physics_ticks_per_second) + 1:
				lesson._physics_process(1.0 / Engine.physics_ticks_per_second)
		var expected: String = Lesson.Lane.COPY[lesson._lane.step][2]
		_check(lesson._overlay._hint.text == expected, "idle shows the longer cue")
		_check_plaque(lesson, "idle at %d" % window_size.x)
		await _capture("提示牌_%d_示范" % window_size.x)
		var anchor := root.get_visible_rect().size * 0.5
		var pulled := anchor - Vector2.RIGHT * root.get_visible_rect().size.y * 0.22
		_mouse_button(anchor, true)
		_mouse_motion(pulled)
		await process_frame
		_check(lesson._overlay._hint.text == "松手！", "an aimed pull shows the release cue")
		_check_plaque(lesson, "aim at %d" % window_size.x)
		await _capture("提示牌_%d_松手" % window_size.x)
		lesson.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		lesson.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		_mouse_button(pulled, false)


func _check_plaque(lesson: Lesson, context: String) -> void:
	var overlay := lesson._overlay
	var hint: Label = overlay._hint
	var type_size := hint.get_theme_font_size("font_size")
	var pixels := float(root.size.y) / root.get_visible_rect().size.y
	# The porcelain artwork's circular socket is at (119, 101) on its 210 px-high source.
	var socket := overlay._plate.position + Vector2(119, 101) * overlay._plate.size.y / 210.0
	_check(overlay._badge_rect.get_center().distance_to(socket) < 1.0, "badge ink centered in socket: " + context)
	_check(overlay.find_child("CoachMode", true, false) == null, "one visible instruction: " + context)
	_check(overlay._plate.encloses(hint.get_rect()) and not hint.get_rect().intersects(overlay._badge_rect),
			"the text area stays inside the plaque and clear of the medal: " + context)
	_check(not overlay._plate.intersects(overlay._skip.get_rect()), "the plaque leaves room for skip: " + context)
	_check(type_size * pixels >= 20.0, "the cue is readable in physical pixels: " + context)
	_check(hint.get_visible_line_count() == hint.get_line_count(), "all wrapped lines are shown: " + context)
	for i in hint.text.length():
		var glyph := hint.get_character_bounds(i)
		if not hint.text[i].strip_edges().is_empty():
			_check(glyph.has_area() and Rect2(Vector2.ZERO, hint.size).grow(1).encloses(glyph),
					"the entire glyph fits in the label: %s %s" % [context, hint.text[i]])


func _wait_for_phase(lesson: Lesson, phase: int, seconds: float) -> void:
	await _wait_for(func(): return is_instance_valid(lesson) and lesson.phase == phase, seconds)


func _wait_for(condition: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await physics_frame
	return condition.call()


func _open_trial(mode: String) -> bool:
	if not await _press_action(ModeCatalog.title(mode)) or not await _press_action("商店与衣柜"):
		return false
	await process_frame
	var closet := game.wardrobe.find_child("Page_closet", true, false) as Button
	_click(closet.get_global_rect().get_center())
	await process_frame
	var trial := game.wardrobe.find_child("Trial", true, false) as Button
	if not trial or not trial.is_visible_in_tree():
		_check(false, "missing trial button: " + mode)
		return false
	_click(trial.get_global_rect().get_center())
	await process_frame
	return true


func _launch_at_goal(lesson: Lesson, finger: bool, charge := false) -> void:
	var court := game.court
	var direction := court.ball_position.direction_to(lesson.goal_point())
	var viewport_size := root.get_visible_rect().size
	var anchor := viewport_size * Vector2(0.50, 0.55)
	var release := anchor - direction * minf(viewport_size.x, viewport_size.y) * 0.20
	if finger:
		_touch(anchor, true)
		_touch(release, false)
	else:
		_mouse_button(anchor, true)
		_mouse_motion(release)
		if charge:
			await create_timer(0.8).timeout
		_mouse_button(release, false)


func _practice_lesson(mode: String) -> void:
	var wallet := game.account.profile.duplicate(true)
	if not await _open_trial(mode):
		return
	var lesson := _lesson()
	if lesson == null:
		_check(false, "first trial did not open mode lesson: " + mode)
		return
	var court := game.court
	var same_match: Match = lesson._lane.match_state
	_check(lesson.lesson_mode == StringName(mode) and game.wire == null and same_match.court == court
			and court.is_visible_in_tree() and court.appearance_mode == mode,
			"the lesson runs on the actual selected practice court: " + mode)
	var bot_start := PackedVector2Array()
	for seat in range(1, court.seat_count()):
		bot_start.append(court.position_of(seat))
	await create_timer(1.9).timeout
	_check_coaches(same_match, bot_start)
	_check(lesson.step_index == 0 and lesson.phase == Lesson.Phase.AIM, "coach play cannot complete the player's objective")
	var drums: Array[int] = []
	var hit_points: Array[int] = []
	var pickups: Array[StringName] = []
	var exits: Array[int] = []
	var bumps: Array[float] = []
	court.seat_drum_hit.connect(func(seat: int, drum: int) -> void:
		if seat == 0: drums.append(drum))
	same_match.drum_scored.connect(func(seat: int, _drum: int, _combo: int, points: int) -> void:
		if seat == 0: hit_points.append(points))
	court.seat_item_collected.connect(func(seat: int, kind: StringName) -> void:
		if seat == 0: pickups.append(kind))
	court.seat_exited.connect(func(seat: int) -> void: exits.append(seat))
	court.pair_bumped.connect(func(a: int, b: int, speed: float) -> void:
		if (a == 0 and b == 1) or (a == 1 and b == 0): bumps.append(speed))
	var steps: Array[int] = []
	lesson.step_learned.connect(func(completed: int) -> void: steps.append(completed))
	var count := 4 if mode == "drum" else 2
	_check(lesson.step_count() == count, "the course offers the expected number of objectives: " + mode)
	for index in count:
		if not await _wait_for(func(): return is_instance_valid(lesson) and lesson.step_index == index and lesson.phase == Lesson.Phase.AIM, 3.0):
			_check(false, "next objective did not open: %s %d" % [mode, index])
			return
		_check(lesson._lane.match_state == same_match and same_match.court == court, "the same match survives every objective")
		if mode == "drum" and index >= 2:
			_check(game.account.needs_mode_lesson("drum") and game.account.mode_lesson_steps("drum") == index,
					"the next drum objective remains pending and the preceding one is saved")
		_check_plaque(lesson, "%s step %d" % [mode, index])
		await _capture("%s_%d_目标" % [mode, index + 1])
		if mode == "drum" and index == 3:
			_check(same_match.rules.is_ice() and court.ice and court.drum_radius > game.tuning.drum_radius,
					"the finale starts immediately with real ice and expanded drums")
			var ice_score := same_match.rules.score
			var anchor := root.get_visible_rect().size * 0.5
			_touch(anchor, true)
			_touch(anchor + Vector2.DOWN * root.get_visible_rect().size.y * 0.04, false)
			_check(lesson.phase == Lesson.Phase.FLIGHT, "an off-target finale gesture releases a real shot")
			await _wait_for_phase(lesson, Lesson.Phase.AIM, 3.0)
			_check(lesson.phase == Lesson.Phase.AIM and court.ball_position.is_equal_approx(lesson._lane.start)
					and steps.size() == 3, "a missed ice shot returns to its own checkpoint")
			for tick in 31 * Engine.physics_ticks_per_second:
				lesson._physics_process(1.0 / Engine.physics_ticks_per_second)
			_check(not same_match.finished() and court.ice and lesson.phase == Lesson.Phase.AIM and same_match.rules.score == ice_score,
					"an idle player can still take the ice shot after a full finale")
		if index == 0 and mode == "escape":
			var initial_lives: int = lesson._lane.escape.lives[0]
			# Run beyond an entire regulation escape match at the engine's fixed step.
			for tick in 95 * Engine.physics_ticks_per_second:
				lesson._physics_process(1.0 / Engine.physics_ticks_per_second)
			_check(lesson.phase == Lesson.Phase.AIM and steps.is_empty() and not same_match.finished()
					and lesson._lane.escape.lives[0] == initial_lives,
					"waiting for help past the normal round clock does not end the lesson or cost a life")
			var position_before := court.ball_position
			var anchor := root.get_visible_rect().size * 0.5
			_touch(anchor, true)
			_touch(anchor + Vector2.RIGHT * root.get_visible_rect().size.y * 0.2, false)
			await _wait_for_phase(lesson, Lesson.Phase.AIM, 3.0)
			_check(lesson.phase == Lesson.Phase.AIM and lesson.step_index == index and steps.is_empty()
					and court.ball_position.is_equal_approx(position_before) and lesson._lane.escape.lives[0] == initial_lives,
					"an outward shot resets the escape exercise with the same lives and progress")
		var charged := mode == "drum" and index == 1
		if charged:
			await _launch_at_goal(lesson, false)
			await _wait_for_phase(lesson, Lesson.Phase.AIM, 3.0)
			_check(lesson.phase == Lesson.Phase.AIM and steps.size() == 1,
					"an ordinary drum strike cannot satisfy the charged skill objective")
		hit_points.clear()
		var player_launches := same_match.rules.seats[0].launches
		await _launch_at_goal(lesson, not charged and (mode == "paint" or index == 1), charged)
		if not await _wait_for(func(): return is_instance_valid(lesson) and lesson.phase == Lesson.Phase.HIT, 3.5):
			_check(false, "actual shot did not clear %s objective %d" % [mode, index + 1])
			return
		match mode:
			"drum":
				_check(same_match.rules.seats[0].launches == player_launches + 1, "one player launch completes the drum objective")
				match index:
					0:
						_check(drums.size() >= 2 and drums[0] != drums[1] and hit_points.slice(0, 2) == [10, 20],
								"one double hit awards ten plus twenty from two real drums")
					1:
						_check(lesson.phase == Lesson.Phase.HIT and steps.size() == 2, "a fully charged shot hit the target")
					2:
						_check(hit_points.slice(0, 3) == [10, 20, 30] and not court.ice, "one regulation triple earns sixty from three successive hits")
					3:
						_check(not hit_points.is_empty() and hit_points[0] == 20 and court.ice,
								"the player's first real ice hit awards double points")
				print("DRUM_COACH ", lesson._lane.step, " points=", hit_points, " ice=", court.ice, " radius=", court.drum_radius)
			"paint":
				if index == 0:
					_check(lesson._lane.paint.board.loops[0] > 0, "real board registered a closed loop")
				else:
					_check(&"grow" in pickups, "ball collected the growth item")
			"escape":
				if index == 0:
					_check(court.ball_position.distance_to(lesson.goal_point()) < 125, "ball returned towards the highlighted safe center")
				else:
					_check(not bumps.is_empty() and 1 in exits, "real collision knocked the training rival out")
		_check(steps.size() == index + 1, "exactly one lesson step event per objective")
		_check_plaque(lesson, "%s success %d" % [mode, index])
		await _capture("%s_%d_达标" % [mode, index + 1])
	_check(await _wait_for(func(): return game.screen == Game.Screen.COUNTDOWN, 3.0), "mode lesson continues into its original trial")
	_check(game.simulation != null and game.simulation.mode == mode and game.account.profile == wallet and game.record.score == 0,
			"correct trial starts without taking tutorial points or currency")
