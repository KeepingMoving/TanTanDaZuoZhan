extends "res://tests/test_network_integration.gd"
## Real ENet endpoints. Pass -- --full-length for a production-clock paint and escape match.
const Board := preload("res://modes/paint/paint_board.gd")
const Layout := preload("res://arena/arena_layout.gd")
const MapWire := preload("res://network/drum_wire.gd")
var full_length := false
var clients: Array[Client] = []
var public_team: Array[Client] = []
var friends: Array[Client] = []
var code := ""
var replicas := {}
var result_count := 0

class Replica:
	var size := Vector2i.ZERO
	var cells := PackedByteArray()
	var revision := -1
	var patches := 0
	var fulls := 0
	var digest_by_version := {}
	var consistent := true

	func receive(data: Dictionary) -> void:
		if data.full:
			if revision == int(data.revision) and cells != data.cells:
				consistent = false
			size = data["size"]
			cells = data.cells.duplicate()
			fulls += 1
		elif int(data.revision) > revision:
			if revision < int(data.base):
				consistent = false
				return
			var wide := ceili(float(size.x) / Board.CHUNK)
			for key: int in data.chunks:
				@warning_ignore("integer_division")
				var first := Vector2i(key % wide, key / wide) * Board.CHUNK
				var count := (size - first).min(Vector2i.ONE * Board.CHUNK)
				var block: PackedByteArray = data.chunks[key]
				for y in count.y:
					var dest := (first.y + 1 + y) * (size.x + 2) + first.x + 1
					for x in count.x:
						cells[dest + x] = block[y * count.x + x]
			patches += 1
		else:
			return
		revision = data.revision
		digest_by_version[revision] = hash(cells)

func _initialize() -> void:
	full_length = "--full-length" in OS.get_cmdline_user_args()
	create_timer(240.0 if full_length else 65.0).timeout.connect(func():
		_check(false, "multimode UDP deadline")
		_finish())
	_run.call_deferred()

func _run() -> void:
	if full_length:
		var probe := PacketPeerUDP.new()
		if not _check(probe.bind(0, ADDRESS) == OK, "allocate a free loopback UDP port"):
			_finish()
			return
		port = probe.get_local_port()
		probe.close()
		server_pid = OS.create_process(OS.get_executable_path(), PackedStringArray(["--headless", "--audio-driver",
				"Dummy", "--path", ProjectSettings.globalize_path("res://"), "--script", SERVER_SCRIPT, "--",
				"--bind=" + ADDRESS, "--port=%d" % port]), false)
		if not _check(server_pid > 0, "start server with production settings"):
			_finish()
			return
	elif not _launch_server():
		_finish()
		return
	for index in 11:
		clients.append(_make_client())
	if await _until(func(): return clients.all(func(c: Client): return c.online), "eleven UDP peers connected"):
		public_team = clients.slice(0, 6)
		friends = clients.slice(6, 10)
		if await _create_friends_room() and await _play_modes("paint", "escape", true):
			if not full_length:
				await _play_modes("escape", "paint", false)
	print("MODE_NETWORK matches=", result_count, " full_length=", full_length, " errors=", failures.size())
	_finish()

func _make_client() -> Client:
	var client := super._make_client()
	replicas[client] = {}
	client.wire.event_received.connect(_record_paint.bind(client))
	return client

func _record_paint(verb: String, data: Dictionary, client: Client) -> void:
	if verb == "match" and data.get("mode") == "paint":
		var replica := Replica.new()
		replicas[client][data.id] = replica
		replica.receive(data.snapshot.mode_state)
	elif verb == "board" and replicas[client].has(data.id):
		replicas[client][data.id].receive(data.data)

func _create_friends_room() -> bool:
	var host := friends[0]
	host.request("room_create", {"mode": "paint", "map_pool": MapWire.MAP_POOL_REVISION})
	if not await _until(func(): return host.latest("room").get("mode") == "paint", "create a paint room"):
		return false
	code = host.latest("room").code
	for member in friends.slice(1):
		member.request("room_join", {"code": code, "map_pool": MapWire.MAP_POOL_REVISION})
	return await _until(func(): return _member_count(host) == 4, "four in the original room")

