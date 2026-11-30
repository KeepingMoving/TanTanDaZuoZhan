extends RefCounted
## A tile stores its owner, its award at capture time and whether the owner drove over it.
## The empty extra border lets exterior flood fills escape through every map edge.

const OWNER := 31
const DOUBLE := 32
const TRAIL := 64
const OBSTACLE := 128
const CHUNK := 8
const Layout := preload("res://arena/arena_layout.gd")

var size: Vector2i
var extent: Vector2
var cell_size: int
var stride: int
var cells := PackedByteArray()
var scores := PackedInt32Array()
var held := PackedInt32Array()
var loops := PackedInt32Array()
var revision := 0

var _rim := PackedByteArray()
var _visited := PackedInt32Array()
var _queue := PackedInt32Array()
var _neighbors := PackedInt32Array()
var _ring := PackedInt32Array()
var _stamp := 0
var _dirty: Dictionary[int, bool] = {}
var _published := 0
var _chunks_wide: int
var _last_patch: Dictionary = {}


func _init(court_size: Vector2, width: int, seats: int, outline: PackedVector2Array = PackedVector2Array()) -> void:
	cell_size = width
	extent = court_size
	size = Vector2i((extent / float(width)).ceil())
	stride = size.x + 2
	var count := stride * (size.y + 2)
	cells.resize(count)
	_rim.resize(count)
	_visited.resize(count)
	_queue.resize(count)
	_neighbors = PackedInt32Array([-stride, 1, stride, -1])
	_ring = PackedInt32Array([-stride, 1 - stride, 1, 1 + stride, stride, stride - 1, -1, -1 - stride])
	for x in stride:
		_rim[x] = 1
		_rim[count - 1 - x] = 1
	for y in size.y + 2:
		_rim[y * stride] = 1
		_rim[y * stride + stride - 1] = 1
	if not outline.is_empty():
		for y in size.y:
			for x in size.x:
				var tile := Vector2i(x, y)
				var corner := Vector2(tile) * width
				var middle := (corner + (corner + Vector2.ONE * width).min(extent)) * 0.5
				if not Layout.contains_point(middle, outline):
					var index := tile_index(tile)
					cells[index] = OBSTACLE
					_rim[index] = 1
	scores.resize(seats)
	held.resize(seats)
	loops.resize(seats)
	_chunks_wide = ceili(float(size.x) / CHUNK)


func tile_index(tile: Vector2i) -> int:
	return (tile.y + 1) * stride + tile.x + 1


func tile_at(point: Vector2) -> Vector2i:
	return Vector2i((point / float(cell_size)).floor())


func value_at(point: Vector2) -> int:
	var tile := tile_at(point)
	if tile.x < 0 or tile.y < 0 or tile.x >= size.x or tile.y >= size.y:
		return OBSTACLE
	return cells[tile_index(tile)]


func set_obstacle(tile: Vector2i) -> void:
	# Called during map construction. Round props only bounce balls and may disappear.
	cells[tile_index(tile)] = OBSTACLE


func stroke(seat: int, origin: Vector2, destination: Vector2, radius: float, award: int) -> void:
	if origin == destination:
		return
	# Bound each scan to a short subsegment so a long diagonal never scans its whole AABB.
	var pieces := maxi(1, ceili(origin.distance_to(destination) / cell_size))
	var previous := origin
	for n in pieces:
		var tip := origin.lerp(destination, float(n + 1) / pieces)
		_stamp_capsule(seat, previous, tip, radius, award)
		previous = tip


func _stamp_capsule(seat: int, origin: Vector2, tip: Vector2, radius: float, award: int) -> void:
	var lo := tile_at(origin.min(tip) - Vector2.ONE * radius).max(Vector2i.ZERO)
	var hi := tile_at(origin.max(tip) + Vector2.ONE * radius).min(size - Vector2i.ONE)
	var delta := tip - origin
	var length_sq := delta.length_squared()
	var radius_sq := radius * radius
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var id := tile_index(Vector2i(x, y))
			if cells[id] & (TRAIL | OWNER) == (TRAIL | (seat + 1)):
				continue
			var corner := Vector2(x, y) * cell_size
			var center := (corner + (corner + Vector2.ONE * cell_size).min(extent)) * 0.5
			var along := clampf((center - origin).dot(delta) / length_sq, 0.0, 1.0)
			if center.distance_squared_to(origin + along * delta) <= radius_sq:
				trace_cell(seat, id, award)


func trace_cell(seat: int, index: int, award: int) -> void:
	# Closing a loop is a topology change even when this was already owned fill.
	var ink := TRAIL | (seat + 1)
	if cells[index] == OBSTACLE or cells[index] & (TRAIL | OWNER) == ink:
		return
	_claim(index, seat, award, true)
	var walls := 0
	for i in 8:
		if cells[index + _ring[i]] & (TRAIL | OWNER) == ink:
			walls |= 1 << i
	# A single uninterrupted arc of neighbouring ink cannot divide the open pixels.
	var starts := walls & ~(((walls << 1) & 255) | (walls >> 7))
	if starts & (starts - 1):
		_capture_new_pockets(seat, index, award)


