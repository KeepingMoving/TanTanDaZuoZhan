extends RefCounted
## World-space rails shared by the authority, bot predictions and floor artwork.
const Contact := preload("res://arena/sweep_contact.gd")
const COUNT := 6
const STAR := 3
const ORIGINAL_SIZE := Vector2(1480, 840)
# Side lengths in world pixels, aligned to paint cells. The concave arenas need
# larger bounds so even a grown ball has as much floor to play on as on a square.
const SIDE_LENGTHS := [0, 1200, 1200, 1792, 1600, 1408]
const EPS := 0.0004

var points: PackedVector2Array
var inward := PackedVector2Array()
var lengths := PackedFloat32Array()
var recesses := PackedVector2Array()
var bounds: Rect2
var rectangular: bool

static func size_for(index: int) -> Vector2:
	if index <= 0 or index >= COUNT:
		return ORIGINAL_SIZE
	return Vector2.ONE * SIDE_LENGTHS[index]

static func rectangle_points(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
			rect.end, Vector2(rect.position.x, rect.end.y)])

static func outline(index: int, size: Vector2) -> PackedVector2Array:
	var vertices := PackedVector2Array()
	match index:
		3:
			for i in 10:
				var radius := 1.0 if i % 2 == 0 else 0.58
				vertices.append(Vector2.from_angle(-PI / 2.0 + TAU * i / 10.0) * radius)
		4:
			for i in 40:
				var t := TAU * i / 40.0
				vertices.append(Vector2(16.0 * pow(sin(t), 3),
						-13.0 * cos(t) + 5.0 * cos(2 * t) + 2.0 * cos(3 * t) + cos(4 * t)))
		5:
			for i in 6:
				vertices.append(Vector2.from_angle(TAU * i / 6.0))
		_:
			return rectangle_points(Rect2(Vector2.ZERO, size))
	var extent := Rect2(vertices[0], Vector2.ZERO)
	for vertex in vertices:
		extent = extent.expand(vertex)
	for i in vertices.size():
		vertices[i] = (vertices[i] - extent.position) / extent.size * size
	return vertices

func _init(index: int, size: Vector2) -> void:
	points = outline(index, size)
	bounds = Rect2(Vector2.ZERO, size)
	rectangular = index < 3
	for i in points.size():
		var prev := points[i - 1]
		var vertex := points[i]
		var edge := points[(i + 1) % points.size()] - vertex
		lengths.append(edge.length())
		inward.append(Vector2(-edge.y, edge.x).normalized())
		if (vertex - prev).cross(edge) < 0.0:
			recesses.append(vertex)

static func contains_point(point: Vector2, vertices: PackedVector2Array) -> bool:
	# A horizontal ray counts each vertex once using half-open y intervals.
	# This also handles the inward cusp of the heart without a grazing ray.
	var inside := false
	var previous := vertices[-1]
	for current in vertices:
		if (previous.y > point.y) != (current.y > point.y):
			var cross_x := previous.x + (point.y - previous.y) * (current.x - previous.x) / (current.y - previous.y)
			if point.x < cross_x:
				inside = not inside
		previous = current
	return inside

func contains_disk(center: Vector2, radius: float) -> bool:
	var margin := maxf(0.0, radius - EPS)
	if center.x < margin or center.y < margin or center.x > bounds.end.x - margin or center.y > bounds.end.y - margin:
		return false
	if rectangular:
		return true
	if not contains_point(center, points):
		return false
	for i in points.size():
		var nearest := Geometry2D.get_closest_point_to_segment(center, points[i - 1], points[i])
		if nearest.distance_squared_to(center) < margin * margin:
			return false
	return true

func sweep(contact: Contact, center: Vector2, velocity: Vector2, radius: float, seat: int) -> void:
	if velocity == Vector2.ZERO:
		return
	for i in points.size():
		var normal := inward[i]
		var toward := -velocity.dot(normal)
		if toward <= 0.0:
			continue
		var offset := center - points[i]
		var gap := offset.dot(normal) - radius
		# A remote edge's infinite line may cross another arm of a concave court.
		if gap < -EPS or gap > toward * contact.time + EPS:
			continue
		var at := maxf(0.0, gap / toward)
		var along := (offset + velocity * at).dot(normal.orthogonal())
		if along >= -EPS and along <= lengths[i] + EPS:
			contact.consider(at, Contact.Kind.WALL, seat, -1, normal)
	# A recessed corner has a circular cap in the ball center's configuration space.
	for vertex in recesses:
		contact.circle(center - vertex, velocity, radius, Contact.Kind.WALL, seat, -1)

func fixed_drums(index: int) -> PackedVector2Array:
	var locations := PackedVector2Array()
	match index:
		1: # Double ladder, with a long lane down its spine.
			for y: float in [0.16, 0.39, 0.61, 0.84]:
				locations.append(Vector2(0.30, y))
				locations.append(Vector2(0.70, y))
		2: # Alternating diagonal channels.
			locations = PackedVector2Array([Vector2(0.19, 0.19), Vector2(0.48, 0.18),
					Vector2(0.79, 0.31), Vector2(0.33, 0.43), Vector2(0.67, 0.57),
					Vector2(0.21, 0.69), Vector2(0.52, 0.82), Vector2(0.81, 0.81)])
		3:
			for i in range(0, 10, 2):
				locations.append((bounds.size * 0.5).lerp(points[i], 0.63) / bounds.size)
		4:
			locations = PackedVector2Array([Vector2(0.24, 0.21), Vector2(0.76, 0.21),
					Vector2(0.27, 0.47), Vector2(0.73, 0.47), Vector2(0.50, 0.72)])
		5:
			for vertex in points:
				locations.append((bounds.size * 0.5).lerp(vertex, 0.62) / bounds.size)
	for i in locations.size():
		locations[i] *= bounds.size
	return locations
