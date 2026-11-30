extends "res://tests/test_drum_game.gd"
## Offline nickname storage, practice roster, ball labels and the three leaderboards.
const Account := preload("res://profile/client_account.gd")
const Names := preload("res://profile/player_names.gd")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1152, 648)
	_check(Names.clean("　海  盐\n汽\t水　") == "海 盐汽水", "whitespace and multiline normalization")
	_check(Names.clean(7).is_empty() and Names.clean("\u202e\u200b").is_empty(), "invalid or invisible names")
	_check(Names.clean("一二三四五六七八九十十一") == "一二三四五六七八九十", "ten-character limit")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1024
	var extra_count := Names.BOT_NAMES.size() + 8
	var names := Names.practice_roster("冠军选手", extra_count, rng)
	var unique := {}
	for value in names:
		unique[value] = true
	_check(unique.size() == names.size() and names.size() == extra_count + 1 and names[0] == "冠军选手", "larger bot roster with a player using a curated name")
	_check(names != Names.practice_roster("冠军选手", extra_count, rng), "next round samples new bot names")
	var real_names := PackedStringArray(["冠军选手", "大杯奶茶", Names.guest(0)])
	var opponents := Names.draw_opponents(real_names, extra_count, rng)
	_check(opponents.size() == extra_count and not Array(real_names).any(func(value: String) -> bool: return opponents.has(value)), "opponent names exclude every real player even when the pool expands")
	for count in [5, 6]:
		for seed_id in 32:
			rng.seed = seed_id
			var roster := Names.draw_opponents(real_names, count, rng)
			var lengths := {}
			for opponent in roster:
				lengths[opponent.length()] = true
			_check(lengths.has_all([2, 3, 4, 5]), "mixed nickname lengths for %d opponents, seed %d" % [count, seed_id])
			rng.seed = seed_id
			_check(roster == Names.draw_opponents(real_names, count, rng), "same seed recreates the roster")
	var scene: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	game = scene.instantiate()
	game.account.storage = "user://test_runs/names_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	root.add_child(game)
	current_scene = game
	await process_frame
	var edit := game.find_child("PlayerNickname", true, false) as LineEdit
	_check(edit != null and not game.account.nickname.is_empty() and edit.text == game.account.nickname, "new player has a home nickname")
	edit.grab_focus()
	edit.text = " 冠军选手 "
	edit.text_submitted.emit(edit.text)
	_check(game.account.nickname == "冠军选手" and edit.text == "冠军选手", "saved trimmed home nickname")
	edit.grab_focus()
	edit.text = " "
	edit.release_focus()
	_check(game.account.nickname == "冠军选手" and edit.text == "冠军选手", "cancel empty rename")
	var real_storage := game.account.storage
	# A regular file cannot contain a profile directory.
	game.account.storage = real_storage.path_join("nickname.json")
	edit.grab_focus()
	edit.text = "另一个名字"
	edit.release_focus()
	_check(game.account.nickname == "冠军选手" and edit.text == "冠军选手", "failed storage write keeps the committed name")
	_check(game.hud._tag._pen.text == "未保存", "storage failure is visible at the name editor")
	game.account.storage = real_storage
	var reader := Account.new()
	reader.storage = game.account.storage
	root.add_child(reader)
	reader._load_endpoint("another-host.example:24680")
	_check(not reader.online and reader.nickname == "冠军选手", "nickname reloaded offline and retained after host selection")
	reader.free()
	for mode: String in ["drum", "paint", "escape"]:
		game.hud._select_mode(mode)
		if not await _start_trial_from_shop():
			break
		var rows := game.simulation.standings()
		var seen := {}
		var opponent_lengths := {}
		for row in rows:
			var view := game.court._balls[int(row.seat)].view
			if row.seat != 0:
				opponent_lengths[String(row.name).length()] = true
			_check(not seen.has(row.name), "duplicate practice name in " + mode)
			seen[row.name] = true
			_check(view._name_tag.text == row.name and view._name_tag.position.y > view._radius, "label belongs below matching ball in " + mode)
			_check(view._name_tag.get_theme_color("font_color") == (view.SELF_NAME_COLOR if row.seat == 0 else Color.WHITE), "local blue and other white in " + mode)
		_check(rows.size() == 7 and game.court._balls[0].view.display_name == "冠军选手", "practice seats and player identity")
		_check(opponent_lengths.has_all([2, 3, 4, 5]), "practice mixes all four nickname lengths in " + mode)
		_check(game.hud._live_board.rows.all(func(row: Dictionary) -> bool: return seen.has(row.name)), "live board retains names")
		game.hud.show_result(0, 0)
		_check(game.hud._final_board.rows == rows, "result board uses the same names in " + mode)
		game._show_setup()
	game.free()
	for error in errors:
		printerr("FAIL ", error)
	print("PLAYER_NAMES_ERRORS=", errors.size())
	quit(0 if errors.is_empty() else 1)
