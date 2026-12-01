extends SceneTree
## Headless regression. With a real renderer, -- --capture=<file.png> captures all skins.
const Catalog := preload("res://cosmetics/catalog.tres")
const CatalogModel := preload("res://cosmetics/catalog.gd")
const Match := preload("res://network/hosted_drum_match.gd")
const Tuning := preload("res://modes/drum/drum_tuning.tres")
const BallView := preload("res://ball/milk_ball.gd")
const DT := 1.0 / 60.0
var failures := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_catalog()
	_bot_skin_draw()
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
	var skins := PackedStringArray(["milk_frog", "chubby", "bean_bun", "whale_girl", "doudou", "baobao", "haha", "jiji", "mimi", "wawa", "milk_mouse", "milk_kun", "kunkun", "daodun"])
	for id in skins:
		check(BallView.CourtSkins.has_animation(id), "missing court portrait: " + id)
		if id != Catalog.DEFAULT_SKIN:
			var path := Catalog.item(id).portrait_path
			check(not path.is_empty() and not ResourceLoader.has_cached(path), "unseen skin loads on first display: " + id)
	check(Catalog.ids("skin") == skins, "skin display order")
	check(Catalog.ids("trail").slice(0, 3) == PackedStringArray(["basic", "stars", "comet"]), "built-in trail display order")
	check(Catalog.ids("impact").slice(0, 2) == PackedStringArray(["tap", "prism"]), "built-in contact effect display order")
	for id: String in ["comet", "prism"]:
		var template := load("res://cosmetics/products/%s.tres" % id) as CatalogModel.Product
		check(template != null and template == Catalog.item(id), "shop registers the editable " + id + " product")
	var listed_effects := {}
	for slot: String in ["trail", "impact"]:
		for id in Catalog.ids(slot):
			var product := Catalog.item(id)
			check(product != null and product.slot == slot and product.id == id, "accessible effect in matching slot " + id)
			if product == null:
				continue
			check(not listed_effects.has(id) and not product.label.strip_edges().is_empty() and product.price >= 0,
					"unique effect with a display name and price " + id)
			listed_effects[id] = true
			var recipe := product.vfx
			check(recipe != null and recipe.trigger == (0 if slot == "trail" else 1), "matching VFX recipe " + id)
	check(Catalog.item("missing") == null, "missing product")
	check(Catalog.starter_ids() == ["milk_frog", "chubby", "bean_bun", "basic", "tap"], "starter grants")
	check(Catalog.item("basic").price == 0 and Catalog.item("stars").price == 80, "trail prices")
	var atlas_paths := {}
	var court_sheet := Image.load_from_file(ProjectSettings.globalize_path("res://ball/court_skins.webp"))
	for id in skins:
		var product := Catalog.item(id)
		if product == null:
			check(false, "missing skin %s" % id)
			continue
		check(product.price == (0 if product.starter else 120) and not product.label.is_empty(), "product %s" % id)
		var portrait := product.portrait as AtlasTexture
		if portrait == null or portrait.atlas == null:
			check(false, "missing portrait %s" % id)
			continue
		var path := portrait.atlas.resource_path
		check(not atlas_paths.has(path), "duplicate art %s" % id)
		atlas_paths[path] = true
		if id != "milk_frog":
			var size := portrait.atlas.get_size()
			check(minf(size.x, size.y) > 0 and maxf(size.x, size.y) == 512, "mobile texture import %s" % id)
		check(portrait.region.has_area() and Rect2(Vector2.ZERO, portrait.atlas.get_size()).encloses(portrait.region), "atlas bounds %s" % id)
		var frame := BallView.CourtSkins.get_frame_texture(id, 0) as AtlasTexture
		if frame == null or court_sheet == null:
			check(false, "missing court image " + id)
			continue
		var original := Image.load_from_file(ProjectSettings.globalize_path(path))
		if original == null:
			check(false, "missing original skin " + id)
			continue
		var imported := Vector2i(portrait.atlas.get_size())
		original.resize(imported.x, imported.y, Image.INTERPOLATE_LANCZOS)
		var reference := original.get_region(Rect2i(portrait.region))
		var court := court_sheet.get_region(Rect2i(frame.region))
		# Compare both silhouette and painted pixels, ignoring transparent RGB.
		for image: Image in [reference, court]:
			image.convert(Image.FORMAT_RGBA8)
			image.premultiply_alpha()
			image.resize(32, 32, Image.INTERPOLATE_LANCZOS)
		var error: float = reference.compute_image_metrics(court, false)["mean"]
		check(error < 3.0, "court portrait differs from shop art %s (mean error %.2f/255)" % [id, error])
	check(Catalog.finish_reward == 20, "configured completion reward")

