extends Resource

@export_group("Round")
@export_range(1, 600, 1) var round_seconds: int = 180
@export_range(1, 180, 1) var ice_seconds: int = 30
@export_range(1, 100, 1) var points_per_hit: int = 10
@export_range(1, 10, 1) var ice_multiplier: int = 2

@export_group("Sling")
@export_range(0.0, 0.1, 0.005) var deadzone_ratio: float = 0.02
@export_range(0.1, 0.5, 0.01) var full_pull_ratio: float = 0.20
@export_range(0.05, 2.0, 0.05) var charge_seconds: float = 0.6
@export_range(0.0, 1.0, 0.05) var charge_bonus: float = 0.30
@export_range(0.0, 3.0, 0.05) var cooldown_seconds: float = 0.8
@export_range(50.0, 3000.0, 10.0) var max_speed: float = 980.0

@export_group("Court")
@export_range(4.0, 48.0, 1.0) var ball_radius: float = 22.0
@export_range(10.0, 50.0, 1.0) var drum_radius: float = 29.0
@export_range(1.0, 3.0, 0.1) var drum_ice_scale: float = 3.0
@export_range(10.0, 1500.0, 10.0) var floor_drag: float = 480.0
@export_range(10.0, 1500.0, 10.0) var ice_drag: float = 150.0
@export_range(0.2, 1.0, 0.01) var bounce_retention: float = 0.92
