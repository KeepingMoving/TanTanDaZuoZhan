extends Node

signal released(direction: Vector2, power: float, charge: float)
signal aim_changed(direction: Vector2, power: float, charge: float)

const NO_POINTER := -2
const MOUSE_POINTER := -1

var _pointer := NO_POINTER
var _anchor := Vector2.ZERO
var _short_edge := 0.0
var _direction := Vector2.ZERO
var _power := 0.0
var _charge := 0.0
var _tuning: Resource


func configure(tuning: Resource) -> void:
	cancel()
	_tuning = tuning


func is_dragging() -> bool:
	return _pointer != NO_POINTER


func needs_hit_test(event: InputEvent) -> bool:
	if _pointer != NO_POINTER or event.device == InputEvent.DEVICE_ID_EMULATION:
		return false
	return (event is InputEventScreenTouch and event.pressed and not event.canceled
			or event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT
			and event.pressed and not event.canceled)


# 起手归属取决于按下时的位置；越过按钮、第二根手指或冷却变化都不转交手势。
func handle_event(event: InputEvent, viewport_size: Vector2, can_begin: bool) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		_handle_button(event.index, event.position, event.pressed, event.canceled, viewport_size, can_begin)
	elif event is InputEventScreenDrag and event.index == _pointer:
		_update_pull(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_handle_button(MOUSE_POINTER, event.position, event.pressed, event.canceled, viewport_size, can_begin)
	elif event is InputEventMouseMotion and _pointer == MOUSE_POINTER:
		_update_pull(event.position)


func _handle_button(pointer: int, position: Vector2, pressed: bool, canceled: bool,
		viewport_size: Vector2, can_begin: bool) -> void:
	if canceled:
		if pointer == _pointer:
			cancel()
		return
	if pressed:
		if can_begin and _pointer == NO_POINTER and _tuning != null:
			_short_edge = minf(viewport_size.x, viewport_size.y)
			if _short_edge > 0.0:
				_pointer = pointer
				_anchor = position
				aim_changed.emit(Vector2.ZERO, 0.0, 0.0)
	elif _pointer == pointer:
		# The final release may arrive without a matching motion event.
		_update_pull(position)
		var direction := _direction
		var power := _power
		var charge := _charge
		cancel()
		if power > 0.0:
			released.emit(direction, power, charge)


func _update_pull(position: Vector2) -> void:
	var pull := _anchor - position
	var ratio := pull.length() / _short_edge
	_power = clampf(inverse_lerp(_tuning.deadzone_ratio, _tuning.full_pull_ratio, ratio), 0.0, 1.0)
	_direction = pull.normalized() if _power > 0.0 else Vector2.ZERO
	if _power < 1.0:
		_charge = 0.0
	aim_changed.emit(_direction, _power, _charge)


func advance(delta: float) -> void:
	if _pointer != NO_POINTER and _power >= 1.0 and _charge < 1.0:
		_charge = minf(1.0, _charge + delta / _tuning.charge_seconds)
		aim_changed.emit(_direction, _power, _charge)


func cancel() -> void:
	if _pointer == NO_POINTER:
		return
	_pointer = NO_POINTER
	_direction = Vector2.ZERO
	_power = 0.0
	_charge = 0.0
	aim_changed.emit(Vector2.ZERO, 0.0, 0.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		cancel()
