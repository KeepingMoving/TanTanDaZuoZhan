@tool
extends PanelContainer
## The editor tab and F6 share the same authoring controls and independent draft.
signal recipe_selected(recipe: Resource)
signal replay_requested
signal sample_requested
signal playback_toggled
signal magnification_changed(value: float)
const Recipe := preload("res://vfx/effect_recipe.gd")
const StudioTheme := preload("res://vfx/workshop_theme.gd")
const Authoring := preload("res://vfx/workshop_resources.gd")
const Product := preload("res://cosmetics/catalog_item.gd")
const GoodsForm := preload("res://vfx/workshop_goods.gd")
const Gallery := preload("res://vfx/workshop_gallery.gd")
const Library := preload("res://vfx/effect_library.gd")
const DefaultTrail := preload("res://vfx/presets/comet_trail.tres")
const DefaultBurst := preload("res://vfx/presets/prism_impact.tres")
const TYPE_NAMES := ["拖尾", "碰撞"]
const PALETTE_NAMES := ["奥术", "冰霜", "神圣", "火焰", "青瓷", "樱花", "极光", "薄暮"]
const PALETTE_COLORS := [
	["#b3a0ff", "#f7a3e3", "#8c75f4", "#fff3ff"],
	["#88dcff", "#78f0ed", "#a3b9ff", "#ebffff"],
	["#ffd179", "#fff4cb", "#ffbe84", "#ffffee"],
	["#ff8062", "#ffb050", "#ffdf78", "#f16c85"],
	["#73ceb5", "#96e9d2", "#437f85", "#eaf6df"],
	["#ffb2cf", "#eb779e", "#ffe3de", "#f3d8ff"],
	["#7be9bb", "#8ac8ff", "#9887e9", "#dbfff4"],
	["#e1a1a8", "#f5ca98", "#927aa3", "#e8d3eb"],
]
const CHIP_TINTS := [Color("#775caa"), Color("#35778b"), Color("#86652d"), Color("#ac593f"),
		Color("#347468"), Color("#a34872"), Color("#4b6b94"), Color("#855976")]

var draft: Recipe
var _source: Recipe
var _preview_slot: Control
var _left := VBoxContainer.new()
var _shop_card: PanelContainer
var _page := VBoxContainer.new()
var _columns := BoxContainer.new()
var _header := BoxContainer.new()
var _goods := GoodsForm.new()
var _gallery := Gallery.new()
var _picker := OptionButton.new()
var _create_tab: Button
var _manage_tab: Button
var _advanced: VBoxContainer
var _advanced_button: Button
var _browse_button: Button
var _retry_templates: Button
var _color_mode := OptionButton.new()
var _inspect: VBoxContainer
var _tabs: Array[Button] = []
var _palette_buttons: Array[Button] = []
var _selector := OptionButton.new()
var _shape := OptionButton.new()
var _swatches := HBoxContainer.new()
var _sliders := {}
var _pause: Button
var _template_names := PackedStringArray()
var _templates: Array[Recipe] = []
var _manage := false
var _key := ""
var _current_id := ""
var _remembered_ids := {}
var _pending := {}
var _built := false

