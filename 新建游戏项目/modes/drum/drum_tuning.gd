extends Resource

@export_group("Round")
@export_range(1, 600, 1) var round_seconds: int = 180
@export_range(1, 180, 1) var ice_seconds: int = 30
@export_range(1, 100, 1) var points_per_hit: int = 10
@export_range(1, 10, 1) var ice_multiplier: int = 2
@export_group("Offline practice")
@export_range(0, 6, 1) var practice_bot_count: int = 6
@export_enum("低", "中", "高") var practice_difficulty: int = 1
@export_range(0, 5, 1) var ready_seconds: int = 3
## Set a non-negative seed to replay the same initial conditions and bot choices.
@export var practice_seed: int = -1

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

@export_group("Pickups")
@export_range(0.5, 60.0, 0.5) var pickup_interval: float = 8.0
@export_range(1, 12, 1) var pickup_capacity: int = 3
@export_range(1.0, 90.0, 1.0) var pickup_lifetime: float = 20.0
@export_range(1.0, 60.0, 0.5) var effect_duration: float = 8.0
@export_range(0.0, 1.0, 0.05) var grow_probability: float = 0.5
@export_range(1.0, 3.0, 0.1) var grow_size_scale: float = 3.0
@export_range(1.0, 5.0, 0.1) var grow_mass_scale: float = 2.0
@export_range(0.1, 1.0, 0.05) var grow_launch_scale: float = 0.9
@export_range(1.0, 3.0, 0.05) var speed_launch_scale: float = 1.25

@export_group("Transient drums")
@export_range(0, 24) var initial_transient_drums := 3
@export_range(0.5, 60.0, 0.5) var transient_drum_interval := 4.0
@export_range(0, 24) var transient_drum_capacity := 5

func shot_speed(power: float, charge: float) -> float:
	return max_speed * power * (1.0 + charge_bonus * charge if is_equal_approx(power, 1.0) else 1.0)

func launch_scale(grown: bool, boosted: bool) -> float:
	return (grow_launch_scale if grown else 1.0) * (speed_launch_scale if boosted else 1.0)
