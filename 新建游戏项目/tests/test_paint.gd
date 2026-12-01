extends SceneTree
## --headless --script res://tests/test_paint.gd [-- --long]
const Board := preload("res://modes/paint/paint_board.gd")
const Mode := preload("res://modes/paint/paint_mode.gd")
const Court := preload("res://arena/drum_court.gd")
const View := preload("res://modes/paint/paint_view.gd")
const Settings := preload("res://modes/drum/drum_tuning.tres")
const DT := 1.0 / 60.0
var errors := PackedStringArray()

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)

func _run() -> void:
	_values_and_ink()
	_loops()
	_nested_capture()
	_swept_path()
	_replication()
	_withdrawal_and_ranks()
	_local_loop_feedback()
	_seats_and_bots()
	if "--pixels" in OS.get_cmdline_user_args():
		await _render_owner_pixels()
	if "--profile-patches" in OS.get_cmdline_user_args():
		_profile_patches()
	for problem in errors:
		printerr("FAIL: " + problem)
	print("PAINT_ERRORS=", errors.size())
	quit(0 if errors.is_empty() else 1)

func _render_owner_pixels() -> void:
	var target := SubViewport.new()
	target.size = Vector2i(64, 32)
	target.transparent_bg = true
	target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(target)
	var view := View.new()
	target.add_child(view)
	var colors := PackedColorArray([Color.RED, Color.GREEN, Color.BLUE])
	var board := Board.new(Vector2(64, 32), 8, 3)
	view.apply_state(board.snapshot(true, colors))
	var block := PackedByteArray()
	for y in 4:
		block.append_array(PackedByteArray([0, 1, 2, 3, 1 | Board.DOUBLE, 2 | Board.TRAIL, 3 | Board.TRAIL, Board.OBSTACLE]))
	view.apply_state({"base":0, "revision":1, "full":false, "chunks":{0:block}})
	await RenderingServer.frame_post_draw
	var pixels := target.get_texture().get_image()
	for i in 8:
		var p := pixels.get_pixel(i * 8 + 4, 12)
		var owner := block[i] & Board.OWNER
		if not owner:
			check(p.a < 0.01, "empty and obstacle cells stay transparent")
		else:
			var tint := colors[owner - 1]
			# Viewport readback may premultiply. Channel ordering and opacity survive it.
			check(Vector3(p.r, p.g, p.b).normalized().dot(Vector3(tint.r, tint.g, tint.b)) > 0.96,
					"wrong seat colour for tile %d" % i)
			check(absf(p.a - (218.0 if block[i] & Board.TRAIL else 174.0) / 255.0) < 0.02,
					"wrong trail or territory opacity for tile %d" % i)
	target.free()

func _profile_patches() -> void:
	# A large capture touching 32 existing chunks uploads 2,048 board cells.
	var board := Board.new(Vector2(512, 256), 8, 6)
	var view := View.new()
	var colors := PackedColorArray([Color.RED, Color.GREEN, Color.BLUE, Color.CYAN, Color.SALMON, Color.ORANGE])
	view.apply_state(board.snapshot(true, colors))
	var chunks := {}
	for key in 32:
		var cells := PackedByteArray()
		for i in 64:
			cells.append(1 + (key + i) % colors.size() | (Board.TRAIL if i % 3 == 0 else 0))
		chunks[key] = cells
	var timings := PackedInt64Array()
	for revision in range(1, 202):
		var delta := {"base":revision - 1, "revision":revision, "full":false, "chunks":chunks}
		var start := Time.get_ticks_usec()
		view.apply_state(delta)
		if revision > 1:
			timings.append(Time.get_ticks_usec() - start)
	timings.sort()
	print("PAINT_PATCH_CPU chunks=32 cells=2048 median_us=%d p95_us=%d" % [timings[100], timings[189]])
	view.free()

func _local_loop_feedback() -> void:
	var hud := preload("res://ui/drum_hud.gd").new()
	root.add_child(hud)
	hud.set_playing_mode("paint")
	var rows: Array[Dictionary] = [
		{"seat": 0, "rank": 1, "loops": 0, "name": "A", "score": 10},
		{"seat": 1, "rank": 2, "loops": 0, "name": "B", "score": 5}]
	for seat in [0, 1]:
		hud.set_online_seat(-1 if seat == 0 else seat)
		hud.show_play()
		rows[seat].loops = 4
		hud.update_standings(rows, true)
		rows[1 - seat].loops += 1
		hud.update_standings(rows, true)
		check(not hud._pickup_box.visible, "first standings or opponent capture prompted local player")
		rows[seat].loops += 1
		hud.update_standings(rows, true)
		check(hud._pickup_box.visible and hud._pickup.text == "围地成功", "missing personal capture feedback")
		hud._pickup_box.hide()
		hud.update_standings(rows, true)
		rows[seat].loops += 1
		hud.update_standings(rows)
		hud.update_standings(rows, true)
		check(not hud._pickup_box.visible, "replayed capture on duplicate, full sync or final standings")
		hud.show_play()
		rows[seat].loops += 2
		hud.update_standings(rows, true)
		check(not hud._pickup_box.visible, "count from a previous session prompted on reconnect")
	hud.free()

