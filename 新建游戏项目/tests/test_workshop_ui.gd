extends SceneTree
## Drive the F6 controls. Published test products belong in the publisher's isolated fixture.
const Workshop := preload("res://vfx/effect_workshop.tscn")
const Recipe := preload("res://vfx/effect_recipe.gd")
const Prism := preload("res://vfx/presets/prism_impact.tres")
const Catalog := preload("res://cosmetics/catalog.tres")
const Publisher := preload("res://vfx/workshop_publisher.gd")
var scene: Control
var errors := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var catalog := Catalog
	var original_directory: String = catalog.published_directory
	var fixture := "user://workshop-ui-" + Crypto.new().generate_random_bytes(8).hex_encode()
	catalog.published_directory = fixture
	Catalog.refresh_published()
	root.size = Vector2i(1152, 648)
	scene = Workshop.instantiate()
	root.add_child(scene)
	await _settle()
	var draft: Recipe = scene.get("recipe")
	var preview := scene.find_child("Preview", true, false)
	var original_count: int = Prism.count
	_check(draft != Prism and draft.trigger == Recipe.Trigger.BURST, "initial editable copy")
	var selector := _control("Template") as OptionButton
	var gallery_names := PackedStringArray()
	for index in selector.item_count:
		gallery_names.append(selector.get_item_text(index))
	for title: String in ["鼓浪破空", "星河礼赞"]:
		_check(gallery_names.count(title) == 1 and title + "（原模板）" not in gallery_names,
				"factory shop recipe must have exactly one gallery card: " + title)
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
	_check(preview.get("recipe") == draft and scene.get("particles").particle_count() == draft.count,
			"playing preview immediately emits the selected number of particles")
	await _click(_control("Playback"))
	var glow := _control("Glow") as HSlider
	await _click(glow, Vector2(0.72, 0.5))
	_check(not scene.get("playing") and draft.glow > 1.0 and scene.get("particles").particle_count() > 0,
			"a paused preview shows changes immediately")
	await _edit_custom_color(draft)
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
	var trail: Recipe = preview.get("recipe")
	var chip := _control("Color0") as ColorPickerButton
	var emitter = scene.get("particles")
	if trail and chip and trail.palette.size() == 1 and emitter.particle_count() > 0:
		var previous: Color = emitter._pool[0].color
		await _pick_color(chip, Color("#ea184b"))
		_check(emitter.particle_count() > 0 and emitter._pool[0].color != previous
				and trail.palette[0] == Color("#ea184b"), "seat-tinted trail renders the new custom color")
	else:
		errors.append("basic trail is missing its one-color picker or live sample")
	var spacing := _control("Spacing") as HSlider
	spacing.value = spacing.max_value
	_check(scene.get("recipe").spacing == 80.0 and scene.get("particles").particle_count() > 0,
			"sparse trail remains visible after editing spacing while paused")
	await _click(_control("BrowseTemplates"))
	var gallery := _control("TemplateGallery")
	_check(gallery.is_visible_in_tree() and gallery.get_child_count() >= 11, "trail gallery shows shop and studio samples")
	var last_sample := gallery.get_child(gallery.get_child_count() - 1) as Button
	var sample_name := last_sample.accessibility_name
	await _click(last_sample)
	_check(not gallery.visible and templates.get_item_text(templates.selected) == sample_name, "preview card applies the chosen recipe")
	_check(preview.get("recipe") == scene.get("recipe") and scene.get("particles").particle_count() > 0,
			"choosing a library trail replaces the paused preview sample")
	await _click(_control("AdvancedParameters"))
	var bend := _control("Bend") as HSlider
	bend.value = 6
	var gradient := _control("ColorMode") as OptionButton
	gradient.select(1)
	gradient.item_selected.emit(1)
	_check(scene.get("recipe").bend == 6 and scene.get("recipe").color_over_life, "advanced motion and gradient edit the active recipe")
	await _click(_control("AdvancedParameters"))
	await _manage_product()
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
	catalog.published_directory = original_directory
	Catalog.refresh_published()
	_remove_fixture(fixture)
	for failure in errors:
		printerr(failure)
	print("WORKSHOP_UI_ERRORS=", errors.size())
	quit(0 if errors.is_empty() else 1)

