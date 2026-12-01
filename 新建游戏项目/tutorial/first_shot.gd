extends Control
## 正式比赛的旁观者。只读自己的权威席位和正在显示的球场，不接管镜头或发射。
const Court := preload("res://arena/drum_court.gd")
const Account := preload("res://profile/client_account.gd")
const Marks := preload("res://tutorial/lesson_marks.gd")
const Overlay := preload("res://tutorial/coach_overlay.gd")
const LessonStyle := preload("res://tutorial/lesson_style.gd")

enum Phase { IDLE, BASIC, RULE, WIN }
const COPY := {
	"drum": ["撞鼓得分，一发连击分更高", "时间到，总分最高获胜"],
	"paint": ["滚动染色，接回墨迹围地", "时间到，持地分最高获胜"],
	"escape": ["向圈内弹，出圈会掉一条命", "活到最后，或结算时剩命最多"],
}

@export var style: LessonStyle = preload("res://tutorial/lesson_style.tres")
var phase := Phase.IDLE
var hud_blocks: Callable
var _mode := ""
var _seat := 0
var _court: Court
var _account: Account
var _marks := Marks.new()
var _overlay := Overlay.new()
var _playing := false
var _paused := false
var _elapsed := 0.0
var _launches := -1
var _score := -1
var _rule_observed := false
var _ring_center := Vector2.ZERO

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.style = style
	add_child(_marks)
	_overlay.style = style
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.skip_requested.connect(_skip)
	stop()

func begin(mode: String, seat: int, court: Court, account: Account) -> void:
	stop()
	if not COPY.has(mode) or seat < 0 or seat >= court.seat_count():
		return
	_mode = mode
	_seat = seat
	_court = court
	_account = account
	_ring_center = court.court_size * 0.5
	if account.needs_basic_lesson():
		_enter(Phase.BASIC)
	elif account.needs_mode_lesson(mode):
		_enter(Phase.RULE)

func observe(frame: Dictionary) -> void:
	if phase == Phase.IDLE or frame.get("mode", _mode) != _mode:
		return
	if frame.get("finished", false):
		stop()
		return
	var seats: Array = frame.get("seats", [])
	if _seat >= seats.size():
		return
	var mine: Dictionary = seats[_seat]
	var launches := int(mine.get("launches", 0))
	var score := int(mine.get("score", 0))
	var shot := _launches >= 0 and launches > _launches
	var scored := _score >= 0 and score > _score and launches > 0
	_launches = launches
	_score = score
	var ring: Dictionary = frame.get("mode_state", {})
	if _mode == "escape":
		_ring_center = ring.get("center", _ring_center)
		if ring.has("lives") and ring.lives[_seat] <= 0:
			stop()
			return
	if int(frame.get("ready", 0)) > 0:
		return
	if not _playing:
		_playing = true
		_refresh_visibility()
	if phase == Phase.BASIC and launches > 0:
		_account.finish_basic_lesson()
		if not _account.needs_mode_lesson(_mode):
			stop()
			return
		_enter(Phase.RULE)
		_marks.confirm_shot()
	if phase == Phase.RULE and not _paused:
		if _mode == "escape":
			var distance := Vector2(mine.pos).distance_to(_ring_center)
			_rule_observed = _rule_observed or (shot and distance < float(ring.get("radius", 0.0)))
		else:
			_rule_observed = _rule_observed or scored

func aim(power: float) -> void:
	if phase not in [Phase.BASIC, Phase.RULE] or not visible:
		return
	_marks.dragging = power > 0.0
	if phase == Phase.BASIC:
		_overlay.set_hint("松手，球会朝箭头弹出" if _marks.dragging else _basic_hint())

func blocks_input(point: Vector2) -> bool:
	return is_visible_in_tree() and _overlay.skip_contains(point)

func set_paused(value: bool) -> void:
	_paused = value
	_refresh_visibility()

