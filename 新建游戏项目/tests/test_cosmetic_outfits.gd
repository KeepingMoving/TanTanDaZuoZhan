extends SceneTree
## Headless regression. With a real renderer, -- --capture=<file.png> also captures the three skins.
const Catalog := preload("res://cosmetics/catalog.tres")
const Match := preload("res://network/hosted_drum_match.gd")
const Tuning := preload("res://modes/drum/drum_tuning.tres")
const BallView := preload("res://ball/milk_ball.gd")
const DT := 1.0 / 60.0
var failures := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_catalog()
	_presentation()
	for mode in ["drum", "paint", "escape"]:
		_equivalent_rounds(mode)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			await _capture(arg.trim_prefix("--capture="))
	for failure in failures:
		printerr(failure)
	print("COSMETIC_OUTFIT_ERRORS=", failures.size())
	quit(0 if failures.is_empty() else 1)

func check(ok: bool, description: String) -> void:
	if not ok:
		failures.append(description)

func _catalog() -> void:
	check(Catalog.ids("skin") == PackedStringArray(["milk_frog", "chubby", "bean_bun"]), "skin display order")
	check(Catalog.ids("trail") == PackedStringArray(["basic", "stars"]), "trail display order")
	check(Catalog.item("missing") == null, "missing product")
	var prices := {"milk_frog": 0, "chubby": 120, "bean_bun": 180, "basic": 0, "stars": 80}
	for id: String in prices:
		var product := Catalog.item(id)
		check(product.price == prices[id] and not product.label.is_empty(), "product %s" % id)
		if id in ["chubby", "bean_bun"]:
			var portrait := product.portrait as AtlasTexture
			check(portrait.atlas.get_size() == Vector2(512, 512), "mobile texture import %s" % id)
			check(Rect2(Vector2.ZERO, portrait.atlas.get_size()).encloses(portrait.region), "atlas bounds %s" % id)
	check(Catalog.finish_reward == 20, "configured completion reward")

func _presentation() -> void:
	var ball := BallView.new()
	ball.reset(Vector2.ZERO, 22.0)
	ball.set_outfit("chubby", "stars")
	ball.identity_color = Color.TEAL
	for i in 32:
		ball.advance(Vector2.RIGHT * 22 * (i + 1), Vector2.RIGHT * 1320, DT)
	check(ball.skin_id == "chubby" and not ball._stars.is_empty() and ball._stars.size() <= ball.MAX_STARS,
			"star trail must be visible and bounded")
	for i in 20:
		ball.advance(ball.position, Vector2.ZERO, DT)
	check(ball._stars.is_empty(), "stars must expire at rest")
	ball.reset(Vector2(128, 77), 66.0)
	check(ball.skin_id == "chubby" and ball.trail_id == "stars" and ball.identity_color == Color.TEAL,
			"respawn should preserve outfit and player color")
	ball.set_outfit("stars", "chubby")
	check(ball.skin_id == "milk_frog" and ball.trail_id == "basic", "wrong slot falls back")
	ball.free()

func _equivalent_rounds(mode: String) -> void:
	var bare := Match.new(Tuning, 3, 4179, 60, mode)
	var dressed := Match.new(Tuning, 3, 4179, 60, mode)
	dressed.court.set_seat_outfit(0, "chubby", "stars")
	dressed.court.set_seat_outfit(1, "bean_bun", "stars")
	for i in 540:
		for game in [bare, dressed]:
			if i % 91 == 0:
				for seat in 3:
					var aim := Vector2.from_angle(0.037 * i + TAU * seat / 3)
					game.submit_shot(seat, aim, 1.0, 0.25)
			game.advance(DT)
		if i % 30 == 0:
			# Snapshots include radii, cooldowns, positions, scores and modes' full authoritative ledgers.
			check(bare.snapshot() == dressed.snapshot(), "outfit changed rules, %s at tick %d" % [mode, i])
	dressed.court.reset_court(1, 2)
	for ball in dressed.court._balls:
		check(ball.view.skin_id == "milk_frog" and ball.view.trail_id == "basic", "new match inherited previous outfit")
	bare.dispose()
	dressed.dispose()

func _capture(path: String) -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(840, 310)
	var gallery := Node2D.new()
	root.add_child(gallery)
	var background := ColorRect.new()
	background.color = Color("#b8dece")
	background.size = Vector2(840, 310)
	gallery.add_child(background)
	for i in 3:
		var origin := Vector2(107 + 275 * i, 155)
		var ball := BallView.new()
		gallery.add_child(ball)
		ball.set_outfit(Catalog.ids("skin")[i], "basic" if i == 0 else "stars")
		ball.show_badge = false
		ball.reset(origin - Vector2.RIGHT * 70.0, 85.0)
		for step in 9:
			ball.advance(ball.position + Vector2.RIGHT * 14, Vector2.RIGHT * 840, DT)
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(path) == OK, "could not write gallery")
	gallery.free()
