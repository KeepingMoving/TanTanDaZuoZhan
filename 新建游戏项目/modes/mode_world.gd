extends RefCounted
## Owns the optional world overlay on a local or remote court.
const Modes := preload("res://modes/match_modes.gd")
var layer: Node2D

func attach(court: Node2D, mode: String) -> void:
	clear()
	layer = Modes.make_view(mode)
	if layer != null:
		court.add_child(layer)
		court.move_child(layer, 1)

func apply(data: Dictionary) -> bool:
	if layer == null or data.is_empty():
		return true
	var result: Variant = layer.call("apply_state", data)
	return typeof(result) != TYPE_BOOL or bool(result)

func clear() -> void:
	if is_instance_valid(layer):
		layer.free()
	layer = null
