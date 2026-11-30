extends RefCounted
## 训练只布置起点和目标。判定来自正式球场、计分器、墨板和缩圈规则。
signal achieved
signal first_beat(rebound_target: Vector2)
signal collected(kind: StringName)
signal bumped(speed: float)

const Court := preload("res://arena/drum_court.gd")
const Match := preload("res://network/hosted_drum_match.gd")
const World := preload("res://modes/mode_world.gd")
const Tuning := preload("res://modes/drum/drum_tuning.gd")
const Paint := preload("res://modes/paint/paint_mode.gd")
const Escape := preload("res://modes/escape/escape_mode.gd")
const CENTER := Vector2(740, 420)
const STEPS := {
	&"basic": [&"shot"],
	&"drum": [&"combo", &"charge"],
	&"paint": [&"loop", &"grow"],
	&"escape": [&"retreat", &"rival"]
}
const COPY := {
	&"shot": ["敲响第一面鼓", "按住空白处，向左拖动", "跟着手套向左拉，箭头对准小鼓再松手", "好球，击中了！", "想往哪儿弹，就朝相反方向拖"],
	&"combo": ["一发敲响两面鼓", "瞄准右鼓，让反弹的小球接住左边一拍", "沿虚线向左拉满，让小球直直地撞上右鼓", "漂亮的双连击！", "同一发连续撞鼓，第二下得分更高"],
	&"charge": ["蓄满这一拍", "把箭头拉满，按住等它亮起，再松手击鼓", "向左拉出长箭头，按住半秒多，看到「蓄满了」再松手", "满蓄力，命中！", "拉满后稍等片刻，这一发会更快"],
	&"loop": ["把最后一边补上", "弹向对面的墨迹，让两端连成一圈", "沿发光线弹到另一端，围住的空地就会染色", "这一片归你了！", "墨迹一闭合，圈里的格子也算你的"],
	&"grow": ["拾取变大宝石", "让小球撞上宝石，试试更宽的笔触", "沿着亮线瞄准宝石，向相反方向拖动再松手", "一笔变宽了！", "变大期间，经过的地方能留下更宽的墨迹"],
	&"retreat": ["从圈边弹回中心", "云圈正在收紧，朝中心的光环弹一发", "小球已在圈边，向左拉再松手，回到亮圈中间", "稳稳回到安全处！", "云圈会一直收紧，留意脚下的边界"],
	&"rival": ["把陪练撞出圈", "对准圈边的陪练，向外把它弹出去", "沿发光线向左拉满，正面撞上陪练", "成功守住了云圈！", "正面碰撞能把对手推出圈，自己也要站稳"]
}
var step: StringName
var start := Vector2.ZERO
var target := Vector2.ZERO
var camera_center := CENTER
var match_state: Match
var world := World.new()
var paint: Paint
var escape: Escape
var _court: Court
var _tuning: Tuning
var _left_board_loops := 0
var _armed := false
var _rival_bumped := false
var _charged_shot := false
var _retry := false

func bind(court: Court, tuning: Tuning) -> void:
	_court = court
	_tuning = tuning
	_court.transient_drum_hit.connect(_single_hit)
	_court.seat_item_collected.connect(_pickup)
	_court.pair_bumped.connect(_bump)
	_court.seat_exited.connect(_exit)

