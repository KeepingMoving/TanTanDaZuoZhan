extends Node2D

const Tuning := preload("res://modes/drum/drum_tuning.gd")
const DrumRound := preload("res://modes/drum/drum_round.gd")
const DrumCourt := preload("res://arena/drum_court.gd")
const SlingInput := preload("res://input/sling_input.gd")
const DrumHud := preload("res://ui/drum_hud.gd")
const Match := preload("res://network/hosted_drum_match.gd")
const ModeWorld := preload("res://modes/mode_world.gd")
const NetWire := preload("res://network/drum_wire.gd")
const NetLobby := preload("res://network/net_lobby.gd")
const RemotePlay := preload("res://network/remote_drum_play.gd")
const Account := preload("res://profile/client_account.gd")
const PersonalRecord := preload("res://profile/personal_record.gd")
const Names := preload("res://profile/player_names.gd")
const Catalog := preload("res://cosmetics/catalog.tres")
const GameMusic := preload("res://audio/game_music.gd")
const FirstShot := preload("res://tutorial/first_shot.gd")

enum Screen { INTRO, COUNTDOWN, PLAY, RESULT, NET_LOBBY, NET_MATCH, NET_RESULT, WARDROBE, TUTORIAL }

@export var tuning: Tuning
@onready var court: DrumCourt = $Court
@onready var sling: SlingInput = $Sling
@onready var hud: DrumHud = $HUD
@onready var camera: Camera2D = $Camera
@onready var music: GameMusic = $GameMusic

var screen := Screen.INTRO
var round_state: DrumRound
var suspended := false
var charge_complete := false
var bots: Array[RefCounted] = []
var simulation: Match
var world := ModeWorld.new()
var focus_seat := 0
var own_respawns := 0
var own_alive := true
var countdown_ticks := 0
var manual_pause := false
var standings_dirty := false
var wire: NetWire
var lobby: NetLobby
var remote_play: RemotePlay
var account := Account.new()
var record: PersonalRecord
var wardrobe: Control
var _shop_return := Screen.INTRO
var _practice_trial := {}
var _first_warmup := false
var _warm_charged_launch := -1
var _room_guide := ""
var _room_guide_step := 0
var _room_steps := []
var _charged_launch := -1
var _charged_score := 0
var _escape_shot_from := Vector2.INF
var _escape_shot_launches := 0
var _escape_shot_lives := 0
var _last_equipped := {}
var _bot_name_rng := RandomNumberGenerator.new()
var _bot_skin_rng := RandomNumberGenerator.new()
var _bot_impact_rng := RandomNumberGenerator.new()
var _bot_trail_rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_child(account)
	record = PersonalRecord.new(account.storage)
	_last_equipped = account.outfit()
	account.changed.connect(_refresh_wardrobe)
	court.configure(tuning)
	sling.configure(tuning)
	sling.released.connect(_on_release)
	sling.aim_changed.connect(_on_aim_changed)
	court.pair_bumped.connect(_on_pair_bump)
	court.effects_changed.connect(hud.update_items)
	court.item_collected.connect(_on_pickup)
	hud.start_requested.connect(_start_quick_match)
	hud.nickname_submitted.connect(_rename_player)
	hud.mode_selected.connect(_show_intro)
	hud.restart_requested.connect(_restart)
	hud.setup_requested.connect(_return_to_menu)
	hud.online_requested.connect(_open_network)
	hud.wardrobe_requested.connect(_open_wardrobe)
	hud.pause_requested.connect(_pause_match)
	hud.resume_requested.connect(_resume_match)
	get_viewport().size_changed.connect(_on_viewport_resized)
	_frame_court(0.0, true)
	if account.claim_first_shot():
		_show_first_shot("basic", _enter_lobby_after_lesson)
	else:
		_show_intro()

func _start_quick_match() -> void:
	if screen == Screen.INTRO:
		_teach_mode_before(hud.selected_mode, _open_network.bind(false, true))

