extends Node
## Each impact take has its own voice so one strike can ring under the next.

const MIX_RATE := 22050
const DRUM_TAKES := [
	preload("res://audio/sfx/drum_hit_01.wav"),
	preload("res://audio/sfx/drum_hit_02.wav"),
	preload("res://audio/sfx/drum_hit_03.wav"),
]
const BUMP_TAKES := [
	preload("res://audio/sfx/ball_bump_01.wav"),
	preload("res://audio/sfx/ball_bump_02.wav"),
	preload("res://audio/sfx/ball_bump_03.wav"),
]
const GROW := preload("res://audio/sfx/pickup_grow_01.wav")
const SPEED := preload("res://audio/sfx/pickup_speed_01.wav")

var _drums: Array[AudioStreamPlayer] = []
var _rivals: Array[AudioStreamPlayer] = []
var _bumps: Array[AudioStreamPlayer] = []
var _drum_take := 0
var _rival_take := 0
var _bump_take := 0
var _launch: AudioStreamPlayer
var _grow: AudioStreamPlayer
var _speed: AudioStreamPlayer
var _capture: AudioStreamPlayer
const FOREGROUND_SPACING_MS := 42
var _next_front_ms := 0
var _next_rival_ms := 0
var _next_bump_ms := 0
var _queued: Array[Vector2i] = []
enum Cue { DRUM, GROWTH, SPEED_UP }

func _ready() -> void:
	for take: AudioStreamWAV in DRUM_TAKES:
		_drums.append(_make_player(take, -2.0))
		_rivals.append(_make_player(take, -15.0))
	for take: AudioStreamWAV in BUMP_TAKES:
		_bumps.append(_make_player(take, -4.0))
	_launch = _make_player(_launch_sweep(), -12.0)
	_launch.max_polyphony = 4
	_grow = _make_player(GROW, -2.0)
	_speed = _make_player(SPEED, -2.0)
	_capture = _make_player(_chime([440.0, 554.4, 740.0]), -13.0)
	set_process(false)

func hit(combo: int) -> void:
	_foreground(Vector2i(Cue.DRUM, combo))

func _foreground(cue: Vector2i) -> void:
	if _queued.is_empty() and Time.get_ticks_msec() >= _next_front_ms:
		_play_front(cue)
		return
	# One network snapshot can carry several events. Give each attack an audible
	# place in time; after a stall, keep the latest drum and both pickup types.
	if cue.x != Cue.DRUM and _queued.has(cue):
		return
	if _queued.size() >= 3:
		for i in range(_queued.size() - 1, -1, -1):
			if _queued[i].x == Cue.DRUM:
				_queued.remove_at(i)
				break
	_queued.append(cue)
	set_process(true)

func _process(_delta: float) -> void:
	if not _queued.is_empty() and Time.get_ticks_msec() >= _next_front_ms:
		_play_front(_queued.pop_front())
	set_process(not _queued.is_empty())

func _play_front(cue: Vector2i) -> void:
	_next_front_ms = Time.get_ticks_msec() + FOREGROUND_SPACING_MS
	match cue.x:
		Cue.DRUM:
			var drum := _drums[_drum_take]
			_drum_take = (_drum_take + 1) % _drums.size()
			drum.pitch_scale = 1.0 + 0.014 * clampi(cue.y - 1, 0, 7)
			drum.play()
		Cue.GROWTH: _grow.play()
		Cue.SPEED_UP: _speed.play()

func rival_hit(combo: int, proximity: float) -> void:
	var now := Time.get_ticks_msec()
	if now < _next_rival_ms:
		return
	_next_rival_ms = now + 85
	var rival := _rivals[_rival_take]
	_rival_take = (_rival_take + 1) % _rivals.size()
	rival.volume_db = lerpf(-26.0, -16.0, clampf(proximity, 0.0, 1.0))
	rival.pitch_scale = 0.94 + 0.01 * clampi(combo - 1, 0, 6)
	rival.play()

func ball_bump(closing_speed: float) -> void:
	var now := Time.get_ticks_msec()
	if now < _next_bump_ms:
		return
	_next_bump_ms = now + 50
	var bump := _bumps[_bump_take]
	_bump_take = (_bump_take + 1) % _bumps.size()
	var force := clampf(closing_speed / 760.0, 0.0, 1.0)
	bump.volume_db = lerpf(-15.0, -3.0, force)
	bump.pitch_scale = lerpf(1.06, 0.92, force)
	bump.play()

func launch() -> void:
	_launch.pitch_scale = 1.0
	_launch.play()

func full_charge() -> void:
	_launch.pitch_scale = 1.55
	_launch.play()

func pickup(kind: StringName) -> void:
	match kind:
		&"grow": _foreground(Vector2i(Cue.GROWTH, 0))
		&"speed": _foreground(Vector2i(Cue.SPEED_UP, 0))

func paint_capture() -> void:
	_capture.play()

func _chime(notes: Array[float]) -> AudioStreamWAV:
	var note_length := 0.085
	var frames := roundi(notes.size() * note_length * MIX_RATE)
	var bytes := PackedByteArray()
	bytes.resize(frames * 2)
	for index in frames:
		var t := float(index) / MIX_RATE
		var note_time := fmod(t, note_length)
		var hz := notes[floori(t / note_length)]
		var wave := sin(TAU * hz * note_time) * sin(PI * note_time / note_length)
		bytes.encode_s16(index * 2, roundi(23500.0 * wave))
	return _wav(bytes)

func _make_player(sample: AudioStreamWAV, volume: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	# Headless clients with no audio output do not need a mixer voice.
	if AudioServer.get_driver_name() != "Dummy" or not Engine.get_write_movie_path().is_empty():
		player.stream = sample
	player.volume_db = volume
	player.max_polyphony = 1
	add_child(player)
	return player

func _launch_sweep() -> AudioStreamWAV:
	var length := 0.13
	var frames := int(length * MIX_RATE)
	var bytes := PackedByteArray()
	bytes.resize(frames * 2)
	var phase := 0.0
	for index in range(frames):
		var t := float(index) / MIX_RATE
		phase += TAU * (260.0 + 900.0 * t / length) / MIX_RATE
		var amplitude := sin(phase) * sin(PI * t / length) * exp(-t * 25.0) * 0.75
		bytes.encode_s16(index * 2, int(amplitude * 32000.0))
	return _wav(bytes)

func _wav(bytes: PackedByteArray) -> AudioStreamWAV:
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = MIX_RATE
	sample.data = bytes
	return sample
