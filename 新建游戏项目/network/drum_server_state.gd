extends RefCounted
## Connection identity, room membership and the frozen order of one drum match.

class Player:
	var nickname := ""
	var quick := false
	var is_bot := false
	var map_revision := 0
	var mode := "drum"
	var account := ""
	var peer := 0
	var token := ""
	var code := ""
	var lobby_seat := -1
	var ready := false
	var match_id := ""
	var match_seat := -1
	var last_seq := 0
	var full_seq := 0
	var full_since := 0.0
	var expires := 0.0
	var result := {}

class Room:
	var mode := "drum"
	var code := ""
	var host: Player
	var members: Array[Player] = []
	var match_id := ""
	var version := 1
	var roster_version := 1

	func ready_to_start(member: Player) -> bool:
		return member.peer != 0 and (member == host or member.ready)

	func roster_changed() -> void:
		version += 1
		roster_version = version

	func free_seat() -> int:
		var used := {}
		for member in members:
			used[member.lobby_seat] = true
		var seat := 0
		while used.has(seat):
			seat += 1
		return seat

class Game:
	var quick := false
	var mode := "drum"
	var id := ""
	var code := ""
	var seats: Array[Player] = []
	var appearances: Array[Dictionary] = []
	var completed_early := {}
	var sim: RefCounted
	var frame_tick := 0
	var last_motion_tick := 0
	var sent_launch_revision := 0
	var sent_paint_revision := 0

	func status_snapshot(full: bool = true) -> Dictionary:
		var frame: Dictionary = sim.snapshot(full)
		frame["id"] = id
		if full:
			frame["appearances"] = appearances.duplicate(true)
			var bots := PackedInt32Array()
			for seat in seats.size():
				if seats[seat].is_bot:
					bots.append(seat)
			frame["bot_seats"] = bots
		var disconnected := PackedInt32Array()
		var withdrawn := PackedInt32Array()
		var last_seq := PackedInt32Array()
		for seat in seats.size():
			var member := seats[seat]
			last_seq.append(member.last_seq)
			if member.match_id != id:
				if not completed_early.has(seat):
					withdrawn.append(seat)
			elif member.peer == 0 and not member.is_bot:
				disconnected.append(seat)
		frame["disconnected"] = disconnected
		frame["withdrawn"] = withdrawn
		frame["last_seq"] = last_seq
		for row: Dictionary in frame.standings:
			if withdrawn.has(row.seat):
				row["status"] = "withdrawn"
			elif disconnected.has(row.seat):
				row["status"] = "disconnected"
		return frame
