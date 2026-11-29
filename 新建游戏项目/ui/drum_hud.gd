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
const CARD_SIZE := Vector2(748, 314)

var _screen := Control.new()
var _safe := Control.new()
var _play := Control.new()
var _shade := ColorRect.new()
var _menu := Panel.new()
var _sound := Sound.new()
var _font := SystemFont.new()
var _bold := SystemFont.new()
var _button := Button.new()
var _brand: Panel
var _clock: Panel
var _ranking: Panel
var _combo_box: Panel
var _hint_box: Panel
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
	_screen.resized.connect(_layout)
	_layout()
	show_intro()

func _build_play_hud() -> void:
	_brand = _panel(_play, PAPER)
	var marker := _panel(_brand, CORAL, 3)
	_place(marker, 12, 13, 5, 34)
	_label(_brand, "弹弹大作战", 13, MUTED, Rect2(27, 4, 140, 23))
	_label(_brand, "离线击鼓", 22, INK, Rect2(26, 22, 145, 30), true)
	_clock = _panel(_play, PAPER)
	_phase = _label(_clock, "常规时间", 13, MUTED, Rect2(4, 3, 134, 19))
	_time = _label(_clock, "03:00", 29, INK, Rect2(4, 18, 134, 36), true)
	_phase.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ranking = _panel(_play, PAPER)
	_label(_ranking, "第 1 名  ·  奶娃", 13, MUTED, Rect2(15, 4, 125, 23))
	_score = _label(_ranking, "0 分", 23, INK, Rect2(15, 22, 130, 30), true)
	_combo_box = _panel(_play, INK, 13)
	_combo = _label(_combo_box, "", 15, PAPER, Rect2(0, 0, 172, 34), true)
	_combo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_box = _panel(_play, PAPER, 13)
	var hint := _label(_hint_box, "空白处反向拖动，松手弹射", 15, MUTED, Rect2(0, 0, 213, 34))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _build_card() -> void:
	_safe.add_child(_menu)
	_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu.add_theme_stylebox_override("panel", _surface(PAPER, 24, true))
	var art_panel := _panel(_menu, MINT, 16)
	_place(art_panel, 14, 14, 251, 286)
	var illustration := Postcard.new()
	illustration.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_panel.add_child(illustration)
	illustration.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_eyebrow = _label(_menu, "", 16, CORAL, Rect2(299, 33, 416, 26), true)
	_headline = _label(_menu, "", 43, INK, Rect2(296, 60, 430, 65), true)
	_description = _label(_menu, "", 18, INK, Rect2(300, 131, 429, 59))
	_detail = _label(_menu, "", 15, MUTED, Rect2(300, 189, 430, 29))
	_place(_button, 300, 233, 205, 50)
	_button.add_theme_font_override("font", _bold)
	_button.add_theme_font_size_override("font_size", 21)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_button.add_theme_color_override(state, PAPER)
	_button.add_theme_stylebox_override("normal", _surface(INK, 13))
	_button.add_theme_stylebox_override("hover", _surface(Color("#32675c"), 13))
	_button.add_theme_stylebox_override("pressed", _surface(Color("#163c35"), 13))
	_button.add_theme_stylebox_override("focus", _surface(Color.TRANSPARENT, 13, false, Color("#e19a6a")))
	_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_menu.add_child(_button)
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
	_headline.add_theme_font_size_override("font_size", 35 if title.length() > 9 else 43)
	_description.text = body
	_detail.text = detail
	_button.text = action
	_play.hide()
	_shade.show()
	_menu.show()
	_button.grab_focus()

func show_play() -> void:
	_results = false
	_button.release_focus()
	_shade.hide()
	_menu.hide()
	_play.show()
	_hint_box.show()
	_combo_box.hide()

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
	for region: Control in [_brand, _clock, _ranking, _combo_box, _hint_box]:
		if region.is_visible_in_tree() and region.get_global_rect().has_point(screen_pos):
			return true
	return false

func _layout() -> void:
	var bounds := Rect2(Vector2.ZERO, _screen.size)
	if OS.has_feature("mobile"):
		var device_size := Vector2(DisplayServer.screen_get_size())
		var safe_pixels := Rect2(DisplayServer.get_display_safe_area())
		if device_size.x > 0 and device_size.y > 0 and safe_pixels.has_area():
			var ratio := _screen.size / device_size
			bounds = Rect2(safe_pixels.position * ratio, safe_pixels.size * ratio)
	var fit := clampf(minf(bounds.size.x / 796.0, bounds.size.y / 370.0), 0.1, 1.0)
	_safe.position = bounds.position
	_safe.scale = Vector2.ONE * fit
	_safe.size = bounds.size / fit
	var area := _safe.size
	_menu.position = ((area - CARD_SIZE) * 0.5).round()
	_menu.size = CARD_SIZE
	_place(_brand, 18, 14, 173, 58)
	_place(_clock, roundf((area.x - 142) * 0.5), 14, 142, 58)
	_place(_ranking, area.x - 170, 14, 152, 58)
	_place(_combo_box, 18, area.y - 48, 172, 34)
	_place(_hint_box, roundf((area.x - 213) * 0.5), area.y - 48, 213, 34)

func _panel(parent: Control, color: Color, radius: int = 14) -> Panel:
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", _surface(color, radius))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	return panel

func _label(parent: Control, content: String, text_size: int, color: Color, rect: Rect2, bold: bool = false) -> Label:
	var label := Label.new()
	label.text = content
	label.add_theme_font_override("font", _bold if bold else _font)
	label.add_theme_font_size_override("font_size", text_size)
	label.add_theme_color_override("font_color", color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	label.position = rect.position
	label.size = rect.size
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
