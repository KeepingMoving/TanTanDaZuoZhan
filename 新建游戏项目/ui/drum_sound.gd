extends Node
## Small, reusable PCM samples keep tap-to-sound latency independent of the filesystem.

const MIX_RATE := 22050
var _drum: AudioStreamPlayer
var _rival: AudioStreamPlayer
var _launch: AudioStreamPlayer
var _pickup: AudioStreamPlayer
var _capture: AudioStreamPlayer

func _ready() -> void:
	_drum = _make_player(_make_sample(0.25, true), -7.0)
	_rival = _make_player(_drum.stream as AudioStreamWAV, -19.0)
	_rival.max_polyphony = 2
	_launch = _make_player(_make_sample(0.13, false), -12.0)
	_pickup = _make_player(_chime([590.0, 885.0]), -12.0)
	_capture = _make_player(_chime([440.0, 554.4, 740.0]), -13.0)
	_capture.max_polyphony = 1

func hit(combo: int) -> void:
	_drum.pitch_scale = 1.0 + 0.045 * mini(maxi(combo - 1, 0), 7)
	_drum.play()

func rival_hit(combo: int, proximity: float) -> void:
	_rival.volume_db = lerpf(-30.0, -16.0, clampf(proximity, 0.0, 1.0))
	_rival.pitch_scale = 0.85 + 0.03 * mini(maxi(combo - 1, 0), 6)
	_rival.play()

func launch() -> void:
	_launch.pitch_scale = 1.0
	_launch.play()

func full_charge() -> void:
	_launch.pitch_scale = 1.55
	_launch.play()

func pickup(kind: StringName) -> void:
	_pickup.pitch_scale = 0.85 if kind == &"grow" else 1.3
	_pickup.play()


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
	player.max_polyphony = 4
	add_child(player)
	return player

func _make_sample(length: float, percussion: bool) -> AudioStreamWAV:
	var frames := int(length * MIX_RATE)
	var bytes := PackedByteArray()
	bytes.resize(frames * 2)
	var phase := 0.0
	for index in range(frames):
		var t := float(index) / MIX_RATE
		var amplitude: float
		if percussion:
			phase += TAU * (128.0 + 110.0 * exp(-t * 48.0)) / MIX_RATE
			amplitude = sin(phase) * exp(-t * 21.0) * 0.7
			amplitude += sin(phase * 2.8) * exp(-t * 42.0) * 0.19
		else:
			phase += TAU * (260.0 + 900.0 * t / length) / MIX_RATE
			amplitude = sin(phase) * sin(PI * t / length) * exp(-t * 25.0) * 0.75
		bytes.encode_s16(index * 2, int(amplitude * 32000.0))
	return _wav(bytes)

func _wav(bytes: PackedByteArray) -> AudioStreamWAV:
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = MIX_RATE
	sample.data = bytes
	return sample