func _claim(index: int, seat: int, award: int, direct: bool) -> void:
	var old := cells[index]
	if old == OBSTACLE:
		return
	var old_owner := (old & OWNER) - 1
	if old_owner == seat:
		if not direct or old & TRAIL:
			return
		cells[index] = old | TRAIL
	else:
		if old_owner >= 0:
			scores[old_owner] -= 2 if old & DOUBLE else 1
			held[old_owner] -= 1
		cells[index] = (seat + 1) | (TRAIL if direct else 0) | (DOUBLE if award == 2 else 0)
		scores[seat] += award
		held[seat] += 1
	revision += 1
	@warning_ignore("integer_division")
	var chunk := (index % stride - 1) / CHUNK + (index / stride - 1) / CHUNK * _chunks_wide
	_dirty[chunk] = true


func _capture_new_pockets(seat: int, center: int, award: int) -> void:
	# Before the last tile was drawn, its free four-neighbours were all connected
	# through it. Only a split of that one region can create a fresh enclosure.
	var ink := (seat + 1) | TRAIL
	var seeds := PackedInt32Array()
	for offset in _neighbors:
		if cells[center + offset] & (OWNER | TRAIL) != ink:
			seeds.append(center + offset)
	if seeds.size() < 2:
		return
	_stamp += 1
	var outside := false
	var enclosed: Array[PackedInt32Array] = []
	for seed in seeds:
		if _visited[seed] == _stamp:
			continue
		var head := 0
		var tail := 1
		_queue[0] = seed
		_visited[seed] = _stamp
		var escaped := false
		while head < tail:
			var id := _queue[head]
			head += 1
			if _rim[id]:
				escaped = true
				break
			for offset in _neighbors:
				var next := id + offset
				if _visited[next] == _stamp:
					continue
				if cells[next] & (OWNER | TRAIL) == ink:
					continue
				_visited[next] = _stamp
				_queue[tail] = next
				tail += 1
			# Most close approaches reunite one or two cells away.
			if (head & 7) == 1 and enclosed.is_empty() and not outside:
				var connected := true
				for other in seeds:
					if _visited[other] != _stamp:
						connected = false
						break
				if connected:
					return
		if escaped:
			outside = true
			# This entire partial search connects to the exterior. Subsequent
			# searches must still be able to walk through its marked cells.
			for i in tail:
				_visited[_queue[i]] = 0
		else:
			enclosed.append(_queue.slice(0, tail))
	if enclosed.is_empty() or (not outside and enclosed.size() == 1):
		return
	# A new boundary wholly inside old ink subdivides the previous interior.
	# Keep its surrounding component untouched; captured cells never become barriers.
	if not outside:
		enclosed.remove_at(_surrounding_pocket(enclosed))
	var painted_area := false
	for pocket in enclosed:
		for index in pocket:
			if cells[index] != OBSTACLE:
				painted_area = true
				_claim(index, seat, award, false)
	if painted_area:
		loops[seat] += 1


func _surrounding_pocket(pockets: Array[PackedInt32Array]) -> int:
	# A nearly wall-to-wall inner loop can cover more cells than the ring outside it.
	# Preserve the component spanning the old perimeter in that case.
	var bounds: Array[Rect2i] = []
	var overall := Rect2i()
	var largest := 0
	for i in pockets.size():
		var lo := size + Vector2i.ONE
		var hi := Vector2i.ZERO
		for index in pockets[i]:
			@warning_ignore("integer_division")
			var point := Vector2i(index % stride, index / stride)
			lo = lo.min(point)
			hi = hi.max(point)
		var region := Rect2i(lo, hi - lo + Vector2i.ONE)
		bounds.append(region)
		overall = region if i == 0 else overall.merge(region)
		if pockets[i].size() > pockets[largest].size():
			largest = i
	for i in bounds.size():
		if bounds[i] == overall:
			return i
	return largest


func snapshot(full: bool, colors: PackedColorArray) -> Dictionary:
	if full:
		return {"full": true, "revision": revision, "base": -1, "size": size, "extent": extent,
				"cell_size": cell_size, "cells": cells.duplicate(), "colors": colors}
	if _published == revision and not _last_patch.is_empty():
		return _last_patch
	var chunks := {}
	for key in _dirty:
		@warning_ignore("integer_division")
		var origin := Vector2i(key % _chunks_wide, key / _chunks_wide) * CHUNK
		var payload := PackedByteArray()
		for y in mini(CHUNK, size.y - origin.y):
			var start := tile_index(origin + Vector2i(0, y))
			payload.append_array(cells.slice(start, start + mini(CHUNK, size.x - origin.x)))
		chunks[key] = payload
	_last_patch = {"full": false, "revision": revision, "base": _published, "chunks": chunks}
	_published = revision
	_dirty.clear()
	return _last_patch