func _teach_mode_before(mode: String, proceed: Callable) -> void:
	if screen == Screen.TUTORIAL:
		return
	if account.needs_mode_lesson(mode):
		_show_first_shot(mode, proceed)
	else:
		proceed.call()

func _show_first_shot(mode: String, proceed: Callable) -> void:
	var previous := screen
	screen = Screen.TUTORIAL
	sling.cancel()
	hud.hide()
	court.show()
	if previous == Screen.NET_LOBBY:
		lobby.cover_menu(true)
	get_viewport().gui_release_focus()
	music.play_group("drum" if mode == "basic" else mode)
	var layer := CanvasLayer.new()
	layer.name = "FirstShotLayer"
	layer.layer = 22
	add_child(layer)
	var lesson := FirstShot.new()
	lesson.name = "FirstShot"
	lesson.configure(StringName(mode), account.mode_lesson_steps(mode), court, camera, tuning, account.nickname, _practice_outfit())
	if mode != "basic":
		lesson.step_learned.connect(account.remember_mode_step.bind(mode, lesson.step_count()))
	lesson.finished.connect(_finish_first_shot.bind(layer, lesson, mode, previous, proceed), CONNECT_ONE_SHOT)
	layer.add_child(lesson)
	lesson.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _finish_first_shot(layer: CanvasLayer, lesson: FirstShot, mode: String, previous: Screen, proceed: Callable) -> void:
	# The dismissal may originate in a GUI mouse, touch, or keyboard event.
	# Consume it before exposing the Start button underneath.
	get_viewport().set_input_as_handled()
	var warmup := lesson.take_warmup()
	layer.hide()
	layer.process_mode = Node.PROCESS_MODE_DISABLED
	layer.queue_free()
	remove_child(layer)
	if mode != "basic":
		account.finish_mode_lesson(mode)
	if warmup:
		simulation = warmup
		_first_warmup = true
		if warmup.rules.best_combo >= 2:
			account.remember_mode_step(1, "drum", FirstShot.Lane.STEPS[&"drum"].size())
		hud.show()
		hud.set_online_seat(-1)
		_play_local_match(FirstShot.Lane.MATCH_SEED)
		return
	screen = previous
	court.reset_court()
	_frame_court(0.0, true)
	court.show()
	hud.visible = screen != Screen.NET_LOBBY
	if screen == Screen.NET_LOBBY:
		lobby.cover_menu(false)
	proceed.call()

func _enter_lobby_after_lesson() -> void:
	_show_intro()
	hud.start_button.grab_focus()

func _show_intro() -> void:
	music.play_group("lobby")
	hud.show_intro(tuning.round_seconds, tuning.ice_seconds, tuning.ice_multiplier)
	hud.set_nickname(account.nickname)
	record.refresh()
	hud.set_personal_best(record.score)
	court.set_seat_name(0, account.nickname)
	_show_home_outfit()

func _practice_outfit() -> Dictionary:
	var outfit: Dictionary = account.outfit()
	outfit.merge(_practice_trial, true)
	return outfit

func _show_home_outfit() -> void:
	var outfit := _practice_outfit()
	court.set_seat_outfit(0, outfit.skin, outfit.trail, outfit.impact)
	hud.set_outfit(outfit.skin, outfit.trail, not _practice_trial.is_empty(), outfit.impact)

func _rename_player(value: String) -> void:
	var saved := account.set_nickname(value)
	hud.set_nickname(account.nickname, not saved and not Names.clean(value).is_empty())
	court.set_seat_name(0, account.nickname)

