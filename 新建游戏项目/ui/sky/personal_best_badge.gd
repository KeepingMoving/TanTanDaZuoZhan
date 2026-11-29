extends Control
## The painted title is static. The number comes from the player's score record.
const PLATE := preload("res://ui/sky/personal_best_plate.webp")
const NUMBER_COLOR := Color("#ffdc79")
const NUMBER_START := 0.665
const NUMBER_END := 0.943

var _score_text := "0"

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_personal_best(int(_score_text))

func set_personal_best(value: int) -> void:
	_score_text = str(maxi(0, value))
	accessibility_name = "历史最高得分 " + _score_text
	queue_redraw()

func _draw() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	var dimensions := PLATE.get_size()
	var scale_factor := minf(size.x / dimensions.x, size.y / dimensions.y)
	var plate := Rect2(Vector2.ZERO, dimensions * scale_factor)
	plate.position = (size - plate.size) * 0.5
	draw_texture_rect(PLATE, plate, false)

	var font := get_theme_font("bold_font", "RichTextLabel")
	var width := plate.size.x * (NUMBER_END - NUMBER_START)
	var font_size := maxi(1, roundi(plate.size.y * 0.50))
	var measured := font.get_string_size(_score_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if measured > width:
		font_size = maxi(1, floori(font_size * width / measured))
	var baseline := plate.get_center().y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	var origin := Vector2(plate.position.x + plate.size.x * NUMBER_START, baseline)
	draw_string(font, origin, _score_text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, NUMBER_COLOR)
