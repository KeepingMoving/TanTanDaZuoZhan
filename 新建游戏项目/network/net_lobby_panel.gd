extends Control
## The controller owns the session. This view renders its snapshots and emits player choices.
const Modes := preload("res://modes/match_modes.gd")
const Lettering := preload("res://ui/sky/mode_lettering.gd")
const RoomRoster := preload("res://network/room_roster.gd")
const QueueDial := preload("res://network/match_queue_dial.gd")
const RoomClipboard := preload("res://network/net_lobby_clipboard.gd")
const GameLogo := preload("res://ui/sky/game_title.png")
const Catalog := preload("res://cosmetics/catalog.tres")
const Arena := preload("res://network/art/cloud_arena.webp")
const Beacon := preload("res://network/art/match_beacon.webp")
const Club := preload("res://network/art/cloud_club.webp")
const BrassAction := preload("res://network/art/brass_action.webp")
const Covers := {
	"drum": preload("res://ui/sky/modes/drum.webp"),
	"paint": preload("res://ui/sky/modes/paint.webp"),
	"escape": preload("res://ui/sky/modes/escape.webp"),
}
const IVORY := Color("#fcf5df")
const GOLD := Color("#f5cf88")
const MINT := Color("#8eedcf")
const MUTED := Color("#a0c0c7")
const PANEL := Color("#102938ef")
const TEAL := Color("#224b58")
const EDGE := Color("#50717a")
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
		_body_font = preload("res://ui/fonts/NotoSansSC-Regular.woff")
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
	var bezel := _box(PANEL, Color("#b29d72cb"), 18, 1)
	bezel.shadow_color = Color("#020d2590")
	bezel.shadow_size = 15
	bezel.shadow_offset = Vector2(0, 7)
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		bezel.set_content_margin(side, 20)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		bezel.set_content_margin(side, 15)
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
	for group in [_body, _footer]:
		for child in group.get_children():
			group.remove_child(child)
			child.queue_free()
	match page:
		"queue": _backdrop.texture = Beacon
		"room", "join": _backdrop.texture = Club
		_: _backdrop.texture = Arena
	_footer.visible = page == "room"
	var mode: String = data.get("mode", "drum")
	match page:
		"home": _show_home(mode, data)
		"join": _show_join(data)
		"room": _show_room(mode, data.room)
		"queue": _show_queue(mode, data)
		"leaving": _heading(_body, "正在返回主大厅")
		"address", "connecting", "interrupted": _show_connection(page, data)
	if not str(data.message).is_empty():
		var message := _label(_footer if _footer.visible else _body, data.message, 15, GOLD)
		message.name = "PageMessage"
		message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		message.max_lines_visible = 2
	if data.pending:
		for button in _card.find_children("*", "Button", true, false):
			if button.name != &"disconnect" and not (button.name == &"cancel" and data.get("awaiting_quick", false)):
				button.disabled = true
	_scroll.set_deferred("scroll_vertical", old_scroll)
	_layout.call_deferred()

func clear_message() -> void:
	var message := _card.find_child("PageMessage", true, false) as Label
	if message:
		message.hide()

