extends CanvasLayer
## Multiplayer entry and recovery. The server owns all seats, readiness and results.

signal back_requested
signal wardrobe_requested
signal wardrobe_connection_failed(message: String)
signal match_started(info: Dictionary)
signal match_ended(info: Dictionary)
signal match_interrupted
signal menu_opened
signal mode_entry_requested(mode: String, proceed: Callable)

const Wire = preload("res://network/drum_wire.gd")
const Account = preload("res://profile/client_account.gd")
const Modes = preload("res://modes/match_modes.gd")
const LobbyPanel = preload("res://network/net_lobby_panel.gd")
const DEFAULT_ENDPOINT := "127.0.0.1:24680"
const RECONNECT_WINDOW_MS := 30000
const QUICK_BUSY_RETRY_MS := 4500

var endpoint := DEFAULT_ENDPOINT
var _browser_endpoint := ""
var selected_mode := "drum"
var _wire: Wire
var _account: Account
var _quick_route := false
var _quick_from_friends := false
var _covered := false
var _panel := LobbyPanel.new()
var _page := "address"
var _active := false
var _connected := false
var _connecting := false
var _recover_until := 0
var _quick_busy_until := 0
var _token := ""
var _pending := ""
var _room := {}
var _match := {}
var _room_input := ""
var _after_room_ready := false
var _result_action := ""
var _message := ""
var _timeout := Timer.new()
var _retry := Timer.new()

func _ready() -> void:
	layer = 15
	hide()
	add_child(_panel)
	_panel.action.connect(_on_action)
	_panel.clipboard.copy_finished.connect(_room_code_copied)
	_panel.clipboard.paste_unavailable.connect(_paste_unavailable)
	_panel.endpoint_changed.connect(func(value: String) -> void: endpoint = value)
	_panel.code_changed.connect(_on_room_code_changed)
	for timer in [_timeout, _retry]:
		timer.one_shot = true
		add_child(timer)
	_timeout.timeout.connect(_on_timeout)
	_retry.timeout.connect(_retry_due)

func configure(wire: Wire, account: Account = null) -> void:
	_wire = wire
	_account = account
	if _account:
		endpoint = _account.endpoint
		_account.authenticated.connect(_bound)
		_account.authentication_failed.connect(_account_failed)
		_account.changed.connect(_wallet_changed)
	if OS.has_feature("web"):
		var location: JavaScriptObject = JavaScriptBridge.get_interface("window").location
		_browser_endpoint = "%s://%s/ws" % ["wss" if location.protocol == "https:" else "ws", location.host]
		endpoint = _browser_endpoint
	if not _wire.event_received.is_connected(_on_event):
		_wire.event_received.connect(_on_event)
		_wire.connected.connect(_on_connected)
		_wire.connection_failed.connect(_on_failed)
		_wire.connection_lost.connect(_on_lost)

func open_lobby(for_shop := false, quick := false) -> void:
	_active = true
	_covered = for_shop
	_quick_route = quick
	_quick_from_friends = false
	if for_shop and not _connected and _account:
		endpoint = _browser_endpoint if not _browser_endpoint.is_empty() else _account.endpoint
	if _connected:
		_bound()
	else:
		_attempt()

func is_open() -> bool:
	return visible

func cover_menu(covered: bool, focus_after := "") -> void:
	_covered = covered
	visible = not covered and _active and _page not in ["play", "result"]
	if visible:
		_render()
		if not focus_after.is_empty():
			var entry := _panel.find_child(focus_after, true, false) as Button
			if entry:
				entry.grab_focus()

func _on_action(verb: String) -> void:
	if verb.begins_with("mode_"):
		var id := verb.trim_prefix("mode_")
		if Modes.valid(id):
			if _page == "room":
				_request("room_mode", {"mode": id})
			else:
				selected_mode = id
				_render()
		return
	match verb:
		"wardrobe":
			wardrobe_requested.emit()
		"connect", "retry":
			_attempt()
		"back":
			return_to_main()
		"disconnect":
			_disconnect()
			_show_page("address")
		"queue", "create":
			if _page == "home" and _connected and _pending.is_empty():
				var proceed := _enter_selected_mode.bind(verb, selected_mode)
				if mode_entry_requested.has_connections():
					mode_entry_requested.emit(selected_mode, proceed)
				else:
					proceed.call()
		"cancel":
			if _quick_route:
				# Reliable requests are ordered. Leave releases either a queue place
				# or a match allocated just before the player pressed cancel.
				if _pending in ["quick_join", "quick_retry"]:
					_pending = ""
				_leave_quick()
			else:
				_request("queue_cancel")
		"open_join":
			_show_join()
		"back_home":
			_show_page("home")
		"join":
			var code := _room_input.strip_edges()
			if code.is_empty():
				_show_join("请先输入房间码。")
			elif not _valid_room_code(code):
				_show_join("房间码需要 6 位数字（0–9）。")
			else:
				_request("room_join", {"code": code})
		"ready":
			for member: Dictionary in _room.get("members", []):
				if member.seat == _room.self and member.seat != _room.host:
					_request("room_ready", {"ready": not member.ready, "version": _room.version})
					break
		"start":
			_request("room_start", {"version": _room.version})
		"leave":
			_request("leave")
		"copy":
			_panel.clipboard.copy_code(_room.code)
		"paste":
			_panel.clipboard.paste_code()

