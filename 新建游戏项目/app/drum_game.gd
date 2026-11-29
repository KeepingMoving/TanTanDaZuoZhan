extends Node2D

const Tuning := preload("res://modes/drum/drum_tuning.gd")
const DrumRound := preload("res://modes/drum/drum_round.gd")
const DrumCourt := preload("res://arena/drum_court.gd")
const SlingInput := preload("res://input/sling_input.gd")
const DrumHud := preload("res://ui/drum_hud.gd")
const DrumBot := preload("res://bots/drum_bot.gd")

enum Screen { INTRO, COUNTDOWN, PLAY, RESULT }

@export var tuning: Tuning
@onready var court: DrumCourt = $Court
@onready var sling: SlingInput = $Sling
@onready var hud: DrumHud = $HUD
@onready var camera: Camera2D = $Camera

var screen := Screen.INTRO
var round_state: DrumRound
var suspended := false
var charge_complete := false
var bots: Array[DrumBot] = []
var countdown_ticks := 0
var manual_pause := false
var standings_dirty := false


func _ready() -> void:
	court.configure(tuning)
	sling.configure(tuning)
	sling.released.connect(_on_release)
	sling.aim_changed.connect(_on_aim_changed)
	court.seat_drum_hit.connect(_on_drum_hit)
	court.effects_changed.connect(hud.update_items)
	court.item_collected.connect(hud.show_pickup)
	hud.start_requested.connect(start_round)
	hud.restart_requested.connect(start_round)
	hud.setup_requested.connect(_show_setup)
	hud.pause_requested.connect(_pause_match)
	hud.resume_requested.connect(_resume_match)
	get_viewport().size_changed.connect(_on_viewport_resized)
	_frame_court(0.0, true)
	hud.show_intro(tuning.round_seconds, tuning.ice_seconds, tuning.ice_multiplier, tuning.practice_bot_count)


func start_round() -> void:
	if screen != Screen.INTRO and screen != Screen.RESULT:
		return
	sling.cancel()
	var match_seed := tuning.practice_seed if tuning.practice_seed >= 0 else randi()
	court.reset_court(match_seed, tuning.practice_bot_count)
	round_state = DrumRound.new(tuning, Engine.physics_ticks_per_second, court.seat_count())
	bots.clear()
	for seat in range(1, court.seat_count()):
		var bot := DrumBot.new()
		bot.configure(seat, hud.selected_difficulty, match_seed + 104729 * seat, tuning)
		bot.aim_changed.connect(_bot_aim.bind(seat))
		bot.released.connect(_submit_launch.bind(seat))
		bots.append(bot)
	if round_state.is_ice():
		court.set_ice(true)
	_frame_court(0.0, true)
	manual_pause = false
	countdown_ticks = tuning.ready_seconds * Engine.physics_ticks_per_second
	screen = Screen.COUNTDOWN if countdown_ticks > 0 else Screen.PLAY
	standings_dirty = false
	hud.hide_paused()
	hud.show_play()
	hud.show_countdown(tuning.ready_seconds)
	hud.update_standings(round_state.standings())
	_update_status()


func _physics_process(delta: float) -> void:
	if suspended or manual_pause:
		return
	if screen == Screen.COUNTDOWN:
		countdown_ticks -= 1
		if countdown_ticks % Engine.physics_ticks_per_second == 0:
			hud.show_countdown(ceili(float(countdown_ticks) / Engine.physics_ticks_per_second))
		if countdown_ticks == 0:
			screen = Screen.PLAY
		return
	if screen != Screen.PLAY:
		return
	var was_ice := round_state.is_ice()
	var old_seconds := round_state.seconds_left()
	round_state.advance_tick()
	if round_state.finished():
		screen = Screen.RESULT
		sling.cancel()
		_update_status()
		hud.update_standings(round_state.standings())
		hud.show_result(round_state.score, round_state.best_combo)
		return
	if was_ice != round_state.is_ice():
		court.set_ice(round_state.is_ice())
	sling.advance(delta)
	var view_size := get_viewport_rect().size
	for i in bots.size():
		var seat := i + 1
		var visible_size := view_size / _zoom_for_speed(view_size, court.velocity_of(seat).length())
		bots[i].step(delta, court, round_state.can_launch(seat), round_state.seats[seat].combo, visible_size)
	court.step(delta)
	if round_state.has_launched and round_state.tick <= round_state.next_launch_tick:
		var duration := maxf(1.0, ceili(tuning.cooldown_seconds * Engine.physics_ticks_per_second))
		court.show_cooldown((round_state.next_launch_tick - round_state.tick) / duration)
	_frame_court(delta, false)
	if old_seconds != round_state.seconds_left() or was_ice != round_state.is_ice():
		_update_status()
	# Group simultaneous and near-simultaneous hits into one small HUD update.
	if standings_dirty and round_state.tick % 6 == 0:
		hud.update_standings(round_state.standings())
		standings_dirty = false


