extends Node
## Client score. Keep each room or menu on its current song, and draw all three songs per set.

signal track_started(group_name: String, index: int)

const TRACK_PATH := "res://audio/music/%s_%d.ogg"
const LOBBY_GAIN_DB := -4.0
const MATCH_GAIN_DB := -13.0
const CROSSFADE := 0.45

var group := ""
var track_index := 0
var audio_output_enabled := not (not OS.has_feature("web") and DisplayServer.get_name() == "headless"
		and AudioServer.get_driver_name() == "Dummy" and Engine.get_write_movie_path().is_empty())
var _waiting_for_gesture := OS.has_feature("web")
var _random := RandomNumberGenerator.new()
var _remaining := {}
var _last := {}
var _deck_a := AudioStreamPlayer.new()
var _deck_b := AudioStreamPlayer.new()
var _active: AudioStreamPlayer
var _fade: Tween
var _browser: JavaScriptObject
var _web_event: JavaScriptObject
var _web_request: HTTPRequest
var _web_fallback := false
var _revision := 0


func _ready() -> void:
	_deck_a.name = "DeckA"
	_deck_b.name = "DeckB"
	for deck: AudioStreamPlayer in [_deck_a, _deck_b]:
		deck.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		add_child(deck)
		deck.finished.connect(_on_finished.bind(deck))
	if OS.has_feature("web"):
		_browser = JavaScriptBridge.get_interface("tantanMusic")
		_web_event = JavaScriptBridge.create_callback(_on_browser_event)
		_web_fallback = _browser == null
		_web_request = HTTPRequest.new()
		_web_request.timeout = 12
		add_child(_web_request)
		_web_request.request_completed.connect(_web_downloaded)
	set_process_input(_waiting_for_gesture)


func _exit_tree() -> void:
	if _browser != null:
		_browser.clear()
	if _fade:
		_fade.kill()
	for deck: AudioStreamPlayer in [_deck_a, _deck_b]:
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
	var opening := group != "lobby" and not _last.has(group)
	var index := 0 if opening else _random.randi_range(0, choices.size() - 1)
	var selected: int = choices.pop_at(index)
	if previous != 0:
		choices.append(previous)
	_remaining[group] = choices
	_last[group] = selected
	return selected


func _play_next() -> void:
	_revision += 1
	track_index = _draw_track()
	if not audio_output_enabled:
		return
	if OS.has_feature("web"):
		_request_web_track()
	else:
		var cue := load(TRACK_PATH % [group, track_index]) as AudioStreamOggVorbis
		if cue != null:
			_play_deck(cue)


func _request_web_track() -> void:
	var file := (TRACK_PATH % [group, track_index]).get_file()
	if not _web_fallback:
		_browser.play(file, _gain(), CROSSFADE, _web_event)
		return
	_web_request.cancel_request()
	var location: String = JavaScriptBridge.get_interface("window").location.href
	var url: JavaScriptObject = JavaScriptBridge.create_object("URL", "music/" + file, location)
	if _web_request.request(url.href) != OK:
		_retry_web(_revision)


func _on_browser_event(args: Array) -> void:
	match str(args[0]):
		"ended": _play_next()
		"started": track_started.emit(group, track_index)
		"fallback":
			# Older browsers can lack a Vorbis decoder. Godot reads the same file
			# as a stream in that case, without registering the entire track as PCM.
			_browser.clear()
			_web_fallback = true
			_request_web_track()
		"retry": _retry_web(_revision)


func _retry_web(revision: int) -> void:
	await get_tree().create_timer(6.0).timeout
	if revision == _revision and is_inside_tree():
		_request_web_track()


func _web_downloaded(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		var cue := AudioStreamOggVorbis.load_from_buffer(body)
		if cue != null:
			_play_deck(cue)
			return
	_retry_web(_revision)


func _gain() -> float:
	return db_to_linear(LOBBY_GAIN_DB if group == "lobby" else MATCH_GAIN_DB)


func _play_deck(cue: AudioStreamOggVorbis) -> void:
	if _fade:
		_fade.kill()
	var outgoing := _deck_a
	if _deck_b.playing and (not _deck_a.playing or _deck_b.volume_linear > _deck_a.volume_linear):
		outgoing = _deck_b
	_active = _deck_b if outgoing == _deck_a else _deck_a
	_active.stream = cue
	var gain := _gain()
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
	track_started.emit(group, track_index)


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
