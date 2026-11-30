extends RefCounted
## Owns the optional world overlay on a local or remote court.
const Modes := preload("res://modes/match_modes.gd")
const Court := preload("res://arena/drum_court.gd")
var layer: Node2D

func attach(court: Court, mode: String) -> void:
	clear()
	court.set_appearance_mode(mode)
	layer = Modes.make_view(mode)
	if layer != null:
		if court.outline.size() > 4:
			layer.set_outline(court.outline)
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
