extends SceneTree
## Separate multiplayer roots share a short-lived loopback server.
## Use -- --transport=websocket to exercise the web transport on native clients.

const WIRE_SCRIPT := "res://network/drum_wire.gd"
const SERVER_SCRIPT := "res://network/server_main.gd"
const ADDRESS := "127.0.0.1"

class Client:
	var wire: Node
	var branch: Node
	var online := false
	var events := {}
	var counts := {}
	var frames := {}
	var saw_ice := {}

	func record_event(verb: String, payload: Dictionary) -> void:
		events[verb] = payload
		counts[verb] = amount(verb) + 1

	func record_frame(snapshot: Dictionary) -> void:
		var id := str(snapshot.get("id", ""))
		frames[id] = snapshot
		if snapshot.get("ice", false):
			saw_ice[id] = true

	func latest(verb: String) -> Dictionary:
		return events.get(verb, {})

	func amount(verb: String) -> int:
		return counts.get(verb, 0)

	func request(verb: String, payload: Dictionary = {}) -> void:
		wire.send_request(verb, payload)


var port := 0
var use_websocket := false
var server_pid := -1
var serial := 0
var all_peers: Array[Client] = []
var failures := PackedStringArray()


func _initialize() -> void:
	use_websocket = "--transport=websocket" in OS.get_cmdline_user_args()
	# Both the protocol suite and the interactive suite own a real child server.
	create_timer(75.0).timeout.connect(func():
		_check(false, "network suite exceeded its total deadline")
		_finish())
	call_deferred("_run")


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--port="):
			port = int(argument.trim_prefix("--port="))
	if port == 0:
		if not _launch_server():
			_finish()
			return
	if use_websocket and not await _wait_for_websocket_listener():
		_finish()
		return
	var clients: Array[Client] = []
	for index in 11:
		clients.append(_make_client())
	if not await _until(func(): return clients.all(func(c: Client): return c.online), "eleven independent handshakes"):
		_finish()
		return
	if await _matchmaking(clients) and await _rooms(clients):
		await _quick_match(clients[10])
	_finish()


func _launch_server(seconds := 7, ready_seconds := 1, profile_dir := "") -> bool:
	if use_websocket:
		var tcp := TCPServer.new()
		if not _check(tcp.listen(0, ADDRESS) == OK, "loopback TCP port allocation"):
			return false
		port = tcp.get_local_port()
		tcp.stop()
	else:
		var udp := PacketPeerUDP.new()
		if not _check(udp.bind(0, ADDRESS) == OK, "loopback UDP port allocation"):
			return false
		port = udp.get_local_port()
		udp.close()
	var args := PackedStringArray(["--headless", "--audio-driver", "Dummy", "--path",
			ProjectSettings.globalize_path("res://"), "--script", SERVER_SCRIPT, "--",
			"--bind=" + ADDRESS, "--port=%d" % port, "--round-seconds=%d" % seconds,
			"--ice-seconds=%d" % mini(3, seconds), "--ready-seconds=%d" % ready_seconds])
	if profile_dir.is_empty():
		profile_dir = ProjectSettings.globalize_path("user://test_runs/%s_%s/host" % [OS.get_process_id(), port])
	args.append("--profile-dir=" + profile_dir)
	if use_websocket:
		args.append("--transport=websocket")
	server_pid = OS.create_process(OS.get_executable_path(), args, false)
	return _check(server_pid > 0, "launching the dedicated server")


func _wait_for_websocket_listener() -> bool:
	# A WebSocket handshake can fail immediately while the new server is still booting.
	var probe := StreamPeerTCP.new()
	return await _until(func() -> bool:
		probe.poll()
		if probe.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			probe.disconnect_from_host()
			return true
		if probe.get_status() != StreamPeerTCP.STATUS_CONNECTING:
			probe.disconnect_from_host()
			probe.connect_to_host(ADDRESS, port)
		return false, "WebSocket server listening")


func _make_client() -> Client:
	serial += 1
	var client := Client.new()
	client.branch = Node.new()
	client.branch.name = "TestPeer%d" % serial
	root.add_child(client.branch)
	set_multiplayer(SceneMultiplayer.new(), client.branch.get_path())
	client.wire = load(WIRE_SCRIPT).new()
	client.wire.name = "DrumNet"
	client.branch.add_child(client.wire)
	client.wire.connected.connect(func(): client.online = true)
	client.wire.connection_lost.connect(func(): client.online = false)
	client.wire.connection_failed.connect(func(): client.online = false)
	client.wire.event_received.connect(client.record_event)
	client.wire.frame_received.connect(client.record_frame)
	var status: Error
	if use_websocket:
		status = client.wire.connect_websocket(_client_endpoint())
	else:
		status = client.wire.connect_host(ADDRESS, port)
	_check(status == OK, "creating %s" % client.branch.name)
	all_peers.append(client)
	return client


