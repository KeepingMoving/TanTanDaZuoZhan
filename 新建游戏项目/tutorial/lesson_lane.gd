extends RefCounted
## 训练只布置起点和目标。判定来自正式球场、计分器、墨板和缩圈规则。
signal achieved
signal rebound_scored(rebound_target: Vector2, combo: int, points: int)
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
	&"drum": [&"combo", &"charge", &"score_chain", &"finale"],
	&"paint": [&"loop", &"grow"],
	&"escape": [&"retreat", &"rival"]
}
const COPY := {
	&"shot": ["敲响第一面鼓", "向左拖，松手撞鼓", "照着手套拉，让箭头指向鼓", "第一拍！"],
	&"combo": ["一发双响", "对准右鼓，借回弹敲左鼓", "沿光线拉满，一发连敲两面", "漂亮的双连击！共%d分"],
	&"charge": ["蓄满这一拍", "拉满后按住，亮起再松手", "按住，等蓄力环亮满", "满蓄力，命中！"],
	&"score_chain": ["连击加分", "拉满，借回弹打一发三连", "瞄准鼓心，连击越多分越高", "三连！%d+%d+%d=%d分"],
	&"finale": ["狂欢时刻", "最后%d秒，鼓变大、地变滑", "滑向大鼓，击鼓得分×%d", "狂欢×%d！这一拍%d分"],
	&"loop": ["把墨线合上", "接回对面的墨迹", "照着光线，把墨迹连起来", "这一片归你了！"],
	&"grow": ["拾取变大宝石", "弹向发光的宝石", "箭头指向宝石，松手", "一笔变宽了！"],
	&"retreat": ["守住圈内", "从圈边弹回亮环", "对准圈心的光，松手", "回到安全处！"],
	&"rival": ["把陪练撞出圈", "正面撞向圈边的七喜", "瞄准亮环，把陪练推出去", "守住了！"]
}
const Partners := preload("res://tutorial/training_partners.gd")
const MATCH_SEED := 20261130
const WARMUP_SECONDS := 30

var player_name := "我"
var step: StringName
var start := Vector2.ZERO
var target := Vector2.ZERO
var camera_center := CENTER
var match_state: Match
var world := World.new()
var paint: Paint
var escape: Escape
var _partners: Partners
var _court: Court
var _tuning: Tuning
var _mode: StringName
var _left_board_loops := 0
var _armed := false
var _won := false
var _rival_bumped := false
var _charged_shot := false
var _retry := false
var _demo_clock := 0.0
var _last_drum := -1
var _hit_time := 0.0
var _shot_awards: Array[int] = []


func bind(court: Court, tuning: Tuning) -> void:
	_court = court
	_tuning = tuning
	_court.seat_item_collected.connect(_pickup)
	_court.pair_bumped.connect(_bump)
	_court.seat_exited.connect(_exit)


func prepare(mode: StringName, index: int) -> void:
	var next_step: StringName = STEPS[mode][index]
	if match_state != null and step == next_step:
		retry()
		return
	var entering := match_state == null
	if entering:
		_open_match(mode)
	step = next_step
	start = CENTER - Vector2(100, 0) if entering else _court.ball_position
	target = CENTER + Vector2(100, 0)
	match step:
		&"shot", &"combo", &"charge":
			if entering:
				start = CENTER
			target = _court.drum_positions[1]
			if start.distance_to(target) < _court.ball_radius + _court.drum_radius + 35:
				target = _court.drum_positions[0]
		&"score_chain", &"finale":
			# 扩鼓前回到双鼓中线，避免新半径压住球；两个练习可从同一角度比较。
			start = CENTER
			target = _court.drum_positions[1]
			if step == &"finale":
				match_state.rules.round_seconds = _finale_round_seconds()
				_court.set_ice(match_state.rules.is_ice())
		&"loop":
			var down := Vector2.DOWN * 96
			var board := paint.board
			for edge in [[start, start + down], [start + down, target + down], [target + down, target]]:
				board.stroke(0, edge[0], edge[1], _court.ball_radius, 1)
			_left_board_loops = board.loops[0]
			world.apply(paint.snapshot())
		&"grow":
			target = start + Vector2(175, 0)
			_place_gem()
		&"retreat":
			start = escape.center + Vector2.LEFT * escape.radius * 0.84
			target = escape.center
		&"rival":
			if entering:
				start = escape.center - Vector2.RIGHT * escape.radius * 0.26
			_partners.target_stands_ready = true
			target = _court.position_of(1)
			_court.respawn_seat(1, target, 0.0)
	_reset_shot()
	_court.respawn_seat(0, start, 0.0)


