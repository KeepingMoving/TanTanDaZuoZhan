extends SceneTree
## Drive the client UI using a reliable-wire test double. Server rules have separate tests.

const Lobby = preload("res://network/net_lobby.gd")
const Wire = preload("res://network/drum_wire.gd")
const Hud = preload("res://ui/drum_hud.gd")

class TestWire extends Wire:
	var requests: Array[Dictionary] = []
	var attempts := 0
	var last_url := ""
	func _ready() -> void:
		pass
	func connect_host(_host: String, _port: int) -> Error:
		attempts += 1
		return OK
	func connect_websocket(url: String) -> Error:
		last_url = url
		return OK
	func close_connection() -> void:
		pass
	func send_request(verb: String, payload := {}) -> void:
		requests.append({"verb": verb, "payload": payload})

var failures := 0
var lobby := Lobby.new()
var wire := TestWire.new()
var seen := []
var room := {"code":"123456","self":0,"host":0,"min":2,"max":10,"version":7,"members":[]}
var match_info := {"id":"m1","count":4,"code":"123456","seat":0,"token":"example"}
var standings := {"id":"m1","code":"123456","snapshot":{"tick":10800}}
var capture_dir := ""

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			capture_dir = arg.trim_prefix("--capture-dir=")
	_run.call_deferred()

