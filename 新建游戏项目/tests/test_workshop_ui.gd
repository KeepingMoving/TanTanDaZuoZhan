extends SceneTree
## Drive the F6 controls. Published test products belong in the publisher's isolated fixture.
const Workshop := preload("res://vfx/effect_workshop.tscn")
const Recipe := preload("res://vfx/effect_recipe.gd")
const Prism := preload("res://vfx/presets/prism_impact.tres")
var scene: Control
var errors := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1152, 648)
	scene = Workshop.instantiate()
	root.add_child(scene)
	await _settle()
	var draft: Recipe = scene.get("recipe")
	var original_count: int = Prism.count
	_check(draft != Prism and draft.trigger == Recipe.Trigger.BURST, "initial editable copy")
	await _click(_control("PublishButton"))
	_check(_control("PublishStatus").is_visible_in_tree() and
			(_control("PublishStatus") as Label).text.contains("名称"), "empty name gets inline feedback")
	var price := _control("ProductPrice") as SpinBox
	price.get_line_edit().text = "72"
	price.apply()
	_check(price.value == 72, "typed price is committed")
	await _click(_control("Palette3"))
	_check(draft.palette[0] == Color("#ff8062") and Prism.palette != draft.palette, "fire palette only changes draft")
	var slider := _control("Count") as HSlider
	await _click(slider, Vector2(0.94, 0.5))
	_check(draft.count > original_count and Prism.count == original_count, "mouse slider changes particle count")
	await _click(_control("Playback"))
	var glow := _control("Glow") as HSlider
	await _click(glow, Vector2(0.72, 0.5))
	_check(not scene.get("playing") and draft.glow > 1.0 and scene.get("particles").particle_count() > 0,
			"a paused preview shows changes immediately")
	await _click(_control("ResetRecipe"))
	draft = scene.get("recipe")
	_check(draft.count == original_count and draft.glow == Prism.glow and draft.palette == Prism.palette,
			"reset restores template; custom colors and spin do not persist")
	await _click(_control("TrailTab"))
	draft = scene.get("recipe")
	_check(draft.trigger == Recipe.Trigger.TRAIL and _control("Spacing").is_visible_in_tree()
			and not _control("Count").is_visible_in_tree(), "trail tab uses distance controls")
	var templates := _control("Template") as OptionButton
	var first := templates.get_item_text(0)
	templates.select(0)
	templates.item_selected.emit(0)
	_check(first == "基础尾迹" and scene.get("recipe").glyph == Recipe.Glyph.MIST, "choose an actual shop template")
	root.size = Vector2i(420, 720)
	for i in 6: await process_frame
	var page := _control("PageScroll") as ScrollContainer
	_check(page.get_v_scroll_bar().max_value > page.size.y and
			_control("PublishButton").get_global_rect().position.y > _control("Spin").get_global_rect().position.y,
			"narrow layout orders preview, parameters, then publication")
	page.ensure_control_visible(_control("PublishButton"))
	await _settle()
	_check(root.get_visible_rect().encloses(_control("PublishButton").get_global_rect()), "publish reachable on small window")
	scene.free()
	for failure in errors:
		printerr(failure)
	print("WORKSHOP_UI_ERRORS=", errors.size())
	quit(0 if errors.is_empty() else 1)

func _control(key: String) -> Control:
	return scene.find_child(key, true, false) as Control

func _click(control: Control, fraction := Vector2(0.5, 0.5)) -> void:
	var point := control.get_global_rect().position + control.size * fraction
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)
	await _settle()

func _settle() -> void:
	for frame in 3:
		await process_frame

func _check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
