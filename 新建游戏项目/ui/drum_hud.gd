extends CanvasLayer

signal start_requested
signal restart_requested

const Sound = preload("res://ui/drum_sound.gd")
const Postcard = preload("res://ui/drum_postcard.gd")
const INK := Color("#234943")
const MUTED := Color("#45665e")
const PAPER := Color("#fff9e9")
const CORAL := Color("#bc4b36")
const MINT := Color("#c4e8d4")
const ICE := Color("#c8f2f7")

var _screen := Control.new()
var _safe := Control.new()
var _play := Control.new()
var _shade := ColorRect.new()
var _menu := Panel.new()
var _sound := Sound.new()
var _font := SystemFont.new()
var _bold := SystemFont.new()
var _button := Button.new()
var _art: Panel
var _copy := VBoxContainer.new()
var _copy_space := Vector2.ZERO
var _side_padding := 0.0
var _preferred_card_height := 0.0
var _available_card_height := 0.0
var _brand: Panel
var _clock: Panel
var _ranking: Panel
var _combo_box: Panel
var _hint_box: Panel
var _items_box: Panel
var _items: Label
var _pickup_box: Panel
var _pickup: Label
var _pickup_timer := Timer.new()
var _shown_big := -1
var _shown_speed := -1
var _time: Label
var _phase: Label
var _score: Label
var _combo: Label
var _eyebrow: Label
var _headline: Label
var _description: Label
var _detail: Label
var _score_tween: Tween
var _results := false
var _in_ice := false
var _ice_caption := "双倍"

func _ready() -> void:
	layer = 5
	_font.font_names = PackedStringArray(["Microsoft YaHei UI", "PingFang SC", "Noto Sans CJK SC", "Droid Sans Fallback", "Noto Sans"])
	_bold.font_names = _font.font_names
	_bold.font_weight = 700
	add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.color = Color(0.06, 0.18, 0.17, 0.50)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.add_child(_safe)
	_safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe.add_child(_play)
	_play.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_play_hud()
	_build_card()
	add_child(_sound)
	_pickup_timer.one_shot = true
	add_child(_pickup_timer)
	_pickup_timer.timeout.connect(_pickup_box.hide)
	_screen.resized.connect(_layout)
	get_window().size_changed.connect(_layout)
	_layout()
	show_intro()

func _build_play_hud() -> void:
	_brand = _panel(_play, PAPER)
	_stat(_brand, "弹弹大作战", "离线击鼓")
	_clock = _panel(_play, PAPER)
	_time = _stat(_clock, "常规时间", "03:00")
	_phase = _clock.get_node("Caption")
	_ranking = _panel(_play, PAPER)
	_score = _stat(_ranking, "第 1 名 · 奶蛙", "0 分")
	_combo_box = _panel(_play, INK, 13)
	_combo = _pill_label(_combo_box, "", PAPER, true)
	_hint_box = _panel(_play, PAPER, 13)
	_pill_label(_hint_box, "空白处反向拖动，松手弹射", MUTED)
	_items_box = _panel(_play, PAPER, 13)
	_items = _pill_label(_items_box, "", INK, true)
	_pickup_box = _panel(_play, INK, 13)
	_pickup = _pill_label(_pickup_box, "", PAPER, true)

func _stat(panel: Panel, caption: String, value: String) -> Label:
	var name_label := _label(panel, caption, 13, MUTED)
	name_label.name = "Caption"
	var value_label := _label(panel, value, 24, INK, true)
	for line: Label in [name_label, value_label]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.anchor_right = 1.0
	name_label.anchor_bottom = 0.43
	name_label.offset_top = 3
	value_label.anchor_top = 0.39
	value_label.anchor_bottom = 1.0
	value_label.offset_bottom = -3
	return value_label

func _pill_label(panel: Panel, value: String, color: Color, bold: bool = false) -> Label:
	var label := _label(panel, value, 15, color, bold)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return label

