extends ScrollContainer
## Taps choose an item; a vertical drag that starts on a card scrolls the catalog.
var _finger := -1
var _origin := Vector2.ZERO
var _initial_scroll := 0
var _dragged := false
var _pressed_card: Button

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_finger = -1
		_pressed_card = null

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	var local := make_input_local(event)
	if local is InputEventScreenTouch:
		if local.pressed:
			if _finger != -1 or not Rect2(Vector2.ZERO, size).has_point(local.position):
				return
			_pressed_card = _card_at(event.position)
			if _pressed_card == null:
				return
			_finger = local.index
			_origin = local.position
			_initial_scroll = scroll_vertical
			_dragged = false
		elif local.index == _finger:
			var card := _pressed_card
			_finger = -1
			_pressed_card = null
			if not local.canceled and not _dragged and is_instance_valid(card) and card == _card_at(event.position):
				card.grab_focus()
				card.pressed.emit()
		else:
			return
	elif local.index == _finger:
		var travel: Vector2 = local.position - _origin
		if travel.length_squared() >= scroll_deadzone * scroll_deadzone:
			_dragged = true
		if _dragged:
			scroll_vertical = _initial_scroll - roundi(travel.y)
	else:
		return
	get_viewport().set_input_as_handled()

func _card_at(viewport_point: Vector2) -> Button:
	var grid := get_child(0) as GridContainer
	if not grid:
		return null
	for card: Button in grid.get_children():
		var point := card.get_global_transform_with_canvas().affine_inverse() * viewport_point
		if not card.disabled and Rect2(Vector2.ZERO, card.size).has_point(point):
			return card
	return null

func reveal_card(card: Control) -> void:
	# Card coordinates are relative to the grid even during a pending scroll layout.
	# Canvas coordinates can still reflect the previous scroll position in this frame.
	var top := card.position.y
	var bottom := top + card.size.y
	var page_height := get_v_scroll_bar().page
	if top < scroll_vertical:
		scroll_vertical = floori(top)
	elif bottom > scroll_vertical + page_height:
		scroll_vertical = ceili(bottom - page_height)
