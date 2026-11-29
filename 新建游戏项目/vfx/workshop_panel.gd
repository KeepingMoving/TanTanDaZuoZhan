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
const Catalog := preload("res://cosmetics/catalog.tres")
const Publisher := preload("res://vfx/workshop_publisher.gd")
const TYPE_NAMES := ["拖尾", "碰撞"]
const PALETTE_NAMES := ["奥术", "冰霜", "神圣", "火焰"]
const GLYPH_NAMES := ["云雾", "星星", "彗星", "珠光", "棱晶", "彩纸"]
const PALETTE_COLORS := [
	["#b3a0ff", "#f7a3e3", "#8c75f4", "#fff3ff"],
	["#88dcff", "#78f0ed", "#a3b9ff", "#ebffff"],
	["#ffd179", "#fff4cb", "#ffbe84", "#ffffee"],
	["#ff8062", "#ffb050", "#ffdf78", "#f16c85"],
]
const CHIP_TINTS := [Color("#775caa"), Color("#35778b"), Color("#86652d"), Color("#ac593f")]

var draft: Recipe
var _source: Recipe
var _preview_slot: Control
var _left := VBoxContainer.new()
var _shop_card: PanelContainer
var _page := VBoxContainer.new()
var _columns := BoxContainer.new()
var _header := BoxContainer.new()
var _publish_fields := BoxContainer.new()
var _inspect: VBoxContainer
var _tabs: Array[Button] = []
var _palette_buttons: Array[Button] = []
var _selector := OptionButton.new()
var _shape := OptionButton.new()
var _swatches := HBoxContainer.new()
var _sliders := {}
var _name_edit := LineEdit.new()
var _price := SpinBox.new()
var _feedback := Label.new()
var _publish: Button
var _pause: Button
var _template_names := PackedStringArray()
var _templates: Array[Recipe] = []
var _published_name := ""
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
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 5)
	_header.add_child(modes)
	for i in 2:
		var tab := _button(modes, TYPE_NAMES[i], "TrailTab" if i == Recipe.Trigger.TRAIL else "BurstTab")
		tab.custom_minimum_size = Vector2(75, 32)
		tab.pressed.connect(_choose_type.bind(i))
		_tabs.append(tab)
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
	_preview_slot.add_theme_stylebox_override("panel", StudioTheme.box(Color("#132337"), Color.TRANSPARENT, 8))
	_preview_slot.size_flags_vertical = SIZE_EXPAND_FILL
	_preview_slot.clip_contents = true
	screen.add_child(_preview_slot)
	preview.reparent(_preview_slot, false)
	preview.size_flags_vertical = SIZE_EXPAND_FILL
	set_playing(active)
	_build_publish(_left)
	_inspect = _card(_columns)
	_inspect.get_parent().size_flags_horizontal = SIZE_EXPAND_FILL
	_build_inspector()
	_built = true
	resized.connect(_layout)
	_layout()
	adopt(initial)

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

func _build_publish(parent: Control) -> void:
	var shop := _card(parent)
	_shop_card = shop.get_parent() as PanelContainer
	_label(shop, "商品上架", 18, true)
	_publish_fields.add_theme_constant_override("separation", 8)
	shop.add_child(_publish_fields)
	var product := VBoxContainer.new()
	product.size_flags_horizontal = SIZE_EXPAND_FILL
	_publish_fields.add_child(product)
	_label(product, "商品名称", 13)
	_name_edit.name = "ProductName"
	_name_edit.placeholder_text = "例如：薄荷星爆"
	_name_edit.accessibility_name = "商品名称"
	_name_edit.max_length = 16
	product.add_child(_name_edit)
	var pricing := VBoxContainer.new()
	_publish_fields.add_child(pricing)
	_label(pricing, "售价（游戏币）", 13)
	_price.name = "ProductPrice"
	_price.min_value = 0
	_price.max_value = 1000000
	_price.value = 100
	_price.custom_minimum_size.x = 115
	_price.accessibility_name = "售价（游戏币）"
	pricing.add_child(_price)
	_price.value_changed.connect(func(_value: float) -> void: _edited_after_publish())
	_publish = _button(shop, "保存并上架", "PublishButton")
	_publish.custom_minimum_size.y = 39
	StudioTheme.button_state(_publish, true, StudioTheme.ACCENT)
	_publish.add_theme_stylebox_override("disabled", StudioTheme.box(Color("#d5e8df"), StudioTheme.LINE, 8, 9, 5))
	_publish.add_theme_color_override("font_disabled_color", Color("#326a56"))
	_publish.pressed.connect(_publish_draft)
	_feedback.name = "PublishStatus"
	_feedback.add_theme_font_size_override("font_size", 13)
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback.visible = false
	shop.add_child(_feedback)
	_name_edit.text_changed.connect(_name_changed)

