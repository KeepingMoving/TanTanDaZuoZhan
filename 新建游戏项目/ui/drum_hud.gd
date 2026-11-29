extends CanvasLayer

signal start_requested
signal online_requested
signal wardrobe_requested
signal restart_requested
signal setup_requested
signal pause_requested
signal resume_requested
signal mode_selected
const Modes := preload("res://modes/match_modes.gd")
const Catalog := preload("res://cosmetics/catalog.tres")

const Sound = preload("res://ui/drum_sound.gd")
const Postcard = preload("res://ui/drum_postcard.gd")
const Standings = preload("res://ui/drum_standings.gd")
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
var start_button: Button:
	get: return _button
var modal_card: Panel:
	get: return _menu
var selected_difficulty := 1
var selected_mode := "drum"
var _playing_mode := "drum"
var _mode_buttons := HBoxContainer.new()
var _levels := HBoxContainer.new()
var _level_group := ButtonGroup.new()
var _actions := HBoxContainer.new()
var _change := Button.new()
var _boutique := Button.new()
var _pause := Button.new()
var _count_box: Panel
var _count: Label
var _paused := false
var _postcard := Postcard.new()
var _live_board := Standings.new()
var _final_board := Standings.new()
var _final_scroll := ScrollContainer.new()
var _standings: Array[Dictionary] = []
var _art: Panel
var _copy := VBoxContainer.new()
var _copy_space := Vector2.ZERO
var _side_padding := 0.0
var _preferred_card_height := 0.0
var _available_card_height := 0.0
var _brand: Panel
var _brand_value: Label
var _online_seat := -1
var _own_loops := -1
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
var _combo: Label
var _eyebrow: Label
var _headline: Label
var _description: Label
var _detail: Label
var _combo_tween: Tween
var _results := false
var _in_ice := false
var _seconds_left := 0
var _ice_caption := "双倍"
var _skin_label := "奶蛙"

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
	_brand_value = _stat(_brand, "弹弹大作战", "离线击鼓")
	_clock = _panel(_play, PAPER)
	_time = _stat(_clock, "常规时间", "03:00")
	_phase = _clock.get_node("Caption")
	_ranking = _panel(_play, PAPER)
	_live_board.configure(false, _font, _bold)
	_ranking.add_child(_live_board)
	_live_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause.text = "暂停"
	_style_button(_pause, false)
	_play.add_child(_pause)
	_pause.pressed.connect(func() -> void: pause_requested.emit())
	_count_box = _panel(_play, INK, 20)
	_count = _pill_label(_count_box, "", PAPER, true)
	_count.add_theme_font_size_override("font_size", 38)
	_count_box.hide()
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
	_postcard.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.add_child(_postcard)
	_postcard.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art.add_child(_final_scroll)
	_final_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_final_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_final_board.configure(true, _font, _bold)
	_final_scroll.add_child(_final_board)
	_final_board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_final_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_art.add_child(_mode_buttons)
	_art.add_child(_boutique)
	_boutique.position = Vector2(6, 6)
	_boutique.custom_minimum_size = Vector2(106, 36)
	_boutique.text = "商店与衣柜"
	_style_button(_boutique, false)
	_boutique.pressed.connect(func() -> void: wardrobe_requested.emit())
	_mode_buttons.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_mode_buttons.offset_left = 5
	_mode_buttons.offset_right = -5
	_mode_buttons.offset_top = -39
	_mode_buttons.offset_bottom = -5
	_mode_buttons.add_theme_constant_override("separation", 2)
	var modes_group := ButtonGroup.new()
	for id: String in Modes.ENTRIES:
		var tab := Button.new()
		tab.name = id
		tab.text = Modes.title(id)
		tab.toggle_mode = true
		tab.button_group = modes_group
		tab.button_pressed = id == selected_mode
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_button(tab, false)
		tab.pressed.connect(_select_mode.bind(id))
		_mode_buttons.add_child(tab)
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
	_copy.add_child(_levels)
	_levels.add_theme_constant_override("separation", 5)
	for i: int in range(3):
		var option := Button.new()
		option.text = ["低难度", "中难度", "高难度"][i]
		option.toggle_mode = true
		option.button_group = _level_group
		option.button_pressed = i == selected_difficulty
		_style_button(option, false)
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.pressed.connect(_select_difficulty.bind(i))
		_levels.add_child(option)
	_copy.add_child(_actions)
	_actions.add_theme_constant_override("separation", 8)
	_style_button(_button, true)
	_actions.add_child(_button)
	_button.pressed.connect(_activate_card)
	_style_button(_change, false)
	_actions.add_child(_change)
	_change.pressed.connect(_secondary_action)

