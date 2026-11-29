extends RefCounted

const Tuning := preload("res://modes/drum/drum_tuning.gd")

var config: Tuning
var ticks_per_second: int
var tick: int = 0
var score: int = 0
var combo: int = 0
var best_combo: int = 0
var has_launched: bool = false
var next_launch_tick: int = 0


func _init(tuning: Tuning, physics_rate: int) -> void:
	config = tuning
	ticks_per_second = physics_rate


func advance_tick() -> void:
	if not finished():
		tick += 1


func seconds_left() -> int:
	return ceili(float(config.round_seconds * ticks_per_second - tick) / ticks_per_second)


func is_ice() -> bool:
	return tick >= (config.round_seconds - config.ice_seconds) * ticks_per_second


func finished() -> bool:
	return tick >= config.round_seconds * ticks_per_second


func can_launch() -> bool:
	return not finished() and tick >= next_launch_tick


func begin_launch() -> bool:
	if not can_launch():
		return false
	has_launched = true
	combo = 0
	next_launch_tick = tick + ceili(config.cooldown_seconds * ticks_per_second)
	return true


# The court reports one impact after genuine approach and separation.
func record_hit() -> int:
	if not has_launched or finished():
		return 0
	combo += 1
	best_combo = maxi(best_combo, combo)
	var points := config.points_per_hit * combo
	if is_ice():
		points *= config.ice_multiplier
	score += points
	return points
