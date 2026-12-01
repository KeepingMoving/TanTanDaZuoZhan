extends SceneTree

const Layout := preload("res://arena/arena_layout.gd")
const Court := preload("res://arena/drum_court.gd")
const Tuning := preload("res://modes/drum/drum_tuning.tres")
const Escape := preload("res://modes/escape/escape_mode.gd")
const Paint := preload("res://modes/paint/paint_mode.gd")
const Board := preload("res://modes/paint/paint_board.gd")
const Contact := preload("res://arena/sweep_contact.gd")
const Items := preload("res://items/pickup_field.gd")
const Match := preload("res://network/hosted_drum_match.gd")
var errors := PackedStringArray()

func _initialize() -> void:
	var court := Court.new()
	court.render_vfx = false
	court.configure(Tuning)
	var square_capacity := Vector3i.ZERO
	for count: int in [2, 6, 7, 10]:
		_test_star_score(count, court if count == 7 else null)
	for index in range(1, Layout.COUNT):
		_test_spawns(court, index)
		_test_rails(court, index)
		_test_growth_at_rail(court, index)
		var capacity := _test_paint(court, index)
		if index == 1:
			square_capacity = capacity
		_check(capacity.x >= square_capacity.x and capacity.y >= square_capacity.y and capacity.z >= square_capacity.z,
				"场地%d可涂格、普通球及变大球可行走范围应不低于方图" % index)
		_test_escape(court, index)
	court.free()
	for message in errors:
		printerr(message)
	print("ARENA_LAYOUT_ERRORS=", errors.size())
	quit(0 if errors.is_empty() else 1)

func _check(ok: bool, message: String) -> void:
	if not ok and not errors.has(message):
		errors.append(message)

func _test_star_score(count: int, practice_court: Court) -> void:
	var match_state := Match.new(Tuning, count, 73, 60, "drum", practice_court, Layout.STAR)
	match_state.ready_ticks = 0
	var field := match_state.court
	var center := field.court_size * 0.5
	var index := field.drum_positions.find(center)
	_check(field.drum_positions.size() == 6 and index >= 0, "星盘应有五枚外鼓和一枚中心鼓")
	for ice_phase: bool in [false, true]:
		if ice_phase:
			match_state.rules.tick = (match_state.rules.round_seconds - Tuning.ice_seconds) * 60
		match_state.advance(1.0 / 60)
		var before := match_state.rules.score
		var start := center - Vector2.RIGHT * (field.drum_radius + Tuning.ball_radius + 12.0)
		field.present_ball(0, start, Vector2.ZERO, Tuning.ball_radius, 0)
		_check(match_state.submit_shot(0, Vector2.RIGHT, 1.0, 1.0), "星盘发射未受理")
		for tick in 3:
			match_state.advance(1.0 / 60)
		var hits: Array = match_state.snapshot().hits
		var expected := Tuning.points_per_hit * (Tuning.ice_multiplier if ice_phase else 1)
		_check(field.ball_velocity.x < 0.0 and match_state.rules.score == before + expected
				and not hits.is_empty() and hits.back().drum == index, "星盘%d人中心鼓应只记一击且反弹" % count)
	match_state.dispose()

func _test_spawns(court: Court, index: int) -> void:
	court.reset_court(73, 9, index)
	if index == 4:
		# Original heart coordinates from a ten-seat match, at the height of the cusp.
		var point := Vector2(287.169006, 533.560669) * court.court_size / 1200.0
		_check(court.geometry.contains_disk(point, 66.0), "心形左半场应能容纳变大球")
	_check(court.seat_count() == 10 and court.court_size.x == court.court_size.y, "场地%d十人开局尺寸" % index)
	for i in court.drum_positions.size():
		var drum := court.drum_positions[i]
		_check(court.geometry.contains_disk(drum, 87.0), "场地%d冰鼓越界" % index)
		for j in i:
			_check(drum.distance_to(court.drum_positions[j]) > 174.0, "场地%d冰鼓重叠" % index)
	court.set_ice(true)
	for seat in 10:
		var pos := court.position_of(seat)
		_check(court.geometry.contains_disk(pos, court.radius_of(seat)), "场地%d出生越界" % index)
		for other in seat:
			_check(pos.distance_to(court.position_of(other)) >= 44.0, "场地%d出生重叠" % index)
		for drum in court.drum_positions:
			_check(pos.distance_to(drum) >= 109.0, "场地%d出生压鼓" % index)

func _test_rails(court: Court, index: int) -> void:
	court.reset_court(42, 0, index)
	court._replace_drums(PackedVector2Array())
	court.pickups.drops.clear()
	var center := court.court_size * 0.5
	# Shoot at every tip and halfway along each sloped edge at high velocity.
	# A circular sweep must catch the notch even if the segment ends back inside.
	for i in court.outline.size():
		var a := court.outline[i]
		var b := court.outline[i - 1]
		for target: Vector2 in [a, a.lerp(b, 0.47)]:
			court.ball_position = center
			court.ball_velocity = center.direction_to(target) * 48000.0
			for tick in 4:
				court.step(1.0 / 60.0)
				_check(court.geometry.contains_disk(court.ball_position, court.ball_radius - 0.02),
						"场地%d第%d段高速穿墙" % [index, i])
	var checked_corners := 0
	for tip in court.geometry.recesses:
		var edge := court.outline.find(tip)
		var inward := (court.geometry.inward[edge - 1] + court.geometry.inward[edge]).normalized()
		var start := tip + inward * 35.0
		if not court.geometry.contains_disk(start, 22.0):
			continue # A few segments at the heart's lower tip are narrower than a ball.
		checked_corners += 1
		var hit := Contact.new()
		hit.reset(1.0)
		court.geometry.sweep(hit, start, -inward * 50.0, 22.0, 0)
		_check(hit.kind == Contact.Kind.WALL and hit.normal.dot(inward) > 0.9, "场地%d凹角%d反弹" % [index, edge])
	if index == 3 or index == 4:
		_check(checked_corners > 0, "异形场地%d缺少凹口测试" % index)

