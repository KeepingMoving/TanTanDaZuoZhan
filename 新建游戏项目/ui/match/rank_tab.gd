extends Button
## The full header is the touch target; its chevron shows the available direction.
const INK := Color("#49384a")
const JADE := Color("#26756b")
var _rank := 0

func configure(font: Font) -> void:
	name = "ToggleRankings"
	toggle_mode = true
	clip_text = true
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_theme_font_override("font", font)
	add_theme_font_size_override("font_size", 14)
	for state in ["normal", "pressed", "hover", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for state in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		add_theme_color_override(state, INK)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_border_width_all(2)
	focus.border_color = JADE
	focus.set_corner_radius_all(13)
	add_theme_stylebox_override("focus", focus)
	toggled.connect(func(_folded: bool) -> void: _update_caption())
	_update_caption()

func set_rank(rank_value: int) -> void:
	if _rank != rank_value:
		_rank = rank_value
		_update_caption()

func _update_caption() -> void:
	text = "第 %d 名" % _rank if button_pressed and _rank > 0 else "排行榜"
	var action := "展开排行榜" if button_pressed else "收起排行榜"
	accessibility_name = action + ("，当前第 %d 名" % _rank if _rank > 0 else "")
	tooltip_text = action
	queue_redraw()

func _draw() -> void:
	var middle := size.y * 0.5
	var medal := Vector2(18, middle - 1)
	draw_line(medal + Vector2(-3, 1), medal + Vector2(-4, 8), JADE, 3.2, true)
	draw_line(medal + Vector2(2, 1), medal + Vector2(4, 8), JADE, 3.2, true)
	draw_circle(medal, 7, Color("#aa702e"), true, -1, true)
	draw_circle(medal, 5.8, Color("#ffda80"), true, -1, true)
	draw_arc(medal, 4.2, 2.75, 5.3, 10, Color("#fff4bc"), 1.3, true)
	var knob := Vector2(size.x - 17, middle)
	draw_circle(knob, 9, Color("#b6d4bd"), true, -1, true)
	draw_circle(knob - Vector2(0, 1), 8.2, Color("#dfedce") if not is_hovered() else Color("#eff9de"), true, -1, true)
	var direction := 1.0 if button_pressed else -1.0
	draw_polyline(PackedVector2Array([knob + Vector2(-4,-direction*2), knob + Vector2(0,direction*2), knob + Vector2(4,-direction*2)]), JADE, 2.3, true)