func _open_match(mode: StringName) -> void:
	_mode = mode
	match_state = Match.new(_tuning, Partners.NAMES.size() + 1, MATCH_SEED, Engine.physics_ticks_per_second,
			"drum" if mode == &"basic" else String(mode), _court, 0)
	match_state.automatic_spawns = false
	match_state.drum_scored.connect(_beat)
	world.attach(_court, match_state.mode)
	_court.present_drops([])
	paint = match_state.variant_rules as Paint
	escape = match_state.variant_rules as Escape
	if paint:
		_court.present_transient_drums(PackedVector2Array([Vector2(260, 645), Vector2(1225, 195)]))
		world.apply(paint.snapshot())
	if escape:
		_demo_clock = escape.duration * 0.68
		escape.before_step(_court, 0.0, _demo_clock, escape.duration - _demo_clock)
		_court.present_transient_drums(PackedVector2Array())
		world.apply(escape.snapshot())
	_partners = Partners.new()
	_partners.start(match_state, player_name, CENTER, escape.radius if escape else 0.0)
	_court.set_viewer(0)


func _place_gem() -> void:
	_court.present_drops([[target, "grow"]])


func retry() -> void:
	# 只回到这一发的起点。场次、计分、墨迹和三个陪练的动作继续保留。
	_court.respawn_seat(0, start, 0.0)
	if step == &"grow":
		_place_gem()
	elif step == &"rival":
		_court.respawn_seat(1, target, 0.0)
	_reset_shot()


func _reset_shot() -> void:
	match_state.rules.seats[0].next_launch_tick = match_state.rules.tick
	_armed = false
	_won = false
	_rival_bumped = false
	_charged_shot = false
	_retry = false
	_last_drum = -1
	_hit_time = 0.0
	_shot_awards.clear()


func idle_hint(assisted: bool) -> String:
	var text: String = COPY[step][2 if assisted else 1]
	if step == &"finale":
		return text % (_tuning.ice_multiplier if assisted else _tuning.ice_seconds)
	return text


func success_hint() -> String:
	var text: String = COPY[step][3]
	match step:
		&"combo":
			return text % (_shot_awards[0] + _shot_awards[1])
		&"score_chain":
			var total := _shot_awards[0] + _shot_awards[1] + _shot_awards[2]
			return text % [_shot_awards[0], _shot_awards[1], _shot_awards[2], total]
		&"finale":
			return text % [_tuning.ice_multiplier, _shot_awards.back()]
	return text


func _finale_round_seconds() -> int:
	var rules := match_state.rules
	return floori(float(rules.tick) / rules.ticks_per_second) + _tuning.ice_seconds


func launch(direction: Vector2, power: float, charge: float) -> bool:
	if _armed or _won:
		return false
	_charged_shot = is_equal_approx(charge, 1.0) and is_equal_approx(power, 1.0)
	_armed = match_state.submit_shot(0, direction, power, charge)
	return _armed


func _tick(delta: float) -> void:
	var rate := match_state.rules.ticks_per_second
	# 学员可以停下来观察。练习钟一直保有充足时间，发射冷却与陪练仍按真实物理步运转。
	match_state.rules.round_seconds = _finale_round_seconds() if step == &"finale" else ceili(float(match_state.rules.tick) / rate) + 120
	var mode_time := -1.0
	if escape:
		_demo_clock = minf(_demo_clock + delta, escape.duration * 0.71)
		mode_time = _demo_clock
	match_state.advance(delta, _partners.step, mode_time)
	if paint:
		if not world.apply(paint.snapshot(false)):
			world.apply(paint.snapshot())
	elif escape:
		world.apply(escape.snapshot())


