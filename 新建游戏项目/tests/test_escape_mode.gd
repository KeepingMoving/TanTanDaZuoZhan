extends SceneTree

const Mode := preload("res://modes/escape/escape_mode.gd")
const Court := preload("res://arena/drum_court.gd")
const Config := preload("res://modes/drum/drum_tuning.tres")
const Hosted := preload("res://network/hosted_drum_match.gd")
const STEP := 1.0 / 60.0

var errors := PackedStringArray()
var court: Court
var mode: Mode

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_ring_timeline()
	_single_crossing_and_protection()
	_simultaneous(false)
	_simultaneous(true)
	_too_large()
	_global_clear_and_time_limit()
	_escape_decisions()
	for level in 3:
		_bot_match(level)
	_release()
	for message in errors:
		printerr("FAIL: " + message)
	print("ESCAPE_ERRORS=", errors.size())
	quit(0 if errors.is_empty() else 1)

func _setup(count: int, seed_value := 523) -> void:
	_release()
	court = Court.new()
	court.configure(Config)
	court.reset_court(seed_value, count - 1)
	mode = Mode.new(Config, count)
	mode.start(court, seed_value)

func _release() -> void:
	if is_instance_valid(court):
		court.free()
	mode = null

func _tick(elapsed: float) -> void:
	mode.before_step(court, STEP, elapsed, mode.duration - elapsed)
	if not mode.finished() and elapsed < mode.duration:
		court.step(STEP)
	mode.after_step(court, STEP, elapsed, mode.duration - elapsed)

func _check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)

func _ring_timeline() -> void:
	_setup(10)
	for corner: Vector2 in [Vector2.ZERO, Vector2(mode.size.x, 0), Vector2(0, mode.size.y), mode.size]:
		_check(mode.center.distance_to(corner) <= mode.initial_radius + 0.001, "开局需要覆盖矩形场地四角")
	_check(mode.duration == 90 and mode.radius_at(STEP) < mode.initial_radius, "九十秒赛程在第一物理帧收缩")
	for seat in court.seat_count():
		_check(mode.center.distance_to(court.position_of(seat)) + court.radius_of(seat) <= mode.radius + 0.01,
				"十人开局位置需能放下所有球")
	var view := preload("res://modes/match_modes.gd").make_view("escape")
	root.add_child(view)
	var ends := [15, 29, 42, 53, 63, 72, 79, 85, 90]
	var radii := [0.76, 0.61, 0.49, 0.39, 0.30, 0.22, 0.15, 0.08, 0.0]
	var start := 0.0
	for i in ends.size():
		var end: float = ends[i]
		var target: float = radii[i] * mode.initial_radius
		mode.before_step(court, STEP, start, mode.duration - start)
		var frame := mode.snapshot()
		view.apply_state(frame)
		_check(frame.phase == "shrinking" and frame.stage == i + 1
				and is_equal_approx(frame.next_radius, target) and view._surface.get_shader_parameter("show_preview")
				and is_equal_approx(view._surface.get_shader_parameter("preview_radius"), target), "每轮开始即显示对应目标")
		_check(is_equal_approx(mode.radius_at((start + end) * 0.5), (frame.radius + target) * 0.5)
				and is_equal_approx(mode.radius_at(end), target), "实线应持续推进并准时到达之前的虚线")
		start = end
	view.free()
	_setup(3)
	_tick(42.0)
	court.respawn_seat(0, mode.center + Vector2.RIGHT * mode.radius, 0.0)
	var previous_lives := mode.lives[0]
	_tick(42.0)
	_check(mode.lives[0] == previous_lives, "球心在线上误扣")
	_tick(42.0 + STEP)
	_check(mode.lives[0] == previous_lives - 1, "静止球被收缩的实线越过时应扣命")