func stop() -> void:
	phase = Phase.IDLE
	_playing = false
	_paused = false
	_launches = -1
	_score = -1
	_rule_observed = false
	_court = null
	_account = null
	_refresh_visibility()

func _refresh_visibility() -> void:
	visible = phase != Phase.IDLE and _playing and not _paused
	set_process(visible)
	_marks.set_process(visible and phase != Phase.WIN)

func _enter(next: Phase) -> void:
	phase = next
	_elapsed = 0
	_marks.assisted = false
	_marks.mode = &"basic" if next == Phase.BASIC else StringName(_mode)
	_marks.visible = next != Phase.WIN
	_marks.show_demo()
	_marks.demonstrate_pull = next == Phase.BASIC
	match next:
		Phase.BASIC:
			_overlay.set_stage(&"basic", _basic_hint())
		Phase.RULE:
			_overlay.set_stage(StringName(_mode), COPY[_mode][0])
		Phase.WIN:
			_overlay.set_stage(StringName(_mode), COPY[_mode][1])
	_refresh_visibility()
	if visible:
		_align_guide()

func _basic_hint() -> String:
	return "按住空白处，向箭头反方向拖" if _marks.assisted else "反向拖动，松手弹射"

func _skip() -> void:
	if phase != Phase.IDLE:
		_account.finish_basic_lesson()
		_account.finish_mode_lesson(_mode)
		stop()

func _process(delta: float) -> void:
	if not is_visible_in_tree() or phase == Phase.IDLE:
		return
	# 恢复后台标签页的第一帧可能跨过几秒，提示只累计可阅读的画面时间。
	_elapsed += minf(delta, 0.1)
	match phase:
		Phase.BASIC:
			if not _marks.assisted and _elapsed >= style.help_delay:
				_marks.assisted = true
				if not _marks.dragging:
					_overlay.set_hint(_basic_hint())
		Phase.RULE:
			if (_rule_observed and _elapsed >= style.minimum_rule_seconds) or _elapsed >= style.rule_seconds:
				_enter(Phase.WIN)
		Phase.WIN:
			if _elapsed >= style.victory_seconds:
				_account.finish_mode_lesson(_mode)
				stop()
	if phase in [Phase.BASIC, Phase.RULE]:
		_align_guide()

func _align_guide() -> void:
	if not _marks.visible or not is_instance_valid(_court):
		return
	var origin := _court.position_of(_seat)
	var goal := origin
	var radius := _court.radius_of(_seat)
	if _mode == "drum" and not _court.drum_positions.is_empty():
		goal = _court.drum_positions[0]
		for drum in _court.drum_positions:
			if origin.distance_squared_to(drum) < origin.distance_squared_to(goal):
				goal = drum
		radius = _court.drum_radius
	elif _mode == "escape":
		goal = _ring_center
	elif phase == Phase.BASIC:
		# 涂色随走随染，只需要一个位于真实场地内的起步方向。
		var direction := origin.direction_to(_court.court_size * 0.5)
		if direction.is_zero_approx():
			direction = Vector2.RIGHT
		goal = origin + direction * 100.0
	if phase == Phase.BASIC and goal.distance_squared_to(origin) < 1.0:
		goal = origin + Vector2.RIGHT * 80.0
	# 两次画布变换把场上世界坐标投到 HUD，缩放、转屏或非零席位都能跟随。
	var projection := get_global_transform_with_canvas().affine_inverse() * _court.get_global_transform_with_canvas()
	var from := projection * origin
	var destination := projection * goal
	var unit := _overlay.guide_unit()
	_marks.position = from
	_marks.scale = Vector2.ONE * unit
	_marks.goal_radius = clampf(radius * projection.x.length() / unit + 4, 12.0, 120.0)
	var limits := _overlay.guide_bounds().grow(-12 * unit)
	_marks.set_destination((destination - from) / unit, Rect2((limits.position - from) / unit, limits.size / unit), hud_blocks)