func _build_inspector() -> void:
	var bar := _row(_inspect)
	_label(bar, "效果参数", 18, true).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(bar, "恢复默认", "ResetRecipe").pressed.connect(func() -> void: _replace_draft(_source))
	var template_row := _row(_inspect)
	_label(template_row, "模板")
	_selector.name = "Template"
	_selector.size_flags_horizontal = SIZE_EXPAND_FILL
	_selector.fit_to_longest_item = false
	_selector.add_theme_constant_override("modulate_arrow", 1)
	_selector.accessibility_name = "特效模板"
	template_row.add_child(_selector)
	_selector.item_selected.connect(func(index: int) -> void: _replace_draft(_templates[index]))
	var style_bar := _row(_inspect)
	_label(style_bar, "形状")
	_shape.name = "Glyph"
	_shape.accessibility_name = "粒子形状"
	_shape.add_theme_constant_override("modulate_arrow", 1)
	for glyph: String in GLYPH_NAMES:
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
	for i in PALETTE_NAMES.size():
		var button := _button(palettes, PALETTE_NAMES[i], "Palette%d" % i)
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

func _add_slider(key: String, node_name: String, caption: String, low: float, high: float, step_size: float) -> void:
	var field := VBoxContainer.new()
	field.add_theme_constant_override("separation", 0)
	_inspect.add_child(field)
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
		"spin": return "%.2f rad/s" % number
		"speed": return "%d px/s" % int(number)
		"lifetime": return "%.2f s" % number
		"glow": return "%.2f" % number
		_: return "%s px" % String.num(number, 2)

func _choose_type(trigger: int) -> void:
	if draft and draft.trigger == trigger:
		return
	var default_id := "comet" if trigger == Recipe.Trigger.TRAIL else "prism"
	adopt(Catalog.item(default_id).vfx)

func adopt(source: Recipe) -> void:
	if source == null:
		return
	_templates.clear()
	_template_names.clear()
	_selector.clear()
	var slot := "trail" if source.trigger == Recipe.Trigger.TRAIL else "impact"
	for id in Catalog.ids(slot):
		var item := Catalog.item(id)
		if item and item.vfx:
			_templates.append(item.vfx)
			_template_names.append(item.label)
	if source.trigger == Recipe.Trigger.BURST:
		_templates.append(preload("res://vfx/presets/finale.tres"))
		_template_names.append("礼花")
	var index := _templates.find(source)
	if index < 0:
		index = _templates.size()
		_templates.append(source)
		_template_names.append("当前配方")
	for entry in _template_names:
		_selector.add_item(entry)
	_selector.select(index)
	_replace_draft(source)

func _replace_draft(source: Recipe) -> void:
	if not source:
		return
	_source = source
	draft = source.duplicate(true)
	for i in _tabs.size():
		StudioTheme.button_state(_tabs[i], draft.trigger == i)
	for key: String in _sliders:
		var field: Dictionary = _sliders[key]
		var number := float(draft.get(key))
		field.slider.set_value_no_signal(number)
		field.value.text = _format(key, number)
		if key in ["count", "spread"]:
			field.group.visible = draft.trigger == Recipe.Trigger.BURST
		elif key in ["spacing", "scatter"]:
			field.group.visible = draft.trigger == Recipe.Trigger.TRAIL
	_shape.select(draft.glyph)
	_sync_swatches()
	_sync_palette()
	recipe_selected.emit(draft)
	_edited_after_publish()

func _colors(index: int) -> PackedColorArray:
	var result := PackedColorArray()
	for hex: String in PALETTE_COLORS[index]:
		result.append(Color(hex))
	return result

func _apply_palette(index: int) -> void:
	if draft:
		draft.palette = _colors(index)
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
	_sync_palette()
	_edit_sample()

func _edit_sample() -> void:
	_edited_after_publish()
	sample_requested.emit()

func _edited_after_publish() -> void:
	if not _published_name.is_empty() and _name_edit.text.strip_edges() == _published_name:
		_feedback.add_theme_color_override("font_color", StudioTheme.SECONDARY)
		_feedback.text = "上一版已上架。换个商品名称可发布为新款。"
		_feedback.show()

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

func _name_changed(text: String) -> void:
	var previously_published := not _published_name.is_empty() and text.strip_edges() == _published_name
	_publish.disabled = previously_published
	_publish.text = "已上架" if previously_published else "保存并上架"
	_feedback.hide()

func _publish_draft() -> void:
	if not draft:
		return
	var label := _name_edit.text.strip_edges()
	if label == _published_name and not _published_name.is_empty():
		return
	_price.apply()
	var result: Dictionary = Publisher.publish(draft, label, int(_price.value))
	var success: bool = result.get("ok", false)
	if success:
		_published_name = label
		_publish.disabled = true
		_publish.text = "已上架"
		var offer := Catalog.item(result.id)
		if offer and offer.vfx and not _templates.has(offer.vfx):
			_templates.append(offer.vfx)
			_template_names.append(offer.label)
			_selector.add_item(offer.label)
	_feedback.add_theme_color_override("font_color", StudioTheme.ACCENT if success else Color("#a33e37"))
	_feedback.text = result.message
	_feedback.show()
	if label.is_empty():
		_name_edit.grab_focus()

func _layout() -> void:
	if not _built:
		return
	_columns.vertical = size.x < 760
	if _columns.vertical and _shop_card.get_parent() == _left:
		_shop_card.reparent(_columns, false)
	elif not _columns.vertical and _shop_card.get_parent() == _columns:
		_shop_card.reparent(_left, false)
	_header.vertical = size.x < 420
	_publish_fields.vertical = size.x < 410
	_preview_slot.custom_minimum_size.y = 208 if _columns.vertical else clampf(size.y * 0.30, 180, 290)
