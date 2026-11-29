@tool
extends Control
## The workshop renders the production emitter against a scale reference.
const Recipe := preload("res://vfx/effect_recipe.gd")
const Authoring := preload("res://vfx/workshop_resources.gd")
const Particles := preload("res://vfx/effect_emitter.gd")
const Mint := Color("#9df6d7")

var particles: Particles:
	get:
		if not is_instance_valid(particles):
			particles = get_node_or_null("Particles") as Particles
			if particles == null:
				particles = Particles.new()
				particles.name = "Particles"
				add_child(particles)
		return particles
var recipe: Recipe:
	set(value):
		recipe = Authoring.live_recipe(value)
var paused := false
var zoom_override := 0.0
var _elapsed := 0.0
var _position := Vector2.ZERO
var _impact_played := false
var _backdrop := GradientTexture2D.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color("#1a404b"), Color("#142339"), Color("#101b30")])
	gradient.offsets = PackedFloat32Array([0.0, 0.68, 1.0])
	_backdrop.gradient = gradient
	_backdrop.fill = GradientTexture2D.FILL_RADIAL
	_backdrop.fill_from = Vector2(0.52, 0.50)
	_backdrop.fill_to = Vector2(1.0, 0.08)
	_backdrop.width = 192
	_backdrop.height = 128
	resized.connect(_on_resized)
	replay()

func _on_resized() -> void:
	replay()
	if paused and recipe:
		sample_now()

func replay() -> void:
	_elapsed = 0.0
	_impact_played = false
	if is_instance_valid(particles):
		particles.clear()
		var zoom := _zoom()
		particles.position = size * 0.5 * (1.0 - zoom)
		particles.scale = Vector2.ONE * zoom
	_position = _point(0.0)
	queue_redraw()

func _zoom() -> float:
	return zoom_override if zoom_override > 0.0 else clampf(minf(size.x / 420.0, size.y / 170.0), 1.0, 2.2)

func _point(time: float) -> Vector2:
	# A container may deliver its first resize one idle frame after the scene starts.
	var extent := size if size.x > 0 and size.y > 0 else Vector2(360, 208)
	var center := extent * 0.5
	var span := minf(170.0, extent.x * 0.31 / _zoom())
	if recipe and recipe.trigger == Recipe.Trigger.TRAIL:
		return center + Vector2(sin(time * 2.0) * span, -sin(time * 4.0) * minf(extent.y * 0.18 / _zoom(), span * 0.25))
	return center + Vector2(lerpf(-span, span * 0.47, 1.0 - absf(1.0 - minf(time / 0.44, 2.0))), 0)

func sample_now() -> void:
	if recipe and recipe.trigger == Recipe.Trigger.BURST:
		particles.clear()
		_elapsed = 0.44
		_position = _point(_elapsed)
		particles.burst(recipe, _position + Vector2.RIGHT * 12, Vector2.LEFT)
		particles.advance(minf(0.085, recipe.lifetime * 0.2))
		_impact_played = true
		queue_redraw()
	elif recipe and recipe.trigger == Recipe.Trigger.TRAIL:
		# A sparse trail may need more than 0.2 seconds to reach its first sample.
		replay()
		for frame in 90:
			advance(1.0 / 60.0)
			if frame >= 11 and particles.particle_count() > 0:
				break

func advance(delta: float) -> void:
	if not recipe:
		return
	var last := _position
	_elapsed += delta
	_position = _point(_elapsed)
	particles.advance(delta)
	if recipe.trigger == Recipe.Trigger.TRAIL:
		particles.travel(recipe, last, _position, Mint)
	elif _elapsed >= 0.44 and not _impact_played:
		particles.burst(recipe, _point(0.44) + Vector2.RIGHT * 12, Vector2.LEFT)
		_impact_played = true
	if recipe.trigger == Recipe.Trigger.BURST and _elapsed >= maxf(1.4, recipe.lifetime + 0.65):
		replay()
	queue_redraw()

func _draw() -> void:
	if not _backdrop.gradient or size.x < 4 or size.y < 4:
		return
	draw_texture_rect(_backdrop, Rect2(Vector2.ZERO, size), false)
	var center := size * 0.5
	var radius := minf(size.y * 0.34, size.x * 0.26)
	var grid := Color("#8dbfcb17")
	for x in range(int(fmod(center.x, 25.0)), int(size.x), 25):
		for y in range(int(fmod(center.y, 25.0)), int(size.y), 25):
			draw_circle(Vector2(x, y), 0.8, grid)
	for r in [0.53, 1.0]:
		draw_arc(center, radius * r, 0, TAU, 96, Color("#99e0d71d"), 1.0, true)
	draw_line(Vector2(12, center.y), Vector2(size.x - 12, center.y), Color("#99e0d714"), 1)
	for corner: Vector2 in [Vector2(1,1), Vector2(-1,1), Vector2(1,-1), Vector2(-1,-1)]:
		var point := center - (center - Vector2(14,14)) * corner
		draw_line(point, point + Vector2(11 * corner.x, 0), Color("#a8e1dd75"), 1.0)
		draw_line(point, point + Vector2(0, 11 * corner.y), Color("#a8e1dd75"), 1.0)
	var zoom := _zoom()
	draw_set_transform(center * (1.0 - zoom), 0.0, Vector2.ONE * zoom)
	if recipe and recipe.trigger == Recipe.Trigger.BURST:
		var contact := _point(0.44) + Vector2.RIGHT * 12.0
		var length := minf(34.0, size.y * 0.22)
		var face := Color("#9ce5dc91")
		draw_line(contact + Vector2.UP * length, contact + Vector2.DOWN * length, face, 2.0, true)
		draw_line(contact + Vector2(5, -length + 6), contact + Vector2(5, length - 6), Color("#7cc7c73a"), 2.0)
	draw_circle(_position, 15.0, Color("#84e7c642"), true, -1, true)
	draw_circle(_position, 12.0, Color("#548893"), true, -1, true)
	draw_circle(_position + Vector2(-0.8,-1.2), 10.7, Color("#b9ece0"), true, -1, true)
	draw_circle(_position + Vector2(-3.9,-4.8), 3.4, Color("#f9fff2"), true, -1, true)
