@tool
extends Control
## Edit a recipe in the Inspector or run this scene (F6) for a live-sized preview.
const Recipe := preload("res://vfx/effect_recipe.gd")
const Particles := preload("res://vfx/effect_emitter.gd")
const OrbitColor := Color("#304b61")
const Mint := Color("#9af4e2")

@export var recipe: Recipe:
	set(value):
		recipe = value
		replay()
@export var playing := true
@export_range(0.25, 2.0, 0.05) var playback_speed := 1.0
@export_tool_button("重播预览") var replay_action := replay
@export_tool_button("复制为独立配方") var duplicate_action := duplicate_recipe
@onready var particles: Particles = $Particles
var _elapsed := 0.0
var _position := Vector2.ZERO
var _impact_played := false

func _ready() -> void:
	resized.connect(replay)
	replay()

func duplicate_recipe() -> void:
	if recipe:
		recipe = recipe.duplicate(true)
		notify_property_list_changed()

func replay() -> void:
	_elapsed = 0.0
	_impact_played = false
	if is_node_ready():
		particles.clear()
		_position = _point(0.0)
	queue_redraw()

func _point(time: float) -> Vector2:
	var center := size * 0.5
	var span := minf(180.0, size.x * 0.32)
	if recipe and recipe.trigger == Recipe.Trigger.TRAIL:
		return center + Vector2(sin(time * 2.0) * span, -sin(time * 4.0) * span * 0.21)
	return center + Vector2(lerpf(-span, span * 0.47, 1.0 - absf(1.0 - minf(time / 0.44, 2.0))), 0)

func _process(delta: float) -> void:
	if not playing or not recipe or not is_visible_in_tree():
		return
	var step := minf(delta, 0.12) * playback_speed
	var last := _position
	_elapsed += step
	_position = _point(_elapsed)
	particles.advance(step)
	if recipe.trigger == Recipe.Trigger.TRAIL:
		particles.travel(recipe, last, _position, Mint)
	elif _elapsed >= 0.44 and not _impact_played:
		particles.burst(recipe, _point(0.44) + Vector2.RIGHT * 12, Vector2.LEFT)
		_impact_played = true
	if recipe.trigger == Recipe.Trigger.BURST and _elapsed >= maxf(1.4, recipe.lifetime + 0.65):
		replay()
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#192f43"))
	var center := size * 0.5
	var span := minf(180.0, size.x * 0.32)
	for ring in 3:
		draw_arc(center, span * (0.35 + 0.47 * ring), 0, TAU, 80, OrbitColor, 1.0, true)
	draw_line(center - Vector2(span * 1.2,0), center + Vector2(span * 1.2,0), OrbitColor, 1.0, true)
	if recipe and recipe.trigger == Recipe.Trigger.BURST:
		var contact := _point(0.44) + Vector2.RIGHT * 13.0
		draw_line(contact + Vector2.UP * 36.0, contact + Vector2.DOWN * 36.0, Mint, 2.0, true)
	draw_circle(_position, 12.0, Color("#718eac"), true, -1, true)
	draw_circle(_position + Vector2(-1.0,-1.5), 10.8, Color("#e2faf0"), true, -1, true)
	draw_circle(_position + Vector2(-3.7,-4.5), 3.4, Color.WHITE, true, -1, true)
