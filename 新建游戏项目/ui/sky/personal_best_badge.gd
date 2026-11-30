extends TextureRect
## The ribbon and spring drum are painted together. The blue inset holds the saved score.
const PLATE := preload("res://ui/sky/personal_best_plate.webp")
const SCORE_WINDOW := Rect2(0.285, 0.507, 0.57, 0.37)

var _number := Label.new()

func configure(number_font: Font) -> void:
	_number.add_theme_font_override("font", number_font)

func _ready() -> void:
	texture = PLATE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_number.clip_text = true
	_number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_number.add_theme_color_override("font_color", Color("#fff1be"))
	_number.add_theme_color_override("font_shadow_color", Color("#01354c"))
	_number.add_theme_constant_override("shadow_offset_x", 0)
	_number.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_number)
	resized.connect(_layout)
	set_personal_best(int(_number.text))

func set_personal_best(value: int) -> void:
	_number.text = str(maxi(0, value))
	accessibility_name = "历史最高得分 " + _number.text
	_layout()

func _layout() -> void:
	if not _number.is_inside_tree() or size.x <= 0 or size.y <= 0:
		return
	var source := PLATE.get_size()
	var art := source * minf(size.x / source.x, size.y / source.y)
	var slot := Rect2((size - art) * 0.5 + SCORE_WINDOW.position * art, SCORE_WINDOW.size * art)
	var font := _number.get_theme_font("font")
	var font_size := maxi(1, roundi(slot.size.y))
	var width := font.get_string_size(_number.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var fit := minf(slot.size.x / maxf(width, 1), slot.size.y / font.get_height(font_size))
	_number.add_theme_font_size_override("font_size", maxi(1, floori(font_size * minf(1.0, fit))))
	_number.size = slot.size
	_number.position = slot.get_center() - _number.size * 0.5
