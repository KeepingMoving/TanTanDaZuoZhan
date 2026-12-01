extends Node

const Names := preload("res://profile/player_names.gd")
## Authority for practice-independent matchmaking, friend rooms and reconnectable seats.

const State := preload("res://network/drum_server_state.gd")
const Wire := preload("res://network/drum_wire.gd")
const Hosted := preload("res://network/hosted_drum_match.gd")
const Modes := preload("res://modes/match_modes.gd")
const Economy := preload("res://profile/economy_host.gd")
const Catalog := preload("res://cosmetics/catalog.tres")
const Hosting := preload("res://network/hosting_config.tres")

var _wire: Node
var _tuning: Resource
var _match_size := 6
var _quick_wait_seconds := Hosting.quick_wait_seconds
var _editor_local_enet := false
var _room_min := 2
var _room_max := 10
var _reconnect_seconds := 30.0
var _frame_stride := 3
var _ticks_per_second := 60
var _clock := 0.0
var _next_id := 1
var _crypto := Crypto.new()
var _instance_id := _crypto.generate_random_bytes(12).hex_encode()
var _economy := Economy.new()
var _next_payout_retry := 0.0
var _queue: Array[State.Player] = []
var _quick_deadlines: Dictionary[String, float] = {}
var _peers: Dictionary[int, State.Player] = {}
var _away: Dictionary[String, State.Player] = {}
var _rooms: Dictionary[String, State.Room] = {}
var _games: Dictionary[String, State.Game] = {}


func configure(wire: Node, tuning: Resource, options: Dictionary = {}) -> bool:
	if not _economy.store.open(options.get("profile_dir", "")):
		return false
	_wire = wire
	_tuning = tuning
	_ticks_per_second = Engine.physics_ticks_per_second
	_match_size = clampi(int(options.get("match_size", 6)), 2, 20)
	_quick_wait_seconds = clampf(float(options.get("quick_wait_seconds", Hosting.quick_wait_seconds)), 0.0, 5.0)
	_editor_local_enet = options.get("editor_local_enet", false)
	_room_max = clampi(int(options.get("room_max", 10)), 2, 20)
	_room_min = clampi(int(options.get("room_min", 2)), 2, _room_max)
	_reconnect_seconds = clampf(float(options.get("reconnect_seconds", 30.0)), 1.0, 300.0)
	var hz := clampi(int(options.get("snapshot_hz", 20)), 1, _ticks_per_second)
	_frame_stride = ceili(float(_ticks_per_second) / hz)
	_wire.request_received.connect(_request)
	_economy.reply.connect(_event)
	_economy.credited.connect(_confirm_payout)
	return true


func has_live_sessions() -> bool:
	return not _away.is_empty() or not _games.is_empty()


func _physics_process(delta: float) -> void:
	if _wire == null:
		return
	_clock += delta
	for mode: String in _quick_deadlines.keys():
		if _clock + 0.000001 >= _quick_deadlines[mode]:
			_service_queue(mode, true, true)
	if _clock >= _next_payout_retry:
		_next_payout_retry = _clock + 5.0
		_economy.retry_payouts()
	for token: String in _away.keys():
		var member := _away[token]
		if _clock >= member.expires:
			_remove(member)
	for id: String in _games.keys():
		var game := _games[id]
		game.sim.advance(delta)
		game.frame_tick += 1
		if game.sim.finished():
			_finish(game)
		elif game.frame_tick - game.last_motion_tick >= _frame_stride or game.sent_launch_revision != game.sim.launch_revision:
			# A launch changes velocity discontinuously. Send the first physics sample
			# now and count the normal snapshot interval from this transmission.
			game.sent_launch_revision = game.sim.launch_revision
			game.last_motion_tick = game.frame_tick
			var frame := game.status_snapshot(false)
			for member in game.seats:
				if member.match_id == game.id and member.peer > 0:
					_wire.send_frame(member.peer, frame)
		if game.mode == "paint" and _games.has(id) and game.frame_tick % maxi(1, roundi(_ticks_per_second / 10.0)) == 0:
			var board: Dictionary = game.sim.variant_rules.snapshot(false)
			if board.revision > game.sent_paint_revision:
				game.sent_paint_revision = board.revision
				for member in game.seats:
					if member.match_id == id and member.peer > 0:
						_event(member.peer, "board", {"id": id, "data": board})


