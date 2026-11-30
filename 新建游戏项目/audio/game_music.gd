extends Node
## Client score. Keep each room or menu on its current song, and draw all three songs per set.

signal track_started(group_name: String, index: int)

const TRACK_PATH := "res://audio/music/%s_%d.ogg"
const LOBBY_GAIN_DB := -4.0
const MATCH_GAIN_DB := -7.0
const CROSSFADE := 0.45

var group := ""
var track_index := 0
var _waiting_for_gesture := OS.has_feature("web")
var _random := RandomNumberGenerator.new()
var _remaining := {}
var _last := {}
var _deck_a := AudioStreamPlayer.new()
var _deck_b := AudioStreamPlayer.new()
var _active: AudioStreamPlayer
var _fade: Tween
var _web_samples: Dictionary[AudioStreamPlayer, AudioStreamOggVorbis] = {}


func _ready() -> void:
	_deck_a.name = "DeckA"
	_deck_b.name = "DeckB"
	for deck: AudioStreamPlayer in [_deck_a, _deck_b]:
		if OS.has_feature("web"):
			# The browser audio thread stays on time even when a gameplay frame runs long.
			deck.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE
			_web_samples[deck] = AudioStreamOggVorbis.new()
		else:
			deck.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		add_child(deck)
		deck.finished.connect(_on_finished.bind(deck))
	set_process_input(_waiting_for_gesture)


func _exit_tree() -> void:
	for deck: AudioStreamPlayer in _web_samples:
		_release(deck)


func play_group(group_name: String, new_round := false) -> void:
	if group_name not in ["lobby", "drum", "paint", "escape"]:
		group_name = "drum"
	if group == group_name and not new_round:
		return
	group = group_name
	if not _waiting_for_gesture:
		_play_next()


func _input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and (
			event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey):
		_waiting_for_gesture = false
		set_process_input(false)
		if not group.is_empty():
			_play_next()


func _draw_track() -> int:
	var choices: Array = _remaining.get(group, [])
	var previous := 0
	if choices.is_empty():
		choices = [1, 2, 3]
		previous = _last.get(group, 0)
		choices.erase(previous)
	var selected: int = choices.pop_at(_random.randi_range(0, choices.size() - 1))
	if previous != 0:
		choices.append(previous)
	_remaining[group] = choices
	_last[group] = selected
	return selected


func _play_next() -> void:
	var index := _draw_track()
	var cue := load(TRACK_PATH % [group, index]) as AudioStreamOggVorbis
	if cue == null:
		return
	if _fade:
		_fade.kill()
	var outgoing := _deck_a
	if _deck_b.playing and (not _deck_a.playing or _deck_b.volume_linear > _deck_a.volume_linear):
		outgoing = _deck_b
	_active = _deck_b if outgoing == _deck_a else _deck_a
	if _web_samples.has(_active):
		_active.stop()
		var sample := _web_samples[_active]
		sample.packet_sequence = cue.packet_sequence
		AudioServer.register_stream_as_sample(sample)
		_active.stream = sample
	else:
		_active.stream = cue
	track_index = index
	var gain := db_to_linear(LOBBY_GAIN_DB if group == "lobby" else MATCH_GAIN_DB)
	if outgoing.playing:
		_active.volume_linear = 0.0
		_active.play()
		_fade = create_tween().set_parallel()
		_fade.tween_property(outgoing, "volume_linear", 0.0, CROSSFADE)
		_fade.tween_property(_active, "volume_linear", gain, CROSSFADE)
		_fade.chain().tween_callback(_release.bind(outgoing))
	else:
		_release(outgoing)
		_active.volume_linear = gain
		_active.play()
	track_started.emit(group, index)


func _on_finished(deck: AudioStreamPlayer) -> void:
	if deck == _active:
		_play_next()
	else:
		_release(deck)


func _release(deck: AudioStreamPlayer) -> void:
	if deck.stream == null:
		return
	deck.stop()
	deck.stream = null
	if _web_samples.has(deck):
		# Godot 4.7 exposes registration but not unregistration. Reusing the same two
		# resource IDs and replacing a retired buffer keeps browser PCM bounded.
		var silence := load("res://audio/silence.ogg") as AudioStreamOggVorbis
		var sample := _web_samples[deck]
		sample.packet_sequence = silence.packet_sequence
		AudioServer.register_stream_as_sample(sample)
