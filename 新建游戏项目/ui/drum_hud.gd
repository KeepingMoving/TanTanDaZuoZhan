extends CanvasLayer

signal start_requested
signal online_requested
signal wardrobe_requested
signal restart_requested
signal setup_requested
signal pause_requested
signal resume_requested
signal mode_selected
signal nickname_submitted(value: String)
const Modes := preload("res://modes/match_modes.gd")
const Catalog := preload("res://cosmetics/catalog.tres")
const GameType := preload("res://ui/fonts/game_type.gd")
const NicknameTag := preload("res://ui/sky/nickname_tag.gd")
const LobbyButtonArt := preload("res://ui/sky/lobby_button_art.gd")
const ModeCard := preload("res://ui/sky/mode_card.gd")
const SKY := preload("res://ui/sky/cloud_sea.png")

const Sound = preload("res://ui/drum_sound.gd")
const Postcard = preload("res://ui/drum_postcard.gd")
const Standings = preload("res://ui/drum_standings.gd")
const Instrument := preload("res://ui/match/instrument.gd")
const Lettering := preload("res://ui/sky/mode_lettering.gd")
const MatchSheet := preload("res://ui/match/match_sheet.gd")
const RankMedal := preload("res://ui/match/rank_medal.gd")
const INK := Color("#193e59")
const MUTED := Color("#40687a")
const PAPER := Color("#fffdf3")
const CORAL := Color("#b95721")
const MINT := Color("#dcf5f1")
const ICE := Color("#aff1ff")
const SUN := Color("#ffc345")

var _screen := Control.new()
var _safe := Control.new()
var _play := Control.new()
var _shade := ColorRect.new()
var _menu := Panel.new()
var _sheet := MatchSheet.new()
var _headline_row := HBoxContainer.new()
var _medal := RankMedal.new()
var _reveal_tween: Tween
var _sound := Sound.new()
var _font := GameType.face()
var _bold := GameType.face(700)
var _button := Button.new()
var start_button: Button:
	get: return _button
var modal_card: Panel:
	get: return _menu
var selected_mode := "drum"
var _playing_mode := "drum"
var _mode_buttons := HBoxContainer.new()
var _actions := BoxContainer.new()
var _quick_art := LobbyButtonArt.new()
var _friends_art := LobbyButtonArt.new()
var _change := Button.new()
var _boutique := preload("res://ui/sky/boutique_badge.gd").new()
var _pause := Button.new()
var _count_box: Instrument
var _count: Label
var _map_name: Label
var _paused := false
var _postcard := Postcard.new()
var _live_board := Standings.new()
var _rank_viewport: SubViewport
var _rank_image: TextureRect
var _final_board := Standings.new()
var _final_scroll := ScrollContainer.new()
var _standings: Array[Dictionary] = []
var _art: Panel
var _stage := ColorRect.new()
var _stage_material := ShaderMaterial.new()
var _signature: Label
var _sky := TextureRect.new()
var _home_title := TextureRect.new()
var _tag := NicknameTag.new()
var _shop_from_avatar := false
var _nickname := ""
var _home := false
var _home_box := Rect2()
var _home_stacked := false
var _entry_tween: Tween
var _copy := VBoxContainer.new()
var _sheet_header := HBoxContainer.new()
var _sheet_title := Lettering.new()
var _copy_space := Vector2.ZERO
var _side_padding := 0.0
var _preferred_card_height := 0.0
var _available_card_height := 0.0
var _brand: Instrument
var _skin_icon := TextureRect.new()
var _mode_mark := Lettering.new()
var _score_line := HBoxContainer.new()
var _points_label: Label
var _points_unit: Label
var _online_seat := -1
var _own_loops := -1
var _clock: Instrument
var _ranking: Panel
var _rank_tab := preload("res://ui/match/rank_tab.gd").new()
var _rank_tween: Tween
var _rank_reveal := 1.0
var _rank_width := 0.0
var _rank_right := 0.0
var _combo_box: Instrument
var _items_box: Panel
var _grow_chip: Instrument
var _speed_chip: Instrument
var _grow_label: Label
var _speed_label: Label
var _pickup_box: Panel
var _pickup: Label
var _pause_glyph := Instrument.new()
var _count_tween: Tween
var _notice_tween: Tween
var _pickup_timer := Timer.new()
var _shown_big := -1
var _shown_speed := -1
var _time: Label
var _phase: Label
var _combo: Label
var _eyebrow: Label
var _headline: Label
var _description: Label
var _pause_progress := ProgressBar.new()
var _detail: Label
var _earnings: Label
var _combo_tween: Tween
var _results := false
var _seconds_left := 0
var ice_multiplier := 2
var _combo_tip_shown := false
var _notice_priority := false