func _test_paint(court: Court, index: int) -> Vector3i:
	court.reset_court(70, 9, index)
	var mode := Paint.new(Tuning, 10)
	mode.start(court, 70)
	var corner := Vector2(4, 4)
	var board := mode.board
	var area := 0.0
	for i in court.outline.size():
		area += court.outline[i - 1].cross(court.outline[i]) * 0.5
	_check(absf(area) >= 1200.0 * 1200.0, "场地%d界内面积应至少为1200方图" % index)
	var capacity := Vector3i(board.size.x * board.size.y - board.cells.count(Board.OBSTACLE), 0, 0)
	for y in board.size.y:
		for x in board.size.x:
			var cell_center := (Vector2(x, y) + Vector2.ONE * 0.5) * board.cell_size
			if court.geometry.contains_disk(cell_center, Tuning.ball_radius):
				capacity.y += 1
			if court.geometry.contains_disk(cell_center, Tuning.ball_radius * Tuning.grow_size_scale):
				capacity.z += 1
	print("map=%d area=%d paintable=%d normal_ball=%d grown_ball=%d" % [index, roundi(absf(area)), capacity.x, capacity.y, capacity.z])
	board.stroke(0, corner, corner + Vector2(50, 28), 50, 1)
	if index >= 3:
		_check(board.value_at(corner) == Board.OBSTACLE and board.scores[0] == 0, "场地%d外部不得着色计分" % index)
	else:
		_check(board.scores[0] > 0, "方形场地可在角落着色")
	var center := court.court_size * 0.5
	var half_side := 16.0 * board.cell_size
	var corners := PackedVector2Array([center + Vector2(-1, -1) * half_side, center + Vector2(1, -1) * half_side,
			center + Vector2(1, 1) * half_side, center + Vector2(-1, 1) * half_side])
	for i in 4:
		board.stroke(1, corners[i - 1], corners[i], board.cell_size * 0.8, 1)
	_check(board.loops[1] > 0 and board.value_at(center) & Board.OWNER == 2 and board.held[1] >= 32 * 32,
			"场地%d内部应能闭环围住至少1024格" % index)
	court.motion_segment.disconnect(mode._on_segment)
	return capacity

func _test_growth_at_rail(court: Court, index: int) -> void:
	court.reset_court(19, 0, index)
	court._replace_drums(PackedVector2Array())
	court.pickups.drops.clear()
	for i in court.outline.size():
		var wall := court.outline[i].lerp(court.outline[(i + 1) % court.outline.size()], 0.5)
		var normal := court.geometry.inward[i]
		var close := wall + normal * 32.0
		var clear := wall + normal * 112.0
		if not court.geometry.contains_disk(close, 22.0) or not court.geometry.contains_disk(clear, 66.0):
			continue
		var gem := Items.Drop.new()
		gem.kind = Items.GROW
		gem.expires_at = 10.0
		gem.position = close
		court.pickups.drops.append(gem)
		court.ball_position = close
		court.step(1.0 / 60.0)
		_check(court.ball_radius == 22.0 and court.pickups.drops.size() == 1, "场地%d贴边禁止穿墙变大" % index)
		court.ball_position = clear
		gem.position = clear
		court.step(1.0 / 60.0)
		_check(court.ball_radius == 66.0 and court.pickups.drops.is_empty(), "场地%d回到空位后可以变大" % index)
		court.ball_velocity = -normal * 9800.0
		court.step(1.0 / 60.0)
		_check(court.geometry.contains_disk(court.ball_position, 65.98) and court.ball_velocity.dot(normal) > 0.0,
				"场地%d大球按扩大后半径反弹" % index)
		return
	_check(false, "场地%d缺少可测的真实边缘" % index)

func _test_escape(court: Court, index: int) -> void:
	court.reset_court(593, 9, index)
	var mode := Escape.new(Tuning, 10)
	mode.start(court, 593)
	var farthest := 0.0
	for vertex in court.outline:
		farthest = maxf(farthest, mode.center.distance_to(vertex))
	_check(is_equal_approx(farthest, mode.initial_radius) and mode.radius_at(1.0 / 60.0) < farthest,
			"场地%d云圈应由真实最远边界开始收缩" % index)
	for seat in 10:
		var point := court.find_respawn(seat, mode.center, mode.initial_radius * 0.60)
		_check(point.is_finite() and court.geometry.contains_disk(point, court.radius_of(seat))
				and point.distance_to(mode.center) + court.radius_of(seat) <= mode.initial_radius * 0.60 + 0.001,
				"场地%d圈内复活" % index)
	for n in 12:
		court._spawn_drum()
		court.distribute_online_pickups(n)
		for drum in court.drum_positions:
			_check(court.geometry.contains_disk(drum, court.drum_radius), "场地%d一次性鼓越界" % index)
		for drop in court.pickups.drops:
			_check(court.geometry.contains_disk(drop.position, court.pickups.RADIUS), "场地%d道具越界" % index)
	court.seat_exited.disconnect(mode._on_crossing)