func _secondary_action() -> void:
	if _paused or _results:
		setup_requested.emit()
	else:
		online_requested.emit()

func _style_button(button: Button, primary: bool) -> void:
	button.add_theme_font_override("font", _bold)
	button.add_theme_font_size_override("font_size", 17 if primary else 14)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, PAPER if primary or state == "font_pressed_color" else INK)
	button.add_theme_color_override("font_hover_pressed_color", PAPER)
	button.add_theme_stylebox_override("normal", _surface(INK if primary else MINT, 10))
	button.add_theme_stylebox_override("hover", _surface(Color("#32675c") if primary else Color("#a9d9bf"), 10))
	var pressed := _surface(Color("#163c35"), 10)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	button.add_theme_stylebox_override("focus", _surface(Color.TRANSPARENT, 10, false, Color("#e19a6a")))
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

func _select_difficulty(level: int) -> void:
	selected_difficulty = level

func focus_wardrobe_button() -> void:
	_boutique.grab_focus()

func set_outfit(skin: String, trail: String, trying := false) -> void:
	var product := Catalog.item(skin)
	if product == null or product.slot != "skin":
		product = Catalog.item(Catalog.DEFAULT_SKIN)
	_skin_label = product.label
	_postcard.portrait = product.portrait
	_postcard.queue_redraw()
	if trying:
		var effect := Catalog.item(trail)
		_detail.text = "本场试用  ·  %s  /  %s" % [_skin_label, effect.label if effect else "基础尾迹"]

func _select_mode(id: String) -> void:
	selected_mode = id
	mode_selected.emit()

func set_playing_mode(id: String) -> void:
	_playing_mode = id
	_postcard.mode = id
	_postcard.queue_redraw()
	for board in [_live_board, _final_board]:
		board.unit = "命" if id == "escape" else "分"
	_brand_value.text = ("在线" if _online_seat >= 0 else "离线") + Modes.title(id)

func _activate_card() -> void:
	if _paused:
		resume_requested.emit()
	elif _results:
		restart_requested.emit()
	else:
		start_requested.emit()

func show_intro(round_seconds: int = 180, ice_seconds: int = 30, multiplier: int = 2, bot_count: int = 6) -> void:
	set_playing_mode(selected_mode)
	_boutique.show()
	_mode_buttons.show()
	_mode_buttons.get_node(NodePath(selected_mode)).set_pressed_no_signal(true)
	_paused = false
	_results = false
	_count_box.hide()
	_standings.clear()
	_live_board.set_standings(_standings)
	_levels.visible = bot_count > 0
	_change.text = "在线对战"
	_change.show()
	_postcard.show()
	_final_scroll.hide()
	_ice_caption = "双倍" if multiplier == 2 else "%d 倍" % multiplier
	var duration := "%d 秒" % round_seconds
	if round_seconds % 60 == 0:
		@warning_ignore("integer_division")
		duration = "%d 分钟" % (round_seconds / 60)
	var description := "空白处反向拖动，拉满后按住蓄力。\n松手击鼓，一次弹射可连续得分。"
	var detail := "%s一局   ·   最后 %d 秒冰面%s" % [duration, mini(ice_seconds, round_seconds), _ice_caption]
	var roster := "1 位玩家 + %d 名人机" % bot_count if bot_count > 0 else "单人练习"
	var title := "小鼓游乐场"
	if selected_mode == "paint":
		title = "涂色游乐场"
		description = "滚过地面留下自己的颜色。接回自己的笔迹围成一圈，就能占领里面的地块。"
		detail = "%s一局   ·   最后 %d 秒新占地双倍" % [duration, mini(ice_seconds, round_seconds)]
	elif selected_mode == "escape":
		title = "逃生游乐场"
		description = "留在安全圈里，把对手弹出去。出圈扣一条命，活到最后获胜。"
		detail = "%s上限   ·   复活后短暂防击飞" % duration
	_show_card("离线练习   /   " + roster, title, description, detail, "开始" + Modes.title(selected_mode))