func _run() -> void:
	for host in ["127.0.0.1:24680", "localhost", "drums.test:32000", "[::1]:26000", "::1"]:
		_check(not Lobby.parse_endpoint(host).is_empty(), "valid endpoint " + host)
	for host in ["", "host:", "host:70000", "host:-1", "host:zero", "two hosts", "[::1", "https://host"]:
		_check(Lobby.parse_endpoint(host).is_empty(), "invalid endpoint " + host)
	for url in ["ws://127.0.0.1:24680/ws", "wss://play.example/ws", "ws://[::1]:8001/ws"]:
		_check(Lobby.parse_endpoint(url).get("url") == url, "WebSocket URL " + url)
	_check(Lobby.parse_endpoint("wss://Test.Example:443/Play").get("url") == "wss://test.example/Play", "canonical WebSocket wallet scope")
	for url in ["wss:///ws", "wss://server:70000/ws", "wss://key@host/ws", "ws://two hosts/ws", "wss://host/ws#fragment"]:
		_check(Lobby.parse_endpoint(url).is_empty(), "invalid WebSocket URL " + url)
	var viewport: Viewport = root
	if capture_dir.is_empty():
		viewport = SubViewport.new()
		root.add_child(viewport)
	await _check_touch_queue_title(viewport)
	viewport.add_child(wire)
	viewport.add_child(lobby)
	lobby.configure(wire)
	lobby.back_requested.connect(func() -> void: seen.append("back"))
	lobby.match_interrupted.connect(func() -> void: seen.append("cut"))
	lobby.match_started.connect(func(_info: Dictionary) -> void: seen.append("play"))
	lobby.match_ended.connect(func(_info: Dictionary) -> void: seen.append("result"))
	lobby.open_lobby()
	_check(lobby._page == "connecting" and wire.attempts == 1, "friends entry connects to the saved endpoint")
	var create_room := lobby._panel.find_child("create", true, false) as Button
	_check(create_room != null and create_room.disabled, "friend lobby is visible while connecting and waits for the server")
	wire.connection_failed.emit()
	await _capture("lobby_address")
	_check(lobby._page == "address" and not lobby._message.is_empty(), "connection failure and retry path")
	_button("connect")
	wire.connected.emit()
	await _capture("lobby_home")
	_button("queue")
	_check(last_verb() == "quick_join", "both public entries share the queue with automatic filling")
	wire.event_received.emit("queued", {"count":1,"target":6})
	var flight := lobby._panel._flight
	_check(is_instance_valid(flight) and flight.is_visible_in_tree() and not lobby._panel._card.visible,
			"matchmaking takes over the full panel from the first frame")
	await process_frame
	await process_frame
	var clock_before_update: float = flight.elapsed
	wire.event_received.emit("queued", {"count":3,"target":6})
	_check(lobby._panel._flight == flight and flight.elapsed >= clock_before_update and flight.elapsed > 0.0,
			"queue updates preserve the ongoing shot")
	_check(flight.find_children("*", "Label", true, false).is_empty() and
			flight.find_children("*", "Button", true, false).size() == 1, "only the cancel action accompanies the film")
	await _capture("lobby_queue")
	_button("cancel")
	_check(last_verb() == "leave", "cancel public queue")
	wire.event_received.emit("idle", {})
	_check(lobby._page == "home" and not lobby._quick_route, "cancel returns to friend lobby")
	_button("open_join")
	_check(lobby._page == "join", "open dedicated room code entry")
	await process_frame
	var focused_code := lobby._panel.find_child("RoomCode", true, false) as LineEdit
	_check(focused_code != null and focused_code.has_focus(), "room code editor focused on entry")
	_button("back_home")
	_check(lobby._page == "home", "return from room code entry")
	_button("open_join")
	_button("join")
	_check(lobby._message.contains("请输入") or lobby._message.contains("请先输入"), "empty code")
	var code_input := lobby._panel.find_child("RoomCode", true, false) as LineEdit
	_check(code_input != null, "room code field available on join page")
	if code_input:
		code_input.text = "12345A"
		code_input.text_changed.emit(code_input.text)
		var requests_before_invalid := wire.requests.size()
		code_input.text_submitted.emit(code_input.text)
		_check(wire.requests.size() == requests_before_invalid and lobby._message.contains("6 位数字"), "invalid code is rejected before sending")
		code_input = lobby._panel.find_child("RoomCode", true, false) as LineEdit
		await process_frame
		code_input.text = " ０８２６４１ "
		code_input.text_changed.emit(code_input.text)
		var old_message := lobby._panel.find_child("PageMessage", true, false) as Label
		_check(code_input.text == "082641" and code_input.has_focus() and lobby._panel.find_child("RoomCode", true, false) == code_input, "pasted full-width digits normalized without replacing focused editor")
		_check(lobby._message.is_empty() and (not old_message or not old_message.visible), "editing room code clears stale error")
		await _capture("lobby_code")
		code_input.text_submitted.emit(code_input.text)
		_check(last_verb() == "room_join" and wire.requests.back().payload.get("code") == "082641", "submit preserves six room digits including leading zero")
		wire.event_received.emit("error", {"code":"unknown_room","message":"没有找到这个房间，请核对房间码。"})
		await process_frame
		code_input = lobby._panel.find_child("RoomCode", true, false) as LineEdit
		_check(lobby._page == "join" and lobby._message == "没有找到这个房间，请核对房间码。" and code_input != null and code_input.text == "082641" and code_input.has_focus(), "failed join keeps focused editable code and server error")
	_button("back_home")
	_button("create")
	_check(last_verb() == "room_create", "create room")
	var aliases := ["弹弹云", "冠军选手", "大杯奶茶", "今晚要和朋友一起弹", "小恐龙", "海盐芝士", "弯弯月", "好天气", "薄荷糖", "月亮船"]
	var skins := ["milk_frog", "chubby", "bean_bun", "whale_girl", "doudou", "baobao", "haha", "jiji", "mimi"]
	for i in aliases.size():
		var member := {"seat":i,"name":aliases[i],"ready":i in [0, 1],"connected":i != 2}
		if i < skins.size():
			member.skin = skins[i]
		room.members.append(member)
	wire.event_received.emit("session", {"token":"example"})
	var pair := room.duplicate(true)
	pair.members.resize(2)
	pair.members[1].ready = false
	var old_host := pair.duplicate(true)
	old_host.members[0].ready = false
	wire.event_received.emit("room", old_host)
	_check(last_verb() == "room_ready" and wire.requests.back().payload.ready, "host automatically readies on older servers")
	wire.event_received.emit("room", pair)
	_check((lobby._panel.find_child("start", true, false) as Button).disabled, "a waiting player keeps the two-member room from starting")
	_check(lobby._panel.find_child("ready", true, false) == null, "host has only the start action")
	pair.members[1].ready = true
	wire.event_received.emit("room", pair)
	_check(not (lobby._panel.find_child("start", true, false) as Button).disabled, "host can start when both members are ready")
	pair.members.resize(1)
	wire.event_received.emit("room", pair)
	_check((lobby._panel.find_child("start", true, false) as Button).disabled, "a ready host alone cannot start")
	var four := room.duplicate(true)
	four.members.resize(4)
	wire.event_received.emit("room", four)
	for i in four.members.size():
		var seat := lobby._panel.find_child("Seat%d" % i, true, false)
		var player_name := seat.find_child("PlayerName", true, false) as Label if seat else null
		_check(player_name != null and player_name.text == aliases[i], "occupied seat keeps nickname %d" % i)
	var host_seat := lobby._panel.find_child("Seat0", true, false)
	var host_tag := host_seat.find_child("Host", true, false) as Control if host_seat else null
	_check(host_tag != null and host_tag.visible, "host seat identified")
	var ready_seat := lobby._panel.find_child("Seat1", true, false)
	var ready_status := ready_seat.find_child("Status", true, false) as Label if ready_seat else null
	_check(ready_status != null and ready_status.text.contains("已准备"), "ready seat identified")
	var away_seat := lobby._panel.find_child("Seat2", true, false)
	var away_status := away_seat.find_child("Status", true, false) as Label if away_seat else null
	_check(away_status != null and ("掉线" in away_status.text or "离线" in away_status.text), "disconnected seat identified")
	await _capture("lobby_room_four")
	four.self = 1
	wire.event_received.emit("room", four)
	_check(lobby._panel.find_child("start", true, false) == null, "guests cannot start the room")
	await _capture("lobby_room_guest")
	for member: Dictionary in room.members:
		member.connected = true
	wire.event_received.emit("room", room)
	_check((lobby._panel.find_child("start", true, false) as Button).disabled, "host waits for other players")
	var equipped := lobby._panel.find_child("Seat0", true, false)
	var legacy := lobby._panel.find_child("Seat9", true, false)
	_check(equipped.get("portrait") != null and legacy.get("portrait") == null, "known skin portrait and legacy neutral fallback")
	var hud := Hud.new()
	viewport.add_child(hud)
	hud.show_intro()
	hud.online_requested.connect(func() -> void: seen.append("online"))
	hud.start_requested.connect(func() -> void: seen.append("quick"))
	hud.start_button.pressed.emit()
	_check(hud.start_button.text == "快速匹配" and seen.back() == "quick", "main action starts quick matching")
	hud._change.pressed.emit()
	_check(hud._change.text == "好友同玩" and seen.back() == "online", "friends entry is separate from quick matching")
	for size_to_test: Vector2i in [Vector2i(1152,648),Vector2i(1152,1152),Vector2i(720,450),Vector2i(540,306),Vector2i(640,360),Vector2i(960,432),Vector2i(480,720),Vector2i(390,844)]:
		viewport.set("size", size_to_test)
		await process_frame
		await process_frame
		await process_frame
		var scroll := lobby._panel._scroll
		scroll.scroll_vertical = 0
		await process_frame
		var frame := viewport.get_visible_rect().grow(1)
		var pixel_scale := size_to_test.x / viewport.get_visible_rect().size.x
		_check(frame.encloses(lobby._panel._card.get_global_rect()), "lobby panel bounds at %s" % size_to_test)
		var logo := lobby._panel._logo
		_check(logo.visible and logo.size.is_equal_approx(Vector2(316, 112)), "double-size lobby logo at %s" % size_to_test)
		_check(frame.encloses(logo.get_global_rect()) and not logo.get_global_rect().intersects(lobby._panel._card.get_global_rect()),
				"lobby logo stays clear of room controls at %s" % size_to_test)
		if size_to_test.y > size_to_test.x:
			_check(absf(logo.get_global_rect().get_center().x - frame.get_center().x) < 1.0,
					"portrait lobby logo is centered over the form")
		for key: String in ["start", "copy", "leave"]:
			var action_button := lobby._panel.find_child(key, true, false) as Button
			_check(frame.encloses(action_button.get_global_rect()), "room action clipped: %s at %s" % [key, size_to_test])
			_check(action_button.get_global_rect().size.y * pixel_scale >= 40.0, "room touch height: %s at %s" % [key, size_to_test])
		var start := lobby._panel.find_child("start", true, false) as Button
		var start_rect := start.get_global_rect()
		_check(start_rect.position.y >= scroll.get_global_rect().end.y, "room actions stay below the scrolling seats at %s" % size_to_test)
		var bar := scroll.get_v_scroll_bar()
		if size_to_test in [Vector2i(540,306), Vector2i(640,360)]:
			_check(bar.max_value > bar.page, "compact room scrolls at %s" % size_to_test)
		scroll.scroll_vertical = ceili(bar.max_value)
		await process_frame
		var seat_rect: Rect2 = legacy.get_global_rect()
		var visible_seat := scroll.get_global_rect().intersection(seat_rect)
		_check(visible_seat.size.y >= minf(seat_rect.size.y, scroll.size.y * scroll.get_global_transform().get_scale().y) - 2.0,
				"last seat scrolls into view at %s" % size_to_test)
		_check(start.get_global_rect().is_equal_approx(start_rect), "scrolling keeps the start button fixed at %s" % size_to_test)
		scroll.scroll_vertical = 0
		_check(hud.modal_card.get_global_rect().encloses(hud.start_button.get_global_rect()) and hud.modal_card.get_global_rect().encloses(hud._change.get_global_rect()), "main menu bounds at %s" % size_to_test)
		hud.hide()
		await _capture("lobby_room_%dx%d" % [size_to_test.x, size_to_test.y])
		hud.show()
	hud.set_online_seat(3)
	_check(hud._pause.text == "菜单", "online clock continues behind the menu")
	var ordered: Array[Dictionary] = []
	for i in 6:
		ordered.append({"seat": i, "name": "玩家 %d" % (i+1), "rank": i+1, "score": 600-100*i, "best_combo":8})
	hud.show_play()
	hud.update_standings(ordered)
	_check(hud._live_board.rows.back().seat == 3 and hud._live_board.rows.size() == 4, "online leaderboard keeps this player's seat")
	var reordered := ordered.duplicate(true)
	reordered[1].score = 650
	var leader: Dictionary = reordered.pop_at(1)
	reordered.push_front(leader)
	reordered[0].rank = 1
	reordered[1].rank = 2
	hud.update_standings(reordered)
	var board := hud._live_board
	_check(board.rows.front().seat == 1 and is_equal_approx(board._lane(1, 0), 1.0), "rank changes immediately, row starts in its previous lane")
	board._process(board.SWAP_SECONDS * 0.5)
	var halfway := board._lane(1, 0)
	hud.update_standings(reordered)
	_check(halfway > 0.0 and halfway < 1.0 and is_equal_approx(board._lane(1, 0), halfway), "repeated snapshot preserves the active glide")
	hud.update_standings(ordered)
	_check(is_equal_approx(board._lane(1, 1), halfway), "another lead change starts from the visible position")
	board._process(board.SWAP_SECONDS)
	_check(not board.is_processing() and is_equal_approx(board._lane(1, 1), 1.0), "stationary rankings stop animating")
	hud._rank_tab.button_pressed = true
	hud._rank_tween.custom_step(0.20)
	_check(hud._rank_tab.text == "第 4 名", "folded ranking uses this network player's seat")
	var climbed: Array[Dictionary] = ordered.duplicate(true)
	climbed[3].rank = 1
	hud.update_standings(climbed)
	_check(hud._rank_tab.text == "第 1 名" and not board.visible, "folded rank still receives authoritative updates")
	hud._rank_tab.button_pressed = false
	hud._rank_tween.custom_step(0.20)
	hud.update_standings(ordered)
	hud.show_result(300,8)
	_check(hud._headline.text.contains("第 4 名") and hud._eyebrow.text.contains("在线") and hud._change.text == "返回大厅", "online personal result")
	hud.show_paused()
	_check(hud._description.text.contains("仍在继续") and hud._change.text == "离开比赛", "online menu keeps clock live")
	hud.queue_free()
	var guest := room.duplicate(true)
	guest.self = 2
	wire.event_received.emit("room", guest)
	_button("ready")
	_check(last_verb() == "room_ready" and wire.requests.back().payload.ready, "guest can ready")
	for member: Dictionary in room.members:
		member.ready = true
	wire.event_received.emit("room", room)
	_button("start")
	_check(last_verb() == "room_start", "host start")
	wire.event_received.emit("match", match_info)
	_check(not lobby.is_open() and seen.back() == "play", "match transition")
	wire.connection_lost.emit()
	_check(lobby._page == "interrupted" and seen.back() == "cut", "loss interrupts play")
	_button("retry")
	wire.connected.emit()
	_check(last_verb() == "reconnect" and wire.requests.back().payload.token == "example", "recover same seat")
	wire.event_received.emit("match", match_info)
	wire.event_received.emit("result", standings)
	_check(not lobby.visible and seen.back() == "result", "present final result")
	lobby.replay_from_match()
	_check(last_verb() == "room_return", "replay returns to friend room")
	wire.event_received.emit("room", room)
	_check(last_verb() == "room_return" and lobby._panel.find_child("ready", true, false) == null, "replaying host returns directly to start controls")
	wire.event_received.emit("room", room)
	_button("leave")
	_check(last_verb() == "leave", "leave friend room")
	wire.event_received.emit("idle", {})
	match_info.code = ""
	wire.event_received.emit("match", match_info)
	wire.event_received.emit("queued", {"count":5,"target":6})
	_check(lobby.is_open() and seen.back() == "cut" and lobby._page == "queue", "prestart departure requeues peers")
	wire.connection_lost.emit()
	_check(lobby._page == "address" and lobby._token.is_empty(), "ticket is not recoverable")
	_button("back")
	_check(seen.back() == "back" and not lobby.is_open(), "return to main menu")
	lobby.selected_mode = "paint"
	lobby.open_lobby(false, true)
	_check(lobby._page == "connecting", "quick starts connecting immediately")
	_check(lobby._panel._flight != null and lobby._panel._flight.is_visible_in_tree(), "quick opens the film while connecting")
	await _capture("lobby_quick_connecting")
	_button("back")
	_check(not lobby.is_open() and seen.back() == "back", "can cancel quick matchmaking before the transport connects")
	lobby.open_lobby(false, true)
	wire.connected.emit()
	_check(last_verb() == "quick_join" and wire.requests.back().payload.mode == "paint" and wire.requests.back().payload.map_pool == Wire.MAP_POOL_REVISION, "quick binds mode and map pool")
	_button("cancel")
	_check(last_verb() == "leave", "cancel also releases an allocated match if join was in flight")
	wire.event_received.emit("match", match_info)
	_check(lobby._page == "leaving", "late start does not undo cancellation")
	wire.event_received.emit("idle", {})
	_check(not lobby.is_open() and seen.back() == "back", "cancel before quick queue confirmation")
	lobby.open_lobby(false, true)
	wire.connected.emit()
	var busy := {"code":"account_busy", "retry_quick":true, "message":"该账号正在另一个窗口参赛。"}
	wire.event_received.emit("error", busy)
	_check(lobby._page == "queue" and lobby._pending == "quick_retry", "a local peer awaiting liveness detection keeps the film and cancellation")
	lobby._retry.timeout.emit()
	_check(last_verb() == "quick_join" and wire.requests.back().payload.mode == "paint", "liveness retry keeps the selected mode")
	wire.event_received.emit("error", busy)
	_button("cancel")
	wire.event_received.emit("error", busy)
	_check(lobby._page == "leaving" and last_verb() == "leave" and lobby._retry.is_stopped(), "cancel stops retries, including stale replies")
	wire.event_received.emit("idle", {})
	var requests_after_leave := wire.requests.size()
	lobby._retry.timeout.emit()
	_check(not lobby.is_open() and wire.requests.size() == requests_after_leave, "no automatic re-entry after cancel")
	lobby.open_lobby(false, true)
	wire.connected.emit()
	wire.event_received.emit("queued", {"count":1, "target":6, "mode":"paint", "quick":true})
	_button("cancel")
	_check(last_verb() == "leave", "cancel a waiting quick match")
	wire.event_received.emit("idle", {})
	_check(not lobby.is_open() and seen.back() == "back", "cancelled quick queue returns to main menu")
	lobby.open_lobby(false, true)
	wire.connected.emit()
	match_info.quick = true
	match_info.snapshot = {"ready": 3}
	wire.event_received.emit("match", match_info)
	var reveal := viewport.get_node_or_null("MatchReveal/MatchFlight") as Lobby.LobbyPanel.Flight
	_check(not lobby.is_open() and seen.back() == "play" and reveal != null, "game starts immediately under the exit sweep")
	if reveal:
		_check(reveal.mouse_filter == Control.MOUSE_FILTER_IGNORE and not reveal._cancel.is_visible_in_tree(),
				"the departing film cannot intercept touch or keyboard input")
	await create_timer(0.40).timeout
	_check(not viewport.has_node("MatchReveal"), "the brief exit sweep releases its overlay")
	var quick_result := standings.duplicate(true)
	quick_result.merge({"quick":true, "code":""}, true)
	wire.event_received.emit("result", quick_result)
	lobby.replay_from_match()
	_check(last_verb() == "quick_join", "quick replay goes through quick queue again")
	wire.event_received.emit("error", {"message":"暂时无法快速匹配"})
	_check(lobby._page == "address" and not lobby._message.is_empty(), "failed quick request gives a retry and exit")
	_button("back")
	lobby._browser_endpoint = "wss://play.example/ws"
	lobby.endpoint = lobby._browser_endpoint
	lobby.open_lobby()
	_check(lobby._page == "connecting" and wire.last_url == lobby.endpoint, "browser automatically connects to the game server")
	wire.connection_failed.emit()
	_check(lobby._page == "address" and lobby._panel.find_child("Endpoint", true, false) == null, "browser retries without requiring a host address")
	_button("connect")
	wire.connected.emit()
	_check(lobby._page == "home" and lobby._panel.find_child("create", true, false) != null, "browser reaches the same friend room controls")
	if viewport is SubViewport:
		lobby._panel.present("home", {"mode":"escape", "balance":123456, "browser":true, "message":"", "pending":false})
		for shape: Vector2i in [Vector2i(320, 640), Vector2i(360, 670), Vector2i(1152, 648)]:
			viewport.size = shape
			await process_frame
			await process_frame
			await process_frame
			var frame := viewport.get_visible_rect().grow(1)
			_check(frame.encloses(lobby._panel._card.get_global_rect()), "friends heading and wallet fit at %s" % shape)
			for key: String in ["wardrobe", "mode_escape", "create", "open_join"]:
				var control := lobby._panel.find_child(key, true, false) as Button
				_check(frame.encloses(control.get_global_rect()), "friends button %s fits at %s" % [key, shape])
	if viewport != root:
		viewport.queue_free()
	else:
		lobby.queue_free()
		wire.queue_free()
	await process_frame
	await process_frame
	print("NET_LOBBY failures=", failures)
	quit(1 if failures else 0)