func _ready() -> void:
	layer = 5
	add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.color = Color(0.06, 0.18, 0.17, 0.50)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sky.texture = SKY
	_sky.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sky.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_sky.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.add_child(_sky)
	_sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	_brand = _instrument(_play, "player", 19)
	_skin_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_skin_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_skin_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skin_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_skin_icon.texture = _postcard.portrait
	_brand.add_child(_skin_icon)
	_brand.add_child(_mode_mark)
	_score_line.alignment = BoxContainer.ALIGNMENT_CENTER
	_score_line.add_theme_constant_override("separation", 3)
	_score_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brand.add_child(_score_line)
	_points_label = _label(_score_line, "0", 22, Instrument.INK, true)
	_points_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_points_unit = _label(_score_line, "分", 11, Instrument.GOLD, true)
	_clock = _instrument(_play, "timer", 19)
	_time = _label(_clock, "03:00", 27, Instrument.INK, true)
	_phase = _label(_clock, "", 12, Instrument.GOLD, true)
	for line in [_time, _phase]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ranking = _instrument(_play, "ranking", 15)
	_ranking.clip_contents = true
	_live_board.configure(false, _font, _bold)
	if OS.has_feature("web") and DisplayServer.is_touchscreen_available():
		# The leaderboard text and medals seldom change while the camera moves.
		_rank_viewport = SubViewport.new()
		_rank_viewport.disable_3d = true
		_rank_viewport.transparent_bg = true
		_rank_viewport.gui_disable_input = true
		_rank_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		_ranking.add_child(_rank_viewport)
		_rank_viewport.add_child(_live_board)
		_rank_image = TextureRect.new()
		_rank_image.texture = _rank_viewport.get_texture()
		_rank_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_rank_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		var blend := CanvasItemMaterial.new()
		blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
		_rank_image.material = blend
		_ranking.add_child(_rank_image)
		_live_board.draw.connect(func() -> void: _rank_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE)
	else:
		_ranking.add_child(_live_board)
	_rank_tab.configure(_bold)
	_ranking.add_child(_rank_tab)
	_rank_tab.toggled.connect(_fold_ranking)
	_pause.text = "暂停"
	_pause.tooltip_text = "暂停比赛"
	_pause.accessibility_name = "暂停比赛"
	_pause.add_theme_font_override("font", _bold)
	_pause.add_theme_font_size_override("font_size", 14)
	_button_palette(_pause, Color("#ebf3d8"), Color("#80a89b"), Instrument.INK)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		_pause.get_theme_stylebox(state).content_margin_right = 9
	_pause.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pause.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_play.add_child(_pause)
	_pause_glyph.build("pause")
	_pause_glyph.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_pause.add_child(_pause_glyph)
	_pause.pressed.connect(func() -> void: pause_requested.emit())
	_count_box = _instrument(_play, "count", 48)
	_count = _pill_label(_count_box, "", Instrument.INK, true)
	_count.add_theme_font_size_override("font_size", 42)
	_map_name = _label(_count_box, "", 22, PAPER, true)
	_map_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_map_name.add_theme_constant_override("outline_size", 5)
	_map_name.add_theme_color_override("font_outline_color", INK)
	_count_box.hide()
	_combo_box = _instrument(_play, "combo", 15)
	_combo = _chip_label(_combo_box)
	_items_box = Panel.new()
	_items_box.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_items_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play.add_child(_items_box)
	_grow_chip = _instrument(_items_box, "grow", 14)
	_grow_chip.accent = Instrument.PINK
	_grow_label = _chip_label(_grow_chip)
	_speed_chip = _instrument(_items_box, "speed", 14)
	_speed_chip.accent = Instrument.BLUE
	_speed_label = _chip_label(_speed_chip)
	_pickup_box = _instrument(_play, "notice", 15)
	_pickup = _chip_label(_pickup_box)

func _instrument(parent: Control, kind: String, radius: int) -> Instrument:
	var part := Instrument.new()
	part.build(kind, radius)
	parent.add_child(part)
	return part

func _chip_label(parent: Panel) -> Label:
	var line := _pill_label(parent, "", Instrument.INK, true)
	line.offset_left = 26
	line.offset_right = -6
	line.add_theme_font_size_override("font_size", 13)
	return line

func _pill_label(panel: Panel, value: String, color: Color, bold: bool = false) -> Label:
	var label := _label(panel, value, 15, color, bold)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return label

func _build_card() -> void:
	_safe.add_child(_menu)
	_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu.add_theme_stylebox_override("panel", _surface(PAPER, 24, true))
	_menu.add_child(_sheet)
	_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_home_title.name = "GameTitle"
	_home_title.texture = preload("res://ui/sky/game_title.png")
	_home_title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_home_title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_home_title.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_home_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(_home_title)
	if OS.has_feature("web"):
		_home_title.visibility_changed.connect(_sync_web_home)
		_sync_web_home()
	_art = _panel(_menu, MINT, 16)
	_stage_material.shader = MatchSheet.Ticket
	_stage_material.set_shader_parameter("portrait_stage", true)
	_stage.material = _stage_material
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.add_child(_stage)
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_postcard.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_postcard.best_badge.configure(_bold)
	_art.add_child(_postcard)
	_signature = _label(_art, "", 15, Color("#153e49"), true)
	_signature.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_postcard.avatar_button.pressed.connect(_open_shop.bind(true))
	_art.add_child(_tag)
	_tag.build(_font, _bold)
	_tag.submitted.connect(func(value: String) -> void: nickname_submitted.emit(value))
	_art.resized.connect(_layout_showcase)
	_art.add_child(_final_scroll)
	_final_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_final_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var scrollbar := _final_scroll.get_v_scroll_bar()
	var track := _surface(Color("#ecddc1"), 4)
	track.content_margin_left = 4
	track.content_margin_right = 4
	scrollbar.add_theme_stylebox_override("scroll", track)
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		scrollbar.add_theme_stylebox_override(state, _surface(Instrument.RIM if state == "grabber" else Instrument.MINT, 4))
	_final_board.configure(true, _font, _bold)
	_final_scroll.add_child(_final_board)
	_final_board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_final_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_menu.add_child(_boutique)
	_boutique.custom_minimum_size = Vector2(115, 38)
	_boutique.text = "商店与衣柜"
	_boutique.pressed.connect(_open_shop.bind(false))
	var modes_group := ButtonGroup.new()
	for id: String in Modes.ENTRIES:
		var tab := ModeCard.new()
		tab.configure(id, Modes.title(id), modes_group)
		_mode_buttons.add_child(tab)
		tab.button_pressed = id == selected_mode
		tab.pressed.connect(_select_mode.bind(id))
	_copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_copy.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu.add_child(_copy)
	_copy.minimum_size_changed.connect(_fit_copy, CONNECT_DEFERRED)
	_copy.add_child(_mode_buttons)
	_copy.add_child(_sheet_header)
	_sheet_title.custom_minimum_size = Vector2(115, 31)
	_sheet_header.add_child(_sheet_title)
	_sheet_header.add_theme_constant_override("separation", 9)
	_eyebrow = _label(_sheet_header, "", 13, MUTED, true)
	_eyebrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tag_style := _surface(Color("#ffffffa6"), 9)
	tag_style.content_margin_left = 8
	tag_style.content_margin_right = 8
	_eyebrow.add_theme_stylebox_override("normal", tag_style)
	_headline_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_headline_row.add_theme_constant_override("separation", 9)
	_copy.add_child(_headline_row)
	_headline_row.add_child(_medal)
	_headline = _label(_headline_row, "", 40, INK, true)
	_headline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_description = _label(_copy, "", 18, INK)
	_pause_progress.show_percentage = false
	_pause_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_progress.custom_minimum_size.y = 5
	_pause_progress.add_theme_stylebox_override("background", _surface(Color("#a7cec5"), 3))
	_pause_progress.add_theme_stylebox_override("fill", _surface(Color("#258a83"), 3))
	_copy.add_child(_pause_progress)
	_detail = _label(_copy, "", 15, MUTED)
	_earnings = _label(_copy, "", 16, Color("#66410f"), true)
	_earnings.name = "MatchEarnings"
	_earnings.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var receipt_style := _surface(Color("#fff0bf"), 9, true, Color("#d8a545"))
	receipt_style.content_margin_left = 12
	receipt_style.content_margin_right = 10
	receipt_style.content_margin_top = 5
	receipt_style.content_margin_bottom = 5
	_earnings.add_theme_stylebox_override("normal", receipt_style)
	_earnings.hide()
	for label: Label in [_headline, _description, _detail]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_copy.add_child(_actions)
	_actions.add_theme_constant_override("separation", 8)
	_style_button(_button, true)
	_actions.add_child(_button)
	_button.pressed.connect(_activate_card)
	_style_button(_change, false)
	_actions.add_child(_change)
	_change.pressed.connect(_secondary_action)
	_quick_art.attach(_button, "quick")
	_friends_art.attach(_change, "friends")