func _build_card() -> void:
	_safe.add_child(_menu)
	_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu.add_theme_stylebox_override("panel", _surface(PAPER, 24, true))
	_art = _panel(_menu, MINT, 16)
	var illustration := Postcard.new()
	illustration.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.add_child(illustration)
	illustration.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_copy.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu.add_child(_copy)
	_copy.minimum_size_changed.connect(_fit_copy, CONNECT_DEFERRED)
	_eyebrow = _label(_copy, "", 15, CORAL, true)
	_headline = _label(_copy, "", 40, INK, true)
	_description = _label(_copy, "", 18, INK)
	_detail = _label(_copy, "", 15, MUTED)
	for label: Label in [_headline, _description, _detail]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button.add_theme_font_override("font", _bold)
	_button.add_theme_font_size_override("font_size", 21)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_button.add_theme_color_override(state, PAPER)
	_button.add_theme_stylebox_override("normal", _surface(INK, 13))
	_button.add_theme_stylebox_override("hover", _surface(Color("#32675c"), 13))
	_button.add_theme_stylebox_override("pressed", _surface(Color("#163c35"), 13))
	_button.add_theme_stylebox_override("focus", _surface(Color.TRANSPARENT, 13, false, Color("#e19a6a")))
	_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_copy.add_child(_button)
	_button.pressed.connect(_activate_card)

func _activate_card() -> void:
	if _results:
		restart_requested.emit()
	else:
		start_requested.emit()

func show_intro(round_seconds: int = 180, ice_seconds: int = 30, multiplier: int = 2) -> void:
	_results = false
	_ice_caption = "双倍" if multiplier == 2 else "%d 倍" % multiplier
	var duration := "%d 秒" % round_seconds
	if round_seconds % 60 == 0:
		@warning_ignore("integer_division")
		duration = "%d 分钟" % (round_seconds / 60)
	var description := "在空白处向后拉，拉满可蓄力。\n松手弹向鼓面，借反弹连续得分。"
	var detail := "限时 %s   ·   最后 %d 秒冰面%s" % [duration, mini(ice_seconds, round_seconds), _ice_caption]
	_show_card("弹弹大作战   /   离线练习", "小鼓游乐场", description, detail, "开始击鼓")

func show_result(score: int, best_combo: int) -> void:
	_results = true
	_show_card("离线击鼓   /   本局结算", "本场得分  %d" % score, "最长连击   %d 次" % best_combo, "再开一局，试试不同的反弹路线。", "再来一局")

func _show_card(eyebrow: String, title: String, body: String, detail: String, action: String) -> void:
	_eyebrow.text = eyebrow
	_headline.text = title
	_description.text = body
	_detail.text = detail
	_button.text = action
	_play.hide()
	_shade.show()
	_menu.show()
	_layout()
	_button.grab_focus()

func show_play() -> void:
	_results = false
	_button.release_focus()
	_shade.hide()
	_menu.hide()
	_play.show()
	_hint_box.show()
	_combo_box.hide()
	_pickup_timer.stop()
	_pickup_box.hide()
	update_items(0.0, 0.0)

func update_items(big_remaining: float, speed_remaining: float) -> void:
	var big_seconds := ceili(maxf(big_remaining, 0.0))
	var speed_seconds := ceili(maxf(speed_remaining, 0.0))
	if _shown_big == big_seconds and _shown_speed == speed_seconds:
		return
	_shown_big = big_seconds
	_shown_speed = speed_seconds
	var effects := PackedStringArray()
	if big_seconds > 0:
		effects.append("变大  %d 秒" % big_seconds)
	if speed_seconds > 0:
		effects.append("加速  %d 秒" % speed_seconds)
	_items.text = "   ·   ".join(effects)
	_items_box.visible = not effects.is_empty()

func show_pickup(kind: StringName) -> void:
	_sound.pickup(kind)
	_pickup.text = "拾取变大" if kind == &"grow" else "拾取加速"
	_pickup_box.show()
	_pickup_timer.start(1.2)

