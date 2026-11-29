extends Control
## The page previews local selections. Only acknowledged profile data marks a product owned or equipped.
signal action_requested(verb: String, payload: Dictionary)

const Catalog := preload("res://cosmetics/catalog.tres")
const Preview := preload("res://ui/wardrobe_preview.gd")
const INK := Color("#254b44")
const MUTED := Color("#596f62")
const PAPER := Color("#fff9eb")
const MINT := Color("#dbeade")
const GOLD := Color("#ffe4a0")
const SUN := Color("#876127")
const FOCUS := Color("#dc8955")
const DEFAULTS := {"skin": "milk_frog", "trail": "basic"}
const SLOT_NAMES := {"skin": "球体皮肤", "trail": "滚动特效"}
const MIN_CARD_WIDTH := 98.0
const CARD_GAP := 5
const POSES := {"still": "静止", "roll": "滚动", "aim": "拉弓", "bounce": "反弹"}

var _profile := {}
var _online := false
var _pending := false
var _notice := ""
var _page := "shop"
var _slot := "skin"
var _pose := "still"
var _preview_outfit := DEFAULTS.duplicate()
var _confirming := false
var _face := SystemFont.new()
var _bold := SystemFont.new()
var _sheet := Panel.new()
var _header := HBoxContainer.new()
var _wallet := Button.new()
var _scroll := ScrollContainer.new()
var _content := Control.new()
var _stage := Preview.new()
var _stage_kind := Label.new()
var _stage_name := Label.new()
var _poses := HBoxContainer.new()
var _details := VBoxContainer.new()
var _equipped := Label.new()
var _items := GridContainer.new()
var _hint := Label.new()
var _primary := Button.new()
var _secondary := Button.new()
var _page_buttons := {}
var _slot_buttons := {}
var _pose_buttons := {}
var _tiles := {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_face.font_names = PackedStringArray(["Microsoft YaHei UI", "PingFang SC", "Noto Sans CJK SC", "Droid Sans Fallback"])
	_bold.font_names = _face.font_names
	_bold.font_weight = 700
	var scrim := ColorRect.new()
	scrim.color = Color("#244e47ee")
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_sheet)
	var panel_style := _style(PAPER, 22)
	panel_style.shadow_color = Color("#102d3059")
	panel_style.shadow_size = 13
	panel_style.shadow_offset = Vector2(0, 6)
	_sheet.add_theme_stylebox_override("panel", panel_style)
	_build_header()
	_sheet.add_child(_scroll)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.add_child(_content)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(_stage)
	_label(_stage_kind, 15, MUTED, true)
	_label(_stage_name, 34, INK, true)
	_stage.add_child(_stage_kind)
	_stage.add_child(_stage_name)
	_content.add_child(_poses)
	_poses.add_theme_constant_override("separation", 4)
	for id: String in POSES:
		var button := _button(POSES[id], "Pose_" + id, 16)
		_poses.add_child(button)
		_pose_buttons[id] = button
		button.pressed.connect(_set_pose.bind(id))
	_content.add_child(_details)
	_details.add_theme_constant_override("separation", 9)
	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 6)
	_details.add_child(slots)
	for slot: String in SLOT_NAMES:
		var button := _button(SLOT_NAMES[slot], "Slot_" + slot, 17)
		slots.add_child(button)
		_slot_buttons[slot] = button
		button.pressed.connect(_set_slot.bind(slot))
	_label(_equipped, 15, MUTED)
	_details.add_child(_equipped)
	_details.add_child(_items)
	_items.add_theme_constant_override("h_separation", CARD_GAP)
	_items.add_theme_constant_override("v_separation", CARD_GAP)
	_label(_hint, 15, SUN)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_details.add_child(_hint)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 7)
	_details.add_child(actions)
	_setup_button(_primary, "", "Primary", 17)
	_setup_button(_secondary, "带入练习", "Trial", 17)
	_primary.custom_minimum_size.y = 44
	_secondary.custom_minimum_size.y = 44
	actions.add_child(_primary)
	actions.add_child(_secondary)
	_primary.pressed.connect(_primary_pressed)
	_secondary.pressed.connect(_secondary_pressed)
	resized.connect(_layout)
	get_window().size_changed.connect(_layout)
	_details.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
	_refresh_items()
	_render()
	_layout()
	hide()

