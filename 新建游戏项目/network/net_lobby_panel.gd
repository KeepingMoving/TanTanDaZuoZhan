extends Control
const Modes := preload("res://modes/match_modes.gd")
const Lettering := preload("res://ui/sky/mode_lettering.gd")
const SkyStyle := preload("res://ui/sky_surface.gd")
const Preview := preload("res://ui/wardrobe_preview.gd")
const DEFAULT_OUTFIT := preload("res://cosmetics/catalog.gd").DEFAULT_OUTFIT
## A scrollable lobby sheet. All actions go through its controller.

signal action(name: String)
signal endpoint_changed(value: String)
signal code_changed(value: String)

const INK := SkyStyle.INK
const MUTED := SkyStyle.MUTED
const PAPER := SkyStyle.WHITE
const MINT := Color("#d3f6eb")
const CORAL := Color("#98502c")
var _face := SystemFont.new()
var _bold := SystemFont.new()
var _card := PanelContainer.new()
var _display := Preview.new()
var _scroll := ScrollContainer.new()
var _body := VBoxContainer.new()
var _footer := VBoxContainer.new()
var _last_page := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_face.font_names = PackedStringArray(["Microsoft YaHei UI", "PingFang SC", "Noto Sans CJK SC", "Droid Sans Fallback"])
	_bold.font_names = _face.font_names
	_bold.font_weight = 800
	SkyStyle.backdrop(self)
	add_child(_display)
	add_child(_card)
	var panel := SkyStyle.box(Color("#f4fff0ec"), 25, Color.WHITE, 5)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		panel.set_content_margin(side, 16)
	_card.add_theme_stylebox_override("panel", panel)
	var form := VBoxContainer.new()
	form.add_theme_constant_override("separation", 6)
	_card.add_child(form)
	form.add_child(_scroll)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.add_child(_body)
	form.add_child(_footer)
	_footer.add_theme_constant_override("separation", 5)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 6)
	_body.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
	resized.connect(_layout)
	get_window().size_changed.connect(_layout)
	_layout()