func update_status(seconds_left: int, score: int, combo: int, best_combo: int, ice: bool) -> void:
	var safe_seconds := maxi(0, seconds_left)
	@warning_ignore("integer_division")
	_time.text = "%02d:%02d" % [safe_seconds / 60, safe_seconds % 60]
	_score.text = "%d 分" % score
	_combo.text = "%d 连击   ·   最高 %d" % [combo, best_combo]
	_combo_box.visible = best_combo > 0
	if _in_ice != ice:
		_in_ice = ice
		_clock.add_theme_stylebox_override("panel", _surface(ICE if ice else PAPER, 14))
		_phase.text = "冰面  ·  %s" % _ice_caption if ice else "常规时间"

func hit_feedback(combo: int, _points: int) -> void:
	_sound.hit(combo)
	if _score_tween:
		_score_tween.kill()
	_score.modulate = Color("#ed9e79")
	_score_tween = create_tween()
	_score_tween.tween_property(_score, "modulate", Color.WHITE, 0.32)

func play_launch() -> void:
	_hint_box.hide()
	_sound.launch()

func play_full_charge() -> void:
	_sound.full_charge()

func blocks_input(screen_pos: Vector2) -> bool:
	if _menu.visible:
		return true
	for region: Control in [_brand, _clock, _ranking, _combo_box, _hint_box, _items_box, _pickup_box]:
		if region.is_visible_in_tree() and region.get_global_rect().has_point(screen_pos):
			return true
	return false

func _layout() -> void:
	var bounds := Rect2(Vector2.ZERO, _screen.size)
	if not bounds.has_area():
		return
	if OS.has_feature("mobile"):
		var device_size := Vector2(DisplayServer.screen_get_size())
		var safe_pixels := Rect2(DisplayServer.get_display_safe_area())
		if device_size.x > 0 and device_size.y > 0 and safe_pixels.has_area():
			var ratio := _screen.size / device_size
			var clipped := bounds.intersection(Rect2(safe_pixels.position * ratio, safe_pixels.size * ratio))
			if clipped.has_area():
				bounds = clipped
	# canvas_items/expand changes the logical short side at extreme aspect ratios.
	# Account for physical window pixels too: reducing a desktop window shouldn't
	# shrink text below a readable size while there is still space to reflow it.
	var stacked := bounds.size.x < bounds.size.y * 1.08
	var reference := Vector2(430, 690) if stacked else Vector2(1000, 605)
	var minimum := Vector2(310, 450) if stacked else Vector2(540, 306)
	var fit := minf(bounds.size.x / reference.x, bounds.size.y / reference.y)
	var window_size := Vector2(get_window().size)
	if window_size.x > 0.0:
		fit = maxf(fit, _screen.size.x / window_size.x)
	fit = minf(fit, minf(bounds.size.x / minimum.x, bounds.size.y / minimum.y))
	# Font auto-oversampling accounts for the viewport, but not the enlarged
	# safe-area Control used by narrow windows. Rasterize at the final density.
	var font_density := clampf(ceilf(fit * window_size.x / _screen.size.x), 1.0, 4.0)
	if not is_equal_approx(_font.oversampling, font_density):
		_font.oversampling = font_density
		_bold.oversampling = font_density
	_safe.position = bounds.position
	_safe.scale = Vector2.ONE * fit
	_safe.size = bounds.size / fit
	var area := _safe.size
	_layout_card(area, stacked)
	_layout_play(area)