func _values_and_ink() -> void:
	var b := Board.new(Vector2(256, 256), 16, 2)
	for x in range(1, 11):
		b.trace_cell(0, b.tile_index(Vector2i(x, 4)), 1)
	for x in range(4, 7):
		b.trace_cell(1, b.tile_index(Vector2i(x, 4)), 2)
		b.trace_cell(1, b.tile_index(Vector2i(x, 4)), 2)
	for x in range(1, 4):
		b.trace_cell(0, b.tile_index(Vector2i(x, 4)), 2)
	check(b.scores == PackedInt32Array([7,6]), "ordinary/frenzy transfer or repaint")
	check(b.held == PackedInt32Array([7,3]), "current tile counts")
	b.trace_cell(0, b.tile_index(Vector2i(4, 4)), 2)
	check(b.scores == PackedInt32Array([9,4]), "capturing previous double tile removes two")

func _line(b: Board, a: Vector2i, z: Vector2i, seat := 0, award := 1) -> void:
	var dir := (z - a).sign()
	while a != z:
		b.trace_cell(seat, b.tile_index(a), award)
		a += dir
	b.trace_cell(seat, b.tile_index(z), award)

func _loops() -> void:
	var b := Board.new(Vector2(256, 256), 16, 2)
	var middle := b.tile_index(Vector2i(7, 7))
	b.set_obstacle(Vector2i(8, 8))
	b.trace_cell(1, middle, 1)
	_line(b, Vector2i(2, 2), Vector2i(12, 2))
	_line(b, Vector2i(12, 2), Vector2i(12, 12))
	_line(b, Vector2i(12, 12), Vector2i(2, 12))
	var cut := b.tile_index(Vector2i(8, 2))
	b.trace_cell(1, cut, 1)
	_line(b, Vector2i(2, 12), Vector2i(2, 2))
	check(b.cells[middle] & Board.OWNER == 2, "cut boundary filled an open area")
	b.trace_cell(0, cut, 2)
	check(b.cells[middle] == 1 + Board.DOUBLE and b.cells[b.tile_index(Vector2i(8, 8))] == Board.OBSTACLE,
			"repair must fill enemy interior at current value while ignoring scenery")
	check(b.scores[1] == 0 and b.held[0] == 120, "ring capture ownership totals")
	b.trace_cell(1, middle, 2)
	_line(b, Vector2i(2, 2), Vector2i(12, 2))
	_line(b, Vector2i(12, 2), Vector2i(12, 12))
	_line(b, Vector2i(12, 12), Vector2i(2, 12))
	_line(b, Vector2i(2, 12), Vector2i(2, 2))
	check(b.cells[middle] & Board.OWNER == 2, "retracing an old rim should preserve the new owner")
	var opened := Board.new(Vector2(256, 256), 16, 2)
	_line(opened, Vector2i(0, 2), Vector2i(8, 2))
	_line(opened, Vector2i(8, 2), Vector2i(8, 12))
	_line(opened, Vector2i(8, 12), Vector2i(0, 12))
	check(opened.cells[opened.tile_index(Vector2i(4, 7))] == 0, "arena edge closed a U for the player")
	_line(opened, Vector2i(0, 12), Vector2i(0, 2))
	check(opened.cells[opened.tile_index(Vector2i(4, 7))] == 1, "actual ink along the edge failed to close")

func _swept_path() -> void:
	var thin := Board.new(Vector2(400, 400), 16, 1)
	var fat := Board.new(Vector2(400, 400), 16, 1)
	var a := Vector2(40, 40)
	var b := Vector2(285, 40)
	var c := Vector2(285, 285)
	thin.stroke(0, a, b, 22.0, 1)
	thin.stroke(0, b, c, 22.0, 1)
	check(thin.value_at(Vector2(148, 148)) == 0, "two swept segments cut an L corner")
	thin.stroke(0, c, Vector2(40, 285), 22.0, 1)
	thin.stroke(0, Vector2(40, 285), a, 22.0, 1)
	check(thin.value_at(Vector2(148, 148)) == 1 and thin.loops[0] > 0, "four real brush sweeps did not fill")
	var straight := Board.new(Vector2(400, 400), 16, 1)
	straight.stroke(0, a, b, 22.0, 1)
	straight.stroke(0, b, a, 22.0, 1)
	fat.stroke(0, a, b, 66.0, 1)
	check(straight.loops[0] == 0 and fat.held[0] > straight.held[0] * 2, "backtracking/grow brush width")