func _build_header() -> void:
	_sheet.add_child(_header)
	_header.add_theme_constant_override("separation", 7)
	for key: String in ["shop", "closet"]:
		var button := _button("外观商店" if key == "shop" else "我的衣柜", "Page_" + key, 19)
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_header.add_child(button)
		_page_buttons[key] = button
		button.pressed.connect(_set_page.bind(key))
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(spacer)
	_setup_button(_wallet, "", "Wallet", 16)
	_wallet.size_flags_horizontal = Control.SIZE_SHRINK_END
	_header.add_child(_wallet)
	_wallet.pressed.connect(func() -> void:
		if not _online and not _pending:
			action_requested.emit("connect", {}))
	var back := _button("返回", "Back", 16)
	back.size_flags_horizontal = Control.SIZE_SHRINK_END
	_header.add_child(back)
	back.pressed.connect(func() -> void: action_requested.emit("back", {}))

func open(profile: Dictionary, online: bool, page := "shop", trial: Dictionary = {}) -> void:
	_profile = profile
	_online = online
	_notice = ""
	_pending = false
	_confirming = false
	_page = "closet" if page in ["closet", "wardrobe"] else "shop"
	_slot = "skin"
	for slot: String in DEFAULTS:
		var id := str(trial.get(slot, _official(slot)))
		var item = Catalog.item(id)
		_preview_outfit[slot] = id if item != null and item.slot == slot else DEFAULTS[slot]
	if _page == "closet" and not _owns(_selected()):
		_preview_outfit.skin = _official("skin")
	if _page == "shop" and trial.is_empty():
		for id in Catalog.ids(_slot):
			if not _owns(id):
				_preview_outfit[_slot] = id
				break
	_pose = "still"
	_stage.motion(_pose)
	_refresh_items()
	_render()
	_scroll.scroll_vertical = 0
	show()
	_page_buttons[_page].grab_focus()
	_layout()

func update_profile(profile: Dictionary, online: bool, notice := "", pending := false) -> void:
	_profile = profile
	_online = online
	_notice = notice
	_pending = pending
	if _confirming and (_owns(_selected()) or not online or _balance() < Catalog.item(_selected()).price):
		_confirming = false
	if _page == "closet" and not _owns(_selected()):
		_preview_outfit[_slot] = _official(_slot)
	_refresh_items()
	_render()

func resume(profile: Dictionary, online: bool) -> void:
	# Returning from the connection screen keeps both preview slots and the selected catalog tab.
	update_profile(profile, online)
	show()
	_page_buttons[_page].grab_focus()
	_layout()

func _official(slot: String) -> String:
	var id := str(_profile.get("equipped", {}).get(slot, DEFAULTS[slot]))
	var item = Catalog.item(id)
	return id if item != null and item.slot == slot else DEFAULTS[slot]

func _balance() -> int:
	return int(_profile.get("balance", _profile.get("coins", 0)))

func _owns(id: String) -> bool:
	if id in _profile.get("owned", []):
		return true
	var item := Catalog.item(id)
	return not _online and item != null and item.starter

func _selected() -> String:
	return _preview_outfit[_slot]

func _set_page(page: String) -> void:
	if _page == page:
		return
	_page = page
	if page == "closet":
		for slot: String in DEFAULTS:
			_preview_outfit[slot] = _official(slot)
	_select(_selected())
	_refresh_items()
	_render()

func _set_slot(slot: String) -> void:
	_slot = slot
	_confirming = false
	_notice = ""
	_refresh_items()
	_set_pose("roll" if slot == "trail" else "still")
	_render()

func _set_pose(id: String) -> void:
	_pose = id
	_stage.motion(id)
	for key: String in _pose_buttons:
		_color_button(_pose_buttons[key], MINT if key == id else PAPER, INK, INK if key == id else Color.TRANSPARENT)

