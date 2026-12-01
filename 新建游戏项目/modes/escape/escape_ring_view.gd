extends Node2D

const Ring := preload("res://modes/escape/escape_ring.gdshader")
const CloudBank := preload("res://modes/escape/cloud_bank.webp")
const Layout := preload("res://arena/arena_layout.gd")
const TILE_SIDE := 160.0
var _tiles: ArrayMesh
var _surface := ShaderMaterial.new()
var _area := Vector2.ZERO
var _center := Vector2.ZERO
var _hint := CenterHint.new()
var _outline := PackedVector2Array()

func set_outline(points: PackedVector2Array) -> void:
	_outline = points
	_tiles = null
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
		if _area != data["size"]:
			_tiles = null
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
	if _area.x <= 0.0 or _area.y <= 0.0:
		return
	if _tiles == null:
		_tiles = _build_tiles()
	draw_mesh(_tiles, null)

func _build_tiles() -> ArrayMesh:
	var vertices := PackedVector2Array()
	var centers := PackedVector2Array()
	var indices := PackedInt32Array()
	var cell := Vector2.ONE * TILE_SIDE
	for y in ceili(_area.y / TILE_SIDE):
		for x in ceili(_area.x / TILE_SIDE):
			var tile := Rect2(Vector2(x, y) * TILE_SIDE, cell)
			var corners := Layout.rectangle_points(tile.intersection(Rect2(Vector2.ZERO, _area)))
			var faces: Array[PackedVector2Array] = [corners]
			if not _outline.is_empty():
				faces = Geometry2D.intersect_polygons(corners, _outline)
			for face in faces:
				var base := vertices.size()
				for index in Geometry2D.triangulate_polygon(face):
					indices.append(base + index)
				for vertex in face:
					vertices.append(vertex)
					centers.append(tile.get_center())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = centers
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_surface.set_shader_parameter("tile_reach", cell.length() * 0.5)
	return mesh