func update_standings(rows: Array[Dictionary], live_update := false) -> void:
	if _online_seat < 0 and _skin_label != "奶蛙":
		for row in rows:
			if row.seat == 0:
				row.name = _skin_label
	_standings.assign(rows)
	_live_board.set_standings(rows)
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

func set_online_seat(seat: int) -> void:
	_online_seat = seat
	for board in [_live_board, _final_board]:
		board.my_seat = maxi(0, seat)
		board.online = seat >= 0
		board.set_standings(_standings)
	set_playing_mode(_playing_mode)
	_pause.text = "菜单" if seat >= 0 else "暂停"

func show_result(score: int, best_combo: int, end_reason := "", wallet_text := "") -> void:
	_boutique.hide()
	_paused = false
	_results = true
	_count_box.hide()
	_levels.hide()
	_mode_buttons.hide()
	_change.text = "返回大厅" if _online_seat >= 0 else "更换难度"
	_change.show()
	_postcard.hide()
	_final_scroll.show()
	_final_scroll.scroll_vertical = 0
	if _standings.is_empty():
		_standings.append({"seat": maxi(0, _online_seat), "name": "我" if _online_seat >= 0 else "奶蛙", "score": score, "rank": 1, "best_combo": best_combo})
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
	if not wallet_text.is_empty():
		winner += "\n" + wallet_text
	_show_card(_brand_value.text + "   /   本局结算", "你获得第 %d 名" % my_rank, summary, winner, "再来一局")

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
	_boutique.hide()
	_mode_buttons.hide()
	_own_loops = -1
	_results = false
	_paused = false
	_count_box.hide()
	_pause.show()
	_button.release_focus()
	_shade.hide()
	_menu.hide()
	_play.show()
	_hint_box.show()
	_combo_box.hide()
	_pickup_timer.stop()
	_pickup_timer.paused = false
	_pickup_box.hide()
	update_items(0.0, 0.0)

func show_countdown(seconds: int) -> void:
	_count_box.visible = seconds > 0
	_count.text = str(seconds)

func show_paused() -> void:
	_boutique.hide()
	_mode_buttons.hide()
	_paused = true
	_results = false
	_pickup_timer.paused = true
	_levels.hide()
	_postcard.show()
	_final_scroll.hide()
	_change.text = "离开比赛" if _online_seat >= 0 else "返回设置"
	_change.show()
	if _online_seat >= 0:
		_show_card(_brand_value.text, "对局菜单", "线上比赛仍在继续。", "离开比赛会放弃本局席位。", "继续对局")
	else:
		_show_card(_brand_value.text, "已暂停", "本局时间与选手位置已保留。", "返回设置可重新选择模式和难度。", "继续对局")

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
	var effects := PackedStringArray()
	if big_seconds > 0:
		effects.append("变大  %d 秒" % big_seconds)
	if speed_seconds > 0:
		effects.append("加速  %d 秒" % speed_seconds)
	_items.text = "  ·  ".join(effects)
	_items_box.visible = not effects.is_empty()

func show_pickup(kind: StringName) -> void:
	_sound.pickup(kind)
	_notice("拾取变大" if kind == &"grow" else "拾取加速")

func _notice(message: String) -> void:
	_pickup.text = message
	_pickup_box.show()
	_pickup_timer.start(1.2)

func update_status(seconds_left: int, _score: int, combo: int, best_combo: int, ice: bool) -> void:
	_seconds_left = seconds_left
	var safe_seconds := maxi(0, seconds_left)
	@warning_ignore("integer_division")
	_time.text = "%02d:%02d" % [safe_seconds / 60, safe_seconds % 60]
	_combo.text = "%d 连击   ·   最高 %d" % [combo, best_combo]
	_combo_box.visible = best_combo > 0
	if _playing_mode != "drum":
		_combo_box.show()
		if _playing_mode == "paint":
			_combo.text = "我的持地  %d 分" % _score
			_phase.text = "新占双倍" if ice else "涂色时间"
		else:
			_combo.text = "剩余  %d  条命" % _score if _score > 0 else "已淘汰 · 观战中"
			if _score == 0:
				_hint_box.hide()
	if _in_ice != ice or _playing_mode == "drum" and _phase.text not in ["常规时间", "冰面  ·  " + _ice_caption]:
		_in_ice = ice
		_clock.add_theme_stylebox_override("panel", _surface(ICE if ice else PAPER, 14))
		if _playing_mode == "drum":
			_phase.text = "冰面  ·  %s" % _ice_caption if ice else "常规时间"

