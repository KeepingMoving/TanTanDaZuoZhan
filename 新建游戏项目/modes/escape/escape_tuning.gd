extends Resource

@export_range(1, 10, 1) var starting_lives := 3
@export_range(0.0, 8.0, 0.1) var protection_seconds := 2.0
## Fractions of the configured round length. At 180 seconds these are 30 s and 180 s.
@export_range(0.0, 1.0, 0.001) var hold_fraction := 1.0 / 6.0
@export_range(0.01, 2.0, 0.01) var close_fraction := 1.0
## Intermediate destinations, relative to the opening circumradius. The last destination is always zero.
@export var intermediate_radii := PackedFloat32Array([0.58, 0.39, 0.23, 0.12])
## At later stages use the first part of the stage to hold the attained radius.
@export_range(0.0, 0.8, 0.01) var rest_fraction := 1.0 / 3.0
@export_range(0.0, 10.0, 0.5) var warning_seconds := 5.0