func _layout_card(area: Vector2, stacked: bool) -> void:
	var small := area.y < 415 or area.x < 390
	var margin := 12.0 if small else 20.0
	var size_limit := area - Vector2.ONE * margin * 2.0
	var card_size: Vector2
	var pad := 14.0 if small else 22.0
	var gap := 14.0 if small else 26.0
	_side_padding = 0.0 if stacked else pad
	_available_card_height = size_limit.y
	if stacked:
		card_size.x = minf(size_limit.x, 520.0)
		card_size.y = minf(size_limit.y, card_size.x * 1.42 + 44.0)
		var art_height := clampf(card_size.y * 0.39, 105.0, card_size.y - 228.0)
		_place(_art, pad, pad, card_size.x - 2.0 * pad, art_height)
		_copy.position = Vector2(pad + 3, pad + art_height + gap)
		_copy_space = Vector2(card_size.x - 2.0 * pad - 6, card_size.y - 2.0 * pad - art_height - gap)
	else:
		card_size.x = minf(size_limit.x, maxf(580.0, minf(area.x * 0.79, area.y * 1.58)))
		card_size.y = minf(size_limit.y, clampf(area.y * 0.58, 240.0, 410.0))
		var art_width := card_size.x * (0.32 if small else 0.37)
		_place(_art, pad, pad, art_width, card_size.y - 2.0 * pad)
		_copy.position = Vector2(pad + art_width + gap, pad)
		_copy_space = Vector2(card_size.x - 2.0 * pad - art_width - gap, card_size.y - 2.0 * pad)
	_menu.size = card_size
	_preferred_card_height = card_size.y
	_menu.position = ((area - card_size) * 0.5).round()
	_copy.add_theme_constant_override("separation", 5 if small else 10)
	_headline.add_theme_font_size_override("font_size", 29 if small or _headline.text.length() > 10 else 38)
	_description.add_theme_font_size_override("font_size", 15 if small else 18)
	_detail.add_theme_font_size_override("font_size", 13 if small else 15)
	_button.size_flags_horizontal = Control.SIZE_FILL if stacked else Control.SIZE_SHRINK_BEGIN
	_button.custom_minimum_size = Vector2(146 if small else 180, 40 if small else 48)
	_fit_copy()

func _fit_copy() -> void:
	# Wrapped labels publish their new minimum height after their width changes.
	_copy.size = _copy_space
	if _side_padding > 0.0:
		var content_height := _copy.get_combined_minimum_size().y
		var required := ceilf(content_height + 2.0 * _side_padding)
		var height := clampf(required, _preferred_card_height, _available_card_height)
		_menu.size.y = height
		_menu.position.y = roundf((_safe.size.y - height) * 0.5)
		_art.size.y = height - 2.0 * _side_padding
		_copy.size.y = _art.size.y

func _layout_play(area: Vector2) -> void:
	var edge := clampf(minf(area.x, area.y) * 0.026, 8.0, 18.0)
	var gap := 8.0
	var bar_height := 52.0 if area.y < 420 or area.x < 450 else 60.0
	var cell := (area.x - 2.0 * edge - 2.0 * gap) / 3.0
	var brand_width := minf(cell, 150.0)
	var rank_width := minf(cell, 148.0)
	var clock_width := minf(cell, 134.0)
	_place(_brand, edge, edge, brand_width, bar_height)
	_place(_clock, (area.x - clock_width) * 0.5, edge, clock_width, bar_height)
	_place(_ranking, area.x - edge - rank_width, edge, rank_width, bar_height)
	var bottom := area.y - edge - 34.0
	var compact := area.x < 620
	_place(_hint_box, (area.x - 210.0) * 0.5, bottom, 210, 34)
	_place(_combo_box, edge, bottom, minf(160.0, area.x * 0.36), 34)
	_place(_items_box, area.x - edge - 174.0, edge + bar_height + gap, 174, 32)
	var toast_y := edge + bar_height + gap + (40.0 if compact else 0.0)
	_place(_pickup_box, (area.x - 120.0) * 0.5, toast_y, 120, 32)

func _panel(parent: Control, color: Color, radius: int = 14) -> Panel:
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", _surface(color, radius))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	return panel

func _label(parent: Control, content: String, text_size: int, color: Color, bold: bool = false) -> Label:
	var label := Label.new()
	label.text = content
	label.add_theme_font_override("font", _bold if bold else _font)
	label.add_theme_font_size_override("font_size", text_size)
	label.add_theme_color_override("font_color", color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _surface(color: Color, radius: int, shadow: bool = false, border: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	if border.a > 0:
		style.border_color = border
		style.set_border_width_all(2)
	if shadow:
		style.shadow_color = Color(0.09, 0.20, 0.17, 0.26)
		style.shadow_size = 11
		style.shadow_offset = Vector2(0, 5)
	return style

func _place(control: Control, x: float, y: float, width: float, height: float) -> void:
	control.position = Vector2(x, y)
	control.size = Vector2(width, height)