func _select(id: String) -> void:
	_preview_outfit[_slot] = id
	_confirming = false
	_notice = ""
	_render()

func _refresh_items() -> void:
	# Reuse the same buttons as prices and inventory change, preserving keyboard and touch focus.
	var ids := PackedStringArray()
	for id in Catalog.ids(_slot):
		if _page != "closet" or _owns(id):
			ids.append(id)
	if ids == PackedStringArray(_tiles.keys()):
		return
	_tiles.clear()
	for child in _items.get_children():
		_items.remove_child(child)
		child.queue_free()
	for id in ids:
		var item = Catalog.item(id)
		var tile := _button("", "Item_" + id, 17)
		tile.custom_minimum_size.y = 51
		_items.add_child(tile)
		tile.pressed.connect(_select.bind(id))
		var row := HBoxContainer.new()
		tile.add_child(row)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 5
		row.offset_right = -5
		row.offset_top = 4
		row.offset_bottom = -4
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 4)
		var thumb: Control
		if item.portrait != null:
			var portrait := TextureRect.new()
			portrait.texture = item.portrait
			portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			thumb = portrait
		else:
			var icon := Preview.TrailIcon.new()
			icon.stars = id == "stars"
			thumb = icon
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb.custom_minimum_size.x = 33
		row.add_child(thumb)
		var caption := VBoxContainer.new()
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		caption.alignment = BoxContainer.ALIGNMENT_CENTER
		caption.add_theme_constant_override("separation", 0)
		row.add_child(caption)
		var label := Label.new()
		_label(label, 15, INK, true)
		label.text = item.label
		caption.add_child(label)
		var status := Label.new()
		_label(status, 12, MUTED)
		caption.add_child(status)
		_tiles[id] = [tile, status]

func _render() -> void:
	var id := _selected()
	var product = Catalog.item(id)
	_stage.outfit(_preview_outfit.skin, _preview_outfit.trail)
	_stage_kind.text = SLOT_NAMES[_slot]
	_stage_name.text = product.label
	_wallet.text = "%d 游戏币" % _balance() if _online else "离线 · %d 币" % _balance()
	_wallet.tooltip_text = "游戏币余额" if _online else "连接服务器同步衣柜与余额"
	_wallet.disabled = _online or _pending
	_color_button(_wallet, GOLD, SUN)
	_wallet.add_theme_stylebox_override("disabled", _style(GOLD, 12))
	_wallet.add_theme_color_override("font_disabled_color", SUN)
	for key: String in _page_buttons:
		_color_button(_page_buttons[key], INK if _page == key else PAPER, PAPER if _page == key else MUTED)
	for key: String in _slot_buttons:
		_color_button(_slot_buttons[key], MINT if key == _slot else PAPER, INK, INK if key == _slot else Color("#d5dbca"))
	for key: String in _tiles:
		var tile: Button = _tiles[key][0]
		var status: Label = _tiles[key][1]
		var active := id == key
		_color_button(tile, Color("#f5ead5") if active else Color("#fbf4e4"), INK, Color("#b57843") if active else Color("#e8e1d0"))
		if key == _official(_slot):
			status.text = "已装备"
		elif _owns(key):
			status.text = "已拥有"
		else:
			status.text = "%d 币" % Catalog.item(key).price
		status.add_theme_color_override("font_color", MUTED if _owns(key) else SUN)
	_equipped.text = "正式装备   %s  ·  %s" % [Catalog.item(_official("skin")).label, Catalog.item(_official("trail")).label]
	for key: String in _pose_buttons:
		_color_button(_pose_buttons[key], MINT if key == _pose else PAPER, INK, INK if key == _pose else Color.TRANSPARENT)
	var owned := _owns(id)
	var wearing := _official(_slot) == id
	# Older hosts can still charge their previous price for these now-free skins.
	var missing_grant: bool = _online and product.starter and not owned
	var shortfall := maxi(0, int(product.price) - _balance())
	_primary.disabled = _pending or wearing or missing_grant or (_online and not owned and shortfall > 0)
	_secondary.text = "取消" if _confirming else "带入练习"
	_color_button(_primary, INK, PAPER)
	_color_button(_secondary, MINT, INK)
	if _pending:
		_primary.text = "同步中…"
	elif missing_grant:
		_primary.text = "等待服务器更新"
	elif wearing:
		_primary.text = "已装备"
	elif not _online:
		_primary.text = "联网装备" if owned else "联网解锁"
	elif owned:
		_primary.text = "装备" + SLOT_NAMES[_slot]
	elif _confirming:
		_primary.text = "确认支付 %d 币" % product.price
	elif shortfall > 0:
		_primary.text = "还差 %d 币" % shortfall
	else:
		_primary.text = "解锁 · %d 币" % product.price
	if not _notice.is_empty():
		_hint.text = _notice
	elif missing_grant:
		_hint.text = "这款是初始皮肤。自托管服务器更新后，会自动加入你的衣柜。"
	elif _confirming:
		_hint.text = "解锁%s后，余额为 %d 币。" % [product.label, _balance() - product.price]
	elif not _online:
		_hint.text = "离线可免费试穿。联网完赛每局可得 %d 币。" % Catalog.finish_reward
	elif not owned:
		_hint.text = "在线匹配、好友房每次完赛可得 %d 币。" % Catalog.finish_reward
	else:
		_hint.text = "带入练习仅试穿这一局。"
	_layout.call_deferred()

