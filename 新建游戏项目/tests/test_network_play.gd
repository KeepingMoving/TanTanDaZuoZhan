extends "res://tests/test_network_integration.gd"
## Interactive main scene + three independent network peers + dedicated server.
## -- --capture-dir=... saves the lobby, full room, match and results with a renderer.

const Game := preload("res://app/drum_game.gd")
const LobbyFixture := preload("res://tests/lobby_fixture.gd")
const Modes := preload("res://modes/match_modes.gd")
const MapWire := preload("res://network/drum_wire.gd")
var game: Game
var capture_dir := ""
var mode := "drum"


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			capture_dir = argument.trim_prefix("--capture-dir=")
		if argument.begins_with("--port="):
			port = int(argument.trim_prefix("--port="))
		if argument.begins_with("--mode="):
			mode = argument.trim_prefix("--mode=")
	if not capture_dir.is_empty():
		if not _check(DisplayServer.get_name() != "headless" and DirAccess.make_dir_recursive_absolute(capture_dir) == OK,
				"capture directory and active renderer"):
			_finish()
			return
	if port == 0 and not _launch_server():
		_finish()
		return
	if use_websocket and not await _wait_for_websocket_listener():
		_finish()
		return
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1152, 648)
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	game.get_node("GameMusic").audio_output_enabled = true
	game.account.storage = "user://test_runs/%s_%s/player" % [OS.get_process_id(), port]
	LobbyFixture.open(self, game)
	await _exercise()
	game.queue_free()
	await create_timer(0.2).timeout
	print("NETWORK_MAIN_SCENE_ERRORS=", failures.size())
	_finish()


func _exercise() -> void:
	var nickname := game.find_child("PlayerNickname", true, false) as LineEdit
	if not _check(nickname != null and nickname.is_visible_in_tree(), "home nickname editor available"):
		return
	nickname.grab_focus()
	nickname.text = "四海汽水"
	nickname.text_submitted.emit(nickname.text)
	if not _check(game.account.nickname == "四海汽水", "home nickname committed before connecting"):
		return
	# Use this run's dedicated server as the last-used host.
	game.account.endpoint = _client_endpoint()
	if mode == "escape" and not await _press(Modes.title(mode)):
		return
	if not await _press("好友同玩"):
		return
	if not _check(game.screen == Game.Screen.NET_LOBBY, "main scene opened online lobby"):
		return
	if not _check(game.music.group == "lobby", "friend lobby keeps the lobby playlist"):
		return
	if not await _until(func(): return _button("创建房间") != null, "connected game lobby buttons"):
		return
	if mode == "paint" and not await _press(Modes.title(mode)):
		return
	await _capture("online_lobby")
	if not await _press("创建房间") or not await _until(func(): return _button("开始对局", true) != null, "created room with host start control"):
		return
	var code: String = game.lobby._room.code
	var peers: Array[Client] = []
	for id in 3:
		peers.append(_make_client())
	if not await _until(func(): return peers.all(func(c: Client): return c.online), "three other clients connected"):
		return
	var friend_names := ["大杯奶茶", "星光选手", "月亮曲奇"]
	for index in peers.size():
		var peer := peers[index]
		var data := {"code": code, "nickname": friend_names[index]}
		if mode != "drum":
			data["map_pool"] = MapWire.MAP_POOL_REVISION
		peer.request("room_join", data)
		if not await _until(func(): return peer.latest("room").get("code") == code, "room join by code"):
			return
	if not _check(_has_name(peers[2].latest("room").members, 0, "四海汽水"), "friend sees named host in the waiting room"):
		return
	await _capture("online_four_seat_room")
	if not await _ready_group(peers) or not await _press("开始对局"):
		return
	var first_id := await _play_one(peers[0], 0, false)
	if first_id == "":
		return
	if not await _press("再来一局") or not await _until(func(): return _button("开始对局", true) != null, "replay returned host directly to room start"):
		return
	for peer in peers:
		peer.request("room_return")
	if not await _press("离开房间") or not await _press("输入房间码"):
		return
	# Joining the same room again puts the main scene in the last match seat.
	if not await _type_in("RoomCode", code) or not await _press("加入房间"):
		return
	if not await _until(func(): return _button("准备") != null and _member_count(peers[0]) == 4, "former host joined as the fourth player"):
		return
	if not await _ready_group(peers):
		return
	peers[0].request("room_start")
	var second_id := await _play_one(peers[0], 3, true, peers[2])
	if second_id == "" or not _check(second_id != first_id, "separate room rematch"):
		return
	if not await _press("返回房间") or not await _until(func(): return _button("离开房间") != null, "result returns to original friend room"):
		return
	_check(game.lobby._room.code == code and game.screen == Game.Screen.NET_LOBBY, "room code and lobby preserved")
	print("PASS main scene: address, create/join, four ready, host start, real seat 0/3 gestures, score, sealed results, replay and return")


