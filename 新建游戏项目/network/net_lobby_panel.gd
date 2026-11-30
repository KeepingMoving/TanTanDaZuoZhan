extends Control
## The controller owns the session. This view renders its snapshots and emits player choices.
const Modes := preload("res://modes/match_modes.gd")
const Hosting := preload("res://network/hosting_config.tres")
const Lettering := preload("res://ui/sky/mode_lettering.gd")
const RoomRoster := preload("res://network/room_roster.gd")
const Flight := preload("res://network/net_lobby_flight.gd")
const RoomClipboard := preload("res://network/net_lobby_clipboard.gd")
const LoungeAction := preload("res://network/lounge_action_button.gd")
const GameLogo := preload("res://ui/sky/game_title.png")
const Catalog := preload("res://cosmetics/catalog.tres")
const Arena := preload("res://network/art/cloud_arena.webp")
const Club := preload("res://network/art/cloud_club.webp")
const Invitation := preload("res://network/art/friend_invitation.webp")
const Crest := preload("res://network/art/friend_crest.webp")
const Covers := {
	"drum": preload("res://ui/sky/modes/drum.webp"),
	"paint": preload("res://ui/sky/modes/paint.webp"),
	"escape": preload("res://ui/sky/modes/escape.webp"),
}
const INK := Color("#163f47")
const GOLD := Color("#83480f")
const JADE := Color("#096562")
const MUTED := Color("#45636a")
const EDGE := Color("#a1c7bd")
const LOGO_SIZE := Vector2(316, 112)
const LOGO_INSET := Vector2(24, 15)

signal action(name: String)
signal endpoint_changed(value: String)
signal code_changed(value: String)

var _card := PanelContainer.new()
var _backdrop := TextureRect.new()
var _logo := TextureRect.new()
var _scroll := ScrollContainer.new()
var _body := VBoxContainer.new()
var _footer := VBoxContainer.new()
var _face := SystemFont.new()
var _bold := SystemFont.new()
var _body_font: Font
var _heavy_font: Font
var _last_page := ""
var _flight: Flight
var clipboard := RoomClipboard.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(clipboard)
	_face.font_names = PackedStringArray(["Microsoft YaHei UI", "PingFang SC", "Noto Sans CJK SC", "Droid Sans Fallback"])
	_bold.font_names = _face.font_names
	_bold.font_weight = 800
	_body_font = _face
	_heavy_font = _bold
	if OS.has_feature("web"):
		# The same file supplies the global web theme. Keep this panel's glyph cache independent.
		_body_font = preload("res://ui/fonts/NotoSansSC-Regular.woff").duplicate()
		var strong := FontVariation.new()
		strong.base_font = _body_font
		strong.variation_embolden = 0.55
		_heavy_font = strong
	_backdrop.texture = Arena
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_logo.texture = GameLogo
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_logo)
	add_child(_card)
	var bezel := StyleBoxTexture.new()
	bezel.texture = Invitation
	for side in [SIDE_TOP, SIDE_BOTTOM, SIDE_LEFT, SIDE_RIGHT]:
		bezel.set_texture_margin(side, 34)
		bezel.set_content_margin(side, 25 if side in [SIDE_LEFT, SIDE_RIGHT] else 18)
	_card.add_theme_stylebox_override("panel", bezel)
	var form := VBoxContainer.new()
	form.add_theme_constant_override("separation", 9)
	_card.add_child(form)
	form.add_child(_scroll)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.add_child(_body)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 9)
	form.add_child(_footer)
	_footer.add_theme_constant_override("separation", 8)
	_body.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
	resized.connect(_layout)
	get_window().size_changed.connect(_layout)
	_layout()

