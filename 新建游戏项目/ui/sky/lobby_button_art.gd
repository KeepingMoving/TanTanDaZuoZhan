extends Control
## A rounded, lit toy button. The native Button owns text, focus and input.
var _button: Button
var _kind := ""
var _contour := PackedVector2Array()
var _colors := PackedColorArray()

func attach(button: Button, kind: String) -> void:
	_button = button
	_kind = kind
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	button.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.mouse_entered.connect(queue_redraw)
	button.mouse_exited.connect(queue_redraw)
	button.button_down.connect(queue_redraw)
	button.button_up.connect(queue_redraw)
	resized.connect(_rebuild)
	_rebuild()

func _rebuild() -> void:
	_contour.clear()
	_colors.clear()
	var h := size.y - 5.0
	var radius := minf(16.0, h * 0.45)
	if size.x < radius * 2.0 or h <= 0:
		return
	var centers := [Vector2(size.x - radius, radius), Vector2(size.x - radius, h - radius),
			Vector2(radius, h - radius), Vector2(radius, radius)]
	var left := Color("#ffe664") if _kind == "practice" else Color("#47dafa")
	var right := Color("#ff981f") if _kind == "practice" else Color("#207acb")
	for corner in 4:
		for step in 9:
			var angle := (-1.0 + corner + step / 8.0) * PI * 0.5
			var point: Vector2 = centers[corner] + Vector2.from_angle(angle) * radius
			_contour.append(point)
			_colors.append(left.lerp(right, clampf(point.x / size.x * 0.75 + point.y / h * 0.25, 0, 1)))
	queue_redraw()

func _draw() -> void:
	if _contour.is_empty():
		return
	var down := _button.is_pressed()
	var rim := Color("#b36512") if _kind == "practice" else Color("#12679c")
	draw_set_transform(Vector2(0, 4.5))
	draw_colored_polygon(_contour, rim)
	draw_set_transform(Vector2(0, 3.0 if down else 0.0))
	draw_polygon(_contour, _colors)
	if _button.is_hovered() and not down:
		draw_colored_polygon(_contour, Color("#ffffff23"))
	var outline := _contour.duplicate()
	outline.append(_contour[0])
	draw_polyline(outline, Color("#fff8cbbf") if _kind == "practice" else Color("#d9faffd9"), 1.5, true)
	var h := size.y - 5
	draw_line(Vector2(17, 3), Vector2(size.x - 17, 3), Color("#ffffff59"), 2, true)
	var font := _button.get_theme_font("font")
	var font_size := _button.get_theme_font_size("font_size")
	var text_width := font.get_string_size(_button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var margin := (size.x - text_width) * 0.5
	if margin < 29:
		return
	var center := Vector2(minf(34.0, margin * 0.5), h * 0.5)
	var r := minf(15.0, minf(h * 0.32, margin * 0.33))
	draw_circle(center + Vector2(0, 1.5), r, rim, true, -1, true)
	draw_circle(center, r - 0.7, Color("#fff9da"), true, -1, true)
	if _kind == "practice":
		draw_colored_polygon(PackedVector2Array([center + Vector2(-0.22,-0.47) * r,
				center + Vector2(0.56,0.0) * r, center + Vector2(-0.22,0.47) * r]), rim)
	else:
		for shift: float in [-0.30, 0.28]:
			var face := center + Vector2(shift * r, -r * 0.23)
			draw_circle(face, r * 0.22, rim, true, -1, true)
			draw_arc(face + Vector2(0, r * 0.67), r * 0.33, PI, TAU, 14, rim, 2.3, true)
	if size.x >= 215:
		var end := Vector2(size.x - 24, h * 0.5)
		draw_polyline(PackedVector2Array([end + Vector2(-4, -6), end + Vector2(2, 0), end + Vector2(-4, 6)]),
				Color("#fff9dfdb"), 3.0, true)
