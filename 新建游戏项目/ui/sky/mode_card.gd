extends Button
## The native button owns selection, focus and its accessible name. The painted scene
## inside it moves independently of the touch target.
const COVER_SHADER := preload("res://ui/sky/mode_cover.gdshader")
const Lettering := preload("res://ui/sky/mode_lettering.gd")
# Baseline of the letter bodies in source pixels, above the decorative strokes.
const FACE_BASELINES := {"drum": 219.0, "paint": 201.0, "escape": 211.0}
const COVERS := {
	"drum": {"art": preload("res://ui/sky/modes/drum.webp"), "ink": Color("#852c22"), "motif": 0},
	"paint": {"art": preload("res://ui/sky/modes/paint.webp"), "ink": Color("#552878"), "motif": 1},
	"escape": {"art": preload("res://ui/sky/modes/escape.webp"), "ink": Color("#075c66"), "motif": 2},
}

var _image := TextureRect.new()
var _surface := ShaderMaterial.new()
var _wordmark := Lettering.new()
var _transition: Tween
var _selected_amount := 0.0

func configure(id: String, title: String, group: ButtonGroup) -> void:
	name = id
	text = title
	clip_text = true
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
	_wordmark.texture = Lettering.texture_for(id)
	add_child(_wordmark)
	resized.connect(_layout)
	toggled.connect(_select)
	mouse_entered.connect(_refresh_hover)
	mouse_exited.connect(_refresh_hover)
	focus_entered.connect(_refresh_hover)
	focus_exited.connect(_refresh_hover)

func _layout() -> void:
	_surface.set_shader_parameter("card_size", size)
	var source := _wordmark.texture.get_size()
	var fit := minf(size.x * 0.86 / source.x, size.y * 0.32 / source.y)
	_wordmark.size = source * fit
	_wordmark.position = Vector2((size.x - _wordmark.size.x) * 0.5, size.y * 0.88 - FACE_BASELINES[str(name)] * fit)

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
