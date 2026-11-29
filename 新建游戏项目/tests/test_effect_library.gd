extends SceneTree

const Library := preload("res://vfx/effect_library.gd")
const Recipe := preload("res://vfx/effect_recipe.gd")
const Emitter := preload("res://vfx/effect_emitter.gd")

var failures := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _expect(value: bool, hint: String) -> void:
	if not value:
		failures.append(hint)

func _run() -> void:
	var emitter := Emitter.new()
	var names: Dictionary = {}
	for trigger: int in [Recipe.Trigger.TRAIL, Recipe.Trigger.BURST]:
		var entries := Library.templates(trigger)
		_expect(entries.size() >= 9, "template selection incomplete")
		for source: Recipe in entries:
			var title := source.resource_name
			_expect(not title.is_empty() and not names.has(title), "missing/duplicate title " + title)
			names[title] = true
			_expect(source.trigger == trigger, "incorrect template type " + title)
			_expect(source.glyph < Recipe.GLYPH_NAMES.size() and not source.palette.is_empty(), title)
			var snapshot: Recipe = source.duplicate(true)
			snapshot.end_scale += 0.1
			_expect(not is_equal_approx(snapshot.end_scale, source.end_scale), "template was modified " + title)
			emitter.clear()
			if trigger == Recipe.Trigger.TRAIL:
				emitter.travel(source, Vector2.ZERO, Vector2(120,0))
			else:
				emitter.burst(source, Vector2.ZERO)
			_expect(emitter.particle_count() > 0, "no particles " + title)
			emitter.advance(source.lifetime * 0.3)
			_expect(emitter.particle_count() > 0, "disappeared immediately " + title)
			emitter.advance(source.lifetime)
			_expect(emitter.particle_count() == 0, "did not expire " + title)
	var ring: Recipe = Library.IMPACTS[0].duplicate(true)
	_expect(Emitter.PUFF_FRAMES.get_size() == Vector2(Emitter.FRAME_SIZE * Emitter.FRAME_COUNT, Emitter.FRAME_SIZE * 2), "smoke/explosion flipbook layout changed")
	ring.count = 1
	ring.bend = 4.0
	ring.drag = 2.0
	ring.gravity = 0
	emitter.burst(ring, Vector2.ZERO, Vector2.RIGHT)
	_expect(is_equal_approx(emitter.particle_position(0).length(), ring.emission_radius), "emission radius lost")
	var grain = emitter._pool[0]
	var velocity: Vector2 = grain.velocity
	emitter.advance(0.1)
	_expect(is_equal_approx(velocity.angle_to(grain.velocity), 0.4), "bend does not steer velocity")
	_expect(is_equal_approx(grain.velocity.length() / velocity.length(), exp(-0.2)), "drag does not slow particles")
	_expect(grain.gradient == ring.palette, "palette not followed over life")
	emitter.clear()
	emitter.burst(Recipe.new(), Vector2.ZERO)
	_expect(emitter._pool[0].gradient.is_empty(), "previous color ramp leaked to old recipes")
	emitter.free()
	for message in failures:
		printerr(message)
	print("EFFECT_LIBRARY_ERRORS=", failures.size())
	quit(0 if failures.is_empty() else 1)
