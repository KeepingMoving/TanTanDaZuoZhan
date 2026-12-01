extends SceneTree
## Replay six seats on the star court with two 20 Hz snapshots arriving together.
const Match := preload("res://network/hosted_drum_match.gd")
const Remote := preload("res://network/remote_drum_play.gd")
const Court := preload("res://arena/drum_court.gd")
const Hud := preload("res://ui/drum_hud.gd")
const Tuning := preload("res://modes/drum/drum_tuning.tres")
const STEP := 1.0 / 60.0

func _initialize() -> void:
	_run.call_deferred()

func _sample(initial: Dictionary, tick: int) -> Dictionary:
	var frame := initial.duplicate(true)
	frame.tick = tick
	# A bounce at tick 33 falls between two packets delivered in the same burst.
	var offset := float(tick if tick <= 33 else 66 - tick)
	for player: Dictionary in frame.seats:
		player.pos.x += offset
	return frame

func _run() -> void:
	var host := Match.new(Tuning, 6, 14, 60, "drum", null, 3)
	var court := Court.new()
	root.add_child(court)
	court.configure(Tuning)
	var hud := Hud.new()
	root.add_child(hud)
	var remote := Remote.new(null, court, hud)
	var initial := host.snapshot()
	var origin := Vector2(initial.seats[0].pos)
	remote.begin({"id":"star", "seat":0, "count":6, "snapshot":initial})
	var previous := origin.x
	var stalls := 0
	var max_step := 0.0
	var peak := previous
	var replaced_drops := 0
	for tick in range(1, 121):
		if tick % 6 == 0:
			for packet: int in [tick - 3, tick]:
				var drop := court.pickups.drops[0]
				remote.accept(_sample(initial, packet))
				if court.pickups.drops[0] != drop:
					replaced_drops += 1
		remote.advance(STEP)
		var at := court.position_of(0).x
		if tick > 12:
			if is_equal_approx(previous, at):
				stalls += 1
			max_step = maxf(max_step, absf(at - previous))
		peak = maxf(peak, at)
		previous = at
	for i in 60:
		remote.advance(STEP)
	var stopped_at_latest := court.position_of(0).is_equal_approx(origin + Vector2(-54, 0))
	var resumed := _sample(initial, 200)
	remote.accept(resumed)
	remote.advance(STEP)
	var resumed_at_latest := court.position_of(0).is_equal_approx(resumed.seats[0].pos)
	var correction := resumed.duplicate(true)
	correction.seats[0].pos.x += 2.0
	remote.accept(correction)
	var rejected_old := not remote.accept(initial)
	remote.advance(STEP)
	var same_tick_corrected := court.position_of(0).is_equal_approx(correction.seats[0].pos)
	var escape := Match.new(Tuning, 2, 14, 60, "escape")
	var start := escape.snapshot()
	remote.begin({"id":"circle", "seat":0, "count":2, "mode":"escape", "snapshot":start})
	var before := _sample(start, 3)
	remote.accept(before)
	var spawn := _sample(start, 6)
	spawn.mode_state.respawns[0] += 1
	spawn.seats[0].pos = origin - Vector2(200, 0)
	remote.accept(spawn)
	var retained_spawn := true
	for i in 10:
		remote.advance(STEP)
		retained_spawn = retained_spawn and court.position_of(0).is_equal_approx(spawn.seats[0].pos)
	var rival_launch := spawn.duplicate(true)
	rival_launch.tick = 9
	rival_launch.ready = 0
	rival_launch.seats[1].launches += 1
	rival_launch.seats[1].vel = Vector2(210, 0)
	remote.accept(rival_launch)
	remote.advance(STEP)
	var rival_moved := court.position_of(1).distance_to(rival_launch.seats[1].pos) > 1.0
	var rival_spawn := rival_launch.duplicate(true)
	rival_spawn.tick = 12
	rival_spawn.mode_state.respawns[1] += 1
	rival_spawn.seats[1].pos += Vector2(80, 70)
	rival_spawn.seats[1].vel = Vector2.ZERO
	remote.accept(rival_spawn)
	for i in 20:
		remote.advance(STEP)
		retained_spawn = retained_spawn and court.position_of(1).is_equal_approx(rival_spawn.seats[1].pos)
	print("REMOTE_MOTION stalls=%d/108 max_step=%.2f peak=%.2f drop_replacements=%d" %
			[stalls, max_step, peak - origin.x, replaced_drops])
	host.dispose()
	escape.dispose()
	court.free()
	hud.free()
	quit(0 if stalls <= 1 and max_step < 1.5 and peak >= origin.x + 32.5
			and stopped_at_latest and resumed_at_latest and replaced_drops == 0
			and same_tick_corrected and rejected_old and retained_spawn and rival_moved else 1)