func present(page: String, data: Dictionary) -> void:
	var old_scroll := _scroll.scroll_vertical if page == _last_page else 0
	_last_page = page
	if _flight and page == "queue":
		_update_flight_cancel(data)
		return
	for group in [_body, _footer]:
		for child in group.get_children():
			group.remove_child(child)
			child.queue_free()
	if _flight:
		remove_child(_flight)
		_flight.queue_free()
		_flight = null
	var flying := page == "queue"
	_card.visible = not flying
	_logo.visible = not flying
	_backdrop.visible = not flying
	if flying:
		_flight = Flight.new()
		add_child(_flight)
		_flight.style_cancel(_heavy_font, _box(Color("#175d68ed"), Color("#ffe3a3"), 22, 1),
				_box(Color("#20717a"), Color.WHITE, 22, 1), _box(Color.TRANSPARENT, Color.WHITE, 22, 2))
		_flight.cancelled.connect(func() -> void: action.emit(_flight.cancel_action()))
		_update_flight_cancel(data)
		_layout()
		return
	match page:
		"room", "join": _backdrop.texture = Club
		_: _backdrop.texture = Arena
	_footer.visible = page == "room"
	var mode: String = data.get("mode", "drum")
	match page:
		"home": _show_home(mode, data)
		"join": _show_join(data)
		"room": _show_room(mode, data.room)
		"leaving": _heading(_body, "正在返回大厅")
		"address", "connecting", "interrupted": _show_connection(page, data)
	if not str(data.message).is_empty():
		var message := _label(_footer if _footer.visible else _body, data.message, 15, GOLD)
		message.name = "PageMessage"
		message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		message.max_lines_visible = 2
	if data.pending:
		for button in _card.find_children("*", "Button", true, false):
			if button.name != &"disconnect":
				button.disabled = true
	_scroll.set_deferred("scroll_vertical", old_scroll)
	_layout.call_deferred()

func _update_flight_cancel(data: Dictionary) -> void:
	var verb := "cancel" if str(data.get("connection_status", "")).is_empty() else "back"
	_flight.set_cancellation(verb, not data.pending or data.get("awaiting_quick", false))

func reveal_match(game: Node, layer_index: int) -> void:
	if _flight and _flight.is_visible_in_tree():
		_flight.peel_over_game(game, layer_index)
		_flight = null

func clear_message() -> void:
	var message := _card.find_child("PageMessage", true, false) as Label
	if message:
		message.hide()

func _show_home(mode: String, data: Dictionary) -> void:
	var head := _strip(_body)
	_heading(head, "好友同玩")
	var status: String = data.get("connection_status", "")
	if not status.is_empty():
		_label(head, status, 16, JADE)
	elif data.get("balance", -1) >= 0:
		var shop := _button(head, "商店与衣柜", "wardrobe", "quiet")
		shop.size_flags_horizontal = Control.SIZE_SHRINK_END
		var item := Catalog.item(data.get("outfit", {}).get("skin", Catalog.DEFAULT_SKIN))
		if item and item.portrait:
			shop.icon = item.portrait
			shop.add_theme_constant_override("icon_max_width", 24)
		update_balance(data.balance)
	_section("选择玩法", "")
	_modes(mode, true)
	_section("好友房间", "%d–%d 人" % [Hosting.room_min, Hosting.room_max])
	var join_row := _strip(_body)
	_button(join_row, "创建房间", "create", "gold").disabled = not status.is_empty()
	_button(join_row, "输入房间码", "open_join", "jade").disabled = not status.is_empty()
	_button(_body, "快速匹配", "queue", "neutral").disabled = not status.is_empty()
	var nav := _strip(_body)
	_button(nav, "返回主大厅", "back", "quiet")
	if not data.get("browser", false):
		_button(nav, "更换服务器", "disconnect", "quiet")

