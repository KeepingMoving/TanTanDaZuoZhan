extends Control
## 处理训练输入和目标状态；角色、镜头及物理碰撞都来自正在玩的主场景。
signal finished
signal step_learned(completed_steps: int)

const Court := preload("res://arena/drum_court.gd")
const Match := preload("res://network/hosted_drum_match.gd")
const Lane := preload("res://tutorial/lesson_lane.gd")
const LessonStyle := preload("res://tutorial/lesson_style.gd")
const Sling := preload("res://input/sling_input.gd")
const Tuning := preload("res://modes/drum/drum_tuning.gd")
const Sound := preload("res://ui/drum_sound.gd")
const Marks := preload("res://tutorial/lesson_marks.gd")
const Overlay := preload("res://tutorial/coach_overlay.gd")
const REBOUND_POWER := {&"combo": 0.75, &"score_chain": 0.98}

enum Phase { AIM, FLIGHT, HIT }
@export var style: LessonStyle = preload("res://tutorial/lesson_style.tres")
var lesson_mode: StringName = &"basic"
var step_index := 0
var phase := Phase.AIM
var _court: Court
var _camera: Camera2D
var _tuning: Tuning
var _outfit: Dictionary
var _sling := Sling.new()
var _sound := Sound.new()
var _marks := Marks.new()
var _overlay := Overlay.new()
var _lane := Lane.new()
var _elapsed := 0.0
var _closing := false
var _backgrounded := false
var _charge_sounded := false
var _earned_warmup := false

func configure(mode: StringName, completed_steps: int, court: Court, camera: Camera2D, tuning: Tuning,
		player_name: String, outfit: Dictionary) -> void:
	lesson_mode = mode if Lane.STEPS.has(mode) else &"basic"
	step_index = clampi(completed_steps, 0, step_count() - 1)
	_court = court
	_camera = camera
	_tuning = tuning.duplicate()
	_tuning.ready_seconds = 0
	_lane.player_name = player_name
	_outfit = outfit

func goal_point() -> Vector2:
	return _lane.target

func step_count() -> int:
	return Lane.STEPS[lesson_mode].size()

func take_warmup() -> Match:
	return _lane.take_match_for_play() if _earned_warmup else null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_lane.bind(_court, _tuning)
	_lane.achieved.connect(_hit)
	_lane.rebound_scored.connect(_rebound_scored)
	_lane.collected.connect(_sound.pickup)
	_lane.bumped.connect(_sound.ball_bump)
	_marks.style = style
	_marks.mode = lesson_mode
	_marks.z_index = 2
	_court.add_child(_marks)
	add_child(_sound)
	add_child(_sling)
	_sling.configure(_tuning)
	_sling.aim_changed.connect(_aim)
	_sling.released.connect(_release)
	_overlay.style = style
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.skip_requested.connect(_finish)
	_open_objective()
	_court.set_seat_outfit(0, _outfit.skin, _outfit.trail, _outfit.impact)
	resized.connect(_frame_arena)
	get_window().size_changed.connect(_frame_arena)
	_frame_arena()

func _open_objective() -> void:
	_lane.prepare(lesson_mode, step_index)
	_overlay.set_stage(lesson_mode, Lane.COPY[_lane.step][0])
	_show_target(false)

func _show_target(assisted: bool) -> void:
	phase = Phase.AIM
	_elapsed = 0
	_charge_sounded = false
	_marks.objective = _lane.step
	_align_guide()
	if _lane.step == &"finale":
		_marks.goal_radius = _court.drum_radius + maxf(8, style.target_halo - _tuning.drum_radius)
	else:
		_marks.goal_radius = style.target_halo if _lane.step in [&"shot", &"combo", &"charge", &"score_chain"] else style.target_halo * 0.76
	_marks.assisted = assisted
	_marks.show_demo()
	_overlay.set_hint(_idle_hint())

func _align_guide() -> void:
	_marks.position = _court.ball_position
	_marks.target = _lane.target - _marks.position

func _idle_hint() -> String:
	return _lane.idle_hint(_marks.assisted)