func _enter_selected_mode(verb: String, mode: String) -> void:
	# A player can lose the connection while practicing. Only submit the
	# original action if its lobby and selected mode are still current.
	if not _active or not _connected or _page != "home" or not _pending.is_empty() or selected_mode != mode:
		return
	if verb == "create":
		_request("room_create", {"mode": mode})
	else:
		_quick_from_friends = true
		_quick_route = true
		_start_quick()

func _room_code_copied(code: String, success: bool) -> void:
	if _page == "room" and code == str(_room.get("code", "")):
		_show_page("room", "已复制房间码。" if success else "请手动分享上方六位房间码。")

func _paste_unavailable() -> void:
	if _page == "join" and _pending.is_empty():
		_show_join("请在输入框中粘贴，或手动输入六位房间码。")

static func _valid_room_code(code: String) -> bool:
	if code.length() != 6:
		return false
	for digit in code:
		if digit not in "0123456789":
			return false
	return true

func _on_room_code_changed(value: String) -> void:
	_room_input = value
	if _page == "join" and _pending.is_empty() and not _message.is_empty():
		_message = ""
		_panel.clear_message()

func _show_join(message := "") -> void:
	_show_page("join", message)
	var input := _panel.find_child("RoomCode", true, false) as LineEdit
	if input:
		input.grab_focus()
		input.caret_column = input.text.length()

static func parse_endpoint(value: String) -> Dictionary:
	var raw := value.strip_edges()
	if raw.begins_with("ws://") or raw.begins_with("wss://"):
		var scheme := raw.get_slice(":", 0)
		var address := raw.substr(scheme.length() + 3)
		var authority := address.get_slice("/", 0)
		if authority.is_empty() or authority.contains("@") or authority.contains("?") or raw.contains("#") or raw.contains("\\"):
			return {}
		for character in raw:
			if character.unicode_at(0) <= 32:
				return {}
		if authority.count(":") > 1 and not authority.begins_with("["):
			return {}
		var default_port := 443 if scheme == "wss" else 80
		var server := _parse_host(authority, default_port)
		if server.is_empty():
			return {}
		var host := str(server.host).to_lower()
		if host.contains(":"):
			host = "[" + host + "]"
		if server.port != default_port:
			host += ":%d" % server.port
		var path := address.substr(authority.length())
		return {"url": scheme + "://" + host + ("/" if path.is_empty() else path)}
	return _parse_host(raw, Wire.DEFAULT_PORT)

static func _parse_host(raw: String, default_port: int) -> Dictionary:
	var host := raw
	var port := default_port
	var port_text := ""
	if raw.begins_with("["):
		var end := raw.find("]")
		if end < 2:
			return {}
		host = raw.substr(1, end - 1)
		if not host.contains(":") or not host.is_valid_ip_address():
			return {}
		var suffix := raw.substr(end + 1)
		if not suffix.is_empty():
			if not suffix.begins_with(":") or suffix.length() == 1:
				return {}
			port_text = suffix.substr(1)
	elif raw.count(":") == 1:
		host = raw.get_slice(":", 0)
		port_text = raw.get_slice(":", 1)
		if port_text.is_empty():
			return {}
	if host.is_empty() or host.contains("/") or host.contains("\\") or host.contains("[") or host.contains("]"):
		return {}
	if host.contains(":") and not host.is_valid_ip_address():
		return {}
	for character in host:
		if character.unicode_at(0) <= 32:
			return {}
	if not port_text.is_empty():
		if not port_text.is_valid_int():
			return {}
		port = port_text.to_int()
		if port < 1 or port > 65535:
			return {}
	return {"host": host, "port": port}

func _attempt() -> void:
	if not _active or _connecting:
		return
	_retry.stop()
	if _recover_until > 0 and Time.get_ticks_msec() >= _recover_until:
		_disconnect()
		_show_page("address", "原席位恢复时间已结束，可以重新连接并加入对局。")
		return
	var dest := parse_endpoint(endpoint)
	if dest.is_empty():
		_show_page("address", "请输入有效的主机地址、端口或 WebSocket 地址。")
		return
	_connecting = true
	_show_page("connecting")
	var timeout := 6.0
	if dest.has("url"):
		timeout = Wire.WEB_CONNECT_SECONDS
	elif Wire.uses_editor_host(dest.host, dest.port):
		timeout = Wire.EDITOR_HOST_CONNECT_SECONDS
	_timeout.start(timeout)
	var status := _wire.connect_websocket(dest.url) if dest.has("url") else _wire.connect_host(dest.host, dest.port)
	if status != OK:
		_on_failed()

