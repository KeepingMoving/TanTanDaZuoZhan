extends Node2D
## 挂到球场上，position 是示范起点，target 是相同坐标系中的目标偏移。
const HAND := preload("res://tutorial/guide_hand.webp")
const LessonStyle := preload("res://tutorial/lesson_style.gd")
enum Display { DEMO, FLIGHT, HIT }

@export var style: LessonStyle = preload("res://tutorial/lesson_style.tres")
var mode: StringName = &"basic"
var objective: StringName = &"shot"
var target := Vector2(200, 0)
var dragging := false
var assisted := false
var goal_radius := 43.0
var _display := Display.DEMO
var _time := 0.0

func show_demo() -> void:
	_display = Display.DEMO
	dragging = false
	_time = 0
	set_process(true)
	queue_redraw()

func show_flight() -> void:
	_display = Display.FLIGHT
	_time = 0
	queue_redraw()

func show_hit() -> void:
	_display = Display.HIT
	_time = 0
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	_time += delta
	queue_redraw()
	if _display == Display.HIT and _time >= 0.83:
		set_process(false)

func _draw() -> void:
	var glow := style.glow_for(mode)
	# 镜头用整场视野时，保留箭头和手势的屏幕可读尺寸。
	var zoom := get_global_transform_with_canvas().x.length()
	var unit := clampf(1.0 / maxf(zoom, 0.1), 0.75, 1.8)
	if _display == Display.HIT:
		_impact(glow, unit)
		return
	var beat := (1.0 - cos(_time * TAU / style.pulse_period)) * 0.5
	var radius := goal_radius + (2.0 + 3.4 * beat) * unit
	_reticle(glow, radius, unit, beat)
	var heading := target.normalized()
	if heading.is_zero_approx():
		return
	if not dragging:
		_course_line(heading, radius, unit, glow)
	if _display == Display.DEMO and not dragging:
		_gesture(heading, unit, beat, glow)

func _reticle(glow: Color, radius: float, unit: float, beat: float) -> void:
	var pulse := fmod(_time / style.pulse_period, 1.0)
	draw_arc(target, radius, 0, TAU, 64, Color(glow, 0.13 + 0.04 * beat), 9.0 * unit, true)
	draw_arc(target, radius + 13 * unit * pulse, 0, TAU, 64, Color(glow, 0.42 * (1.0-pulse)), 2.2 * unit, true)
	# 四段弧之间留出空隙，鼓、宝石、对手的轮廓仍能透出来。
	var turn := -PI * 0.27 + sin(_time * 1.25) * 0.055
	for i in 4:
		var a := turn + i * PI * 0.5
		draw_arc(target, radius, a, a + 1.07, 16, Color(style.contour, 0.78), 4.5 * unit, true)
		draw_arc(target, radius, a, a + 1.07, 16, glow.lerp(style.glint, 0.40), 2.1 * unit, true)
		var dir := Vector2.from_angle(a + 1.33)
		var marker := target + dir * radius
		match mode:
			&"paint":
				_diamond(marker, (2.6 + beat) * unit, glow)
			&"escape":
				var toward := marker - dir * 2 * unit
				var across := dir.orthogonal() * 2.8 * unit
				draw_polyline(PackedVector2Array([marker + dir * 2.5 * unit + across, toward, marker + dir * 2.5 * unit - across]), style.glint, 1.7 * unit, true)
			_:
				draw_circle(marker, (2.4 + beat * 0.6) * unit, style.glint, true, -1, true)

func _course_line(heading: Vector2, radius: float, unit: float, glow: Color) -> void:
	var start := 28 * unit
	var end := target.length() - radius - 6 * unit
	if end <= start + 9 * unit:
		return
	var a := heading * start
	var b := heading * end
	var strength := 1.0 if assisted else 0.72
	var width := style.path_width * unit
	draw_line(a, b, Color(glow, 0.20 * strength), width * 2.5, true)
	draw_line(a, b, Color(style.contour, 0.47 * strength), width * 1.20, true)
	draw_line(a, b, Color(style.glint, 0.52 * strength), maxf(0.85, width * 0.40), true)
	# 三束流光沿发射方向流过，前端箭头保持稳定用于瞄准。
	var length := end - start
	var beam_length := minf(length * 0.18, 28 * unit)
	var normal := heading.orthogonal()
	for i in 3:
		var travel := fmod(_time * (0.75 if assisted else 0.55) + i / 3.0, 1.0)
		var head := length * travel
		var alpha := smoothstep(0.0, 0.09, travel) * (1.0-smoothstep(0.90, 1.0, travel))
		var lead := a + heading * head
		var tail := a + heading * maxf(0, head - beam_length)
		if lead.distance_squared_to(tail) > 1.0:
			var waist := tail.lerp(lead, 0.75)
			var flare := normal * width * 0.90
			draw_colored_polygon(PackedVector2Array([tail, waist + flare, lead, waist - flare]), Color(glow, 0.82 * alpha))
		draw_line(tail.lerp(lead, 0.38), lead, Color(style.glint, 0.88 * alpha), width * 0.6, true)
		_diamond(lead, width * 1.14, Color(style.glint, alpha))
	var wing := heading.orthogonal() * 5.6 * unit
	var tri := PackedVector2Array([b, b - heading * 10 * unit + wing, b - heading * 7 * unit, b - heading * 10 * unit - wing])
	draw_colored_polygon(tri, style.glint)
	tri.append(tri[0])
	draw_polyline(tri, Color(style.contour, 0.74), 1.25 * unit, true)