func _nested_capture() -> void:
	var b := Board.new(Vector2(384, 384), 16, 2)
	_line(b, Vector2i(1, 1), Vector2i(22, 1))
	_line(b, Vector2i(22, 1), Vector2i(22, 22))
	_line(b, Vector2i(22, 22), Vector2i(1, 22))
	_line(b, Vector2i(1, 22), Vector2i(1, 1))
	for y in range(2, 22):
		for x in range(2, 22):
			b._claim(b.tile_index(Vector2i(x, y)), 1, 2, false)
	_line(b, Vector2i(3, 3), Vector2i(20, 3))
	_line(b, Vector2i(20, 3), Vector2i(20, 20))
	_line(b, Vector2i(20, 20), Vector2i(3, 20))
	_line(b, Vector2i(3, 20), Vector2i(3, 3))
	check(b.cells[b.tile_index(Vector2i(9, 9))] & Board.OWNER == 1
			and b.cells[b.tile_index(Vector2i(2, 9))] & Board.OWNER == 2, "large new loop picked the outside ring")

func _replication() -> void:
	var b := Board.new(Vector2(1480, 840), 16, 2)
	var colors := PackedColorArray([Color.CORAL, Color.CYAN])
	var view := View.new()
	var opening := b.snapshot(true, colors)
	check(view.apply_state(opening), "full init")
	b.stroke(0, Vector2(10, 10), Vector2(230, 140), 22, 1)
	var first := b.snapshot(false, colors)
	check(not first.chunks.is_empty() and first.chunks.size() < 16, "stroke should send local chunk changes")
	check(view.apply_state(first) and view.apply_state(first), "patch and duplicate")
	check(view.apply_state(opening) and view.version == first.revision, "old full snapshot rolled back paint")
	b.stroke(1, Vector2(30, 500), Vector2(140, 650), 22, 1)
	b.snapshot(false, colors)
	b.stroke(0, Vector2(1000, 500), Vector2(1120, 700), 22, 2)
	check(not view.apply_state(b.snapshot(false, colors)), "missed version was accepted")
	check(view.apply_state(b.snapshot(true, colors)) and view.version == b.revision, "full recovery")
	view.free()

func _withdrawal_and_ranks() -> void:
	var court := Court.new()
	court.configure(Settings)
	court.reset_court(7, 9)
	var mode := Mode.new(Settings, 10)
	mode.start(court, 33)
	var distinct := {}
	for tint in mode.colors:
		distinct[tint] = true
	check(distinct.size() == 10 and mode.standings()[9].rank == 1, "ten unique seat colours and shared initial rank")
	var line_start := Vector2(320, 144)
	var line_end := Vector2(480, 144)
	mode._on_segment(0, line_start, line_end, 22)
	var initial := mode.board.scores[0]
	mode.withdraw_seat(0)
	mode._on_segment(0, line_end, Vector2(480, 240), 22)
	check(initial > 0 and mode.board.scores[0] == initial, "withdrawn participant added more paint")
	mode.before_step(court, DT, 150.0, 30.0)
	mode._on_segment(1, line_start, line_end, 22)
	var rows := mode.standings()
	check(mode.board.scores[0] == 0 and rows[0].seat == 1 and rows[0].score == initial * 2
			and rows[1].rank == 2 and rows[9].rank == 2, "abandoned land still transfers its original face value")
	court.free()

func _seats_and_bots() -> void:
	var extended := OS.get_cmdline_user_args().has("--long")
	for level in 3:
		var court := Court.new()
		court.configure(Settings)
		court.reset_court(71, 6)
		var mode := Mode.new(Settings, 7)
		mode.start(court, 155)
		var bots: Array[RefCounted] = []
		var launches := PackedInt32Array()
		launches.resize(7)
		var cooldown := PackedFloat32Array()
		cooldown.resize(7)
		for seat in range(1, 7):
			var bot := mode.make_bot(seat, level, 1000 + seat, Settings)
			bots.append(bot)
			bot.released.connect(func(dir: Vector2, power: float, charge: float):
				cooldown[seat] = Settings.cooldown_seconds
				launches[seat] += 1
				court.launch_seat(seat, dir, power * Settings.max_speed * (1.0 + Settings.charge_bonus * charge)))
		var duration := 10800 if extended else 540
		var start_time := Time.get_ticks_msec()
		for step in duration:
			var t := step / 60.0
			mode.before_step(court, DT, t, 180.0 - t)
			for j in bots.size():
				cooldown[j + 1] -= DT
				bots[j].step(DT, court, cooldown[j + 1] <= 0.0, 0, Vector2(1000, 650))
			court.step(DT)
		for seat in range(1, 7):
			check(mode.board.scores[seat] > 0 and launches[seat] > 0, "inactive AI %d/%d" % [level, seat])
		mode.before_step(court, DT, 150.0, 30.0)
		check(mode.award == 2 and not court.ice, "double phase must leave floor friction unchanged")
		mode.before_step(court, DT, 180.0, 0.0)
		var score := mode.board.revision
		mode._on_segment(0, Vector2.ZERO, Vector2(120, 120), 22)
		check(mode.finished() and score == mode.board.revision, "timeout must freeze paint")
		print("Paint AI ", level, " ticks=", duration, " scores=", mode.board.scores, " loops=", mode.board.loops,
				" simulation_ms=", Time.get_ticks_msec() - start_time)
		court.free()
