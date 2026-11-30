extends Control
## 基础弹射与三种玩法共用的事件驱动练习台，玩家达标后自动推进。
signal finished
signal step_learned(completed_steps: int)

const Court := preload("res://arena/drum_court.gd")
const Lane := preload("res://tutorial/lesson_lane.gd")
const LessonStyle := preload("res://tutorial/lesson_style.gd")
const Sling := preload("res://input/sling_input.gd")
const Tuning := preload("res://modes/drum/drum_tuning.gd")
const Rules := preload("res://modes/drum/drum_tuning.tres")
const Sound := preload("res://ui/drum_sound.gd")
const Marks := preload("res://tutorial/lesson_marks.gd")
const BACKDROP := preload("res://tutorial/cloud_court.webp")
const FACE := preload("res://ui/fonts/NotoSansSC-Regular.woff")
const SEALS := {
	&"basic": preload("res://tutorial/hit_star.webp"),
	&"drum": preload("res://tutorial/drum_seal.webp"),
	&"paint": preload("res://tutorial/paint_seal.webp"),
	&"escape": preload("res://tutorial/escape_seal.webp"),
}
const PAPER := Color("#fff6d9")

enum Phase { AIM, FLIGHT, HIT }
@export var style: LessonStyle = preload("res://tutorial/lesson_style.tres")
var lesson_mode: StringName = &"basic"
var step_index := 0
var phase := Phase.AIM
var _court := Court.new()
var _sling := Sling.new()
var _sound := Sound.new()
var _marks := Marks.new()
var _title := Label.new()
var _hint := Label.new()
var _skip := Button.new()
var _enter := Button.new()
var _lane := Lane.new()
var _tuning: Tuning = Rules.duplicate()
var _flight_time := 0.0
var _settle_time := 0.0
var _closing := false
var _waiting := 0.0
var _retrying := false
var _charge_sounded := false

func configure(mode: StringName, completed_steps := 0) -> void:
	lesson_mode = mode if Lane.STEPS.has(mode) else &"basic"
	step_index = clampi(completed_steps, 0, Lane.STEPS[lesson_mode].size() - 1)

func goal_point() -> Vector2:
	return _lane.target

func step_count() -> int:
	return Lane.STEPS[lesson_mode].size()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	var backdrop := TextureRect.new()
	backdrop.texture = BACKDROP
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 练习桌覆盖场地底图（z = -4），保留鼓、角色及瞄准箭头。
	backdrop.z_index = -2
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_tuning.ready_seconds = 0
	_tuning.pickup_capacity = 0
	_tuning.transient_drum_capacity = 0
	_tuning.drum_radius = 36.0
	_court.name = "LessonCourt"
	add_child(_court)
	_court.configure(_tuning)
	_court.add_child(_marks)
	_marks.z_index = 0
	_marks.style = style
	_marks.seal = SEALS[lesson_mode]
	_lane.bind(_court, _tuning)
	_lane.achieved.connect(_hit)
	_lane.first_beat.connect(_first_beat)
	_lane.collected.connect(_sound.pickup)
	_lane.bumped.connect(_sound.ball_bump)
	add_child(_sound)
	add_child(_sling)
	_sling.configure(_tuning)
	_sling.aim_changed.connect(_aim)
	_sling.released.connect(_release)

	var bold := FontVariation.new()
	bold.base_font = FACE
	bold.variation_embolden = 0.8
	for label: Label in [_title, _hint]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font", bold if label == _title else FACE)
		label.add_theme_color_override("font_color", style.lettering)
		label.add_theme_color_override("font_outline_color", Color("#fff8dfb8"))
		label.add_theme_constant_override("outline_size", 3 if label == _title else 2)
		add_child(label)
	_button(_skip, "SkipLesson", "跳过", bold, Color("#fff8df"), style.lettering, Color("#839f89"))
	# 达标会自动转场，熟练者也能按这枚按钮立即继续。
	_button(_enter, "EnterLobby", "继续", bold, Color("#12675f"), PAPER, Color("#124d48"))
	_enter.pressed.disconnect(_finish)
	_enter.pressed.connect(_next_step)
	_reset_lane()
	resized.connect(_layout)
	_layout()


