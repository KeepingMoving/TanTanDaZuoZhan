extends Control
## The page previews local selections. Only confirmed profile data marks a product owned or equipped.
signal action_requested(verb: String, payload: Dictionary)

const Catalog := preload("res://cosmetics/catalog.tres")
const Preview := preload("res://ui/wardrobe_preview.gd")
const Tile := preload("res://ui/wardrobe_tile.gd")
const Coin := preload("res://ui/wardrobe_coin.gd")
const SkyStyle := preload("res://ui/sky_surface.gd")
const ATELIER := preload("res://ui/scenery/atelier_interior.webp")
const EMBLEM := preload("res://ui/sky/boutique_emblem.webp")
const INK := SkyStyle.INK
const MUTED := SkyStyle.MUTED
const PAPER := SkyStyle.WHITE
const MINT := Color("#d6f7e7")
const GOLD := Color("#ffca68")
const SUN := Color("#774710")
const DEFAULTS := preload("res://cosmetics/catalog.gd").DEFAULT_OUTFIT
const SLOT_NAMES := {"skin": "球体皮肤", "trail": "滚动特效", "impact": "碰撞特效"}
const CARD_GAP := 8
const POSES := {"still": "静止", "roll": "滚动", "aim": "拉弓", "bounce": "反弹"}

var _profile := {}
var _online := false
var _pending := false
var _connecting := false
var _notice := ""
var _page := "shop"
var _slot := "skin"
var _pose := "still"
var _preview_outfit := DEFAULTS.duplicate()
var _confirming := false
var _displayed_price := 0
var _unlock_on_connect := ""
var _face := SystemFont.new()
var _bold := SystemFont.new()
var _sheet := Panel.new()
var _header := HBoxContainer.new()
var _wallet := Button.new()
var _emblem := TextureRect.new()
var _scroll := preload("res://ui/wardrobe_scroll.gd").new()
var _browse := Panel.new()
var _rail := HBoxContainer.new()
var _stage := Preview.new()
var _stage_name := Label.new()
var _poses := HBoxContainer.new()
var _pose_strip := Panel.new()
var _details := VBoxContainer.new()
var _items := GridContainer.new()
var _hint := Label.new()
var _primary := Button.new()
var _secondary := Button.new()
var _page_buttons := {}
var _slot_buttons := {}
var _pose_buttons := {}
var _tiles := {}
var _tile_height := 142.0
var _catalog_poll := 0.0
var _catalog_generation := 0

func _ready() -> void:
	set_process(OS.has_feature("editor"))
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_face.font_names = PackedStringArray(["Microsoft YaHei UI", "PingFang SC", "Noto Sans CJK SC", "Droid Sans Fallback"])
	_bold.font_names = _face.font_names
	_bold.font_weight = 800
	SkyStyle.backdrop(self, ATELIER)
	add_child(_sheet)
	_sheet.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_build_header()
	_sheet.add_child(_browse)
	_browse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_browse.add_theme_stylebox_override("panel", SkyStyle.box(Color("#f5e8cded"), 22, Color("#fff5d7"), 4))
	_sheet.add_child(_rail)
	_rail.add_theme_constant_override("separation", 6)
	for slot: String in SLOT_NAMES:
		var button := _button("皮肤" if slot == "skin" else SLOT_NAMES[slot], "Slot_" + slot, 17)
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
		var bar := SkyStyle.box(Color("#d8ccad") if state == "scroll" else Color("#849889"), 4)
		bar.set_content_margin(SIDE_LEFT, 3)
		bar.set_content_margin(SIDE_RIGHT, 3)
		_scroll.get_v_scroll_bar().add_theme_stylebox_override(state, bar)
	_stage.title_space = 46
	_stage.platform = preload("res://ui/scenery/atelier_plinth.webp")
	_sheet.add_child(_stage)
	_label(_stage_name, 33, Color("#493a30"), true)
	_stage_name.add_theme_constant_override("outline_size", 6)
	_stage_name.add_theme_color_override("font_outline_color", Color("#fff7df"))
	_stage_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage.add_child(_stage_name)
	_sheet.add_child(_pose_strip)
	_pose_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pose_strip.add_theme_stylebox_override("panel", SkyStyle.box(Color("#fff3dbef"), 19, Color("#f8dba6"), 2))
	_sheet.add_child(_poses)
	_poses.add_theme_constant_override("separation", 2)
	for id: String in POSES:
		var button := _button(POSES[id], "Pose_" + id, 15)
		_poses.add_child(button)
		_pose_buttons[id] = button
		button.pressed.connect(_set_pose.bind(id))
	_sheet.add_child(_details)
	_details.add_theme_constant_override("separation", 5)
	_label(_hint, 14, Color("#483a31"), true)
	_hint.add_theme_constant_override("outline_size", 4)
	_hint.add_theme_color_override("font_outline_color", Color("#fff9eb"))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details.add_child(_hint)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	_details.add_child(actions)
	_setup_button(_primary, "", "Primary", 17)
	_setup_button(_secondary, "离线试用", "Trial", 17)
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
	_emblem.texture = EMBLEM
	_emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_emblem.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.add_child(_emblem)
	for key: String in ["shop", "closet"]:
		var button := _button("商店" if key == "shop" else "衣柜", "Page_" + key, 19)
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
	var coin := Coin.new()
	_wallet.add_child(coin)
	coin.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	coin.offset_left = 7
	coin.offset_right = 33
	coin.offset_top = -13
	coin.offset_bottom = 13
	_wallet.pressed.connect(_connect_wallet.bind(""))
	var back := _button("返回", "Back", 16)
	back.size_flags_horizontal = Control.SIZE_SHRINK_END
	_header.add_child(back)
	back.pressed.connect(func() -> void: action_requested.emit("back", {}))

