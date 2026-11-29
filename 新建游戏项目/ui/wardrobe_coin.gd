extends Control
## The same stamped brass coin marks both the wallet and catalog prices.

static func stamp(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	canvas.draw_circle(center + Vector2.DOWN * radius * 0.12, radius, Color("#925324"), true, -1, true)
	canvas.draw_circle(center, radius, Color("#ffc947"), true, -1, true)
	canvas.draw_arc(center, radius * 0.77, 0, TAU, 24, Color("#d48a28"), maxf(1, radius * 0.10), true)
	canvas.draw_arc(center, radius * 0.88, PI, TAU * 0.84, 16, Color("#fff1aa"), maxf(1, radius * 0.15), true)
	var scale_by := radius * 0.52
	canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(0, -scale_by),
			center + Vector2(scale_by * 0.70, 0), center + Vector2(0, scale_by),
			center - Vector2(scale_by * 0.70, 0)]), Color("#ffea8a"))

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	stamp(self, size * 0.5, minf(size.x, size.y) * 0.42)
