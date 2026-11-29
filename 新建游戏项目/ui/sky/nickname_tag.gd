extends Panel
## A single-line profile editor. The app validates and persists submitted nicknames.
signal submitted(value: String)
const PlayerNames := preload("res://profile/player_names.gd")

var edit := LineEdit.new()
var _avatar := TextureRect.new()
var _pen := Button.new()
var _saved := ""
var _revert := Timer.new()

func build(font: Font, bold: Font, portrait: Texture2D) -> void:
	var shell := StyleBoxFlat.new()
	shell.bg_color = Color("#f5fffcf4")
	shell.border_color = Color.WHITE
	shell.set_border_width_all(2)
	shell.set_corner_radius_all(24)
	shell.shadow_size = 3
	shell.shadow_color = Color("#12668153")
	shell.shadow_offset = Vector2(0, 3)
	add_theme_stylebox_override("panel", shell)
	_avatar.texture = portrait
	_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_avatar.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_avatar)
	edit.name = "PlayerNickname"
	edit.placeholder_text = "输入昵称"
	edit.tooltip_text = "编辑选手昵称"
	edit.max_length = PlayerNames.MAX_LENGTH
	edit.select_all_on_focus = true
	edit.virtual_keyboard_enabled = true
	edit.add_theme_font_override("font", bold)
	edit.add_theme_font_size_override("font_size", 17)
	edit.add_theme_color_override("font_color", Color("#164e68"))
	edit.add_theme_color_override("font_placeholder_color", Color("#43768c"))
	edit.add_theme_color_override("caret_color", Color("#057aaf"))
	var empty := StyleBoxEmpty.new()
	edit.add_theme_stylebox_override("normal", empty)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color("#d4f3fa")
	focus.set_corner_radius_all(5)
	edit.add_theme_stylebox_override("focus", focus)
	add_child(edit)
	_pen.text = "改名"
	_pen.tooltip_text = "编辑或保存昵称"
	_pen.flat = true
	_pen.add_theme_font_override("font", font)
	_pen.add_theme_font_size_override("font_size", 13)
	_pen.add_theme_color_override("font_color", Color("#087d9d"))
	_pen.add_theme_color_override("font_hover_color", Color("#074a68"))
	_pen.add_theme_color_override("font_pressed_color", Color("#074a68"))
	_pen.focus_mode = Control.FOCUS_NONE
	_pen.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_child(_pen)
	_pen.pressed.connect(_edit_or_save)
	_revert.one_shot = true
	_revert.timeout.connect(_reset_action)
	add_child(_revert)
	edit.focus_entered.connect(_reset_action)
	edit.focus_exited.connect(_commit)
	edit.text_submitted.connect(func(_value: String) -> void: edit.release_focus())
	resized.connect(_layout)
	_layout()

func set_portrait(value: Texture2D) -> void:
	_avatar.texture = value

func set_value(value: String, save_failed := false) -> void:
	_saved = value
	if not edit.has_focus():
		edit.text = value
	if save_failed:
		_pen.text = "未保存"
		_pen.tooltip_text = "昵称保存失败，已恢复原来的昵称"
		_revert.start(2.0)

func _reset_action() -> void:
	_revert.stop()
	_pen.text = "完成" if edit.has_focus() else "改名"
	_pen.tooltip_text = "编辑或保存昵称"

func _edit_or_save() -> void:
	if edit.has_focus():
		edit.release_focus()
	else:
		edit.grab_focus()
		edit.select_all()

func _commit() -> void:
	_reset_action()
	var value := edit.text.strip_edges()
	if not value.is_empty() and value != _saved:
		submitted.emit(value)
	edit.text = _saved

func _layout() -> void:
	var inset := 4.0
	var icon := maxf(0, size.y - inset * 2)
	_avatar.position = Vector2(inset + 3, inset)
	_avatar.size = Vector2.ONE * icon
	var start := icon + inset * 3
	edit.position = Vector2(start, 4)
	edit.size = Vector2(maxf(0, size.x - start - 46), maxf(0, size.y - 8))
	_pen.position = Vector2(size.x - 46, 0)
	_pen.size = Vector2(42, size.y)