func _show_join(data: Dictionary) -> void:
	_heading(_body, "加入好友房")
	_line(_body)
	var prompt := _strip(_body)
	_label(prompt, "输入房主分享的六位房间码", 19, MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var paste := _button(prompt, "粘贴", "paste", "quiet")
	paste.size_flags_horizontal = Control.SIZE_SHRINK_END
	var field := _edit(_body, "RoomCode", "······", data.code_input)
	field.editable = not data.pending
	clipboard.use_editor(field)
	var digits_font := FontVariation.new()
	digits_font.base_font = _heavy_font
	digits_font.spacing_glyph = 8
	field.add_theme_font_override("font", digits_font)
	field.add_theme_font_size_override("font_size", 40)
	field.custom_minimum_size.y = 83
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button(_body, "加入房间", "join", "gold")
	_button(_body, "返回大厅", "back_home", "quiet")

func _show_room(mode: String, room: Dictionary) -> void:
	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", 12)
	top.add_theme_constant_override("v_separation", 5)
	_body.add_child(top)
	_heading(top, "好友房")
	var ticket := _strip(top)
	var ticket_face := PanelContainer.new()
	ticket_face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ticket_face.add_theme_stylebox_override("panel", _box(Color("#fff5d9"), Color("#d7b774"), 9, 1))
	ticket.add_child(ticket_face)
	var number_row := _strip(ticket_face)
	_label(number_row, "房间码", 15, MUTED)
	var code := _label(number_row, str(room.code), 30, GOLD, true)
	code.name = "RoomCodeDisplay"
	var numbering := FontVariation.new()
	numbering.base_font = _heavy_font
	numbering.spacing_glyph = 2
	code.add_theme_font_override("font", numbering)
	var copy := _button(ticket, "复制", "copy", "quiet")
	copy.accessibility_name = "复制房间码"
	copy.size_flags_horizontal = Control.SIZE_SHRINK_END
	var members: Array = room.members
	if room.host == room.self:
		_modes(mode, false)
	else:
		_section(Modes.title(mode), "")
	var ready_count := 0
	var ready_guests := 0
	var own_ready := false
	for member: Dictionary in members:
		if member.ready and member.get("connected", true):
			ready_count += 1
			if member.seat != room.host:
				ready_guests += 1
		if member.seat == room.self:
			own_ready = member.ready
	_section("参赛席位  %d / %d" % [members.size(), room.max],
			"好友准备  %d / %d" % [ready_guests, members.size() - 1] if members.size() > 1 else "")
	var roster := RoomRoster.new()
	_body.add_child(roster)
	roster.set_room(room, _body_font, _heavy_font)
	var toolbar := _strip(_footer)
	var leave := _button(toolbar, "离开房间", "leave", "quiet")
	leave.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if room.host == room.self:
		var start := _button(toolbar, "开始对局", "start", "gold")
		start.disabled = members.size() < room.min or ready_count != members.size()
	else:
		_button(toolbar, "取消准备" if own_ready else "准备", "ready", "neutral" if own_ready else "jade")
	var rule := "点「准备」后，由房主开赛"
	if members.size() < room.min:
		rule = "把房间码发给好友，再来 %d 人就能开赛" % (room.min - members.size())
	elif ready_count == members.size():
		rule = "好友已就绪，可以开赛" if room.host == room.self else "已准备，等待房主开赛"
	elif room.host == room.self:
		var waiting := members.size() - 1 - ready_guests
		rule = "等待 %d 位好友准备" % waiting if waiting > 0 else "正在同步房间"
	elif own_ready:
		rule = "已准备，等待其他好友"
	_label(_footer, rule, 14, MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _show_connection(page: String, data: Dictionary) -> void:
	var heading := {"address":"连接服务器", "connecting":"正在恢复对局" if data.recovering else "正在连接", "interrupted":"连接中断"}
	_heading(_body, heading[page])
	_line(_body)
	match page:
		"address":
			if not data.get("browser", false):
				_label(_body, "服务器地址", 16, MUTED)
				_edit(_body, "Endpoint", "主机名:端口 或 wss://…/ws", data.endpoint)
			_button(_body, "连接服务器", "connect", "gold")
			_button(_body, "返回主大厅", "back", "quiet")
		"connecting":
			if not data.get("browser", false):
				_label(_body, data.endpoint, 18, MUTED)
			_button(_body, "取消并返回主大厅", "back", "neutral")
		"interrupted":
			_label(_body, "正在尝试恢复原席位。", 18, MUTED)
			_button(_body, "立即重试", "retry", "gold")
			_button(_body, "返回主大厅", "back", "quiet")

func _modes(selected: String, illustrated: bool) -> void:
	var row := _strip(_body)
	for id: String in Modes.ENTRIES:
		var button := _button(row, Modes.title(id), "mode_" + id, "neutral")
		button.disabled = id == selected
		button.accessibility_name = button.text
		button.clip_text = true
		button.add_theme_stylebox_override("disabled", _box(Color("#146368"), Color("#e8b253"), 12, 3))
		if not illustrated:
			button.add_theme_color_override("font_disabled_color", Color("#fff3cf"))
			continue
		button.custom_minimum_size.y = 115
		for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_hover_pressed_color","font_disabled_color"]:
			button.add_theme_color_override(key, Color.TRANSPARENT)
		var clip := Panel.new()
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.add_theme_stylebox_override("panel", _box(Color.WHITE, Color.TRANSPARENT, 9, 0))
		clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
		button.add_child(clip)
		clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		clip.offset_left = 3
		clip.offset_right = -3
		clip.offset_top = 3
		clip.offset_bottom = -3
		var cover := TextureRect.new()
		cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		var portrait := AtlasTexture.new()
		portrait.atlas = Covers[id]
		portrait.region = Rect2(0, 36 if id == "paint" else 0, 640, 310)
		portrait.filter_clip = true
		cover.texture = portrait
		cover.modulate = Color.WHITE if id == selected else Color("#eef3f0")
		cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.add_child(cover)
		cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cover.offset_bottom = -26
		var ink := ColorRect.new()
		ink.color = {"drum":Color("#f9d99f"), "paint":Color("#e1d7f2"), "escape":Color("#bee9d8")}[id]
		ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.add_child(ink)
		ink.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		ink.offset_top = -26
		var mark := Lettering.new()
		mark.texture = Lettering.texture_for(id)
		ink.add_child(mark)
		mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mark.offset_top = 2
		mark.offset_bottom = -2
		if id == selected:
			var checked := _label(clip, "✓", 17, INK, true)
			checked.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
			checked.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			checked.offset_left = -29
			checked.offset_right = -5
			checked.offset_top = 4
			checked.offset_bottom = 28
			checked.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			checked.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			var seal := _box(Color("#fff3bb"), Color("#c28b3e"), 12, 1)
			for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				seal.set_content_margin(side, 0)
			checked.add_theme_stylebox_override("normal", seal)

func _section(title: String, value: String) -> void:
	var row := _strip(_body)
	_label(row, title, 20, INK, true)
	_line(row)
	if not value.is_empty():
		_label(row, value, 15, JADE, true)

func _line(parent: Control) -> void:
	var line := ColorRect.new()
	line.color = Color("#a6bbaaa3")
	line.custom_minimum_size.y = 1
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)

func _heading(parent: Control, title: String) -> void:
	var title_row := _strip(parent)
	title_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var badge := TextureRect.new()
	badge.texture = Crest
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.custom_minimum_size = Vector2(54, 53)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(badge)
	_label(title_row, title, 34, INK, true)

func _strip(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	return row

func _label(parent: Control, value: String, font_size: int, color: Color, heavy := false) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_override("font", _heavy_font if heavy else _body_font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _edit(parent: Control, node_name: String, placeholder: String, value: String) -> LineEdit:
	var field := LineEdit.new()
	field.name = node_name
	field.text = value
	field.placeholder_text = placeholder
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size = Vector2(100, 46)
	field.add_theme_font_override("font", _heavy_font)
	field.add_theme_font_size_override("font_size", 18)
	field.add_theme_color_override("font_color", INK)
	field.add_theme_color_override("font_placeholder_color", MUTED)
	field.add_theme_color_override("caret_color", JADE)
	field.add_theme_color_override("selection_color", Color("#a6ddcd"))
	field.add_theme_color_override("font_selected_color", INK)
	field.add_theme_stylebox_override("normal", _box(Color("#fffef2"), EDGE, 12, 2))
	field.add_theme_stylebox_override("focus", _box(Color("#ffffff"), JADE, 12, 2))
	if node_name == "RoomCode":
		field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
		field.accessibility_name = "六位房间码"
		field.text_changed.connect(func(raw: String) -> void:
			var digits := _digits(raw)
			if digits != raw:
				var caret := _digits(raw.left(field.caret_column)).length()
				field.text = digits
				field.caret_column = caret
			code_changed.emit(digits))
		field.text_submitted.connect(func(_v: String): action.emit("join"))
	else:
		field.max_length = 512
		field.text_changed.connect(func(raw: String): endpoint_changed.emit(raw))
		field.text_submitted.connect(func(_v: String): action.emit("connect"))
	parent.add_child(field)
	return field

static func _digits(value: String) -> String:
	var result := ""
	for c in value:
		var n := c.unicode_at(0)
		if n >= 0xff10 and n <= 0xff19:
			n -= 0xfee0
		if n >= 48 and n <= 57:
			result += String.chr(n)
			if result.length() == 6:
				break
	return result

func _button(parent: Control, title: String, verb: String, kind: String) -> Button:
	var button := LoungeAction.new()
	button.name = verb
	button.text = title
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 48
	button.add_theme_font_override("font", _heavy_font if kind != "quiet" else _body_font)
	button.add_theme_font_size_override("font_size", 16 if kind == "quiet" else 18)
	var fill := Color("#d4ebe5")
	var edge := EDGE
	var ink := INK
	match kind:
		"gold":
			fill = Color("#ffd370")
			edge = Color("#bc873d")
			ink = Color("#59340f")
		"jade":
			fill = Color("#176b70")
			edge = Color("#0d5356")
			ink = Color("#fff9db")
		"quiet":
			fill = Color("#fffaf0e8")
			edge = Color("#b7cbbd")
			ink = Color("#326164")
			button.custom_minimum_size.y = 44
	for key in ["font_color", "font_focus_color", "font_hover_color", "font_hover_pressed_color", "font_pressed_color"]:
		button.add_theme_color_override(key, ink)
	button.add_theme_color_override("font_disabled_color", Color("#586d68"))
	var depth := 2 if kind == "quiet" else 4
	button.add_theme_stylebox_override("normal", _keycap(fill, edge, depth))
	button.add_theme_stylebox_override("hover", _keycap(fill.lightened(0.07), edge.darkened(0.12), depth))
	button.add_theme_stylebox_override("pressed", _keycap(fill.darkened(0.07), edge, 1))
	button.add_theme_stylebox_override("disabled", _keycap(Color("#e1e5d8"), Color("#b6c2b3"), 2))
	var focus := _box(Color.TRANSPARENT, Color("#b0691b"), 14, 2)
	focus.set_expand_margin_all(2)
	button.add_theme_stylebox_override("focus", focus)
	button.pressed.connect(func(): action.emit(verb))
	parent.add_child(button)
	return button

static func _keycap(fill: Color, edge: Color, depth: int) -> StyleBoxFlat:
	var box := _box(fill, edge, 13, 1)
	box.border_width_bottom = depth
	box.shadow_color = Color("#32626819")
	box.shadow_size = 2
	box.shadow_offset = Vector2(0, 1)
	return box

static func _box(fill: Color, edge: Color, radius: int, thickness: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(thickness)
	box.set_corner_radius_all(radius)
	box.corner_detail = 8
	box.content_margin_left = 9
	box.content_margin_right = 9
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	return box

func update_balance(balance: int) -> void:
	var shop := _body.find_child("wardrobe", true, false) as Button
	if shop:
		shop.text = "商店与衣柜  ·  %d 币" % balance

func _layout() -> void:
	if not is_inside_tree() or size.x <= 0.0 or size.y <= 0.0:
		return
	var bounds := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var screen := Vector2(DisplayServer.screen_get_size())
		if screen.x > 0 and screen.y > 0:
			var safe := DisplayServer.get_display_safe_area()
			var clipped := bounds.intersection(Rect2(Vector2(safe.position) * size / screen, Vector2(safe.size) * size / screen))
			if clipped.has_area():
				bounds = clipped
	var wide := bounds.size.x >= bounds.size.y * 1.25
	var factor := minf(bounds.size.x / 1080, bounds.size.y / 600) if wide else minf(bounds.size.x / 455, bounds.size.y / 605)
	factor = clampf(factor, 0.28, 1.65 if wide else 3.0)
	var pixels := Vector2(get_window().size) if get_viewport() is Window else get_viewport_rect().size
	var display_width := pixels.x
	if OS.has_feature("web") and get_viewport() is Window:
		var canvas = JavaScriptBridge.get_interface("document").getElementById("canvas")
		if canvas != null and canvas.clientWidth > 0:
			display_width = float(canvas.clientWidth)
	# Canvas stretch and high-DPI backing pixels can hide how small a button is on screen.
	var display_scale := display_width / size.x
	var touch_scale := minf(1.0 / display_scale, minf(bounds.size.x / 318.0, bounds.size.y / 215.0))
	factor = maxf(factor, touch_scale)
	if _flight:
		_flight.place_cancel(bounds, factor)
		return
	var safe_size := bounds.size / factor
	var compact := safe_size.x < 780.0
	var margin := 10.0 if compact else 18.0
	var right_margin := margin if compact else 22.0
	var available_width := safe_size.x - margin - right_margin
	var width := minf(available_width, 625.0)
	if wide:
		if compact:
			width = minf(available_width, maxf(355.0, available_width * 0.79))
		else:
			width = minf(available_width * (0.67 if _last_page == "room" else 0.55), 745.0 if _last_page == "room" else 600.0)
	var logo_inset := Vector2(margin, margin) if compact else LOGO_INSET
	var logo_space := minf(safe_size.x - logo_inset.x * 2.0, safe_size.y * 0.38) if compact else LOGO_SIZE.x
	if wide:
		logo_space = safe_size.x - right_margin - width - logo_inset.x - margin
	var logo_fit := clampf(logo_space / LOGO_SIZE.x, 0.0, 1.0)
	_logo.size = LOGO_SIZE
	_logo.scale = Vector2.ONE * factor * logo_fit
	_logo.position = bounds.position + logo_inset * factor
	var card_top := margin if wide else logo_inset.y + LOGO_SIZE.y * logo_fit + margin
	_card.scale = Vector2.ONE * factor
	var footer_height := _footer.get_combined_minimum_size().y + 9.0 if _footer.visible else 0.0
	var padding := _card.get_theme_stylebox("panel").get_minimum_size().y
	var height := minf(safe_size.y - card_top - margin, _body.get_combined_minimum_size().y + footer_height + padding)
	_card.size = Vector2(width, height)
	var right := bounds.end.x - right_margin * factor
	_card.position.x = roundf(right - _card.size.x * factor) if wide else roundf(bounds.get_center().x - _card.size.x * factor / 2.0)
	_card.position.y = roundf(maxf(bounds.position.y + card_top * factor, bounds.get_center().y - _card.size.y * factor / 2.0))
	var density := clampf(ceilf(factor * pixels.x / size.x), 1.0, 4.0)
	if not is_equal_approx(_face.oversampling, density):
		_face.oversampling = density
		_bold.oversampling = density
	var web_face := _body_font as FontFile
	if web_face and not is_equal_approx(web_face.oversampling, density):
		web_face.oversampling = density
