extends RefCounted
## Earliest interaction during one linear segment of the shared simulation.

enum Kind { NONE, WALL, DRUM, BALL, PICKUP }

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
