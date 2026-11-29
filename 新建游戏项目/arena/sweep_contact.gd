extends RefCounted
## Earliest interaction during one linear segment of the shared simulation.

enum Kind { NONE, WALL, DRUM, BALL, PICKUP, EXIT }
const ZONE_EPSILON := 0.0004 # Covers float32 Vector2 roundoff across the 1480 px court.

var time := 0.0
var kind: Kind = Kind.NONE
var seat := 0
var target := -1
var normal := Vector2.ZERO


func reset(duration: float) -> void:
	time = duration
	kind = Kind.NONE


func consider(at: float, action: Kind, actor: int, other: int, outward: Vector2) -> void:
	if at < 0.0 or at > time or (at == time and kind != Kind.NONE):
		return
	time = at
	kind = action
	seat = actor
	target = other
	normal = outward


# Relative motion covers a stationary drum as well as another moving ball.
func circle(offset: Vector2, relative_velocity: Vector2, radius: float,
		action: Kind, actor: int, other: int) -> void:
	var approach := -offset.dot(relative_velocity)
	if approach <= 0.0:
		return
	var speed_squared := relative_velocity.length_squared()
	var gap := offset.length_squared() - radius * radius
	var discriminant := approach * approach - speed_squared * gap
	if discriminant <= 0.0:
		return
	# Equivalent to the smaller quadratic root, with less cancellation near contact.
	var at := maxf(0.0, gap / (approach + sqrt(discriminant)))
	if at <= time:
		consider(at, action, actor, other, (offset + relative_velocity * at).normalized())

func exit_circle(offset: Vector2, velocity: Vector2, radius: float, actor: int) -> void:
	var radius_sq := (radius + ZONE_EPSILON) ** 2
	var gap := offset.length_squared() - radius_sq
	if gap > 0.0:
		consider(0.0, Kind.EXIT, actor, -1, Vector2.ZERO)
		return
	# Being exactly on the line is safe. An outward segment must actually cross it.
	if (offset + velocity * time).length_squared() <= radius_sq:
		return
	var length_sq := velocity.length_squared()
	var radial := offset.dot(velocity)
	var root := sqrt(maxf(0.0, radial * radial - length_sq * gap))
	var at := (root - radial) / length_sq
	consider(clampf(at, 0.0, time), Kind.EXIT, actor, -1, Vector2.ZERO)