func escape_status(state: Dictionary, seat: int) -> void:
	if _playing_mode != "escape":
		return
	match state.phase:
		"open": _phase.text = "安全时间"
		"warning": _phase.text = "即将缩圈"
		_: _phase.text = "最后缩圈" if _seconds_left <= 30 else "安全圈收缩"
	var health: int = state.lives[seat]
	var grace := ceili(float(state.protected_left[seat]))
	if grace > 0 and health > 0:
		_combo.text = "%d 命   ·   保护 %d 秒" % [health, grace]
	else:
		_combo.text = "剩余  %d  条命" % health if health > 0 else "已淘汰 · 观战中"

func show_respawn() -> void:
	_notice("出圈 · 已复活")

func hit_feedback(combo: int, _points: int) -> void:
	_sound.hit(combo)
	if _combo_tween:
		_combo_tween.kill()
	_combo.modulate = Color("#ffd199")
	_combo_tween = create_tween()
	_combo_tween.tween_property(_combo, "modulate", Color.WHITE, 0.32)

func other_drum_hit(combo: int, proximity: float) -> void:
	_sound.rival_hit(combo, proximity)

func play_launch() -> void:
	_hint_box.hide()
	_sound.launch()

func play_full_charge() -> void:
	_sound.full_charge()

func blocks_input(screen_pos: Vector2) -> bool:
	if _menu.visible or _count_box.visible:
		return true
	for region: Control in [_brand, _clock, _ranking, _combo_box, _hint_box, _items_box, _pickup_box, _pause]:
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
	var stacked := bounds.size.x < bounds.size.y * 0.92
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
		var art_height := clampf(card_size.y * 0.38, 105.0, card_size.y - (245.0 if _results else 265.0))
		_place(_art, pad, pad, card_size.x - 2.0 * pad, art_height)
		_copy.position = Vector2(pad + 3, pad + art_height + gap)
		_copy_space = Vector2(card_size.x - 2.0 * pad - 6, card_size.y - 2.0 * pad - art_height - gap)
	else:
		card_size.x = minf(size_limit.x, maxf(600.0, minf(area.x * 0.84, area.y * 1.68)))
		card_size.y = minf(size_limit.y, clampf(area.y * 0.58, 240.0, 410.0))
		var art_width := card_size.x * (0.32 if small else 0.37)
		_place(_art, pad, pad, art_width, card_size.y - 2.0 * pad)
		_copy.position = Vector2(pad + art_width + gap, pad)
		_copy_space = Vector2(card_size.x - 2.0 * pad - art_width - gap, card_size.y - 2.0 * pad)
	_menu.size = card_size
	_preferred_card_height = card_size.y
	_menu.position = ((area - card_size) * 0.5).round()
	_copy.add_theme_constant_override("separation", 5 if small else 8)
	_headline.add_theme_font_size_override("font_size", 29 if small or _headline.text.length() > 10 else 38)
	_description.add_theme_font_size_override("font_size", 15 if small else 18)
	_detail.add_theme_font_size_override("font_size", 13 if small else 15)
	_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button.custom_minimum_size = Vector2(100, 40 if small else 46)
	_change.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_change.custom_minimum_size = Vector2(90, 40 if small else 46)
	for option: Button in _levels.get_children():
		option.custom_minimum_size.y = 36 if small else 42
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
	var rank_width := minf(cell, 155.0)
	var clock_width := minf(cell, 134.0)
	_place(_brand, edge, edge, brand_width, bar_height)
	_place(_clock, (area.x - clock_width) * 0.5, edge, clock_width, bar_height)
	var rank_height := 105.0
	_place(_ranking, area.x - edge - rank_width, edge, rank_width, rank_height)
	var bottom := area.y - edge - 40.0
	var compact := area.x < 620
	_place(_hint_box, (area.x - 210.0) * 0.5, bottom - (40 if compact else 0), 210, 34)
	_place(_combo_box, edge, bottom, minf(160.0, area.x * 0.36), 34)
	var effect_width := 199.0
	_place(_items_box, area.x - edge - effect_width, edge + rank_height + gap, effect_width, 32)
	_place(_pickup_box, edge, edge + bar_height + gap, 115, 32)
	_place(_pause, area.x - edge - 64, bottom, 64, 40)
	_place(_count_box, (area.x - 90) * 0.5, (area.y - 72) * 0.5, 90, 72)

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
