extends "res://tests/test_drum_game.gd"
## Run the real menu and wardrobe trial. Seek near the end of each actual recording
## so the mixer can finish it and advance the playlist without simulating a signal.

func _run() -> void:
	root.size = Vector2i(1152, 648)
	await _check_first_gesture()
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	game.get_node("GameMusic").audio_output_enabled = true
	game.account.storage = "user://test_runs/music_%d" % OS.get_process_id()
	LobbyFixture.open(self, game)
	game.set_physics_process(false)
	await process_frame
	await process_frame
	await _check_playlist("lobby")
	for mode: String in ["drum", "paint", "escape"]:
		var lobby_track := game.music.track_index
		if not await _press_action(ModeCatalog.title(mode)):
			break
		_check(game.music.group == "lobby" and game.music.track_index == lobby_track,
				"selecting a mode on the cover keeps the lobby song")
		if not await _start_trial_from_shop():
			break
		_check(game.music.track_index == 1, mode + " opens with its featured arrangement")
		await _check_playlist(mode)
		if not await _press_action("暂停") or not await _press_action("返回大厅"):
			break
		_check(game.music.group == "lobby", "return button restores the lobby playlist")
	print("MUSIC_ERRORS=", errors.size())
	await _finish("12 music cues, natural endings, shuffle bags, transitions and first touch.")


func _check_first_gesture() -> void:
	var score := Game.GameMusic.new()
	score.audio_output_enabled = true
	score._waiting_for_gesture = true
	root.add_child(score)
	score.play_group("lobby")
	root.push_input(InputEventMouseMotion.new())
	_check(score.track_index == 0, "hovering should not unlock web audio")
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	root.push_input(tap)
	_check(score.track_index > 0 and score._active != null, "one touch starts the pending song")
	tap.pressed = false
	root.push_input(tap)
	for group_name: String in ["drum", "paint", "escape", "lobby"]:
		score.play_group(group_name)
	await create_timer(score.CROSSFADE + 0.12).timeout
	var active_count := 0
	for deck: AudioStreamPlayer in score.get_children():
		if deck.playing:
			active_count += 1
			_check(deck.stream.resource_path.contains("/lobby_"), "rapid navigation keeps the last group")
		else:
			_check(deck.stream == null, "the old cue is released after fading")
	_check(active_count == 1, "exactly one song remains after a transition")
	score.queue_free()
	await process_frame


func _check_playlist(expected: String) -> void:
	var score := game.music
	_check(score.group == expected, "playlist on " + expected)
	await create_timer(score.CROSSFADE + 0.12).timeout
	var seen: Array[int] = []
	for i in 3:
		var index := score.track_index
		var deck := score._active
		if deck == null or deck.stream == null or not deck.playing:
			_check(false, expected + " has no active recording")
			return
		_check(deck.stream.resource_path == score.TRACK_PATH % [expected, index], "recording matches playlist and index")
		_check(index not in seen, expected + " repeats before all three have played")
		seen.append(index)
		var recording := deck.stream as AudioStreamOggVorbis
		_check(recording.get_length() > 1.0 and not recording.loop, "recording can reach its end")
		_check(recording.bpm > 0.0 and recording.beat_count == 24 * recording.bar_beats, "24-bar tempo map imported")
		deck.seek(deck.stream.get_length() - 0.15)
		var deadline := Time.get_ticks_msec() + 3500
		while index == score.track_index and Time.get_ticks_msec() < deadline:
			await process_frame
		if index == score.track_index:
			_check(false, expected + " did not rotate at the end of the recording")
			return
	print("MUSIC_PLAYLIST ", expected, " ", seen, " next=", score.track_index)