func open(profile: Dictionary, online: bool, page := "shop", trial: Dictionary = {}) -> void:
	if OS.has_feature("editor"):
		Catalog.refresh_published()
	_profile = profile
	_online = online
	_notice = ""
	_pending = false
	_connecting = false
	_confirming = false
	_unlock_on_connect = ""
	_page = "closet" if page in ["closet", "wardrobe"] else "shop"
	_slot = "skin"
	for slot: String in DEFAULTS:
		var id := str(trial.get(slot, _official(slot)))
		var item = Catalog.item(id)
		_preview_outfit[slot] = id if item != null and item.slot == slot and (item.listed or _owns(id)) else DEFAULTS[slot]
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
	if _page == "closet" and not _owns(_selected()):
		_preview_outfit[_slot] = _official(_slot)
	_refresh_items()
	var product := Catalog.item(_selected())
	var can_buy := online and product != null and product.listed and not product.starter and not _owns(_selected()) and _balance() >= product.price
	if not can_buy:
		_confirming = false
	if online:
		_connecting = false
		if not pending and not _unlock_on_connect.is_empty():
			_confirming = _unlock_on_connect == _selected() and can_buy
			_unlock_on_connect = ""
	_render()

func connection_failed(message: String) -> void:
	_connecting = false
	_unlock_on_connect = ""
	_confirming = false
	_notice = message
	_render()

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
	_unlock_on_connect = ""
	_notice = ""
	_refresh_items()
	var pose: String = {"trail": "roll", "impact": "bounce"}.get(slot, "still")
	_set_pose(pose)
	_render()

func _set_pose(id: String) -> void:
	_pose = id
	_stage.motion(id)
	_paint_poses()

func _paint_poses() -> void:
	for key: String in _pose_buttons:
		var active := key == _pose
		_color_button(_pose_buttons[key], Color("#36685d") if active else Color.TRANSPARENT,
				Color.WHITE if active else Color("#584b40"), Color.TRANSPARENT)
		for state: String in ["normal", "hover", "pressed"]:
			var plate := _pose_buttons[key].get_theme_stylebox(state) as StyleBoxFlat
			plate.shadow_size = 0
			if not active and state != "normal":
				plate.bg_color = Color("#ecd9b8")

func _select(id: String) -> void:
	_preview_outfit[_slot] = id
	_confirming = false
	_unlock_on_connect = ""
	_notice = ""
	_render()

