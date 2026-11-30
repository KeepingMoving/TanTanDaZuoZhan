extends RefCounted
const Board := preload("res://modes/paint/paint_board.gd")
const Bot := preload("res://modes/paint/paint_bot.gd")
const Settings := preload("res://modes/paint/paint_settings.tres")
const PALETTE := ["#dd6050", "#247bb2", "#e3a021", "#7955b2", "#389660", "#d05491", "#169f9c",
		"#927348", "#635ea5", "#a1b32c", "#ad4748", "#38879c", "#625542", "#4c7f4d", "#e68865",
		"#558cc5", "#b58ba8", "#88ae83", "#af8327", "#995f93"]

var board: Board
var colors := PackedColorArray()
var award := 1
var _config: Resource
var _seats: int
var _closed := false
var _withdrawn := PackedByteArray()

func _init(config: Resource, seat_count: int) -> void:
	_config = config
	_seats = seat_count
	_withdrawn.resize(seat_count)

func start(court: Object, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	colors.resize(_seats)
	for id in _seats:
		colors[id] = Color(PALETTE[id % PALETTE.size()])
	for id in range(_seats - 1, 0, -1):
		var other := rng.randi_range(0, id)
		var stored := colors[id]
		colors[id] = colors[other]
		colors[other] = stored
	var outline: PackedVector2Array = PackedVector2Array() if court.geometry.rectangular else court.outline
	board = Board.new(court.court_size, Settings.cell_size, _seats, outline)
	_closed = false
	award = 1
	_withdrawn.fill(0)
	court.start_transient_drums(seed_value)
	court.set_seat_colors(colors)
	if not court.motion_segment.is_connected(_on_segment):
		court.motion_segment.connect(_on_segment)

func before_step(_court: Object, _delta: float, _elapsed: float, left: float) -> void:
	award = 2 if left <= float(_config.ice_seconds) else 1
	_closed = left <= 0.0

func after_step(_court: Object, _delta: float, _elapsed: float, _left: float) -> void:
	pass

func _on_segment(seat: int, origin: Vector2, destination: Vector2, radius: float) -> void:
	if can_play(seat):
		board.stroke(seat, origin, destination, radius, award)

func can_play(seat: int) -> bool:
	return not _closed and seat >= 0 and seat < _seats and not _withdrawn[seat]

func withdraw_seat(seat: int) -> void:
	if seat >= 0 and seat < _seats:
		_withdrawn[seat] = 1

func finished() -> bool:
	return _closed

func standings() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for seat in _seats:
		rows.append({"seat": seat, "name": "选手 %d" % (seat + 1), "rank": 0,
				"score": board.scores[seat], "best_combo": 0, "held": board.held[seat],
				"loops": board.loops[seat], "color": colors[seat]})
	rows.sort_custom(func(a, b): return a.seat < b.seat if a.score == b.score else a.score > b.score)
	for i in rows.size():
		rows[i].rank = i + 1 if i == 0 or rows[i].score != rows[i - 1].score else rows[i - 1].rank
	return rows

func snapshot(full: bool = true) -> Dictionary:
	return board.snapshot(full, colors)

func make_bot(seat: int, difficulty: int, seed_value: int, tuning: Resource) -> RefCounted:
	var bot := Bot.new()
	bot.mode = self
	bot.configure(seat, difficulty, seed_value, tuning)
	return bot