func _open_network(for_shop := false, quick := false) -> void:
	if screen != Screen.INTRO and not (screen == Screen.WARDROBE and for_shop):
		return
	if not for_shop:
		_practice_trial.clear()
	if wire == null:
		wire = NetWire.new()
		wire.name = "DrumNet"
		# At shutdown this root-level sibling can leave the tree before the game.
		wire.tree_exiting.connect(wire.close_connection)
		get_tree().root.add_child(wire)
		lobby = NetLobby.new()
		add_child(lobby)
		account.attach(wire)
		lobby.configure(wire, account)
		lobby.mode_entry_requested.connect(_teach_mode_before)
		remote_play = RemotePlay.new(wire, court, hud)
		remote_play.seat_reset.connect(sling.cancel)
		lobby.back_requested.connect(_show_setup)
		lobby.wardrobe_requested.connect(_open_wardrobe)
		lobby.wardrobe_connection_failed.connect(_wardrobe_connection_failed)
		lobby.match_started.connect(_start_network_match)
		lobby.match_ended.connect(_end_network_match)
		lobby.match_interrupted.connect(_display_lobby)
		lobby.menu_opened.connect(music.play_group.bind("lobby"))
		wire.frame_received.connect(_accept_network_frame)
		wire.event_received.connect(_accept_board_event)
	lobby.selected_mode = hud.selected_mode
	if not for_shop:
		_display_lobby()
	lobby.open_lobby(for_shop, quick)

func _open_wardrobe() -> void:
	if screen != Screen.INTRO and screen != Screen.NET_LOBBY:
		return
	if wardrobe == null:
		var overlay := CanvasLayer.new()
		overlay.layer = 22
		add_child(overlay)
		wardrobe = load("res://ui/wardrobe.gd").new()
		overlay.add_child(wardrobe)
		wardrobe.action_requested.connect(_shop_action)
	_shop_return = screen
	hud.hide()
	if _shop_return == Screen.NET_LOBBY:
		lobby.cover_menu(true)
	screen = Screen.WARDROBE
	wardrobe.open(account.wardrobe_profile(), account.online, "shop", _practice_trial)
	_refresh_wardrobe()

func _wardrobe_connection_failed(message: String) -> void:
	if screen == Screen.WARDROBE:
		wardrobe.connection_failed(message)

func _refresh_wardrobe() -> void:
	var equipped: Dictionary = account.outfit()
	for slot in equipped:
		if equipped[slot] != _last_equipped.get(slot):
			_practice_trial.erase(slot)
	_last_equipped = equipped
	if screen == Screen.INTRO:
		_show_home_outfit()
	if screen == Screen.WARDROBE and wardrobe:
		var message := account.notice
		if not account.online and not account.pending.is_empty():
			message = "上次交易待核对，重连后会自动确认。"
		wardrobe.update_profile(account.wardrobe_profile(), account.online, message, account.online and not account.pending.is_empty())

func _shop_action(verb: String, data: Dictionary) -> void:
	match verb:
		"buy", "equip":
			account.submit(verb, data.item)
		"connect":
			_open_network(true)
		"try":
			wardrobe.hide()
			if _shop_return == Screen.NET_LOBBY:
				hud.selected_mode = lobby.selected_mode
			if lobby:
				lobby.return_to_main()
			else:
				_show_setup()
			_practice_trial = {"skin": data.skin, "trail": data.trail, "impact": data.get("impact", Catalog.DEFAULT_IMPACT)}
			_teach_mode_before(hud.selected_mode, start_round)
		"back":
			wardrobe.hide()
			screen = _shop_return
			if screen == Screen.INTRO:
				if lobby:
					lobby.return_to_main()
				else:
					hud.show()
					_show_intro()
				hud.focus_wardrobe_button()
			else:
				lobby.cover_menu(false, "wardrobe")

func _display_lobby() -> void:
	sling.cancel()
	screen = Screen.NET_LOBBY
	manual_pause = false
	hud.hide()

func _start_network_match(info: Dictionary) -> void:
	screen = Screen.NET_MATCH
	manual_pause = false
	hud.show()
	var new_match := remote_play.match_id != str(info.id)
	remote_play.begin(info)
	_room_guide = remote_play.mode if account.needs_mode_lesson(remote_play.mode) else ""
	_room_steps = [] if _room_guide.is_empty() else FirstShot.Lane.STEPS[_room_guide]
	_room_guide_step = 0 if _room_steps.is_empty() else mini(account.mode_lesson_steps(_room_guide), _room_steps.size() - 1)
	_charged_launch = -1
	_escape_shot_from = Vector2.INF
	hud.show_mode_hint(_room_guide, _room_guide_step)
	if not remote_play.latest.is_empty():
		_observe_room_lesson(remote_play.latest)
	music.play_group(remote_play.mode, new_match)
	_frame_court(0.0, true)

