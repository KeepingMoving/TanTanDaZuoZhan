extends SceneTree
## Run via godot --headless --script res://tests/test_drum_server.gd.

const Server := preload("res://network/drum_server.gd")
const Wire := preload("res://network/drum_wire.gd")
const Tuning := preload("res://modes/drum/drum_tuning.gd")
const Pickups := preload("res://items/pickup_field.gd")
const STEP := 1.0 / 60.0

class TestWire extends Node:
	signal request_received(peer: int, verb: String, payload: Dictionary)
	var events := {}
	var frames := {}

	func send_event(peer: int, verb: String, data: Dictionary) -> void:
		if not events.has(peer):
			events[peer] = []
		events[peer].append([verb, data])

	func send_frame(peer: int, data: Dictionary) -> void:
		frames[peer] = data

	func last(peer: int, verb: String) -> Dictionary:
		var rows: Array = events.get(peer, [])
		for i in range(rows.size() - 1, -1, -1):
			if rows[i][0] == verb:
				return rows[i][1]
		return {}

class Lobby:
	var wire := TestWire.new()
	var server := Server.new()
	var failures := PackedStringArray()

	func _init(ready := 0, options: Dictionary = {}) -> void:
		var tuning := Tuning.new()
		tuning.ready_seconds = ready
		tuning.round_seconds = 4
		tuning.ice_seconds = 1
		server.configure(wire, tuning, {"reconnect_seconds": 1.0}.merged(options, true))

	func request(peer: int, verb: String, payload: Dictionary = {}) -> void:
		wire.request_received.emit(peer, verb, payload)

	func check(value: bool, message: String) -> void:
		if not value:
			failures.append(message)

	func tick(count: int) -> void:
		for frame in count:
			server._physics_process(STEP)

	func close() -> void:
		server._exit_tree()
		server.free()
		wire.free()


func _initialize() -> void:
	var errors := run()
	for message in errors:
		printerr(message)
	print("drum server protocol tests: ", "PASS" if errors.is_empty() else "FAIL")
	quit(0 if errors.is_empty() else 1)


static func run() -> PackedStringArray:
	var errors := PackedStringArray()
	var public := Lobby.new(1)
	_check_queue(public)
	errors.append_array(public.failures)
	public.close()
	var quick := Lobby.new(1)
	_check_quick(quick)
	errors.append_array(quick.failures)
	quick.close()
	var shorter := Lobby.new(0, {"quick_wait_seconds": 0.1})
	shorter.request(2, "quick_join")
	shorter.tick(5)
	shorter.check(shorter.wire.last(2, "match").is_empty(), "自定义快匹等候提前触发")
	shorter.tick(1)
	shorter.check(shorter.wire.last(2, "match").get("count") == 6, "服务端未读取自定义补位时间")
	errors.append_array(shorter.failures)
	shorter.close()
	var friends := Lobby.new()
	_check_rooms(friends)
	errors.append_array(friends.failures)
	friends.close()
	var departure := Lobby.new()
	_check_withdrawal(departure)
	errors.append_array(departure.failures)
	departure.close()
	for shared: Array in [[Wire.MAP_POOL_REVISION, 5], [true, 2], [null, 0]]:
		var mixed := Lobby.new()
		_check_shared_maps(mixed, shared[0], shared[1])
		errors.append_array(mixed.failures)
		mixed.close()
	return errors