func _secondary_action() -> void:
	if _paused or _results:
		setup_requested.emit()
	else:
		online_requested.emit()

func _style_button(button: Button, primary: bool) -> void:
	button.add_theme_font_override("font", _bold)
	button.add_theme_font_size_override("font_size", 17 if primary else 14)
	_button_palette(button, SUN if primary else MINT, Color("#ad691e") if primary else Color("#85bfc5"),
			Color("#64370b") if primary else INK)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

func _button_palette(button: Button, fill: Color, edge: Color, text_color: Color, active := Color("#147f89")) -> void:
	for state: String in ["font_color", "font_hover_color", "font_focus_color"]:
		button.add_theme_color_override(state, text_color)
	var down_color := active if button.toggle_mode else fill.darkened(0.10)
	var down_text := Color.WHITE if button.toggle_mode else text_color
	button.add_theme_color_override("font_pressed_color", down_text)
	button.add_theme_color_override("font_hover_pressed_color", down_text)
	button.add_theme_stylebox_override("normal", _button_face(fill, edge, 4))
	button.add_theme_stylebox_override("hover", _button_face(fill.lightened(0.13), edge, 4))
	var pressed := _button_face(down_color, edge.darkened(0.18), 2)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	button.add_theme_stylebox_override("focus", _surface(Color.TRANSPARENT, 14, false, Color("#073b5688")))

func _button_face(fill: Color, edge: Color, depth: int) -> StyleBoxFlat:
	var face := _surface(fill, 14, false, edge)
	face.set_border_width_all(1)
	face.border_width_bottom = depth
	return face

func set_nickname(value: String, save_failed := false) -> void:
	_nickname = value
	_tag.set_value(value, save_failed)

func _sync_web_home() -> void:
	JavaScriptBridge.eval("window.tantanSetHomeVisible?.(%s)" % str(_home_title.is_visible_in_tree()))

func set_personal_best(value: int) -> void:
	_postcard.best_badge.set_personal_best(value)

func _open_shop(from_avatar: bool) -> void:
	_shop_from_avatar = from_avatar
	wardrobe_requested.emit()

func focus_wardrobe_button() -> void:
	if _shop_from_avatar:
		_postcard.avatar_button.grab_focus()
	else:
		_boutique.grab_focus()

func set_outfit(skin: String, trail: String, trying := false, impact: String = Catalog.DEFAULT_IMPACT) -> void:
	var product := Catalog.item(skin)
	if product == null or product.slot != "skin":
		product = Catalog.item(Catalog.DEFAULT_SKIN)
	_postcard.portrait = product.portrait
	_skin_icon.texture = product.portrait
	_postcard.avatar_button.accessibility_name = "%s，打开商店与衣柜" % product.label
	_boutique.tooltip_text = ""
	if trying:
		var effect := Catalog.item(trail)
		var contact := Catalog.item(impact)
		_boutique.accessibility_description = "本场试用  ·  %s  /  %s  /  %s" % [product.label,
				effect.label if effect else Catalog.item(Catalog.DEFAULT_TRAIL).label,
				contact.label if contact else Catalog.item(Catalog.DEFAULT_IMPACT).label]
		if not DisplayServer.is_touchscreen_available():
			_boutique.tooltip_text = _boutique.accessibility_description
	else:
		_boutique.accessibility_description = ""

func _select_mode(id: String) -> void:
	selected_mode = id
	mode_selected.emit()

func set_playing_mode(id: String) -> void:
	_playing_mode = id
	for board in [_live_board, _final_board]:
		board.unit = "命" if id == "escape" else "分"
	_mode_mark.texture = Lettering.texture_for(id)
	_mode_mark.accessibility_name = Modes.title(id)
	_sheet_title.texture = _mode_mark.texture
	_sheet_title.accessibility_name = _mode_mark.accessibility_name
	_points_unit.text = "命" if id == "escape" else "分"
	_brand.accent = Lettering.ACCENTS[id]
	_combo_box.accent = _brand.accent
	_brand.queue_redraw()
	_combo_box.queue_redraw()

func _activate_card() -> void:
	if _paused:
		resume_requested.emit()
	elif _results:
		restart_requested.emit()
	else:
		start_requested.emit()

func show_intro(round_seconds: int = 180, _ice_seconds: int = 30, multiplier: int = 2) -> void:
	var entering := not _home or not _menu.visible
	_set_home(true)
	set_playing_mode(selected_mode)
	_boutique.show()
	_mode_buttons.show()
	_mode_buttons.get_node(NodePath(selected_mode)).button_pressed = true
	_paused = false
	_results = false
	_count_box.hide()
	_standings.clear()
	_live_board.set_standings(_standings)
	_update_own_rank()
	_change.text = "好友同玩"
	_change.show()
	_postcard.show()
	_final_scroll.hide()
	_pause_progress.max_value = maxi(1, round_seconds)
	_pause_progress.hide()
	ice_multiplier = multiplier
	_button.text = "快速匹配"
	_button.tooltip_text = "快速匹配 · " + Modes.title(selected_mode)
	_play.hide()
	_shade.hide()
	_menu.show()
	_layout()
	if entering:
		_button.grab_focus()
		_animate_card()

