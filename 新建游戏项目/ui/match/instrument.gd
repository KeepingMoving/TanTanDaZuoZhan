extends Panel
## Hand-painted score ticket and porcelain stationery used around the playing field.
const SCORE_TICKET := preload("res://ui/match/score_porcelain.webp")
const RANK_PAPER := preload("res://ui/match/ranking_paper.webp")
const PICKUPS := {
	"grow": preload("res://items/art/grow.webp"),
	"speed": preload("res://items/art/speed.webp")
}
const BODY := Color("#fff4d8")
const RIM := Color("#b9874e")
const INK := Color("#47374a")
const GOLD := Color("#a25918")
const MINT := Color("#237f79")
const BLUE := Color("#146888")
const PINK := Color("#a44364")
static var _spark := PackedVector2Array([
	Vector2(0, -6), Vector2(2, -2), Vector2(6, 0), Vector2(2, 2),
	Vector2(0, 6), Vector2(-2, 2), Vector2(-6, 0), Vector2(-2, -2)])

var kind: String
var accent := GOLD
var seconds := 0

func build(role: String, radius := 14) -> void:
	kind = role
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if role in ["player", "ranking"]:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		return
	var face := StyleBoxFlat.new()
	face.bg_color = BODY
	face.border_color = RIM
	face.set_border_width_all(1)
	face.border_width_bottom = 2
	face.set_corner_radius_all(radius)
	face.shadow_color = Color("#79513a32")
	face.shadow_size = 2
	face.shadow_offset = Vector2(0, 2)
	add_theme_stylebox_override("panel", face)

static func paper_frame() -> StyleBoxTexture:
	# Preserve the size of the illustrated corners on the much larger results sheet.
	var frame := StyleBoxTexture.new()
	frame.texture = RANK_PAPER
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		frame.set_texture_margin(side, 27)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		frame.set_texture_margin(side, 20)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		frame.set_content_margin(side, 0)
	return frame

func set_indicator(value: int, color: Color) -> void:
	if seconds == value and accent == color:
		return
	seconds = value
	accent = color
	queue_redraw()

func _draw() -> void:
	match kind:
		"pause":
			var mid := size * 0.5
			if seconds == 0:
				for side in [-3.2, 3.2]:
					draw_line(mid + Vector2(side,-5), mid + Vector2(side,5), MINT, 3.0, true)
			else:
				for y: float in [-4.5, 0.0, 4.5]:
					draw_line(mid + Vector2(-5,y), mid + Vector2(5,y), MINT, 1.8, true)
		"player":
			draw_texture_rect(SCORE_TICKET, Rect2(Vector2.ZERO, size), false)
		"ranking":
			draw_texture_rect(RANK_PAPER, Rect2(Vector2.ZERO, size), false)
		"count":
			var mid := size * 0.5
			var radius := minf(mid.x, mid.y) - 5
			draw_arc(mid, radius, 0, TAU, 64, Color("#cb9255"), 1.6, true)
			for i in 3:
				var angle := -PI * 0.5 + i * TAU / 3.0 + 0.04
				var color := accent.darkened(0.22) if i < clampi(seconds, 0, 3) else Color("#f0dfbd")
				draw_arc(mid, radius, angle, angle + TAU / 3.0 - 0.1, 20, color, 3.6, true)
		"grow", "speed":
			draw_texture_rect(PICKUPS[kind], Rect2(3, (size.y - 25) * 0.5, 25, 25), false)
		"notice", "combo":
			var center := Vector2(16, size.y * 0.5)
			draw_circle(center, 9, accent.lerp(Color.WHITE, 0.64), true, -1, true)
			var glyph := accent.darkened(0.42)
			draw_set_transform(center)
			match kind:
				"notice":
					draw_polyline(PackedVector2Array([Vector2(-4, 0), Vector2(-1, 3), Vector2(5, -3)]), glyph, 1.8, true)
				"combo":
					draw_colored_polygon(_spark, glyph)