func _play_modes(pub_mode: String, room_mode: String, first: bool) -> bool:
	var host := friends[0]
	if not first:
		var previous := host.amount("room")
		for client in friends:
			client.request("room_return")
		if not await _until(func(): return host.amount("room") > previous and host.latest("room").code == code, "return to original four-person room"):
			return false
	for member in friends:
		member.request("room_ready", {"ready": true})
	if not await _until(func(): return _all_ready(host, 4), "readiness prior to changing mode"):
		return false
	var previous_version: int = host.latest("room").version
	host.request("room_mode", {"mode": room_mode})
	if not await _until(func(): return friends.all(func(c: Client): return c.latest("room").get("mode") == room_mode and c.latest("room").version > previous_version), "mode choice broadcast to room"):
		return false
	for member: Dictionary in host.latest("room").members:
		if not _check(member.ready == (member.seat == host.latest("room").host), "mode change clears only guest readiness"):
			return false
	var scout := clients[10]
	scout.request("queue_join", {"mode": room_mode})
	for member in public_team.slice(0, 5):
		member.request("queue_join", {"mode": pub_mode, "map_pool": MapWire.MAP_POOL_REVISION})
	if not await _until(func(): return public_team[0].latest("queued").get("count") == 5 and scout.latest("queued").get("count") == 1, "separate 5 and 1 mode queues"):
		return false
	if not _check(scout.amount("match") == 0, "outsider never assigned to another mode"):
		return false
	scout.request("queue_cancel")
	for member in friends:
		member.request("room_ready", {"ready": true, "version": host.latest("room").version})
	if not await _until(func(): return _all_ready(host, 4), "ready after mode change"):
		return false
	host.request("room_start")
	public_team[5].request("queue_join", {"mode": pub_mode, "map_pool": MapWire.MAP_POOL_REVISION})
	if not await _until(func(): return _team_started(public_team, pub_mode) and _team_started(friends, room_mode),
			"public and private enter distinct modes"):
		return false
	var pub_id: String = public_team[0].latest("match").id
	var friend_id: String = host.latest("match").id
	if not _check_roster(public_team, pub_id, "") or not _check_roster(friends, friend_id, code):
		return false
	var painters: Array[Client] = public_team if first else friends
	var runners: Array[Client] = friends if first else public_team
	var paint_id: String = painters[0].latest("match").id
	var escape_id: String = runners[0].latest("match").id
	var escape_snapshot: Dictionary = runners[0].latest("match").snapshot
	var opening: Dictionary = escape_snapshot.mode_state
	var initial_radius := 0.0
	for point in Layout.outline(escape_snapshot.layout_index, opening["size"]):
		initial_radius = maxf(initial_radius, point.distance_to(opening.center))
	print("Assigned maps paint=", painters[0].latest("match").snapshot.layout_index, " escape=", escape_snapshot.layout_index)
	if not _check(is_equal_approx(opening.radius, initial_radius)
			and escape_snapshot.left == (90 if full_length else 7) and opening.phase == "shrinking"
			and opening.stage == 1 and opening.next_radius < opening.radius, "authoritative escape clock and first shrinking destination"):
		return false
	if not await _until(func(): return _playing(painters[0], paint_id) and _playing(runners[0], escape_id), "game clocks began"):
		return false
	var human := painters[0]
	human.request("shot", {"id": paint_id, "seq": 1, "direction": Vector2.RIGHT, "power": 0.9, "charge": 0.0})
	var witness := painters[1]
	if not await _until(func(): return replicas[witness][paint_id].patches > 0 and witness.frames[paint_id].standings[0].score > 0, "remote ownership patch and score"):
		return false
	if first and not await _restore_painter(paint_id, painters):
		return false
	var replica: Replica = replicas[witness][paint_id]
	var prior := replica.fulls
	witness.request("board_sync", {"id": paint_id})
	if not await _until(func(): return replica.fulls > prior, "explicit full-grid recovery"):
		return false
	if not first:
		var leaver := runners.back() as Client
		var left_seat: int = leaver.latest("match").seat
		leaver.request("leave")
		if not await _until(func(): return runners[0].frames.get(escape_id, {}).get("withdrawn", []).has(left_seat), "escape withdrawal replicated"):
			return false
	var active_runners: Array[Client] = runners if first else runners.slice(0, 5)
	var deadline := Time.get_ticks_msec() + (195000 if full_length else 11500)
	var last_shot := {}
	var saw_escape_loss := false
	var saw_frenzy := false
	var escape_resumed := false
	var destinations := {}
	var next_report := 1800
	while Time.get_ticks_msec() < deadline:
		if painters[0].latest("result").get("id") == paint_id and active_runners[0].latest("result").get("id") == escape_id:
			break
		for client in painters + active_runners:
			var info := client.latest("match")
			var id: String = info.id
			if not _playing(client, id) or client.latest("result").get("id") == id:
				continue
			var frame: Dictionary = client.frames[id]
			var seat: int = info.seat
			var tick: int = frame.tick
			if id == escape_id:
				var ring: Dictionary = frame.mode_state
				if not _check(is_equal_approx(destinations.get(ring.stage, ring.next_radius), ring.next_radius)
						and ring.next_radius <= ring.radius + 0.001, "one fixed advertised destination per shrinking stage on every peer"):
					return false
				destinations[ring.stage] = ring.next_radius
				saw_escape_loss = saw_escape_loss or frame.mode_state.lives.count(3) < runners.size()
			else:
				saw_frenzy = saw_frenzy or frame.frenzy
				if full_length and tick >= next_report:
					print("UDP production paint tick=", tick, " frenzy=", frame.frenzy)
					next_report += 1800
			if tick - int(last_shot.get(client, -120)) < 64:
				continue
			if id == escape_id and frame.mode_state.lives[seat] == 0:
				continue
			last_shot[client] = tick
			var direction := Vector2.from_angle(0.64 * seat + 0.97 * floori(tick / 64.0))
			if id == escape_id and seat == 1:
				direction = Vector2(frame.mode_state.center).direction_to(frame.seats[seat].pos)
				if direction.is_zero_approx():
					direction = Vector2.RIGHT
			client.request("shot", {"id": id, "seq": int(frame.last_seq[seat]) + 1,
					"direction": direction, "power": 0.88, "charge": 0.0})
		if first and not full_length and not escape_resumed:
			for index in range(1, runners.size()):
				var candidate := runners[index]
				var seat: int = candidate.latest("match").seat
				var state: Dictionary = candidate.frames[escape_id].mode_state
				if state.respawns[seat] > 0 and state.lives[seat] > 0:
					escape_resumed = await _restore_runner(escape_id, runners, index)
					if not escape_resumed:
						return false
					break
		await create_timer(0.085).timeout
	if first and not full_length and not _check(escape_resumed, "reconnected an escape player after life loss"):
		return false
	if not _check(saw_frenzy and saw_escape_loss, "observed paint frenzy and escape life loss"):
		return false
	if not await _assert_final(painters, paint_id, escape_id, painters.size()) or not await _assert_final(active_runners, escape_id, paint_id, runners.size()):
		return false
	result_count += 2
	return true