## A running source game may be open beside the editor that just saved a product.
func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_catalog_poll += delta
	if _catalog_poll < 1.0:
		return
	_catalog_poll = 0.0
	Catalog.refresh_source()
	if _catalog_generation != Catalog.change_number():
		_confirming = false
		_unlock_on_connect = ""
		for slot: String in DEFAULTS:
			var selected := str(_preview_outfit[slot])
			var product := Catalog.item(selected)
			if not product or (not product.listed and not _owns(selected)):
				_preview_outfit[slot] = _official(slot)
		_refresh_items()
		_render()

func _refresh_items() -> void:
	_catalog_generation = Catalog.change_number()
	var ids := PackedStringArray()
	if _page == "closet":
		for id in Catalog.management_ids(_slot):
			if _owns(id):
				ids.append(id)
	else:
		ids = Catalog.ids(_slot)
	if not ids.is_empty() and _selected() not in ids:
		_preview_outfit[_slot] = ids[0]
	var same_items := ids == PackedStringArray(_tiles.keys())
	for id in ids:
		if not same_items or _tiles[id].product != Catalog.item(id):
			same_items = false
			break
	if same_items:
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
	var empty := _tiles.is_empty()
	_stage.visible = not empty
	_pose_strip.visible = not empty
	_poses.visible = not empty
	_primary.visible = not empty
	_secondary.visible = not empty
	# Other slots may still be wearing a retired item owned by this player.
	_stage.outfit(_preview_outfit.skin, _preview_outfit.trail, _preview_outfit.impact)
	_stage_name.text = product.label
	_displayed_price = product.price
	var has_balance := _online or int(_profile.get("revision", -1)) >= 0
	_wallet.text = str(_balance()) if has_balance else "—"
	_wallet.accessibility_name = "游戏币余额 %d" % _balance() if _online else "同步游戏币余额"
	_wallet.tooltip_text = "游戏币余额" if _online else "同步游戏币余额"
	_wallet.disabled = _online or _pending or _connecting
	_color_button(_wallet, Color("#fff1cf"), SUN, Color("#e7c583"))
	_wallet.add_theme_stylebox_override("disabled", SkyStyle.box(Color("#fff1cf"), 16, Color("#e7c583"), 2))
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := _wallet.get_theme_stylebox(state)
		style.set_content_margin(SIDE_LEFT, 37)
		style.set_content_margin(SIDE_RIGHT, 12)
	_wallet.add_theme_color_override("font_disabled_color", SUN)
	for key: String in _page_buttons:
		_color_button(_page_buttons[key], Color("#255747") if _page == key else Color("#fff2d6"), PAPER if _page == key else INK, Color("#e9ce95"))
	for key: String in _slot_buttons:
		_color_button(_slot_buttons[key], Color("#527565") if key == _slot else Color("#fdf4df"), Color.WHITE if key == _slot else Color("#5c5446"), Color("#f0dcb5"))
	for key: String in _tiles:
		var tile: Tile = _tiles[key]
		var caption := "%d 币" % Catalog.item(key).price
		if key == _official(_slot):
			caption = "已装备"
		elif _owns(key):
			caption = "已拥有"
		tile.show_state(caption, _owns(key), id == key)

	_paint_poses()
	var owned := _owns(id)
	var wearing := _official(_slot) == id
	# Older hosts can still charge their previous price for these now-free skins.
	var missing_grant: bool = _online and product.starter and not owned
	var shortfall := maxi(0, int(product.price) - _balance())
	_primary.disabled = _pending or _connecting or wearing or missing_grant or (_online and not owned and shortfall > 0)
	_secondary.text = "取消" if _confirming or not _unlock_on_connect.is_empty() else "离线试用"
	_color_button(_primary, GOLD, Color("#704018"), Color("#fff1ca"))
	_color_button(_secondary, Color("#276855"), Color.WHITE, Color("#f2ddad"))
	if _connecting:
		_primary.text = "正在连接…"
	elif _pending:
		_primary.text = "同步中…"
	elif wearing:
		_primary.text = "已装备"
	elif owned:
		_primary.text = "装备"
	elif _confirming:
		_primary.text = "确认支付 %d 币" % product.price
	else:
		_primary.text = "解锁"
	if empty:
		_hint.text = "这里还没有商品。" if _page == "shop" else "这里还没有已拥有的商品。"
	elif _connecting:
		_hint.text = "正在同步钱包…"
	elif _confirming:
		_hint.text = "%s · 售价 %d 币 · 余额 %d 币，支付后剩余 %d 币" % [product.label, product.price, _balance(), _balance() - product.price]
	elif not _notice.is_empty():
		_hint.text = _notice
	elif missing_grant:
		_hint.text = "这款是初始皮肤。自托管服务器更新后，会自动加入你的衣柜。"
	elif _online and not owned and shortfall > 0:
		_hint.text = "售价 %d 币 · 余额 %d 币 · 还差 %d 币" % [product.price, _balance(), shortfall]
	elif not owned:
		_hint.text = "售价 %d 币" % product.price
	else:
		_hint.text = ""
	_hint.visible = not _hint.text.is_empty()
	_layout.call_deferred()