func idle_step(delta: float) -> void:
	_tick(delta)


func advance(delta: float) -> bool:
	if escape and _armed:
		# 在扣命边线前拦下新手错误的这一次发射；陪练冲出圈仍由正式规则裁决。
		var next := _court.ball_position + _court.ball_velocity * delta
		if next.distance_to(escape.center) >= escape.radius_at(_demo_clock) - 1.0:
			return false
	_tick(delta)
	if _armed and step == &"loop" and paint.board.loops[0] > _left_board_loops:
		_win()
	elif _armed and step == &"retreat" and _court.ball_position.distance_to(escape.center) < escape.radius * 0.29:
		_win()
	return not _retry


func celebrate(delta: float) -> void:
	_hit_time += delta
	# 在练习检查点收住玩家，陪练、墨迹和音效始终继续。序章直接带着击鼓的余速开打。
	if _mode != &"basic" and _hit_time >= 0.1:
		_court.ball_velocity = Vector2.ZERO
	_tick(delta)


func _beat(seat: int, drum: int, combo: int, points: int) -> void:
	_court.show_hit(drum, combo, points)
	if seat != 0 or not _armed:
		return
	match step:
		&"shot", &"charge", &"finale":
			if not _court.drum_positions[drum].is_equal_approx(target):
				return
			if step == &"finale" and match_state.rules.is_ice():
				_shot_awards.append(points)
				_win()
			elif step == &"shot" or (step == &"charge" and _charged_shot):
				_win()
			else:
				_retry = true
		&"combo", &"score_chain":
			_shot_awards.append(points)
			if step == &"combo" and combo == 2 and _shot_awards.size() == 2 and _last_drum != drum:
				_win()
			elif step == &"score_chain" and combo == 3 and _shot_awards.size() == 3:
				_win()
			elif step == &"combo" and combo >= 2:
				_retry = true
			else:
				_last_drum = drum
				rebound_scored.emit(_court.drum_positions[1 if drum == 0 else 0], combo, points)


func _pickup(seat: int, kind: StringName) -> void:
	if seat == 0 and step == &"grow" and kind == &"grow" and _armed:
		collected.emit(kind)
		_win()


func _bump(first: int, second: int, speed: float) -> void:
	if step == &"rival" and _armed and first == 0 and second == 1:
		_rival_bumped = true
		bumped.emit(speed)


func _exit(seat: int) -> void:
	if step == &"rival" and seat == 1 and _rival_bumped:
		_win()


func _win() -> void:
	if _armed:
		_won = true
		_armed = false
		achieved.emit()


func take_match_for_play() -> Match:
	if _mode != &"basic" or not _won or match_state == null:
		return null
	var continuing := match_state
	_disconnect_court()
	match_state = null
	_partners = null
	continuing.automatic_spawns = true
	continuing.rules.round_seconds = floori(float(continuing.rules.tick) / continuing.rules.ticks_per_second) + WARMUP_SECONDS
	continuing.tuning.ice_seconds = mini(5, continuing.tuning.ice_seconds)
	return continuing


func _disconnect_court() -> void:
	if match_state and match_state.drum_scored.is_connected(_beat):
		match_state.drum_scored.disconnect(_beat)
	if not is_instance_valid(_court):
		return
	if _court.seat_item_collected.is_connected(_pickup):
		_court.seat_item_collected.disconnect(_pickup)
		_court.pair_bumped.disconnect(_bump)
		_court.seat_exited.disconnect(_exit)


func clear() -> void:
	_disconnect_court()
	world.clear()
	if match_state:
		match_state.dispose()
	match_state = null
	_partners = null
	paint = null
	escape = null