func _accept_board_event(verb: String, payload: Dictionary) -> void:
	if verb == "board" and screen == Screen.NET_MATCH and payload.id == remote_play.match_id:
		remote_play.accept_board(payload.data)

func _accept_network_frame(frame: Dictionary) -> void:
	if screen == Screen.NET_MATCH:
		var previous := remote_play.latest
		if remote_play.accept(frame):
			_observe_room_lesson(frame, previous)

func _observe_room_lesson(frame: Dictionary, previous: Dictionary = {}) -> void:
	if _room_guide.is_empty():
		return
	var seat := remote_play.seat
	var mine: Dictionary = frame.seats[seat]
	if int(mine.get("launches", 0)) == 0:
		return
	var learned := false
	match _room_steps[_room_guide_step]:
		&"combo", &"score_chain", &"finale":
			learned = _room_drum_hit(frame, previous, seat, _room_steps[_room_guide_step])
		&"charge":
			learned = int(mine.launches) == _charged_launch and int(mine.score) > _charged_score and _room_drum_hit(frame, previous, seat, &"charge")
		&"loop":
			for row: Dictionary in frame.standings:
				if row.seat == seat:
					learned = int(row.get("loops", 0)) > 0
					break
		&"grow":
			learned = float(mine.grow) > 0
		&"rival":
			learned = _bumped_rival_out(frame, previous, seat)
		&"retreat":
			if _escape_shot_from.is_finite() and mine.launches > _escape_shot_launches:
				var zone: Dictionary = frame.mode_state
				if zone.lives[seat] != _escape_shot_lives:
					_escape_shot_from = Vector2.INF
				else:
					var distance := Vector2(mine.pos).distance_to(zone.center)
					learned = distance < zone.radius and distance + float(mine.radius) < _escape_shot_from.distance_to(zone.center)
	if learned:
		_room_guide_step += 1
		account.remember_mode_step(_room_guide_step, _room_guide, _room_steps.size())
		if _room_guide_step >= _room_steps.size():
			_room_guide = ""
		hud.show_mode_hint(_room_guide, _room_guide_step)

func _room_drum_hit(frame: Dictionary, previous: Dictionary, seat: int, step: StringName) -> bool:
	if previous.is_empty():
		return false
	for hit: Dictionary in frame.get("hits", []):
		if hit.seat != seat or int(hit.get("points", 0)) <= 0 or hit.tick <= previous.tick:
			continue
		match step:
			&"combo", &"score_chain":
				if int(hit.combo) >= (3 if step == &"score_chain" else 2):
					return true
			&"charge":
				if int(hit.get("launch", -1)) == _charged_launch or (not hit.has("launch") and int(frame.seats[seat].combo) > 0):
					return true
			&"finale":
				# Older hosts lack the per-hit phase. Only count hits fully inside the ice interval.
				if frame.ice and hit.get("ice", previous.get("ice", false)):
					return true
	return false

func _bumped_rival_out(frame: Dictionary, previous: Dictionary, seat: int) -> bool:
	if previous.is_empty() or frame.mode_state.get("reason") == "zone_closed":
		return false
	for cue: Dictionary in frame.get("cues", []):
		if not cue.has("other") or (cue.seat != seat and cue.other != seat):
			continue
		var rival := int(cue.other if cue.seat == seat else cue.seat)
		if rival not in frame.get("withdrawn", []) and previous.mode_state.lives[rival] > frame.mode_state.lives[rival] and frame.mode_state.lives[seat] > 0:
			return true
	return false

