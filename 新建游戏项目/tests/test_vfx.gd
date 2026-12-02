extends SceneTree
## Verify authoring and both ends of authoritative collision feedback.
const Emitter := preload("res://vfx/effect_emitter.gd")
const Workshop := preload("res://vfx/effect_workshop.tscn")
const Recipe := preload("res://vfx/effect_recipe.gd")
const Impact := preload("res://vfx/presets/prism_impact.tres")
const Trail := preload("res://vfx/presets/comet_trail.tres")
const Match := preload("res://network/hosted_drum_match.gd")
const Remote := preload("res://network/remote_drum_play.gd")
const Court := preload("res://arena/drum_court.gd")
const Hud := preload("res://ui/drum_hud.gd")
const Tuning := preload("res://modes/drum/drum_tuning.tres")
const STEP := 1.0 / 60.0
var failures := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _check(passed: bool, detail: String) -> void:
	if not passed:
		failures.append(detail)

func _run() -> void:
	_workshop()
	_emitter()
	_contacts()
	_network_replay()
	await _retained_feedback()
	for detail in failures:
		printerr(detail)
	print("VFX_ERRORS=", failures.size())
	quit(0 if failures.is_empty() else 1)

func _retained_feedback() -> void:
	var court := Court.new()
	root.add_child(court)
	court.configure(Tuning)
	court.reset_court(367, 5)
	for participant in court._balls:
		_check(participant.view.vfx.compact, "six-seat court exceeded the multiplayer particle budget")
	court.respawn_seat(0, court.ball_position, 2.0)
	_check(court._balls[0].view.vfx.compact, "respawn discarded the current match particle budget")
	var drum := court._drums[0]
	var idle_material := drum.material
	_check(idle_material != null and idle_material == court._drums[1].material,
		"idle drums should batch with the same material")
	var player := court._balls[0].view
	player.vfx.burst(Impact, player.position)
	court.present_hit(0, 2, 20)
	_check(drum.material == null, "a struck drum must present its bouncing face and expanding ring")
	await process_frame
	_check(player.vfx._batch != null and player.vfx._batch.visible_instance_count == player.vfx.particle_count(),
		"compact burst was not submitted as one visible instance per grain")
	player.vfx.advance(Impact.lifetime + 0.01)
	await process_frame
	_check(player.vfx._batch != null and player.vfx._batch.visible_instance_count == 0,
		"expired compact particles remained in the batch")
	var draws := {"drum": 0, "text": 0, "ball": 0, "rings": 0}
	drum.draw.connect(func(): draws.drum += 1)
	drum._score_text.draw.connect(func(): draws.text += 1)
	player.draw.connect(func(): draws.ball += 1)
	player._rings.draw.connect(func(): draws.rings += 1)
	for frame in 96:
		drum.advance(1.0 / 120)
		player.set_cooldown(1.0 - (frame + 1) / 96.0)
		await process_frame
		if frame == 71:
			_check(drum._score_text.visible and drum._score_text.self_modulate.a < 0.5,
				"fading points disappeared or failed to fade")
	_check(not drum._score_text.visible and draws.drum <= 32 and draws.text <= 1,
		"expired hit kept rebuilding drum or score text: %s" % draws)
	_check(drum.material == idle_material, "settled drum did not return to the idle batch")
	_check(draws.ball <= 1 and draws.rings >= 95, "cooldown should redraw only its rings: %s" % draws)
	drum.show_points(3, 30)
	await process_frame
	_check(drum._score_text.visible and is_equal_approx(drum._score_text.self_modulate.a, 1.0),
		"next hit did not restart the caption")
	court.free()

func _workshop() -> void:
	var workbench := Workshop.instantiate()
	root.add_child(workbench)
	workbench.recipe = Impact
	workbench.duplicate_recipe()
	var copy: Recipe = workbench.recipe
	var initial := Impact.count
	copy.count = 7
	_check(copy != Impact and Impact.count == initial, "editing an independent recipe changed the source")
	workbench.replay()
	workbench._process(0.11)
	for i in 6:
		workbench._process(0.09)
	_check(workbench.particles.particle_count() > 0, "workshop could not preview its editable recipe")
	workbench.recipe = Trail
	workbench._process(0.1)
	_check(workbench.particles.particle_count() > 0, "workshop could not preview a trail")
	workbench.free()

