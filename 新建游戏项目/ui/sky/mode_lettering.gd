extends TextureRect
## Shared lettering for illustrated mode selectors and the match HUD.
const ART := {
	"drum": preload("res://ui/sky/modes/drum_wordmark.webp"),
	"paint": preload("res://ui/sky/modes/paint_wordmark.webp"),
	"escape": preload("res://ui/sky/modes/escape_wordmark.webp"),
}
const ACCENTS := {"drum": Color("#ffd274"), "paint": Color("#ffc4a9"), "escape": Color("#def0ad")}

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

static func texture_for(id: String) -> Texture2D:
	return ART[id]