func _end_network_match(info: Dictionary) -> void:
	# The reliable final snapshot can also arrive on reconnect after the clock ended.
	if remote_play.match_id != str(info.id) and info.has("seat"):
		_start_network_match({"id": info.id, "mode": info.get("mode","drum"), "seat": info.seat, "count": info.snapshot.seats.size()})
	var previous := remote_play.latest
	if remote_play.match_id != str(info.id) or not remote_play.accept(info.snapshot):
		return
	_observe_room_lesson(info.snapshot, previous)
	screen = Screen.NET_RESULT
	sling.cancel()
	manual_pause = false
	hud.show()
	var mine: Dictionary = info.snapshot.seats[remote_play.seat]
	if info.snapshot.get("finished", false) and remote_play.seat not in info.snapshot.get("withdrawn", []):
		record.finish(remote_play.mode, mine.score)
	var reward_text := "本局未获得游戏币"
	if info.get("reward_pending", false):
		reward_text = "游戏币待到账 · 等待服务器确认"
	elif info.get("reward", 0) > 0:
		var receipt: Dictionary = info.get("reward_detail", {})
		if receipt.get("rank", 0) > 0:
			reward_text = "完赛 +%d   ·   第 %d 名 +%d\n合计 +%d 币" % [receipt.finish, receipt.rank, receipt.bonus, receipt.total]
		else:
			reward_text = "完赛 +%d 币" % info.reward
		if account.online:
			reward_text += "   ·   余额 %d 币" % int(account.profile.coins)
	var friend_room := not str(info.get("code", "")).is_empty()
	hud.show_result(mine.score, mine.best_combo, info.snapshot.get("mode_state", {}).get("reason", ""), reward_text, friend_room)

func _restart() -> void:
	if screen == Screen.NET_RESULT:
		_display_lobby()
		lobby.replay_from_match()
	elif screen == Screen.RESULT and _first_warmup:
		_show_setup()
		_start_quick_match()
	else:
		start_round()

func _return_to_menu() -> void:
	if screen == Screen.NET_RESULT:
		_display_lobby()
		lobby.return_from_match()
	elif screen == Screen.NET_MATCH:
		lobby.leave_match()
	else:
		_show_setup()

func _exit_tree() -> void:
	_clear_practice()
	if is_instance_valid(wire):
		wire.queue_free()

func _clear_practice() -> void:
	_first_warmup = false
	_warm_charged_launch = -1
	bots.clear()
	world.clear()
	if simulation:
		simulation.dispose()
		simulation = null

func start_round() -> void:
	if screen != Screen.INTRO and screen != Screen.RESULT:
		return
	sling.cancel()
	var match_seed := tuning.practice_seed if tuning.practice_seed >= 0 else randi()
	_clear_practice()
	var layout_index := Match.Modes.choose_map(hud.selected_mode, match_seed)
	simulation = Match.new(tuning, tuning.practice_bot_count + 1, match_seed, Engine.physics_ticks_per_second, hud.selected_mode, court, layout_index)
	simulation.set_roster(Names.practice_roster(account.nickname, court.seat_count() - 1, _bot_name_rng))
	var outfit := _practice_outfit()
	court.set_seat_outfit(0, outfit.skin, outfit.trail, outfit.impact)
	hud.set_outfit(outfit.skin, outfit.trail)
	var bot_skins := Catalog.draw_bot_skins(court.seat_count() - 1, outfit.skin, _bot_skin_rng)
	var bot_trails := Catalog.draw_bot_trails(bot_skins.size(), _bot_trail_rng)
	var bot_impacts := Catalog.draw_bot_impacts(bot_skins.size(), _bot_impact_rng)
	for index in bot_skins.size():
		var trail := bot_trails[index] if index < bot_trails.size() else Catalog.DEFAULT_TRAIL
		var impact := bot_impacts[index] if index < bot_impacts.size() else Catalog.DEFAULT_IMPACT
		court.set_seat_outfit(index + 1, bot_skins[index], trail, impact)
	_practice_trial.clear()
	_play_local_match(match_seed)

