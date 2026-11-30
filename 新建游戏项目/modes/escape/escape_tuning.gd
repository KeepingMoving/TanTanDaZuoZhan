extends Resource

@export_range(1, 10, 1) var starting_lives := 3
@export_range(0.0, 8.0, 0.1) var protection_seconds := 2.0
@export_range(1, 600, 1) var round_seconds := 90
## Each point pairs the elapsed second with the radius as a fraction of the opening radius.
## The final destination is always zero. A shorter hosted round scales the whole timeline.
@export var intermediate_targets := PackedVector2Array([
	Vector2(15, 0.76), Vector2(29, 0.61), Vector2(42, 0.49), Vector2(53, 0.39),
	Vector2(63, 0.30), Vector2(72, 0.22), Vector2(79, 0.15), Vector2(85, 0.08)])
## A value above one allows a timed finish with a surviving safe zone.
@export_range(0.01, 2.0, 0.01) var close_fraction := 1.0