static func _check_quick(lobby: Lobby) -> void:
	var wire := lobby.wire
	lobby.request(2, "quick_join")
	lobby.request(2, "quick_cancel")
	lobby.request(3, "quick_join")
	lobby.server.peer_lost(3)
	lobby.tick(30)
	lobby.check(lobby.server._games.is_empty() and lobby.server._quick_deadlines.is_empty(), "空快速队列不应独自开机器人局")
	lobby.request(4, "queue_join")
	lobby.request(5, "room_create")
	for mode: String in ["drum", "paint", "escape"]:
		var peer: int = ["drum", "paint", "escape"].find(mode) + 10
		lobby.request(peer, "quick_join", {"mode": mode})
		lobby.request(peer, "quick_join", {"mode": mode})
		lobby.check(wire.last(peer, "queued").count == 1, "重复快匹没有合并同一席位")
	lobby.tick(29)
	lobby.check(lobby.server._games.is_empty(), "半秒前有真人空位时抢先开赛")
	lobby.tick(1)
	lobby.check(lobby.server._games.size() == 3 and wire.last(4, "match").is_empty() and wire.last(5, "room").members.size() == 1,
			"三个玩法、公匹真人队列与好友房未独立")
	for peer in range(10, 13):
		var info := wire.last(peer, "match")
		lobby.check(info.quick and info.count == 6 and info.snapshot.bot_seats == PackedInt32Array([1,2,3,4,5]),
				"快赛席位和补位标识有误")
		lobby.check(info.snapshot.disconnected.is_empty(), "机器人显示为掉线")
		var game = lobby.server._games[info.id]
		lobby.check(game.sim.quick_bots[0].profile.contact_budget == 3 and game.sim.quick_bots[0].profile.error_degrees == 6.0
				and game.sim.quick_bots[1].profile.contact_budget == 2, "前两个人机档位不正确")
		for seat in info.snapshot.bot_seats:
			var bot = game.seats[seat]
			lobby.check(bot.is_bot and bot.account.is_empty() and bot.token.is_empty(), "补位席位占用账户或有重连凭据")
			lobby.check(bot.nickname in Server.Names.BOT_NAMES, "补位对手应直接显示昵称库里的名字")
	lobby.request(10, "quick_join")
	lobby.check(lobby.server._games.size() == 3, "开赛重试产生重复快速比赛")
	lobby.server.peer_lost(10)
	lobby.request(20, "reconnect", {"token": wire.last(10, "match").token})
	lobby.check(wire.last(20, "match").get("id") == wire.last(10, "match").id, "快赛倒计时重连席位变更")
	lobby.tick(300)
	for peer: int in [20, 11, 12]:
		var final := wire.last(peer, "result")
		var launches := 0
		for seat in final.snapshot.bot_seats:
			launches += int(final.snapshot.seats[seat].launches)
		lobby.check(launches > 0 and final.snapshot.bot_seats.size() == 5, "本模式的人机没有实际发射")
	for peer in range(30, 36):
		lobby.request(peer, "quick_join")
	var full := wire.last(35, "match")
	lobby.check(full.quick and full.count == 6 and full.snapshot.bot_seats.is_empty(), "六个真人未立即同局或插入机器人")
	for peer in range(30, 36):
		lobby.check(wire.last(peer, "match").id == full.id, "同一批次真人分到了不同的比赛")
	lobby.request(37, "quick_join")
	lobby.tick(30)
	var solo := wire.last(37, "match")
	lobby.request(37, "leave")
	lobby.check(not lobby.server._games.has(solo.id), "最后一名真人主动离开后空局仍运行")


static func _check_shared_maps(lobby: Lobby, capability: Variant, expected: int) -> void:
	for peer in range(10, 15):
		lobby.request(peer, "queue_join", {"map_pool": Wire.MAP_POOL_REVISION})
	# Pick a seed which draws the hexagon from six maps, or the second square from three.
	var sample := 0
	seed(sample)
	while randi() % 6 != 5:
		sample += 1
		seed(sample)
	seed(sample)
	lobby.request(15, "queue_join", {} if capability == null else {"map_pool": capability})
	var info := lobby.wire.last(15, "match")
	lobby.check(info.snapshot.layout_index == expected, "混合版本未抽取共同支持的地图")
	if expected == 5:
		lobby.tick(1)
		lobby.server.peer_lost(15)
		lobby.request(20, "reconnect", {"token": info.token, "map_pool": true})
		lobby.check(lobby.wire.last(20, "error").get("code") == "reconnect_failed", "缩小版轮廓的客户端进入了放大的场地")
		lobby.request(20, "reconnect", {"token": info.token, "map_pool": Wire.MAP_POOL_REVISION})
		lobby.check(lobby.wire.last(20, "match").get("id") == info.id, "原版本未能在本局继续比赛")


