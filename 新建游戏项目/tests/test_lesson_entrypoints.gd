extends "res://tests/test_network_play.gd"
## Drive quick match, a friend's queue and a room code through visible controls.
const Coach := preload("res://tutorial/first_shot.gd")
const MATCH_SECONDS := 7

func _run() -> void:
	if not _launch_server(MATCH_SECONDS, 1) or (use_websocket and not await _wait_for_websocket_listener()):
		_finish()
		return
	root.size = Vector2i(390, 844)
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	game.account.storage = "user://test_runs/lesson_routes_%d_%d" % [OS.get_process_id(), port]
	root.add_child(game)
	current_scene = game
	game.account.endpoint = _client_endpoint()
	await _exercise_routes()
	game.queue_free()
	await create_timer(0.4).timeout
	print("LESSON_ENTRYPOINT_ERRORS=", failures.size())
	_finish()

func _exercise_routes() -> void:
	if not _check(game.screen == Game.Screen.INTRO and game.wire == null, "fresh player selects a real match from the lobby"):
		return
	if not await _press("快速匹配") or not await _until(func(): return _playing("drum") and game.coach.visible, "first real quick match"):
		return
	var id := game.remote_play.match_id
	if not _check(game.court.seat_count() == 6 and game.coach.phase == Coach.Phase.BASIC and game.simulation == null, "six-seat authoritative court carries the gesture"):
		return
	var size := root.get_visible_rect().size
	var anchor := size * Vector2(0.35, 0.57)
	_touch_at(anchor, true)
	_touch_at(anchor, false)
	if not _check(game.account.needs_basic_lesson(), "tap without a drag keeps first shot pending"):
		return
	var seat := game.remote_play.seat
	var direction := game.court.position_of(seat).direction_to(game.court.drum_positions[0])
	_touch_at(anchor, true)
	_touch_at(anchor - direction * minf(size.x, size.y) * 0.20, false)
	if not await _until(func(): return not game.account.needs_basic_lesson() and game.coach.phase == Coach.Phase.RULE, "authority confirms touch shot and reveals drum scoring"):
		return
	if not _check(game.remote_play.match_id == id and game.remote_play.latest.seats[seat].launches > 0, "same match and seat across tutorial transition"):
		return
	if not await _press("跳过") or not _check(not game.account.needs_mode_lesson("drum") and not game.coach.visible, "skip dismisses only this mode"):
		return
	if not await _until(func(): return game.screen == Game.Screen.NET_RESULT, "the coached match reaches its real result", MATCH_SECONDS + 4.0) or not await _press("返回大厅"):
		return
	if not await _press("好友同玩") or not await _press(Modes.title("paint")) or not await _press("快速匹配"):
		return
	if not await _until(func(): return _playing("paint") and game.coach.visible, "friend lobby starts an actual paint quick match"):
		return
	if not _check(game.coach.phase == Coach.Phase.RULE, "second mode starts with paint rules and skips the known gesture") or not await _press("跳过"):
		return
	if not await _until(func(): return game.screen == Game.Screen.NET_RESULT, "paint result", MATCH_SECONDS + 4.0) or not await _press("返回大厅"):
		return
	var host := _make_client()
	if not await _until(func(): return host.online, "friend connected"):
		return
	host.request("room_create", {"mode": "escape", "nickname": "约好的朋友", "map_pool": MapWire.MAP_POOL_REVISION})
	if not await _until(func(): return host.latest("room").has("code"), "friend created a room"):
		return
	if not await _press("输入房间码") or not await _type_in("RoomCode", host.latest("room").code) or not await _press("加入房间"):
		return
	if not await _press("准备") or not await _until(func(): return _all_ready(host, 2), "guest readied immediately"):
		return
	host.request("room_start")
	if not await _until(func(): return _playing("escape") and game.coach.visible, "room code guest sees escape rules"):
		return
	_check(game.coach.phase == Coach.Phase.RULE and game.remote_play.seat != 0 and game.court.seat_count() == 2, "friend room uses the guest's real seat and keeps its two players")
	print("PASS live coaching: six-seat home queue, same-match touch shot and score rules, friend queue and two-player room.")

func _playing(wanted: String) -> bool:
	return game.screen == Game.Screen.NET_MATCH and game.remote_play.mode == wanted and game.remote_play.can_aim()
