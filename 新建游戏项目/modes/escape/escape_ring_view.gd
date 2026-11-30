extends Node2D

const Ring := preload("res://modes/escape/escape_ring.gdshader")
const CloudBank := preload("res://modes/escape/cloud_bank.webp")
var _surface := ShaderMaterial.new()
var _area := Vector2.ZERO
var _center := Vector2.ZERO
var _hint := CenterHint.new()
var _outline := PackedVector2Array()

func set_outline(points: PackedVector2Array) -> void:
	_outline = points
	_surface.set_shader_parameter("rectangular", false)
	queue_redraw()

class CenterHint extends Node2D:
	var center := Vector2.ZERO
	var _point := Vector2.INF
	var _heading := Vector2.ZERO
	var _scale := 1.0

	func _process(_delta: float) -> void:
		var canvas := get_global_transform_with_canvas()
		var screen := get_viewport_rect()
		var target := canvas * center
		if screen.grow(-22).has_point(target):
			if _point.is_finite():
				_point = Vector2.INF
				queue_redraw()
			return
		var direction := screen.get_center().direction_to(target)
		var half := (screen.size * 0.5 - Vector2(50, 105)).max(Vector2.ONE)
		var edge := minf(half.x / maxf(0.00001, absf(direction.x)), half.y / maxf(0.00001, absf(direction.y)))
		_point = canvas.affine_inverse() * (screen.get_center() + direction * edge)
		_heading = direction
		_scale = 1.0 / maxf(canvas.x.length(), 0.01)
		queue_redraw()

	func _draw() -> void:
		if not _point.is_finite():
			return
		draw_set_transform(_point, _heading.angle(), Vector2.ONE * _scale)
		draw_circle(Vector2.ZERO, 16.0, Color("#fff2c9"), true, -1, true)
		draw_circle(Vector2.ZERO, 16.0, Color("#4e938c"), false, 2.0, true)
		draw_colored_polygon(PackedVector2Array([Vector2(-6,-7), Vector2(9,0), Vector2(-6,7), Vector2(-2,0)]), Color("#226e69"))

func _init() -> void:
	z_index = -2
	_surface.shader = Ring
	_surface.set_shader_parameter("cloud_bank", CloudBank)
	material = _surface
	_hint.z_index = 6
	add_child(_hint)

func apply_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	if _area != data["size"] or _center != data.center:
		_area = data["size"]
		_center = data.center
		_hint.center = _center
		_surface.set_shader_parameter("ring_center", _center)
		_surface.set_shader_parameter("court_size", _area)
		queue_redraw()
	_surface.set_shader_parameter("ring_radius", float(data.radius))
	_surface.set_shader_parameter("preview_radius", float(data.next_radius))
	_surface.set_shader_parameter("show_preview", data.phase != "open" and data.radius > 0.0)

func _draw() -> void:
	if not _outline.is_empty():
		draw_colored_polygon(_outline, Color.WHITE)
	elif _area.x > 0.0:
		draw_rect(Rect2(Vector2.ZERO, _area), Color.WHITE)
