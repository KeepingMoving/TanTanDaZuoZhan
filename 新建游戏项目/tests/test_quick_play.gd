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
	for index in 2:
		if not await _until(func(): return game.screen == Game.Screen.NET_MATCH and game.remote_play.can_aim(), "solo player left matchmaking and can launch", 12.0):
			return
		var snapshot: Dictionary = game.lobby._match.snapshot
		if not _check(game.remote_play.mode == mode and game.remote_play.match_id != previous_id and snapshot.seats.size() == 6 and snapshot.bot_seats.size() == 5, "new match uses selected mode, one human and five server bots"):
			return
		previous_id = game.remote_play.match_id
		var point := root.get_visible_rect().size * Vector2(0.47, 0.62)
		_touch_at(point, true)
		_touch_at(point - Vector2(150, 13), false)
		if not await _until(func(): return int(game.remote_play.latest.seats[game.remote_play.seat].launches) > 0, "server accepted the main player's launch"):
			return
		if index == 0:
			await _capture("quick_match")
		if not await _until(func(): return game.screen == Game.Screen.NET_RESULT, "quick reaches the sealed results", 15.0):
			return
		if index == 0:
			await _capture("quick_result")
			if not await _press("再来一局"):
				return
	if not await _press("返回大厅"):
		return
	if not await _until(func(): return game.screen == Game.Screen.INTRO and _button("快速匹配") != null and not game.lobby.is_open(), "quick result returns directly to main menu"):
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