func _ready_group(peers: Array[Client]) -> bool:
	for peer in peers:
		var room := peer.latest("room")
		if room.self != room.host:
			peer.request("room_ready", {"ready": true})
	if game.lobby._room.self != game.lobby._room.host:
		if not await _press("准备"):
			return false
	elif not _check(_button("准备") == null and _button("取消准备") == null, "host never needs to ready"):
		return false
	var accepted := await _until(func(): return _all_ready(peers[0], 4) and _ready_count(game.lobby._room) == 4,
			"all four readiness flags visible on both clients")
	if not accepted:
		print("room in main scene ", game.lobby._room, " page ", game.lobby._page, " message ", game.lobby._message)
	return accepted


func _ready_count(room: Dictionary) -> int:
	var members: Array = room.get("members", [])
	return members.filter(func(m: Dictionary): return m.ready).size()


func _play_one(witness: Client, seat: int, capture: bool, leaver: Client = null) -> String:
	var previous_best := game.record.score
	if not await _until(func(): return game.screen == Game.Screen.NET_MATCH and game.remote_play.can_aim(), "authority enabled touch input"):
		return ""
	if not _check(game.remote_play.seat == seat and game.hud._live_board.my_seat == seat, "viewer and scoreboard use assigned seat"):
		return ""
	var id: String = game.remote_play.match_id
	var layout_index: int = witness.latest("match").snapshot.layout_index
	if not _check(game.court.layout_index == layout_index and (mode != "drum" or layout_index == 0),
			"same arena for remote observer, playing client and mixed-version room"):
		return ""
	if not _check(game.remote_play.mode == mode and game.hud._playing_mode == mode, "selected mode on HUD and authority"):
		return ""
	if not _check(game.music.group == mode and game.music.track_index > 0, "match music follows the authority's selected mode"):
		return ""
	for row: Dictionary in witness.latest("match").snapshot.standings:
		var view := game.court._balls[int(row.seat)].view
		if not _check(view._name_tag.text == row.name and view._name_tag.get_theme_color("font_color") == (view.SELF_NAME_COLOR if int(row.seat) == seat else Color.WHITE), "ball name and viewer color follow assigned seat"):
			return ""
	if not _check(_has_name(witness.latest("match").snapshot.standings, seat, "四海汽水"), "remote observer sees nickname even when the main player switches seat"):
		return ""
	var origin: Vector2 = game.remote_play.latest.seats[seat].pos
	if seat > 0 and not _check(game.camera.position.distance_to(origin) < game.camera.position.distance_to(game.court.position_of(0)), "camera follows the actual assigned ball"):
		return ""
	var direction := Vector2.RIGHT
	if mode == "drum":
		direction = origin.direction_to(game.court.drum_positions[1 if seat == 0 else 3])
	elif mode == "escape" and origin.distance_to(game.court.court_size * 0.5) > 1.0:
		direction = origin.direction_to(game.court.court_size * 0.5)
	var size := root.get_visible_rect().size
	var anchor := size * Vector2(0.46, 0.62)
	_touch_at(anchor, true)
	_touch_at(anchor - direction * size.y * 0.23, false)
	if not await _until(func(): return _launch_count(witness, id, seat) == 1, "touch sling accepted and observed by another player"):
		return ""
	if not await _until(func(): return int(witness.frames[id].seats[seat].score) > 0 and int(game.remote_play.latest.seats[seat].score) > 0,
			"local and remote players see the same scoring seat"):
		return ""
	if mode == "paint":
		if not await _until(func(): return game.remote_play.world.layer.version > 0, "reliable painted board reaches normal main scene"):
			return ""
	elif mode == "escape":
		if not _check(game.remote_play.latest.mode_state.radius > 0 and game.hud._live_board.unit == "命", "circle and lives visible in escape"):
			return ""
	if capture:
		await _capture("online_play_seat_4")
	if leaver:
		var absent := int(leaver.latest("match").seat)
		leaver.request("leave")
		if not await _until(func(): return not game.court.is_seat_active(absent) and not game.court._balls[absent].view.visible,
				"remote client hid the withdrawn player's ball"):
			return ""
	if not await _until(func(): return game.screen == Game.Screen.NET_RESULT and witness.latest("result").get("id") == id,
			"main scene displays authoritative end-of-round results", 16.0):
		return ""
	if not _check(game.hud._final_board.my_seat == seat and game.remote_play.latest.standings == witness.latest("result").snapshot.standings,
			"local final board uses the authoritative ranking and own seat"):
		return ""
	var final_points := int(witness.latest("result").snapshot.seats[seat].score)
	var expected_best := previous_best if mode == "escape" else maxi(previous_best, final_points)
	if not _check(game.record.score == expected_best, "the local record uses sealed points for the assigned seat"):
		return ""
	if leaver:
		var absent := int(leaver.latest("match").seat)
		if not _check(game.hud._final_board.rows.any(func(row: Dictionary): return row.seat == absent and row.get("status") == "withdrawn"),
				"withdrawal status preserved on visible final board"):
			return ""
	if capture:
		await _capture("online_results")
	return id


