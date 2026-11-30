extends Control
## 场边的陪练提示。场上所有手势仍由球场接收，只有「跳过」能拦截输入。
signal skip_requested

const LessonStyle := preload("res://tutorial/lesson_style.gd")
const FACE := preload("res://ui/fonts/NotoSansSC-Regular.woff")
const PLATE := preload("res://ui/match/score_porcelain.webp")
const HEADINGS := {
	&"basic": "弹射陪练", &"drum": "鼓点狂想", &"paint": "彩墨漫游", &"escape": "云圈突围"
}

@export var style: LessonStyle = preload("res://tutorial/lesson_style.tres")
var _mode: StringName = &"basic"
var _index := 0
var _count := 1
var _objective := ""
var _bounds := Rect2()
var _plate := Rect2()
var _unit := 1.0
var _elapsed := 1.0
var _successful := false
var _heading := Label.new()
var _hint := Label.new()
var _skip := Button.new()
var _bold := FontVariation.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_bold.base_font = FACE
	_bold.variation_embolden = 0.33
	for line in [_heading, _hint]:
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.add_theme_font_override("font", _bold)
		line.add_theme_color_override("font_color", style.lettering)
		add_child(line)
	_heading.name = "CoachMode"
	_hint.name = "CoachHint"
	_hint.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_hint.add_theme_constant_override("line_spacing", -2)
	_skip.name = "SkipLesson"
	_skip.text = "跳过"
	_skip.accessibility_name = "跳过当前教学"
	_skip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_skip.add_theme_font_override("font", _bold)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var skin := StyleBoxFlat.new()
		skin.bg_color = Color("#fff7e1")
		skin.border_color = Color("#bd9259")
		skin.set_border_width_all(1)
		skin.border_width_bottom = 2
		skin.set_corner_radius_all(22)
		skin.corner_detail = 10
		if state == "hover":
			skin.bg_color = Color("#fffbed")
		elif state == "pressed":
			skin.bg_color = Color("#eddbb6")
		elif state == "focus":
			skin.bg_color = Color.TRANSPARENT
			skin.border_color = Color("#137b80")
			skin.set_border_width_all(2)
		_skip.add_theme_stylebox_override(state, skin)
	for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_skip.add_theme_color_override(key, style.lettering)
	_skip.pressed.connect(func() -> void: skip_requested.emit())
	add_child(_skip)
	resized.connect(_layout)
	get_window().size_changed.connect(_layout)
	_refresh_heading()
	_layout()
	set_process(false)

func set_stage(mode: StringName, index: int, total: int, title: String) -> void:
	_mode = mode
	_index = index
	_count = maxi(total, 1)
	_objective = title
	_successful = false
	_refresh_heading()
	set_hint(title)
	queue_redraw()

func _refresh_heading() -> void:
	_heading.text = HEADINGS.get(_mode, "弹射陪练")
	if _mode != &"basic":
		_heading.text += " · 陪练"
	_heading.add_theme_color_override("font_color", style.lettering.lerp(style.glow_for(_mode), 0.16))

func set_hint(message: String) -> void:
	var caption := message if not message.is_empty() else _objective
	if not _successful and _hint.text != caption:
		_hint.text = caption
		if is_node_ready():
			_fit_hint()

func celebrate(message: String) -> void:
	_successful = true
	_elapsed = 0.0
	_hint.text = message
	_fit_hint()
	set_process(true)
	queue_redraw()

func layout_safe(bounds: Rect2) -> void:
	_bounds = bounds
	if is_node_ready():
		_layout()

