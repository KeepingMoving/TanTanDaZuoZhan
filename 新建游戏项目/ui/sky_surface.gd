extends RefCounted
## Cloudscape and tactile controls shared by the shop and online lobby.
const SKY := preload("res://ui/scenery/cloud_boutique.webp")
const INK := Color("#163d49")
const MUTED := Color("#41656a")
const AQUA := Color("#008579")
const DEEP := Color("#137e79")
const GOLD := Color("#ffd85c")
const WHITE := Color("#fafff8")

static func backdrop(parent: Control, scenery: Texture2D = SKY) -> void:
	var sky := TextureRect.new()
	sky.texture = scenery
	sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sky.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

static func box(fill: Color, radius: int, edge: Color = Color.TRANSPARENT, depth := 0) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = fill
	result.set_corner_radius_all(radius)
	result.corner_detail = 8
	if edge.a > 0:
		result.border_color = edge
		result.set_border_width_all(2)
	if depth > 0:
		result.shadow_color = Color("#184d5959")
		result.shadow_offset = Vector2(0, depth)
		result.shadow_size = 2
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		result.set_content_margin(side, 8)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		result.set_content_margin(side, 3)
	return result

static func button(button_node: Button, fill: Color, ink: Color, edge := Color("#ffffffca"), radius := 14) -> void:
	button_node.add_theme_stylebox_override("normal", box(fill, radius, edge, 3))
	var hover := fill.darkened(0.06) if ink.get_luminance() > 0.70 else fill.lightened(0.12)
	button_node.add_theme_stylebox_override("hover", box(hover, radius, Color.WHITE, 3))
	button_node.add_theme_stylebox_override("pressed", box(fill.darkened(0.10), radius, edge))
	button_node.add_theme_stylebox_override("disabled", box(Color("#c8e0df"), radius, Color("#e6faf8")))
	var focus := box(Color.TRANSPARENT, radius, Color("#1479ae"))
	button_node.add_theme_stylebox_override("focus", focus)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button_node.add_theme_color_override(key, ink)
	button_node.add_theme_color_override("font_disabled_color", MUTED)
	button_node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
