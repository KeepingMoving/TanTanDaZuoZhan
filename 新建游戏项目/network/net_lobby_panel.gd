extends Control
const Modes := preload("res://modes/match_modes.gd")
## A scrollable lobby sheet. All actions go through its controller.

signal action(name: String)
signal endpoint_changed(value: String)
signal code_changed(value: String)

const INK := Color("#234943")
const MUTED := Color("#45665e")
const PAPER := Color("#fff9e9")
const MINT := Color("#cee8d7")
const CORAL := Color("#a64432")
var _face := SystemFont.new()
var _bold := SystemFont.new()
var _card := PanelContainer.new()
var _scroll := ScrollContainer.new()
var _body := VBoxContainer.new()
var _last_page := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_face.font_names = PackedStringArray(["Microsoft YaHei UI", "PingFang SC", "Noto Sans CJK SC", "Droid Sans Fallback"])
	_bold.font_names = _face.font_names
	_bold.font_weight = 700
	var scrim := ColorRect.new()
	scrim.color = Color("#193e39")
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_card)
	_card.add_theme_stylebox_override("panel", _style(PAPER, 18, 15, 18))
	_card.add_child(_scroll)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.add_child(_body)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 6)
	_body.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
	resized.connect(_layout)
	get_window().size_changed.connect(_layout)
	_layout()

func present(page: String, data: Dictionary) -> void:
	var mode: String = data.get("mode", "drum")
	var title := Modes.title(mode)
	var old_scroll := _scroll.scroll_vertical if page == _last_page else 0
	_last_page = page
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	match page:
		"address":
			_header("在线对战", "连接服务器")
			_label(_body, "输入游戏服务器的主机地址和端口。", 15, MUTED)
			_edit("Endpoint", "主机名或 IP:端口", data.endpoint, endpoint_changed, "connect")
			_row([["连接服务器", "connect"], ["返回离线练习", "back"]])
		"connecting":
			_header("在线对战", "正在恢复对局" if data.recovering else "正在连接")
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
				var name_tag := "我" if mine else "玩家 %d" % (int(member.seat) + 1)
				if member.seat == room.host:
					name_tag += " · 房主"
				if mine:
					own_ready = member.ready
				var present_now: bool = member.get("connected", true)
				var status := "掉线" if not present_now else ("已准备" if member.ready else "待准备")
				all_ready = all_ready and member.ready and present_now
				var label := _label(seats, "%s   %s" % [name_tag, status], 15, INK if mine else MUTED, mine)
				label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var options := [["取消准备" if own_ready else "准备", "ready"]]
			if room.host == room.self:
				options.append(["开始对局", "start", members.size() < room.min or not all_ready])
			_row(options)
			_row([["复制房间码", "copy"], ["离开房间", "leave"]], false)
		"interrupted":
			_header("在线对战", "连接中断")
			_label(_body, "正在尝试恢复原席位。", 17, INK)
			_row([["立即重试", "retry"], ["返回连接页", "disconnect"]])
	if not str(data.message).is_empty():
		_label(_body, data.message, 15, CORAL, true)
	if data.pending:
		for button in _body.find_children("*", "Button", true, false):
			if button.name != &"disconnect":
				button.disabled = true
	_scroll.set_deferred("scroll_vertical", old_scroll)
	_layout.call_deferred()

func _header(section: String, title: String) -> void:
	_label(_body, section, 14, CORAL, true)
	_label(_body, title, 29, INK, true)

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
	field.max_length = 96 if node_name == "Endpoint" else 16
	field.custom_minimum_size = Vector2(100, 42)
	field.add_theme_font_override("font", _face)
	field.add_theme_font_size_override("font_size", 17)
	field.add_theme_color_override("font_color", INK)
	field.add_theme_color_override("font_placeholder_color", MUTED)
	field.add_theme_color_override("caret_color", INK)
	field.add_theme_stylebox_override("normal", _style(Color("#e6efe3"), 8, 10, 4))
	field.text_changed.connect(func(text: String) -> void: changed.emit(text))
	field.text_submitted.connect(func(_text: String) -> void: action.emit(enter_action))
	_body.add_child(field)

func update_balance(balance: int) -> void:
	var entry := _body.find_child("wardrobe", true, false) as Button
	if entry:
		entry.text = "商店与衣柜  ·  %d 币" % balance

func _row(options: Array, primary := true) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_body.add_child(row)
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
		for style_name in ["normal", "hover", "pressed", "disabled"]:
			var bg := INK if highlighted else MINT
			if style_name == "hover":
				bg = bg.lightened(0.1)
			elif style_name == "pressed":
				bg = bg.darkened(0.1)
			elif style_name == "disabled":
				bg = Color("#d8dbce")
			button.add_theme_stylebox_override(style_name, _style(bg, 9, 6, 3))
		for key in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			button.add_theme_color_override(key, PAPER if highlighted else INK)
		button.add_theme_color_override("font_disabled_color", MUTED)
		button.pressed.connect(func() -> void: action.emit(option[1]))
		row.add_child(button)

func _style(color: Color, radius: int, margin_x: int, margin_y: int) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = color
	result.set_corner_radius_all(radius)
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		result.set_content_margin(side, margin_x)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		result.set_content_margin(side, margin_y)
	return result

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
	var scale_factor := minf(bounds.size.x / 725, bounds.size.y / 480)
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
	var width := minf(space.x, 575)
	var height := minf(space.y, _body.get_combined_minimum_size().y + 36)
	_card.size = Vector2(width, height)
	_card.position = (bounds.get_center() - _card.size * _card.scale * 0.5).round()
