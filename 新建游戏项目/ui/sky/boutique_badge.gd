extends Button
## The shop sign keeps the native button's activation, keyboard focus and accessible name.

const EMBLEM := preload("res://ui/sky/boutique_emblem.webp")
const WORDMARK := preload("res://ui/sky/boutique_wordmark.webp")

var _emphasis := 1.0
var _pressing := false
var _transition: Tween

func _ready() -> void:
	text = "商店与衣柜"
	accessibility_name = text
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var empty := StyleBoxEmpty.new()
	for key in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		add_theme_stylebox_override(key, empty)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color", "font_outline_color"]:
		add_theme_color_override(key, Color.TRANSPARENT)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_corner_radius_all(14)
	focus.set_border_width_all(2)
	focus.border_color = Color("#166775")
	add_theme_stylebox_override("focus", focus)
	resized.connect(queue_redraw)
	mouse_entered.connect(_animate)
	mouse_exited.connect(_animate)
	button_down.connect(_set_pressing.bind(true))
	button_up.connect(_set_pressing.bind(false))
	visibility_changed.connect(_reset_art)

func _set_pressing(value: bool) -> void:
	_pressing = value
	_animate()

func _reset_art() -> void:
	if _transition:
		_transition.kill()
	_pressing = false
	_emphasis = 1.0
	queue_redraw()

func _animate() -> void:
	if _transition:
		_transition.kill()
	var target := 0.95 if _pressing else (1.025 if is_hovered() else 1.0)
	_transition = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_transition.tween_method(_apply_emphasis, _emphasis, target, 0.1)

func _apply_emphasis(value: float) -> void:
	_emphasis = value
	queue_redraw()

func _draw() -> void:
	if size.x <= 7.0 or size.y <= 9.0:
		return
	var width := maxf(1.0, size.x - 7.0)
	var emblem_size := EMBLEM.get_size()
	emblem_size *= minf((size.y - 7.0) / emblem_size.y, width * 0.235 / emblem_size.x)
	var lettering := WORDMARK.get_size()
	lettering *= minf((size.y - 9.0) / lettering.y, (width - emblem_size.x - 2.0) / lettering.x)
	var start := -(emblem_size.x + 2.0 + lettering.x) * 0.5
	draw_set_transform(size * 0.5, 0.0, Vector2.ONE * _emphasis)
	draw_texture_rect(EMBLEM, Rect2(Vector2(start, -emblem_size.y * 0.5), emblem_size), false)
	draw_texture_rect(WORDMARK, Rect2(Vector2(start + emblem_size.x + 2.0, -lettering.y * 0.5 + 1.0), lettering), false)
	draw_set_transform(Vector2.ZERO)