func _on_connected() -> void:
	if not _active or not _connecting:
		return
	_connecting = false
	_connected = true
	_timeout.stop()
	if _account:
		var dest := parse_endpoint(endpoint)
		if dest.has("url"):
			endpoint = dest.url
		else:
			var host := str(dest.host).to_lower()
			endpoint = ("[%s]:%d" if host.contains(":") else "%s:%d") % [host, dest.port]
		_timeout.start(9.0)
		_render()
		_account.bind(endpoint)
	else:
		_bound()

func _bound() -> void:
	if not _active or not _connected:
		return
	_timeout.stop()
	if not _token.is_empty():
		_request("reconnect", {"token": _token})
	elif _quick_route:
		_start_quick()
	else:
		_show_page("home")

func _start_quick() -> void:
	_quick_busy_until = 0
	_show_page("queue")
	_request("quick_join", {"mode": selected_mode})

func _retry_due() -> void:
	if _pending == "quick_retry":
		_pending = ""
		if _active and _connected and _page == "queue" and _quick_route:
			_request("quick_join", {"mode": selected_mode})
	elif _recover_until > 0:
		_attempt()

func _account_failed(message: String) -> void:
	_disconnect()
	_show_page("address", message)

func _wallet_changed() -> void:
	if _page == "home" and _account.online:
		_panel.update_balance(int(_account.profile.coins))

func return_to_main() -> void:
	_disconnect()
	_active = false
	_quick_route = false
	hide()
	back_requested.emit()

func _on_lost() -> void:
	if not _active or not _connected:
		return
	if _page == "leaving":
		return_to_main()
		return
	_connected = false
	if _account:
		_account.disconnect_account()
	_pending = ""
	_timeout.stop()
	_after_room_ready = false
	if _token.is_empty():
		_clear_seat()
		_show_page("address", "与服务器的连接中断。请重新连接，匹配需要重新排队。")
		return
	if _recover_until == 0:
		_recover_until = Time.get_ticks_msec() + RECONNECT_WINDOW_MS
	if _page == "result":
		return # The final score stays readable until the player chooses a destination.
	if _page == "play":
		match_interrupted.emit()
	_show_page("interrupted")
	_retry.start(0.7)

func _on_failed() -> void:
	if not _active or not _connecting:
		return
	_connecting = false
	_connected = false
	_timeout.stop()
	_wire.close_connection()
	if _recover_until > 0:
		_show_page("interrupted", "暂时无法连接服务器。")
		_retry.start(1.5)
	else:
		var reason := "暂时无法连接游戏服务器，请稍后重试。" if not _browser_endpoint.is_empty() else "连接失败。请检查地址、端口，以及服务器是否已启动。"
		if not _wire.editor_host_error.is_empty():
			reason = _wire.editor_host_error
		_show_page("address", reason)

func _on_timeout() -> void:
	if _connecting:
		_on_failed()
	elif _connected and _account and not _account.online:
		_account_failed("未收到服务器的账户确认，请检查连接并确认服务与客户端版本一致。")
	elif _connected and not _pending.is_empty():
		_wire.close_connection()
		_on_lost()

func _request(verb: String, data: Dictionary = {}) -> void:
	if not _connected or not _pending.is_empty():
		return
	if verb in ["quick_join", "queue_join", "room_create", "room_join", "reconnect"]:
		data = data.duplicate()
		data["map_pool"] = Wire.MAP_POOL_REVISION
		if _account and verb != "reconnect":
			data["nickname"] = _account.nickname
	_pending = verb
	_message = "" if verb == "quick_join" else "正在等待服务器确认…"
	_render()
	_timeout.start(9)
	_wire.send_request(verb, data)