func _gesture(heading: Vector2, unit: float, beat: float, glow: Color) -> void:
	var cycle := fmod(_time / style.gesture_period, 1.0)
	# 蓄力课的指尖在拉满处停得更久，发射后的半拍让球场保持清爽。
	var release_at := 0.78 if objective == &"charge" else 0.66
	var pull := smoothstep(0.12, 0.46, cycle)
	var opacity := smoothstep(0.0, 0.10, cycle) * (1.0 - smoothstep(release_at, release_at + 0.12, cycle))
	if opacity <= 0.01:
		return
	# 从角色上沿示范，给脚下的昵称和下方来球留出视线。
	var anchor := Vector2.UP * 28 * unit
	var delta := -heading * style.demonstration_pull * pull * unit
	var tip := anchor + delta
	if delta.length_squared() > 9:
		draw_line(anchor, tip, Color(style.contour, 0.4 * opacity), 4 * unit, true)
		draw_line(anchor, tip, Color(glow, 0.86 * opacity), 2 * unit, true)
	draw_arc(tip, (7.5 + beat * 2) * unit, 0, TAU, 28, Color(style.glint, opacity), 2.0 * unit, true)
	var side := style.hand_size * unit * (1.16 if assisted else 1.0)
	draw_set_transform(tip, PI)
	draw_texture_rect(HAND, Rect2(-Vector2(0.13, 0.15) * side, Vector2.ONE * side), false, Color(1, 1, 1, opacity))
	draw_set_transform(Vector2.ZERO)
	if objective == &"charge" and cycle > 0.46 and cycle < release_at:
		var filled := inverse_lerp(0.46, release_at, cycle)
		draw_arc(tip, 13.0 * unit, -PI * 0.5, -PI * 0.5 + TAU * filled, 32, Color(style.gold, opacity), 3 * unit, true)

func _impact(glow: Color, unit: float) -> void:
	var progress := clampf(_time / 0.8, 0, 1)
	var ease_out := 1.0 - pow(1.0 - progress, 3)
	var alpha := 1.0 - smoothstep(0.20, 0.97, progress)
	if alpha <= 0.0:
		return
	draw_arc(target, goal_radius + 34 * unit * ease_out, 0, TAU, 72, Color(glow, alpha * 0.65), (3 - progress * 2) * unit, true)
	for i in style.burst_count:
		var angle := i * TAU / style.burst_count - 0.32
		var dir := Vector2.from_angle(angle)
		var center := target + dir * (goal_radius * 0.60 + ease_out * unit * (30 + i % 3 * 9)) + Vector2.DOWN * progress * progress * 9 * unit
		if i % 2 == 0:
			_diamond(center, unit * (4.7 - 2.5 * progress), Color(style.glint, alpha))
		else:
			draw_line(center - dir * 4 * unit, center + dir * 2 * unit, Color(glow, alpha), 2 * unit, true)
	var badge_size := (35 + 9 * ease_out) * unit
	var center := target + Vector2.UP * (goal_radius + (8 + 11 * ease_out) * unit)
	draw_texture_rect(LessonStyle.badge_for(mode), Rect2(center - Vector2.ONE * badge_size / 2, Vector2.ONE * badge_size), false, Color(1,1,1,alpha))

func _diamond(center: Vector2, radius: float, tint: Color) -> void:
	var spread := radius * 0.72
	draw_colored_polygon(PackedVector2Array([center + Vector2.UP * radius, center + Vector2.RIGHT * spread, center + Vector2.DOWN * radius, center + Vector2.LEFT * spread]), tint)
