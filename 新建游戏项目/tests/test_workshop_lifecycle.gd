extends SceneTree
## A scene already open in the editor can still have the original root-level emitter.
const Workshop := preload("res://vfx/effect_workshop.gd")
const Emitter := preload("res://vfx/effect_emitter.gd")
const Prism := preload("res://vfx/presets/prism_impact.tres")
const Catalog := preload("res://cosmetics/catalog.tres")
var errors := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await _legacy_layout()
	await _missing_data()
	for failure in errors:
		printerr(failure)
	print("WORKSHOP_LIFECYCLE_ERRORS=", errors.size())
	quit(0 if errors.is_empty() else 1)

func _legacy_layout() -> void:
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
		var name_field := studio.find_child("ProductName", true, false) as LineEdit
		name_field.text = "未保存的花火"
		name_field.text_changed.emit(name_field.text)
		scene.hide()
		# Tool script references can reset after the panel has moved Preview into its own container.
		scene.set("_preview", null)
		scene.set("_studio", null)
		scene.show()
		scene._process(0.016)
		valid = scene.get("_preview") == preview and scene.get("_studio") == studio
		valid = valid and name_field.text == "未保存的花火"
		scene.playing = false
		scene._sample()
		valid = valid and scene.particles.particle_count() > 0 and scene.find_children("Preview", "", true, false).size() == 1
	scene.free()
	if not valid:
		errors.append("legacy scene failed to rebind its preview or lost a healthy pending draft")

func _missing_data() -> void:
	# During editor import the scene recipe and store offers may both be unavailable.
	var catalog := Catalog
	var original := catalog.products.duplicate()
	catalog.products.clear()
	var scene := Workshop.new()
	scene.playing = false
	root.add_child(scene)
	await process_frame
	_check_panel(scene, "missing scene recipe and catalog")
	catalog.products.assign(original)
	var studio := scene.get_node("Studio")
	# An editor script reload can leave the controls in place while their script state is cleared.
	studio.set("draft", null)
	studio.set("_built", false)
	for tick in 5:
		await process_frame
	_check_panel(scene, "paused panel after script reload")
	scene.free()

func _check_panel(scene: Workshop, condition: String) -> void:
	var studio := scene.get_node_or_null("Studio")
	var selector := scene.find_child("Template", true, false) as OptionButton
	var view := scene.find_child("Preview", true, false)
	if not selector or selector.selected < 0 or selector.item_count < 9:
		errors.append(condition + ": built-in templates must be selectable")
	if not scene.find_child("Color0", true, false):
		errors.append(condition + ": no color picker for the active palette")
	if not studio or not scene.recipe or not view or studio.get("draft") != scene.recipe or view.get("recipe") != scene.recipe:
		errors.append(condition + ": renderer and controls must share one editable recipe")
