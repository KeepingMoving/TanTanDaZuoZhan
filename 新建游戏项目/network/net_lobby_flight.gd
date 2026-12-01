extends ColorRect
## One continuous shot from the first connection attempt to the authority's start.

signal cancelled

const FlightShader := preload("res://network/net_lobby_flight.gdshader")
const Wordmark := preload("res://ui/sky/game_title.png")

var elapsed := 0.0
var _lens := ShaderMaterial.new()
var _cancel := Button.new()
var _mobile_backdrop: TextureRect

func _init(touch_web := OS.has_feature("web") and DisplayServer.is_touchscreen_available()) -> void:
	name = "MatchFlight"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if touch_web:
		_mobile_backdrop = TextureRect.new()
		_mobile_backdrop.texture = load("res://network/art/launch_canyon_mobile.webp")
		_mobile_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_mobile_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_mobile_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_mobile_backdrop)
		_mobile_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var logo := TextureRect.new()
		logo.name = "MatchTitle"
		logo.texture = Wordmark
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(logo)
		# Initialize opposite anchors first; Godot clamps left/top against them.
		logo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		logo.set_anchor_and_offset(SIDE_LEFT, 0.10, 0)
		logo.set_anchor_and_offset(SIDE_RIGHT, 0.90, 0)
		logo.set_anchor_and_offset(SIDE_TOP, 0.375, 0)
		logo.set_anchor_and_offset(SIDE_BOTTOM, 0.625, 0)
	else:
		_lens.shader = FlightShader
		_lens.set_shader_parameter("canyon", load("res://network/art/launch_canyon.webp"))
		_lens.set_shader_parameter("wordmark", Wordmark)
		material = _lens
	visibility_changed.connect(_on_visibility)
	resized.connect(_frame)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cancel.text = "取消匹配"
	_cancel.name = "cancel"
	_cancel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_cancel.pressed.connect(func() -> void: cancelled.emit())
	add_child(_cancel)
	_on_visibility()
	_frame()

func style_cancel(font: Font, normal: StyleBox, hover: StyleBox, focus: StyleBox) -> void:
	_cancel.add_theme_font_override("font", font)
	_cancel.add_theme_font_size_override("font_size", 17)
	_cancel.add_theme_color_override("font_color", Color("#fff2d2"))
	_cancel.add_theme_stylebox_override("normal", normal)
	_cancel.add_theme_stylebox_override("hover", hover)
	_cancel.add_theme_stylebox_override("pressed", hover)
	_cancel.add_theme_stylebox_override("focus", focus)

func set_cancellation(verb: String, enabled: bool) -> void:
	_cancel.name = verb
	_cancel.disabled = not enabled

func cancel_action() -> String:
	return str(_cancel.name)

func _frame() -> void:
	if _mobile_backdrop:
		_mobile_backdrop.pivot_offset = size * 0.5
	elif size.x > 0.0 and size.y > 0.0:
		_lens.set_shader_parameter("aspect", size.x / size.y)

func place_cancel(bounds: Rect2, factor: float) -> void:
	_cancel.scale = Vector2.ONE * factor
	_cancel.size = Vector2(112, 44)
	_cancel.position = bounds.end - (_cancel.size + Vector2(22, 18)) * factor

func _on_visibility() -> void:
	set_process(is_visible_in_tree())
	if not is_visible_in_tree():
		elapsed = 0.0
		if not _mobile_backdrop:
			_lens.set_shader_parameter("elapsed", elapsed)

func _process(delta: float) -> void:
	elapsed += delta
	if _mobile_backdrop:
		_mobile_backdrop.scale = Vector2.ONE * (1.0 + 0.10 * (1.0 - exp(-elapsed)))
		return
	_lens.set_shader_parameter("elapsed", elapsed)

func peel_over_game(game: Node, layer_index: int) -> void:
	# The game takes input immediately. Only the film image leaves on this overlay.
	var overlay := CanvasLayer.new()
	overlay.name = "MatchReveal"
	overlay.layer = layer_index
	game.add_child(overlay)
	var shot_time := elapsed
	_cancel.hide()
	reparent(overlay, false)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	elapsed = shot_time
	var sweep := create_tween()
	if _mobile_backdrop:
		sweep.tween_property(self, "modulate:a", 0.0, 0.30)
		sweep.tween_callback(overlay.queue_free)
		return
	_lens.set_shader_parameter("elapsed", elapsed)
	sweep.tween_method(func(progress: float) -> void: _lens.set_shader_parameter("departure", progress),
			0.0, 1.0, 0.30).set_trans(Tween.TRANS_SINE)
	sweep.tween_callback(overlay.queue_free)
