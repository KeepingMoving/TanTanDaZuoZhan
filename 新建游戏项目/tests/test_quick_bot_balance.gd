extends SceneTree
## Fixed-seed, full-length authority simulations. Seat zero uses an ordinary medium controller.
const Hosted := preload("res://network/hosted_drum_match.gd")
const Settings := preload("res://modes/drum/drum_tuning.tres")
const SEEDS := [120, 901, 1700, 2343, 3154, 4817]
const STEP := 1.0 / 60.0
var failures := PackedStringArray()

func _initialize() -> void:
	for mode: String in ["drum", "paint", "escape"]:
		for map_index in SEEDS.size():
			_measure(mode, SEEDS[map_index], map_index)
	for error in failures:
		printerr(error)
	print("QUICK_BOT_BALANCE_ERRORS=", failures.size())
	quit(0 if failures.is_empty() else 1)

func _measure(mode: String, match_seed: int, map_index: int) -> void:
	var sim := Hosted.new(Settings, 6, match_seed, 60, mode, null, map_index)
	sim.configure_quick_bots(1, match_seed)
	var reference := sim.make_bot(0, 1, match_seed)
	reference.released.connect(func(dir: Vector2, power: float, charge: float): sim.submit_shot(0, dir, power, charge))
	var control := func(delta: float):
		reference.step(delta, sim.court, sim.can_launch(0), sim.rules.seats[0].combo, Hosted.BOT_VIEW)
	var bump_ticks := PackedInt32Array()
	while not sim.finished():
		var previous := sim._next_bump_tick
		sim.advance(STEP, control)
		if sim._next_bump_tick != previous:
			if not bump_ticks.is_empty() and sim.rules.tick - bump_ticks[-1] < 7 * 60:
				failures.append("干扰过于频繁 %s %d" % [mode, match_seed])
			bump_ticks.append(sim.rules.tick)
	var ranks := PackedInt32Array()
	var launches := PackedInt32Array()
	ranks.resize(6)
	for row: Dictionary in sim.standings():
		ranks[row.seat] = row.rank
	for seat in sim.rules.seats:
		launches.append(seat.launches)
	if launches.has(0):
		failures.append("席位未发射 %s %d" % [mode, match_seed])
	print("QUICK_BOT_SAMPLE ", JSON.stringify({"mode": mode, "seed": match_seed, "map": map_index,
			"ranks": Array(ranks), "launches": Array(launches), "bump_ticks": Array(bump_ticks),
			"duration_ticks": sim.rules.tick}))
	sim.dispose()