func update_standings(rows: Array[Dictionary], live_update := false) -> void:
	_standings.assign(rows)
	var previous_count := _live_board.rows.size()
	_live_board.set_standings(rows)
	_update_own_rank()
	if _live_board.rows.size() != previous_count:
		_size_live_board()
	if _playing_mode == "paint":
		for row in rows:
			if row.seat != maxi(0, _online_seat):
				continue
			var count := int(row.loops)
			if live_update and _own_loops >= 0 and count > _own_loops and not _paused and not _results:
				_sound.paint_capture()
				_notice("围地成功")
			_own_loops = count
			break

func _update_own_rank() -> void:
	for row in _live_board.rows:
		if row.seat == _live_board.my_seat:
			_rank_tab.set_rank(row.rank)
			return
	_rank_tab.set_rank(0)

func set_online_seat(seat: int) -> void:
	_online_seat = seat
	for board in [_live_board, _final_board]:
		board.my_seat = maxi(0, seat)
		board.set_standings(_standings)
	_update_own_rank()
	set_playing_mode(_playing_mode)
	_pause.text = "菜单" if seat >= 0 else "暂停"
	_pause.accessibility_name = "对局菜单" if seat >= 0 else "暂停比赛"
	_pause.tooltip_text = _pause.accessibility_name
	_pause_glyph.set_indicator(1 if seat >= 0 else 0, Instrument.MINT)

func show_result(score: int, best_combo: int, end_reason := "", wallet_text := "", friend_room := false) -> void:
	var entering := not _results or not _menu.is_visible_in_tree()
	_set_home(false)
	_boutique.hide()
	_paused = false
	_results = true
	_count_box.hide()
	_mode_buttons.hide()
	_change.text = "返回房间" if friend_room else "返回大厅"
	_change.show()
	_postcard.hide()
	_final_scroll.show()
	if entering:
		_final_scroll.scroll_vertical = 0
	if _standings.is_empty():
		_standings.append({"seat": maxi(0, _online_seat), "name": _nickname, "score": score, "rank": 1, "best_combo": best_combo})
	_final_board.set_standings(_standings)
	var winners := 0
	var my_rank := 0
	for row in _standings:
		if row.rank == 1:
			winners += 1
		if row.seat == maxi(0, _online_seat):
			my_rank = int(row.rank)
	var winner := "%d 位选手并列第一" % winners if winners > 1 else "%s夺冠" % _standings[0].name
	var summary := "%d 分   ·   最长 %d 连击" % [score, best_combo]
	if _playing_mode == "paint":
		for row in _standings:
			if row.seat == maxi(0, _online_seat):
				summary = "持地 %d 格   ·   终场 %d 分" % [row.get("held", 0), score]
	elif _playing_mode == "escape":
		var cause: String = {"last_survivor": "最后一名存活者", "all_out": "全员淘汰",
				"zone_closed": "安全圈关闭", "time_up": "时间到"}.get(end_reason, "")
		if not cause.is_empty():
			winner = cause + "   ·   " + winner
		for row in _standings:
			if row.seat == maxi(0, _online_seat):
				var life_text := "清圈前剩余" if end_reason == "zone_closed" else "剩余"
				summary = "%s %d 条命   ·   存活 %.1f 秒" % [life_text, row.get("rank_lives", score), row.get("survival", 0.0)]
	_earnings.text = wallet_text
	_earnings.visible = not wallet_text.is_empty()
	_medal.show()
	_medal.set_placement(my_rank)
	_pause_progress.hide()
	_stage.hide()
	_signature.hide()
	_art.add_theme_stylebox_override("panel", _surface(Color("#fffcf0"), 16, true, Color("#e3c389")))
	_headline.add_theme_color_override("font_color", Color("#815020"))
	_description.add_theme_color_override("font_color", Color("#624429"))
	var heading := "在线结算" if _online_seat >= 0 else "自由练习"
	_show_card(heading, "第 %d 名" % my_rank, summary, winner, "再来一局")
	if entering:
		_animate_sheet(true)

func _show_card(eyebrow: String, title: String, body: String, detail: String, action: String) -> void:
	if not _results:
		_earnings.hide()
	_eyebrow.text = eyebrow
	_headline.text = title
	_description.text = body
	_detail.text = detail
	_detail.visible = not detail.is_empty()
	_button.text = action
	_play.hide()
	_shade.visible = not _home
	_menu.show()
	_layout()
	_button.grab_focus()

func _animate_sheet(finished: bool) -> void:
	_reset_reveal()
	_sheet.present(finished)
	_menu.modulate.a = 0.85
	_reveal_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_reveal_tween.tween_property(_menu, "modulate:a", 1.0, 0.20)
	if finished:
		_medal.celebrate()
		_final_board.celebrate()
		if _medal.tier < 4:
			_medal.pivot_offset = _medal.size * 0.5
			_medal.scale = Vector2.ONE * 0.68
			_medal.rotation = -0.14
			_reveal_tween.tween_property(_medal, "scale", Vector2.ONE, 0.42).set_trans(Tween.TRANS_BACK)
			_reveal_tween.tween_property(_medal, "rotation", 0.0, 0.38)
		_final_scroll.modulate.a = 0.3
		_reveal_tween.tween_property(_final_scroll, "modulate:a", 1.0, 0.32).set_delay(0.08)

func _reset_reveal() -> void:
	if _reveal_tween:
		_reveal_tween.kill()
	_menu.modulate = Color.WHITE
	_medal.scale = Vector2.ONE
	_medal.rotation = 0.0
	_medal.stop()
	_final_scroll.modulate = Color.WHITE

func _set_home(value: bool) -> void:
	if _home == value:
		return
	_home = value
	if value:
		_earnings.hide()
	_sky.visible = value
	_tag.visible = value
	_home_title.visible = value
	_sheet_header.visible = not value
	_sheet.visible = not value
	_headline_row.visible = not value
	_stage.hide()
	_signature.hide()
	_reset_reveal()
	for label: Label in [_eyebrow, _headline, _description, _detail]:
		label.visible = not value
	_quick_art.visible = value
	_friends_art.visible = value
	_postcard.home = value
	_layout_showcase()
	if value:
		_menu.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		_art.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		_button.tooltip_text = ""
		_actions.vertical = false
		_menu.add_theme_stylebox_override("panel", _surface(Color.TRANSPARENT, 24, true))
	_style_button(_button, true)
	_style_button(_change, false)
	for action: Button in [_button, _change]:
		action.clip_text = value
		if value:
			for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
				action.add_theme_stylebox_override(state, StyleBoxEmpty.new())
			for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
				action.add_theme_color_override(state, Color.TRANSPARENT)