func _single_crossing_and_protection() -> void:
	_setup(3)
	_tick(60)
	court.respawn_seat(0, mode.center + Vector2.RIGHT * (mode.radius - 2.0), 0.0)
	court.launch_seat(0, Vector2.RIGHT, 1800.0)
	_tick(60 + STEP)
	_check(mode.lives[0] == 2 and mode.respawns[0] == 1, "高速越界没有正确复活")
	_check(court.velocity_of(0).is_zero_approx() and is_equal_approx(mode.protected_left[0], 2.0), "复活速度或保护不正确")
	var respawn := court.position_of(0)
	court.respawn_seat(1, respawn - Vector2(60, 0), 0.0)
	court.launch_seat(1, Vector2.RIGHT, 850.0)
	for tick in range(2, 8):
		_tick(60 + tick * STEP)
	_check(court.position_of(0).distance_to(respawn) < 0.05, "复活球受到对手击飞")
	for tick in range(8, 123):
		_tick(60 + tick * STEP)
	_check(mode.protected_left[0] <= 0.0, "复活保护到期后仍在")
	court.respawn_seat(0, mode.center, 0.0)
	court.respawn_seat(1, mode.center - Vector2(50, 0), 0.0)
	court.launch_seat(1, Vector2.RIGHT, 500.0)
	for tick in range(123, 127):
		_tick(60 + tick * STEP)
	_check(court.velocity_of(0).length() > 5.0, "保护到期后未恢复球球碰撞")
	court.respawn_seat(0, mode.center + Vector2.LEFT * (mode.radius - 2.0), 1.5)
	court.launch_seat(0, Vector2.LEFT, 1800)
	_tick(60 + 128 * STEP)
	_check(mode.lives[0] == 1, "受保护的自行出圈仍应扣命")

func _simultaneous(reverse: bool) -> void:
	_setup(2)
	_tick(60)
	mode.lives.fill(1)
	for seat in 2:
		var dir := Vector2.LEFT if (seat == 0) == reverse else Vector2.RIGHT
		court.respawn_seat(seat, mode.center + dir * (mode.radius - 2.0), 0.0)
		court.launch_seat(seat, dir, 1400.0 if seat == 1 else 750.0)
	_tick(60 + STEP)
	var rows := mode.standings()
	_check(mode.reason == "all_out" and rows[0].rank == 1 and rows[1].rank == 1, "末帧同步出圈应并列")
	_check(rows[0].survival == rows[1].survival and not mode.can_play(0) and not mode.can_play(1), "被淘汰者仍可出手")

func _too_large() -> void:
	_setup(2)
	# Only the large ball needs a respawn when the circle is 45 px wide in radius.
	var time := 90.0 - 45.0 * 5.0 / mode.radius_at(85.0)
	court.respawn_seat(1, mode.center, 0.0)
	court.present_ball(0, mode.center + Vector2(55, 0), Vector2.ZERO, 66, 0.0)
	_tick(time)
	_check(mode.lives[0] == 0 and mode.lives[1] == 3 and mode.reason == "last_survivor",
			"安全区仍在时应单独淘汰无处容纳的变大球")