func _pause_match() -> void:
	if screen == Screen.PLAY or screen == Screen.COUNTDOWN:
		manual_pause = true
		sling.cancel()
		hud.show_paused()


func _resume_match() -> void:
	manual_pause = false
	hud.hide_paused()


func _show_setup() -> void:
	screen = Screen.INTRO
	manual_pause = false
	sling.cancel()
	bots.clear()
	round_state = null
	court.reset_court()
	_frame_court(0.0, true)
	hud.hide_paused()
	hud.show_countdown(0)
	hud.show_intro(tuning.round_seconds, tuning.ice_seconds, tuning.ice_multiplier, tuning.practice_bot_count)


func _on_viewport_resized() -> void:
	# The gesture anchor belongs to the old screen coordinates.
	sling.cancel()
	_frame_court(0.0, true)


func _frame_court(delta: float, snap: bool) -> void:
	var view_size := get_viewport_rect().size
	if view_size.x <= 0.0 or view_size.y <= 0.0:
		return
	# Allow some space outside the rail so balls near the edges stay clear of the HUD.
	var margin := Vector2(70, 110)
	var zoom_factor := _zoom_for_speed(view_size, court.ball_velocity.length())
	camera.zoom = camera.zoom.lerp(Vector2.ONE * zoom_factor, 1.0 if snap else 1.0 - exp(-4.0 * delta))
	var half_view := view_size / (2.0 * camera.zoom)
	var near_limit := half_view - margin
	var far_limit := court.court_size - near_limit
	var center := court.court_size * 0.5
	var target := court.ball_position.clamp(near_limit.min(center), far_limit.max(center))
	camera.position = camera.position.lerp(target, 1.0 if snap else 1.0 - exp(-8.0 * delta))


func _zoom_for_speed(view_size: Vector2, speed: float) -> float:
	var extent := court.court_size + Vector2(140, 220)
	var min_zoom := maxf(view_size.x / extent.x, view_size.y / extent.y)
	var speed_ratio := clampf(speed / tuning.max_speed, 0.0, 1.0)
	return maxf(min_zoom, lerpf(1.0, 0.88, speed_ratio))


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and (screen == Screen.PLAY or screen == Screen.COUNTDOWN):
		if manual_pause:
			_resume_match()
		else:
			_pause_match()
		get_viewport().set_input_as_handled()
		return
	if screen != Screen.PLAY or suspended or manual_pause:
		return
	var point: Vector2
	if event is InputEventMouse:
		point = event.position
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		point = event.position
	else:
		return
	var can_begin := round_state.can_launch() and not hud.blocks_input(point)
	sling.handle_event(event, get_viewport_rect().size, can_begin)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		suspended = true
		if is_instance_valid(sling):
			sling.cancel()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		suspended = false


func _on_release(direction: Vector2, power: float, charge: float) -> void:
	_submit_launch(direction, power, charge, 0)


func _bot_aim(direction: Vector2, power: float, charge: float, seat: int) -> void:
	court.aim_seat(seat, direction, power, charge)


func _submit_launch(direction: Vector2, power: float, charge: float, seat: int) -> void:
	if screen != Screen.PLAY or suspended or manual_pause or direction.is_zero_approx() or power <= 0.0:
		return
	if not round_state.begin_launch(seat):
		return
	var speed := tuning.max_speed * clampf(power, 0.0, 1.0)
	speed *= 1.0 + tuning.charge_bonus * clampf(charge, 0.0, 1.0)
	court.launch_seat(seat, direction.normalized(), speed)
	if seat == 0:
		hud.play_launch()
		_update_status()


func _on_aim_changed(direction: Vector2, power: float, charge: float) -> void:
	court.set_aim(direction, power, charge)
	var full := is_equal_approx(charge, 1.0)
	if full and not charge_complete:
		hud.play_full_charge()
	charge_complete = full


func _on_drum_hit(seat: int, drum_index: int) -> void:
	if screen != Screen.PLAY:
		return
	var points := round_state.record_hit(seat)
	if points > 0:
		var combo := round_state.seats[seat].combo
		court.show_hit(drum_index, combo, points)
		standings_dirty = true
		if seat == 0:
			hud.hit_feedback(combo, points)
			_update_status()
		else:
			var distance := court.ball_position.distance_to(court.drum_positions[drum_index])
			if distance < 580.0:
				hud.other_drum_hit(combo, 1.0 - distance / 580.0)


func _update_status() -> void:
	hud.update_status(round_state.seconds_left(), round_state.score, round_state.combo,
			round_state.best_combo, round_state.is_ice())