func _play_local_match(match_seed: int) -> void:
	simulation.drum_scored.connect(_on_drum_hit)
	simulation.unscored_drum_struck.connect(_on_bumper)
	round_state = simulation.rules
	focus_seat = 0
	own_respawns = 0
	own_alive = true
	world.attach(court, simulation.mode)
	if simulation.variant_rules:
		world.apply(simulation.variant_rules.snapshot(true))
	for seat in range(1, court.seat_count()):
		var bot := simulation.make_bot(seat, tuning.practice_difficulty, match_seed + 104729 * seat)
		bot.aim_changed.connect(_bot_aim.bind(seat))
		bot.released.connect(_submit_launch.bind(seat))
		bots.append(bot)
	if not _first_warmup:
		_frame_court(0.0, true)
	manual_pause = false
	countdown_ticks = simulation.ready_ticks
	screen = Screen.COUNTDOWN if countdown_ticks > 0 else Screen.PLAY
	music.play_group(simulation.mode, not _first_warmup)
	standings_dirty = false
	hud.hide_paused()
	hud.set_playing_mode(simulation.mode)
	hud.ice_multiplier = simulation.tuning.ice_multiplier
	hud.show_play(court.layout_index, _first_warmup)
	hud.show_mode_hint("")
	hud.show_countdown(ceili(float(countdown_ticks) / Engine.physics_ticks_per_second))
	hud.update_standings(simulation.standings())
	_update_status()
	if simulation.mode == "escape":
		hud.escape_status(simulation.variant_rules.snapshot(true), 0)


func _process(delta: float) -> void:
	# The server advances the match. Present one pose per visible frame even if
	# several fixed input steps ran while the browser was drawing the last one.
	if screen == Screen.NET_MATCH:
		remote_play.advance(delta)
		_frame_court(delta, false)


func _physics_process(delta: float) -> void:
	if screen == Screen.NET_MATCH:
		if not manual_pause and not suspended:
			sling.advance(delta)
		return
	if suspended or manual_pause:
		return
	if screen == Screen.COUNTDOWN:
		simulation.advance(delta)
		countdown_ticks = simulation.ready_ticks
		if countdown_ticks % Engine.physics_ticks_per_second == 0:
			hud.show_countdown(ceili(float(countdown_ticks) / Engine.physics_ticks_per_second))
		if countdown_ticks == 0:
			screen = Screen.PLAY
		return
	if screen != Screen.PLAY:
		return
	var was_ice := round_state.is_ice()
	var old_seconds := round_state.seconds_left()
	simulation.advance(delta, _step_controls)
	var now_finished := simulation.finished()
	var state: Dictionary = {}
	if simulation.mode == "escape":
		state = simulation.variant_rules.snapshot(true)
		world.apply(state)
		var alive: bool = state.lives[0] > 0
		if own_respawns != state.respawns[0] or own_alive != alive:
			if own_respawns != state.respawns[0] and alive:
				hud.show_respawn()
			own_respawns = state.respawns[0]
			own_alive = alive
			sling.cancel()
			_frame_court(0.0, true)
		if not alive and not simulation.variant_rules.can_play(focus_seat):
			for index in court.seat_count():
				if simulation.variant_rules.can_play(index):
					focus_seat = index
					break
	elif simulation.mode == "paint" and (now_finished or round_state.tick % 3 == 0):
		world.apply(simulation.variant_rules.snapshot(false))
	if now_finished:
		screen = Screen.RESULT
		sling.cancel()
		_update_status()
		var table := simulation.standings()
		hud.update_standings(table)
		var points := _my_score(table)
		if not _first_warmup:
			record.finish(simulation.mode, points)
		hud.show_result(points, round_state.best_combo, "warmup" if _first_warmup else state.get("reason", ""))
		return
	if round_state.has_launched and round_state.tick <= round_state.next_launch_tick:
		var duration := maxf(1.0, ceili(tuning.cooldown_seconds * Engine.physics_ticks_per_second))
		court.show_cooldown((round_state.next_launch_tick - round_state.tick) / duration)
	_frame_court(delta, false)
	if old_seconds != round_state.seconds_left() or was_ice != round_state.is_ice():
		_update_status()
		if simulation.mode == "drum" and not _first_warmup and not was_ice and round_state.is_ice():
			hud.show_drum_finale()
	# Group simultaneous and near-simultaneous hits into one small HUD update.
	if (standings_dirty or simulation.variant_rules != null) and round_state.tick % 6 == 0:
		var table := simulation.standings()
		hud.update_standings(table, true)
		if simulation.variant_rules:
			hud.update_status(round_state.seconds_left(), _my_score(table), 0, 0, simulation.mode == "paint" and round_state.is_ice())
		standings_dirty = false
	if not state.is_empty():
		hud.escape_status(state, 0)