func _animate_card() -> void:
	if _entry_tween:
		_entry_tween.kill()
	_menu.modulate.a = 0.85
	_entry_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_entry_tween.tween_property(_menu, "modulate:a", 1.0, 0.16)

func show_play(layout_index := 0) -> void:
	_set_home(false)
	_boutique.hide()
	_mode_buttons.hide()
	_own_loops = -1
	_combo_tip_shown = false
	_phase.text = ""
	_phase.hide()
	_layout_timer()
	_seconds_left = -1
	_count.text = ""
	_map_name.text = Modes.MAPS[_playing_mode][layout_index]
	_points_label.text = "0"
	_results = false
	_paused = false
	_count_box.hide()
	_pause.show()
	_button.release_focus()
	_shade.hide()
	_menu.hide()
	_play.show()
	_combo_box.hide()
	_pickup_timer.stop()
	_pickup_timer.paused = false
	_pickup_box.hide()
	update_items(0.0, 0.0)

func show_countdown(seconds: int) -> void:
	_count_box.visible = seconds > 0
	if seconds <= 0 or _count.text == str(seconds):
		return
	_count.text = str(seconds)
	_count_box.set_indicator(seconds, _brand.accent)
	if _count_tween:
		_count_tween.kill()
	_count.pivot_offset = _count_box.size * 0.5
	_count.scale = Vector2.ONE * 1.18
	_count_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_count_tween.tween_property(_count, "scale", Vector2.ONE, 0.19)

func show_paused() -> void:
	_set_home(false)
	_boutique.hide()
	_mode_buttons.hide()
	_paused = true
	_results = false
	_pickup_timer.paused = true
	_postcard.show()
	_final_scroll.hide()
	_medal.hide()
	_stage.show()
	_signature.text = _nickname
	_signature.visible = not _nickname.is_empty()
	_pause_progress.visible = _online_seat < 0
	_pause_progress.value = _seconds_left
	_art.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_headline.add_theme_color_override("font_color", Color("#174e55"))
	_description.add_theme_color_override("font_color", Color("#22676b"))
	_change.text = "离开比赛" if _online_seat >= 0 else "返回大厅"
	_change.show()
	if _online_seat >= 0:
		_show_card("在线对战", "对局菜单", "线上比赛仍在继续。", "离开比赛会放弃本局席位。", "继续对局")
	else:
		_show_card("自由练习", "已暂停", "剩余时间   " + _time.text, "", "继续对局")
	_animate_sheet(false)

func hide_paused() -> void:
	_paused = false
	_pickup_timer.paused = false
	_button.release_focus()
	_menu.hide()
	_shade.hide()
	_play.show()

func update_items(big_remaining: float, speed_remaining: float) -> void:
	var big_seconds := ceili(maxf(big_remaining, 0.0))
	var speed_seconds := ceili(maxf(speed_remaining, 0.0))
	if _shown_big == big_seconds and _shown_speed == speed_seconds:
		return
	_shown_big = big_seconds
	_shown_speed = speed_seconds
	_grow_chip.visible = big_seconds > 0
	_speed_chip.visible = speed_seconds > 0
	_items_box.visible = _grow_chip.visible or _speed_chip.visible
	_grow_label.text = "变大 %d 秒" % big_seconds
	_speed_label.text = "加速 %d 秒" % speed_seconds
	_layout_effects()

func show_pickup(kind: StringName) -> void:
	_sound.pickup(kind)
	_notice("拾取变大" if kind == &"grow" else "拾取加速")

func show_drum_finale() -> void:
	var scoring := "得分翻倍" if ice_multiplier == 2 else "得分 × %d" % ice_multiplier
	_notice("狂欢时刻\n鼓变大，地更滑\n" + scoring, 3.4, true)

func _notice(message: String, seconds := 1.2, priority := false) -> void:
	if _notice_priority and not _pickup_timer.is_stopped() and not priority:
		return
	_notice_priority = priority
	_pickup.text = message
	_size_notice()
	if _notice_tween:
		_notice_tween.kill()
	_pickup_box.show()
	_pickup_box.modulate.a = 0.55
	_notice_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_notice_tween.tween_property(_pickup_box, "modulate:a", 1.0, 0.14)
	_pickup_timer.start(seconds)

func _size_notice() -> void:
	var lines := _pickup.text.split("\n").size()
	_pickup_box.size = Vector2(133, 10 + 21 * lines) if lines > 1 else Vector2(121, 29)

func update_status(seconds_left: int, score: int, combo: int, best_combo: int, ice: bool) -> void:
	var safe_seconds := maxi(0, seconds_left)
	if _seconds_left < 0:
		_pause_progress.max_value = maxi(1, safe_seconds)
	if _seconds_left != safe_seconds:
		@warning_ignore("integer_division")
		_time.text = "%02d:%02d" % [safe_seconds / 60, safe_seconds % 60]
	_seconds_left = safe_seconds
	_points_label.text = str(score)
	_brand.accessibility_name = "%s，%d %s" % [_mode_mark.accessibility_name, score, _points_unit.text]
	if _playing_mode == "escape":
		return
	var caption: String
	if _playing_mode == "paint":
		_combo.text = "闭环  %d 次" % maxi(_own_loops, 0)
		_combo_box.visible = _own_loops > 0
		caption = "新占双倍" if ice else ""
	else:
		_combo.text = "%d 连击  ·  最高 %d" % [combo, best_combo]
		_combo_box.visible = best_combo > 0
		if ice:
			caption = "冰面 · 双倍" if ice_multiplier == 2 else "冰面 · %d 倍" % ice_multiplier
	_set_phase(caption, Instrument.BLUE)

func _set_phase(caption: String, color: Color) -> void:
	if _phase.text == caption:
		return
	_phase.text = caption
	_phase.visible = not caption.is_empty()
	_phase.add_theme_color_override("font_color", color)
	_layout_timer()

