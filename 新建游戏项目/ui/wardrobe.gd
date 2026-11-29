extends Control
## The page previews local selections. Only confirmed profile data marks a product owned or equipped.
signal action_requested(verb: String, payload: Dictionary)

const Catalog := preload("res://cosmetics/catalog.tres")
const Preview := preload("res://ui/wardrobe_preview.gd")
const Tile := preload("res://ui/wardrobe_tile.gd")
const SkyStyle := preload("res://ui/sky_surface.gd")
const INK := SkyStyle.INK
const MUTED := SkyStyle.MUTED
const PAPER := SkyStyle.WHITE
const MINT := Color("#d6f7e7")
const GOLD := SkyStyle.GOLD
const SUN := Color("#774710")
const DEFAULTS := {"skin": "milk_frog", "trail": "basic"}
const SLOT_NAMES := {"skin": "球体皮肤", "trail": "滚动特效"}
const CARD_GAP := 6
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
var _scroll := preload("res://ui/wardrobe_scroll.gd").new()
var _browse := Panel.new()
var _rail := BoxContainer.new()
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
var _tile_height := 142.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_face.font_names = PackedStringArray(["Microsoft YaHei UI", "PingFang SC", "Noto Sans CJK SC", "Droid Sans Fallback"])
	_bold.font_names = _face.font_names
	_bold.font_weight = 800
	SkyStyle.backdrop(self)
	add_child(_sheet)
	_sheet.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_build_header()
	_sheet.add_child(_browse)
	_browse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_browse.add_theme_stylebox_override("panel", SkyStyle.box(Color("#e6fff1bb"), 20, Color("#ffffffc8"), 3))
	_sheet.add_child(_rail)
	_rail.add_theme_constant_override("separation", 6)
	for slot: String in SLOT_NAMES:
		var button := _button(SLOT_NAMES[slot], "Slot_" + slot, 17)
		_rail.add_child(button)
		_slot_buttons[slot] = button
		button.pressed.connect(_set_slot.bind(slot))
	_sheet.add_child(_scroll)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	_scroll.scroll_deadzone = 8
	_scroll.add_child(_items)
	_items.minimum_size_changed.connect(_scroll.queue_sort)
	_items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items.add_theme_constant_override("h_separation", CARD_GAP)
	_items.add_theme_constant_override("v_separation", CARD_GAP)
	for state: String in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]:
		var bar := SkyStyle.box(Color("#b5e9de") if state == "scroll" else Color("#59ac9f"), 4)
		bar.set_content_margin(SIDE_LEFT, 3)
		bar.set_content_margin(SIDE_RIGHT, 3)
		_scroll.get_v_scroll_bar().add_theme_stylebox_override(state, bar)
	_stage.title_space = 42
	_sheet.add_child(_stage)
	_label(_stage_kind, 16, MUTED, true)
	_label(_stage_name, 33, INK, true)
	_stage_name.add_theme_constant_override("outline_size", 5)
	_stage_name.add_theme_color_override("font_outline_color", Color("#fffbe6"))
	_stage_kind.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage.add_child(_stage_kind)
	_stage.add_child(_stage_name)
	_sheet.add_child(_poses)
	_poses.add_theme_constant_override("separation", 4)
	for id: String in POSES:
		var button := _button(POSES[id], "Pose_" + id, 15)
		_poses.add_child(button)
		_pose_buttons[id] = button
		button.pressed.connect(_set_pose.bind(id))
	_sheet.add_child(_details)
	_details.add_theme_constant_override("separation", 4)
	_label(_equipped, 14, INK, true)
	_equipped.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_details.add_child(_equipped)
	_label(_hint, 14, INK)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details.add_child(_hint)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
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
		_color_button(_pose_buttons[key], SkyStyle.DEEP if key == id else PAPER, Color.WHITE if key == id else INK)

func _select(id: String) -> void:
	_preview_outfit[_slot] = id
	_confirming = false
	_notice = ""
	_render()

func _refresh_items() -> void:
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
		var tile := Tile.new()
		tile.configure(Catalog.item(id), _bold)
		tile.custom_minimum_size.y = _tile_height
		_items.add_child(tile)
		tile.pressed.connect(_select.bind(id))
		tile.focus_entered.connect(_scroll.reveal_card.bind(tile))
		_tiles[id] = tile
	_scroll.scroll_vertical = 0
	_scroll.queue_sort()

