@tool
extends Node2D
## Bounded, pooled 2D particles. The caller supplies the clock and local coordinates.
const Recipe := preload("res://vfx/effect_recipe.gd")
const GLOW_FALLOFF := preload("res://vfx/glow_falloff.tres")
const SPARK_TEXTURE := preload("res://vfx/library/godot_vfx/spark_particle2.png")
const PUFF_FRAMES := preload("res://vfx/library/vfx_2d_free/puffs.png")
const COMPACT_MATERIAL := preload("res://vfx/compact_particles.tres")
const FRAME_SIZE := 64
const FRAME_COUNT := 8
static var _diamond := PackedVector2Array([Vector2(0,-1), Vector2(0.67,0), Vector2(0,1), Vector2(-0.67,0)])
static var _facet := PackedVector2Array([Vector2(0,-1), Vector2(0,0.5), Vector2(-0.67,0)])
static var _glint := PackedVector2Array([Vector2(0,-1), Vector2(0.24,-0.23), Vector2(0.82,0),
	Vector2(0.24,0.22), Vector2(0,1), Vector2(-0.24,0.22), Vector2(-0.82,0), Vector2(-0.24,-0.23)])
static var _star := PackedVector2Array([Vector2(0,-1),Vector2(0.27,-0.37),Vector2(0.95,-0.31),
	Vector2(0.43,0.14),Vector2(0.59,0.81),Vector2(0,0.46),Vector2(-0.59,0.81),
	Vector2(-0.43,0.14),Vector2(-0.95,-0.31),Vector2(-0.27,-0.37)])
static var _bolt := PackedVector2Array([Vector2(0.2,-1), Vector2(-0.7,0.12), Vector2(-0.08,0.12),
	Vector2(-0.28,1), Vector2(0.8,-0.27), Vector2(0.16,-0.27)])
static var _petal := PackedVector2Array([Vector2(0,1), Vector2(-0.45,0.35), Vector2(-0.66,-0.35),
	Vector2(-0.49,-0.83), Vector2(-0.14,-1), Vector2(0.02,-0.73), Vector2(0.32,-0.95),
	Vector2(0.64,-0.66), Vector2(0.6,-0.12), Vector2(0.35,0.54)])
static var _flame := PackedVector2Array([Vector2(-0.5,0.69), Vector2(-0.74,0.22), Vector2(-0.53,-0.37),
	Vector2(-0.26,-0.09), Vector2(0.17,-1.13), Vector2(0.44,-0.61), Vector2(0.4,-0.24),
	Vector2(0.67,0.05), Vector2(0.58,0.63), Vector2(0.17,0.91), Vector2(-0.22,0.9)])
static var _snow := _make_snow_lines()

static func _make_snow_lines() -> PackedVector2Array:
	var lines := PackedVector2Array()
	for i in 6:
		var arm := Vector2.UP.rotated(i * TAU / 6.0)
		lines.append_array(PackedVector2Array([Vector2.ZERO, arm, arm * 0.53, arm * 0.73 + arm.orthogonal() * 0.22,
			arm * 0.53, arm * 0.73 - arm.orthogonal() * 0.22]))
	return lines

class Grain:
	var at: Vector2
	var velocity: Vector2
	var age: float
	var life: float
	var radius: float
	var glow: float
	var angle: float
	var twist: float
	var gravity: float
	var color: Color
	var glyph: int
	var glint: bool
	var drag: float
	var bend: float
	var end_scale: float
	var pulse: float
	var gradient: PackedColorArray
	var tint: Color
	var tint_mix: float

@export_range(8, 192) var capacity := 48
# On touch devices keep each design's shape, palette and lifetime, but leave
# more room between grains so six overlapping trails can fit in a mobile frame.
var compact := false:
	set(value):
		compact = value
		material = COMPACT_MATERIAL if value else null
		queue_redraw()
const MOBILE_PARTICLES_PER_BALL := 24
var _batch: MultiMesh
var _pool: Array[Grain] = []
var _active := 0
var _remainder := 0.0
var _rng := RandomNumberGenerator.new()

func particle_count() -> int:
	return _active

func particle_position(index: int) -> Vector2:
	return _pool[index].at

func clear() -> void:
	_active = 0
	_remainder = 0.0
	queue_redraw()

func burst(recipe: Recipe, origin: Vector2, direction := Vector2.UP, tint := Color.WHITE) -> void:
	if recipe == null or recipe.trigger != Recipe.Trigger.BURST:
		return
	var total := clampi(recipe.count, 1, 48)
	if compact:
		total = maxi(1, ceili(total * 0.6))
	var arc := deg_to_rad(recipe.spread)
	for i in mini(total, _available()):
		var fraction := (i + _rng.randf_range(0.14, 0.86)) / total
		var ray := Vector2.from_angle(direction.angle() + (fraction - 0.5) * arc)
		_emit(recipe, origin + ray * recipe.emission_radius, ray, tint, i)
	queue_redraw()