func build(preview: Control, initial: Recipe, active: bool) -> void:
	theme = StudioTheme.create()
	add_theme_stylebox_override("panel", StudioTheme.box(StudioTheme.BACKGROUND, Color.TRANSPARENT, 0))
	var scroll := ScrollContainer.new()
	scroll.name = "PageScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	margin.size_flags_vertical = SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	scroll.add_child(margin)
	_page.add_theme_constant_override("separation", 13)
	margin.add_child(_page)
	_header.add_theme_constant_override("separation", 9)
	_page.add_child(_header)
	var title := _label(_header, "特效工作台", 27, true)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	var sections := _row(_header)
	_create_tab = _button(sections, "创作特效", "CreateTab")
	_manage_tab = _button(sections, "管理商品", "ManageTab")
	_create_tab.pressed.connect(_set_mode.bind(false))
	_manage_tab.pressed.connect(_set_mode.bind(true))
	var modes := _row(_page)
	for i in 2:
		var tab := _button(modes, TYPE_NAMES[i], "TrailTab" if i == Recipe.Trigger.TRAIL else "BurstTab")
		tab.custom_minimum_size = Vector2(75, 32)
		tab.pressed.connect(_choose_type.bind(i))
		_tabs.append(tab)
	_picker.name = "ProductPicker"
	_picker.accessibility_name = "选择要管理的商品"
	_picker.fit_to_longest_item = false
	_picker.size_flags_horizontal = SIZE_EXPAND_FILL
	_picker.add_theme_constant_override("modulate_arrow", 1)
	_picker.item_selected.connect(func(index: int) -> void:
		_open(true, draft.trigger, str(_picker.get_item_metadata(index)))
	)
	modes.add_child(_picker)
	_columns.add_theme_constant_override("separation", 13)
	_columns.size_flags_vertical = SIZE_EXPAND_FILL
	_page.add_child(_columns)
	_left.size_flags_horizontal = SIZE_EXPAND_FILL
	_left.size_flags_stretch_ratio = 1.28
	_left.add_theme_constant_override("separation", 12)
	_columns.add_child(_left)
	var screen := _card(_left)
	screen.get_parent().size_flags_vertical = SIZE_EXPAND_FILL
	var bar := _row(screen)
	_label(bar, "实时预览", 18, true).size_flags_horizontal = SIZE_EXPAND_FILL
	var zoom := OptionButton.new()
	zoom.name = "Zoom"
	zoom.accessibility_name = "预览缩放"
	zoom.tooltip_text = zoom.accessibility_name
	zoom.add_theme_constant_override("modulate_arrow", 1)
	for size_label in ["自适应", "1×", "2×", "3×"]:
		zoom.add_item(size_label)
	zoom.item_selected.connect(func(index: int) -> void: magnification_changed.emit(float(index)))
	bar.add_child(zoom)
	_pause = _button(bar, "暂停", "Playback")
	_pause.pressed.connect(func() -> void: playback_toggled.emit())
	_button(bar, "重播", "Replay").pressed.connect(func() -> void: replay_requested.emit())
	_preview_slot = PanelContainer.new()
	_preview_slot.name = "PreviewSlot"
	_preview_slot.add_theme_stylebox_override("panel", StudioTheme.box(Color("#132337"), Color.TRANSPARENT, 8))
	_preview_slot.size_flags_vertical = SIZE_EXPAND_FILL
	_preview_slot.clip_contents = true
	screen.add_child(_preview_slot)
	preview.reparent(_preview_slot, false)
	preview.size_flags_vertical = SIZE_EXPAND_FILL
	set_playing(active)
	var shop := _card(_left)
	_shop_card = shop.get_parent() as PanelContainer
	shop.add_child(_goods)
	_goods.saved.connect(_on_saved)
	_goods.availability_changed.connect(func() -> void: _fill_picker(draft.trigger, _current_id))
	_goods.reload_requested.connect(func() -> void:
		_pending.erase(_key)
		_goods.dirty = false
		_open(true, draft.trigger, _current_id)
	)
	_inspect = _card(_columns)
	_inspect.get_parent().size_flags_horizontal = SIZE_EXPAND_FILL
	_build_inspector()
	_built = true
	resized.connect(_layout)
	_layout()
	_open(false, initial.trigger if initial else Recipe.Trigger.BURST, "", initial)

func _card(parent: Control) -> VBoxContainer:
	var card := PanelContainer.new()
	var surface := StudioTheme.box(StudioTheme.SURFACE, StudioTheme.LINE, 12, 15, 13)
	surface.shadow_color = Color("#2343410a")
	surface.shadow_offset = Vector2(0, 2)
	surface.shadow_size = 2
	card.add_theme_stylebox_override("panel", surface)
	parent.add_child(card)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 9)
	card.add_child(content)
	return content

func _row(parent: Control) -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 7)
	parent.add_child(bar)
	return bar