func _button(button: Button, node_name: String, caption: String, font: Font, fill: Color, ink: Color, edge: Color) -> void:
	button.name = node_name
	button.text = caption
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", font)
	for key in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(key, ink)
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = fill
		box.border_color = edge
		box.set_border_width_all(1)
		box.border_width_bottom = 3
		box.set_corner_radius_all(26)
		box.corner_detail = 9
		match state:
			"hover": box.bg_color = fill.lightened(0.12)
			"pressed": box.bg_color = fill.darkened(0.08)
			"focus":
				box.bg_color = Color.TRANSPARENT
				box.border_color = Color("#d09939")
				box.set_border_width_all(2)
				box.set_expand_margin_all(2)
		button.add_theme_stylebox_override(state, box)
	button.z_index = 4
	button.pressed.connect(_finish)
	add_child(button)


func _layout() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	_sling.cancel()
	var bounds := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var device := Vector2(DisplayServer.screen_get_size())
		var safe := Rect2(DisplayServer.get_display_safe_area())
		if device.x > 0 and device.y > 0 and safe.has_area():
			bounds = bounds.intersection(Rect2(safe.position * size / device, safe.size * size / device))
	var center := bounds.get_center()
	var w := bounds.size.x
	var h := bounds.size.y
	var unit := clampf(minf(w / 810.0, h / 530.0), 0.65, 1.35)
	var zoom := minf(w / 600.0, h / 330.0)
	if lesson_mode == &"drum":
		zoom *= 0.88
	elif lesson_mode == &"escape":
		zoom *= 0.83
	elif _lane.step == &"grow":
		zoom *= 0.78
	_court.scale = Vector2.ONE * zoom
	var level := 0.62 if lesson_mode == &"escape" or _lane.step == &"grow" else 0.55
	_court.position = Vector2(center.x, bounds.position.y + h * level) - _lane.camera_center * zoom
	_title.add_theme_font_size_override("font_size", roundi(style.heading_size * unit))
	_hint.add_theme_font_size_override("font_size", roundi(style.hint_size * unit))
	_title.size = Vector2(w, 78 * unit)
	var title_level := 0.14 if lesson_mode == &"escape" else 0.20
	_title.position = Vector2(bounds.position.x, bounds.position.y + h * title_level - _title.size.y * 0.25)
	_hint.size = Vector2(w, 44 * unit)
	_hint.position = Vector2(bounds.position.x, _title.position.y + _title.size.y)
	_skip.add_theme_font_size_override("font_size", roundi(16 * unit))
	_skip.size = Vector2(84, 40) * unit
	_skip.position = Vector2(bounds.end.x - w * 0.055 - _skip.size.x, bounds.position.y + h * 0.085)
	_enter.add_theme_font_size_override("font_size", roundi(23 * unit))
	_enter.size = Vector2(195, 51) * unit
	_enter.position = Vector2(center.x, bounds.position.y + h * 0.78) - _enter.size * 0.5


func _reset_lane() -> void:
	_lane.prepare(lesson_mode, step_index)
	_marks.position = _lane.start
	_marks.target = _lane.target - _lane.start
	_marks.seal_offset = Vector2(-82, -25) if _lane.step == &"grow" else Vector2.ZERO
	_marks.assisted = _retrying
	_marks.goal_radius = 30.0 if _lane.step in [&"loop", &"grow", &"retreat", &"rival"] else style.target_halo
	phase = Phase.AIM
	_waiting = 0.0
	_settle_time = 0.0
	_charge_sounded = false
	_marks.show_demo()
	_title.text = Lane.COPY[_lane.step][0]
	_hint.text = _idle_hint()
	_skip.show()
	_enter.hide()
	_layout()

func _idle_hint() -> String:
	var index := 2 if _marks.assisted else 1
	return Lane.COPY[_lane.step][index]

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and is_visible_in_tree() and not _closing:
		get_viewport().set_input_as_handled()
		_finish()


