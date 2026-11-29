extends ColorRect
## Enamel finish for the two match sheets and a short, bounded finale fanfare.
const Particles := preload("res://vfx/effect_emitter.gd")
const Finale := preload("res://vfx/presets/finale.tres")
const Ticket := preload("res://ui/match/match_sheet.gdshader")
const FinishPrint := preload("res://ui/match/finish_ticket.webp")

var _particles := Particles.new()
var _material := ShaderMaterial.new()
var _time := 0.0
var _second_volley := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material.shader = Ticket
	_material.set_shader_parameter("finish_print", FinishPrint)
	material = _material
	_particles.capacity = 120
	add_child(_particles)
	resized.connect(func() -> void: _material.set_shader_parameter("sheet_size", size))
	visibility_changed.connect(_on_visibility_changed)
	set_process(false)

func present(finished: bool) -> void:
	_material.set_shader_parameter("finale", finished)
	_material.set_shader_parameter("sheet_size", size)
	_particles.clear()
	_time = 0.0
	_second_volley = false
	set_process(finished)
	if finished:
		_volley()

func _volley() -> void:
	var spread := 0.46 if _second_volley else 0.74
	for side: float in [-1.0, 1.0]:
		var x := size.x * (0.94 if side > 0 else 0.06)
		var origin := Vector2(x, size.y * (0.12 if _second_volley else 0.03))
		_particles.burst(Finale, origin, Vector2(-side * spread, -1).normalized())

func _process(delta: float) -> void:
	_time += delta
	if not _second_volley and _time >= 0.23:
		_second_volley = true
		_volley()
	_particles.advance(delta)
	if _second_volley and _particles.particle_count() == 0:
		set_process(false)

func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_particles.clear()
		set_process(false)