func present(page: String, data: Dictionary) -> void:
	var mode: String = data.get("mode", "drum")
	var outfit: Dictionary = data.get("outfit", {})
	_display.outfit(outfit.get("skin", DEFAULT_OUTFIT.skin), outfit.get("trail", DEFAULT_OUTFIT.trail),
			outfit.get("impact", DEFAULT_OUTFIT.impact))
	var title := Modes.title(mode)
	var old_scroll := _scroll.scroll_vertical if page == _last_page else 0
	_last_page = page
	for group: VBoxContainer in [_body, _footer]:
		for child in group.get_children():
			group.remove_child(child)
			child.queue_free()
	_footer.visible = page == "room"
	match page:
		"address":
			_header("在线对战", "连接服务器")
			if not data.get("browser", false):
				_label(_body, "输入主机地址和端口，或完整的 WebSocket 地址。", 15, MUTED)
				_edit("Endpoint", "主机名:端口 或 wss://…/ws", data.endpoint, endpoint_changed, "connect")
			_row([["连接服务器", "connect"], ["返回离线练习", "back"]])
		"connecting":
			_header("在线对战", "正在恢复对局" if data.recovering else "正在连接")
			if not data.get("browser", false):
				_label(_body, data.endpoint, 16, INK)
			_row([["取消连接", "disconnect"]])
		"home":
			_header("在线对战", "对战大厅")
			if data.get("balance", -1) >= 0:
				_row([["商店与衣柜", "wardrobe"]])
				update_balance(data.balance)
			_mode_row(mode)
			_row([["匹配%s对局" % title, "queue"]])
			_label(_body, "好友房", 16, INK, true)
			_edit("RoomCode", "输入房间码", data.code_input, code_changed, "join")
			_row([["加入房间", "join"], ["创建房间", "create"]])
			if data.get("browser", false):
				_row([["返回离线练习", "back"]], false)
			else:
				_row([["更换服务器", "disconnect"], ["返回离线练习", "back"]], false)
		"queue":
			_header(title + "匹配", "正在寻找对手")
			_label(_body, "已就位  %d / %d 人" % [data.queued, data.target], 22, INK, true)
			_row([["取消匹配", "cancel"]])
		"room":
			var room: Dictionary = data.room
			_header(title + "好友房   /   房间码", str(room.code))
			if room.host == room.self:
				_mode_row(mode)
			var members: Array = room.members
			var own_ready := false
			var all_ready := true
			_label(_body, "席位  %d / %d   ·   至少 %d 人开局" % [members.size(), room.max, room.min], 15, MUTED)
			var seats := GridContainer.new()
			seats.columns = 2
			seats.add_theme_constant_override("h_separation", 8)
			seats.add_theme_constant_override("v_separation", 2)
			_body.add_child(seats)
			for member: Dictionary in members:
				var mine: bool = member.seat == room.self
				var name_tag := str(member.get("name", "弹友"))
				if member.seat == room.host:
					name_tag += " · 房主"
				if mine:
					own_ready = member.ready
				var present_now: bool = member.get("connected", true)
				var status := "掉线" if not present_now else ("已准备" if member.ready else "待准备")
				all_ready = all_ready and member.ready and present_now
				var seat := PanelContainer.new()
				seat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				seat.add_theme_stylebox_override("panel", SkyStyle.box(Color("#d6f0f8") if mine else Color("#fafff7"), 8))
				seats.add_child(seat)
				var line := HBoxContainer.new()
				line.add_theme_constant_override("separation", 5)
				seat.add_child(line)
				var label := _label(line, name_tag, 15, Color("#086db5") if mine else INK, mine)
				label.autowrap_mode = TextServer.AUTOWRAP_OFF
				label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var tag := _label(line, status, 13, SkyStyle.DEEP if member.ready else MUTED)
				tag.autowrap_mode = TextServer.AUTOWRAP_OFF
			var options := [["取消准备" if own_ready else "准备", "ready"]]
			if room.host == room.self:
				options.append(["开始对局", "start", members.size() < room.min or not all_ready])
			_row(options, true, _footer)
			_row([["复制房间码", "copy"], ["离开房间", "leave"]], false, _footer)
		"interrupted":
			_header("在线对战", "连接中断")
			_label(_body, "正在尝试恢复原席位。", 17, INK)
			_row([["立即重试", "retry"], ["返回连接页", "disconnect"]])
	if not str(data.message).is_empty():
		_label(_body, data.message, 15, CORAL, true)
	if data.pending:
		for button in _card.find_children("*", "Button", true, false):
			if button.name != &"disconnect":
				button.disabled = true
	_scroll.set_deferred("scroll_vertical", old_scroll)
	_layout.call_deferred()

func _header(section: String, title: String) -> void:
	_label(_body, section, 14, SkyStyle.DEEP, true)
	_label(_body, title, 31, INK, true)

func _mode_row(current: String) -> void:
	var options := []
	for id: String in Modes.ENTRIES:
		options.append([Modes.title(id), "mode_" + id, id == current])
	_row(options, false)

func _label(parent: Control, value: String, font_size: int, color: Color, heavy := false) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", _bold if heavy else _face)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _edit(node_name: String, placeholder: String, value: String, changed: Signal, enter_action: String) -> void:
	var field := LineEdit.new()
	field.name = node_name
	field.text = value
	field.placeholder_text = placeholder
	field.max_length = 512 if node_name == "Endpoint" else 16
	field.custom_minimum_size = Vector2(100, 42)
	field.add_theme_font_override("font", _face)
	field.add_theme_font_size_override("font_size", 17)
	field.add_theme_color_override("font_color", INK)
	field.add_theme_color_override("font_placeholder_color", MUTED)
	field.add_theme_color_override("caret_color", INK)
	field.add_theme_stylebox_override("normal", SkyStyle.box(Color("#e4f6f3"), 13, Color("#b0dcd3")))
	field.add_theme_stylebox_override("focus", SkyStyle.box(Color("#fffefa"), 13, SkyStyle.AQUA))
	field.text_changed.connect(func(text: String) -> void: changed.emit(text))
	field.text_submitted.connect(func(_text: String) -> void: action.emit(enter_action))
	_body.add_child(field)