func _gui_input(event: InputEvent) -> void:
	if phase == Phase.AIM and not _closing:
		_sling.handle_event(event, size, true)


func _aim(direction: Vector2, power: float, charge: float) -> void:
	_court.set_aim(direction, power, charge)
	if phase != Phase.AIM:
		return
	_marks.dragging = _sling.is_dragging()
	if is_zero_approx(power):
		_charge_sounded = false
		_hint.text = "向左拖动，再松手" if _marks.dragging and lesson_mode == &"basic" else _idle_hint()
	elif direction.dot(Vector2.RIGHT) < 0.88:
		_hint.text = "向反方向拖，让箭头指向光环"
	elif _lane.step == &"charge":
		if is_equal_approx(charge, 1.0):
			_hint.text = "蓄满了，松手击鼓！"
			if not _charge_sounded:
				_sound.full_charge()
				_charge_sounded = true
		elif is_equal_approx(power, 1.0):
			_hint.text = "保持按住，等待蓄力环亮满"
		else:
			_charge_sounded = false
			_hint.text = "再拉长一点，把箭头拉满"
	elif power < (0.75 if _lane.step == &"combo" else 0.4):
		_hint.text = "再往左拉一点"
	else:
		_hint.text = "瞄准了，松手！"


func _release(direction: Vector2, power: float, charge: float) -> void:
	if phase != Phase.AIM or not _lane.launch(direction, power, charge):
		return
	phase = Phase.FLIGHT
	_marks.show_flight()
	_flight_time = 0.0
	_hint.text = "看，小球朝拖动的反方向弹出" if lesson_mode == &"basic" else Lane.COPY[_lane.step][1]
	_sound.launch()


func _physics_process(delta: float) -> void:
	if _closing:
		return
	match phase:
		Phase.AIM:
			_sling.advance(delta)
			if not _marks.dragging and not _marks.assisted:
				_waiting += delta
				if _waiting >= style.help_delay:
					_marks.assisted = true
					_hint.text = _idle_hint()
		Phase.FLIGHT:
			var safe := _lane.advance(delta)
			_flight_time += delta
			var outside := not Rect2(Vector2.ZERO, size).grow(4.0).has_point(_court.to_global(_court.ball_position))
			# 陪练接过动量后，玩家可以静止，等待陪练真正越线。
			var stopped := _court.ball_velocity.is_zero_approx() and _lane.step != &"rival"
			if phase == Phase.FLIGHT and (not safe or outside or _flight_time >= style.retry_seconds or stopped):
				_retrying = true
				_reset_lane()
		Phase.HIT:
			if _settle_time < 0.26:
				_lane.celebrate(delta)
			_settle_time += delta
			if _settle_time >= style.celebration_seconds:
				_next_step()


func _first_beat(rebound_target: Vector2) -> void:
	_sound.hit(1)
	_hint.text = "第一拍！看它反弹到另一面鼓"
	_marks.target = rebound_target - _marks.position

func _hit() -> void:
	if phase != Phase.FLIGHT:
		return
	phase = Phase.HIT
	_marks.show_hit()
	match _lane.step:
		&"loop": _sound.paint_capture()
		&"grow": pass # 道具由真实拾取事件发声。
		&"rival", &"retreat": _sound.paint_capture()
		_: _sound.hit(2 if _lane.step == &"combo" else 1)
	_title.text = Lane.COPY[_lane.step][3]
	_hint.text = Lane.COPY[_lane.step][4]
	# 仅在基础课提供即刻回大厅的快捷键，模式练习靠事件自动推进。
	if lesson_mode == &"basic":
		_skip.hide()
		_enter.text = "进入大厅"
		_enter.show()
		_enter.grab_focus()
	step_learned.emit(step_index + 1)

func _next_step() -> void:
	if _closing or phase != Phase.HIT:
		return
	if step_index + 1 >= Lane.STEPS[lesson_mode].size():
		_finish()
	else:
		step_index += 1
		_retrying = false
		_reset_lane()


func _finish() -> void:
	if _closing:
		return
	_closing = true
	_sling.cancel()
	finished.emit()


func _exit_tree() -> void:
	_lane.clear()