func _frame_arena() -> void:
	if size.x <= 0 or size.y <= 0:
		return
	_sling.cancel()
	# 以正式地图中心为取景基准。横屏同时看见队友跑位，窄窗保留中央目标的操作空间。
	var extent := Vector2(1160, 675)
	var zoom := minf(size.x / extent.x, size.y / extent.y)
	if size.x < size.y:
		zoom = size.x / 795.0
	_camera.zoom = Vector2.ONE * zoom
	_camera.position = _lane.camera_center
	_camera.force_update_scroll()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and is_visible_in_tree() and not _closing:
		get_viewport().set_input_as_handled()
		_finish()

func _gui_input(event: InputEvent) -> void:
	if phase == Phase.AIM and not _closing and not _backgrounded:
		_sling.handle_event(event, size, true)

func _aim(direction: Vector2, power: float, charge: float) -> void:
	_court.set_aim(direction, power, charge)
	if phase != Phase.AIM:
		return
	_marks.dragging = _sling.is_dragging()
	var heading := _court.ball_position.direction_to(goal_point())
	if is_zero_approx(power):
		_charge_sounded = false
		_overlay.set_hint(_idle_hint())
	elif direction.dot(heading) < 0.88:
		_overlay.set_hint("让箭头指向光环")
	elif _lane.step == &"charge":
		if is_equal_approx(charge, 1.0):
			_overlay.set_hint("蓄满了，松手！")
			if not _charge_sounded:
				_sound.full_charge()
				_charge_sounded = true
		elif is_equal_approx(power, 1.0):
			_overlay.set_hint("按住，等亮环蓄满")
		else:
			_charge_sounded = false
			_overlay.set_hint("再拉远，把箭头拉满")
	elif power < float(REBOUND_POWER.get(_lane.step, 0.4)):
		_overlay.set_hint("方向对了，再拉远一点")
	else:
		_overlay.set_hint("松手！")

func _release(direction: Vector2, power: float, charge: float) -> void:
	if phase != Phase.AIM or not _lane.launch(direction, power, charge):
		return
	phase = Phase.FLIGHT
	_elapsed = 0
	_marks.show_flight()
	_sound.launch()

func _physics_process(delta: float) -> void:
	if _closing or _backgrounded:
		return
	_elapsed += delta
	match phase:
		Phase.AIM:
			_lane.idle_step(delta)
			_align_guide()
			_sling.advance(delta)
			if not _marks.assisted and _elapsed >= style.help_delay:
				_marks.assisted = true
				if not _marks.dragging:
					_overlay.set_hint(_idle_hint())
		Phase.FLIGHT:
			var safe := _lane.advance(delta)
			# 推出陪练时动量已传给对手，等它真正越线。
			var stopped := _court.ball_velocity.is_zero_approx() and _lane.step != &"rival"
			if phase == Phase.FLIGHT and (not safe or _elapsed >= style.retry_seconds or stopped):
				_lane.retry()
				_show_target(true)
		Phase.HIT:
			_lane.celebrate(delta)
			var reading_time := style.celebration_seconds * 1.6 if _lane.step in [&"score_chain", &"finale"] else style.celebration_seconds
			if _elapsed >= reading_time:
				if step_index + 1 < step_count():
					step_index += 1
					_open_objective()
				else:
					_earned_warmup = lesson_mode == &"basic"
					_finish()

func _rebound_scored(rebound_target: Vector2, combo: int, points: int) -> void:
	_sound.hit(combo)
	if _lane.step == &"score_chain":
		_overlay.set_hint("%d连击，这拍加%d分" % [combo, points])
	else:
		_overlay.set_hint("第一拍！等小球反弹")
	_marks.target = rebound_target - _marks.position

func _hit() -> void:
	if phase != Phase.FLIGHT:
		return
	phase = Phase.HIT
	_elapsed = 0
	_marks.show_hit()
	match _lane.step:
		&"loop", &"retreat", &"rival": _sound.paint_capture()
		&"grow": pass # 拾取事件已播放宝石音效。
		&"combo", &"score_chain": _sound.hit(_lane.match_state.rules.combo)
		_: _sound.hit(1)
	_overlay.celebrate(_lane.success_hint())
	step_learned.emit(step_index + 1)

func _finish() -> void:
	if _closing:
		return
	_closing = true
	_sling.cancel()
	finished.emit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_backgrounded = true
		if is_instance_valid(_sling):
			_sling.cancel()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		_backgrounded = false

func _exit_tree() -> void:
	_lane.clear()
	if is_instance_valid(_marks):
		_marks.queue_free()