func _client_endpoint() -> String:
	var address := "%s:%d" % [ADDRESS, port]
	return "ws://%s/ws" % address if use_websocket else address


func _quick_match(first: Client) -> void:
	var second := _make_client()
	if not await _until(func(): return second.online, "second quick player connected"):
		return
	first.request("quick_join", {"nickname": "快赛甲"})
	second.request("quick_join", {"nickname": "快赛乙"})
	if not await _until(func(): return first.latest("match").get("quick", false) and second.latest("match").get("quick", false),
			"two real clients entered quick match"):
		return
	var start := first.latest("match")
	if not _check(start.id == second.latest("match").id and start.snapshot.bot_seats == PackedInt32Array([2,3,4,5]),
			"two clients and four bots share one authoritative match"):
		return
	if not await _until(func(): return _launch_count(first, start.id, 2) > 0 and _launch_count(second, start.id, 2) > 0,
			"both clients observe the expert bot launch"):
		return
	if not await _until(func(): return first.latest("result").get("id") == start.id and second.latest("result").get("id") == start.id,
			"both clients receive the same quick-match result", 12.0):
		return
	_check(first.latest("result").snapshot.standings == second.latest("result").snapshot.standings,
			"real peers agree on the mixed roster standings")
	print("PASS quick match: 2 real clients + 4 authoritative bots, replicated shots and same result")


func _matchmaking(clients: Array[Client]) -> bool:
	var six: Array[Client] = clients.slice(0, 6)
	var queue_probe := six[0]
	queue_probe.request("queue_join")
	if not await _until(func(): return queue_probe.latest("queued").get("count") == 1, "first queue entry"):
		return false
	queue_probe.request("queue_cancel")
	if not await _until(func(): return queue_probe.amount("idle") > 0, "queue cancellation"):
		return false
	# Run an independent private match alongside the public queue on the same service.
	var observer := clients[6]
	observer.request("room_create")
	if not await _until(func(): return observer.latest("room").has("code"), "isolated private room"):
		return false
	var other_room: Array[Client] = clients.slice(6, 10)
	var other_code := str(observer.latest("room").code)
	for member in other_room.slice(1):
		member.request("room_join", {"code": other_code})
	if not await _until(func(): return _member_count(observer) == 4, "private match roster beside the public queue"):
		return false
	for member in other_room:
		member.request("room_ready", {"ready": true})
	if not await _until(func(): return _all_ready(observer, 4), "independent private room ready"):
		return false
	observer.request("room_start")
	for index in six.size():
		var nickname := "同名选手" if index in [2, 3] else "  测试选手%d  " % index
		six[index].request("queue_join", {"nickname": nickname})
	if not await _until(func(): return six.all(func(c: Client): return c.amount("match") > 0), "six-player queue start"):
		return false
	var id := str(six[0].latest("match").id)
	if not _check_roster(six, id, ""):
		return false
	for index: int in [2, 3]:
		var member_match := six[index].latest("match")
		if not _check(_has_name(member_match.snapshot.standings, member_match.seat, "同名选手"), "same nickname on distinct human seats"):
			return false
	if not await _until(func(): return other_room.all(func(c: Client): return c.amount("match") == 1), "concurrent room start"):
		return false
	var other_id := str(observer.latest("match").id)
	if not _check_roster(other_room, other_id, other_code) or not _check(id != other_id, "distinct concurrent matches"):
		return false
	if not await _until(func(): return int(six[0].frames.get(id, {}).get("tick", 0)) > 2, "authoritative playing snapshot"):
		return false
	# Seat zero starts between two fixed drums and can always score with a straight shot.
	var actor: Client
	for member in six:
		if member.latest("match").seat == 0:
			actor = member
			break
	if not _check(actor != null, "public court contains the central seat"):
		return false
	var seat := int(actor.latest("match").seat)
	actor.request("shot", {"id": id, "seq": 1, "direction": Vector2.RIGHT, "power": 1.0, "charge": 0.0})
	var witness := six[1] if actor != six[1] else six[2]
	if not await _until(func(): return _launch_count(witness, id, seat) == 1, "other player observed the accepted shot"):
		return false
	if not await _until(func(): return witness.frames[id].seats[seat].score > 0, "other player observed the authoritative drum score"):
		return false
	if not _check(not witness.frames[id].ice, "the opening hit scored on regular ground"):
		return false
	# Reconnect uses a new peer and its own RPC root, as after a process restart.
	var original := six[5]
	var match_info := original.latest("match")
	if not _check(_has_name(match_info.snapshot.standings, match_info.seat, "测试选手5"), "queue nickname normalized by host"):
		return false
	var socket := original.wire.multiplayer.multiplayer_peer
	socket.disconnect_peer(1)
	if not await _until(func(): return six[0].frames.get(id, {}).get("disconnected", []).has(int(match_info.seat)),
			"server marked the disconnected seat"):
		return false
	var replacement := _make_client()
	if not await _until(func(): return replacement.online, "replacement handshake"):
		return false
	replacement.request("reconnect", {"token": match_info.token})
	if not await _until(func(): return replacement.latest("match").get("id") == id, "reconnected to the same match"):
		return false
	if not _check(replacement.latest("match").get("seat") == match_info.seat, "restored seat identity"):
		return false
	if not _check(_has_name(replacement.latest("match").snapshot.standings, match_info.seat, "测试选手5"), "nickname survived reconnect on a new peer"):
		return false
	six[5] = replacement
	clients[5] = replacement
	var restored_seat := int(match_info.seat)
	var prior_launches := _launch_count(witness, id, restored_seat)
	if not await _until(func(): return witness.frames[id].tick >= witness.frames[id].seats[restored_seat].next, "restored seat may shoot"):
		return false
	replacement.request("shot", {"id": id, "seq": int(replacement.latest("match").last_seq) + 1,
			"direction": Vector2.UP, "power": 0.8, "charge": 0.0})
	if not await _until(func(): return _launch_count(witness, id, restored_seat) == prior_launches + 1, "reconnected player resumed control"):
		return false
	if not await _compare_results(six, id) or not await _compare_results(other_room, other_id):
		return false
	for member in six:
		if not _check(not member.frames.has(other_id) and member.amount("result") == 1, "public client received only its own match"):
			return false
	for member in other_room:
		if not _check(not member.frames.has(id) and member.amount("result") == 1, "private client received only its own match"):
			return false
	for guest in other_room.slice(1):
		guest.request("leave")
	observer.request("room_return")
	if not await _until(func(): return _member_count(observer) == 1, "observer left in its original room after the match"):
		return false
	print("PASS matchmaking: cancellation, six players, replicated hit, reconnect and control, ice, two concurrent isolated matches")
	return true