func _bot_skin_draw() -> void:
	var catalog := CatalogModel.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1067
	var player := Catalog.item("milk_frog")
	var rivals := Catalog.ids("skin")
	rivals.remove_at(rivals.find(player.id))
	var round_of_skins := Catalog.draw_bot_skins(rivals.size(), player.id, rng)
	round_of_skins.sort()
	rivals.sort()
	check(round_of_skins == rivals, "each listed rival skin is drawn exactly once before repeats")
	catalog.products.append(Catalog.item("stars"))
	check(catalog.draw_bot_skins(3, player.id, rng).is_empty(), "trail-only catalog has no skin candidates")
	catalog.products.append(player)
	check(catalog.draw_bot_skins(3, player.id, rng) == PackedStringArray([player.id, player.id, player.id]),
			"single available skin fills every requested seat")
	var future := CatalogModel.Product.new()
	future.id = "future_skin_fixture"
	catalog.products.append(future)
	catalog.products.append(Catalog.item("mimi"))
	check(catalog.draw_bot_skins(0, player.id, rng).is_empty(), "solo practice has no bot outfits")
	var state := rng.state
	var draws := catalog.draw_bot_skins(8, player.id, rng)
	if draws.size() != 8:
		check(false, "small catalog must still dress all eight bots")
		return
	for start in [0, 3, 6]:
		var pair := draws.slice(start, start + 2)
		check(pair.has(future.id) and pair.has("mimi"), "new catalog skin and existing rival skin used before any repeat")
	check(draws[2] == player.id and draws[5] == player.id, "use the player's skin after using all alternatives")
	rng.state = state
	check(draws == catalog.draw_bot_skins(8, player.id, rng), "same RNG state reproduces the draw")
	var future_trail := CatalogModel.Product.new()
	future_trail.id = "future_trail_fixture"
	future_trail.slot = "trail"
	catalog.products.append(future_trail)
	var trails := catalog.draw_bot_trails(6, rng)
	for start in [0, 2, 4]:
		var batch := trails.slice(start, start + 2)
		check(batch.has("stars") and batch.has(future_trail.id), "new trails participate in every complete draw")
	var future_impact := CatalogModel.Product.new()
	future_impact.id = "future_impact_fixture"
	future_impact.slot = "impact"
	catalog.products.append(future_impact)
	catalog.products.append(Catalog.item("prism"))
	var impacts := catalog.draw_bot_impacts(2, rng)
	check(impacts.has("prism") and impacts.has(future_impact.id), "new impact joins independent draw")

func _presentation() -> void:
	var ball := BallView.new()
	ball.reset(Vector2.ZERO, 22.0)
	ball.set_outfit("chubby", "stars")
	ball.identity_color = Color.TEAL
	for i in 32:
		ball.advance(Vector2.RIGHT * 22 * (i + 1), Vector2.RIGHT * 1320, DT)
	check(ball.skin_id == "chubby" and ball.vfx.particle_count() > 0 and ball.vfx.particle_count() <= ball.vfx.capacity,
			"star trail must be visible and bounded")
	for i in 20:
		ball.advance(ball.position, Vector2.ZERO, DT)
	check(ball.vfx.particle_count() == 0, "stars must expire at rest")
	ball.reset(Vector2(128, 77), 66.0)
	check(ball.skin_id == "chubby" and ball.trail_id == "stars" and ball.identity_color == Color.TEAL,
			"respawn should preserve outfit and player color")
	ball.set_outfit("stars", "chubby")
	check(ball.skin_id == "milk_frog" and ball.trail_id == "basic", "wrong slot falls back")
	ball.free()

func _equivalent_rounds(mode: String) -> void:
	var bare := Match.new(Tuning, 3, 4179, 60, mode)
	var dressed := Match.new(Tuning, 3, 4179, 60, mode)
	var skins := Catalog.ids("skin")
	var outfit_groups := ceili(skins.size() / 3.0)
	for i in 180 * outfit_groups:
		if i % 180 == 0:
			for seat in 3:
				var index := floori(i / 180.0) * 3 + seat
				dressed.court.set_seat_outfit(seat, skins[index % skins.size()], "stars")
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
	var skins := Catalog.ids("skin")
	var columns := ceili(sqrt(skins.size()))
	var rows := ceili(float(skins.size()) / columns)
	var card_size := Vector2i(250, 220)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = card_size * Vector2i(columns, rows)
	var gallery := Node2D.new()
	root.add_child(gallery)
	var background := ColorRect.new()
	background.color = Color("#b8dece")
	background.size = Vector2(root.size)
	gallery.add_child(background)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans CJK SC", "Droid Sans Fallback"])
	font.font_weight = 700
	for i in skins.size():
		var product := Catalog.item(skins[i])
		var card := ColorRect.new()
		var row := floori(float(i) / columns)
		var row_count := mini(columns, skins.size() - row * columns)
		var offset_x := 0.5 * (columns - row_count)
		card.position = Vector2(card_size) * Vector2((i % columns) + offset_x, row)
		card.size = Vector2(card_size)
		card.color = product.preview_color
		gallery.add_child(card)
		var ball := BallView.new()
		card.add_child(ball)
		ball.set_outfit(product.id, "basic")
		ball.reset(Vector2(125, 93), 77.0)
		var label := Label.new()
		card.add_child(label)
		label.text = product.label
		label.position = Vector2(0, 174)
		label.size = Vector2(250, 42)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font", font)
		label.add_theme_font_size_override("font_size", 22)
		label.add_theme_color_override("font_color", Color("#254b44"))
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(path) == OK, "could not write gallery")
	gallery.free()