func escape_status(state: Dictionary, seat: int) -> void:
	if _playing_mode != "escape":
		return
	match state.phase:
		"open": _set_phase("", Instrument.MINT)
		"warning": _set_phase("即将缩圈", Instrument.GOLD)
		_: _set_phase("最后缩圈" if state.get("next_radius", -1.0) == 0.0 else "安全圈收缩", Instrument.PINK)
	var health: int = state.lives[seat]
	var grace := ceili(float(state.protected_left[seat]))
	if health == 0:
		if _pickup_box.visible:
			# The local seat can lose its last life before its previous pickup or respawn toast expires.
			_pickup_timer.stop()
			if _notice_tween:
				_notice_tween.kill()
			_pickup_box.hide()
	_points_label.text = str(health)
	_combo_box.visible = grace > 0 or health == 0
	_combo.text = "复活保护  %d 秒" % grace if health > 0 else "已淘汰 · 观战中"

func show_respawn() -> void:
	_notice("出圈 · 已复活")

func hit_feedback(combo: int, points: int) -> void:
	_sound.hit(combo)
	if combo >= 2 and not _combo_tip_shown and _playing_mode == "drum":
		_combo_tip_shown = true
		_notice("连击越高分越多\n第 %d 鼓 +%d 分" % [combo, points], 2.2)
	if _combo_tween:
		_combo_tween.kill()
	_combo.modulate = Color("#ffd199")
	_points_label.pivot_offset = _points_label.size * 0.5
	_points_label.scale = Vector2.ONE * 1.09
	_combo_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_combo_tween.tween_property(_combo, "modulate", Color.WHITE, 0.32)
	_combo_tween.tween_property(_points_label, "scale", Vector2.ONE, 0.21)

func other_drum_hit(combo: int, proximity: float) -> void:
	_sound.rival_hit(combo, proximity)

func local_drum_hit() -> void:
	_sound.hit(0)

func ball_bump(closing_speed: float) -> void:
	_sound.ball_bump(closing_speed)

func play_launch() -> void:
	_sound.launch()

func play_full_charge() -> void:
	_sound.full_charge()

func blocks_input(screen_pos: Vector2) -> bool:
	if _menu.visible or _count_box.visible:
		return true
	for region: Control in [_brand, _clock, _ranking, _combo_box, _items_box, _pickup_box, _pause]:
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
	var stacked := bounds.size.x < bounds.size.y * (1.08 if _home else 0.92)
	var reference := Vector2(430, 690) if stacked else Vector2(1000, 605)
	var minimum := Vector2(310, 450) if stacked else Vector2(540, 306)
	var fit := minf(bounds.size.x / reference.x, bounds.size.y / reference.y)
	var window_size := Vector2(get_window().size)
	var layout_width := GameType.layout_pixel_width(get_window())
	if layout_width > 0.0:
		fit = maxf(fit, _screen.size.x / layout_width)
	fit = minf(fit, minf(bounds.size.x / minimum.x, bounds.size.y / minimum.y))
	# Font auto-oversampling accounts for the viewport, but not the enlarged
	# safe-area Control used by narrow windows. Rasterize at the final density.
	var font_density := clampf(ceilf(fit * window_size.x / _screen.size.x), 1.0, 4.0)
	if OS.has_feature("web"):
		# A portrait viewport can be less than a third of the design width.
		# Apply the density to the actual CJK glyphs, including world-space names
		# and theme fallbacks. This never increases the game's render target.
		var glyph_density := maxf(2.0, font_density)
		if not is_equal_approx(get_viewport().oversampling_override, glyph_density):
			get_viewport().oversampling_override = glyph_density
	else:
		GameType.fit_native(_font, _bold, font_density)
	_safe.position = bounds.position
	_safe.scale = Vector2.ONE * fit
	_safe.size = bounds.size / fit
	var area := _safe.size
	_layout_card(area, stacked)
	_layout_play(area)

func _layout_card(area: Vector2, stacked: bool) -> void:
	if _home:
		_layout_home(area, stacked)
		return
	var small := area.y < 415 or area.x < 390
	var margin := 12.0 if small else 20.0
	var size_limit := area - Vector2.ONE * margin * 2.0
	var card_size: Vector2
	var pad := 16.0 if small else 26.0
	var gap := 16.0 if small else 28.0
	_side_padding = 0.0 if stacked else pad
	_available_card_height = size_limit.y
	if stacked:
		card_size.x = minf(size_limit.x, 520.0)
		card_size.y = minf(size_limit.y, card_size.x * 1.34 + 42.0)
		var art_height := clampf(card_size.y * 0.40, 94.0, card_size.y - (245.0 if _results else 233.0))
		var art_top := card_size.y - pad - art_height if _results else pad
		var copy_top := pad if _results else pad + art_height + gap
		_place(_art, pad, art_top, card_size.x - 2.0 * pad, art_height)
		_copy.position = Vector2(pad + 3, copy_top)
		_copy_space = Vector2(card_size.x - 2.0 * pad - 6, card_size.y - 2.0 * pad - art_height - gap)
	else:
		card_size.x = minf(size_limit.x, maxf(615.0, minf(area.x * 0.82, area.y * 1.76)))
		if _results:
			card_size.y = minf(size_limit.y, clampf(area.y * 0.74, 262.0, 416.0))
		else:
			card_size.y = minf(size_limit.y, clampf(area.y * 0.58, 241.0, 352.0))
		var art_width := card_size.x * (0.45 if _results else 0.39)
		var art_x := card_size.x - pad - art_width if _results else pad
		var copy_x := pad if _results else pad + art_width + gap
		_place(_art, art_x, pad, art_width, card_size.y - 2.0 * pad)
		_copy.position = Vector2(copy_x, pad)
		_copy_space = Vector2(card_size.x - 2.0 * pad - art_width - gap, card_size.y - 2.0 * pad)
	_menu.size = card_size
	_preferred_card_height = card_size.y
	_menu.position = ((area - card_size) * 0.5).round()
	_copy.add_theme_constant_override("separation", 7 if small else 12)
	_sheet_title.custom_minimum_size = Vector2(92, 26) if small else Vector2(115, 33)
	_medal.custom_minimum_size = Vector2(45, 58) if small else Vector2(68, 86)
	_headline.add_theme_font_size_override("font_size", 32 if small else 48)
	_eyebrow.add_theme_font_size_override("font_size", 17 if stacked else 13)
	_signature.add_theme_font_size_override("font_size", 17 if stacked else 15)
	_description.add_theme_font_size_override("font_size", 19 if stacked else (15 if small else 18))
	_detail.add_theme_font_size_override("font_size", 17 if stacked else (13 if small else 15))
	_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button.custom_minimum_size = Vector2(92, 41 if small else 47)
	_button.size_flags_stretch_ratio = 1.0
	_change.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_change.custom_minimum_size = Vector2(86, 41 if small else 47)
	_button.add_theme_font_size_override("font_size", 16 if small else 18)
	_change.add_theme_font_size_override("font_size", 15 if small else 16)
	_button_palette(_button, Color("#ffd364") if _results else Color("#1a817b"), Color("#ae712a") if _results else Color("#165e63"), Color("#613c19") if _results else Color.WHITE)
	_button_palette(_change, Color("#fff9e9") if _results else Color("#f1faf3"), Color("#ccae79") if _results else Color("#93bcb6"), INK)
	_fit_copy()