func _rooms(clients: Array[Client]) -> bool:
	var founder := clients[6]
	var initial := founder.latest("room")
	var code := str(initial.code)
	if not _check(initial.get("min") == 2 and initial.get("max") == 10, "room capacity configuration"):
		return false
	var host := clients[0]
	if not _check(_all_ready(founder, 1), "solo host is automatically ready after returning to the room"):
		return false
	var prior_errors := founder.amount("error")
	founder.request("room_start")
	if not await _until(func(): return founder.amount("error") > prior_errors and founder.latest("error").code == "not_enough", "solo ready host cannot start"):
		return false
	host.request("room_join", {"code":code})
	if not await _until(func(): return _member_count(founder) == 2, "second player joined by code"):
		return false
	prior_errors = founder.amount("error")
	founder.request("room_start")
	if not await _until(func(): return founder.amount("error") > prior_errors and founder.latest("error").code == "not_ready", "both members must ready"):
		return false
	clients[1].request("room_join", {"code":code})
	if not await _until(func(): return _member_count(founder) == 3, "third player joined for host transfer"):
		return false
	# The earliest joined guest inherits this room when its founder leaves.
	founder.request("leave")
	if not await _until(func(): return _member_count(host) == 2 and host.latest("room").host == host.latest("room").self,
			"room host transferred to earliest guest"):
		return false
	if not _check(host.latest("room").members[0].ready, "unprepared guest becomes ready on promotion"):
		return false
	var roster: Array[Client] = [host, clients[1]]
	var first_room_id := await _play_room(roster, host, code)
	if first_room_id == "":
		return false
	# Reuse the two-player room after results and fill it to capacity.
	var host_updates := host.amount("room")
	for member in roster:
		member.request("room_return")
	if not await _until(func(): return host.amount("room") > host_updates, "returning from results to the original room"):
		return false
	for row: Dictionary in host.latest("room").members:
		if not _check(row.ready == (row.seat == host.latest("room").host), "only host is ready after rematch"):
			return false
	var extras: Array[Client] = [clients[2], clients[3], clients[4], clients[5], founder, clients[7], clients[8], clients[9]]
	for member in extras:
		member.request("room_join", {"code": code})
	roster.append_array(extras)
	if not await _until(func(): return _member_count(host) == 10, "ten seats in the retained room"):
		return false
	var outsider := clients[10]
	prior_errors = outsider.amount("error")
	outsider.request("room_join", {"code": code})
	if not await _until(func(): return outsider.amount("error") > prior_errors, "eleventh room member rejected"):
		return false
	var second_room_id := await _play_room(roster, host, code)
	if second_room_id == "" or not _check(second_room_id != first_room_id, "new ID for room rematch"):
		return false
	if not _check(outsider.frames.is_empty() and outsider.amount("result") == 0, "idle peer received no room data"):
		return false
	print("PASS rooms: guest readies and host starts, host migration, rematch with ten, capacity and session isolation")
	return true


