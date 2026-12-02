extends Node2D

const FACES := {
	"drum": preload("res://arena/art/props/maple_drum.webp"),
	"paint": preload("res://arena/art/props/ink_drum.webp"),
	"escape": preload("res://arena/art/props/cloud_drum.webp"),
}
const FROST := preload("res://arena/art/props/frost_drum.webp")
const IDLE_DRUM := preload("res://arena/art/props/idle_drum.tres")
var _face: Texture2D = FACES.drum
var radius := 29.0
var _impact := 0.0
var _label_time := 0.0
var _points := 0
var _combo := 0
var _score_text: Node2D


func set_appearance(mode: String, on_ice: bool) -> void:
	var next: Texture2D = FROST if on_ice and mode == "drum" else FACES[mode]
	if next != _face:
		_face = next
		queue_redraw()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	material = IDLE_DRUM if _impact <= 0.0 else null


func reset() -> void:
	material = IDLE_DRUM
	_impact = 0.0
	_label_time = 0.0
	if _score_text:
		_score_text.hide()
	queue_redraw()


func set_radius(value: float) -> void:
	if radius == value:
		return
	radius = value
	if _label_time > 0.0:
		_place_score_text()
	queue_redraw()


func strike() -> void:
	material = null
	_impact = 1.0
	queue_redraw()


func show_points(combo: int, points: int) -> void:
	if not _score_text:
		_score_text = Node2D.new()
		_score_text.draw.connect(_draw_score_text)
		add_child(_score_text)
	_label_time = 0.66
	_points = points
	_combo = combo
	_place_score_text()
	_score_text.show()
	_score_text.queue_redraw()


func advance(delta: float) -> void:
	if _impact > 0.0:
		_impact = move_toward(_impact, 0.0, delta * 4.0)
		if _impact <= 0.0:
			material = IDLE_DRUM
		queue_redraw()
	if _label_time > 0.0:
		_label_time = maxf(0.0, _label_time - delta)
		if _label_time > 0.0:
			_place_score_text()
		else:
			_score_text.hide()


func _place_score_text() -> void:
	# The text server places the old draw_string baseline on whole local pixels.
	_score_text.position.y = floorf(-radius - 5 - (0.66 - _label_time) * 22)
	_score_text.self_modulate.a = minf(1.0, _label_time * 6.0)


func _draw() -> void:
	if _impact <= 0.0:
		# The shared material paints the existing face, rim and shadow in one quad.
		var extent := Vector2.ONE * radius * 1.2
		draw_texture_rect(_face, Rect2(-extent, extent * 2.0), false)
		return
	draw_arc(Vector2.ZERO, radius + (1.0 - _impact) * 20.0, 0, TAU, 64,
		Color(1.0, 0.96, 0.74, _impact), 3.5 * _impact, true)
	# The outer edge stays at the physical collision radius even on the ice.
	draw_circle(Vector2(0, radius * 0.08), radius + 1, Color("#4c354752"), true, -1.0, true)
	draw_circle(Vector2.ZERO, radius + 0.7, Color("#fff3d9"), true, -1.0, true)
	var half_size := Vector2(radius, radius * (1.0 - 0.075 * _impact))
	draw_texture_rect(_face, Rect2(Vector2(0, _impact * radius * 0.04) - half_size, half_size * 2.0), false)


func _draw_score_text() -> void:
	var caption := "+%d" % _points
	var font := ThemeDB.fallback_font
	var font_size := 23 if _combo > 1 else 20
	var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var origin := Vector2(-width * 0.5, 0.0)
	_score_text.draw_string_outline(font, origin, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5,
		Color(0.18, 0.31, 0.28))
	_score_text.draw_string(font, origin, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		Color(1.0, 0.95, 0.75))
