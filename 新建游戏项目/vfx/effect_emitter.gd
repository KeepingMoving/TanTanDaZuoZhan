@tool
extends Node2D
## Bounded, pooled 2D particles. The caller supplies the clock and local coordinates.
const Recipe := preload("res://vfx/effect_recipe.gd")
const GLOW_FALLOFF := preload("res://vfx/glow_falloff.tres")
static var _diamond := PackedVector2Array([Vector2(0,-1), Vector2(0.67,0), Vector2(0,1), Vector2(-0.67,0)])
static var _facet := PackedVector2Array([Vector2(0,-1), Vector2(0,0.5), Vector2(-0.67,0)])
static var _glint := PackedVector2Array([Vector2(0,-1), Vector2(0.24,-0.23), Vector2(0.82,0),
	Vector2(0.24,0.22), Vector2(0,1), Vector2(-0.24,0.22), Vector2(-0.82,0), Vector2(-0.24,-0.23)])
static var _star := PackedVector2Array([Vector2(0,-1),Vector2(0.27,-0.37),Vector2(0.95,-0.31),
	Vector2(0.43,0.14),Vector2(0.59,0.81),Vector2(0,0.46),Vector2(-0.59,0.81),
	Vector2(-0.43,0.14),Vector2(-0.95,-0.31),Vector2(-0.27,-0.37)])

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

@export_range(8, 192) var capacity := 48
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
	var arc := deg_to_rad(recipe.spread)
	for i in mini(total, capacity - _active):
		var fraction := (i + _rng.randf_range(0.14, 0.86)) / total
		var ray := Vector2.from_angle(direction.angle() + (fraction - 0.5) * arc)
		_emit(recipe, origin, ray, tint, i)
	queue_redraw()

func travel(recipe: Recipe, from: Vector2, to: Vector2, tint := Color.WHITE) -> void:
	if recipe == null or recipe.trigger != Recipe.Trigger.TRAIL:
		return
	var distance := from.distance_to(to)
	if distance < 0.001:
		return
	var spacing := maxf(4.0, recipe.spacing)
	var direction := (to - from) / distance
	var offset := spacing - fmod(_remainder, spacing)
	# Use the newest samples during a long frame, never backfill an entire arena.
	var budget := mini(8, maxi(0, capacity - _active))
	var count := maxi(0, floori((distance - offset) / spacing) + 1)
	for i in range(maxi(0, count - budget), count):
		var point := from + direction * (offset + i * spacing)
		point += direction.orthogonal() * _rng.randf_range(-recipe.scatter, recipe.scatter)
		_emit(recipe, point, -direction, tint, i)
	_remainder = fmod(_remainder + distance, spacing)
	if count > 0:
		queue_redraw()

func _emit(recipe: Recipe, point: Vector2, ray: Vector2, tint: Color, index: int) -> void:
	if _active == _pool.size():
		_pool.append(Grain.new())
	var g := _pool[_active]
	_active += 1
	g.age = 0
	g.at = point
	g.glyph = recipe.glyph
	g.glint = index % 4 == 0 and recipe.trigger == Recipe.Trigger.BURST
	g.life = maxf(0.05, recipe.lifetime * _rng.randf_range(0.78, 1.0))
	g.angle = ray.angle() if g.glyph == Recipe.Glyph.COMET else _rng.randf_range(-0.6, 0.6)
	g.twist = _rng.randf_range(-recipe.spin, recipe.spin)
	g.gravity = recipe.gravity
	g.velocity = ray * recipe.speed * _rng.randf_range(0.48, 1.12)
	g.radius = maxf(1.0, recipe.particle_size * _rng.randf_range(0.65, 1.15))
	g.glow = clampf(recipe.glow, 0.0, 2.0)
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
		g.velocity.y += g.gravity * delta
		g.angle += g.twist * delta
	queue_redraw()

func _draw() -> void:
	for i in _active:
		var g := _pool[i]
		var t := g.age / g.life
		var color := g.color
		color.a *= smoothstep(0.0, 0.7, 1.0 - t)
		var size_px := g.radius * lerpf(1.0, 0.35, t * t)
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
	draw_set_transform(Vector2.ZERO)
