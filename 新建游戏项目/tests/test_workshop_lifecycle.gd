extends SceneTree
## A scene already open in the editor can still have the original root-level emitter.
const Workshop := preload("res://vfx/effect_workshop.gd")
const Emitter := preload("res://vfx/effect_emitter.gd")
const Prism := preload("res://vfx/presets/prism_impact.tres")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var scene := Workshop.new()
	scene.recipe = Prism
	var old_particles := Emitter.new()
	old_particles.name = "Particles"
	scene.add_child(old_particles)
	root.add_child(scene)
	await process_frame
	var preview := scene.find_child("Preview", true, false)
	var studio := scene.get_node_or_null("Studio")
	var valid := preview != null and studio != null and scene.particles != null
	if valid:
		# Tool script references can reset after the panel has moved Preview into its own container.
		scene.set("_preview", null)
		scene.set("_studio", null)
		scene._process(0.016)
		valid = scene.get("_preview") == preview and scene.get("_studio") == studio
		scene.playing = false
		scene._sample()
		valid = valid and scene.particles.particle_count() > 0 and scene.find_children("Preview", "", true, false).size() == 1
	scene.free()
	print("WORKSHOP_LIFECYCLE_ERRORS=", int(not valid))
	quit(0 if valid else 1)
