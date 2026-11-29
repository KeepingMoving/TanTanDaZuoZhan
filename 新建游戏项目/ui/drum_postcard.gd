extends Control
## The lobby uses the same selected portrait as the court, on a floating toy drum.
const TITLE := preload("res://ui/sky/game_title.png")
const PODIUM := preload("res://ui/sky/drum_stage.png")
var portrait: Texture2D = preload("res://cosmetics/milk_frog/portrait.tres")
var home := true
var _age := 0.0
var _lift := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	visibility_changed.connect(_visibility_changed)
	resized.connect(queue_redraw)
	_visibility_changed()

func _visibility_changed() -> void:
	set_process(is_visible_in_tree())

func _process(delta: float) -> void:
	_age = fmod(_age + delta, TAU)
	_lift = sin(_age * 2.0)
	queue_redraw()

func _draw() -> void:
	if size.x <= 0 or size.y <= 0:
		return
	var center_x := size.x * 0.5
	var title_h := 0.0
	if home:
		var logo_size := _fitted(TITLE, Vector2(size.x * 0.98, size.y * 0.30))
		draw_texture_rect(TITLE, Rect2(Vector2(center_x - logo_size.x * 0.5, 0), logo_size), false)
		title_h = logo_size.y
	var free_h := size.y - title_h
	var plinth := _fitted(PODIUM, Vector2(size.x * 0.76, free_h * 0.27))
	var feet := Vector2(center_x, size.y - plinth.y * 0.76 - free_h * 0.05)
	draw_texture_rect(PODIUM, Rect2(feet - Vector2(plinth.x * 0.5, plinth.y * 0.18), plinth), false)
	var figure := _fitted(portrait, Vector2(size.x * 0.67, free_h * 0.80))
	draw_set_transform(feet + Vector2(0, 1), 0.0, Vector2(1, 0.14))
	draw_circle(Vector2.ZERO, figure.x * 0.34, Color("#71432140"), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect(portrait, Rect2(feet - Vector2(figure.x * 0.5, figure.y + 1.5 + _lift * 1.5), figure), false)

func _fitted(texture: Texture2D, box: Vector2) -> Vector2:
	var source := texture.get_size()
	return source * minf(box.x / source.x, box.y / source.y)
