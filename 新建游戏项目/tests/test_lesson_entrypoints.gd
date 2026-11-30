extends "res://tests/test_network_play.gd"
## New players reach a real server through either queue, or enter a friend's live room directly.

const MATCH_SECONDS := 6

func _run() -> void:
	if not _launch_server(MATCH_SECONDS, 0):
		_finish()
		return
	if use_websocket and not await _wait_for_websocket_listener():
		_finish()
		return
	root.size = Vector2i(1152, 648)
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
	if not await _press("跳过") or not await _press("快速匹配"):
		return
	if not _check(game.screen == Game.Screen.TUTORIAL and game.wire == null and game.court.seat_count() == 4,
			"home queue opens its four-seat coaching match before contacting the matchmaking server"):
		return
	if not await _press("跳过") or not await _until(func(): return game.screen == Game.Screen.NET_MATCH, "drum queue after lesson"):
		return
	if not _check(game.remote_play.mode == "drum" and not game.account.needs_mode_lesson("drum")
			and game.account.needs_mode_lesson("paint"), "skip applies only to the selected mode"):
		return
	if not await _until(func(): return game.screen == Game.Screen.NET_RESULT, "drum result", MATCH_SECONDS + 3.0) or not await _press("返回大厅"):
		return
	if not await _press("好友同玩") or not await _press(Modes.title("paint")) or not await _press("快速匹配"):
		return
	if not _check(game.screen == Game.Screen.TUTORIAL and game.account.online, "friend lobby queue teaches while staying connected"):
		return
	if not await _press("跳过") or not await _until(func(): return game.screen == Game.Screen.NET_MATCH, "paint queue after lesson"):
		return
	if not _check(game.remote_play.mode == "paint", "friend lobby continued its selected mode"):
		return
	if not await _until(func(): return game.screen == Game.Screen.NET_RESULT, "paint result", MATCH_SECONDS + 3.0) or not await _press("返回大厅"):
		return
	var host := _make_client()
	if not await _until(func(): return host.online, "friend room creator connected"):
		return
	host.request("room_create", {"mode": "escape", "nickname": "约好的朋友", "map_pool": MapWire.MAP_POOL_REVISION})
	if not await _until(func(): return host.latest("room").has("code"), "friend created a room"):
		return
	if not await _press("输入房间码") or not await _type_in("RoomCode", host.latest("room").code) or not await _press("加入房间"):
		return
	if not await _press("准备") or not await _until(func(): return _all_ready(host, 2), "new player ready inside the real room"):
		return
	host.request("room_start")
	if not await _until(func(): return game.screen == Game.Screen.NET_MATCH and game.remote_play.can_aim(), "room starts without blocking friends"):
		return
	if not _check(game.remote_play.mode == "escape" and game.account.needs_mode_lesson("escape") and game.hud._hint_box.is_visible_in_tree(),
			"room guest sees a non-blocking hint; joining alone does not mark mastery"):
		return
	if not await _until(_near_ring_edge, "the shrinking ring reaches the guest's position"):
		return
	var snapshot: Dictionary = game.remote_play.latest
	var position: Vector2 = snapshot.seats[game.remote_play.seat].pos
	var direction := position.direction_to(snapshot.mode_state.center)
	var anchor := root.get_visible_rect().size * 0.5
	_touch_at(anchor, true)
	_touch_at(anchor - direction * root.get_visible_rect().size.y * 0.2, false)
	if not await _until(func(): return game.account.mode_lesson_steps("escape") == 1 and game.hud._hint_box.visible,
			"a verified inward shot advances the guest to the next non-blocking objective"):
		return
	game.queue_free()
	await process_frame
	await process_frame
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	game.account.storage = "user://test_runs/lesson_host_%d_%d" % [OS.get_process_id(), port]
	root.add_child(game)
	current_scene = game
	game.account.endpoint = _client_endpoint()
	if not await _press("跳过") or not await _press("好友同玩") or not await _press(Modes.title("escape")):
		return
	if not await _press("创建房间") or not _check(game.screen == Game.Screen.TUTORIAL and game.lobby._room.is_empty(), "new host learns before creating the room"):
		return
	if not await _press("跳过") or not await _until(func(): return _button("开始对局", true) != null, "room created after its host dismisses the lesson"):
		return
	_check_drum_guest_snapshots()
	print("PASS: queues and room creation continue after teaching; a new guest joins, readies and starts by code.")


