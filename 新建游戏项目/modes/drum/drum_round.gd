extends RefCounted

const Tuning := preload("res://modes/drum/drum_tuning.gd")

var config: Tuning
var round_seconds: int
var ticks_per_second: int
var tick: int = 0
class PlayerScore:
	var score: int = 0
	var combo: int = 0
	var best_combo: int = 0
	var launches: int = 0
	var next_launch_tick: int = 0

var seats: Array[PlayerScore] = []

# Convenience accessors for the local player's camera HUD and previous solo callers.
var score: int:
	get: return seats[0].score
var combo: int:
	get: return seats[0].combo
var best_combo: int:
	get: return seats[0].best_combo
var has_launched: bool:
	get: return seats[0].launches > 0
var next_launch_tick: int:
	get: return seats[0].next_launch_tick


func _init(tuning: Tuning, physics_rate: int, seat_count: int = 1) -> void:
	config = tuning
	round_seconds = tuning.round_seconds
	ticks_per_second = physics_rate
	for i in maxi(1, seat_count):
		seats.append(PlayerScore.new())


func advance_tick() -> void:
	if not finished():
		tick += 1


func seconds_left() -> int:
	return ceili(float(round_seconds * ticks_per_second - tick) / ticks_per_second)


func is_ice() -> bool:
	return tick >= (round_seconds - config.ice_seconds) * ticks_per_second


func finished() -> bool:
	return tick >= round_seconds * ticks_per_second


func can_launch(seat: int = 0) -> bool:
	return seat >= 0 and seat < seats.size() and not finished() and tick >= seats[seat].next_launch_tick


func begin_launch(seat: int = 0) -> bool:
	if not can_launch(seat):
		return false
	var player := seats[seat]
	player.launches += 1
	player.combo = 0
	player.next_launch_tick = tick + ceili(config.cooldown_seconds * ticks_per_second)
	return true


# The court reports one impact after genuine approach and separation.
func record_hit(seat: int = 0) -> int:
	if seat < 0 or seat >= seats.size() or seats[seat].launches == 0 or finished():
		return 0
	var player := seats[seat]
	player.combo += 1
	player.best_combo = maxi(player.best_combo, player.combo)
	var points := config.points_per_hit * player.combo
	if is_ice():
		points *= config.ice_multiplier
	player.score += points
	return points


func standings() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for seat in seats.size():
		rows.append({"seat": seat, "name": "奶蛙" if seat == 0 else "人机 %d" % seat,
				"score": seats[seat].score, "best_combo": seats[seat].best_combo})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.score == b.score:
			return a.seat < b.seat
		return a.score > b.score)
	var previous_score := -1
	var rank := 0
	for index in rows.size():
		if rows[index].score != previous_score:
			rank = index + 1
			previous_score = rows[index].score
		rows[index]["rank"] = rank
	return rows
