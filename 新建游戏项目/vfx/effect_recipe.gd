@tool
class_name ToyEffectRecipe
extends Resource
## Shared by the workshop, shop, court, and celebration. Distances are canvas pixels.

enum Trigger { TRAIL, BURST }
enum Glyph { MIST, STAR, COMET, PEARL, PRISM, CONFETTI }

@export var trigger := Trigger.BURST
@export var glyph := Glyph.PEARL
@export var palette := PackedColorArray([Color("#7ddfee"), Color("#ffe5aa"), Color("#fffbed")])
@export_group("Particle")
@export_range(0.08, 2.0, 0.01, "suffix:s") var lifetime := 0.42
@export_range(1.0, 28.0, 0.25, "suffix:px") var particle_size := 6.0
## Soft light around each particle. Zero keeps its original silhouette.
@export_range(0.0, 2.0, 0.05) var glow := 0.0
@export_range(0, 500, 1, "suffix:px/s") var speed := 105.0
@export_range(-500, 500, 1, "suffix:px/s²") var gravity := 55.0
@export_range(0.0, 9.0, 0.05, "suffix:rad/s") var spin := 2.8
@export_range(0.0, 1.0, 0.01) var seat_tint_mix := 0.0
@export_group("Trail")
@export_range(4.0, 80.0, 0.5, "suffix:px") var spacing := 13.0
@export_range(0.0, 70.0, 0.5, "suffix:px") var scatter := 4.0
@export_group("Burst")
@export_range(1, 48) var count := 12
@export_range(0.0, 360.0, 1.0, "degrees") var spread := 145.0

static func glow_radius(radius: float, strength: float) -> float:
	return minf(48.0, radius * (1.65 + 0.7 * strength))
