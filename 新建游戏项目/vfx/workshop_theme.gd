@tool
extends RefCounted
## A light work surface keeps the live particle viewport as the point of highest contrast.
const INK := Color("#203743")
const SECONDARY := Color("#526a72")
const ACCENT := Color("#087b70")
const LINE := Color("#d4e1df")
const SURFACE := Color("#fcfdf9")
const BACKGROUND := Color("#eaf1ee")

static func box(fill: Color, edge: Color, radius: int, pad_x := 0, pad_y := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1 if edge.a > 0 else 0)
	style.set_corner_radius_all(radius)
	style.corner_detail = 7
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		style.set_content_margin(side, pad_x)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		style.set_content_margin(side, pad_y)
	return style

static func button_state(button: Button, selected: bool, tint := ACCENT) -> void:
	var face := tint if selected else Color("#f3f7f4")
	var text_color := Color.WHITE if selected else INK
	button.add_theme_stylebox_override("normal", box(face, tint if selected else LINE, 8, 9, 5))
	button.add_theme_stylebox_override("hover", box(face.darkened(0.055), tint, 8, 9, 5))
	button.add_theme_stylebox_override("pressed", box(face.darkened(0.12), tint, 8, 9, 5))
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(key, text_color)

static func create() -> Theme:
	var result := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "PingFang SC", "Noto Sans CJK SC", "Droid Sans Fallback"])
	result.default_font = font
	result.default_font_size = 15
	result.set_color("font_color", "Label", INK)
	result.set_color("font_color", "Button", INK)
	result.set_color("font_color", "OptionButton", INK)
	result.set_color("font_color", "LineEdit", INK)
	result.set_color("font_placeholder_color", "LineEdit", SECONDARY)
	result.set_color("caret_color", "LineEdit", ACCENT)
	result.set_color("selection_color", "LineEdit", Color("#9cdcd1"))
	result.set_color("font_selected_color", "LineEdit", INK)
	var ring := box(Color.TRANSPARENT, ACCENT, 8)
	ring.set_border_width_all(2)
	ring.draw_center = false
	for control: String in ["Button", "OptionButton", "LineEdit", "HSlider"]:
		result.set_stylebox("focus", control, ring)
	result.set_stylebox("normal", "LineEdit", box(Color("#f9fbf8"), LINE, 8, 9, 5))
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var face := Color("#f7faf7") if state == "normal" else Color("#e3f0eb")
		result.set_stylebox(state, "OptionButton", box(face, LINE, 8, 9, 5))
		result.set_color("font_" + state + "_color", "OptionButton", INK)
	result.set_color("font_focus_color", "OptionButton", INK)
	var track := box(Color("#dbe6e2"), Color.TRANSPARENT, 3, 0, 3)
	var fill := box(Color("#279d88"), Color.TRANSPARENT, 3, 0, 3)
	result.set_stylebox("slider", "HSlider", track)
	result.set_stylebox("grabber_area", "HSlider", fill)
	result.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var knob := GradientTexture2D.new()
	knob.width = 20
	knob.height = 20
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color.WHITE, Color("#f6fffa"), ACCENT, ACCENT, Color.TRANSPARENT])
	grad.offsets = PackedFloat32Array([0.0, 0.56, 0.69, 0.79, 0.88])
	knob.gradient = grad
	knob.fill = GradientTexture2D.FILL_RADIAL
	knob.fill_from = Vector2(0.5,0.5)
	knob.fill_to = Vector2(1.0,0.5)
	for name: String in ["grabber", "grabber_highlight"]:
		result.set_icon(name, "HSlider", knob)
	return result
