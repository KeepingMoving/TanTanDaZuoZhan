extends "res://tests/test_drum_game.gd"
## First-time and returning profiles use the same lobby. Exercise the coach with
## the same seat snapshots that a real multiplayer client receives.
const Coach := preload("res://tutorial/first_shot.gd")
const Match := preload("res://network/hosted_drum_match.gd")
var profiles := "user://test_runs/first_shot_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]

func _run() -> void:
	root.size = Vector2i(360, 740)
	await _open("fresh")
	_check(game.screen == Game.Screen.INTRO and game.wire == null and game.simulation == null, "fresh profile opens lobby without a training match")
	_check(game.account.needs_basic_lesson() and not game.coach.visible, "opening the game does not claim mastery")
	await _open("fresh")
	_check(game.account.needs_basic_lesson(), "reopening the lobby still offers first-shot help")
	var tuning := game.tuning.duplicate() as Game.Tuning
	tuning.ready_seconds = 0
	var host := Match.new(tuning, 3, 246)
	const GUEST := 1
	game.court.reset_court(0, 2)
	game.coach.begin("drum", GUEST, game.court, game.account)
	var initial := host.snapshot()
	initial.ready = 2
	game.coach.observe(initial)
	_check(not game.coach.visible, "countdown keeps the playfield clear")
	game.coach.observe(host.snapshot())
	_check(game.coach.phase == Coach.Phase.BASIC, "new guest gets the gesture")
	await _check_coach_type()
	host.submit_shot(0, Vector2.RIGHT, 1, 0)
	host.rules.advance_tick()
	game.coach.observe(host.snapshot())
	_check(game.account.needs_basic_lesson(), "another seat launching cannot teach the guest")
	game.coach.stop()
	await _open("fresh")
	_check(game.account.needs_basic_lesson(), "interruption before input preserves first-shot help")
	game.court.reset_court(0, 2)
	game.coach.begin("drum", GUEST, game.court, game.account)
	game.coach.observe(host.snapshot())
	host.submit_shot(GUEST, Vector2.RIGHT, 1, 0)
	host.rules.advance_tick()
	host.court.seat_drum_hit.emit(GUEST, 0)
	var confirmed := host.snapshot()
	game.coach.observe(confirmed)
	game.coach.observe(confirmed)
	_check(not game.account.needs_basic_lesson() and game.coach.phase == Coach.Phase.RULE, "confirmed first shot learns basics, even a scoring shot leaves the rule readable")
	game.coach.set_paused(true)
	_advance_cue(12)
	_check(game.account.needs_mode_lesson("drum") and game.coach.phase == Coach.Phase.RULE, "paused reading does not finish a rule")
	game.coach.set_paused(false)
	for tick in 8 * 60:
		if game.coach.phase != Coach.Phase.RULE:
			break
		game.coach._process(1.0 / 60)
	_check(game.coach.phase == Coach.Phase.WIN, "the victory condition is shown")
	_advance_cue(5)
	_check(not game.account.needs_mode_lesson("drum") and not game.coach.visible, "rule and win cue retire during play")
	host.dispose()
	await _open("fresh")
	_check(not game.account.needs_basic_lesson() and not game.account.needs_mode_lesson("drum"), "completed lessons survive restart")
	_check(game.account.needs_mode_lesson("paint") and game.account.needs_mode_lesson("escape"), "the other two modes keep their own explanations")
	var old_slot := profiles.path_join("old")
	DirAccess.make_dir_recursive_absolute(old_slot.path_join("first_shot.seen"))
	DirAccess.make_dir_recursive_absolute(old_slot.path_join("mode_escape.seen"))
	await _open("old")
	_check(not game.account.needs_basic_lesson() and not game.account.needs_mode_lesson("escape") and game.account.needs_mode_lesson("paint"), "legacy basic and mode markers survive upgrade")
	game.hud.selected_mode = "paint"
	game._open_wardrobe()
	game._shop_action("try", game.account.outfit())
	_check(game.screen == Game.Screen.COUNTDOWN and game.simulation != null and not game.coach.visible, "wardrobe trial starts its ordinary local game")
	_check(game.account.needs_mode_lesson("paint"), "wardrobe trial preserves online mode guidance")
	game.queue_free()
	await create_timer(0.25).timeout
	for error in errors:
		printerr("FAIL ", error)
	print("FIRST_SHOT_ERRORS=", errors.size())
	quit(0 if errors.is_empty() else 1)

func _check_coach_type() -> void:
	var coach := game.coach
	var overlay := coach._overlay
	var hint := overlay._hint
	var skip := overlay._skip
	var face := hint.get_theme_font("font")
	_check(face == skip.get_theme_font("font") and face.get_font_name() == "Tantan Coach Kai",
		"tutorial captions and Skip use the bundled Kai font")

	var captions: Array[String] = [hint.text]
	coach.aim(1.0)
	captions.append(hint.text)
	coach.aim(0.0)
	_advance_cue(ceili(coach.style.help_delay) + 1)
	captions.append(hint.text)
	_check(captions[0] != captions[1] and captions[0] != captions[2] and captions[1] != captions[2],
		"basic, drag and assisted prompts are all exercised")
	for mode: String in Coach.COPY:
		captions.append_array(Coach.COPY[mode])
	var glyphs := skip.text + "".join(captions)
	for i in glyphs.length():
		_check(face.has_char(glyphs.unicode_at(i)), "Kai glyph for " + glyphs[i])

	var original_size := root.size
	for extent: Vector2i in [Vector2i(320, 568), Vector2i(390, 844), Vector2i(640, 360)]:
		await _resize_window(extent)
		for caption in captions:
			overlay.set_hint(caption)
			_check(hint.get_line_count() > 0 and hint.get_visible_line_count() == hint.get_line_count(),
				"complete caption at %s: %s" % [extent, caption])
		var text_size := face.get_string_size(skip.text, HORIZONTAL_ALIGNMENT_LEFT, -1, skip.get_theme_font_size("font_size"))
		_check(Rect2(Vector2.ZERO, overlay.size).encloses(skip.get_rect()) and skip.size.x >= text_size.x and skip.size.y >= text_size.y,
			"Skip text and button fit at %s" % extent)
	await _resize_window(original_size)

func _advance_cue(seconds: int) -> void:
	for tick in seconds * 60:
		if game.coach.is_processing():
			game.coach._process(1.0 / 60.0)

func _open(slot: String) -> void:
	if is_instance_valid(game):
		game.queue_free()
		await process_frame
		await process_frame
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	game.account.storage = profiles.path_join(slot)
	root.add_child(game)
	current_scene = game
	await process_frame