func _label(parent: Control, text: String, font_size := 15, bold := false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	if bold:
		var face := FontVariation.new()
		face.base_font = theme.default_font
		face.variation_embolden = 0.45
		label.add_theme_font_override("font", face)
	parent.add_child(label)
	return label

func _button(parent: Control, title: String, key: String) -> Button:
	var button := Button.new()
	button.name = key
	button.text = title
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	StudioTheme.button_state(button, false)
	parent.add_child(button)
	return button

func _build_inspector() -> void:
	var bar := _row(_inspect)
	_label(bar, "效果参数", 18, true).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(bar, "恢复模板", "ResetRecipe").pressed.connect(func() -> void: _replace_draft(_source))
	var template_row := _row(_inspect)
	_label(template_row, "模板")
	_selector.name = "Template"
	_selector.size_flags_horizontal = SIZE_EXPAND_FILL
	_selector.fit_to_longest_item = false
	_selector.add_theme_constant_override("modulate_arrow", 1)
	_selector.accessibility_name = "特效模板"
	template_row.add_child(_selector)
	_selector.item_selected.connect(_pick_template)
	_browse_button = _button(template_row, "浏览模板", "BrowseTemplates")
	_browse_button.pressed.connect(func() -> void:
		if _gallery.visible:
			_gallery.clear_entries()
		else:
			_gallery.show_entries(_templates, _template_names, _selector.selected)
	)
	_gallery.name = "TemplateGallery"
	_gallery.hide()
	_inspect.add_child(_gallery)
	_gallery.chosen.connect(_pick_template)
	var style_bar := _row(_inspect)
	_label(style_bar, "形状")
	_shape.name = "Glyph"
	_shape.accessibility_name = "粒子形状"
	_shape.add_theme_constant_override("modulate_arrow", 1)
	for glyph: String in Recipe.GLYPH_NAMES:
		_shape.add_item(glyph)
	_shape.item_selected.connect(func(index: int) -> void:
		draft.glyph = index as Recipe.Glyph
		_edit_sample()
	)
	style_bar.add_child(_shape)
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	style_bar.add_child(spacer)
	_label(style_bar, "颜色", 13)
	_swatches.add_theme_constant_override("separation", 3)
	style_bar.add_child(_swatches)
	var palettes := _row(_inspect)
	_label(palettes, "配色")
	var chips := GridContainer.new()
	chips.columns = 4
	chips.size_flags_horizontal = SIZE_EXPAND_FILL
	chips.add_theme_constant_override("h_separation", 5)
	chips.add_theme_constant_override("v_separation", 5)
	palettes.add_child(chips)
	for i in PALETTE_NAMES.size():
		var button := _button(chips, PALETTE_NAMES[i], "Palette%d" % i)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 14)
		button.pressed.connect(_apply_palette.bind(i))
		_palette_buttons.append(button)
	var rule := ColorRect.new()
	rule.custom_minimum_size.y = 1
	rule.color = StudioTheme.LINE
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inspect.add_child(rule)
	_add_slider("count", "Count", "粒子数量", 1, 48, 1)
	_add_slider("spacing", "Spacing", "拖尾间距", 4, 80, 0.5)
	_add_slider("spin", "Spin", "旋转速度", 0, 9, 0.05)
	_add_slider("glow", "Glow", "发光强度", 0, 2, 0.05)
	_add_slider("particle_size", "Size", "粒子大小", 1, 28, 0.25)
	_add_slider("lifetime", "Lifetime", "消散时间", 0.08, 2, 0.01)
	_add_slider("speed", "Speed", "飞散速度", 0, 500, 1)
	_add_slider("spread", "Spread", "扩散角度", 0, 360, 1)
	_add_slider("scatter", "Scatter", "两侧散布", 0, 70, 0.5)
	_advanced_button = _button(_inspect, "运动与渐变  ▸", "AdvancedParameters")
	_advanced = VBoxContainer.new()
	_advanced.add_theme_constant_override("separation", 8)
	_advanced.hide()
	_inspect.add_child(_advanced)
	_advanced_button.pressed.connect(func() -> void:
		_advanced.visible = not _advanced.visible
		_advanced_button.text = "收起运动与渐变  ▾" if _advanced.visible else "运动与渐变  ▸"
	)
	var gradient_bar := _row(_advanced)
	_label(gradient_bar, "粒子色彩", 14).size_flags_horizontal = SIZE_EXPAND_FILL
	_color_mode.name = "ColorMode"
	_color_mode.add_item("随机取色")
	_color_mode.add_item("随寿命渐变")
	_color_mode.item_selected.connect(func(index: int) -> void:
		draft.color_over_life = index == 1
		_edit_sample()
	)
	gradient_bar.add_child(_color_mode)
	_add_slider("end_scale", "EndScale", "末端大小", 0.1, 2.5, 0.05, _advanced)
	_add_slider("pulse", "Pulse", "闪烁频率", 0, 8, 0.1, _advanced)
	_add_slider("bend", "Bend", "轨迹弯曲", -12, 12, 0.1, _advanced)
	_add_slider("drag", "Drag", "运动阻力", 0, 8, 0.1, _advanced)
	_add_slider("gravity", "Gravity", "垂直重力", -500, 500, 1, _advanced)
	_add_slider("seat_tint_mix", "SeatTint", "玩家色混合", 0, 1, 0.01, _advanced)
	_add_slider("emission_radius", "EmissionRadius", "发射半径", 0, 40, 1, _advanced)