static func _check_withdrawal(lobby: Lobby) -> void:
	for peer in range(10, 16):
		lobby.request(peer, "queue_join")
	var id: String = lobby.wire.last(10, "match").id
	var game = lobby.server._games[id]
	var court = game.sim.court
	lobby.request(10, "shot", {"id": id, "seq": 1, "direction": Vector2.RIGHT, "power": 1.0, "charge": 0})
	lobby.tick(14)
	var score: int = game.sim.rules.seats[0].score
	lobby.check(score > 0, "中退前应已取得首击积分")
	var location := Vector2(550, 300)
	court.present_ball(0, location, Vector2.RIGHT * 400.0, 22.0, 0.0)
	lobby.request(10, "leave")
	lobby.check(not court.is_seat_active(0) and not court._balls[0].view.visible, "手动中退的球未离场")
	court.pickups.drops.clear()
	var drop := Pickups.Drop.new()
	drop.position = location
	drop.kind = Pickups.SPEED
	drop.expires_at = 1000.0
	court.pickups.drops.append(drop)
	lobby.tick(4)
	lobby.check(court.pickups.drops.has(drop) and court.effects_of(0).y == 0, "退场的球领取了场上道具")
	court.present_ball(1, location - Vector2(110, 0), Vector2.ZERO, 22.0, 0.0)
	lobby.request(11, "shot", {"id": id, "seq": 1, "direction": Vector2.RIGHT, "power": 1.0, "charge": 0})
	lobby.tick(12)
	lobby.check(court.position_of(1).x > location.x + 25 and court.effects_of(1).y > 0, "在场球无法穿过已离席的位置或拾取道具")
	lobby.request(12, "shot", {"id": id, "seq": 1, "direction": Vector2.UP, "power": 0.6, "charge": 0})
	var before: Vector2 = court.position_of(2)
	lobby.server.peer_lost(12)
	lobby.tick(8)
	var temporary := _row_for(lobby.wire.frames[11], 2)
	lobby.check(temporary.get("status") == "disconnected" and court.is_seat_active(2) and court.position_of(2) != before,
			"重连宽限内应保留滑行并标记掉线")
	lobby.tick(60)
	lobby.check(not court.is_seat_active(2) and not court._balls[2].view.visible, "重连超时应撤出球体")
	lobby.check(not game.sim.submit_shot(0, Vector2.RIGHT, 1.0, 0.0), "原冷却结束后中退席位仍可发射")
	lobby.tick(200)
	var last: Dictionary = lobby.wire.last(11, "result").snapshot
	lobby.check(last.last_seq == PackedInt32Array([1, 1, 1, 0, 0, 0]), "快照的各席位确认序号不对应实际输入")
	lobby.check(last.seats.size() == 6 and last.seats[0].score == score and last.seats[0].pos == location,
			"中退后席位变化或最终积分、位置继续增长")
	lobby.check(_row_for(last, 0).get("status") == "withdrawn" and _row_for(last, 2).get("status") == "withdrawn",
			"最终榜缺少主动离开或重连超时的中退标记")


static func _row_for(frame: Dictionary, seat: int) -> Dictionary:
	for row: Dictionary in frame.standings:
		if row.seat == seat:
			return row
	return {}


static func _check_queue(lobby: Lobby) -> void:
	var wire := lobby.wire
	lobby.request(2, "queue_join")
	lobby.request(2, "queue_join")
	lobby.check(wire.last(2, "queued").get("count") == 1, "重复排队占用多个名额")
	lobby.request(2, "queue_cancel")
	lobby.request(4, "queue_join")
	lobby.server.peer_lost(4)
	for peer in range(10, 16):
		lobby.request(peer, "queue_join")
	var first_id: String = wire.last(10, "match").id
	lobby.check(wire.last(2, "match").is_empty() and wire.last(4, "match").is_empty(), "取消或掉线的等待者进入比赛")
	lobby.check(wire.last(15, "match").count == 6, "公匹默认未凑足 6 人")
	lobby.server.peer_lost(12)
	lobby.check(wire.last(15, "queued").count == 5, "开赛前缺员没有重新排队")
	lobby.request(16, "queue_join")
	var started := wire.last(10, "match")
	lobby.check(started.id != first_id and wire.last(16, "match").id == started.id, "替补进场后未重新分局")
	lobby.tick(64)
	var stolen: String = started.token
	lobby.request(30, "reconnect", {"token": stolen})
	lobby.check(wire.last(30, "error").get("code") == "reconnect_failed", "在线席位被重复绑定")
	lobby.server.peer_lost(10)
	lobby.request(30, "reconnect", {"token": stolen})
	var restored := wire.last(30, "match")
	lobby.check(restored.get("id") == started.id and restored.get("seat") == started.seat and restored.get("token") != stolen, "恢复场次席位或更新凭据失败")
	lobby.request(40, "reconnect", {"token": stolen})
	lobby.check(wire.last(40, "error").get("code") == "reconnect_failed", "旧席位凭据竟能重复使用")
	var shot := {"id": started.id, "seq": 1, "direction": Vector2.RIGHT, "power": 1.0, "charge": 1.0}
	lobby.request(30, "shot", shot)
	lobby.tick(4)
	var seat: int = started.seat
	var pose: Dictionary = wire.frames[30].seats[seat]
	lobby.check(pose.launches == 1 and pose.vel.length() <= 980.0, "服务端未裁定发射或未约束未蓄力的额外初速")
	lobby.tick(50)
	lobby.request(30, "shot", shot)
	shot.seq = 2
	shot.id = first_id
	lobby.request(30, "shot", shot)
	lobby.tick(4)
	lobby.check(wire.frames[30].seats[seat].launches == 1, "重复或过期场次的发射重复生效")
	lobby.request(30, "pull_full", {"id": started.id, "seq": 2})
	lobby.tick(42)
	shot.id = started.id
	shot.direction = Vector2.DOWN
	lobby.request(30, "shot", shot)
	lobby.tick(4)
	pose = wire.frames[30].seats[seat]
	lobby.check(pose.launches == 2 and pose.vel.length() > 980.0, "服务端有效满拉未增加出射速度")
	lobby.server.peer_lost(11)
	lobby.tick(61)
	lobby.request(40, "reconnect", {"token": wire.last(11, "match").token})
	lobby.check(wire.last(40, "error").get("code") == "reconnect_failed", "重连超时后席位未释放")
	lobby.tick(150)
	var result := wire.last(30, "result")
	lobby.check(result.get("id") == started.id and result.snapshot.seats.size() == 6, "公匹未结算或结果丢席")
	lobby.check(result.snapshot.withdrawn.has(int(wire.last(11, "match").seat)), "超时中退在结果中未标记")
	lobby.server.peer_lost(30)
	lobby.request(44, "reconnect", {"token": restored.token})
	lobby.check(wire.last(44, "result") == result, "赛后重连没有恢复同一结果")
	lobby.request(44, "queue_join")
	lobby.check(wire.last(44, "queued").count == 1, "公匹结算后不能直接排下一局")


