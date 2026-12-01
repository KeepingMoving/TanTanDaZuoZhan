extends SceneTree
## Run this external script with --main-pack server.pck to exercise the shipped authority.

func _initialize() -> void:
	# Fail closed if a dependency fails to compile and GDScript aborts the callback.
	quit(1)
	var authority := load("res://network/hosted_drum_match.gd") as Script
	var tuning := load("res://modes/drum/drum_tuning.tres")
	var entry := load("res://network/server.tscn") as PackedScene
	if entry == null or authority == null or not authority.can_instantiate() or tuning == null:
		return
	for mode: String in ["drum", "paint", "escape"]:
		var game: Variant = authority.new(tuning, 6, 424242, 60, mode)
		game.ready_ticks = 0
		if not game.submit_shot(0, Vector2.DOWN, 0.42, 0.0):
			return
		game.advance(1.0 / 60.0)
		var frame: Dictionary = game.snapshot()
		if frame.seats.size() != 6 or frame.seats[0].launches != 1:
			return
		game.dispose()
	print("SERVER_PACK_PASS: six seats and an authoritative shot in all three modes")
	quit(0)