func _add_slider(key: String, node_name: String, caption: String, low: float, high: float, step_size: float, parent: Control = null) -> void:
	var field := VBoxContainer.new()
	field.add_theme_constant_override("separation", 0)
	(parent if parent else _inspect).add_child(field)
	var top := _row(field)
	_label(top, caption, 14).size_flags_horizontal = SIZE_EXPAND_FILL
	var value := _label(top, "", 13, true)
	value.add_theme_color_override("font_color", StudioTheme.ACCENT)
	var slider := HSlider.new()
	slider.name = node_name
	slider.accessibility_name = caption
	slider.min_value = low
	slider.max_value = high
	slider.step = step_size
	slider.custom_minimum_size.y = 20
	slider.scrollable = false
	field.add_child(slider)
	_sliders[key] = {"group":field, "slider":slider, "value":value}
	slider.value_changed.connect(func(number: float) -> void:
		if draft:
			draft.set(key, int(number) if key == "count" else number)
			value.text = _format(key, number)
			_edit_sample()
	)

func _format(key: String, number: float) -> String:
	match key:
		"count": return "%d" % int(number)
		"spread": return "%d°" % int(number)
		"spin", "bend": return "%.2f rad/s" % number
		"end_scale": return "%.2f×" % number
		"pulse": return "%.1f Hz" % number
		"drag": return "%.1f /s" % number
		"gravity": return "%d px/s²" % int(number)
		"seat_tint_mix": return "%d%%" % roundi(number * 100.0)
		"speed": return "%d px/s" % int(number)
		"lifetime": return "%.2f s" % number
		"glow": return "%.2f" % number
		_: return "%s px" % String.num(number, 2)

func _choose_type(trigger: int) -> void:
	if draft and draft.trigger == trigger:
		return
	_open(_manage, trigger)

func _set_mode(manage: bool) -> void:
	if manage != _manage:
		_open(manage, draft.trigger if draft else Recipe.Trigger.BURST)

func _on_saved(id: String) -> void:
	_pending.erase(_key)
	_open(true, draft.trigger, id)

func _fill_picker(trigger: int, preferred: String) -> String:
	var slot := "trail" if trigger == Recipe.Trigger.TRAIL else "impact"
	_picker.clear()
	var catalog := Authoring.catalog()
	if catalog == null:
		return ""
	var ids := catalog.management_ids(slot)
	for id in ids:
		var offer := catalog.item(id)
		var availability := "已下架" if not offer.listed else ("默认赠送" if offer.starter else "%d 币" % offer.price)
		_picker.add_item("%s  ·  %s" % [offer.label, availability])
		_picker.set_item_metadata(_picker.item_count - 1, id)
	var selected := maxi(0, ids.find(preferred))
	if ids.is_empty():
		return ""
	_picker.select(selected)
	return ids[selected]

func _open(manage: bool, trigger: int, id := "", initial: Recipe = null) -> void:
	if _goods.dirty and not _key.is_empty():
		_pending[_key] = _goods.snapshot(_source)
	_manage = manage
	_picker.visible = manage
	_current_id = ""
	var offer: Product
	var catalog := Authoring.catalog()
	if manage and catalog:
		catalog.refresh_published()
		var preferred := id if not id.is_empty() else str(_remembered_ids.get(trigger, ""))
		_current_id = _fill_picker(trigger, preferred)
		_remembered_ids[trigger] = _current_id
		offer = catalog.item(_current_id)
	_key = _current_id if offer else "new:%d" % trigger
	var pending: Dictionary = _pending.get(_key, {})
	if initial and not pending.is_empty():
		pending = pending.duplicate()
		pending.erase("source")
		pending.erase("draft")
	var source: Recipe = pending.get("source", offer.vfx if offer else initial)
	if not source:
		source = DefaultTrail if trigger == Recipe.Trigger.TRAIL else DefaultBurst
		if catalog:
			var current := catalog.item("comet" if trigger == Recipe.Trigger.TRAIL else "prism")
			if current and current.vfx:
				source = current.vfx
	_load_templates(source, pending.get("draft"))
	_goods.show_product(offer, pending)
	StudioTheme.button_state(_create_tab, not manage)
	StudioTheme.button_state(_manage_tab, manage)