func _button(label: String, include_disabled := false) -> Button:
	for button: Button in game.find_children("*", "Button", true, false):
		if button.text == label and button.is_visible_in_tree() and (include_disabled or not button.disabled):
			return button
	return null


func _press(label: String) -> bool:
	if not await _until(func(): return _button(label) != null, "visible button " + label):
		return false
	await process_frame
	await process_frame
	var button := _button(label)
	if not _check(button != null, "button kept visible " + label):
		return false
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		root.push_input(click, true)
	return true


func _type_in(control_name: String, value: String) -> bool:
	var field := game.find_child(control_name, true, false) as LineEdit
	if not _check(field != null and field.is_visible_in_tree(), "editable " + control_name):
		return false
	field.grab_focus()
	field.clear()
	for index in value.length():
		var typed := InputEventKey.new()
		typed.keycode = value.unicode_at(index) as Key
		typed.unicode = value.unicode_at(index)
		typed.pressed = true
		root.push_input(typed, true)
		typed = typed.duplicate()
		typed.pressed = false
		root.push_input(typed, true)
	await process_frame
	var bound: String = game.lobby.endpoint if control_name == "Endpoint" else game.lobby._room_input
	return _check(field.text == value and bound == value, "typed %s: %s / %s" % [control_name, field.text, bound])


func _touch_at(point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.index = 0
	event.pressed = down
	root.push_input(event, true)


func _capture(label: String) -> void:
	if capture_dir.is_empty():
		return
	if game.screen == Game.Screen.NET_RESULT and game.hud._reveal_tween and game.hud._reveal_tween.is_running():
		await game.hud._reveal_tween.finished
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png(capture_dir.path_join(mode + "_" + label + ".png")) == OK, "capture " + label)
