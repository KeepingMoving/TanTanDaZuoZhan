extends ColorRect
## One continuous shot from the first connection attempt to the authority's start.

signal cancelled

const FlightShader := preload("res://network/net_lobby_flight.gdshader")
const Canyon := preload("res://network/art/launch_canyon.webp")
const Wordmark := preload("res://ui/sky/game_title.png")

var elapsed := 0.0
var _lens := ShaderMaterial.new()
var _cancel := Button.new()

func _init() -> void:
	name = "MatchFlight"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens.shader = FlightShader
	_lens.set_shader_parameter("canyon", Canyon)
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
	if size.x > 0.0 and size.y > 0.0:
		_lens.set_shader_parameter("aspect", size.x / size.y)

func place_cancel(bounds: Rect2, factor: float) -> void:
	_cancel.scale = Vector2.ONE * factor
	_cancel.size = Vector2(112, 44)
	_cancel.position = bounds.end - (_cancel.size + Vector2(22, 18)) * factor

func _on_visibility() -> void:
	set_process(is_visible_in_tree())
	if not is_visible_in_tree():
		elapsed = 0.0
		_lens.set_shader_parameter("elapsed", elapsed)

func _process(delta: float) -> void:
	elapsed += delta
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
	_lens.set_shader_parameter("elapsed", elapsed)
	var sweep := create_tween()
	sweep.tween_method(func(progress: float) -> void: _lens.set_shader_parameter("departure", progress),
			0.0, 1.0, 0.30).set_trans(Tween.TRANS_SINE)
	sweep.tween_callback(overlay.queue_free)
