extends Control
## The lobby uses the same selected portrait as the court, on a floating toy drum.
const PODIUM := preload("res://ui/sky/drum_stage.png")
var avatar_button := Button.new()
var best_badge := preload("res://ui/sky/personal_best_badge.gd").new()
var portrait_shop: Button
var portrait: Texture2D = preload("res://cosmetics/milk_frog/portrait.tres"):
	set(value):
		portrait = value
		_layout_art()
var home := true:
	set(value):
		home = value
		avatar_button.visible = value
		best_badge.visible = value
		_layout_art()
var _age := 0.0
var _lift := 0.0
var _podium_rect := Rect2()
var _figure_rect := Rect2()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	avatar_button.name = "AvatarShop"
	avatar_button.accessibility_name = "打开商店与衣柜"
	avatar_button.tooltip_text = "打开商店与衣柜"
	avatar_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus"]:
		avatar_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_child(avatar_button)
	add_child(best_badge)
	visibility_changed.connect(_visibility_changed)
	resized.connect(_layout_art)
	_layout_art()
	_visibility_changed()

func _visibility_changed() -> void:
	set_process(is_visible_in_tree())

func _process(delta: float) -> void:
	_age = fmod(_age + delta, TAU)
	_lift = sin(_age * 2.0)
	queue_redraw()

func _layout_art() -> void:
	if not is_inside_tree() or size.x <= 0 or size.y <= 0:
		return
	var center_x := size.x * 0.5
	var plinth := Vector2(size.x * 0.66, size.y * 0.09)
	var feet := Vector2(center_x, size.y - plinth.y * 0.76 - size.y * 0.05)
	var figure := _fitted(portrait, Vector2(size.x * 0.67, size.y * 0.80))
	if home:
		var gap := clampf(size.y * 0.032, 5.0, 12.0)
		var shop_space := portrait_shop.size.y + gap if portrait_shop else 0.0
		var badge_w := minf(size.x * 0.84, clampf((size.y - shop_space) * 0.73, 124.0, 228.0))
		best_badge.size = best_badge.PLATE.get_size() * (badge_w / best_badge.PLATE.get_width())
		var stage_h := maxf(1.0, size.y - best_badge.size.y - gap - shop_space - 2.0)
		plinth = _fitted(PODIUM, Vector2(size.x * 0.83, stage_h * 0.30))
		feet = Vector2(center_x, size.y - plinth.y * 0.82 - 2.0)
		figure = _fitted(portrait, Vector2(size.x * 0.80, stage_h - plinth.y * 0.82))
		best_badge.position = Vector2(center_x - badge_w * 0.5, feet.y - figure.y - gap - shop_space - best_badge.size.y)
		if portrait_shop:
			portrait_shop.position = Vector2(center_x - portrait_shop.size.x * 0.5, best_badge.get_rect().end.y + gap)
	_podium_rect = Rect2(feet - Vector2(plinth.x * 0.5, plinth.y * 0.18), plinth)
	_figure_rect = Rect2(feet - Vector2(figure.x * 0.5, figure.y), figure)
	var hit_size := figure.max(Vector2(44, 44))
	avatar_button.position = _figure_rect.get_center() - hit_size * 0.5
	avatar_button.size = hit_size
	queue_redraw()

func _draw() -> void:
	if not _figure_rect.has_area():
		return
	if home:
		draw_texture_rect(PODIUM, _podium_rect, false)
	else:
		var base := _podium_rect.get_center()
		draw_set_transform(base + Vector2(0, 4), 0.0, Vector2(1, 0.16))
		draw_circle(Vector2.ZERO, _podium_rect.size.x * 0.5, Color("#2a787c"), true, -1, true)
		draw_set_transform(base, 0.0, Vector2(1, 0.16))
		draw_circle(Vector2.ZERO, _podium_rect.size.x * 0.5, Color("#e0efcc"), true, -1, true)
	var feet := Vector2(_figure_rect.get_center().x, _figure_rect.end.y)
	draw_set_transform(feet + Vector2(0, 1), 0.0, Vector2(1, 0.16))
	draw_circle(Vector2.ZERO, _figure_rect.size.x * 0.34, Color("#71432140"), true, -1.0, true)
	if home and (avatar_button.has_focus() or avatar_button.is_hovered()):
		draw_arc(Vector2.ZERO, _figure_rect.size.x * 0.44, 0, TAU, 64, Color("#fff0aa"), 4.0, true)
	draw_set_transform(Vector2.ZERO)
	var figure := _figure_rect
	figure.position.y -= 1.5 + _lift * 1.5
	if home and avatar_button.button_pressed:
		figure.size *= 0.97
		figure.position += (_figure_rect.size - figure.size) * Vector2(0.5, 1.0)
	draw_texture_rect(portrait, figure, false)

func _fitted(texture: Texture2D, box: Vector2) -> Vector2:
	var source := texture.get_size()
	return source * minf(box.x / source.x, box.y / source.y)
