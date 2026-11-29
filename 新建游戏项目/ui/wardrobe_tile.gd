extends Button
## A single inventory entry. One button owns touch, keyboard focus and the thumbnail.
const SkyStyle := preload("res://ui/sky_surface.gd")
const Emitter := preload("res://vfx/effect_emitter.gd")
const Product := preload("res://cosmetics/catalog_item.gd")
const Coin := preload("res://ui/wardrobe_coin.gd")
var product: Product
var _font: Font
var _status := ""
var _owned := false
var _chosen := false
var _shell := StyleBoxFlat.new()
var _inset := StyleBoxFlat.new()
var _ring := StyleBoxFlat.new()
var _icon: Emitter
var _sample_bounds := Rect2()
var _lift := 0.0
var _transition: Tween

func configure(data: Product, font: Font) -> void:
	product = data
	_font = font
	name = "Item_" + data.id
	flat = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_shell = SkyStyle.box(Color("#fff8e9"), 14, Color("#e1cdab"), 2)
	_inset = SkyStyle.box(data.preview_color.lerp(Color("#fff2ce"), 0.40), 10)
	_ring = SkyStyle.box(Color.TRANSPARENT, 11, Color("#286f82"))
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if data.portrait == null and data.vfx != null:
		# Freeze one sample on the shelf. Only the selected item needs a running preview.
		_inset.bg_color = Color("#354b59").lerp(data.preview_color, 0.14)
		_icon = Emitter.new()
		add_child(_icon)
		if data.slot == "trail":
			_icon.travel(data.vfx, Vector2(-92, 18), Vector2(72, -12), data.preview_color)
		else:
			_icon.burst(data.vfx, Vector2.ZERO, Vector2.UP)
		_icon.advance(minf(0.16, data.vfx.lifetime * 0.35))
		if _icon.particle_count() > 0:
			_sample_bounds.position = _icon.particle_position(0)
			for i in range(1, _icon.particle_count()):
				_sample_bounds = _sample_bounds.expand(_icon.particle_position(i))
		# The frozen sample can already contain expanding rings.
		var radius := data.vfx.particle_size * 1.15 * maxf(1.0, data.vfx.end_scale)
		var padding := radius * 1.8
		if data.vfx.glow > 0.0:
			padding = maxf(padding, ToyEffectRecipe.glow_radius(radius, data.vfx.glow))
		_sample_bounds = _sample_bounds.grow(padding)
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
	tooltip_text = accessibility_name
	_shell.bg_color = Color("#fff1ca") if chosen else Color("#fff8e9")
	_shell.border_color = Color("#cb9139") if chosen else Color("#d8c4a5")
	_shell.set_border_width_all(3 if chosen else 2)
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
		var area := Rect2(12, 12, maxf(1, size.x - 24), maxf(1, size.y - 57))
		var fit := minf(area.size.x / _sample_bounds.size.x, area.size.y / _sample_bounds.size.y)
		_icon.scale = Vector2.ONE * fit
		_icon.position = area.get_center() - _sample_bounds.get_center() * fit

func _draw() -> void:
	if product == null or size.x < 1.0:
		return
	var box := Rect2(2, 2 - _lift, size.x - 4, size.y - 5)
	draw_style_box(_shell, box)
	var foot_h := 31.0
	var plate := Rect2(box.position + Vector2(5, 5), Vector2(box.size.x - 10, box.size.y - foot_h - 7))
	draw_style_box(_inset, plate)
	var center := plate.get_center()
	var radius := minf(plate.size.x, plate.size.y) * 0.43
	draw_circle(center, radius, Color("#fffae81c") if _icon else Color("#fffae87d"), true, -1, true)
	var shadow := center + Vector2(0, radius * 0.76)
	draw_set_transform(shadow, 0.0, Vector2(1, 0.15))
	draw_circle(Vector2.ZERO, radius * 0.78, Color("#5e5c4921"), true, -1, true)
	draw_set_transform(Vector2.ZERO)
	if product.portrait:
		var tex_size := product.portrait.get_size()
		var space := plate.size - Vector2(10, 6)
		var scale_factor := minf(space.x / tex_size.x, space.y / tex_size.y)
		var image_size := tex_size * scale_factor
		draw_texture_rect(product.portrait, Rect2(center - image_size * 0.5 - Vector2(0, _lift * 1.5), image_size), false)
	var font_size := 16 if size.x >= 122 else 14
	var baseline := box.end.y - 11
	var status_font := 13 if size.x >= 122 else 12
	draw_string(_font, Vector2(10, baseline), product.label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("#403c32"))
	if _owned:
		var owned_copy := "已装备" if _status == "已装备" else "已拥有"
		draw_string(_font, Vector2(0, baseline), owned_copy, HORIZONTAL_ALIGNMENT_RIGHT,
				box.end.x - 7, status_font, Color("#307159") if _status == "已装备" else Color("#696551"))
	else:
		var price := str(product.price)
		var price_width := _font.get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1, status_font).x
		var price_left := box.end.x - 8 - price_width
		Coin.stamp(self, Vector2(price_left - 8, baseline - status_font * 0.35), 5.5)
		draw_string(_font, Vector2(price_left, baseline), price, HORIZONTAL_ALIGNMENT_LEFT, -1, status_font, Color("#80531d"))
	if _chosen:
		var pin := plate.position + Vector2(11, 11)
		draw_circle(pin, 7, Color("#37745c"), true, -1, true)
		draw_polyline(PackedVector2Array([pin + Vector2(-3, 0), pin + Vector2(-1, 2), pin + Vector2(3, -2)]), Color.WHITE, 1.8, true)
	if has_focus():
		draw_style_box(_ring, box.grow(-2))
