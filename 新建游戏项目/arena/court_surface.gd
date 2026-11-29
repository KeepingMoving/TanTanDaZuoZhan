extends Node2D
## Each painting is registered to the physical inside face of the four rails.
## The painted surround extends beyond the court for a camera following an edge.
const SURROUND := Vector2(80, 112)
const FLOORS := {
	"drum": preload("res://arena/floors/drum.webp"),
	"paint": preload("res://arena/floors/paint.webp"),
	"escape": preload("res://arena/floors/escape.webp"),
}
const FROST := preload("res://arena/floors/drum_ice.webp")
var size := Vector2(1480, 840)
var mode := "drum":
	set(value):
		if mode != value:
			mode = value
			queue_redraw()
var ice := false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func set_ice(enabled: bool) -> void:
	if ice != enabled:
		ice = enabled
		queue_redraw()


func _draw() -> void:
	var floor_art: Texture2D = FROST if mode == "drum" and ice else FLOORS[mode]
	draw_texture_rect(floor_art, Rect2(-SURROUND, size + SURROUND * 2.0), false)
