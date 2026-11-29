extends RefCounted

const Sling := preload("res://input/sling_input.gd")
const TUNING := preload("res://modes/drum/drum_tuning.tres")
const SCREEN := Vector2(1000, 500)
const ORIGIN := Vector2(400, 250)


static func run() -> PackedStringArray:
	var errors := PackedStringArray()
	var sling := Sling.new()
	sling.configure(TUNING)
	var shots: Array[Vector4] = []
	var previews: Array[Vector4] = []
	sling.released.connect(func(dir: Vector2, power: float, charge: float) -> void:
		shots.append(Vector4(dir.x, dir.y, power, charge)))
	sling.aim_changed.connect(func(dir: Vector2, power: float, charge: float) -> void:
		previews.append(Vector4(dir.x, dir.y, power, charge)))

	var full_pull := Vector2.LEFT * SCREEN.y * float(TUNING.full_pull_ratio)
	var deadzone := Vector2.LEFT * SCREEN.y * float(TUNING.deadzone_ratio)
	var half_pull := (full_pull + deadzone) * 0.5

	# An owner keeps the gesture while crossing a blocked region. Neither another
	# fingertip nor a desktop event may steer or release its shot.
	sling.handle_event(_touch(0, ORIGIN, true), SCREEN, true)
	sling.handle_event(_drag(0, ORIGIN + full_pull), SCREEN, false)
	sling.handle_event(_touch(1, ORIGIN, true), SCREEN, true)
	sling.handle_event(_drag(1, ORIGIN - full_pull), SCREEN, true)
	sling.handle_event(_touch(1, ORIGIN - full_pull, false), SCREEN, true)
	sling.handle_event(_mouse_button(ORIGIN, false), SCREEN, true)
	sling.advance(TUNING.charge_seconds * 0.5)
	if not shots.is_empty() or not previews.back().is_equal_approx(Vector4(1, 0, 1, 0.5)):
		errors.append("touch ownership, reverse aim or half charge")
	sling.handle_event(_touch(0, ORIGIN + full_pull, false), SCREEN, false)
	if shots.size() != 1 or not shots.back().is_equal_approx(Vector4(1, 0, 1, 0.5)):
		errors.append("release when already over HUD")

	shots.clear()
	sling.handle_event(_touch(0, ORIGIN, true), SCREEN, true)
	sling.handle_event(_drag(0, ORIGIN + full_pull * 2), SCREEN, true)
	sling.advance(TUNING.charge_seconds * 2.0)
	if not previews.back().is_equal_approx(Vector4(1, 0, 1, 1)):
		errors.append("full-pull saturation")
	sling.handle_event(_drag(0, ORIGIN + half_pull), SCREEN, true)
	sling.handle_event(_touch(0, ORIGIN + full_pull, false), SCREEN, true)
	if shots.size() != 1 or not shots.back().is_equal_approx(Vector4(1, 0, 1, 0)):
		errors.append("leaving full pull must reset the charge")

	shots.clear()
	sling.handle_event(_touch(0, ORIGIN, true), SCREEN, false)
	sling.handle_event(_drag(0, ORIGIN + full_pull), SCREEN, true)
	sling.handle_event(_touch(0, ORIGIN + full_pull, false), SCREEN, true)
	sling.handle_event(_touch(0, ORIGIN, true), SCREEN, true)
	sling.handle_event(_drag(0, ORIGIN + full_pull), SCREEN, true)
	sling.handle_event(_touch(0, ORIGIN + deadzone * 0.5, false), SCREEN, true)
	sling.handle_event(_touch(0, ORIGIN, true), SCREEN, true)
	var canceled := _touch(0, ORIGIN + full_pull, false)
	canceled.canceled = true
	sling.handle_event(canceled, SCREEN, true)
	sling.handle_event(_touch(0, ORIGIN, true), SCREEN, true)
	sling.handle_event(_drag(0, ORIGIN + full_pull), SCREEN, true)
	sling.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	sling.handle_event(_touch(0, ORIGIN + full_pull, false), SCREEN, true)
	if not shots.is_empty() or previews.back() != Vector4.ZERO:
		errors.append("blocked press, drag-back, OS cancellation or loss of focus")

	# The same proportional motion on a larger viewport must launch identically.
	for scale_factor in [1.0, 1.5]:
		var size: Vector2 = SCREEN * scale_factor
		var end: Vector2 = ORIGIN - half_pull * scale_factor
		sling.handle_event(_mouse_button(ORIGIN, true), size, true)
		var motion := InputEventMouseMotion.new()
		motion.position = end
		sling.handle_event(motion, size, true)
		sling.handle_event(_mouse_button(end, false), size, true)
	if shots.size() != 2 or not shots[0].is_equal_approx(Vector4(-1, 0, 0.5, 0)) or not shots[0].is_equal_approx(shots[1]):
		errors.append("mouse half pull at two viewport sizes")

	sling.free()
	return errors


static func _touch(index: int, position: Vector2, pressed: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	return event


static func _drag(index: int, position: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = position
	return event


static func _mouse_button(position: Vector2, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = position
	event.pressed = pressed
	return event
