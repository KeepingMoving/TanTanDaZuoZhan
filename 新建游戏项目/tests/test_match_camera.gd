extends SceneTree
## Measure the rendered ball in window pixels; the web canvas may be denser than CSS.

const Game := preload("res://app/drum_game.gd")
const LobbyFixture := preload("res://tests/lobby_fixture.gd")
var failures := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game: Game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	game.account.storage = "user://test_runs/camera_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	game.get_node("GameMusic")._waiting_for_gesture = true
	LobbyFixture.open(self, game)
	await process_frame
	await process_frame
	game.court.reset_court(0, 5, 3)
	for css_size: Vector2i in [Vector2i(1152, 648), Vector2i(360, 670), Vector2i(390, 844),
			Vector2i(320, 900), Vector2i(670, 360), Vector2i(360, 670), Vector2i(1350, 760)]:
		# Exercise the same stretch transform at native and capped touch canvas densities.
		var density := 1.5 if css_size.y > css_size.x else 1.0
		root.size = Vector2i(Vector2(css_size) * density)
		await process_frame
		await process_frame
		var center := game.court.court_size * 0.5
		var radius := game.court.radius_of(0)
		game.court.present_ball(0, center, Vector2.ZERO, radius, 0.0)
		game._frame_court(0, true)
		game.camera.force_update_scroll()
		var screen_transform := root.get_stretch_transform() * root.canvas_transform
		var diameter := screen_transform.basis_xform(Vector2.RIGHT * radius * 2.0).length() / density
		var view := game.get_viewport_rect().size
		var visible := view / game.camera.zoom
		print("%s CSS | ball %.1f px | visible %.0f x %.0f world" % [css_size, diameter, visible.x, visible.y])
		if css_size.y > css_size.x:
			_check(diameter >= 37.0 and diameter <= 49.0, "phone ball diameter: %s" % css_size)
			_check(visible.x >= 359.5, "not enough court visible to aim")
			game.court.present_ball(0, center, Vector2.RIGHT * game.tuning.max_speed, radius, 0)
			game._frame_court(0, true)
			_check(game.camera.zoom.x < view.x / visible.x, "camera must pull back at speed")
			for tip: Vector2 in [game.court.geometry.points[2], game.court.geometry.points[6]]:
				var edge := center.lerp(tip, 0.90)
				_check(game.court.geometry.contains_disk(edge, radius), "edge fixture outside star")
				game.court.present_ball(0, edge, Vector2.ZERO, radius, 0)
				game._frame_court(1.0 / 60.0, false)
				game.camera.force_update_scroll()
				var ball_bounds := Rect2(edge - Vector2.ONE * radius, Vector2.ONE * radius * 2)
				_check(Rect2(Vector2.ZERO, view).encloses(root.canvas_transform * ball_bounds),
					"following a distant respawn near the rail clipped the ball")
		elif css_size.x >= 1100:
			_check(diameter >= 43.5 and diameter < 53.0, "desktop framing changed")
	root.size = Vector2i(540, 1005)
	game.court.reset_court(0, 5, 1)
	game.hud.show_play(1)
	game.hud.set_online_seat(0)
	var rows: Array[Dictionary] = []
	for seat in 6:
		rows.append({"seat": seat, "rank": seat + 1, "score": 6 - seat, "name": "玩家%d" % seat, "best_combo": 1})
	game.hud.update_standings(rows)
	await process_frame
	await process_frame
	var radius := game.court.radius_of(0)
	var corner := Vector2(game.court.court_size.x - radius, radius)
	game.court.present_ball(0, corner, Vector2.ZERO, radius, 0.0)
	game._frame_court(0, true)
	game.camera.force_update_scroll()
	var footprint := Rect2(corner - Vector2.ONE * radius, Vector2.ONE * 2.0 * radius)
	_check(not game.hud._ranking.get_global_rect().intersects(root.canvas_transform * footprint),
		"portrait standings obscure the ball at the upper right rail")
	for message in failures:
		push_error(message)
	if failures.is_empty():
		print("PASS desktop and portrait framing, rotation, full-speed pullback and edge recovery")
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)


func _check(ok: bool, reason: String) -> void:
	if not ok:
		failures.append(reason)
