extends SceneTree

const Court := preload("res://arena/drum_court.gd")
const Config := preload("res://modes/drum/drum_tuning.tres")
const Space := preload("res://arena/respawn_space.gd")
const Items := preload("res://items/pickup_field.gd")
const ModeWorld := preload("res://modes/mode_world.gd")
const DT := 1.0 / 60.0
var errors := PackedStringArray()

func _initialize() -> void:
	var court := Court.new()
	court.configure(Config)
	_test_court_themes(court)
	_test_schedule(court)
	_test_shared_bounce(court)
	_test_zone(court)
	_test_protection(court)
	_test_shield_at_wall(court)
	_test_teleport_and_restart(court)
	_test_small_zone_items()
	_test_out_and_back(court)
	_test_respawn()
	court.free()
	for message in errors:
		printerr(message)
	print("SHARED_COURT_ERRORS=", errors.size())
	quit(0 if errors.is_empty() else 1)

func _check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)

func _test_court_themes(court: Court) -> void:
	var world := ModeWorld.new()
	for id: String in ["paint", "escape", "drum"]:
		world.attach(court, id)
		_check(court._surface.mode == id and court._drums[0]._face == court._drums[0].FACES[id],
				"切换模式应同时更换画面地板与现有鼓")
		court.start_transient_drums(17)
		_check(court._drums[0]._face == court._drums[0].FACES[id], "新刷出的鼓应使用当前模式外观")
	world.clear()
	court.set_ice(true)
	_check(court._surface.ice and court._drums[0]._face == court._drums[0].FROST, "冰面与鼓应在同一步切换")
	world.attach(court, "paint")
	world.clear()
	court.reset_court(17)
	_check(court._surface.mode == "drum" and not court._surface.ice and court._drums[0]._face == court._drums[0].FACES.drum,
			"重开应恢复普通击鼓地面和鼓皮")

func _test_schedule(court: Court) -> void:
	court.reset_court(17, 6)
	court.start_transient_drums(17)
	var first := court.drum_positions.duplicate()
	_check(first.size() == 3, "开场应有三面一次性鼓")
	court.start_transient_drums(17)
	_check(first == court.drum_positions, "相同种子和席位应复现相同鼓位")
	for tick in 720:
		court.step(DT)
		if tick == 238:
			_check(court.drum_positions.size() == 3, "第四面鼓过早刷新")
		if tick == 239:
			_check(court.drum_positions.size() == 4, "第4秒应补充一面鼓")
	_check(court.drum_positions.size() == 5, "一次性鼓应限制为5面")
	_check(court.pickups.drops.size() >= 2, "一次性鼓模式应整局刷新道具")
	court.reset_court(17, 1)
	_check(court.drum_positions.size() == 8 and court.drum_positions[0] == Vector2(548, 420), "切回击鼓应恢复原固定鼓阵")

func _test_shared_bounce(court: Court) -> void:
	court.start_transient_drums(1)
	court.pickups.drops.clear()
	var center := Vector2(700, 400)
	court.present_transient_drums(PackedVector2Array([center]))
	court.respawn_seat(0, center - Vector2(100, 0), 0)
	court.respawn_seat(1, center + Vector2(100, 0), 0)
	var winners: Array[int] = []
	court.transient_drum_hit.connect(func(seat: int, _p: Vector2): winners.append(seat))
	var path := PackedVector2Array()
	court.motion_segment.connect(func(seat: int, start: Vector2, end: Vector2, _r: float):
		if seat == 0:
			path.append(start)
			path.append(end))
	court.launch_seat(0, Vector2.RIGHT, 1000)
	court.launch_seat(1, Vector2.LEFT, 1000)
	court.step(0.09)
	_check(winners == [0] and court.drum_positions.is_empty(), "同刻争夺应只让最低席位得到一次反弹")
	_check(court.velocity_of(0).x < 0 and court.velocity_of(1).x < 0, "另一席未撞到已消耗的鼓")
	_check(path.size() == 4 and path[1].x > path[0].x and path[3].x < path[2].x, "反弹路径应有两段且方向相反")

func _test_zone(court: Court) -> void:
	court.reset_court(5, 1)
	var center := Vector2(740, 420)
	court.set_exit_circle(center, 100)
	court.start_transient_drums(5)
	court.present_transient_drums(PackedVector2Array())
	court.pickups.drops.clear()
	court.respawn_seat(0, center + Vector2(100, 0), 0)
	court.respawn_seat(1, center - Vector2(100, 0), 0)
	var exits: Array[int] = []
	court.seat_exited.connect(func(seat: int): exits.append(seat))
	court.step(DT)
	_check(exits.is_empty(), "球心贴线停住仍安全")
	var drop := Items.Drop.new()
	drop.position = center + Vector2(165, 0)
	drop.kind = Items.SPEED
	drop.expires_at = 20.0
	court.pickups.drops.append(drop)
	court.launch_seat(0, Vector2.RIGHT, 3500)
	court.launch_seat(1, Vector2.LEFT, 3500)
	court.step(DT)
	_check(exits == [0, 1], "同帧两球越界必须都记录")
	_check(court.pickups.drops.size() == 1 and court.velocity_of(0) == Vector2.ZERO
			and court.position_of(0).distance_to(center) <= 100.001, "已出圈者在同一帧仍移动或拾取")
	court.step(DT)
	_check(exits == [0, 1], "等待复活时重复扣命")
	court.respawn_seat(1, center + Vector2(88, 0), 2)
	court.set_exit_circle(center, 80)
	court.step(DT)
	_check(exits == [0, 1, 1], "缩圈扫过静止保护球也应记录出圈")