func _exit_tree() -> void:
	for game in _games.values():
		game.sim.dispose()
	_games.clear()


func _event(peer: int, verb: String, payload: Dictionary = {}) -> void:
	if peer > 0:
		_wire.send_event(peer, verb, payload)


func _error(peer: int, code: String, message: String) -> void:
	_event(peer, "error", {"code": code, "message": message})


func _request(peer: int, verb: String, data: Dictionary) -> void:
	if peer <= 1:
		return
	var member := _peers.get(peer) as State.Player
	match verb:
		"profile_hello", "profile_prove", "profile_get", "shop_buy", "shop_equip":
			_economy.handle(peer, verb, data, member != null)
		"queue_join", "quick_join":
			if not Modes.valid(data.get("mode", "drum")):
				_error(peer, "unknown_mode", "请选择有效的游戏模式。")
			else:
				_queue_join(peer, member, data.get("mode", "drum"), data, verb == "quick_join")
		"queue_cancel", "quick_cancel":
			if member == null or _queue.has(member):
				if member != null:
					_remove(member)
				_event(peer, "idle")
			elif member.match_id != "":
				_send_match(member)
			else:
				_error(peer, "not_queued", "当前没有待取消的匹配。")
		"room_create":
			if not Modes.valid(data.get("mode", "drum")):
				_error(peer, "unknown_mode", "请选择有效的游戏模式。")
				return
			if member != null and member.code != "":
				if member.match_id != "":
					_send_match(member)
				else:
					_send_room(_rooms[member.code], member)
			elif _can_enter(peer, member):
				var room := State.Room.new()
				room.mode = data.get("mode", "drum")
				room.code = _new_code()
				_rooms[room.code] = room
				_join_room(peer, room, data)
		"room_join":
			var code: Variant = data.get("code", "")
			if typeof(code) != TYPE_STRING or not _rooms.has(code):
				_error(peer, "unknown_room", "没有找到这个房间，请核对房间码。")
			elif member != null and member.code == code:
				if member.match_id != "":
					_send_match(member)
				else:
					_send_room(_rooms[code], member)
			elif _can_enter(peer, member):
				_join_room(peer, _rooms[code], data)
		"room_ready", "room_start", "room_return", "room_mode":
			_room_action(peer, member, verb, data)
		"board_sync":
			if member != null and member.match_id != "" and member.match_id == data.get("id") and member.mode == "paint":
				var game := _games[member.match_id]
				_event(peer, "board", {"id": game.id, "data": game.sim.variant_rules.snapshot(true)})
		"reconnect":
			_reconnect(peer, member, data)
		"leave":
			if member != null:
				_remove(member)
			_event(peer, "idle")
		"shot", "pull_full", "pull_cancel":
			_input_for(member, verb, data)
		_:
			_error(peer, "unknown_request", "无法识别此操作。")


func _can_enter(peer: int, member: State.Player, quick := false) -> bool:
	var account := _economy.account_for(peer)
	if not account.is_empty():
		for other: State.Player in _peers.values() + _away.values():
			if other != member and other.account == account and (not other.code.is_empty() or other.result.is_empty()):
				var message := "该账号正在另一个窗口参赛，请先在原窗口退出房间或对局。"
				if other.peer == 0:
					message = "原席位仍在等待重连，约 %d 秒后可重新匹配。" % maxi(1, ceili(other.expires - _clock))
				_event(peer, "error", {"code": "account_busy", "message": message,
						"retry_quick": _editor_local_enet and quick and other.quick and other.peer > 0})
				return false
	if member == null:
		return true
	if not member.result.is_empty() and member.code.is_empty():
		_remove(member)
		return true
	_error(peer, "already_busy", "请先离开当前房间或对局。")
	return false


