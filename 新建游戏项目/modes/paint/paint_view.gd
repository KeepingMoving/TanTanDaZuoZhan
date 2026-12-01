extends Node2D
## Each changed tile chunk replaces one tiny texture. Unchanged ink has no per-frame work.
const Board := preload("res://modes/paint/paint_board.gd")
const Ink := preload("res://modes/paint/paint_ink.gdshader")
const Layout := preload("res://arena/arena_layout.gd")

class Patch extends Node2D:
	var texture: ImageTexture
	var span: Vector2
	var scale_px: float
	var clipped := false
	var faces: Array[PackedVector2Array] = []
	var uvs: Array[PackedVector2Array] = []

	func fit_outline(outline: PackedVector2Array) -> void:
		faces.clear()
		uvs.clear()
		clipped = not outline.is_empty()
		if not clipped:
			return
		var bounds := Rect2(position, span)
		var corners := Layout.rectangle_points(bounds)
		for face in Geometry2D.intersect_polygons(corners, outline):
			var points := PackedVector2Array()
			var coords := PackedVector2Array()
			for vertex in face:
				var local := vertex - position
				points.append(local)
				coords.append(local / (texture.get_size() * scale_px))
			faces.append(points)
			uvs.append(coords)

	func _draw() -> void:
		if clipped:
			for i in faces.size():
				draw_colored_polygon(faces[i], Color.WHITE, uvs[i], texture)
		elif texture:
			draw_texture_rect_region(texture, Rect2(Vector2.ZERO, span), Rect2(Vector2.ZERO, span / scale_px))

var version := -1
var colors := PackedColorArray()
var _size := Vector2i.ZERO
var _extent := Vector2.ZERO
var _cell_size := 0
var _chunks_wide := 0
var _chunks: Dictionary[int, Patch] = {}
var _ink := ShaderMaterial.new()
var _outline := PackedVector2Array()

func set_outline(points: PackedVector2Array) -> void:
	_outline = points
	for patch in _chunks.values():
		patch.fit_outline(_outline)
		patch.queue_redraw()

func _init() -> void:
	z_index = -3
	_ink.shader = Ink

func apply_state(data: Dictionary) -> bool:
	if data.is_empty():
		return false
	var newest: int = data.revision
	if newest <= version:
		return true
	if data.full:
		for patch in _chunks.values():
			patch.free()
		_chunks.clear()
		_size = data.size
		_extent = data.extent
		_cell_size = data.cell_size
		colors = data.colors
		_chunks_wide = ceili(float(_size.x) / Board.CHUNK)
		var stride := _size.x + 2
		var raw: PackedByteArray = data.cells
		for cy in ceili(float(_size.y) / Board.CHUNK):
			for cx in _chunks_wide:
				var origin := Vector2i(cx, cy) * Board.CHUNK
				var block := PackedByteArray()
				for y in mini(Board.CHUNK, _size.y - origin.y):
					var start := (origin.y + y + 1) * stride + origin.x + 1
					block.append_array(raw.slice(start, start + mini(Board.CHUNK, _size.x - origin.x)))
				if block.count(0) + block.count(Board.OBSTACLE) < block.size():
					_update_patch(cy * _chunks_wide + cx, block)
	elif version < int(data.base):
		return false
	else:
		for key: int in data.chunks:
			_update_patch(key, data.chunks[key])
	version = newest
	return true

func _update_patch(key: int, raw: PackedByteArray) -> void:
	@warning_ignore("integer_division")
	var origin := Vector2i(key % _chunks_wide, key / _chunks_wide) * Board.CHUNK
	var count := (_size - origin).min(Vector2i.ONE * Board.CHUNK)
	var pixels := PackedByteArray()
	pixels.resize(raw.size() * 4)
	for i in raw.size():
		var num := (raw[i] & Board.OWNER) - 1
		if num < 0:
			continue
		var tint := colors[num]
		pixels[4 * i] = tint.r8
		pixels[4 * i + 1] = tint.g8
		pixels[4 * i + 2] = tint.b8
		pixels[4 * i + 3] = 218 if raw[i] & Board.TRAIL else 174
	var image := Image.create_from_data(count.x, count.y, false, Image.FORMAT_RGBA8, pixels)
	var patch := _chunks.get(key) as Patch
	if patch == null:
		patch = Patch.new()
		patch.position = Vector2(origin * _cell_size)
		patch.scale_px = _cell_size
		patch.span = Vector2(count * _cell_size).min(_extent - patch.position)
		patch.material = _ink
		patch.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(patch)
		_chunks[key] = patch
		patch.texture = ImageTexture.create_from_image(image)
		patch.fit_outline(_outline)
		patch.queue_redraw()
	else:
		patch.texture.update(image)