func update_balance(balance: int) -> void:
	var entry := _body.find_child("wardrobe", true, false) as Button
	if entry:
		entry.text = "商店与衣柜  ·  %d 币" % balance

func _row(options: Array, primary := true, parent: Control = null) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	(parent if parent else _body).add_child(row)
	for option in options:
		var button := Button.new()
		var highlighted: bool = primary and row.get_child_count() == 0
		button.text = option[0]
		button.name = option[1]
		button.disabled = option.size() > 2 and option[2]
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.custom_minimum_size.y = 42
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_override("font", _bold)
		button.add_theme_font_size_override("font_size", 16)
		var fill := SkyStyle.AQUA if highlighted else MINT
		var ink := Color.WHITE if highlighted else INK
		if option[1] in ["queue", "start", "connect"]:
			fill = SkyStyle.GOLD
			ink = Color("#774710")
		SkyStyle.button(button, fill, ink)
		if str(option[1]).begins_with("mode_"):
			button.add_theme_stylebox_override("disabled", SkyStyle.box(SkyStyle.DEEP, 14, Color.WHITE, 2))
			button.accessibility_name = button.text
			button.clip_text = true
			for key in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
				button.add_theme_color_override(key, Color.TRANSPARENT)
			var mark := Lettering.new()
			mark.texture = Lettering.texture_for(str(option[1]).trim_prefix("mode_"))
			button.add_child(mark)
			mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			mark.offset_left = 5
			mark.offset_right = -5
			mark.offset_top = 3
			mark.offset_bottom = -4
		button.pressed.connect(func() -> void: action.emit(option[1]))
		row.add_child(button)

func _layout() -> void:
	if not is_inside_tree() or size.x <= 0 or size.y <= 0:
		return
	var bounds := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var display_size := Vector2(DisplayServer.screen_get_size())
		if display_size.x > 0 and display_size.y > 0:
			var screen_area := Rect2(DisplayServer.get_display_safe_area())
			var ratio := size / display_size
			var clipped := bounds.intersection(Rect2(screen_area.position * ratio, screen_area.size * ratio))
			if clipped.has_area():
				bounds = clipped
	var scale_factor := minf(bounds.size.x / 880, bounds.size.y / 530)
	var pixels := Vector2(get_window().size)
	if pixels.x > 0:
		scale_factor = maxf(scale_factor, size.x / pixels.x)
	scale_factor = minf(scale_factor, minf(bounds.size.x / 285, bounds.size.y / 225))
	var density := clampf(ceilf(scale_factor * pixels.x / size.x), 1.0, 4.0)
	if not is_equal_approx(_face.oversampling, density):
		_face.oversampling = density
		_bold.oversampling = density
	_card.scale = Vector2.ONE * scale_factor
	var space := bounds.size / scale_factor - Vector2(24, 20)
	var wide := space.x >= 670 and bounds.size.x > 1.25 * bounds.size.y
	_display.visible = wide
	var width := minf(space.x * 0.58, 575.0) if wide else minf(space.x, 535)
	var footer_h := _footer.get_combined_minimum_size().y + 6 if _footer.visible else 0.0
	var height := minf(space.y, _body.get_combined_minimum_size().y + footer_h + 36)
	_card.size = Vector2(width, height)
	_card.position = (bounds.get_center() - _card.size * _card.scale * 0.5).round()
	if wide:
		var group_w := minf(space.x, 1000)
		var left := bounds.get_center().x - group_w * scale_factor * 0.5
		var hero_width := group_w - width - 15
		_card.position.x = left + (hero_width + 15) * scale_factor
		_display.scale = Vector2.ONE * scale_factor
		_display.size = Vector2(hero_width, minf(space.y, 390))
		_display.position = Vector2(left, bounds.get_center().y - _display.size.y * scale_factor * 0.5)