func _control(key: String) -> Control:
	return scene.find_child(key, true, false) as Control

func _click(control: Control, fraction := Vector2(0.5, 0.5)) -> void:
	var scroll := _control("PageScroll") as ScrollContainer
	await _settle()
	scroll.ensure_control_visible(control)
	await _settle()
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

func _edit_custom_color(draft: Recipe) -> void:
	await _click(_control("AdvancedParameters"))
	var mode := _control("ColorMode") as OptionButton
	mode.select(1)
	mode.item_selected.emit(1)
	var seat_tint := _control("SeatTint") as HSlider
	seat_tint.value = 1
	var chip := _control("Color0") as ColorPickerButton
	if not chip:
		errors.append("missing custom color picker")
		return
	var color := Color("#0bcc4a")
	await _pick_color(chip, color)
	var emitter = scene.get("particles")
	_check(chip.color == color and draft.palette[0] == color and emitter.particle_count() > 0
			and emitter._pool[0].gradient == draft.palette and emitter._pool[0].tint_mix < 1.0
			and seat_tint.value == draft.seat_tint_mix, "custom picker color reaches the paused particle sample despite full seat tint")
	await _click(_control("AdvancedParameters"))

func _pick_color(chip: ColorPickerButton, color: Color) -> void:
	await _click(chip)
	_check(chip.get_popup().visible, "clicking the swatch opens its picker")
	var picker := chip.get_picker()
	picker.color = color
	picker.color_changed.emit(color)
	chip.get_popup().hide()

func _manage_product() -> void:
	var name_field := _control("ProductName") as LineEdit
	var price := _control("ProductPrice") as SpinBox
	var save := _control("PublishButton") as Button
	_set_name(name_field, "木星环")
	price.value = 42
	await _click(save)
	var picker := _control("ProductPicker") as OptionButton
	_check(picker.is_visible_in_tree() and save.text == "保存修改" and save.disabled, "publish opens the managed offer")
	if picker.selected < 0:
		return
	var id := str(picker.get_item_metadata(picker.selected))
	_set_name(name_field, "星环旅人")
	price.get_line_edit().text = "67"
	await _click(_control("Palette1"))
	await _click(_control("CreateTab"))
	await _click(_control("ManageTab"))
	_check(name_field.text == "星环旅人" and price.value == 67, "switching views retains pending edits by stable ID")
	await _click(save)
	var offer := Catalog.item(id)
	_check(offer and offer.label == "星环旅人" and offer.price == 67 and offer.vfx.palette[0] == Color("#88dcff"),
			"save persists name, price and recipe on the original item")
	await _click(_control("ListingButton"))
	_check(not Catalog.ids("trail").has(id) and Catalog.item(id) and (_control("ListingButton") as Button).text == "重新上架",
			"delist hides the item from sale, keeps it editable")
	await _click(_control("ListingButton"))
	_check(Catalog.ids("trail").has(id), "relist without duplicating")
	offer = Catalog.item(id)
	var changed_elsewhere := Publisher.update_product(id, offer.vfx, "星环新版", 81, offer.revision)
	_set_name(name_field, "未保存草稿")
	await _click(save)
	_check(changed_elsewhere.ok and Catalog.item(id).label == "星环新版" and
			_control("ReloadProduct").is_visible_in_tree() and name_field.text == "未保存草稿",
			"a stale editor preserves its input and cannot overwrite a newer offer")
	await _click(_control("ReloadProduct"))
	_check(name_field.text == "星环新版" and price.value == 81 and save.disabled, "read the latest revision after a conflict")
	picker.select(0)
	picker.item_selected.emit(0)
	_check(name_field.text == "基础尾迹" and not price.editable, "starter selection uses its existing name and gift price")

func _set_name(field: LineEdit, value: String) -> void:
	field.text = value
	field.text_changed.emit(value)

func _remove_fixture(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for child in DirAccess.get_directories_at(folder):
		_remove_fixture(folder.path_join(child))
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
