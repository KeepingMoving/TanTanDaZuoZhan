extends SceneTree
## Run with --headless --script res://tests/test_arena_audio.gd.
const Match := preload("res://network/hosted_drum_match.gd")
const Remote := preload("res://network/remote_drum_play.gd")
const Court := preload("res://arena/drum_court.gd")
const Hud := preload("res://ui/drum_hud.gd")
const Field := preload("res://items/pickup_field.gd")
const Tuning := preload("res://modes/drum/drum_tuning.tres")
const STEP := 1.0 / 60.0

class ListeningHud extends Hud:
	var pickups: Array[StringName] = []
	var bumps := 0
	var unscored_beats := 0
	var scored_beats := 0

	func ball_bump(closing_speed: float) -> void:
		if closing_speed > 0.0:
			bumps += 1
		super(closing_speed)

	func show_pickup(kind: StringName) -> void:
		pickups.append(kind)
		super(kind)

	func local_drum_hit() -> void:
		unscored_beats += 1
		super()

	func hit_feedback(combo: int, points: int) -> void:
		scored_beats += 1
		super(combo, points)

var failures := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _check(passed: bool, detail: String) -> void:
	if not passed:
		failures.append(detail)

func _drop(court: Court, kind: StringName, seat: int) -> void:
	var drop := Field.Drop.new()
	drop.kind = kind
	drop.position = court.position_of(seat)
	drop.expires_at = 1000.0
	court.pickups.drops.append(drop)

func _run() -> void:
	var host := Match.new(Tuning, 3, 14)
	host.ready_ticks = 0
	host.set_roster(PackedStringArray(["甲", "乙", "丙"]))
	var court := Court.new()
	root.add_child(court)
	court.configure(Tuning)
	var hud := ListeningHud.new()
	root.add_child(hud)
	var remote := Remote.new(null, court, hud)
	var initial := host.snapshot()
	var info := {"id":"audio-test", "seat":1, "count":3, "snapshot":initial}
	remote.begin(info)
	var field := host.court
	var r: float = Tuning.ball_radius
	field.pickups.drops.clear()
	field.present_ball(0, Vector2(200, 350), Vector2.ZERO, r, 0.0)
	field.present_ball(1, Vector2(610, 350), Vector2.ZERO, r, 0.0)
	field.present_ball(2, Vector2(610 - 2 * r - 1, 350), Vector2.RIGHT * 600.0, r, 0.0)
	host.advance(STEP)
	var pair := host.snapshot()
	remote.accept(pair)
	remote.accept(pair)
	remote.accept(initial)
	_check(hud.bumps == 1, "one collision should reach the struck player once despite duplicate/old packets")
	info.snapshot = pair
	remote.begin(info)
	_check(hud.bumps == 1, "reconnecting replayed a previous collision")
	field.present_ball(1, Vector2(440, 300), Vector2.ZERO, r, 0.0)
	field.present_ball(0, Vector2(610, 350), Vector2.ZERO, r, 0.0)
	field.present_ball(2, Vector2(610 - 2 * r - 1, 350), Vector2.RIGHT * 600.0, r, 0.0)
	host.advance(STEP)
	remote.accept(host.snapshot())
	_check(hud.bumps == 1, "a collision between two other seats sounded like a personal hit")
	field.present_ball(1, Vector2(r + 1, 180), Vector2.LEFT * 600.0, r, 0.0)
	host.advance(STEP)
	remote.accept(host.snapshot())
	_check(hud.bumps == 1, "a wall bounce used the player-on-player sound")
	field.present_ball(1, Vector2(390, 350), Vector2.ZERO, r, 0.0)
	field.present_ball(0, Vector2(390 - 2 * r - 0.1, 350), Vector2.RIGHT * 38, r, 0.0)
	host.advance(STEP)
	remote.accept(host.snapshot())
	_check(hud.bumps == 2, "a slow graze should still produce a quiet collision")

	var approach := field.drum_positions[0] - Vector2.RIGHT * (field.drum_radius + r + 1.0)
	field.present_ball(1, approach, Vector2.RIGHT * 600, r, 0.0)
	host.advance(STEP)
	remote.accept(host.snapshot())
	_check(hud.unscored_beats == 1 and hud.scored_beats == 0, "a pre-launch drum hit should sound without awarding points")
	field.present_ball(1, approach - Vector2.RIGHT * 10.0, Vector2.ZERO, r, 0.0)
	host.advance(STEP)
	host.submit_shot(1, Vector2.RIGHT, 1.0, 1.0)
	for tick in 3:
		host.advance(STEP)
	remote.accept(host.snapshot())
	_check(hud.scored_beats == 1 and hud.unscored_beats == 1, "a scoring drum should have just one musical hit")

	field.present_ball(0, Vector2(200, 350), Vector2.ZERO, r, 0.0)
	field.present_ball(1, Vector2(370, 340), Vector2.ZERO, r, 0.0)
	_drop(field, Field.GROW, 1)
	host.advance(STEP)
	var first_drop := host.snapshot()
	remote.accept(first_drop)
	_drop(field, Field.GROW, 1)
	host.advance(STEP)
	_drop(field, Field.SPEED, 1)
	_drop(field, Field.SPEED, 0)
	host.advance(STEP)
	var refresh := host.snapshot()
	remote.accept(refresh)
	remote.accept(refresh)
	_check(hud.pickups == [&"grow", &"grow", &"speed"], "pickup kind, refresh at full duration, seat attribution or deduplication failed: %s" % [hud.pickups])
	info.snapshot = refresh
	remote.begin(info)
	_check(hud.pickups.size() == 3, "reconnect replayed a pickup")
	var legacy_start := initial.duplicate(true)
	legacy_start.erase("cues")
	info.snapshot = legacy_start
	remote.begin(info)
	var legacy_pickup := first_drop.duplicate(true)
	legacy_pickup.erase("cues")
	remote.accept(legacy_pickup)
	remote.accept(legacy_pickup)
	_check(hud.pickups.size() == 4 and hud.pickups.back() == Field.GROW, "legacy duration snapshots lost or repeated a pickup")
	host.dispose()
	court.free()
	hud.free()
	for failure in failures:
		printerr(failure)
	print("ARENA_AUDIO_ERRORS=", failures.size())
	quit(0 if failures.is_empty() else 1)