func _layout() -> void:
	var full := Rect2(Vector2.ZERO, size)
	var safe := full.intersection(_bounds) if _bounds.has_area() else full
	if not safe.has_area():
		return
	if not _bounds.has_area() and OS.has_feature("mobile"):
		var display := Vector2(DisplayServer.screen_get_size())
		var inset := Rect2(DisplayServer.get_display_safe_area())
		if display.x > 0 and display.y > 0 and inset.has_area():
			var ratio := size / display
			var clipped := full.intersection(Rect2(inset.position * ratio, inset.size * ratio))
			if clipped.has_area():
				safe = clipped
	var viewport_size := get_viewport_rect().size
	var pixels := maxf(0.35, minf(get_window().size.x / viewport_size.x, get_window().size.y / viewport_size.y))
	_unit = clampf(maxf(minf(safe.size.x / 1030.0, safe.size.y / 630.0), 0.77 / pixels), 0.73, 1.52)
	var margin := roundf(12.0 * _unit)
	var skip_size := Vector2(maxf(58.0 / pixels, 74 * _unit), maxf(36.0 / pixels, 39 * _unit))
	_skip.position = Vector2(safe.end.x - margin - skip_size.x, safe.position.y + margin)
	_skip.size = skip_size
	_skip.add_theme_font_size_override("font_size", roundi(16 * _unit))
	var width := minf(368 * _unit, safe.size.x - skip_size.x - 3 * margin)
	_plate = Rect2(safe.position + Vector2.ONE * margin, Vector2(maxf(width, 1), 85 * _unit))
	var text_left := _plate.position.x + 87 * _unit
	var text_width := maxf(1, _plate.end.x - text_left - 23 * _unit)
	_heading.add_theme_font_size_override("font_size", maxi(10, roundi(style.heading_size * _unit)))
	_heading.position = Vector2(text_left, _plate.position.y + 12 * _unit)
	_heading.size = Vector2(text_width, 18 * _unit)
	_hint.position = Vector2(text_left, _plate.position.y + 30 * _unit)
	_hint.size = Vector2(text_width, 37 * _unit)
	_fit_hint()
	queue_redraw()

func _fit_hint() -> void:
	if _hint.size.x < 1.0:
		return
	var font_size := maxi(13, roundi(style.hint_size * _unit))
	var minimum := maxi(11, roundi(14 * _unit))
	var single_line_width := _hint.size.x - 1.0
	while font_size > minimum and _bold.get_string_size(_hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > single_line_width:
		font_size -= 1
	_hint.add_theme_font_size_override("font_size", font_size)

func _process(delta: float) -> void:
	_elapsed += delta
	queue_redraw()
	if _elapsed >= 0.6:
		set_process(false)

func _draw() -> void:
	if not _plate.has_area():
		return
	# 左右瓷雕维持原始比例，中段留白专供长短不同的当前指令。
	var source := PLATE.get_size()
	var ratio := _plate.size.y / source.y
	var left := 208.0 * ratio
	var right := 82.0 * ratio
	draw_texture_rect_region(PLATE, Rect2(_plate.position, Vector2(left, _plate.size.y)), Rect2(0, 0, 208, source.y))
	draw_texture_rect_region(PLATE, Rect2(_plate.position + Vector2(left, 0), Vector2(maxf(1, _plate.size.x-left-right), _plate.size.y)), Rect2(208, 0, source.x-290, source.y))
	draw_texture_rect_region(PLATE, Rect2(_plate.end - Vector2(right, _plate.size.y), Vector2(right, _plate.size.y)), Rect2(source.x-82, 0, 82, source.y))
	var medallion := _plate.position + Vector2(110, 95) * ratio
	var bounce := sin(clampf(_elapsed / 0.5, 0, 1) * PI) * 0.17 if _successful else 0.0
	var side := _plate.size.y * 0.67 * (1.0 + bounce)
	draw_texture_rect(LessonStyle.badge_for(_mode), Rect2(medallion - Vector2.ONE * side / 2, Vector2.ONE * side), false)
	if _count == 1:
		return
	var mark_size := Vector2(11, 3) * _unit
	var progress := _plate.position + Vector2(_plate.size.x - (32 + 15 * _count) * _unit, 20 * _unit)
	for i in _count:
		var center := progress + Vector2(i * 15 * _unit, 0)
		var fill := style.lettering if i == _index else Color("#bead8f")
		if i < _index or (_successful and i == _index):
			fill = style.accent.darkened(0.38)
		draw_line(center, center + Vector2(mark_size.x, 0), fill, mark_size.y, true)