func _emitter() -> void:
	var fx := Emitter.new()
	fx.capacity = 16
	fx.burst(Trail, Vector2.ZERO)
	fx.travel(Impact, Vector2.ZERO, Vector2(100, 0))
	_check(fx.particle_count() == 0, "incorrect trigger spawned particles")
	for i in 50:
		fx.burst(Impact, Vector2.ZERO)
	_check(fx.particle_count() == fx.capacity, "burst cap missed")
	fx.advance(Impact.lifetime + 0.01)
	_check(fx.particle_count() == 0, "expired particles remained active")
	fx.travel(Trail, Vector2.ZERO, Vector2(10000, 0))
	_check(fx.particle_count() == 8, "long-frame trail emission must have a fixed budget")
	fx.clear()
	_check(fx.particle_count() == 0, "clear did not reset the emitter")
	var bright: Recipe = Impact.duplicate()
	bright.glow = 1.5
	fx.burst(bright, Vector2.ZERO)
	_check(is_equal_approx(fx._pool[0].glow, 1.5), "burst lost its configured glow")
	fx.clear()
	fx.travel(Trail, Vector2.ZERO, Vector2(60, 0))
	_check(fx.particle_count() > 0 and is_zero_approx(fx._pool[0].glow), "reused grain leaked glow into existing trail")
	fx.clear()
	fx.capacity = 48
	fx.compact = true
	fx.burst(Impact, Vector2.ZERO)
	_check(fx.particle_count() == ceili(Impact.count * 0.6), "mobile impact lost its burst or ignored its density")
	for i in 12:
		fx.travel(Trail, Vector2.ZERO, Vector2(1000, 0))
	_check(fx.particle_count() == Emitter.MOBILE_PARTICLES_PER_BALL, "mobile effects exceeded their shared per-seat budget")
	fx.free()

func _contacts() -> void:
	var court := Court.new()
	court.configure(Tuning)
	court.reset_court(367, 1)
	var owners: Array[int] = []
	court.impact_resolved.connect(func(seat: int, _at: Vector2, _normal: Vector2): owners.append(seat))
	for target in ["wall", "drum", "ball"]:
		owners.clear()
		court.reset_court(367, 1)
		court.set_seat_outfit(1, "chubby", "comet", "prism")
		var obstacle: Vector2
		match target:
			"wall": obstacle = Vector2(court.court_size.x, 90)
			"drum": obstacle = court.drum_positions[0] - Vector2.RIGHT * court.drum_radius
			"ball":
				court.present_ball(0, Vector2(610, 350), Vector2.ZERO, Tuning.ball_radius, 0.0)
				obstacle = court.position_of(0) - Vector2.RIGHT * Tuning.ball_radius
		court.present_ball(1, obstacle - Vector2.RIGHT * (Tuning.ball_radius + 1.0), Vector2.RIGHT * 600, Tuning.ball_radius, 0.0)
		court.step(STEP)
		_check(owners == [1], "exactly one attributed flash on %s: %s" % [target, owners])
		_check(court._balls[1].view.vfx.particle_count() >= Impact.count, "equipped burst missing on %s" % target)
	court.free()

func _network_replay() -> void:
	var host := Match.new(Tuning, 2, 14)
	host.ready_ticks = 0
	host.set_roster(PackedStringArray(["甲", "乙"]))
	var client := Court.new()
	root.add_child(client)
	client.configure(Tuning)
	var hud := Hud.new()
	root.add_child(hud)
	var remote := Remote.new(null, client, hud)
	var initial := host.snapshot()
	remote.begin({"id":"vfx-match", "count":2, "seat":0, "snapshot":initial})
	var center := Vector2(Tuning.ball_radius + 1.0, 180.0)
	host.court.present_ball(0, center, Vector2.LEFT * 600.0, Tuning.ball_radius, 0.0)
	host.advance(STEP)
	var hit := host.snapshot()
	_check(hit.get("impacts", []).size() == 1, "host did not identify the first collision")
	_check(host.court._balls[0].view.vfx.particle_count() == 0, "dedicated authority allocated particles")
	remote.accept(hit)
	var n := client._balls[0].view.vfx.particle_count()
	_check(n > 0, "remote did not play a fresh collision")
	remote.accept(hit)
	remote.accept(initial)
	_check(client._balls[0].view.vfx.particle_count() == n, "repeated or reordered snapshot replayed the collision")
	remote.begin({"id":"vfx-match", "count":2, "seat":0, "snapshot":hit})
	_check(client._balls[0].view.vfx.particle_count() == 0, "reconnect played a historical collision")
	var serial := int(hit.impacts[0][0]) if hit.has("impacts") else 0
	host.court.present_ball(0, center, Vector2.ZERO, Tuning.ball_radius, 0.0)
	for i in 24:
		host.advance(STEP)
	_check(not host.snapshot().has("impacts"), "host retained stale collisions")
	host.court.present_ball(0, center, Vector2.LEFT * 600.0, Tuning.ball_radius, 0.0)
	host.advance(STEP)
	var next := host.snapshot()
	_check(next.has("impacts") and next.impacts[0][0] > serial, "next collision lacks a fresh serial")
	remote.accept(next)
	_check(client._balls[0].view.vfx.particle_count() > 0, "reconnected client lost a fresh collision")
	host.dispose()
	client.free()
	hud.free()