func _check_drum_guest_snapshots() -> void:
	# The authority retains a rolling second of hits. An initial/replayed packet, or
	# another guest's hit, must never advance the local player's saved objectives.
	game.account.remember_mode_step(1, "drum", 4)
	game.account.remember_mode_step(2, "drum", 4)
	var ruleset := game.tuning.duplicate() as Game.Tuning
	ruleset.ready_seconds = 0
	var host := Game.Match.new(ruleset, 2, 246)
	var guest := 1
	var ice_tick := (ruleset.round_seconds - ruleset.ice_seconds) * host.rules.ticks_per_second
	host.submit_shot(guest, Vector2.RIGHT, 1, 0)
	host.submit_shot(0, Vector2.LEFT, 1, 0)
	host.rules.tick = ice_tick - 4
	for drum in [0, 1, 0]:
		host.court.seat_drum_hit.emit(guest, drum)
	game._start_network_match({"id": "guest_drum_snapshot", "mode": "drum", "count": 2, "seat": guest, "snapshot": host.snapshot()})
	_check(game._room_guide_step == 2 and "三鼓" in game.hud._hint_label.text, "the guest resumes the triple without credit for a stale personal best")
	host.rules.advance_tick()
	for drum in [0, 1, 0]:
		host.court.seat_drum_hit.emit(0, drum)
	game._accept_network_frame(host.snapshot())
	_check(game._room_guide_step == 2, "a friend's new triple cannot advance this guest")
	host.rules.advance_tick()
	host.submit_shot(guest, Vector2.RIGHT, 1, 0)
	host.court.seat_drum_hit.emit(guest, 0)
	host.court.seat_drum_hit.emit(guest, 1)
	game._accept_network_frame(host.snapshot())
	_check(game._room_guide_step == 2, "a fresh double is still short of the triple")
	host.rules.advance_tick()
	host.court.seat_drum_hit.emit(guest, 0)
	var triple := host.snapshot()
	game._accept_network_frame(triple)
	game._accept_network_frame(triple)
	_check(game._room_guide_step == 3 and game.account.needs_mode_lesson("drum"), "a new triple advances once to the finale")
	host.rules.advance_tick()
	host.court.set_ice(host.rules.is_ice())
	game._accept_network_frame(host.snapshot())
	_check("狂欢时刻" in game.hud._pickup.text and game.hud._pickup_box.visible, "live guest sees the phase change at thirty seconds")
	host.rules.advance_tick()
	host.court.seat_drum_hit.emit(0, 1)
	game._accept_network_frame(host.snapshot())
	_check(game.account.needs_mode_lesson("drum"), "a phase transition, a retained floor hit and a friend's ice hit leave the finale pending")
	host.rules.advance_tick()
	host.court.seat_drum_hit.emit(guest, 1)
	game._accept_network_frame(host.snapshot())
	_check(not game.account.needs_mode_lesson("drum") and not game.hud._hint_box.visible, "a fresh local ice hit finishes the guest course")
	host.dispose()


func _near_ring_edge() -> bool:
	if game.screen != Game.Screen.NET_MATCH or not game.remote_play.can_aim():
		return false
	var frame: Dictionary = game.remote_play.latest
	var seat: Dictionary = frame.seats[game.remote_play.seat]
	return Vector2(seat.pos).distance_to(frame.mode_state.center) >= float(frame.mode_state.radius) * 0.55
