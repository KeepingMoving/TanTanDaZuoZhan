extends Node2D
## 练习桌上的轨迹、反向拖动示范及击鼓星光。

const HAND := preload("res://tutorial/guide_hand.webp")
const HIT_STAR := preload("res://tutorial/hit_star.webp")
const LessonStyle := preload("res://tutorial/lesson_style.gd")
var style: LessonStyle = preload("res://tutorial/lesson_style.tres")
enum Display { DEMO, FLIGHT, HIT }
var target := Vector2(200, 0)
var dragging := false
var assisted := false
var goal_radius := 43.0
var seal: Texture2D = HIT_STAR
var seal_offset := Vector2.ZERO
var _display := Display.DEMO
var _time := 0.0


func show_demo() -> void:
	_display = Display.DEMO
	_time = 0.0
	dragging = false
	set_process(true)
	queue_redraw()


func show_flight() -> void:
	_display = Display.FLIGHT
	_time = 0.0
	queue_redraw()


func show_hit() -> void:
	_display = Display.HIT
	_time = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()
	if _display == Display.HIT and _time >= 0.9:
		set_process(false)


func _draw() -> void:
	if _display == Display.HIT:
		_draw_hit()
		return
	var breath := 0.5 - 0.5 * cos(_time * 3.5)
	var radius := goal_radius + breath * (4.0 if assisted else 2.0)
	draw_arc(target, radius, 0, TAU, 80, Color(style.glint, 0.85), 2.2, true)
	draw_arc(target, radius + 4, 0, TAU, 80, Color(style.accent, 0.38), 1, true)
	for i in 4:
		var angle := PI * 0.25 + i * PI * 0.5
		var direction := Vector2.from_angle(angle)
		draw_line(target + direction * (radius + 6), target + direction * (radius + 10), Color("#70927d"), 1.5, true)
	if _display != Display.DEMO or dragging:
		return
	# 指尖对齐触点，向发射的反方向移动。
	var t := fmod(_time, style.gesture_period) / style.gesture_period * 2.12
	var stretch := smoothstep(0.20, 1.05, t)
	var alpha := (1.0 - smoothstep(1.33, 1.64, t)) * smoothstep(0.0, 0.15, t)
	var heading := target.normalized()
	var length := maxf(0.0, target.length() - radius - 8.0)
	for i in range(22, floori(length), 13):
		draw_circle(heading * i, 2.4 if assisted else 1.7, Color(style.accent, 0.8 if assisted else 0.42), true, -1, true)
	var arrow := heading * length
	var side := heading.orthogonal() * 4
	draw_polyline(PackedVector2Array([arrow - heading * 5 + side, arrow, arrow - heading * 5 - side]), Color(style.accent, 0.78), 2, true)
	if assisted and length > 24:
		var tracer := heading * lerpf(22.0, length, fmod(_time * 0.85, 1.0))
		draw_circle(tracer, 5.2, Color(style.glint, 0.52), true, -1, true)
		draw_circle(tracer, 2.8, style.glint, true, -1, true)
	var tip := Vector2(0, 20) - heading * style.demonstration_pull * stretch
	if stretch > 0.03:
		draw_line(Vector2(0,20), tip, Color(style.accent, alpha * 0.48), 2.0, true)
	draw_arc(tip, 6.0 + 1.5 * breath, 0, TAU, 32, Color(style.glint, alpha), 1.8, true)
	var hand_size := Vector2.ONE * style.hand_size * (1.15 if assisted else 1.0)
	draw_texture_rect(HAND, Rect2(tip - hand_size * Vector2(0.12, 0.14), hand_size), false, Color(1,1,1,alpha))


func _draw_hit() -> void:
	var progress := clampf(_time / 0.72, 0.0, 1.0)
	var ease_out := 1.0 - pow(1.0 - progress, 3.0)
	var opacity := 1.0 - progress
	draw_arc(target, 32 + 36 * ease_out, 0, TAU, 80, Color(style.glint, opacity), 2.8, true)
	for index in 10:
		var direction := Vector2.from_angle(index * TAU / 10 - 0.27)
		var center := target + direction * (27 + ease_out * (28 + (index % 3) * 7))
		draw_line(center - direction * 3.2, center + direction * 3.2, Color(style.gold if index % 2 else style.accent, opacity), 2, true)
	var side := 65.0 + 10.0 * sin(minf(1.0, _time / 0.36) * PI)
	var badge_size := Vector2.ONE * side
	draw_texture_rect(seal, Rect2(target + seal_offset - badge_size * 0.5, badge_size), false)