func _test_protection(court: Court) -> void:
	court.reset_court(1, 1)
	court.start_transient_drums(6)
	court.present_transient_drums(PackedVector2Array())
	court.pickups.drops.clear()
	var center := Vector2(740, 420)
	court.respawn_seat(0, center, 2.0)
	court.respawn_seat(1, center + Vector2(47, 0), 0)
	court.launch_seat(1, Vector2.LEFT, 1000)
	court.step(DT)
	_check(court.velocity_of(0) == Vector2.ZERO and court.velocity_of(1).x > 0.0, "保护内他人的撞击不应击飞本人")
	court.respawn_seat(1, Vector2(350, 360), 0)
	for i in 119:
		court.step(DT)
	_check(court.protection_of(0) == 0.0, "2秒保护期应按物理时钟结束")
	court.respawn_seat(1, center + Vector2(47, 0), 0)
	court.launch_seat(1, Vector2.LEFT, 1000)
	court.step(DT)
	_check(court.velocity_of(0).x < -100.0, "保护到期后应恢复普通冲量")

func _test_respawn() -> void:
	var board := Vector2(500, 500)
	var center := Vector2(250, 250)
	var obstacles: Array[Vector3] = [Vector3(240, 250, 108)]
	var others: Array[Vector3] = []
	# Only a thin crescent is left near the east edge, beyond all sampled rings.
	var spot := Space.choose(board, 10, center, 110, obstacles, others, 0, 1)
	_check(spot.is_finite() and spot.distance_to(center) <= 100.001 and spot.distance_to(Vector2(240, 250)) >= 107.999,
			"若几何上尚有空间则应找到剩余新月形复活区")
	others.append(Vector3(250, 250, 80))
	obstacles.clear()
	spot = Space.choose(board, 22, center, 22, obstacles, others, 0, 1)
	_check(spot == center, "单个暂时占位的对手不能证明安全区无处复活")
	_check(not Space.choose(board, 66, center, 60, obstacles, others, 0, 1).is_finite(), "安全圈小于变大球时应返回无可用点")

func _test_shield_at_wall(court: Court) -> void:
	court.reset_court(3, 2)
	court.start_transient_drums(3)
	court.present_transient_drums(PackedVector2Array())
	court.pickups.drops.clear()
	var wall_x := court.court_size.x - court.ball_radius
	court.respawn_seat(0, Vector2(wall_x - 2.0 * court.ball_radius, 300), 2.0)
	court.respawn_seat(1, Vector2(wall_x, 300), 0.0)
	court.respawn_seat(2, Vector2(300, 300), 0.0)
	court.launch_seat(0, Vector2.RIGHT, 500)
	court.launch_seat(2, Vector2.DOWN, 500)
	court.step(DT)
	_check(court.position_of(2).y > 307.0, "保护球把对手挤向墙面时，不应因零时长碰撞阻塞整个场地")

func _test_teleport_and_restart(court: Court) -> void:
	court.reset_court(42, 1)
	court.start_transient_drums(42)
	court.present_transient_drums(PackedVector2Array())
	court.pickups.drops.clear()
	var drop := Items.Drop.new()
	drop.position = court.ball_position
	drop.kind = Items.GROW
	drop.expires_at = 30
	court.pickups.drops.append(drop)
	court.step(DT)
	var size_before := court.ball_radius
	var effects_before := court.effects_of(0)
	var events: Array[int] = []
	court.motion_segment.connect(func(id: int, _a: Vector2, _b: Vector2, _r: float): events.append(id))
	court.launch(Vector2.RIGHT, 900)
	court.respawn_seat(0, Vector2(400, 300), 2.0)
	court.step(DT)
	_check(events.is_empty() and court.ball_position == Vector2(400, 300) and court.ball_velocity == Vector2.ZERO, "瞬移不能留下跨图移动段或残留旧速度")
	_check(size_before == Config.ball_radius * Config.grow_size_scale and court.ball_radius == size_before and
			court.effects_of(0).x < effects_before.x and court.effects_of(0).x > 0, "复活应保留变大效果并继续原倒计时")
	court.set_seat_colors(PackedColorArray([Color.RED, Color.BLUE]))
	court.withdraw_seat(1)
	court.reset_court(1, 1)
	_check(court.is_seat_active(1) and court.protection_of(0) == 0.0 and
			court.ball_radius == Config.ball_radius and court.effects_of(0) == Vector2.ZERO, "开新局时每个席位应清除上一局状态")

func _test_small_zone_items() -> void:
	var rules := Config.duplicate()
	rules.transient_drum_capacity = 0
	var court := Court.new()
	court.configure(rules)
	var center := court.ball_position
	court.set_exit_circle(center, 100.0)
	court.start_transient_drums(5)
	_check(court.pickups.drops.size() == 1, "常规投放偏移超出小圈时应尝试圈内其他位置")
	court.pickups.drops.clear()
	for tick in 480:
		court.step(DT)
	_check(court.pickups.drops.size() == 1 and court.pickups.drops[0].position.distance_to(center)
			+ Items.RADIUS <= 100.001, "缩圈后仍应能在合适的安全位置刷新整颗道具")
	court.free()

func _test_out_and_back(court: Court) -> void:
	court.reset_court(5)
	court.start_transient_drums(5)
	var center := Vector2(450, 380)
	court.set_exit_circle(center, 100.0)
	court.present_transient_drums(PackedVector2Array([center + Vector2(165, 0)]))
	court.pickups.drops.clear()
	court.respawn_seat(0, center + Vector2(55, 0), 0.0)
	var exits: Array[int] = []
	court.seat_exited.connect(func(seat: int): exits.append(seat))
	court.launch(Vector2.RIGHT, 4000)
	court.step(0.06)
	_check(exits == [0] and court.drum_positions.size() == 1,
			"高速出圈后本可能撞鼓反弹回圈，必须在实际第一次越线处停下")
