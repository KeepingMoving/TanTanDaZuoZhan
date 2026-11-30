extends "res://tests/test_network_play.gd"
## Run with the desktop editor binary, an isolated user-data directory and UDP 24680 free.
## Unlike test_network_play, the test runner never starts the server.

func _run() -> void:
	port = MapWire.DEFAULT_PORT
	var probe := PacketPeerUDP.new()
	if not _check(probe.bind(port, ADDRESS) == OK, "default loopback port must be unused before the test"):
		_finish()
		return
	probe.close()
	root.size = Vector2i(1152, 648)
	_open_main_scene("quick")
	await _check_default_lobby()
	game.queue_free()
	await process_frame
	_finish()

func _open_main_scene(slot: String) -> void:
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	game.account.storage = "user://test_runs/f5_%d_%s" % [OS.get_process_id(), slot]
	root.add_child(game)
	current_scene = game

func _check_default_lobby() -> void:
	if not await _press("快速匹配") or not await _until(func(): return game.screen == Game.Screen.NET_MATCH, "first F5 quick match on the default endpoint", 15.0):
		return
	var snapshot: Dictionary = game.lobby._match.snapshot
	if not _check(game.account.online and snapshot.seats.size() == 6 and snapshot.bot_seats.size() == 5, "authenticated player and five authority bots"):
		return
	var host := _make_client()
	if not await _until(func(): return host.online, "second client shares the listener"):
		return
	host.request("room_create", {"mode": "drum", "nickname": "主机玩家"})
	if not await _until(func(): return host.latest("room").has("code"), "room created before original game closes"):
		return
	var code: String = host.latest("room").code
	game.queue_free()
	await process_frame
	await process_frame
	_open_main_scene("friend")
	if not await _press("好友同玩") or not await _press("输入房间码"):
		return
	if not await _type_in("RoomCode", code) or not await _press("加入房间"):
		return
	if await _until(func(): return game.account.online and game.lobby._room.get("code") == code and host.latest("room").get("members", []).size() == 2, "fresh game joined the same surviving room"):
		print("PASS default F5 endpoint: cold quick match with five bots, second profile joined surviving friend room")
