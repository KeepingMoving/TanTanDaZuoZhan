extends Control
## One-shot medal ceremonies use authoritative placement, including tied places.
const MEDAL := preload("res://ui/match/finish_medal.webp")
const FINISH := preload("res://ui/match/rank_medal.gdshader")
const LENGTH := [0.0, 1.45, 1.20, 1.05, 0.0]

var tier := 4
var _age := 0.0
var _face := TextureRect.new()
var _finish := ShaderMaterial.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.texture = MEDAL
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_finish.shader = FINISH
	_face.material = _finish
	add_child(_face)
	_face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_fit)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			stop())
	_fit()
	stop()

func _fit() -> void:
	var inset := minf(size.x, size.y) * 0.085
	_face.offset_left = inset
	_face.offset_right = -inset
	_face.offset_top = inset
	_face.offset_bottom = -inset

func set_placement(placement: int) -> void:
	var next := placement if placement in [1, 2, 3] else 4
	if next != tier:
		stop()
		tier = next
		_finish.set_shader_parameter("tier", tier)
		queue_redraw()

func celebrate() -> void:
	stop()
	if tier < 4:
		set_process(true)

func stop() -> void:
	_age = 0.0
	_finish.set_shader_parameter("gleam", -1.0)
	set_process(false)
	queue_redraw()

func _process(delta: float) -> void:
	_age += delta
	var duration: float = LENGTH[tier]
	if _age >= duration:
		stop()
		return
	_finish.set_shader_parameter("gleam", _age / duration)
	queue_redraw()

func _draw() -> void:
	if not is_processing() or size.x < 2:
		return
	var t: float = _age / LENGTH[tier]
	var fade := sin(PI * t)
	var center := size * Vector2(0.5, 0.40)
	var radius := minf(size.x * 0.48, size.y * 0.38)
	match tier:
		1:
			for i in 9:
				var ray := Vector2.from_angle(TAU * i / 9.0 + t * 0.38)
				var at := center + ray * radius * (0.82 + 0.34 * t)
				draw_line(at, at + ray * radius * 0.20 * fade, Color(0.96, 0.65, 0.14, fade), 1.8, true)
				draw_circle(at + ray * radius * 0.28, 1.4 * fade, Color(1.0, 0.79, 0.24, fade), true, -1, true)
		2:
			for i in 2:
				var angle := PI * i + t * 4.0
				var color := Color(0.31, 0.71, 0.95, fade)
				draw_arc(center, radius * 1.03, angle, angle + 1.95, 22, color, 1.9, true)
				draw_circle(center + Vector2.from_angle(angle + 1.95) * radius * 1.03, 2.2, Color(0.72, 0.93, 1.0, fade), true, -1, true)
		3:
			for i in 8:
				var p := fmod(t + i * 0.137, 1.0)
				var side := -1.0 if i % 2 == 0 else 1.0
				var at := center + Vector2(side * radius * (0.77 + 0.28 * p), radius * (0.92 - 1.85 * p))
				var extent := 1.0 + 2.2 * sin(PI * p)
				draw_line(at, at + Vector2(side, -extent * 1.8), Color(0.91, 0.43, 0.22, fade), extent, true)
