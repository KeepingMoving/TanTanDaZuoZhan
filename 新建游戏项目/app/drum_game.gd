extends Node2D

const Tuning := preload("res://modes/drum/drum_tuning.gd")
const DrumRound := preload("res://modes/drum/drum_round.gd")
const DrumCourt := preload("res://arena/drum_court.gd")
const SlingInput := preload("res://input/sling_input.gd")
const DrumHud := preload("res://ui/drum_hud.gd")

enum Screen { INTRO, PLAY, RESULT }

@export var tuning: Tuning
@onready var court: DrumCourt = $Court
@onready var sling: SlingInput = $Sling
@onready var hud: DrumHud = $HUD
@onready var camera: Camera2D = $Camera

var screen := Screen.INTRO
var round_state: DrumRound
var suspended := false
var charge_complete := false


func _ready() -> void:
	court.configure(tuning)
	sling.configure(tuning)
	sling.released.connect(_on_release)
	sling.aim_changed.connect(_on_aim_changed)
	court.drum_hit.connect(_on_drum_hit)
	court.effects_changed.connect(hud.update_items)
	court.item_collected.connect(hud.show_pickup)
	hud.start_requested.connect(start_round)
	hud.restart_requested.connect(start_round)
	get_viewport().size_changed.connect(_on_viewport_resized)
	_frame_court(0.0, true)
	hud.show_intro(tuning.round_seconds, tuning.ice_seconds, tuning.ice_multiplier)


func start_round() -> void:
	if screen == Screen.PLAY:
		return
	sling.cancel()
	round_state = DrumRound.new(tuning, Engine.physics_ticks_per_second)
	court.reset_court()
	if round_state.is_ice():
		court.set_ice(true)
	_frame_court(0.0, true)
	screen = Screen.PLAY
	hud.show_play()
	_update_status()


func _physics_process(delta: float) -> void:
	if screen != Screen.PLAY or suspended:
		return
	var was_ice := round_state.is_ice()
	var old_seconds := round_state.seconds_left()
	round_state.advance_tick()
	if round_state.finished():
		screen = Screen.RESULT
		sling.cancel()
		_update_status()
		hud.show_result(round_state.score, round_state.best_combo)
		return
	if was_ice != round_state.is_ice():
		court.set_ice(round_state.is_ice())
	sling.advance(delta)
	court.step(delta)
	if round_state.has_launched and round_state.tick <= round_state.next_launch_tick:
		var duration := maxf(1.0, ceili(tuning.cooldown_seconds * Engine.physics_ticks_per_second))
		court.show_cooldown((round_state.next_launch_tick - round_state.tick) / duration)
	_frame_court(delta, false)
	if old_seconds != round_state.seconds_left() or was_ice != round_state.is_ice():
		_update_status()


func _on_viewport_resized() -> void:
	# The gesture anchor belongs to the old screen coordinates.
	sling.cancel()
	_frame_court(0.0, true)


func _frame_court(delta: float, snap: bool) -> void:
	var view_size := get_viewport_rect().size
	if view_size.x <= 0.0 or view_size.y <= 0.0:
		return
	var speed_ratio := clampf(court.ball_velocity.length() / tuning.max_speed, 0.0, 1.0)
	# Allow some space outside the rail so balls near the edges stay clear of the HUD.
	var margin := Vector2(70, 110)
	var extent := court.court_size + margin * 2.0
	var min_zoom := maxf(view_size.x / extent.x, view_size.y / extent.y)
	var zoom_factor := maxf(min_zoom, lerpf(1.0, 0.88, speed_ratio))
	camera.zoom = camera.zoom.lerp(Vector2.ONE * zoom_factor, 1.0 if snap else 1.0 - exp(-4.0 * delta))
	var half_view := view_size / (2.0 * camera.zoom)
	var near_limit := half_view - margin
	var far_limit := court.court_size - near_limit
	var center := court.court_size * 0.5
	var target := court.ball_position.clamp(near_limit.min(center), far_limit.max(center))
	camera.position = camera.position.lerp(target, 1.0 if snap else 1.0 - exp(-8.0 * delta))


func _input(event: InputEvent) -> void:
	if screen != Screen.PLAY or suspended:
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
	if screen != Screen.PLAY or suspended or direction.is_zero_approx() or power <= 0.0:
		return
	if not round_state.begin_launch():
		return
	var speed := tuning.max_speed * clampf(power, 0.0, 1.0)
	speed *= 1.0 + tuning.charge_bonus * clampf(charge, 0.0, 1.0)
	court.launch(direction.normalized(), speed)
	hud.play_launch()
	_update_status()


func _on_aim_changed(direction: Vector2, power: float, charge: float) -> void:
	court.set_aim(direction, power, charge)
	var full := is_equal_approx(charge, 1.0)
	if full and not charge_complete:
		hud.play_full_charge()
	charge_complete = full


func _on_drum_hit(drum_index: int) -> void:
	if screen != Screen.PLAY:
		return
	var points := round_state.record_hit()
	if points > 0:
		court.show_hit(drum_index, round_state.combo, points)
		hud.hit_feedback(round_state.combo, points)
		_update_status()


func _update_status() -> void:
	hud.update_status(round_state.seconds_left(), round_state.score, round_state.combo,
			round_state.best_combo, round_state.is_ice())