func _show_home(mode: String, data: Dictionary) -> void:
	var head := _strip(_body)
	_heading(head, "好友同玩")
	var status: String = data.get("connection_status", "")
	if not status.is_empty():
		_label(head, status, 16, MINT)
	elif data.get("balance", -1) >= 0:
		var shop := _button(head, "商店与衣柜", "wardrobe", "quiet")
		shop.size_flags_horizontal = Control.SIZE_SHRINK_END
		var item := Catalog.item(data.get("outfit", {}).get("skin", Catalog.DEFAULT_SKIN))
		if item and item.portrait:
			shop.icon = item.portrait
			shop.add_theme_constant_override("icon_max_width", 24)
		update_balance(data.balance)
	_section("选择玩法", Modes.title(mode))
	_modes(mode, true)
	_section("好友房间", "4–10 人")
	var join_row := _strip(_body)
	_button(join_row, "创建房间", "create", "gold").disabled = not status.is_empty()
	_button(join_row, "输入房间码", "open_join", "jade").disabled = not status.is_empty()
	_button(_body, "六人真人匹配", "queue", "neutral").disabled = not status.is_empty()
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
	_label(ticket, "房间码", 15, MUTED)
	var code := _label(ticket, str(room.code), 31, GOLD, true)
	code.name = "RoomCodeDisplay"
	var numbering := FontVariation.new()
	numbering.base_font = _heavy_font
	numbering.spacing_glyph = 2
	code.add_theme_font_override("font", numbering)
	var copy := _button(ticket, "复制房间码", "copy", "quiet")
	copy.size_flags_horizontal = Control.SIZE_SHRINK_END
	var members: Array = room.members
	if room.host == room.self:
		_modes(mode, false)
	else:
		_section(Modes.title(mode), "")
	var ready_count := 0
	var own_ready := false
	for member: Dictionary in members:
		if member.ready and member.get("connected", true):
			ready_count += 1
		if member.seat == room.self:
			own_ready = member.ready
	_section("参赛席位  %d / %d" % [members.size(), room.max], "%d 人已准备" % ready_count)
	var roster := RoomRoster.new()
	_body.add_child(roster)
	roster.set_room(room, _body_font, _heavy_font)
	var toolbar := _strip(_footer)
	var leave := _button(toolbar, "离开房间", "leave", "quiet")
	leave.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_button(toolbar, "取消准备" if own_ready else "准备", "ready", "neutral" if own_ready else "jade")
	if room.host == room.self:
		var start := _button(toolbar, "开始对局", "start", "gold")
		start.disabled = members.size() < room.min or ready_count != members.size()
	var rule := "至少 %d 人，全员准备后由房主开赛" % room.min
	if ready_count == members.size() and members.size() >= room.min:
		rule = "全员准备就绪，可以开赛" if room.host == room.self else "全员准备就绪，等待房主开赛"
	_label(_footer, rule, 14, MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _show_queue(mode: String, data: Dictionary) -> void:
	var head := _strip(_body)
	var quick: bool = data.get("quick", false)
	_heading(head, "快速匹配" if quick else "真人匹配中")
	_label(head, Modes.title(mode), 20, GOLD, true)
	_line(_body)
	var dial := QueueDial.new()
	_body.add_child(dial)
	var connection_status: String = data.get("connection_status", "")
	var status := "正在加入匹配" if data.get("awaiting_quick", false) else connection_status
	dial.configure(data.queued if status.is_empty() else 0, data.target)
	var count := _label(dial, "%d / %d" % [data.queued, data.target] if status.is_empty() else "···", 46, IVORY, true)
	count.name = "QueueCount"
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	count.offset_top = -83
	count.offset_bottom = -23
	var desc := _label(dial, "已匹配真人" if status.is_empty() else status, 15, MINT)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	desc.offset_top = -26
	_line(_body)
	var hint := "真人优先，空位由人机补齐" if quick else "同玩法凑齐 %d 名真人后自动开赛" % data.target
	_label(_body, hint, 17, MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button(_body, "取消匹配", "cancel" if connection_status.is_empty() else "back", "neutral")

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
		button.add_theme_stylebox_override("disabled", _box(TEAL, GOLD, 7, 2))
		if not illustrated:
			button.add_theme_color_override("font_disabled_color", GOLD)
			continue
		button.custom_minimum_size.y = 115
		for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_hover_pressed_color","font_disabled_color"]:
			button.add_theme_color_override(key, Color.TRANSPARENT)
		var clip := Panel.new()
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.add_theme_stylebox_override("panel", _box(Color.WHITE, Color.TRANSPARENT, 5, 0))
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
		cover.modulate = Color.WHITE if id == selected else Color("#c8d2da")
		cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.add_child(cover)
		cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cover.offset_bottom = -26
		var ink := ColorRect.new()
		ink.color = Color("#153240")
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

func _section(title: String, value: String) -> void:
	var row := _strip(_body)
	_label(row, title, 20, IVORY, true)
	_line(row)
	if not value.is_empty():
		_label(row, value, 15, MINT)

func _line(parent: Control) -> void:
	var line := ColorRect.new()
	line.color = Color("#6089938a")
	line.custom_minimum_size.y = 1
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)

func _heading(parent: Control, title: String) -> void:
	var title_row := _strip(parent)
	title_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(LobbyMedal.new())
	_label(title_row, title, 35, IVORY, true)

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
	field.add_theme_color_override("font_color", IVORY)
	field.add_theme_color_override("font_placeholder_color", MUTED)
	field.add_theme_color_override("caret_color", MINT)
	field.add_theme_stylebox_override("normal", _box(Color("#0a202d"), EDGE, 7, 1))
	field.add_theme_stylebox_override("focus", _box(Color("#102d3b"), MINT, 7, 2))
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
	var button := Button.new()
	button.name = verb
	button.text = title
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 43
	button.add_theme_font_override("font", _heavy_font if kind != "quiet" else _body_font)
	button.add_theme_font_size_override("font_size", 16 if kind == "quiet" else 18)
	var fill := Color("#234351")
	var edge := EDGE
	var ink := IVORY
	match kind:
		"gold":
			fill = Color("#efc982")
			edge = Color("#ffe8ac")
			ink = Color("#322b23")
		"jade":
			fill = Color("#3b877d")
			edge = Color("#8bd8ba")
			ink = Color("#092f32")
		"quiet":
			fill = Color("#15313b70")
			edge = Color("#52717b77")
			ink = MUTED
			button.custom_minimum_size.y = 34
	for key in ["font_color", "font_focus_color", "font_hover_color", "font_hover_pressed_color", "font_pressed_color"]:
		button.add_theme_color_override(key, ink)
	button.add_theme_color_override("font_disabled_color", Color("#8aa2a8"))
	if kind in ["gold", "jade"]:
		var tint := Color.WHITE if kind == "gold" else Color("#8cf4ff")
		button.add_theme_stylebox_override("normal", _brass(tint))
		button.add_theme_stylebox_override("hover", _brass(tint * Color(1.06, 1.06, 1.06)))
		button.add_theme_stylebox_override("pressed", _brass(tint.darkened(0.16)))
	else:
		button.add_theme_stylebox_override("normal", _box(fill, edge, 7, 1))
		button.add_theme_stylebox_override("hover", _box(fill.lightened(0.13), IVORY, 7, 1))
		button.add_theme_stylebox_override("pressed", _box(fill.darkened(0.13), edge, 7, 1))
	button.add_theme_stylebox_override("disabled", _box(Color("#293e48"), Color("#526874"), 7, 1))
	button.add_theme_stylebox_override("focus", _box(Color.TRANSPARENT, IVORY, 7, 2))
	button.pressed.connect(func(): action.emit(verb))
	parent.add_child(button)
	return button

static func _brass(tint: Color) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = BrassAction
	box.modulate_color = tint
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		box.set_texture_margin(side, 25)
		box.set_content_margin(side, 17)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		box.set_texture_margin(side, 8)
		box.set_content_margin(side, 4)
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
	var safe_size := bounds.size / factor
	var space := safe_size - Vector2(36, 36)
	var width := minf(space.x, 625)
	if wide:
		width = minf(space.x * (0.67 if _last_page == "room" else 0.55), 745 if _last_page == "room" else 600)
	var logo_space := safe_size.x - LOGO_INSET.x * 2
	if wide:
		logo_space = safe_size.x - 22 - width - LOGO_INSET.x - 12
	_logo.scale = Vector2.ONE * factor
	_logo.size = LOGO_SIZE * clampf(logo_space / LOGO_SIZE.x, 0.0, 1.0)
	_logo.position = bounds.position + LOGO_INSET * factor
	var card_top := 18.0 if wide else LOGO_INSET.y + _logo.size.y + 12.0
	_card.scale = Vector2.ONE * factor
	var footer_height := _footer.get_combined_minimum_size().y + 9.0 if _footer.visible else 0.0
	var height := minf(safe_size.y - card_top - 18.0, _body.get_combined_minimum_size().y + footer_height + 32.0)
	_card.size = Vector2(width, height)
	var right := bounds.end.x - 22 * factor
	_card.position.x = roundf(right - _card.size.x * factor) if wide else roundf(bounds.get_center().x - _card.size.x * factor / 2.0)
	_card.position.y = roundf(maxf(bounds.position.y + card_top * factor, bounds.get_center().y - _card.size.y * factor / 2.0))
	var pixels := Vector2(get_window().size)
	var density := clampf(ceilf(factor * pixels.x / size.x), 1.0, 4.0)
	if not is_equal_approx(_face.oversampling, density):
		_face.oversampling = density
		_bold.oversampling = density


class LobbyMedal extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(35, 35)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var brass := Color("#ecc58a")
		draw_circle(c, 15.5, Color("#314d56"), true, -1, true)
		draw_arc(c, 15.5, -PI * 0.45, PI * 1.22, 48, brass, 1.5, true)
		draw_arc(c, 15.5, PI * 1.32, PI * 1.48, 10, Color("#a8e5cc"), 2, true)
		var star := PackedVector2Array()
		for i in 8:
			var radius := (11.0 if i % 4 == 0 else 8.0) if i % 2 == 0 else 3.0
			star.append(c + Vector2.UP.rotated(i * PI / 4.0) * radius)
		draw_colored_polygon(star, brass)
		draw_circle(c, 2.1, Color("#fff2c7"), true, -1, true)
