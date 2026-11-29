extends Button
## The native button owns selection, focus and its accessible name. The painted scene
## inside it moves independently of the touch target.
const COVER_SHADER := preload("res://ui/sky/mode_cover.gdshader")
const COVERS := {
	"drum": {"art": preload("res://ui/sky/modes/drum.webp"), "ink": Color("#852c22"), "motif": 0},
	"paint": {"art": preload("res://ui/sky/modes/paint.webp"), "ink": Color("#552878"), "motif": 1},
	"escape": {"art": preload("res://ui/sky/modes/escape.webp"), "ink": Color("#075c66"), "motif": 2},
}

var _image := TextureRect.new()
var _surface := ShaderMaterial.new()
var _caption := Label.new()
var _transition: Tween
var _selected_amount := 0.0

func configure(id: String, title: String, font: Font, group: ButtonGroup) -> void:
	name = id
	text = title
	accessibility_name = title
	toggle_mode = true
	button_group = group
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var cover: Dictionary = COVERS.get(id, COVERS.drum)
	var ink: Color = cover.ink
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		add_theme_color_override(state, Color.TRANSPARENT)
	_surface.shader = COVER_SHADER
	_surface.set_shader_parameter("ink", ink)
	_surface.set_shader_parameter("motif", cover.motif)
	_image.texture = cover.art
	_image.material = _surface
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_image)
	_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_caption.text = title
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.add_theme_font_override("font", font)
	_caption.add_theme_color_override("font_color", Color("#fffdf2"))
	_caption.add_theme_color_override("font_outline_color", ink.darkened(0.38))
	_caption.add_theme_constant_override("outline_size", 3)
	_caption.add_theme_color_override("font_shadow_color", Color("#20131b9c"))
	_caption.add_theme_constant_override("shadow_offset_y", 2)
	_caption.add_theme_constant_override("shadow_offset_x", 0)
	add_child(_caption)
	resized.connect(_layout)
	toggled.connect(_select)
	mouse_entered.connect(_refresh_hover)
	mouse_exited.connect(_refresh_hover)
	focus_entered.connect(_refresh_hover)
	focus_exited.connect(_refresh_hover)

func _layout() -> void:
	_surface.set_shader_parameter("card_size", size)
	_caption.position = Vector2(2, size.y * 0.68)
	_caption.size = Vector2(maxf(0, size.x - 4), size.y * 0.27)
	_caption.add_theme_font_size_override("font_size", roundi(clampf(size.x * 0.19, 16, 33)))

func _select(pressed_now: bool) -> void:
	if _transition:
		_transition.kill()
	var target := 1.0 if pressed_now else 0.0
	if not is_visible_in_tree():
		_set_amount(target)
		return
	_transition = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_transition.tween_method(_set_amount, _selected_amount, target, 0.17)

func _set_amount(value: float) -> void:
	_selected_amount = value
	_surface.set_shader_parameter("selected", value)

func _refresh_hover() -> void:
	_surface.set_shader_parameter("pointed", 1.0 if has_focus() or is_hovered() else 0.0)