func _primary_pressed() -> void:
	if _primary.disabled:
		return
	var id := _selected()
	if _owns(id):
		_request("equip", id)
	elif not _online:
		_connect_wallet(id)
	elif _confirming:
		_confirming = false
		if Catalog.item(id).price == _displayed_price:
			_request("buy", id)
		else:
			_notice = "售价已更新，请重新确认。"
			_render()
	else:
		_confirming = true
		_notice = ""
		_render()

func _connect_wallet(item: String) -> void:
	if _online or _pending or _connecting:
		return
	_unlock_on_connect = item
	_connecting = true
	_notice = ""
	_render()
	action_requested.emit("connect", {})

func _request(verb: String, item: String) -> void:
	_pending = true
	_render()
	action_requested.emit(verb, {"item": item})

func _secondary_pressed() -> void:
	if _confirming or not _unlock_on_connect.is_empty():
		_confirming = false
		_unlock_on_connect = ""
		_render()
	else:
		action_requested.emit("try", _preview_outfit.duplicate())

func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if _confirming or not _unlock_on_connect.is_empty():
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
	var top := 59.0
	_emblem.custom_minimum_size = Vector2(32, 32) if width < 450 else Vector2(51, 45)
	_header.position = Vector2.ZERO
	_header.size = Vector2(width, 44)
	_header.add_theme_constant_override("separation", 4 if width < 450 else 8)
	var gap := 10.0
	var cat_width := width if portrait else floorf(width * 0.49)
	var stage_width := width if portrait else width - cat_width - gap
	var stage_left := 0.0 if portrait else cat_width + gap
	_details.size.x = stage_width
	var detail_h := _details.get_combined_minimum_size().y
	_details.position = Vector2(stage_left, height - detail_h)
	_details.size = Vector2(stage_width, detail_h)
	var pose_h := 42.0
	var stage_h := clampf(height * 0.27, 134.0, 214.0) if portrait else maxf(118.0, _details.position.y - top - pose_h - 13)
	_stage.position = Vector2(stage_left, top)
	_stage.size = Vector2(stage_width, stage_h)
	_stage_name.position = Vector2(0, 0)
	_stage_name.size = Vector2(stage_width, 44)
	_stage_name.add_theme_font_size_override("font_size", 26 if stage_h < 178 else 34)
	var pose_width := minf(stage_width, 330)
	_pose_strip.position = Vector2(stage_left + (stage_width - pose_width) * 0.5, top + stage_h + 2)
	_pose_strip.size = Vector2(pose_width, pose_h)
	_poses.position = _pose_strip.position + Vector2(4, 2)
	_poses.size = _pose_strip.size - Vector2(8, 4)
	var browse_y := _poses.position.y + pose_h + gap if portrait else top
	var browse_end := _details.position.y - 6 if portrait else height
	_browse.position = Vector2(0, browse_y)
	_browse.size = Vector2(cat_width, maxf(80, browse_end - browse_y))
	var inset := 11.0
	_rail.position = _browse.position + Vector2.ONE * inset
	_rail.size = Vector2(cat_width - 2 * inset, 38)
	var grid_x := inset
	var grid_y := _rail.position.y + 46
	_scroll.position = Vector2(grid_x, grid_y)
	_scroll.size = Vector2(cat_width - grid_x - inset, maxf(64, browse_end - grid_y - inset))
	var grid_w := _scroll.size.x - _scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var columns := clampi(floori((grid_w + CARD_GAP) / 104.0), 2, 3)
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
