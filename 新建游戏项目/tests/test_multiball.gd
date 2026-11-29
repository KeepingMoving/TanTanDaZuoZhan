extends RefCounted

const Court := preload("res://arena/drum_court.gd")
const Field := preload("res://items/pickup_field.gd")
const TUNING := preload("res://modes/drum/drum_tuning.tres")
const STEP := 1.0 / 60.0


static func run() -> PackedStringArray:
	var errors := PackedStringArray()
	var court := Court.new()
	court.configure(TUNING)
	_check_impacts(court, errors)
	_check_pickups(court, errors)
	_check_seats(court, errors)
	court.free()
	return errors


static func _check_impacts(court: Court, errors: PackedStringArray) -> void:
	# Fire across the stationary bot in one step. End-point overlap would miss it.
	court.reset_court(1, 1)
	court.pickups.drops.clear()
	var bot := court.position_of(1)
	court.ball_position = bot - Vector2(95, 0)
	court.launch(Vector2.RIGHT, 12000.0)
	court.step(STEP)
	if court.velocity_of(1).x < 10000.0 or court.ball_position.x >= court.position_of(1).x:
		errors.append("球球高速相撞时穿透或未传递冲量")

	var light := _pushed_speed(court, false)
	var heavy := _pushed_speed(court, true)
	if light <= 0.0 or heavy <= 0.0 or heavy >= light * 0.8:
		errors.append("变大的机器人与普通球受同一撞击时没有呈现质量差异")

	court.reset_court(1, 1)
	court.pickups.drops.clear()
	var hits: Array[Vector2i] = []
	var human_hits: Array[int] = []
	court.seat_drum_hit.connect(func(id: int, drum: int) -> void: hits.append(Vector2i(id, drum)))
	court.drum_hit.connect(func(drum: int) -> void: human_hits.append(drum))
	court.launch_seat(1, court.position_of(1).direction_to(court.drum_positions[2]), 980.0)
	for tick in 14:
		court.step(STEP)
	if hits != [Vector2i(1, 2)] or not human_hits.is_empty():
		errors.append("机器人击鼓归属或同一贴靠去重出错")
	court.set_ice(true)
	if hits.size() != 1:
		errors.append("鼓变大时给机器人额外计分")


static func _pushed_speed(court: Court, grow: bool) -> float:
	court.reset_court(2, 1)
	court.pickups.drops.clear()
	var bot := court.position_of(1)
	if grow:
		_place(court, Field.GROW, bot)
		court.step(STEP)
	court.ball_position = bot - Vector2(court.ball_radius + court.radius_of(1) + 3.0, 0)
	court.launch(Vector2.RIGHT, 500.0)
	court.step(STEP)
	return court.velocity_of(1).x


static func _check_pickups(court: Court, errors: PackedStringArray) -> void:
	court.reset_court(2, 6)
	court.pickups.drops.clear()
	var won: Array[int] = []
	var human_items: Array[StringName] = []
	court.seat_item_collected.connect(func(id: int, _kind: StringName) -> void: won.append(id))
	court.item_collected.connect(func(kind: StringName) -> void: human_items.append(kind))
	_place(court, Field.SPEED, court.position_of(3))
	court.step(STEP)
	if won != [3] or not human_items.is_empty() or not court.pickups.drops.is_empty():
		errors.append("机器人道具重复领取、归属或玩家 HUD 隔离失败")
	if court.launch_multiplier_of(3) != TUNING.speed_launch_scale or court.launch_multiplier_of(0) != 1.0:
		errors.append("机器人加速道具错误影响了其他席位")
	# Competing for a shared drop in the same tick: arrival time wins over seat order.
	court.reset_court(3, 1)
	court.pickups.drops.clear()
	won.clear()
	var bot := court.position_of(1)
	var drop_pos := bot + Vector2(65, 0)
	court.ball_position = drop_pos + Vector2(100, 0)
	_place(court, Field.SPEED, drop_pos)
	court.launch(Vector2.LEFT, 4000.0)
	court.launch_seat(1, Vector2.RIGHT, 4000.0)
	court.step(STEP)
	if won != [1]:
		errors.append("同一帧中的道具没有判给最先接触者")

	# Two independent contacts exactly at the end of the same physics tick.
	court.reset_court(3, 1)
	court.pickups.drops.clear()
	won.clear()
	var elapsed := 0.125
	var travel: float = (120.0 - 0.5 * TUNING.floor_drag * elapsed) * elapsed
	for seat in 2:
		_place(court, Field.SPEED, court.position_of(seat) + Vector2.RIGHT * (
				travel + court.radius_of(seat) + Field.RADIUS))
		court.launch_seat(seat, Vector2.RIGHT, 120.0)
	court.step(elapsed)
	if won != [0, 1]:
		errors.append("物理步末端同时接触的两个独立道具没有在同一帧裁定")


static func _check_seats(court: Court, errors: PackedStringArray) -> void:
	court.reset_court(4, 6)
	if court.seat_count() != 7:
		errors.append("未能创建一名玩家和六名机器人")
		return
	var positions := PackedVector2Array()
	for seat in court.seat_count():
		var point := court.position_of(seat)
		if seat > 0 and absf(point.y - court.ball_position.y) < 60.0:
			errors.append("机器人出生点遮住玩家横向示范路线")
		for other in positions:
			if point.distance_to(other) < 2.0 * TUNING.ball_radius:
				errors.append("出生点发生重叠")
		positions.append(point)
		if court.mass_of(seat) != 1.0 or court.launch_multiplier_of(seat) != 1.0 or court.velocity_of(seat) != Vector2.ZERO:
			errors.append("重开后机器人道具、质量或速度残留")
	court.reset_court(4)
	if court.seat_count() != 1 or court.ball_position != positions[0]:
		errors.append("切回单人场地后仍保留机器人")


static func _place(court: Court, kind: StringName, point: Vector2) -> void:
	var drop := Field.Drop.new()
	drop.position = point
	drop.kind = kind
	drop.expires_at = 1000.0
	court.pickups.drops.append(drop)