static func _check_rooms(lobby: Lobby) -> void:
	var wire := lobby.wire
	lobby.request(2, "room_create")
	var code: String = wire.last(2, "room").code
	lobby.check(wire.last(2, "room").members[0].ready, "建房后房主应直接就绪")
	lobby.request(2, "room_ready", {"ready": false})
	lobby.check(wire.last(2, "room").members[0].ready, "旧版取消准备请求不能让房主失去就绪状态")
	lobby.request(3, "room_join", {"code": "no-room"})
	lobby.check(wire.last(3, "error").code == "unknown_room", "没有拒绝无效房间码")
	for peer in range(3, 12):
		lobby.request(peer, "room_join", {"code": code})
	lobby.request(3, "room_join", {"code": code})
	lobby.request(12, "room_join", {"code": code})
	lobby.check(wire.last(3, "room").members.size() == 10 and wire.last(12, "error").code == "room_full", "10 人容量或重复进房错误")
	lobby.request(3, "room_start")
	lobby.check(wire.last(3, "error").code == "not_host", "非房主启动了比赛")
	lobby.request(2, "room_start")
	lobby.check(wire.last(2, "error").code == "not_ready", "有人未准备时比赛启动")
	var known_version: int = wire.last(2, "room").version
	for peer in range(2, 12):
		lobby.request(peer, "room_ready", {"ready": true, "version": known_version})
	lobby.request(2, "room_start")
	lobby.check(wire.last(11, "match").get("count") == 10, "已满十人的好友房不能开赛")
	lobby.tick(240)
	lobby.check(wire.last(11, "result").snapshot.seats.size() == 10, "十人好友房席位结算不完整")
	for peer in range(2, 12):
		lobby.request(peer, "room_return")
	lobby.request(2, "leave")
	lobby.check(wire.last(3, "room").host == wire.last(3, "room").self, "房主退出后管理权没有交给最早成员")
	lobby.server.peer_lost(3)
	lobby.tick(61)
	lobby.check(wire.last(4, "room").host == wire.last(4, "room").self, "房主断线超时后管理权未转移")
	for peer in range(5, 12):
		lobby.request(peer, "leave")
	lobby.request(4, "room_start")
	lobby.check(wire.last(4, "error").code == "not_enough", "单人就绪后仍应等待第二位玩家")
	lobby.request(5, "room_join", {"code": code})
	lobby.request(4, "room_start")
	lobby.check(wire.last(4, "error").code == "not_ready", "两人好友房应等待全员就绪")
	lobby.request(5, "room_ready", {"ready": true})
	lobby.request(4, "room_start")
	var first: Dictionary = wire.last(4, "match")
	lobby.check(first.count == 2 and first.code == code, "两名成员都准备后未能开局")
	lobby.request(12, "room_join", {"code": code})
	lobby.check(wire.last(12, "error").code == "room_started", "正在比赛的房间允许旁人加入")
	for peer in range(20, 26):
		lobby.request(peer, "queue_join")
	var other := wire.last(20, "match")
	lobby.tick(4)
	lobby.check(other.id != first.id and wire.frames[20].id == other.id and wire.frames[4].id == first.id, "同时运行的公匹和房间发生串场")
	lobby.tick(240)
	lobby.check(wire.last(4, "result").id == first.id and wire.last(20, "result").id == other.id, "并发房间的结算发生串场")
	lobby.request(4, "room_return")
	lobby.check(wire.last(4, "room").members[0].ready and not wire.last(4, "room").members[1].ready, "回房后仅房主就绪")
	for peer in range(4, 6):
		lobby.request(peer, "room_ready", {"ready": true})
	lobby.request(4, "room_start")
	lobby.check(wire.last(4, "match").id != first.id and wire.last(4, "match").code == code, "好友再来一局未沿用房间或未新建比赛")
	for peer in range(4, 6):
		lobby.request(peer, "leave")
	lobby.request(30, "room_join", {"code": code})
	lobby.check(wire.last(30, "error").code == "unknown_room", "所有成员离房后房间未释放")