func adopt(source: Recipe) -> void:
	if not source:
		return
	_open(false, source.trigger, "", source)

func has_live_draft() -> bool:
	return (_built and draft != null and not Authoring.needs_recipe_defaults(draft)
		and is_instance_valid(_selector) and _selector.selected >= 0
		and _selector.item_count == _templates.size() and is_instance_valid(_swatches)
		and _swatches.get_child_count() > 0)

## A tool reload can leave the visual tree alive while its script fields are reset.
## Recover intact controls and the unsaved recipe/form before considering a new panel.
func restore_controls(fallback: Recipe) -> bool:
	if (not is_instance_valid(_selector) or not _selector.is_inside_tree() or not _sliders.has("emission_radius")
		or not is_instance_valid(_swatches) or not _swatches.is_inside_tree()
		or not is_instance_valid(_inspect) or not _inspect.is_inside_tree()
		or not is_instance_valid(_goods) or not _goods.is_inside_tree()):
		return false
	_bind_template_retry()
	_built = true
	if not has_live_draft():
		var live := draft if draft else _goods.draft
		if _source and live and not _key.is_empty():
			_load_templates(_source, live)
		else:
			var source := live if live else fallback
			_open(_manage, source.trigger if source else Recipe.Trigger.BURST, _current_id, source)
	elif _retry_templates.visible:
		_load_templates(_source, draft)
	return has_live_draft()

func _bind_template_retry() -> void:
	if is_instance_valid(_retry_templates):
		return
	_retry_templates = _inspect.get_node_or_null("RetryTemplates") as Button
	if _retry_templates == null:
		_retry_templates = _button(_inspect, "", "RetryTemplates")
		_retry_templates.hide()
		_inspect.move_child(_retry_templates, _gallery.get_index() + 1)
	if not _retry_templates.pressed.is_connected(_retry_sources):
		_retry_templates.pressed.connect(_retry_sources)

func _retry_sources() -> void:
	_load_templates(_source, draft)

func _append_shop_templates(trigger: int) -> void:
	var catalog := Authoring.catalog()
	if catalog == null:
		return
	var slot := "trail" if trigger == Recipe.Trigger.TRAIL else "impact"
	for id in catalog.ids(slot):
		var item := catalog.item(id)
		if item and item.vfx:
			_templates.append(item.vfx)
			_template_names.append(item.label)

func _load_templates(source: Recipe, pending: Recipe = null) -> void:
	_bind_template_retry()
	_gallery.clear_entries()
	_templates.clear()
	_template_names.clear()
	_selector.clear()
	_append_shop_templates(source.trigger)
	if source.trigger == Recipe.Trigger.BURST:
		_append_original(preload("res://vfx/presets/finale.tres"))
	# An editor may reload this script while the panel is open. Each scan owns its result.
	var missing_templates := PackedStringArray()
	for sample in Library.templates(source.trigger, missing_templates):
		_append_original(sample)
	var index := _templates.find(source)
	if index < 0:
		index = _templates.size()
		_templates.append(source)
		var catalog := Authoring.catalog()
		var current := catalog.item(_current_id) if not _current_id.is_empty() and catalog else null
		_template_names.append(current.label if current else "当前配方")
	for entry in _template_names:
		_selector.add_item(entry)
	_browse_button.text = "浏览 %d 款" % _templates.size()
	_retry_templates.visible = not missing_templates.is_empty()
	if _retry_templates.visible:
		_retry_templates.text = "%d 款模板未载入 · 重新载入" % missing_templates.size()
		_retry_templates.tooltip_text = "\n".join(missing_templates)
	_selector.select(index)
	_replace_draft(source, pending, false)

func _append_original(sample: Recipe) -> void:
	# A shop offer uses the original until a saved edit creates its first independent revision.
	if sample in _templates:
		return
	var title := sample.resource_name
	_templates.append(sample)
	_template_names.append(title + "（原模板）" if title in _template_names else title)