func _global_clear_and_time_limit() -> void:
	_setup(3)
	mode.lives[0] = 2
	mode.lives[1] = 1
	mode.lives[2] = 1
	_tick(mode.duration)
	var rows := mode.standings()
	_check(mode.reason == "zone_closed" and mode.lives.count(0) == 3, "归零未清除所有剩余生命")
	_check(rows[0].seat == 0 and rows[0].rank_lives == 2 and rows[1].rank == rows[2].rank,
			"清圈应依清零前生命与同帧存活时长排序")
	_setup(3)
	mode.lives[2] = 1
	court.present_transient_drums(PackedVector2Array([mode.center]))
	_tick(90.0 - 20.0 * 5.0 / mode.radius_at(85.0))
	_check(mode.reason == "zone_closed" and mode.standings()[2].rank_lives == 1,
			"整个剩余安全区域均被实心鼓覆盖时，应按清零前的快照结算")
	_setup(3)
	mode.settings = mode.settings.duplicate()
	mode.settings.close_fraction = 1.5
	mode.lives[2] = 2
	_tick(mode.duration)
	_check(mode.reason == "time_up" and mode.lives[0] == 3 and mode.standings()[2].rank == 3,
			"计时结束仍有有效区域时应保留剩余生命")
	_setup(3)
	mode.withdraw_seat(1)
	court.withdraw_seat(1)
	_tick(1.0)
	_check(mode.survival[1] == 0.0 and not mode.can_play(1) and not mode.finished(), "退赛应停止存活计时")
	var match_tuning := Config.duplicate()
	match_tuning.ready_seconds = 0
	var hosted := Hosted.new(match_tuning, 2, 86, 60, "escape")
	hosted.withdraw(1)
	hosted.advance(STEP)
	_check(hosted.finished() and not hosted.submit_shot(0, Vector2.RIGHT, 1.0, 0.0), "提前结算后的冠军不应仍能发射")
	hosted.dispose()
	hosted = Hosted.new(match_tuning, 3, 86, 60, "escape")
	hosted.rules.tick = 90 * 60 - 1
	_check(hosted.rules.seconds_left() == 1 and not hosted.finished(), "末秒应保留最后一个物理步")
	hosted.advance(STEP)
	var final := hosted.snapshot()
	_check(final.left == 0 and final.tick == 90 * 60 and final.finished and final.mode_state.reason == "zone_closed",
			"权威端第 90 秒清圈和封盘应落在同一快照")
	hosted.dispose()
	hosted = Hosted.new(match_tuning, 3, 86, 60, "drum")
	_check(hosted.snapshot().left == 180, "切回击鼓后显示三分钟")
	hosted.dispose()

func _bot_match(level: int) -> void:
	_setup(7)
	var bots: Array = []
	var next := PackedInt32Array()
	var shots := PackedInt32Array()
	next.resize(7)
	shots.resize(7)
	var clock := [0]
	for seat in range(1, 7):
		var bot := mode.make_bot(seat, level, 523 + seat * 571, Config)
		bot.released.connect(func(direction: Vector2, power: float, charge: float) -> void:
			if clock[0] >= next[seat] and mode.can_play(seat):
				court.launch_seat(seat, direction, Config.max_speed * power * (1.0 + charge * Config.charge_bonus))
				next[seat] = clock[0] + ceili(Config.cooldown_seconds / STEP)
				shots[seat] += 1)
		bots.append(bot)
	for tick in range(1, mode.duration * 60 + 1):
		clock[0] = tick
		for i in bots.size():
			bots[i].step(STEP, court, tick >= next[i + 1] and mode.can_play(i + 1), 0, Vector2(1050, 620))
		_tick(tick * STEP)
		if mode.finished():
			break
	_check(mode.finished(), "七席逃生超时未封盘")
	for seat in range(1, 7):
		_check(shots[seat] > 0, "人机没有实际出手 难度%d 席%d" % [level, seat])
	print("escape level=%d shots=%s ended=%.2f reason=%s winner=%d" % [level, shots, mode.elapsed, mode.reason, mode.standings()[0].seat])

func _escape_decisions() -> void:
	_setup(3)
	_tick(53)
	var pos := mode.center + Vector2.RIGHT * mode.radius * 0.60
	court.present_ball(1, pos, Vector2.RIGHT * 540.0, 22.0, 0)
	court.present_transient_drums(PackedVector2Array())
	var view := Rect2(pos - Vector2(440, 280), Vector2(880, 560))
	var low := mode.make_bot(1, 0, 523, Config)
	var high := mode.make_bot(1, 2, 523, Config)
	low._plan(court, pos, view)
	high._plan(court, pos, view)
	_check(low.last_decision != "return" and high.last_decision == "return",
			"高档应预判滑出，而低档仍以当前位置观察")
	pos = mode.center + Vector2.RIGHT * (mode.radius - 8.0)
	court.present_ball(1, pos, Vector2.ZERO, 22.0, 0)
	court.present_transient_drums(PackedVector2Array([pos.lerp(mode.center, 0.5)]))
	var medium := mode.make_bot(1, 1, 523, Config)
	medium._plan(court, pos, view)
	_check(medium.last_decision == "bank", "直接回圈路线受鼓阻挡时中档应比较借鼓角度")
	court.present_transient_drums(PackedVector2Array())
	_check(not medium._target_available(court, view), "应放弃已消耗的借鼓机会")