func _check_touch_queue_title(viewport: Viewport) -> void:
	var original_size: Vector2i = viewport.get("size")
	var mobile := Lobby.LobbyPanel.Flight.new(true)
	viewport.add_child(mobile)
	var title := mobile.get_node("MatchTitle") as TextureRect
	for shape in [Vector2i(360, 670), Vector2i(390, 844), Vector2i(844, 390)]:
		viewport.set("size", shape)
		await process_frame
		_check(title.get_global_rect().get_center().distance_to(mobile.get_global_rect().get_center()) <= 1.0,
				"touch matchmaking wordmark stays centered at %s" % shape)
		await _capture("touch_queue_%dx%d" % [shape.x, shape.y])
	mobile.free()
	viewport.set("size", original_size)

func _capture(name: String) -> void:
	if not capture_dir.is_empty():
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture_dir.path_join(name + ".png")) == OK, "capture " + name)

func last_verb() -> String:
	return "" if wire.requests.is_empty() else str(wire.requests.back().verb)

func _button(action: String) -> void:
	var target := lobby._panel.find_child(action, true, false) as Button
	_check(target != null and not target.disabled, "button " + action)
	if target and not target.disabled:
		target.pressed.emit()

func _check(value: bool, detail: String) -> void:
	if not value:
		failures += 1
		printerr("FAIL ", detail)