func prepare(mode: StringName, index: int) -> void:
	clear()
	step = STEPS[mode][index]
	match_state = Match.new(_tuning, 2 if step == &"rival" else 1, 0, Engine.physics_ticks_per_second,
			"drum" if mode == &"basic" else String(mode), _court)
	match_state.drum_scored.connect(_beat)
	world.attach(_court, match_state.mode)
	# 在练习桌表面显示墨层和云层，而不是被原球场背景挡住。
	if world.layer:
		world.layer.z_index = -1
	start = CENTER + Vector2(-100, 0)
	target = CENTER + Vector2(100, 0)
	camera_center = CENTER
	_court.present_drops([])
	match step:
		&"shot", &"charge":
			_court.present_transient_drums(PackedVector2Array([target]))
		&"combo":
			target = _court.drum_positions[1]
			start = CENTER
		&"loop", &"grow":
			paint = match_state.variant_rules as Paint
			if step == &"loop":
				var bottom := Vector2.DOWN * 72
				var board := paint.board
				for edge in [[start, start + bottom], [start + bottom, target + bottom], [target + bottom, target]]:
					board.stroke(0, edge[0], edge[1], _court.ball_radius, 1)
				_left_board_loops = board.loops[0]
			else:
				_court.present_drops([[target, "grow"]])
				_court.pickups.drops[0].expires_at = _tuning.pickup_lifetime
			world.apply(paint.snapshot())
		&"retreat", &"rival":
			escape = match_state.variant_rules as Escape
			# 选取正式缩圈时间轴内可一眼读懂的瞬间。等待和瞄准时冻结这只训练钟。
			match_state.rules.tick = roundi(escape.duration * 0.90 * match_state.rules.ticks_per_second)
			var elapsed := float(match_state.rules.tick) / match_state.rules.ticks_per_second
			escape.before_step(_court, 0, elapsed, escape.duration - elapsed)
			var center := escape.center
			start = center + Vector2.LEFT * escape.radius * (0.84 if step == &"retreat" else 0.49)
			target = center
			if step == &"rival":
				target = center + Vector2.RIGHT * escape.radius * 0.69
				_court.respawn_seat(1, target, 0)
				_court.set_seat_name(1, "陪练")
				_court.set_seat_outfit(1, "milk_mouse", "basic")
			# 仅裁切云层装饰，物理边线仍取自上面的 EscapeMode。
			var frame := PackedVector2Array()
			for i in 96:
				frame.append(center + Vector2.from_angle(i * TAU / 96) * Vector2(242, escape.radius + 13.0))
			world.layer.set_outline(frame)
			world.apply(escape.snapshot())
	_court.respawn_seat(0, start, 0)
	_armed = false
	_rival_bumped = false
	_charged_shot = false
	_retry = false

func launch(direction: Vector2, power: float, charge: float) -> bool:
	_charged_shot = is_equal_approx(charge, 1.0) and is_equal_approx(power, 1.0)
	_armed = match_state.submit_shot(0, direction, power, charge)
	return _armed

func advance(delta: float) -> bool:
	# 圈外即重新练习，错误一发不会实际扣去训练者的生命。
	if escape and _armed:
		var next := _court.ball_position + _court.ball_velocity * delta
		if next.distance_to(escape.center) >= escape.radius_at(escape.elapsed + delta) - 1.0:
			return false
	match_state.advance(delta)
	if paint:
		world.apply(paint.snapshot(false))
		if _armed and step == &"loop" and paint.board.loops[0] > _left_board_loops:
			_win()
	elif escape:
		world.apply(escape.snapshot())
		if _armed and step == &"retreat" and _court.ball_position.distance_to(escape.center) < escape.radius * 0.29:
			_win()
	return not _retry

func celebrate(delta: float) -> void:
	# 让变大后的墨迹、真实回弹和击鼓动画在反馈期短暂可见。
	if paint:
		if _court.ball_position.x < target.x + 38:
			match_state.advance(delta)
			world.apply(paint.snapshot(false))
	elif escape == null:
		_court.step(delta)

func _single_hit(_seat: int, _point: Vector2) -> void:
	if step == &"shot" or (step == &"charge" and _charged_shot):
		_win()
	elif step == &"charge":
		_retry = true

func _beat(_seat: int, drum: int, combo: int, _points: int) -> void:
	if step == &"combo" and _armed:
		if combo >= 2:
			_win()
		else:
			first_beat.emit(_court.drum_positions[1 if drum == 0 else 0])

func _pickup(seat: int, kind: StringName) -> void:
	if seat == 0 and step == &"grow" and kind == &"grow" and _armed:
		collected.emit(kind)
		_win()

func _bump(_first: int, _second: int, _speed: float) -> void:
	if step == &"rival" and _armed:
		_rival_bumped = true
		bumped.emit(_speed)

func _exit(seat: int) -> void:
	if step == &"rival" and seat == 1 and _rival_bumped:
		_win()

func _win() -> void:
	if _armed:
		_armed = false
		achieved.emit()

func clear() -> void:
	world.clear()
	paint = null
	escape = null
	if match_state:
		match_state.dispose()
	match_state = null