func _new_player(peer: int, data: Dictionary) -> State.Player:
	var member := State.Player.new()
	member.nickname = Names.clean(data.get("nickname"))
	member.map_revision = _map_revision(data.get("map_pool"))
	if member.nickname.is_empty():
		member.nickname = Names.guest(peer)
	member.peer = peer
	member.account = _economy.account_for(peer)
	_peers[peer] = member
	return member


func _issue_token(member: State.Player) -> void:
	if not member.token.is_empty():
		_away.erase(member.token)
	member.token = _crypto.generate_random_bytes(24).hex_encode()
	_event(member.peer, "session", {"token": member.token})


static func _map_revision(value: Variant) -> int:
	if is_same(value, Wire.MAP_POOL_REVISION):
		return Wire.MAP_POOL_REVISION
	return 1 if is_same(value, true) else 0


static func _map_count(mode: String, revision: int) -> int:
	if revision == Wire.MAP_POOL_REVISION:
		return Modes.MAPS[mode].size()
	# The original court and the two squares have identical geometry in revision 1.
	return 3 if revision == 1 else 1


func _queue_join(peer: int, member: State.Player, mode: String, data: Dictionary, quick: bool) -> void:
	if member != null and _queue.has(member):
		_service_queue(member.mode, member.quick)
		return
	if quick and member != null and member.quick and _games.has(member.match_id):
		_send_match(member)
		return
	if quick and member == null and _resume_quick(peer, mode, data):
		return
	if not _can_enter(peer, member, quick):
		return
	var joining := _new_player(peer, data)
	joining.mode = mode
	joining.quick = quick
	_queue.append(joining)
	_service_queue(mode, quick)


func _resume_quick(peer: int, mode: String, data: Dictionary) -> bool:
	# A restarted client still has its signing key, but not the previous in-memory ticket.
	var account := _economy.account_for(peer)
	if account.is_empty():
		return false
	for other: State.Player in _away.values():
		if other.account != account or not other.quick or not _games.has(other.match_id):
			continue
		if other.mode != mode or _clock >= other.expires:
			_remove(other)
			return false
		var resume := data.duplicate()
		resume["token"] = other.token
		_reconnect(peer, null, resume)
		return true
	return false


func _service_queue(mode: String, quick := false, fill := false) -> void:
	var waiting: Array[State.Player] = []
	for member in _queue:
		if member.mode == mode and member.quick == quick:
			waiting.append(member)
	while waiting.size() >= _match_size or (fill and not waiting.is_empty()):
		var batch: Array[State.Player] = waiting.slice(0, _match_size)
		for member in batch:
			_queue.erase(member)
		_start(batch, "", mode)
		waiting = waiting.slice(_match_size)
		if quick:
			_quick_deadlines.erase(mode)
	if quick:
		if waiting.is_empty():
			_quick_deadlines.erase(mode)
		else:
			_quick_deadlines.get_or_add(mode, _clock + _quick_wait_seconds)
	for member in waiting:
		_event(member.peer, "queued", {"mode": mode, "count": waiting.size(), "target": _match_size, "quick": quick})


func _new_code() -> String:
	var code := "%06d" % randi_range(100000, 999999)
	while _rooms.has(code):
		code = "%06d" % randi_range(100000, 999999)
	return code


func _join_room(peer: int, room: State.Room, data: Dictionary) -> void:
	if room.match_id != "":
		_error(peer, "room_started", "房间已经开赛。")
		return
	if room.members.size() >= _room_max:
		_error(peer, "room_full", "房间已满。")
		return
	var member := _new_player(peer, data)
	member.code = room.code
	member.mode = room.mode
	member.lobby_seat = room.free_seat()
	room.members.append(member)
	if room.host == null:
		room.host = member
	room.roster_changed()
	_issue_token(member)
	_broadcast_room(room)


