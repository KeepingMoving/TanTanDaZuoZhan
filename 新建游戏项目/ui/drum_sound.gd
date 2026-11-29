extends Node
## Small, reusable PCM samples keep tap-to-sound latency independent of the filesystem.

const MIX_RATE := 22050
var _drum: AudioStreamPlayer
var _launch: AudioStreamPlayer

func _ready() -> void:
	_drum = _make_player(_make_sample(0.25, true), -7.0)
	_launch = _make_player(_make_sample(0.13, false), -12.0)

func hit(combo: int) -> void:
	_drum.pitch_scale = 1.0 + 0.045 * mini(maxi(combo - 1, 0), 7)
	_drum.play()

func launch() -> void:
	_launch.pitch_scale = 1.0
	_launch.play()

func full_charge() -> void:
	_launch.pitch_scale = 1.55
	_launch.play()

func _make_player(sample: AudioStreamWAV, volume: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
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
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = MIX_RATE
	sample.data = bytes
	return sample