func travel(recipe: Recipe, from: Vector2, to: Vector2, tint := Color.WHITE) -> void:
	if recipe == null or recipe.trigger != Recipe.Trigger.TRAIL:
		return
	var distance := from.distance_to(to)
	if distance < 0.001:
		return
	var spacing := maxf(4.0, recipe.spacing) * (1.75 if compact else 1.0)
	var direction := (to - from) / distance
	var offset := spacing - fmod(_remainder, spacing)
	# Use the newest samples during a long frame, never backfill an entire arena.
	var budget := mini(8, _available())
	var count := maxi(0, floori((distance - offset) / spacing) + 1)
	for i in range(maxi(0, count - budget), count):
		var point := from + direction * (offset + i * spacing)
		point += direction.orthogonal() * _rng.randf_range(-recipe.scatter, recipe.scatter)
		_emit(recipe, point, -direction, tint, i)
	_remainder = fmod(_remainder + distance, spacing)
	if count > 0:
		queue_redraw()

func _available() -> int:
	var limit := mini(capacity, MOBILE_PARTICLES_PER_BALL) if compact else capacity
	return maxi(0, limit - _active)

func _emit(recipe: Recipe, point: Vector2, ray: Vector2, tint: Color, index: int) -> void:
	if _active == _pool.size():
		_pool.append(Grain.new())
	var g := _pool[_active]
	_active += 1
	g.age = 0
	g.at = point
	g.glyph = recipe.glyph
	g.glint = index % 4 == 0 and recipe.trigger == Recipe.Trigger.BURST and g.glyph <= Recipe.Glyph.CONFETTI
	g.life = maxf(0.05, recipe.lifetime * _rng.randf_range(0.78, 1.0))
	g.angle = ray.angle() if g.glyph == Recipe.Glyph.COMET else _rng.randf_range(-0.6, 0.6)
	g.twist = _rng.randf_range(-recipe.spin, recipe.spin)
	g.gravity = recipe.gravity
	g.velocity = ray * recipe.speed * _rng.randf_range(0.48, 1.12)
	g.radius = maxf(1.0, recipe.particle_size * _rng.randf_range(0.65, 1.15))
	g.glow = clampf(recipe.glow, 0.0, 2.0)
	g.drag = recipe.drag
	g.bend = recipe.bend
	g.end_scale = recipe.end_scale
	g.pulse = recipe.pulse
	g.gradient = recipe.palette if recipe.color_over_life else PackedColorArray()
	g.tint = tint
	g.tint_mix = recipe.seat_tint_mix
	var color := Color.WHITE if recipe.palette.is_empty() else recipe.palette[_rng.randi_range(0, recipe.palette.size()-1)]
	g.color = color.lerp(Color(tint, color.a), recipe.seat_tint_mix)

func advance(delta: float) -> void:
	if delta <= 0.0 or _active == 0:
		return
	for i in range(_active - 1, -1, -1):
		var g := _pool[i]
		g.age += delta
		if g.age >= g.life:
			_active -= 1
			_pool[i] = _pool[_active]
			_pool[_active] = g
			continue
		g.at += g.velocity * delta
		if g.bend != 0.0:
			g.velocity = g.velocity.rotated(g.bend * delta)
		if g.drag > 0.0:
			g.velocity *= exp(-g.drag * delta)
		g.velocity.y += g.gravity * delta
		g.angle += g.twist * delta
	queue_redraw()