func _layout_home(area: Vector2, stacked: bool) -> void:
	_home_stacked = stacked
	_menu.position = Vector2.ZERO
	_menu.size = area
	var small := area.y < 430 or area.x < 395
	var pad := clampf(minf(area.x, area.y) * 0.029, 8.0, 20.0)
	var left := maxf(clampf(area.x * 0.045, 14.0, 48.0), (area.x - 1056.0) * 0.5)
	var room_w := area.x - 2.0 * left
	var title_w := minf(room_w * 0.80, 350.0) if stacked else minf(room_w * 0.49, area.y * 0.75)
	var title_h := title_w * _home_title.texture.get_height() / _home_title.texture.get_width()
	_place(_home_title, (area.x - title_w) * 0.5, pad, title_w, title_h)
	var shop_w := 116.0 if stacked or small else 157.0
	var shop_h := 40.0 if stacked or small else 52.0
	var portrait := area.y > area.x
	var sign_parent: Control = _postcard if portrait else _menu
	if _boutique.get_parent() != sign_parent:
		_boutique.reparent(sign_parent, false)
	_postcard.portrait_shop = _boutique if portrait else null
	var top := pad + title_h
	if portrait:
		_boutique.size = Vector2(shop_w, shop_h)
	else:
		var shop_x := area.x - left - shop_w
		var shop_y := pad + maxf(0.0, (title_h - shop_h) * 0.30)
		if shop_x < _home_title.get_rect().end.x + 8.0:
			shop_y = top + 2.0
		_place(_boutique, shop_x, shop_y, shop_w, shop_h)
		top = maxf(top, shop_y + shop_h)
	top += 5.0 if stacked else pad * 0.45
	var usable_h := area.y - top - 1.65 * pad
	if stacked:
		var width := minf(room_w, 510.0)
		_home_box = Rect2((area.x - width) * 0.5, top, width, usable_h)
		var portrait_w := minf(width, 350.0)
		_place(_art, (area.x - portrait_w) * 0.5, top, portrait_w, 90.0)
	else:
		var gap := clampf(room_w * 0.042, 14.0, 44.0)
		var left_w := floorf(room_w * 0.32)
		var portrait_h := minf(usable_h, left_w * 1.30)
		_place(_art, left, top + (usable_h - portrait_h) * 0.5, left_w, portrait_h)
		_home_box = Rect2(left + left_w + gap, top, room_w - left_w - gap, usable_h)
	var separation := 9 if small else 16
	_copy.add_theme_constant_override("separation", separation)
	_mode_buttons.add_theme_constant_override("separation", 7 if small else 14)
	_actions.vertical = false
	# Keep any odd layout pixel in the gutter instead of making one button wider.
	var action_gap := separation + posmod(floori(_home_box.size.x) - separation, 2)
	_actions.add_theme_constant_override("separation", action_gap)
	var action_height := 42.0 if small else 50.0
	var controls_h := action_height + separation
	var art_reserve := clampf(usable_h * 0.46, 135.0, 255.0) if stacked else 0.0
	if portrait:
		art_reserve += shop_h
	var image_w := (_home_box.size.x - (_mode_buttons.get_child_count() - 1) * _mode_buttons.get_theme_constant("separation")) / _mode_buttons.get_child_count()
	_mode_buttons.custom_minimum_size.y = clampf(image_w * 1.32, 76.0, maxf(76.0, usable_h - controls_h - art_reserve))
	for action: Button in [_button, _change]:
		action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		action.size_flags_stretch_ratio = 1.0
		action.custom_minimum_size = Vector2(79, action_height)
		action.add_theme_font_size_override("font_size", 17 if small else 22)
	_fit_copy()

func _layout_showcase() -> void:
	var extent := _art.size
	if not _home:
		_stage_material.set_shader_parameter("sheet_size", extent)
		var signature_h := clampf(extent.y * 0.13, 20, 32)
		_place(_postcard, 4, 3, extent.x - 8, maxf(0, extent.y - signature_h - 5))
		_place(_signature, 6, extent.y - signature_h - 5, extent.x - 12, signature_h)
		return
	var name_w := minf(extent.x * 0.90, 214.0)
	var name_h := clampf(extent.y * 0.11, 34, 43)
	var gap := clampf(extent.y * 0.025, 5, 11)
	_place(_tag, (extent.x - name_w) * 0.5, extent.y - name_h, name_w, name_h)
	_place(_postcard, 0, 0, extent.x, maxf(0, extent.y - name_h - gap))

