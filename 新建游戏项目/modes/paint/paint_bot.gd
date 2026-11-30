extends "res://bots/drum_bot.gd"
## Uses the same reaction delay, physical pull duration, angle error and launcher as drum practice.
const PaintBoard := preload("res://modes/paint/paint_board.gd")

var mode: RefCounted
var _route := PackedVector2Array()
var _anchor := Vector2.ZERO
var _tries := 0
var _rival_leads := PackedVector2Array()

func step(delta: float, court: Object, can_launch: bool, _combo: int, visible_size: Vector2) -> void:
	super.step(delta, court, can_launch, 0, visible_size)

func _observe(court: Object, visible_size: Vector2) -> Observation:
	var scene := super._observe(court, visible_size)
	_rival_leads.clear()
	if profile.contact_budget == 3:
		for id in court.seat_count():
			if id != _seat and court.is_seat_active(id) and scene.view.has_point(court.position_of(id)):
				_rival_leads.append(Vector2(court.position_of(id)) + Vector2(court.velocity_of(id)) * 0.35)
	return scene

func _choose_shot(scene: Observation) -> void:
	var level := profile.contact_budget
	var target: Vector2
	if level == 1:
		target = _nearby_ground(scene)
	else:
		var tolerance := scene.own_radius + 35.0
		if not _route.is_empty() and scene.origin.distance_to(_route[0]) <= tolerance:
			_route.remove_at(0)
			_tries = 0
		if not _route.is_empty() and (not scene.view.has_point(_route[0]) or _tries >= 3):
			_route.clear()
		if _route.size() < 4 and not _route.is_empty() and scene.view.has_point(_anchor):
			if mode.board.value_at(_anchor) & (PaintBoard.OWNER | PaintBoard.TRAIL) != (_seat + 1 | PaintBoard.TRAIL):
				_route.clear()
		if _route.is_empty():
			_choose_loop(scene)
			_tries = 0
		target = _nearby_ground(scene) if _route.is_empty() else _route[0]
		_tries += 1
	_aim_at = target
	_item_target = Vector2.INF
	var needed := sqrt(2.0 * scene.drag * scene.origin.distance_to(target))
	_power = clampf(needed / (float(_config.max_speed) * scene.launch_scale), 0.12, 1.0)
	_charge_goal = 0.0
	_error = deg_to_rad(profile.error_degrees) * _random.randf_range(-1.0, 1.0)

func _nearby_ground(scene: Observation) -> Vector2:
	var best := -INF
	var target := scene.bounds.get_center()
	var initial := _random.randf_range(-PI, PI)
	for i in 7:
		var dir := Vector2.from_angle(initial + TAU * i / 7.0)
		var point := scene.origin + dir * _random.randf_range(125.0, 230.0)
		if not scene.view.has_point(point) or not scene.can_travel(scene.origin, point):
			continue
		var value := _ground_value(point) + 0.5 * _ground_value(scene.origin.lerp(point, 0.5))
		if value > best:
			best = value
			target = point
	return target

func _choose_loop(scene: Observation) -> void:
	var best := -INF
	var initial := _random.randf_range(-PI, PI)
	var expert := profile.contact_budget >= 3
	var choices := 10 if expert else 4
	for i in choices:
		var a := Vector2.from_angle(initial + TAU * i / choices) * _random.randf_range(110.0, 220.0)
		var b := a.orthogonal() * _random.randf_range(0.72, 1.08)
		var vertex := scene.origin + a + b
		if not scene.bounds.has_point(vertex) or not scene.view.has_point(vertex):
			continue
		var next := PackedVector2Array([scene.origin + a, vertex, scene.origin + b, scene.origin])
		if not scene.can_travel(scene.origin, next[0]) or not scene.can_travel(next[0], vertex):
			continue
		if not scene.can_travel(vertex, next[2]) or not scene.can_travel(next[2], scene.origin):
			continue
		if not scene.view.has_point(next[0]) or not scene.view.has_point(next[2]):
			continue
		var value := _ground_value(vertex) + _ground_value(next[0]) + _ground_value(next[2])
		if expert:
			# Sample all quadrants, estimate the capturable area, and check the next leg for interception.
			for u: float in [0.25, 0.75]:
				for v: float in [0.25, 0.75]:
					value += _ground_value(scene.origin + u * a + v * b)
			value *= a.length() * b.length() / 30000.0
			for rival in _rival_leads:
				if Geometry2D.get_closest_point_to_segment(rival, scene.origin, next[0]).distance_to(rival) < 80.0:
					value -= 6.0
		if value > best:
			best = value
			_route = next
			_anchor = scene.origin
	# Once this neighbourhood is owned, make an exploratory stroke before planning another circuit.
	if best <= 0.0:
		_route.clear()

func _ground_value(point: Vector2) -> float:
	var tile: int = mode.board.value_at(point)
	if tile & PaintBoard.OBSTACLE or (tile & PaintBoard.OWNER) == _seat + 1:
		return 0.0
	if profile.contact_budget == 3 and (tile & PaintBoard.OWNER) != 0:
		return float(mode.award) + (2.0 if tile & PaintBoard.DOUBLE else 1.0)
	return float(mode.award)
