extends Resource
## One skill level's observation cadence, motor error and bounded search budget.

@export_range(0.1, 4.0, 0.05) var reaction_seconds := 0.75
@export_range(0.1, 2.0, 0.05) var pull_seconds := 0.40
@export_range(0.0, 45.0, 0.5) var error_degrees := 9.0
@export_range(0.1, 1.0, 0.05) var minimum_power := 0.78
@export_range(1, 4, 1) var target_budget := 2
@export_range(1, 3, 1) var contact_budget := 2