func _step_controls(delta: float) -> void:
	sling.advance(delta)
	var view_size := get_viewport_rect().size
	for i in bots.size():
		var seat := i + 1
		var visible_size := view_size / _zoom_for_speed(view_size, court.velocity_of(seat).length())
		bots[i].step(delta, court, simulation.can_launch(seat), round_state.seats[seat].combo, visible_size)

func _my_score(table: Array[Dictionary]) -> int:
	for row in table:
		if row.seat == 0:
			return row.score
	return 0


func _pause_match() -> void:
	if screen == Screen.PLAY or screen == Screen.COUNTDOWN or screen == Screen.NET_MATCH:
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
	_clear_practice()
	if remote_play:
		remote_play.world.clear()
	focus_seat = 0
	round_state = null
	court.reset_court()
	_frame_court(0.0, true)
	hud.set_online_seat(-1)
	hud.show()
	hud.hide_paused()
	hud.show_countdown(0)
	_show_intro()


func _on_viewport_resized() -> void:
	# The gesture anchor belongs to the old screen coordinates.
	sling.cancel()
	if screen != Screen.TUTORIAL:
		_frame_court(0.0, true)


func _frame_court(delta: float, snap: bool) -> void:
	var view_size := get_viewport_rect().size
	if view_size.x <= 0.0 or view_size.y <= 0.0:
		return
	# Allow some space outside the rail so balls near the edges stay clear of the HUD.
	var margin := Vector2(70, 110)
	var viewer := remote_play.focus_seat if screen == Screen.NET_MATCH or screen == Screen.NET_RESULT else focus_seat
	var zoom_factor := _zoom_for_speed(view_size, court.velocity_of(viewer).length())
	camera.zoom = camera.zoom.lerp(Vector2.ONE * zoom_factor, 1.0 if snap else 1.0 - exp(-4.0 * delta))
	var half_view := view_size / (2.0 * camera.zoom)
	var near_limit := half_view - margin
	var far_limit := court.court_size - near_limit
	var center := court.court_size * 0.5
	var target := court.position_of(viewer).clamp(near_limit.min(center), far_limit.max(center))
	camera.position = camera.position.lerp(target, 1.0 if snap else 1.0 - exp(-8.0 * delta))


func _zoom_for_speed(view_size: Vector2, speed: float) -> float:
	var extent := court.court_size + Vector2(140, 220)
	var min_zoom := maxf(view_size.x / extent.x, view_size.y / extent.y)
	var speed_ratio := clampf(speed / tuning.max_speed, 0.0, 1.0)
	return maxf(min_zoom, lerpf(1.0, 0.88, speed_ratio))


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and (screen == Screen.PLAY or screen == Screen.COUNTDOWN or screen == Screen.NET_MATCH):
		if manual_pause:
			_resume_match()
		else:
			_pause_match()
		get_viewport().set_input_as_handled()
		return
	if (screen != Screen.PLAY and screen != Screen.NET_MATCH) or suspended or manual_pause:
		return
	var point: Vector2
	if event is InputEventMouse:
		point = event.position
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		point = event.position
	else:
		return
	var ready := remote_play.can_aim() if screen == Screen.NET_MATCH else simulation.can_launch(0)
	var can_begin := ready and not hud.blocks_input(point)
	sling.handle_event(event, get_viewport_rect().size, can_begin)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		suspended = true
		if is_instance_valid(sling):
			sling.cancel()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		suspended = false


