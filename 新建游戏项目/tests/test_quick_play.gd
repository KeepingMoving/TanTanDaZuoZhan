extends "res://tests/test_network_play.gd"
## A solo player enters and replays a six-seat authoritative match using the main scene buttons.

func _exercise() -> void:
	game.account.endpoint = _client_endpoint()
	if mode != "drum" and not await _press(Modes.title(mode)):
		return
	await _capture("main_quick_and_friends")
	if not await _press("快速匹配"):
		return
	if not _check(game.screen == Game.Screen.NET_LOBBY and game.simulation == null, "quick opens the online session"):
		return
	var previous_id := ""
	var previous_track := 0
	for index in 2:
		if not await _until(func(): return game.screen == Game.Screen.NET_MATCH and game.remote_play.can_aim(), "solo player left matchmaking and can launch", 12.0):
			return
		var snapshot: Dictionary = game.lobby._match.snapshot
		if not _check(game.remote_play.mode == mode and game.remote_play.match_id != previous_id and snapshot.seats.size() == 6 and snapshot.bot_seats.size() == 5, "new match uses selected mode, one human and five server bots"):
			return
		if not _check(game.music.group == mode and game.music.track_index > 0 and game.music.track_index != previous_track, "each quick match selected a different song in its mode"):
			return
		previous_track = game.music.track_index
		var names_by_seat := {}
		var bot_names := PackedStringArray()
		var bot_lengths := {}
		for row: Dictionary in game.hud._standings:
			names_by_seat[row.seat] = row.name
			if snapshot.bot_seats.has(row.seat):
				bot_names.append(row.name)
				bot_lengths[String(row.name).length()] = true
				if not _check(row.name in Game.Names.BOT_NAMES and game.court._balls[row.seat].view.display_name == row.name, "opponent uses the same plain nickname on court and in live standings"):
					return
		if not _check(bot_lengths.has_all([2, 3, 4, 5]), "quick match mixes all four opponent nickname lengths"):
			return
		print("Quick opponents (", mode, "): ", ", ".join(bot_names))
		if not _check(names_by_seat.size() == snapshot.seats.size() and game.hud._live_board.rows.all(func(row: Dictionary) -> bool: return names_by_seat.get(row.seat) == row.name), "visible live leaderboard uses the competitors' nicknames"):
			return
		previous_id = game.remote_play.match_id
		var point := root.get_visible_rect().size * Vector2(0.47, 0.62)
		_touch_at(point, true)
		_touch_at(point - Vector2(150, 13), false)
		if not await _until(func(): return int(game.remote_play.latest.seats[game.remote_play.seat].launches) > 0, "server accepted the main player's launch"):
			return
		if index == 0 and use_websocket and not await _reconnect_during_track():
			return
		if index == 0:
			await _capture("quick_match")
		if not await _until(func(): return game.screen == Game.Screen.NET_RESULT, "quick reaches the sealed results", 15.0):
			return
		if not _check(game.hud._final_board.rows.size() == names_by_seat.size() and game.hud._final_board.rows.all(func(row: Dictionary) -> bool: return names_by_seat.get(row.seat) == row.name), "every competitor keeps the same nickname through results"):
			return
		if index == 0:
			await _capture("quick_result")
			if not await _press("再来一局"):
				return
	if not await _press("返回大厅"):
		return
	if not await _until(func(): return game.screen == Game.Screen.INTRO and _button("快速匹配") != null and not game.lobby.is_open(), "quick result returns directly to main menu"):
		return
	if not _check(game.music.group == "lobby", "quick exit restored the lobby soundtrack"):
		return
	print("PASS quick main scene: selected mode, automatic connection, two matches, five server bots, replay and return")
	if not await _press("好友同玩") or not await _press("快速匹配"):
		return
	if not await _until(func(): return game.screen == Game.Screen.NET_MATCH and game.remote_play.can_aim(), "friend lobby quick match starts with only one player"):
		return
	var from_friends: Dictionary = game.lobby._match
	if not _check(from_friends.quick and from_friends.mode == mode and from_friends.snapshot.bot_seats.size() == 5, "friend lobby uses the same server fill rules"):
		return
	if not await _until(func(): return game.screen == Game.Screen.NET_RESULT, "friend lobby quick match finishes", 15.0):
		return
	if not await _press("返回大厅") or not await _until(func(): return _button("创建房间") != null, "return to friend lobby after its quick match"):
		return
	print("PASS solo quick match and return from the friend lobby")


func _reconnect_during_track() -> bool:
	var match_id := game.remote_play.match_id
	var peer_id := game.wire.multiplayer.get_unique_id()
	var deck := game.music._active
	var playhead := deck.get_playback_position()
	var websocket := game.wire.multiplayer.multiplayer_peer as WebSocketMultiplayerPeer
	websocket.get_peer(1).close(1000, "test reconnect")
	if not await _until(func(): return game.screen == Game.Screen.NET_LOBBY, "interrupted match opened its recovery page"):
		return false
	if not _check(game.music._active == deck and game.music.group == mode, "recovery keeps the match song"):
		return false
	if not await _until(func(): return game.screen == Game.Screen.NET_MATCH and game.wire.multiplayer.get_unique_id() != peer_id, "fresh WebSocket rejoined the same match"):
		return false
	return _check(game.remote_play.match_id == match_id and game.music._active == deck and deck.get_playback_position() > playhead, "reconnecting kept the original recording and playhead")
