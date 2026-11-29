@tool
extends GridContainer
## Generate small stills with the gameplay emitter when the artist opens the gallery.
signal chosen(index: int)
const Recipe := preload("res://vfx/effect_recipe.gd")
const Authoring := preload("res://vfx/workshop_resources.gd")
const Emitter := preload("res://vfx/effect_emitter.gd")
const Colors := preload("res://vfx/workshop_theme.gd")

func show_entries(recipes: Array[Recipe], labels: PackedStringArray, selected: int) -> void:
	clear_entries()
	for i in recipes.size():
		var button := Button.new()
		button.name = "Sample%d" % i
		button.accessibility_name = labels[i]
		button.tooltip_text = labels[i]
		button.custom_minimum_size = Vector2(94, 78)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		Colors.button_state(button, i == selected)
		add_child(button)
		var art := ColorRect.new()
		art.color = Color("#122d37")
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.clip_contents = true
		button.add_child(art)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art.offset_top = 4
		art.offset_left = 4
		art.offset_right = -4
		art.offset_bottom = -25
		var particles := Emitter.new()
		art.add_child(particles)
		var recipe := Authoring.live_recipe(recipes[i])
		art.resized.connect(_sample.bind(art, particles, recipe))
		_sample(art, particles, recipe)
		var label := Label.new()
		label.text = labels[i]
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 13)
		label.add_theme_color_override("font_color", Color.WHITE if i == selected else Colors.INK)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		label.offset_left = 2
		label.offset_right = -2
		label.offset_top = -25
		button.pressed.connect(func() -> void: chosen.emit(i))
	show()
	_layout()

func clear_entries() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	hide()

func _ready() -> void:
	add_theme_constant_override("h_separation", 5)
	add_theme_constant_override("v_separation", 5)
	resized.connect(_layout)

func _layout() -> void:
	columns = clampi(int(size.x / 108), 2, 5)

func _sample(art: Control, emitter: Emitter, recipe: Recipe) -> void:
	if art.size.x < 8 or art.size.y < 8:
		return
	emitter.clear()
	emitter.scale = Vector2.ONE * minf(art.size.x / 170, art.size.y / 62)
	emitter.position = art.size * 0.5
	if recipe.trigger == Recipe.Trigger.BURST:
		emitter.burst(recipe, Vector2(6, 7), Vector2.UP)
		emitter.advance(clampf(18.0 / maxf(recipe.speed, 1), 0.04, recipe.lifetime * 0.33))
	else:
		var last := Vector2(-76, 8)
		for step in range(1, 15):
			var t := step / 14.0
			var next := Vector2(lerpf(-76, 76, t), 10 * cos(t * TAU))
			emitter.travel(recipe, last, next)
			emitter.advance(minf(recipe.lifetime / 35, 0.012))
			last = next
