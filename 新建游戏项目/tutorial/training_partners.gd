extends RefCounted
## 固定陪练在自己的半场轮流出手，不争抢留给新玩家的中路目标。

const Match := preload("res://network/hosted_drum_match.gd")
const NAMES := ["七喜", "锣鼓点", "云朵邮差"]
const SKINS := ["milk_mouse", "doudou", "whale_girl"]
const TRAILS := ["stars", "basic", "fx_cbda305a4142c3a1ba75"]

var _match: Match
var _routes: Array[PackedVector2Array] = []
var _next_shot := [0.25, 0.66, 1.06]
var _outbound := [true, true, true]
var _time := 0.0
var target_stands_ready := false


func start(simulation: Match, player: String, center: Vector2, circle_radius: float) -> void:
	_match = simulation
	var roster := PackedStringArray([player])
	for name: String in NAMES:
		var display := name + "同学" if name == player else name
		roster.append(display)
	_match.set_roster(roster)
	if circle_radius > 0.0:
		# 东侧陪练留在攻防线上，另两位在北、南两侧演练回圈。
		_route(center, Vector2(0.60, 0), Vector2(0.77, 0), circle_radius)
		_route(center, Vector2(-0.47, -0.48), Vector2(0.37, -0.48), circle_radius)
		_route(center, Vector2(0.46, 0.52), Vector2(-0.40, 0.52), circle_radius)
	else:
		# 原版鼓场的两排外鼓可以实际敲击；彩墨场中同样的行进会留下墨迹。
		_route(center, Vector2(245, -225), Vector2(480, -225), 1.0)
		_route(center, Vector2(-228, 225), Vector2(-484, 225), 1.0)
		_route(center, Vector2(85, 161), Vector2(285, 161), 1.0)
	for i in _routes.size():
		var seat := i + 1
		_match.court.respawn_seat(seat, _routes[i][0], 0.0)
		_match.court.set_seat_outfit(seat, SKINS[i], TRAILS[i])


func _route(center: Vector2, from: Vector2, to: Vector2, scale: float) -> void:
	_routes.append(PackedVector2Array([center + from * scale, center + to * scale]))


func step(delta: float) -> void:
	_time += delta
	for i in _routes.size():
		var seat := i + 1
		if _time < _next_shot[i] or (seat == 1 and target_stands_ready) or not _match.can_launch(seat):
			continue
		var waypoint := _routes[i][1 if _outbound[i] else 0]
		var offset := waypoint - _match.court.position_of(seat)
		_outbound[i] = not _outbound[i]
		_next_shot[i] = _time + 1.45 + 0.16 * i
		if offset.length_squared() < 64.0:
			continue
		var drag := _match.tuning.ice_drag if _match.court.ice else _match.tuning.floor_drag
		var speed := sqrt(2.0 * drag * offset.length())
		_match.submit_shot(seat, offset.normalized(), clampf(speed / _match.tuning.max_speed, 0.1, 0.80), 0.0)