func _on_release(direction: Vector2, power: float, charge: float) -> void:
	if screen == Screen.NET_MATCH and not manual_pause and not suspended:
		if _room_guide == "drum" and remote_play.can_aim():
			var mine: Dictionary = remote_play.latest.seats[remote_play.seat]
			_charged_launch = int(mine.launches) + 1 if is_equal_approx(charge, 1.0) and is_equal_approx(power, 1.0) else -1
			_charged_score = int(mine.score)
		elif _room_guide == "escape" and _room_guide_step == 0 and remote_play.can_aim():
			var zone: Dictionary = remote_play.latest.mode_state
			var seat := remote_play.seat
			var mine: Dictionary = remote_play.latest.seats[seat]
			var toward_center := Vector2(zone.center) - Vector2(mine.pos)
			_escape_shot_from = Vector2.INF
			if toward_center.length() >= float(zone.radius) * 0.5 and direction.dot(toward_center.normalized()) > 0.5:
				_escape_shot_from = mine.pos
				_escape_shot_launches = int(mine.launches)
				_escape_shot_lives = int(zone.lives[seat])
		remote_play.shoot(direction, power, charge, tuning.cooldown_seconds)
	else:
		_submit_launch(direction, power, charge, 0)


func _bot_aim(direction: Vector2, power: float, charge: float, seat: int) -> void:
	court.aim_seat(seat, direction, power, charge)


func _submit_launch(direction: Vector2, power: float, charge: float, seat: int) -> void:
	if screen != Screen.PLAY or suspended or manual_pause or direction.is_zero_approx() or power <= 0.0:
		return
	if not simulation.submit_shot(seat, direction, power, charge):
		return
	if seat == 0:
		if _first_warmup:
			_warm_charged_launch = round_state.seats[0].launches if is_equal_approx(power, 1.0) and is_equal_approx(charge, 1.0) else -1
		hud.play_launch()
		_update_status()


func _on_aim_changed(direction: Vector2, power: float, charge: float) -> void:
	if screen == Screen.NET_MATCH:
		remote_play.aim(direction, power, charge)
	else:
		court.set_aim(direction, power, charge)
	var full := is_equal_approx(charge, 1.0)
	if full and not charge_complete:
		hud.play_full_charge()
	charge_complete = full


func _on_pair_bump(first: int, second: int, closing_speed: float) -> void:
	if screen == Screen.PLAY and (first == 0 or second == 0):
		hud.ball_bump(closing_speed)

func _on_pickup(kind: StringName) -> void:
	if screen != Screen.TUTORIAL:
		hud.show_pickup(kind)

func _on_bumper(seat: int, point: Vector2) -> void:
	if screen != Screen.PLAY:
		return
	if seat == 0:
		hud.local_drum_hit()
		return
	var proximity := 1.0 - court.ball_position.distance_to(point) / 580.0
	if proximity > 0.0:
		hud.other_drum_hit(1, proximity)

func _on_drum_hit(seat: int, drum_index: int, combo: int, points: int) -> void:
	if screen != Screen.PLAY:
		return
	if points > 0:
		court.show_hit(drum_index, combo, points)
		standings_dirty = true
		if seat == 0:
			if _first_warmup and account.needs_mode_lesson("drum"):
				var total: int = FirstShot.Lane.STEPS[&"drum"].size()
				if combo >= 2:
					account.remember_mode_step(1, "drum", total)
				if account.mode_lesson_steps("drum") == 1 and _warm_charged_launch == round_state.seats[0].launches:
					account.remember_mode_step(2, "drum", total)
				if account.mode_lesson_steps("drum") == 2 and combo >= 3:
					account.remember_mode_step(3, "drum", total)
			hud.hit_feedback(combo, points)
			_update_status()
		else:
			var distance := court.ball_position.distance_to(court.drum_positions[drum_index])
			if distance < 580.0:
				hud.other_drum_hit(combo, 1.0 - distance / 580.0)


func _update_status() -> void:
	var score := round_state.score if simulation.mode == "drum" else _my_score(simulation.standings())
	hud.update_status(round_state.seconds_left(), score, round_state.combo,
			round_state.best_combo, simulation.mode != "escape" and round_state.is_ice())