func _room_action(peer: int, member: State.Player, verb: String, data: Dictionary) -> void:
	if member == null or member.code.is_empty():
		_error(peer, "not_in_room", "请先加入好友房。")
		return
	var room := _rooms[member.code]
	if not room.match_id.is_empty():
		_error(peer, "room_started", "房间已经开赛。")
		return
	if verb == "room_mode":
		if room.host != member or not Modes.valid(data.get("mode")):
			_error(peer, "invalid_mode_change", "只有房主可以选择有效的模式。")
			return
		if room.mode != data.mode:
			room.mode = data.mode
			for other in room.members:
				other.mode = room.mode
				other.ready = false
			room.roster_changed()
		_broadcast_room(room)
	elif verb == "room_return":
		member.result = {}
		_send_room(room, member)
	elif verb == "room_ready":
		if typeof(data.get("ready")) != TYPE_BOOL:
			_error(peer, "invalid_ready", "准备状态无效。")
			return
		if data.has("version") and (typeof(data.version) != TYPE_INT or data.version < room.roster_version):
			_error(peer, "room_changed", "房间成员已更新，请重新确认准备。")
			_send_room(room, member)
			return
		member.result = {}
		if member == room.host or member.ready == data.ready:
			_send_room(room, member)
			return
		member.ready = data.ready
		room.version += 1
		_broadcast_room(room)
	else:
		if room.host != member:
			_error(peer, "not_host", "只有房主可以开局。")
			return
		if room.members.size() < _room_min:
			_error(peer, "not_enough", "至少 %d 人才能开局。" % _room_min)
			return
		for other in room.members:
			if not room.ready_to_start(other):
				_error(peer, "not_ready", "请等待其他玩家全部上线并准备。")
				return
		_start(room.members, room.code, room.mode)


func _room_rows(room: State.Room) -> Array:
	var rows := []
	for member in room.members:
		var equipped := _economy.appearance(member.account)
		rows.append({"seat": member.lobby_seat, "name": member.nickname, "skin": equipped.skin,
				"ready": room.ready_to_start(member), "connected": member.peer != 0})
	return rows


func _send_room(room: State.Room, member: State.Player, rows: Array = []) -> void:
	_event(member.peer, "room", {"code": room.code, "mode": room.mode, "self": member.lobby_seat,
			"host": room.host.lobby_seat, "members": _room_rows(room) if rows.is_empty() else rows,
			"min": _room_min, "max": _room_max, "version": room.version})


func _broadcast_room(room: State.Room) -> void:
	if room.members.is_empty() or room.match_id != "":
		return
	var rows := _room_rows(room)
	for member in room.members:
		if member.peer != 0 and member.result.is_empty():
			_send_room(room, member, rows)


func _fill_quick_seats(game: State.Game, match_seed: int) -> Array[Dictionary]:
	var bot_outfits: Array[Dictionary] = []
	var count := _match_size - game.seats.size()
	if not game.quick or count <= 0:
		return bot_outfits
	var rng := RandomNumberGenerator.new()
	rng.seed = match_seed
	var players := PackedStringArray()
	for member in game.seats:
		players.append(member.nickname)
	var names := Names.draw_opponents(players, count, rng)
	var skins := Catalog.draw_bot_skins(count, _economy.appearance(game.seats[0].account).skin, rng)
	var trails := Catalog.draw_bot_trails(count, rng)
	var impacts := Catalog.draw_bot_impacts(count, rng)
	for i in count:
		var bot := State.Player.new()
		bot.nickname = names[i]
		bot.is_bot = true
		bot.mode = game.mode
		game.seats.append(bot)
		bot_outfits.append({"skin": skins[i] if i < skins.size() else Catalog.DEFAULT_SKIN,
				"trail": trails[i] if i < trails.size() else Catalog.DEFAULT_TRAIL,
				"impact": impacts[i] if i < impacts.size() else Catalog.DEFAULT_IMPACT})
	return bot_outfits


