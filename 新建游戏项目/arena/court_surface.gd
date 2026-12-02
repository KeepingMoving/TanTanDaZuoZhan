extends Node2D
## The edge facing the ball is the same outline used for swept wall contacts.
const Layout := preload("res://arena/arena_layout.gd")
const Gallery := preload("res://arena/floors/variant_floors.gd")
const SURROUND := Vector2(80, 112)
const FLOORS := {
	"drum": "res://arena/floors/drum.webp",
	"paint": "res://arena/floors/paint.webp",
	"escape": "res://arena/floors/escape.webp",
}
const FROST := "res://arena/floors/drum_ice.webp"
const CLOUD_BANK := "res://modes/escape/cloud_bank.webp"
# Rail enamel and distant sky echo each floor's material.
const PALETTES := {
	"drum": [Color("#ad503b"), Color("#38766c"), Color("#424e83"), Color("#b35f79"), Color("#9f7030")],
	"paint": [Color("#568472"), Color("#39808a"), Color("#7a679b"), Color("#b76f76"), Color("#368780")],
	"escape": [Color("#678c9a"), Color("#518b92"), Color("#525d8b"), Color("#ad7f98"), Color("#568c8b")],
}
var size := Layout.ORIGINAL_SIZE:
	set(value):
		if size != value:
			size = value
			queue_redraw()
var layout_index := 0:
	set(value):
		if layout_index != value:
			layout_index = value
			queue_redraw()
var mode := "drum":
	set(value):
		if mode != value:
			mode = value
			queue_redraw()
var ice := false
var _floor_path := ""
var _variant: Texture2D
var _cloud_bank: Texture2D
var _sky_requested := false
var _sky := Node2D.new()
var _sky_faces: Array[PackedVector2Array] = []
var _sky_uvs: Array[PackedVector2Array] = []
var _sky_tint := Color.WHITE
var _sky_layout := -1
var _sky_area := Vector2.ZERO


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sky.show_behind_parent = true
	_sky.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_sky.draw.connect(_draw_sky)
	add_child(_sky)


func _fit_sky(points: PackedVector2Array, tint: Color) -> void:
	if not _sky_requested:
		_sky_requested = true
		_request_texture(CLOUD_BANK, get_tree(), _texture_ready)
	_sky.show()
	if _sky_layout != layout_index or _sky_area != size:
		_sky_layout = layout_index
		_sky_area = size
		_sky_faces.clear()
		_sky_uvs.clear()
		var sky := Rect2(Vector2.ZERO, size).grow(maxf(size.x, size.y))
		var half := sky.size * 0.5
		# Each quadrant touches the floor center, so its exterior has no polygon holes.
		for offset in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
			var quad := Rect2(sky.position + Vector2(offset) * half, half)
			for face in Geometry2D.clip_polygons(Layout.rectangle_points(quad), points):
				var uv := PackedVector2Array()
				if _cloud_bank != null:
					for vertex in face:
						uv.append((vertex - sky.position) / _cloud_bank.get_size())
				_sky_faces.append(face)
				_sky_uvs.append(uv)
		_sky.queue_redraw()
	if _sky_tint != tint:
		_sky_tint = tint
		_sky.queue_redraw()


func _draw_sky() -> void:
	for i in _sky_faces.size():
		if _sky_uvs[i].is_empty():
			_sky.draw_colored_polygon(_sky_faces[i], _sky_tint)
		else:
			_sky.draw_colored_polygon(_sky_faces[i], _sky_tint, _sky_uvs[i], _cloud_bank)


static func _request_texture(path: String, tree: SceneTree, done: Callable) -> void:
	var texture := ResourceLoader.get_cached_ref(path) as Texture2D
	if texture == null:
		if not OS.has_feature("threads"):
			texture = load(path) as Texture2D
		elif ResourceLoader.load_threaded_request(path, "Texture2D") == OK:
			while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await tree.process_frame
			# Collect every request, even when its court was freed or replaced.
			texture = ResourceLoader.load_threaded_get(path) as Texture2D
	if done.is_valid():
		done.call(path, texture)


func _texture_ready(path: String, texture: Texture2D) -> void:
	if path == CLOUD_BANK:
		_cloud_bank = texture
		_sky_layout = -1
	elif path == _floor_path:
		_variant = texture
	else:
		return
	queue_redraw()


func set_ice(enabled: bool) -> void:
	if ice != enabled:
		ice = enabled
		queue_redraw()


func _draw() -> void:
	var original := layout_index <= 0 or layout_index >= Layout.COUNT
	var path: String
	if original:
		_sky.hide()
		path = FROST if mode == "drum" and ice else FLOORS[mode]
	else:
		path = Gallery.TEXTURES[mode][layout_index - 1]
	if path != _floor_path:
		_floor_path = path
		_variant = null
		_request_texture(path, get_tree(), _texture_ready)
	if original and _variant != null:
		draw_texture_rect(_variant, Rect2(-SURROUND, size + SURROUND * 2.0), false)
		return
	var enamel: Color = PALETTES[mode][0 if original else layout_index - 1]
	var points := Layout.outline(layout_index, size)
	var uv := PackedVector2Array()
	for point in points:
		uv.append(point / size)

	# The camera can see through the star's notches and below the heart's point.
	if original:
		draw_rect(Rect2(-SURROUND, size + SURROUND * 2.0), enamel.darkened(0.45))
	else:
		_fit_sky(points, enamel.lerp(Color.WHITE, 0.27))
	var edge := points.duplicate()
	edge.append(points[0])
	# The floor covers the inner half of each rail. Its inner lip ends on the wall.
	draw_set_transform(Vector2(0, 9))
	draw_polyline(edge, Color(0.08, 0.11, 0.18, 0.34), 41.0, true)
	draw_set_transform(Vector2.ZERO)
	draw_polyline(edge, enamel.darkened(0.48), 36.0, true)
	draw_polyline(edge, Color("#e7bd72"), 29.0, true)
	draw_polyline(edge, enamel, 22.0, true)
	draw_polyline(edge, Color("#fff0cb"), 10.0, true)
	if _variant != null:
		draw_colored_polygon(points, Color.WHITE, uv, _variant)
	else:
		draw_colored_polygon(points, enamel.lightened(0.4))
	if mode == "drum" and ice:
		# Preserve the chosen map's inlay beneath the translucent frost.
		draw_colored_polygon(points, Color(0.68, 0.88, 1.0, 0.53))
		if _cloud_bank != null:
			draw_colored_polygon(points, Color(0.88, 0.97, 1.0, 0.22), uv, _cloud_bank)
	draw_polyline(edge, enamel.darkened(0.26), 2.4, true)