func _play_room(roster: Array[Client], host: Client, code: String) -> String:
	for member in roster:
		if member != host:
			member.request("room_ready", {"ready": true})
	if not await _until(func(): return _all_ready(host, roster.size()), "all room members ready"):
		return ""
	var previous := str(host.latest("match").get("id", ""))
	host.request("room_start")
	var received_by_all := func() -> bool:
		var started: String = host.latest("match").get("id", "")
		if started.is_empty() or started == previous:
			return false
		return roster.all(func(c: Client): return c.latest("match").get("id") == started)
	if not await _until(received_by_all, "private match delivered to its whole roster"):
		return ""
	var id := str(host.latest("match").id)
	if roster.size() == 2:
		if not await _until(func(): return host.frames.get(id, {}).get("tick", 0) > 1, "two-player room entered play"):
			return ""
		for member in roster:
			var seat := int(member.latest("match").seat)
			var other := roster[1] if member == roster[0] else roster[0]
			member.request("shot", {"id": id, "seq": 1, "direction": Vector2.RIGHT, "power": 1.0, "charge": 0.0})
			if not await _until(func(): return _launch_count(other, id, seat) == 1, "friend saw the other player's shot"):
				return ""
	if not _check_roster(roster, id, code) or not await _compare_results(roster, id):
		return ""
	return id


func _member_count(client: Client) -> int:
	return client.latest("room").get("members", []).size()


func _all_ready(client: Client, count: int) -> bool:
	var members: Array = client.latest("room").get("members", [])
	return members.size() == count and members.all(func(member: Dictionary): return member.ready)


func _launch_count(client: Client, id: String, seat: int) -> int:
	var seats: Array = client.frames.get(id, {}).get("seats", [])
	return int(seats[seat].get("launches", 0)) if seat < seats.size() else 0


func _check_roster(roster: Array[Client], id: String, code: String) -> bool:
	var seats := {}
	for member in roster:
		var info := member.latest("match")
		if not _check(str(info.id) == id and str(info.code) == code and info.count == roster.size(),
				"matching ID, entrance and capacity for every member"):
			return false
		if not _check(str(info.snapshot.id) == id, "initial snapshot names its match"):
			return false
		seats[info.seat] = true
		if not _check(not str(info.token).is_empty(), "resume token exists"):
			return false
	return _check(seats.size() == roster.size(), "distinct player seats")


static func _has_name(rows: Array, seat: int, value: String) -> bool:
	return rows.any(func(row: Dictionary) -> bool: return row.seat == seat and row.get("name") == value)


func _compare_results(roster: Array[Client], id: String) -> bool:
	if not await _until(func(): return roster.all(func(c: Client): return c.latest("result").get("id") == id),
			"all players reached result " + id, 16.0):
		return false
	var reference: Array = roster[0].latest("result").snapshot.standings
	for member in roster:
		var frame: Dictionary = member.latest("result").snapshot
		if not _check(str(frame.id) == id and frame.finished, "result carries the final snapshot of its own match"):
			return false
		if not _check(member.saw_ice.has(id), "player observed ice in match " + id):
			return false
		if not _check(frame.standings == reference and reference.size() == roster.size(), "identical final ranking for every client"):
			return false
	return true


func _until(condition: Callable, label: String, timeout_seconds: float = 6.0) -> bool:
	var deadline := Time.get_ticks_msec() + ceili(timeout_seconds * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() >= deadline:
			return _check(false, "timeout: " + label)
		await create_timer(0.025).timeout
	return true


func _check(ok: bool, label: String) -> bool:
	if not ok:
		failures.append(label)
		printerr("FAIL ", label)
	return ok


func _finish() -> void:
	for client in all_peers:
		var api := client.branch.get_multiplayer()
		if api.multiplayer_peer:
			api.multiplayer_peer.close()
			api.multiplayer_peer = null
		set_multiplayer(null, client.branch.get_path())
		client.branch.free()
	if server_pid > 0 and OS.is_process_running(server_pid):
		OS.kill(server_pid)
	print("NETWORK_INTEGRATION_ERRORS=", failures.size())
	quit(0 if failures.is_empty() else 1)