func _start(members: Array[State.Player], code: String, mode: String) -> void:
	var game := State.Game.new()
	game.id = "%s-%s-%d" % [mode, _instance_id, _next_id]
	game.mode = mode
	_next_id += 1
	game.code = code
	game.quick = members[0].quick
	game.seats.assign(members)
	var match_seed := randi()
	var revision := Wire.MAP_POOL_REVISION
	for member in members:
		revision = mini(revision, member.map_revision)
	var layout_index := posmod(match_seed, _map_count(mode, revision))
	var bot_outfits := _fill_quick_seats(game, match_seed)
	game.sim = Hosted.new(_tuning, game.seats.size(), match_seed, _ticks_per_second, mode, null, layout_index)
	if not bot_outfits.is_empty():
		game.sim.configure_quick_bots(members.size(), match_seed)
	_games[game.id] = game
	if not code.is_empty():
		_rooms[code].match_id = game.id
	var roster := PackedStringArray()
	for seat in game.seats.size():
		var member := game.seats[seat]
		roster.append(member.nickname)
		game.appearances.append(bot_outfits[seat - members.size()] if member.is_bot else _economy.appearance(member.account))
		member.match_id = game.id
		member.match_seat = seat
		member.full_seq = 0
		member.last_seq = 0
		member.ready = false
		member.result = {}
		if not member.is_bot and member.token.is_empty():
			_issue_token(member)
	game.sim.set_roster(roster)
	for member in game.seats:
		if not member.is_bot:
			_send_match(member)


func _send_match(member: State.Player) -> void:
	var game := _games[member.match_id]
	_event(member.peer, "match", {"id": game.id, "mode": game.mode, "seat": member.match_seat,
			"count": game.seats.size(), "code": game.code, "quick": game.quick, "token": member.token,
			"last_seq": member.last_seq, "snapshot": game.status_snapshot()})


func _input_for(member: State.Player, verb: String, data: Dictionary) -> void:
	if member == null or member.match_id == "" or member.match_id != data.get("id"):
		return
	var seq: Variant = data.get("seq")
	if typeof(seq) != TYPE_INT or seq <= member.last_seq or seq > 2147483647:
		return
	if verb == "pull_full":
		if member.full_seq != seq:
			member.full_seq = seq
			member.full_since = _clock
		return
	if verb == "pull_cancel":
		if seq == member.full_seq:
			member.full_seq = 0
		return
	var dir: Variant = data.get("direction")
	var power: Variant = data.get("power")
	var charge: Variant = data.get("charge")
	if typeof(dir) != TYPE_VECTOR2 or not dir.is_finite() or dir.is_zero_approx():
		return
	if typeof(power) not in [TYPE_FLOAT, TYPE_INT] or typeof(charge) not in [TYPE_FLOAT, TYPE_INT]:
		return
	if not is_finite(power) or not is_finite(charge) or power <= 0.0 or power > 1.0 or charge < 0.0 or charge > 1.0:
		return
	var elapsed := maxf(0.0, _clock - member.full_since)
	var allowed := minf(1.0, elapsed / maxf(0.001, _tuning.charge_seconds))
	if member.full_seq != seq or power < 0.9999:
		allowed = 0.0
	member.last_seq = seq
	member.full_seq = 0
	var game := _games[member.match_id]
	game.sim.submit_shot(member.match_seat, dir.normalized(), power, minf(charge, allowed))


func peer_lost(peer: int) -> void:
	_economy.lost(peer)
	var member := _peers.get(peer) as State.Player
	if member == null:
		return
	if _queue.has(member) or _is_unstarted_queue_match(member):
		_remove(member)
		return
	_peers.erase(peer)
	member.peer = 0
	member.full_seq = 0
	member.ready = false
	member.expires = _clock + _reconnect_seconds
	_away[member.token] = member
	if member.code != "":
		var room := _rooms[member.code]
		room.roster_changed()
		_broadcast_room(room)


func _reconnect(peer: int, current: State.Player, data: Dictionary) -> void:
	var token: Variant = data.get("token")
	if typeof(token) != TYPE_STRING or token.length() != 48:
		_error(peer, "reconnect_failed", "重连凭据无效或席位已释放。")
		return
	var member := _away.get(token) as State.Player
	if current != null or member == null or _clock >= member.expires or (not member.account.is_empty() and member.account != _economy.account_for(peer)):
		_error(peer, "reconnect_failed", "重连凭据无效或席位已释放。")
		return
	var revision := _map_revision(data.get("map_pool"))
	if not data.has("map_pool") and member.map_revision == 1:
		revision = 1 # The boolean-capability client only advertised it when joining.
	if _games.has(member.match_id) and _games[member.match_id].sim.court.layout_index >= _map_count(member.mode, revision):
		_error(peer, "reconnect_failed", "当前版本的场地与本局不一致，请使用开局时的版本重连。")
		return
	member.map_revision = revision
	member.peer = peer
	_peers[peer] = member
	_issue_token(member)
	if member.code != "":
		var room := _rooms[member.code]
		room.roster_changed()
		_broadcast_room(room)
	if not member.result.is_empty():
		_event(peer, "result", member.result)
	elif member.match_id != "":
		_send_match(member)