func _fit_copy() -> void:
	# Wrapped labels publish their new minimum height after their width changes.
	if _home:
		var min_content := _copy.get_combined_minimum_size().y
		var space := maxf(0, _home_box.size.y - min_content)
		var offset_y := space * 0.5
		if _home_stacked:
			var gap := float(_copy.get_theme_constant("separation"))
			var shop_height := _boutique.size.y if _postcard.portrait_shop else 0.0
			_art.size.y = minf(maxf(0.0, space - gap), _art.size.x * 1.22 + shop_height)
			var inset := maxf(0.0, (space - _art.size.y - gap) * 0.5)
			_art.position.y = _home_box.position.y + inset
			offset_y = inset + _art.size.y + gap
		_copy.position = (_home_box.position + Vector2(0, offset_y)).round()
		_copy.size = Vector2(_home_box.size.x, min_content)
		return
	_copy.size = _copy_space
	if _side_padding > 0.0:
		var content_height := _copy.get_combined_minimum_size().y
		var required := ceilf(content_height + 2.0 * _side_padding)
		var height := clampf(required, _preferred_card_height, _available_card_height)
		_menu.size.y = height
		_menu.position.y = roundf((_safe.size.y - height) * 0.5)
		var body_height := height - 2.0 * _side_padding
		_copy.size.y = body_height
		_art.size.y = minf(body_height, _final_board.preferred_result_height()) if _results else body_height
		_art.position.y = (height - _art.size.y) * 0.5
	elif _results:
		# A wrapped winner, wallet message or long action can add rows after layout.
		var pad := _copy.position.y
		var gap := 12.0
		var copy_min := _copy.get_combined_minimum_size().y
		var height := minf(_available_card_height, maxf(_preferred_card_height, 2 * pad + copy_min + gap + 112))
		_menu.size.y = height
		_menu.position.y = roundf((_safe.size.y - height) * 0.5)
		var room := height - 2 * pad - gap
		_art.size.y = minf(_final_board.preferred_result_height(), minf(height * 0.48, maxf(1, room - copy_min)))
		_art.position.y = height - pad - _art.size.y
		_copy.size.y = room - _art.size.y

func _layout_play(area: Vector2) -> void:
	var edge := clampf(minf(area.x, area.y) * 0.025, 8.0, 16.0)
	var narrow := area.x < 490
	var compact := area.y < 440 or narrow
	var h := 52.0 if compact else 63.0
	var player_w := 155.0 if compact else 185.0
	var board_w := 148.0 if compact else 188.0
	var clock_w := 99.0 if compact else 114.0
	var clock_x := area.x - edge - clock_w if narrow else (area.x - clock_w) * 0.5
	var board_y := edge + h + 9.0 if narrow else edge
	_place(_brand, edge, edge, player_w, h)
	var face_x := player_w * 0.185
	var icon_size := h * 0.65
	_place(_skin_icon, face_x - icon_size * 0.5, (h - icon_size) * 0.5, icon_size, icon_size)
	var text_left := player_w * 0.35
	var text_w := player_w * 0.56
	_place(_mode_mark, text_left, h * 0.14, text_w, h * 0.38)
	_points_label.add_theme_font_size_override("font_size", 18 if compact else 21)
	_place(_score_line, player_w * 0.35, h * 0.45, player_w * 0.50, h * 0.36)
	_clock.position = Vector2(clock_x, edge)
	_clock.size.x = clock_w
	_time.add_theme_font_size_override("font_size", 24 if compact else 28)
	_layout_timer()
	_rank_width = board_w
	_rank_right = area.x - edge
	_ranking.position.y = board_y
	_size_live_board()
	_pickup_box.position = Vector2(edge, edge + h + 8)
	_size_notice()
	_place(_combo_box, edge, area.y - edge - 33, 148, 33)
	_place(_pause, area.x - edge - 70, area.y - edge - 44, 70, 44)
	_place(_pause_glyph, 6, 0, 21, 44)
	var count_w := 68 if compact else 84
	_place(_count_box, (area.x - count_w) * 0.5, area.y * 0.43 - count_w * 0.5, count_w, count_w)
	_place(_map_name, (count_w - 184.0) * 0.5, count_w + 1, 184.0, 32.0)

func _layout_timer() -> void:
	if not _clock or _clock.size.x <= 0:
		return
	var base := 36.0 if _clock.size.x < 105.0 else 41.0
	_clock.size.y = base + (16.0 if _phase.visible else 0.0)
	_place(_time, 2, 0, _clock.size.x - 4, base)
	_place(_phase, 2, base - 4, _clock.size.x - 4, 18)

func _fold_ranking(folded: bool) -> void:
	if _rank_tween:
		_rank_tween.kill()
	var target := 0.0 if folded else 1.0
	_rank_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_rank_tween.tween_method(_set_rank_reveal, _rank_reveal, target, 0.16)

func _set_rank_reveal(value: float) -> void:
	_rank_reveal = value
	_size_live_board()

func _size_live_board() -> void:
	if _rank_width <= 0.0:
		return
	var row_height := 20.0 if _rank_width < 170 else 23.5
	var rows_height := row_height * maxi(1, _live_board.rows.size()) + 3.0
	var width := lerpf(111.0, _rank_width, _rank_reveal)
	var header := 44.0
	_ranking.position.x = _rank_right - width
	_ranking.size = Vector2(width, header + (rows_height + 9) * _rank_reveal)
	_place(_rank_tab, 0, 0, width, header)
	if _rank_viewport:
		var extent := Vector2i(ceili(width - 8), ceili(rows_height))
		_rank_viewport.size = extent * 2
		_rank_viewport.size_2d_override = extent
		_rank_viewport.size_2d_override_stretch = true
		_live_board.size = Vector2(extent)
		_place(_rank_image, 4, header - 1, width - 8, rows_height)
		_rank_image.visible = _rank_reveal > 0.01
		_rank_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	else:
		_place(_live_board, 4, header - 1, width - 8, rows_height)
	_live_board.visible = _rank_reveal > 0.01
	_layout_effects()

func _layout_effects() -> void:
	if not _ranking or not _items_box:
		return
	var dual := _grow_chip.visible and _speed_chip.visible
	var stack := _ranking.size.x < 170
	var chip_w := 89.0
	var chip_h := 29.0
	var width := chip_w * 2 + 5 if dual and not stack else chip_w
	var height := chip_h * 2 + 4 if dual and stack else chip_h
	_place(_items_box, _ranking.position.x + _ranking.size.x - width, _ranking.position.y + _ranking.size.y + 7, width, height)
	_place(_grow_chip, 0, 0, chip_w, chip_h)
	_place(_speed_chip, width - chip_w, height - chip_h, chip_w, chip_h)

func _panel(parent: Control, color: Color, radius: int = 14) -> Panel:
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", _hud_surface(color, radius))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	return panel

func _hud_surface(fill: Color, radius: int) -> StyleBoxFlat:
	var style := _surface(fill, radius, true, Color("#ffffffbb"))
	style.shadow_color = Color("#193e5942")
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 3)
	return style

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
