extends Node2D
## 原点跟随本席球的屏幕投影，真实目标超出可见区域时沿同一方向画箭头。
const HAND := preload("res://tutorial/guide_hand.webp")
const LessonStyle := preload("res://tutorial/lesson_style.gd")

@export var style: LessonStyle = preload("res://tutorial/lesson_style.tres")
var mode: StringName = &"basic"
var target := Vector2.ZERO
var dragging := false
var assisted := false
var demonstrate_pull := true
var goal_radius := 18.0
var _time := 0.0
var _show_destination := false
var _edge := false
var _limits := Rect2()
var _flash := 1.0

func show_demo() -> void:
	dragging = false
	_time = 0.0
	_flash = 1.0
	set_process(true)
	queue_redraw()

func confirm_shot() -> void:
	_flash = 0.0

func set_destination(offset: Vector2, limits: Rect2, hud_blocks: Callable) -> void:
	_limits = limits
	target = offset
	_show_destination = limits.has_area()
	if not _show_destination:
		return
	_edge = not limits.grow(-goal_radius).has_point(target)
	if _edge:
		var fraction := 1.0
		if not is_zero_approx(offset.x):
			var edge_x := limits.end.x if offset.x > 0.0 else limits.position.x
			fraction = minf(fraction, edge_x / offset.x)
		if not is_zero_approx(offset.y):
			var edge_y := limits.end.y if offset.y > 0.0 else limits.position.y
			fraction = minf(fraction, edge_y / offset.y)
		target = offset * clampf(fraction, 0.0, 1.0)
	if hud_blocks.is_valid():
		# 例如右上方被实时榜单遮住的鼓。沿原射线回缩到可见区，方位不变。
		var step := target.normalized() * 18.0
		var projection := get_global_transform_with_canvas()
		while hud_blocks.call(projection * target):
			_edge = true
			if target.length_squared() <= step.length_squared():
				_show_destination = false
				return
			target -= step

func _process(delta: float) -> void:
	_time += delta
	_flash = minf(1.0, _flash + delta / 0.7)
	queue_redraw()

func _draw() -> void:
	if not _show_destination:
		return
	var glow := style.glow_for(mode)
	var unit := 1.0
	if _flash < 1.0:
		_impact(glow, unit)
	var beat := (1.0 - cos(_time * TAU / style.pulse_period)) * 0.5
	var radius := goal_radius + 2.0 + 3.4 * beat
	if not _edge:
		_reticle(glow, radius, unit, beat)
	var heading := target.normalized()
	if heading.is_zero_approx():
		return
	if _edge:
		var wings := heading.orthogonal() * 6.0
		var notch := target - heading * 11.0
		var chevron := PackedVector2Array([notch + wings, target, notch - wings])
		draw_polyline(chevron, style.contour, 5.0, true)
		draw_polyline(chevron, style.glint, 2.5, true)
		radius = 9.0
	if not dragging:
		_course_line(heading, radius, unit, glow)
	if demonstrate_pull and not dragging:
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
	var release_at := 0.66
	var pull := smoothstep(0.12, 0.46, cycle)
	var opacity := smoothstep(0.0, 0.10, cycle) * (1.0 - smoothstep(release_at, release_at + 0.12, cycle))
	if opacity <= 0.01:
		return
	# 从角色上沿示范，给脚下的昵称和下方来球留出视线。
	var side := style.hand_size * unit * (1.16 if assisted else 1.0)
	var pull_offset := -heading * style.demonstration_pull * unit
	# 为旋转后的指尖原画预留边缘，两端都可以看清。
	var low := _limits.position + Vector2.ONE * side * 0.87 - pull_offset.min(Vector2.ZERO)
	var high := _limits.end - Vector2.ONE * side * 0.15 - pull_offset.max(Vector2.ZERO)
	var anchor := (Vector2.UP * 28 * unit).clamp(low, high.max(low))
	var delta := pull_offset * pull
	var tip := anchor + delta
	if delta.length_squared() > 9:
		draw_line(anchor, tip, Color(style.contour, 0.4 * opacity), 4 * unit, true)
		draw_line(anchor, tip, Color(glow, 0.86 * opacity), 2 * unit, true)
	draw_arc(tip, (7.5 + beat * 2) * unit, 0, TAU, 28, Color(style.glint, opacity), 2.0 * unit, true)
	draw_set_transform(tip, PI)
	draw_texture_rect(HAND, Rect2(-Vector2(0.13, 0.15) * side, Vector2.ONE * side), false, Color(1, 1, 1, opacity))
	draw_set_transform(Vector2.ZERO)

func _impact(glow: Color, unit: float) -> void:
	var progress := _flash
	var ease_out := 1.0 - pow(1.0 - progress, 3)
	var alpha := 1.0 - smoothstep(0.20, 0.97, progress)
	if alpha <= 0.0:
		return
	draw_arc(Vector2.ZERO, (16 + 18 * ease_out) * unit, 0, TAU, 72, Color(glow, alpha * 0.65), (3 - progress * 2) * unit, true)
	for i in style.burst_count:
		var angle := i * TAU / style.burst_count - 0.32
		var dir := Vector2.from_angle(angle)
		var center := dir * unit * (14.0 + ease_out * (20 + i % 3 * 6)) + Vector2.DOWN * progress * progress * 9 * unit
		if i % 2 == 0:
			_diamond(center, unit * (4.7 - 2.5 * progress), Color(style.glint, alpha))
		else:
			draw_line(center - dir * 4 * unit, center + dir * 2 * unit, Color(glow, alpha), 2 * unit, true)

func _diamond(center: Vector2, radius: float, tint: Color) -> void:
	var spread := radius * 0.72
	draw_colored_polygon(PackedVector2Array([center + Vector2.UP * radius, center + Vector2.RIGHT * spread, center + Vector2.DOWN * radius, center + Vector2.LEFT * spread]), tint)