func _on_event(verb: String, info: Dictionary) -> void:
	if not _active or not _connected:
		return
	if _page == "leaving" and verb not in ["idle", "error"]:
		return
	if _page == "leaving" and verb == "error" and info.get("code") == "account_busy":
		return # The queued quick_join failed; the subsequent leave still gets its own reply.
	if verb == "session":
		_token = info.get("token", "")
		return
	if verb not in ["queued", "idle", "room", "match", "result", "error"]:
		return
	if Modes.valid(info.get("mode")):
		selected_mode = info.mode
	var previous_request := _pending
	_pending = ""
	_timeout.stop()
	_retry.stop()
	match verb:
		"queued":
			if _page == "play":
				match_interrupted.emit()
			_clear_seat()
			_quick_route = info.get("quick", _quick_route)
			_show_page("queue")
		"idle":
			_clear_seat()
			if _quick_route and not _quick_from_friends:
				return_to_main()
			else:
				_quick_route = false
				_quick_from_friends = false
				_show_page("home")
		"room":
			_quick_route = false
			_recover_until = 0
			_room = info
			_match = {}
			_show_page("room")
			var replay_guest: bool = _after_room_ready and _room.self != _room.host
			_after_room_ready = false
			for member: Dictionary in _room.members:
				# Older authorities still need an explicit ready request from a host.
				if member.seat == _room.self and not member.ready and (member.seat == _room.host or replay_guest):
					_request("room_ready", {"ready": true, "version": _room.version})
					break
		"match":
			_quick_route = info.get("quick", _quick_route)
			_recover_until = 0
			_match = info
			_token = info.get("token", _token)
			_result_action = ""
			_page = "play"
			if int(info.get("snapshot", {}).get("ready", 0)) >= 2:
				_panel.reveal_match(get_parent(), layer)
			hide()
			match_started.emit(info)
		"result":
			_recover_until = 0
			_page = "result"
			_match = info
			if _result_action.is_empty():
				hide()
				match_ended.emit(info)
			else:
				_navigate_result()
		"error":
			var message := str(info.get("message", "服务器未接受此次操作。"))
			if previous_request == "quick_join" and _page == "queue" and _quick_route and info.get("code") == "account_busy" and info.get("retry_quick", false):
				var now := Time.get_ticks_msec()
				if _quick_busy_until == 0:
					_quick_busy_until = now + QUICK_BUSY_RETRY_MS
				if now < _quick_busy_until:
					_pending = "quick_retry"
					_render()
					_retry.start(0.4)
					return
			if previous_request == "quick_join" or _page == "queue":
				_disconnect()
				_show_page("address", message)
			elif _page == "leaving":
				return_to_main()
			elif previous_request == "reconnect" or info.get("code") == "reconnect_failed":
				if _quick_route:
					_disconnect()
					_show_page("address", message)
				else:
					_clear_seat()
					_show_page("home", message)
			elif previous_request == "room_join" and _page == "join":
				_show_join(message)
			elif _page not in ["play", "result"]:
				_after_room_ready = false
				_show_page(_page, message)
			elif not previous_request.is_empty():
				_result_action = ""
				_clear_seat()
				_show_page("home", message)

func leave_match() -> void:
	if _page != "play":
		return
	match_interrupted.emit()
	if _quick_route:
		_leave_quick()
		return
	_show_page("home")
	_request("leave")

func _leave_quick() -> void:
	_retry.stop()
	_quick_busy_until = 0
	_show_page("leaving")
	_request("leave")

func return_from_match() -> void:
	_result_action = "return"
	_navigate_result()

func replay_from_match() -> void:
	_result_action = "replay"
	_navigate_result()

func _navigate_result() -> void:
	if not _connected:
		_attempt()
		return
	var replay := _result_action == "replay"
	_result_action = ""
	if str(_match.get("code", "")).is_empty():
		if _quick_route:
			if replay:
				_start_quick()
			else:
				_leave_quick()
			return
		_show_page("home")
		if replay:
			_request("queue_join", {"mode": selected_mode})
		else:
			_request("leave")
	else:
		_after_room_ready = replay
		_show_page("home")
		_request("room_return")

func _disconnect() -> void:
	_connecting = false
	_connected = false
	if _account:
		_account.disconnect_account()
	_pending = ""
	_timeout.stop()
	_retry.stop()
	_clear_seat()
	if _wire:
		_wire.close_connection()

func _clear_seat() -> void:
	_token = ""
	_recover_until = 0
	_quick_busy_until = 0
	_match = {}
	_room = {}
	_after_room_ready = false
	_result_action = ""

func _show_page(page: String, message: String = "") -> void:
	_page = page
	_message = message
	if _recover_until == 0:
		menu_opened.emit()
	visible = not _covered
	_render()
	if _covered and page == "address" and not message.is_empty():
		wardrobe_connection_failed.emit(message)

func _render() -> void:
	if visible:
		var page := _page
		var connection_status := ""
		if page == "connecting" and _recover_until == 0 and _token.is_empty():
			page = "queue" if _quick_route else "home"
			connection_status = "正在验证玩家身份" if _connected else "正在连接比赛服务"
		_panel.present(page, {"mode": selected_mode, "endpoint": endpoint, "browser": not _browser_endpoint.is_empty(), "code_input": _room_input, "room": _room,
				"outfit": _account.outfit() if _account else {},
				"balance": int(_account.profile.coins) if _account and _account.online else -1,
				"message": _message, "awaiting_quick": _pending in ["quick_join", "quick_retry"], "connection_status": connection_status,
				"recovering": _recover_until > 0, "pending": not _pending.is_empty()})