func _render() -> void:
	var id := _selected()
	var product = Catalog.item(id)
	_stage.outfit(_preview_outfit.skin, _preview_outfit.trail)
	_stage_kind.text = "皮肤预览" if _slot == "skin" else "特效预览"
	_stage_name.text = product.label
	_wallet.text = "%d 游戏币" % _balance() if _online else "离线 · %d 币" % _balance()
	_wallet.tooltip_text = "游戏币余额" if _online else "连接服务器同步衣柜与余额"
	_wallet.disabled = _online or _pending
	_color_button(_wallet, GOLD, SUN)
	_wallet.add_theme_stylebox_override("disabled", SkyStyle.box(GOLD, 16, Color.WHITE, 2))
	_wallet.add_theme_color_override("font_disabled_color", SUN)
	for key: String in _page_buttons:
		_color_button(_page_buttons[key], SkyStyle.DEEP if _page == key else PAPER, PAPER if _page == key else MUTED)
	for key: String in _slot_buttons:
		_color_button(_slot_buttons[key], SkyStyle.AQUA if key == _slot else PAPER, Color.WHITE if key == _slot else INK)
	for key: String in _tiles:
		var tile: Tile = _tiles[key]
		var caption := "%d 币" % Catalog.item(key).price
		if key == _official(_slot):
			caption = "已装备"
		elif _owns(key):
			caption = "已拥有"
		tile.show_state(caption, _owns(key), id == key)

	_equipped.text = "正式装备   %s  ·  %s" % [Catalog.item(_official("skin")).label, Catalog.item(_official("trail")).label]
	for key: String in _pose_buttons:
		_color_button(_pose_buttons[key], SkyStyle.DEEP if key == _pose else PAPER, Color.WHITE if key == _pose else INK)
	var owned := _owns(id)
	var wearing := _official(_slot) == id
	# Older hosts can still charge their previous price for these now-free skins.
	var missing_grant: bool = _online and product.starter and not owned
	var shortfall := maxi(0, int(product.price) - _balance())
	_primary.disabled = _pending or wearing or missing_grant or (_online and not owned and shortfall > 0)
	_secondary.text = "取消" if _confirming else "带入练习"
	_color_button(_primary, GOLD, SUN)
	_color_button(_secondary, SkyStyle.AQUA, Color.WHITE)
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
	var portrait := bounds.size.x < bounds.size.y * 0.95
	var design := Vector2(436, 700) if portrait else Vector2(990, 540)
	var zoom := minf(bounds.size.x / design.x, bounds.size.y / design.y)
	var pixels := Vector2(get_window().size)
	if pixels.x > 0:
		zoom = maxf(zoom, 0.80 * size.x / pixels.x)
	zoom = minf(zoom, minf(bounds.size.x / 325.0, bounds.size.y / 305.0))
	var density := clampf(ceilf(zoom * pixels.x / size.x), 1.0, 4.0)
	if not is_equal_approx(_face.oversampling, density):
		_face.oversampling = density
		_bold.oversampling = density
	var pad := 10.0 if portrait else 14.0
	_sheet.scale = Vector2.ONE * zoom
	_sheet.size = (bounds.size / zoom - Vector2.ONE * 2 * pad).min(Vector2(1240, 900))
	_sheet.position = (bounds.get_center() - _sheet.size * zoom * 0.5).round()
	var width := _sheet.size.x
	var height := _sheet.size.y
	var top := 55.0
	_header.position = Vector2.ZERO
	_header.size = Vector2(width, 42)
	_page_buttons.shop.text = "商店" if width < 450 else "外观商店"
	_page_buttons.closet.text = "衣柜" if width < 450 else "我的衣柜"
	_header.add_theme_constant_override("separation", 4 if width < 450 else 8)
	var gap := 10.0
	var cat_width := width if portrait else floorf(width * 0.56)
	var stage_width := width if portrait else width - cat_width - gap
	var stage_left := 0.0 if portrait else cat_width + gap
	_details.size.x = stage_width
	var detail_h := maxf(91.0, _details.get_combined_minimum_size().y)
	_details.position = Vector2(stage_left, height - detail_h)
	_details.size = Vector2(stage_width, detail_h)
	var pose_h := 37.0
	var stage_h := clampf(height * 0.27, 134.0, 214.0) if portrait else maxf(118.0, _details.position.y - top - pose_h - 12)
	_stage.position = Vector2(stage_left, top)
	_stage.size = Vector2(stage_width, stage_h)
	_stage_kind.position = Vector2.ZERO
	_stage_kind.size = Vector2(stage_width, 18)
	_stage_name.position = Vector2(0, 16)
	_stage_name.size = Vector2(stage_width, 36)
	_stage_name.add_theme_font_size_override("font_size", 26 if stage_h < 178 else 32)
	_poses.position = Vector2(stage_left, top + stage_h + 2)
	_poses.size = Vector2(stage_width, pose_h)
	var browse_y := _poses.position.y + pose_h + gap if portrait else top
	var browse_end := _details.position.y - 6 if portrait else height
	_browse.position = Vector2(0, browse_y)
	_browse.size = Vector2(cat_width, maxf(80, browse_end - browse_y))
	var rail_side := not portrait and width >= 945
	_rail.vertical = rail_side
	var inset := 8.0
	_rail.position = _browse.position + Vector2.ONE * inset
	var rail_w := 102.0 if rail_side else cat_width - 2 * inset
	_rail.size = Vector2(rail_w, 90 if rail_side else 38)
	var grid_x := inset * 2 + rail_w if rail_side else inset
	var grid_y := browse_y + inset if rail_side else _rail.position.y + 46
	_scroll.position = Vector2(grid_x, grid_y)
	_scroll.size = Vector2(cat_width - grid_x - inset, maxf(64, browse_end - grid_y - inset))
	var grid_w := _scroll.size.x - _scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var columns := clampi(floori((grid_w + CARD_GAP) / 115.0), 2, 4)
	_items.columns = columns
	var tile_width := (grid_w - (columns - 1) * CARD_GAP) / columns
	_tile_height = clampf(tile_width * 1.11, 113, 177)
	for tile: Tile in _tiles.values():
		tile.custom_minimum_size.y = _tile_height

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

func _color_button(button: Button, bg: Color, fg: Color, border := Color("#ffffffe5")) -> void:
	SkyStyle.button(button, bg, fg, border)