func _primary_pressed() -> void:
	if _primary.disabled:
		return
	var id := _selected()
	if not _online:
		action_requested.emit("connect", {})
	elif _owns(id):
		_request("equip", id)
	elif _confirming:
		_confirming = false
		_request("buy", id)
	else:
		_confirming = true
		_notice = ""
		_render()

func _request(verb: String, item: String) -> void:
	_pending = true
	_render()
	action_requested.emit(verb, {"item": item})

func _secondary_pressed() -> void:
	if _confirming:
		_confirming = false
		_render()
	else:
		action_requested.emit("try", _preview_outfit.duplicate())

func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if _confirming:
			_secondary_pressed()
		else:
			action_requested.emit("back", {})

func _layout() -> void:
	if not is_inside_tree() or size.x <= 0 or _primary.get_parent() == null:
		return
	var bounds := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var screen_size := Vector2(DisplayServer.screen_get_size())
		if screen_size.x > 0 and screen_size.y > 0:
			var safe := Rect2(DisplayServer.get_display_safe_area())
			var ratio := size / screen_size
			var clipped := bounds.intersection(Rect2(safe.position * ratio, safe.size * ratio))
			if clipped.has_area():
				bounds = clipped
	var portrait := bounds.size.x < bounds.size.y * 0.97
	var design := Vector2(424, 760) if portrait else Vector2(984, 556)
	var zoom := minf(bounds.size.x / design.x, bounds.size.y / design.y)
	var pixels := Vector2(get_window().size)
	if pixels.x > 0:
		zoom = maxf(zoom, 0.87 * size.x / pixels.x)
	zoom = minf(zoom, minf(bounds.size.x / 305.0, bounds.size.y / 280.0))
	var density := clampf(ceilf(zoom * pixels.x / size.x), 1.0, 4.0)
	if not is_equal_approx(_face.oversampling, density):
		_face.oversampling = density
		_bold.oversampling = density
	var available := bounds.size / zoom
	var margin := 10.0 if portrait or available.y < 445 else 17.0
	_sheet.scale = Vector2.ONE * zoom
	_sheet.size = (available - Vector2.ONE * margin * 2).min(Vector2(1050, 815 if portrait else 590))
	_sheet.position = (bounds.get_center() - _sheet.size * zoom * 0.5).round()
	var pad := 14.0 if _sheet.size.x < 780 else 22.0
	var width := _sheet.size.x - 2 * pad
	var top := pad + 42 + (10 if portrait else 14)
	_header.position = Vector2(pad, pad)
	_header.size = Vector2(width, 42)
	_page_buttons.shop.text = "商店" if width < 477 else "外观商店"
	_page_buttons.closet.text = "衣柜" if width < 477 else "我的衣柜"
	_header.add_theme_constant_override("separation", 3 if width < 355 else 7)
	_scroll.position = Vector2(pad, top)
	_scroll.size = Vector2(width, _sheet.size.y - top - pad)
	if _scroll.get_v_scroll_bar().visible:
		width -= _scroll.get_v_scroll_bar().size.x
	var gap := 10.0 if portrait else 18.0
	var compact := not portrait and _scroll.size.y < 335.0
	_details.add_theme_constant_override("separation", 5 if compact else 9)
	for entry: Array in _tiles.values():
		var tile: Button = entry[0]
		tile.custom_minimum_size.y = 51 if compact else 62
	var stage_width := width if portrait else floorf(width * 0.49)
	# A fourth column keeps the last shop row and the action buttons together on short landscapes.
	var four_columns_width := 4 * MIN_CARD_WIDTH + 3 * CARD_GAP
	if not portrait and _tiles.size() > 9 and width - gap - four_columns_width >= 238.0:
		stage_width = minf(stage_width, width - gap - four_columns_width)
	var list_width := width if portrait else width - stage_width - gap
	var max_columns := 4 if _tiles.size() > 9 else 3
	var columns_that_fit := floori((list_width + CARD_GAP) / (MIN_CARD_WIDTH + CARD_GAP))
	_items.columns = clampi(columns_that_fit, 1, maxi(1, mini(_tiles.size(), max_columns)))
	var pose_h := 38.0
	var height := _scroll.size.y
	var stage_height := clampf(width * 0.51, 150.0, 244.0) if portrait else maxf(195.0, height - gap - pose_h)
	_stage.position = Vector2.ZERO
	_stage.size = Vector2(stage_width, stage_height)
	_stage_kind.position = Vector2(16, 12)
	_stage_name.position = Vector2(15, 32)
	_stage_name.add_theme_font_size_override("font_size", 27 if stage_height < 220 else 34)
	_poses.position = Vector2(0, stage_height + 5)
	_poses.size = Vector2(stage_width, pose_h)
	var list_top := stage_height + pose_h + gap + 4 if portrait else 0.0
	_details.position = Vector2(0 if portrait else stage_width + gap, list_top)
	_details.size = Vector2(list_width, maxf(_details.get_combined_minimum_size().y, height - list_top))
	var needed_height := maxf(_poses.position.y + pose_h, _details.position.y + _details.size.y)
	_content.custom_minimum_size.y = floorf(height) if needed_height < height + 1.0 else ceilf(needed_height)

