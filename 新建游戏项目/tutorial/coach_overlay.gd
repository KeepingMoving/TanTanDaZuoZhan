extends Control
## 正式 HUD 底部的单句提示；只有紧挨瓷牌的跳过按钮拦截手势。
signal skip_requested

const LessonStyle := preload("res://tutorial/lesson_style.gd")
const FACE := preload("res://ui/fonts/CoachKuaile.woff")
const FALLBACK := preload("res://ui/fonts/NotoSansSC-Regular.woff")
const PLATE := preload("res://ui/match/score_porcelain.webp")
# 瓷牌原画为 640 × 210。花边内圈及各枚图章的可见画心均以原画像素定位。
const MEDALLION_CENTER := Vector2(119, 101)
const LEFT_CAP := 268.0
const RIGHT_CAP := 128.0
const BADGE_INK := {
	&"basic": Rect2(13, 18, 163, 156),
	&"drum": Rect2(7, 11, 227, 221),
	&"paint": Rect2(23, 37, 188, 178),
	&"escape": Rect2(8, 14, 224, 212),
}

@export var style: LessonStyle = preload("res://tutorial/lesson_style.tres")
var _mode: StringName = &"basic"
var _objective := ""
var _guide_bounds := Rect2()
var _plate := Rect2()
var _badge_rect := Rect2()
var _unit := 1.0
var _elapsed := 1.0
var _successful := false
var _hint := Label.new()
var _skip := Button.new()
var _face := FontVariation.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_face.base_font = FACE
	_face.fallbacks = [FALLBACK]
	_hint.name = "CoachHint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_font_override("font", _face)
	_hint.add_theme_color_override("font_color", style.lettering)
	_hint.add_theme_constant_override("line_spacing", 1)
	_hint.clip_text = true
	add_child(_hint)
	_skip.name = "SkipLesson"
	_skip.text = "跳过"
	_skip.accessibility_name = "跳过当前教学"
	_skip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_skip.add_theme_font_override("font", _face)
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
	_layout()
	set_process(false)

func set_stage(mode: StringName, title: String) -> void:
	_mode = mode
	_objective = title
	_successful = false
	set_hint(title)
	if is_node_ready():
		_layout()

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

func skip_contains(viewport_point: Vector2) -> bool:
	var local := _skip.get_global_transform_with_canvas().affine_inverse() * viewport_point
	return Rect2(Vector2.ZERO, _skip.size).has_point(local)

func guide_bounds() -> Rect2:
	return _guide_bounds

func guide_unit() -> float:
	return _unit

func _layout() -> void:
	var full := Rect2(Vector2.ZERO, size)
	var safe := full
	if not safe.has_area():
		return
	if OS.has_feature("mobile"):
		var display := Vector2(DisplayServer.screen_get_size())
		var inset := Rect2(DisplayServer.get_display_safe_area())
		if display.x > 0 and display.y > 0 and inset.has_area():
			var ratio := size / display
			var clipped := full.intersection(Rect2(inset.position * ratio, inset.size * ratio))
			if clipped.has_area():
				safe = clipped
	var viewport_size := get_viewport_rect().size
	var pixels := maxf(0.35, minf(get_window().size.x / viewport_size.x, get_window().size.y / viewport_size.y))
	var portrait := safe.size.x < safe.size.y
	var base := Vector2(390, 680) if portrait else Vector2(1080, 640)
	var fit := minf(safe.size.x / base.x, safe.size.y / base.y)
	_unit = minf(maxf(fit, 0.88 / pixels), safe.size.x / (318.0 if portrait else 520.0))
	var margin := 9.0 * _unit
	var skip_size := Vector2(54, 40) * _unit
	var width := minf(355.0 * _unit, safe.size.x - skip_size.x - 3 * margin)
	var height := 60.0 * _unit
	var row_left := safe.get_center().x - (width + margin + skip_size.x) * 0.5
	var top := safe.end.y - 58.0 * _unit - height
	_plate = Rect2(Vector2(row_left, top), Vector2(width, height))
	_skip.position = Vector2(_plate.end.x + margin, top + (height - skip_size.y) * 0.5)
	_skip.size = skip_size
	_skip.add_theme_font_size_override("font_size", roundi(15 * _unit))
	var safe_top := safe.position.y + minf(72 * _unit, safe.size.y * 0.18)
	_guide_bounds = Rect2(Vector2(safe.position.x, safe_top), Vector2(safe.size.x, maxf(1.0, top - margin - safe_top)))
	var ratio := height / PLATE.get_height()
	var ink: Rect2 = BADGE_INK.get(_mode, BADGE_INK[&"basic"])
	var badge_size := ink.size * (116.0 * ratio / maxf(ink.size.x, ink.size.y))
	_badge_rect = Rect2(_plate.position + MEDALLION_CENTER * ratio - badge_size * 0.5, badge_size)
	var text_left := 237.0 * ratio
	var text_right := 119.0 * ratio
	_hint.position = _plate.position + Vector2(text_left, 34.0 * ratio)
	_hint.size = Vector2(maxf(1.0, width - text_left - text_right), 134.0 * ratio)
	_fit_hint()
	queue_redraw()

func _fit_hint() -> void:
	if _hint.size.x < 1.0:
		return
	var preferred := maxi(16, roundi(style.hint_size * _unit))
	var room := _hint.size - Vector2.ONE
	var natural_width := _face.get_string_size(_hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, preferred).x
	var single := mini(preferred, floori(preferred * room.x / maxf(natural_width, 1.0)))
	var font_size := single if single >= ceili(preferred * 0.80) else preferred
	_hint.add_theme_font_size_override("font_size", font_size)
	# Label 以整行决定是否显示，实际行距还包含字体的上下留白。
	while font_size > 8 and _hint.get_visible_line_count() < _hint.get_line_count():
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
	var left := LEFT_CAP * ratio
	var right := RIGHT_CAP * ratio
	draw_texture_rect_region(PLATE, Rect2(_plate.position, Vector2(left, _plate.size.y)), Rect2(0, 0, LEFT_CAP, source.y))
	draw_texture_rect_region(PLATE, Rect2(_plate.position + Vector2(left, 0), Vector2(_plate.size.x-left-right, _plate.size.y)), Rect2(LEFT_CAP, 0, source.x-LEFT_CAP-RIGHT_CAP, source.y))
	draw_texture_rect_region(PLATE, Rect2(_plate.end - Vector2(right, _plate.size.y), Vector2(right, _plate.size.y)), Rect2(source.x-RIGHT_CAP, 0, RIGHT_CAP, source.y))
	var ink: Rect2 = BADGE_INK.get(_mode, BADGE_INK[&"basic"])
	var bounce := 0.10 * sin(clampf(_elapsed / 0.5, 0, 1) * PI) if _successful else 0.0
	var scale_factor := (_badge_rect.size.x / ink.size.x) * (1.0 + bounce)
	var badge := LessonStyle.badge_for(_mode)
	var origin := _badge_rect.get_center() - ink.get_center() * scale_factor
	draw_texture_rect(badge, Rect2(origin, badge.get_size() * scale_factor), false)