func _draw() -> void:
	if compact and _active > 0 and not _batch:
		_batch = MultiMesh.new()
		_batch.transform_format = MultiMesh.TRANSFORM_2D
		_batch.use_colors = true
		_batch.use_custom_data = true
		var quad := QuadMesh.new()
		quad.size = Vector2(2, 2)
		_batch.mesh = quad
	if compact and _batch:
		if _batch.instance_count < _active:
			_batch.instance_count = maxi(_active, MOBILE_PARTICLES_PER_BALL)
		_batch.visible_instance_count = _active
	for i in _active:
		var g := _pool[i]
		var t := g.age / g.life
		var color := g.color
		if not g.gradient.is_empty():
			var cursor := t * (g.gradient.size() - 1)
			var lower := floori(cursor)
			color = g.gradient[lower].lerp(g.gradient[mini(lower + 1, g.gradient.size() - 1)], cursor - lower)
			color = color.lerp(Color(g.tint, color.a), g.tint_mix)
		color.a *= smoothstep(0.0, 0.7, 1.0 - t)
		if g.pulse > 0.0:
			color.a *= 0.72 + 0.28 * cos(g.age * g.pulse * TAU)
		var size_px := g.radius * lerpf(1.0, g.end_scale, t * t)
		if compact:
			var slot := 15 if g.glint else g.glyph
			if not g.glint and g.glyph == Recipe.Glyph.MIST and g.glow == 0.0:
				slot = 16
			var halo := Recipe.glow_radius(size_px, g.glow) / size_px if g.glow > 0.0 else 0.0
			var extent := size_px * maxf(2.0, halo)
			var pose := Transform2D(g.angle, Vector2.ONE * extent, 0.0, g.at)
			var phase := 0.22 + 0.57 * absf(cos(t * 7.0 + g.twist)) if g.glyph == Recipe.Glyph.CONFETTI else t
			_batch.set_instance_transform_2d(i, pose)
			_batch.set_instance_color(i, color)
			_batch.set_instance_custom_data(i, Color(slot / 31.0, phase, halo / 4.0, g.glow * 0.5))
			continue
		var gleam := Color(Color.FLORAL_WHITE, color.a * 0.90)
		draw_set_transform(g.at, g.angle, Vector2.ONE * size_px)
		if g.glow > 0.0:
			var halo := Vector2.ONE * Recipe.glow_radius(size_px, g.glow) / size_px
			draw_texture_rect(GLOW_FALLOFF, Rect2(-halo, halo * 2.0), false, Color(color, color.a * g.glow * 0.45))
		if g.glint:
			draw_colored_polygon(_glint, color.lightened(0.32))
			continue
		match g.glyph:
			Recipe.Glyph.MIST:
				draw_circle(Vector2.ZERO, 1.0, color, true, -1, true)
			Recipe.Glyph.STAR:
				draw_colored_polygon(_star, color.darkened(0.33))
				draw_set_transform(g.at, g.angle, Vector2.ONE * size_px * 0.79)
				draw_colored_polygon(_star, color)
			Recipe.Glyph.COMET:
				draw_set_transform(g.at, g.angle + PI * 0.5, Vector2(size_px, size_px * 2.0))
				draw_colored_polygon(_diamond, color)
				draw_colored_polygon(_facet, gleam)
			Recipe.Glyph.PEARL:
				draw_circle(Vector2.ZERO, 1.0, color, true, -1, true)
				draw_arc(Vector2.ZERO, 0.82, 3.25, 4.95, 8, gleam, 1.0 / size_px, true)
			Recipe.Glyph.PRISM:
				draw_colored_polygon(_diamond, color)
				draw_colored_polygon(_facet, gleam)
			Recipe.Glyph.CONFETTI:
				var width := 0.22 + 0.57 * absf(cos(t * 7.0 + g.twist))
				draw_rect(Rect2(-width, -1.0, width * 2.0, 2.0), color)
				draw_rect(Rect2(-width, -1.0, width * 2.0, 0.32), gleam)
			Recipe.Glyph.RING:
				draw_arc(Vector2.ZERO, 0.86, 0, TAU, 26, color, 0.18, true)
				draw_arc(Vector2.ZERO, 0.86, 3.55, 4.45, 7, gleam, 0.12, true)
			Recipe.Glyph.BOLT:
				draw_colored_polygon(_bolt, color)
				draw_line(Vector2(-0.29,-0.02), Vector2(0.22,-0.58), gleam, 0.1, true)
			Recipe.Glyph.PETAL:
				draw_colored_polygon(_petal, color)
				draw_line(Vector2(0,0.73), Vector2(0.19,-0.36), gleam, 0.08, true)
			Recipe.Glyph.SNOWFLAKE:
				draw_multiline(_snow, color, 0.17, true)
				draw_circle(Vector2.ZERO, 0.19, gleam)
			Recipe.Glyph.NOTE:
				draw_circle(Vector2(-0.26,0.52), 0.38, color, true, -1, true)
				draw_line(Vector2(0.02,0.54), Vector2(0.02,-0.92), color, 0.2, true)
				draw_line(Vector2(0.02,-0.84), Vector2(0.72,-0.58), color, 0.25, true)
			Recipe.Glyph.FLAME:
				draw_colored_polygon(_flame, color)
				draw_circle(Vector2(0.01,0.41), 0.27, gleam, true, -1, true)
			Recipe.Glyph.SPARK_SPRITE:
				draw_texture_rect(SPARK_TEXTURE, Rect2(-1,-1,2,2), false, color)
			Recipe.Glyph.SMOKE_FRAMES, Recipe.Glyph.EXPLOSION_FRAMES:
				var frame := mini(floori(t * FRAME_COUNT), FRAME_COUNT - 1)
				var row := 0 if g.glyph == Recipe.Glyph.SMOKE_FRAMES else 1
				var region := Rect2(frame * FRAME_SIZE, row * FRAME_SIZE, FRAME_SIZE, FRAME_SIZE)
				draw_texture_rect_region(PUFF_FRAMES, Rect2(-1,-1,2,2), region, color)
	if compact and _active > 0:
		draw_multimesh(_batch, null)
	else:
		draw_set_transform(Vector2.ZERO)
