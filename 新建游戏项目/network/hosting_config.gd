extends Resource
## Server operator settings. Each room reads a frozen roster when it starts.
@export_range(2, 20) var match_size := 6
@export_range(0.0, 5.0, 0.05) var quick_wait_seconds := 0.5
@export_range(2, 20) var room_min := 2
@export_range(2, 20) var room_max := 10
@export_range(1, 300) var reconnect_seconds := 30
@export_range(1, 60) var snapshot_hz := 20
@export_range(10, 1024) var max_peers := 128

func room_options() -> Dictionary:
	return {"match_size": match_size, "quick_wait_seconds": quick_wait_seconds, "room_min": room_min, "room_max": room_max,
			"reconnect_seconds": reconnect_seconds, "snapshot_hz": snapshot_hz}
