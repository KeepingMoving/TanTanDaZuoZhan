extends Control
## The illustrated caption and button move together. The native Button owns input and its accessible text.
const QUICK := preload("res://ui/sky/actions/quick_lettering.webp")
const FRIENDS := preload("res://ui/sky/actions/friends_lettering.webp")
var _button: Button
var _kind := ""
var _title: Texture2D
var _title_rect := Rect2()
var _contour := PackedVector2Array()
var _colors := PackedColorArray()

func attach(button: Button, kind: String) -> void:
	_button = button
	_kind = kind
	_title = QUICK if kind == "quick" else FRIENDS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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
	var title_size := _title.get_size() * (h * 0.72 / _title.get_height())
	var inset := minf(16.0, size.x * 0.10)
	var available := maxf(1.0, size.x - inset * 2.0)
	title_size *= minf(1.0, available / title_size.x)
	_title_rect = Rect2((size - title_size) * 0.5, title_size)
	var centers := [Vector2(size.x - radius, radius), Vector2(size.x - radius, h - radius),
			Vector2(radius, h - radius), Vector2(radius, radius)]
	var left := Color("#ffe664") if _kind == "quick" else Color("#47dafa")
	var right := Color("#ff981f") if _kind == "quick" else Color("#207acb")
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
	var rim := Color("#b36512") if _kind == "quick" else Color("#12679c")
	draw_set_transform(Vector2(0, 4.5))
	draw_colored_polygon(_contour, rim)
	draw_set_transform(Vector2(0, 3.0 if down else 0.0))
	draw_polygon(_contour, _colors)
	if _button.is_hovered() and not down:
		draw_colored_polygon(_contour, Color("#ffffff23"))
	var outline := _contour.duplicate()
	outline.append(_contour[0])
	draw_polyline(outline, Color("#fff8cbbf") if _kind == "quick" else Color("#d9faffd9"), 1.5, true)
	draw_line(Vector2(17, 3), Vector2(size.x - 17, 3), Color("#ffffff59"), 2, true)
	draw_texture_rect(_title, _title_rect, false)