func _label(label: Label, font_size: int, color: Color, bold := false) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _bold if bold else _face)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _button(title: String, key: String, font_size: int) -> Button:
	var button := Button.new()
	_setup_button(button, title, key, font_size)
	return button

func _setup_button(button: Button, title: String, key: String, font_size: int) -> void:
	button.name = key
	button.text = title
	button.custom_minimum_size.y = 38
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _bold)
	button.add_theme_font_size_override("font_size", font_size)
	_color_button(button, MINT, INK)
	var focus := _style(Color.TRANSPARENT, 9, FOCUS)
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)

func _color_button(button: Button, bg: Color, fg: Color, border := Color.TRANSPARENT) -> void:
	button.add_theme_stylebox_override("normal", _style(bg, 9, border))
	button.add_theme_stylebox_override("hover", _style(bg.darkened(0.045), 9, border))
	button.add_theme_stylebox_override("pressed", _style(bg.darkened(0.10), 9, border))
	button.add_theme_stylebox_override("disabled", _style(Color("#e5e6da"), 9))
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, fg)
	button.add_theme_color_override("font_disabled_color", MUTED)

func _style(fill: Color, radius: int, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	if border.a > 0:
		box.set_border_width_all(1)
		box.border_color = border
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		box.set_content_margin(side, 10)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		box.set_content_margin(side, 3)
	return box
