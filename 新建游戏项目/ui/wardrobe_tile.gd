extends Button
## A single inventory entry. One button owns touch, keyboard focus and the thumbnail.
const SkyStyle := preload("res://ui/sky_surface.gd")
const Preview := preload("res://ui/wardrobe_preview.gd")
const Product := preload("res://cosmetics/catalog_item.gd")
var product: Product
var _font: Font
var _status := ""
var _owned := false
var _chosen := false
var _shell := StyleBoxFlat.new()
var _foot := StyleBoxFlat.new()
var _ring := StyleBoxFlat.new()
var _icon: Control
var _lift := 0.0
var _transition: Tween

func configure(data: Product, font: Font) -> void:
	product = data
	_font = font
	name = "Item_" + data.id
	tooltip_text = data.label
	flat = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_shell = SkyStyle.box(Color.WHITE, 15, Color.WHITE, 3)
	_foot = SkyStyle.box(Color.WHITE, 11)
	_ring = SkyStyle.box(Color.TRANSPARENT, 15, Color("#118dd4"))
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if data.portrait == null:
		var icon := Preview.TrailIcon.new()
		icon.stars = data.trail_style == "stars"
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_icon = icon
		add_child(icon)
	mouse_entered.connect(_animate_lift.bind(1.0))
	mouse_exited.connect(_animate_lift.bind(0.0))
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	resized.connect(_position_icon)

func show_state(caption: String, owned: bool, chosen: bool) -> void:
	_status = caption
	_owned = owned
	_chosen = chosen
	accessibility_name = product.label + "，" + caption
	_shell.border_color = Color("#ffc448") if chosen else Color("#fffffff5")
	_shell.set_border_width_all(3 if chosen else 2)
	_foot.bg_color = Color("#ffdf72") if not owned else Color("#daf9ed")
	if chosen and owned:
		_foot.bg_color = Color("#b3f1df")
	queue_redraw()

func _animate_lift(value: float) -> void:
	if _transition:
		_transition.kill()
	_transition = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_transition.tween_method(_set_lift, _lift, value, 0.13)

func _set_lift(value: float) -> void:
	_lift = value
	queue_redraw()

func _position_icon() -> void:
	if _icon:
		_icon.position = Vector2(size.x * 0.19, 27)
		_icon.size = Vector2(size.x * 0.62, maxf(20, size.y - 58))

func _draw() -> void:
	if product == null or size.x < 1.0:
		return
	var box := Rect2(Vector2(2, 2), size - Vector2(4, 5))
	var tint := product.preview_color.lerp(Color.WHITE, 0.30 + 0.15 * _lift)
	_shell.bg_color = tint
	draw_style_box(_shell, box)
	var font_size := 17 if size.x >= 103 else 15
	draw_string(_font, Vector2(2, 22), product.label, HORIZONTAL_ALIGNMENT_CENTER, size.x - 4, font_size, SkyStyle.INK)
	var foot_h := 24.0
	var foot := Rect2(8, size.y - foot_h - 7, size.x - 16, foot_h)
	var space := Rect2(7, 25, size.x - 14, maxf(10, foot.position.y - 26))
	var center := space.get_center() - Vector2(0, _lift * 2)
	draw_circle(center, 0.46 * minf(space.size.x, space.size.y), Color("#ffffff77"), true, -1, true)
	if product.portrait:
		var tex_size := product.portrait.get_size()
		var scale_factor := minf(space.size.x / tex_size.x, space.size.y / tex_size.y)
		var image_size := tex_size * scale_factor
		draw_texture_rect(product.portrait, Rect2(center - image_size * 0.5, image_size), false)
	draw_style_box(_foot, foot)
	draw_string(_font, Vector2(foot.position.x, foot.get_center().y + 5), _status, HORIZONTAL_ALIGNMENT_CENTER,
			foot.size.x, 14, Color("#7d4b05") if not _owned else Color("#216f66"))
	if has_focus():
		draw_style_box(_ring, box.grow(-2))