func _restore_painter(id: String, team: Array[Client]) -> bool:
	var restored := await _resume(id, team, team.size() - 1)
	if restored == null:
		return false
	var initial: Dictionary = restored.latest("match").snapshot.mode_state
	return _check(initial.full and initial.revision > 0, "reconnect restored full in-progress paint board")

func _restore_runner(id: String, team: Array[Client], index: int) -> bool:
	var before: Dictionary = team[index].frames[id].mode_state
	var seat: int = team[index].latest("match").seat
	var restored := await _resume(id, team, index)
	if restored == null:
		return false
	var after: Dictionary = restored.latest("match").snapshot.mode_state
	return _check(after.lives[seat] <= before.lives[seat] and after.respawns[seat] >= before.respawns[seat]
			and after.radius <= before.radius, "escape reconnect restores life ledger, respawn generation and current ring")

func _resume(id: String, team: Array[Client], index: int) -> Client:
	var old := team[index]
	var info := old.latest("match")
	(old.wire.multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(1)
	if not await _until(func(): return team[0].frames[id].disconnected.has(info.seat), "reserve seat in " + id):
		return null
	var restored := _make_client()
	if not await _until(func(): return restored.online, "new UDP connection"):
		return null
	restored.request("reconnect", {"token": info.token, "map_pool": MapWire.MAP_POOL_REVISION})
	if not await _until(func(): return restored.latest("match").get("id") == id, "restore continuing match " + id):
		return null
	if not _check(restored.latest("match").seat == info.seat, "return to same reserved seat"):
		return null
	if not _check(restored.latest("match").snapshot.layout_index == info.snapshot.layout_index, "reconnect keeps map"):
		return null
	team[index] = restored
	return restored

func _playing(client: Client, id: String) -> bool:
	return int(client.frames.get(id, {}).get("tick", 0)) > 0

func _team_started(team: Array[Client], mode: String) -> bool:
	return team.all(func(c: Client): return c.latest("match").get("mode") == mode)

func _assert_final(team: Array[Client], id: String, other_id: String, count: int) -> bool:
	if not await _until(func(): return team.all(func(c: Client): return c.latest("result").get("id") == id), "all players received " + id):
		return false
	var first: Dictionary = team[0].latest("result").snapshot
	for member in team:
		var snap: Dictionary = member.latest("result").snapshot
		if not _check(snap.finished and snap.standings.size() == count and snap.standings == first.standings and not member.frames.has(other_id), "same final ranks, isolated sessions"):
			return false
		if snap.mode == "paint":
			var replica: Replica = replicas[member][id]
			if not _check(replica.consistent and replica.patches > 0 and snap.mode_state.full and snap.mode_state.cells == first.mode_state.cells,
					"all paint replicas received compatible patches and identical final ground"):
				return false
			var baseline: Replica = replicas[team[0]][id]
			var verified := 0
			for version: int in replica.digest_by_version:
				if version > 0 and baseline.digest_by_version.has(version):
					if not _check(replica.digest_by_version[version] == baseline.digest_by_version[version], "identical live paint board at revision %d" % version):
						return false
					verified += 1
			if not _check(verified > 0, "independent clients compared a nonempty live paint board"):
				return false
		elif not _check(snap.mode_state.lives == first.mode_state.lives and snap.mode_state.reason != "", "identical escape life ledger and sealed result"):
			return false
	if first.mode == "paint":
		if full_length and not _check(first.tick == 180 * 60, "production paint played all 180 seconds at 60 Hz"):
			return false
		var scores := PackedInt32Array()
		scores.resize(count)
		var double_cells := 0
		for encoded: int in first.mode_state.cells:
			var seat := (encoded & Board.OWNER) - 1
			if seat >= 0:
				scores[seat] += 2 if encoded & Board.DOUBLE else 1
				if encoded & Board.DOUBLE:
					double_cells += 1
		if not _check(double_cells > 0, "final board contains actual double-value acquisitions"):
			return false
		for row: Dictionary in first.standings:
			if not _check(scores[row.seat] == row.score, "ranked paint scores equal the exact final cell values"):
				return false
	print("PASS UDP ", id, " mode=", first.mode, " count=", count, " final_tick=", first.tick,
			" result=", first.mode_state.get("reason", "time_up"), " scores=", first.standings.map(func(row): return row.score))
	return true