func _pick_template(index: int) -> void:
	_selector.select(index)
	_gallery.clear_entries()
	_replace_draft(_templates[index])

func _replace_draft(source: Recipe, pending: Recipe = null, changed := true) -> void:
	if not source:
		return
	_source = source
	draft = Authoring.live_recipe(pending) if pending else Authoring.editable_recipe(source)
	if draft.palette.is_empty():
		draft.palette = _colors(0)
	_goods.draft = draft
	for i in _tabs.size():
		StudioTheme.button_state(_tabs[i], draft.trigger == i)
	for key: String in _sliders:
		var field: Dictionary = _sliders[key]
		var number := float(draft.get(key))
		field.slider.set_value_no_signal(number)
		field.value.text = _format(key, number)
		if key in ["count", "spread", "emission_radius"]:
			field.group.visible = draft.trigger == Recipe.Trigger.BURST
		elif key in ["spacing", "scatter"]:
			field.group.visible = draft.trigger == Recipe.Trigger.TRAIL
	_shape.select(draft.glyph)
	_color_mode.select(1 if draft.color_over_life else 0)
	_sync_swatches()
	_sync_palette()
	recipe_selected.emit(draft)
	if changed:
		_goods.mark_dirty()
	sample_requested.emit()

func _colors(index: int) -> PackedColorArray:
	var result := PackedColorArray()
	for hex: String in PALETTE_COLORS[index]:
		result.append(Color(hex))
	return result

func _apply_palette(index: int) -> void:
	if draft:
		draft.palette = _colors(index)
		_reveal_palette()
		_sync_swatches()
		_sync_palette()
		_edit_sample()

func _sync_swatches() -> void:
	for child in _swatches.get_children():
		_swatches.remove_child(child)
		child.queue_free()
	for i in draft.palette.size():
		var chip := ColorPickerButton.new()
		chip.name = "Color%d" % i
		chip.accessibility_name = "粒子颜色 %d" % (i + 1)
		chip.tooltip_text = chip.accessibility_name
		chip.custom_minimum_size = Vector2(24, 25)
		chip.color = draft.palette[i]
		chip.add_theme_stylebox_override("normal", StudioTheme.box(Color.WHITE, StudioTheme.LINE, 5, 3, 3))
		chip.color_changed.connect(_edit_color.bind(i))
		_swatches.add_child(chip)

func _edit_color(value: Color, index: int) -> void:
	draft.palette[index] = value
	_reveal_palette()
	_sync_palette()
	_edit_sample()

func _reveal_palette() -> void:
	# At 100% seat tint the emitter overrides every chosen RGB value.
	if is_equal_approx(draft.seat_tint_mix, 1.0):
		draft.seat_tint_mix = 0.0
		var field: Dictionary = _sliders.seat_tint_mix
		field.slider.set_value_no_signal(0)
		field.value.text = _format("seat_tint_mix", 0)

func _edit_sample() -> void:
	_goods.mark_dirty()
	sample_requested.emit()

func _sync_palette() -> void:
	for i in _palette_buttons.size():
		var button := _palette_buttons[i]
		var selected := draft.palette == _colors(i)
		StudioTheme.button_state(button, selected, CHIP_TINTS[i])
		if not selected:
			var tint: Color = CHIP_TINTS[i]
			var face := tint.lerp(Color.WHITE, 0.91)
			button.add_theme_stylebox_override("normal", StudioTheme.box(face, tint.lerp(Color.WHITE, 0.55), 8, 7, 5))
			button.add_theme_color_override("font_color", tint.darkened(0.20))

func set_playing(active: bool) -> void:
	if not is_instance_valid(_pause):
		return
	_pause.text = "暂停" if active else "播放"
	_pause.accessibility_name = "暂停预览" if active else "继续预览"

func _layout() -> void:
	if not _built:
		return
	_columns.vertical = size.x < 760
	if _columns.vertical and _shop_card.get_parent() == _left:
		_shop_card.reparent(_columns, false)
	elif not _columns.vertical and _shop_card.get_parent() == _columns:
		_shop_card.reparent(_left, false)
	_header.vertical = size.x < 420
	_preview_slot.custom_minimum_size.y = 208 if _columns.vertical else clampf(size.y * 0.30, 180, 290)