func _remove(member: State.Player) -> void:
	if _is_unstarted_queue_match(member):
		_requeue_group(member)
	_peers.erase(member.peer)
	_away.erase(member.token)
	if _queue.has(member):
		_queue.erase(member)
		_service_queue(member.mode, member.quick)
	var old_id := member.match_id
	member.peer = 0
	member.match_id = ""
	if member.code != "":
		var room := _rooms[member.code]
		room.members.erase(member)
		if room.members.is_empty():
			_rooms.erase(room.code)
		else:
			if room.host == member:
				room.host = room.members[0]
				for other in room.members:
					if other.peer != 0:
						room.host = other
						break
			room.roster_changed()
			_broadcast_room(room)
		member.code = ""
	if old_id != "" and _games.has(old_id):
		var game := _games[old_id]
		if game.mode == "escape" and game.sim.rules.tick > 0 and not game.sim.variant_rules.can_play(member.match_seat):
			game.completed_early[member.match_seat] = true
		game.sim.withdraw(member.match_seat)
		for other in game.seats:
			if not other.is_bot and other.match_id == old_id:
				return
		if not game.completed_early.is_empty():
			# Let the next authority step seal the escape round for eliminated spectators.
			return
		game.sim.dispose()
		_games.erase(old_id)


func _is_unstarted_queue_match(member: State.Player) -> bool:
	if member.match_id.is_empty() or not member.code.is_empty():
		return false
	var game := _games[member.match_id]
	return not game.quick and game.sim.ready_ticks > 0


func _requeue_group(leaver: State.Player) -> void:
	var game := _games[leaver.match_id]
	var returning: Array[State.Player] = []
	for member in game.seats:
		member.match_id = ""
		member.match_seat = -1
		member.token = ""
		if member != leaver and member.peer != 0:
			returning.append(member)
	game.sim.dispose()
	_games.erase(game.id)
	returning.append_array(_queue)
	_queue = returning
	_service_queue(game.mode)


func _finish(game: State.Game) -> void:
	var result := {"id": game.id, "mode": game.mode, "snapshot": game.status_snapshot(),
			"code": game.code, "quick": game.quick}
	var ranks := {}
	for standing: Dictionary in result.snapshot.standings:
		var seat := int(standing.seat)
		var participant := game.seats[seat]
		if participant.is_bot or participant.account.is_empty():
			continue
		if participant.match_id == game.id or game.completed_early.has(seat):
			ranks[participant.account] = int(standing.rank)
	var paid := _economy.settle(game.id, ranks)
	if _rooms.has(game.code):
		_rooms[game.code].match_id = ""
		_rooms[game.code].roster_changed()
	for member in game.seats:
		if member.is_bot or member.match_id != game.id:
			continue
		member.match_id = ""
		member.ready = false
		member.full_seq = 0
		member.result = result.duplicate()
		member.result["seat"] = member.match_seat
		var receipt: Dictionary = paid.get(member.account, {})
		member.result["reward_detail"] = receipt
		member.result["reward"] = receipt.get("total", 0)
		member.result["reward_pending"] = member.account in ranks and receipt.is_empty()
		_event(member.peer, "result", member.result)
	game.sim.dispose()
	_games.erase(game.id)

func _confirm_payout(account: String, match_id: String, receipt: Dictionary) -> void:
	for member: State.Player in _peers.values() + _away.values():
		if member.account == account and member.result.get("id") == match_id and member.result.get("reward_pending", false):
			member.result.reward_detail = receipt
			member.result.reward = receipt.total
			member.result.reward_pending = false
			_event(member.peer, "result", member.result)
