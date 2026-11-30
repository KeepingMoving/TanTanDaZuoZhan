extends RefCounted
## Feasible ball centers lie in the inset court and zone, outside expanded solid circles.
const EPS := 0.0004
const Layout := preload("res://arena/arena_layout.gd")

static func choose(court_size: Vector2, ball_radius: float, center: Vector2, zone_radius: float,
		obstacles: Array[Vector3], others: Array[Vector3], seat: int, count: int, layout: Layout = null) -> Vector2:
	var reach := zone_radius - ball_radius
	var bounds := Rect2(Vector2.ONE * ball_radius, court_size - Vector2.ONE * 2.0 * ball_radius)
	if reach < 0.0 or bounds.size.x < 0.0 or bounds.size.y < 0.0:
		return Vector2.INF
	var solids: Array[Vector3] = obstacles.duplicate()
	solids.append_array(others)
	var candidates := PackedVector2Array()
	# Spread simultaneous respawns around the inner ring; also try the center.
	for scale_factor: float in [0.55, 0.82, 0.23]:
		for i in 12:
			var angle := TAU * (float(seat) / maxi(count, 1) + float(i) / 12.0)
			candidates.append(center + Vector2.from_angle(angle) * reach * scale_factor)
	candidates.append(center)
	var open := _first_open(candidates, bounds, center, reach, solids, layout, ball_radius)
	if open.is_finite():
		return open
	# A tiny gap can fall between sampled points. Its boundary is made of circle
	# arcs and inset rail segments. Include all of their intersection vertices,
	# plus extrema for isolated circles that do not intersect another boundary.
	var edges := solids.duplicate()
	edges.append(Vector3(center.x, center.y, reach))
	var shaped := layout != null and not layout.rectangular
	if shaped:
		for vertex in layout.recesses:
			edges.append(Vector3(vertex.x, vertex.y, ball_radius))
		_polygon_intersections(candidates, layout, ball_radius, edges)
	else:
		candidates.append_array(PackedVector2Array([bounds.position, bounds.end,
				Vector2(bounds.position.x, bounds.end.y), Vector2(bounds.end.x, bounds.position.y)]))
	for index in edges.size():
		var edge: Vector3 = edges[index]
		var origin := Vector2(edge.x, edge.y)
		for axis: Vector2 in [Vector2.UP, Vector2.LEFT, Vector2.DOWN, Vector2.RIGHT]:
			candidates.append(origin + axis * edge.z)
		if not shaped:
			_wall_intersections(candidates, bounds, origin, edge.z)
		for previous in index:
			_circle_intersections(candidates, origin, edge.z, edges[previous])
	open = _first_open(candidates, bounds, center, reach, solids, layout, ball_radius)
	if open.is_finite():
		return open
	# A crowded but geometrically safe pocket is still playable under protection.
	return _first_open(candidates, bounds, center, reach, obstacles, layout, ball_radius)

static func _first_open(points: PackedVector2Array, bounds: Rect2, center: Vector2,
		reach: float, solids: Array[Vector3], layout: Layout, ball_radius: float) -> Vector2:
	for p in points:
		if p.x < bounds.position.x - EPS or p.x > bounds.end.x + EPS or p.y < bounds.position.y - EPS or p.y > bounds.end.y + EPS:
			continue
		if p.distance_squared_to(center) > (reach + EPS) ** 2:
			continue
		if layout != null and not layout.rectangular and not layout.contains_disk(p, ball_radius):
			continue
		var clear := true
		for disk in solids:
			if p.distance_squared_to(Vector2(disk.x, disk.y)) < (disk.z - EPS) ** 2:
				clear = false
				break
		if clear:
			return p
	return Vector2.INF

static func _polygon_intersections(points: PackedVector2Array, layout: Layout, radius: float, circles: Array[Vector3]) -> void:
	var starts := PackedVector2Array()
	var ends := PackedVector2Array()
	for i in layout.points.size():
		var normal := layout.inward[i]
		var tangent := normal.orthogonal()
		var start := layout.points[i] + normal * radius
		var end := layout.points[(i + 1) % layout.points.size()] + normal * radius
		points.append(start)
		points.append(end)
		for j in starts.size():
			var cross_point: Variant = Geometry2D.segment_intersects_segment(start, end, starts[j], ends[j])
			if cross_point != null:
				points.append(cross_point)
		starts.append(start)
		ends.append(end)
		for disk in circles:
			var offset := Vector2(disk.x, disk.y) - start
			var distance := offset.dot(normal)
			var sq := disk.z * disk.z - distance * distance
			if sq < 0.0:
				continue
			var foot := start + tangent * offset.dot(tangent)
			points.append(foot - tangent * sqrt(sq))
			points.append(foot + tangent * sqrt(sq))

static func _wall_intersections(points: PackedVector2Array, bounds: Rect2, origin: Vector2, radius: float) -> void:
	for axis in 2:
		for wall: float in [bounds.position[axis], bounds.end[axis]]:
			var gap := wall - origin[axis]
			var sq := radius * radius - gap * gap
			if sq < 0.0:
				continue
			var point := origin
			point[axis] = wall
			point[1 - axis] = origin[1 - axis] + sqrt(sq)
			points.append(point)
			point[1 - axis] = origin[1 - axis] - sqrt(sq)
			points.append(point)

static func _circle_intersections(points: PackedVector2Array, origin: Vector2, radius: float, other: Vector3) -> void:
	var offset := Vector2(other.x, other.y) - origin
	var distance := offset.length()
	if distance <= EPS or distance > radius + other.z + EPS or distance < absf(radius - other.z) - EPS:
		return
	var along := (radius * radius - other.z * other.z + distance * distance) / (2.0 * distance)
	var normal := offset / distance
	var middle := origin + normal * along
	var side := normal.orthogonal() * sqrt(maxf(0.0, radius * radius - along * along))
	points.append(middle + side)
	points.append(middle - side)
