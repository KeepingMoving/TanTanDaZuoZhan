extends Node2D
## Visual shell of the player. All movement and collision dimensions belong to the court.

const Catalog := preload("res://cosmetics/catalog.tres")
const CREAM := Color("#fff1ce")
const Particles := preload("res://vfx/effect_emitter.gd")
static var _arrow_tip := PackedVector2Array([Vector2(0, 0), Vector2(-16, 8), Vector2(-12, 0), Vector2(-16, -8)])
static var _foot_arc := PackedVector2Array([
	Vector2(-0.88, 0), Vector2(-0.68, 0.09), Vector2(-0.35, 0.15), Vector2(0, 0.17),
	Vector2(0.35, 0.15), Vector2(0.68, 0.09), Vector2(0.88, 0)])
const SIGHT_INK := Color("#163e50")
const SIGHT_MINT := Color("#9af7dc")
const SIGHT_GOLD := Color("#ffcd63")
const SEAT_COLORS := [Color("#17695f"), Color("#bd5150"), Color("#356da4"),
	Color("#8360a8"), Color("#9b692a"), Color("#347a47"), Color("#ac537d")]
const SELF_NAME_COLOR := Color("#71cfff")
const NAME_OUTLINE := Color("#16304d")
const GameType := preload("res://ui/fonts/game_type.gd")
const CourtSkins := preload("res://ball/court_skins.tres")
static var _name_font := GameType.face(700)
var _name_tag: Label
var seat := 0
var online_seat := -1:
	set(value):
		online_seat = value
		_sync_name()
		_rings.queue_redraw()
var display_name := "":
	set(value):
		display_name = value
		_sync_name()
var identity_color := Color.TRANSPARENT
var protection := 0.0:
	set(value):
		if (protection > 0.0) != (value > 0.0):
			_rings.queue_redraw()
		protection = value
var skin_id := Catalog.DEFAULT_SKIN
var trail_id := Catalog.DEFAULT_TRAIL
var _body := Catalog.item(Catalog.DEFAULT_SKIN)
var _effect := Catalog.item(Catalog.DEFAULT_TRAIL)
var _radius := 22.0
var _aim_direction := Vector2.ZERO
var _power := 0.0
var _charge := 0.0
var _cooldown := 0.0
var _kick := 0.0
var _kick_direction := Vector2.RIGHT
var impact_id := Catalog.DEFAULT_IMPACT
var _impact := Catalog.item(Catalog.DEFAULT_IMPACT)
var render_vfx := true
var vfx := Particles.new()
var _roll := 0.0
var _rings := Node2D.new()


func _init() -> void:
	vfx.compact = OS.has_feature("mobile") or (OS.has_feature("web") and DisplayServer.is_touchscreen_available())
	vfx.show_behind_parent = true
	add_child(vfx)
	_rings.draw.connect(_draw_rings)
	add_child(_rings)


func set_outfit(skin: String = Catalog.DEFAULT_SKIN, trail: String = Catalog.DEFAULT_TRAIL,
		impact: String = Catalog.DEFAULT_IMPACT) -> void:
	var body := Catalog.item(skin)
	if body == null or body.slot != "skin":
		body = Catalog.item(Catalog.DEFAULT_SKIN)
	var effect := Catalog.item(trail)
	if effect == null or effect.slot != "trail":
		effect = Catalog.item(Catalog.DEFAULT_TRAIL)
	var hit := Catalog.item(impact)
	if hit == null or hit.slot != "impact":
		hit = Catalog.item(Catalog.DEFAULT_IMPACT)
	if skin_id == body.id and trail_id == effect.id and impact_id == hit.id and _effect == effect and _impact == hit:
		return
	skin_id = body.id
	_body = body
	_effect = effect
	trail_id = effect.id
	_impact = hit
	impact_id = hit.id
	vfx.clear()
	queue_redraw()


func reset(spawn: Vector2, radius: float) -> void:
	z_index = 2 if _mine() else 1
	place(spawn)
	_radius = radius
	_sync_name()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_roll = 0.0
	_power = 0.0
	_charge = 0.0
	_cooldown = 0.0
	_aim_direction = Vector2.ZERO
	_kick = 0.0
	protection = 0.0
	_rings.queue_redraw()
	queue_redraw()


func place(center: Vector2) -> void:
	position = center
	vfx.position = -center
	vfx.clear()


func set_radius(value: float) -> void:
	if is_equal_approx(_radius, value):
		return
	_radius = value
	_sync_name()
	_rings.queue_redraw()
	queue_redraw()


func _ready() -> void:
	_sync_name()

func _sync_name() -> void:
	if not is_inside_tree():
		return
	if display_name.is_empty():
		if _name_tag:
			_name_tag.hide()
		return
	if not _name_tag:
		_name_tag = Label.new()
		_name_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_name_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_name_tag.text_direction = Control.TEXT_DIRECTION_AUTO
		_name_tag.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_name_tag.add_theme_font_override("font", _name_font)
		_name_tag.add_theme_font_size_override("font_size", 15)
		_name_tag.add_theme_constant_override("outline_size", 5)
		_name_tag.add_theme_color_override("font_outline_color", NAME_OUTLINE)
		_name_tag.z_as_relative = false
		add_child(_name_tag)
	_name_tag.text = display_name
	_name_tag.z_index = 6 if _mine() else 5
	_name_tag.add_theme_color_override("font_color", SELF_NAME_COLOR if _mine() else Color.WHITE)
	_name_tag.size = Vector2(228, 24)
	_name_tag.position = Vector2(-114, _radius + 3.0)
	_name_tag.show()


func set_aim(direction: Vector2, power: float, charge: float) -> void:
	if _aim_direction == direction and _power == power and _charge == charge:
		return
	_aim_direction = direction.normalized()
	_power = clampf(power, 0.0, 1.0)
	if _charge != clampf(charge, 0.0, 1.0):
		_rings.queue_redraw()
	_charge = clampf(charge, 0.0, 1.0)
	queue_redraw()


func kick(direction: Vector2) -> void:
	_kick_direction = direction.normalized()
	_kick = 1.0
	queue_redraw()


func set_cooldown(remaining_ratio: float) -> void:
	var next := clampf(remaining_ratio, 0.0, 1.0)
	if _cooldown == next:
		return
	_cooldown = next
	_rings.queue_redraw()


func advance(center: Vector2, _velocity: Vector2, delta: float) -> void:
	if render_vfx:
		vfx.advance(delta)
	if center == position and is_zero_approx(_kick):
		return
	var movement := center - position
	if _body.rolling_tilt > 0.0:
		_roll = fmod(_roll + (movement.x + 0.5 * movement.y) / maxf(1.0, _radius), TAU)
	if render_vfx and delta > 0.0 and not movement.is_zero_approx() and _effect_in_view(_effect.vfx, position, center):
		vfx.travel(_effect.vfx, position, center, _tint())
	position = center
	vfx.position = -center
	# Translation moves existing canvas commands; only an animated pose needs new geometry.
	if _kick > 0.0 or _body.rolling_tilt > 0.0:
		_kick = move_toward(_kick, 0.0, delta * 5.5)
		queue_redraw()

func play_impact(point: Vector2, normal: Vector2) -> void:
	if render_vfx and _effect_in_view(_impact.vfx, point, point):
		vfx.burst(_impact.vfx, point, normal, _tint())

func _effect_in_view(recipe: ToyEffectRecipe, start: Vector2, end: Vector2) -> bool:
	if not is_inside_tree() or recipe == null or (not vfx.compact and display_name.is_empty()):
		return true
	# Include the path and the whole lifetime of a grain, so edge hits and
	# trails crossing into view still emit. Existing grains finish normally.
	var life := recipe.lifetime
	var reach := recipe.speed * life + absf(recipe.gravity) * life * life
	reach += maxf(recipe.scatter, recipe.emission_radius) + maxf(48.0, 2.0 * recipe.particle_size * maxf(1, recipe.end_scale))
	var field := get_parent() as Node2D
	if not field:
		return true
	var emission := Rect2(start, Vector2.ZERO).expand(end).grow(reach)
	return (field.get_global_transform_with_canvas() * emission).intersects(get_viewport_rect())


func _draw() -> void:
	if _power > 0.0:
		_draw_arrow()
	var portrait: Texture2D
	if not display_name.is_empty() and CourtSkins.has_animation(skin_id):
		portrait = CourtSkins.get_frame_texture(skin_id, 0)
	else:
		portrait = _body.portrait
	var native_size := portrait.get_size()
	var body_size := native_size * (2.04 * _radius / maxf(native_size.x, native_size.y))
	var field_player := not display_name.is_empty()
	if field_player:
		var foot := Vector2(0, body_size.y * 0.44)
		draw_set_transform(foot + Vector2(0.7, 1.3), 0.0, Vector2(1.0, 0.23))
		draw_circle(Vector2.ZERO, body_size.x * 0.40, Color("#26394c62"), true, -1.0, true)
		if _mine():
			# A low crescent stays below the toy, distinct from charge and shield rings.
			draw_set_transform(foot, 0.0, Vector2.ONE * _radius)
			draw_polyline(_foot_arc, Color("#163d50"), 3.8 / _radius, true)
			draw_polyline(_foot_arc, Color("#9ae6ff"), 1.9 / _radius, true)
	else:
		draw_set_transform(Vector2(0, body_size.y * 0.47), 0.0, Vector2(1.0, 0.18))
		draw_circle(Vector2.ZERO, body_size.x * 0.34, Color("#335e5842"), true, -1.0, true)
	var axis := _aim_direction if _power > 0.0 else _kick_direction
	var compression := (_power * 0.11 + _kick * 0.14) * _body.squash_multiplier
	var side := axis.orthogonal()
	var right := axis * axis.x * (1.0 - compression) + side * side.x * (1.0 + compression)
	var down := axis * axis.y * (1.0 - compression) + side * side.y * (1.0 + compression)
	var pose := Transform2D(right, down, Vector2.ZERO)
	if axis.is_zero_approx():
		pose = Transform2D.IDENTITY
	if _body.rolling_tilt > 0.0:
		pose = pose.rotated_local(sin(_roll) * _body.rolling_tilt)
	draw_set_transform_matrix(pose)
	var portrait_rect := Rect2(-body_size * 0.5, body_size)
	if field_player:
		# A narrow silhouette underprint follows the actual skin on wood, ink and ice.
		draw_texture_rect(portrait, portrait_rect.grow(1.7), false, Color("#1d343dba"))
	draw_texture_rect(portrait, portrait_rect, false)


func _draw_rings() -> void:
	if _cooldown > 0.0:
		if _mine():
			_rings.draw_arc(Vector2.ZERO, _radius + 5.0, -PI * 0.5, -PI * 0.5 + TAU * _cooldown, 40, SIGHT_INK, 4.5, true)
		_rings.draw_arc(Vector2.ZERO, _radius + 5.0, -PI * 0.5,
			-PI * 0.5 + TAU * _cooldown, 40, SIGHT_MINT, 2.5, true)
	if _charge > 0.0:
		if _mine():
			_rings.draw_arc(Vector2.ZERO, _radius + 6.0, 0.0, TAU, 48, SIGHT_INK, 5.5, true)
		_rings.draw_arc(Vector2.ZERO, _radius + 6.0, -PI * 0.5,
			-PI * 0.5 + TAU * _charge, 48, SIGHT_GOLD, 3.4, true)
	if protection > 0.0:
		_rings.draw_arc(Vector2.ZERO, _radius + 9.0, 0.0, TAU, 48, Color("#1b596e"), 5.0, true)
		_rings.draw_arc(Vector2.ZERO, _radius + 9.0, 0.0, TAU, 48, Color("#bcffff"), 2.8, true)


func _draw_arrow() -> void:
	var mine := _mine()
	var reach := _radius + 24.0 + _power * (88.0 if mine else 38.0)
	var tail := _aim_direction * (_radius + 3.0)
	var neck := _aim_direction * (reach - 10.0)
	var accent := SIGHT_MINT.lerp(SIGHT_GOLD, _charge) if mine else _tint()
	draw_line(tail, neck, SIGHT_INK if mine else CREAM, 5.0 if mine else 3.5, true)
	draw_line(tail, neck, accent, 2.0, true)
	if mine:
		# Three lit studs give the player a consistent power scale on any court surface.
		for tick in 3:
			if _power < (tick + 1) / 3.0:
				break
			var notch := _aim_direction * (_radius + 9.0 + tick * 27.0)
			draw_circle(notch, 3.5, SIGHT_INK, true, -1.0, true)
			draw_circle(notch, 2.1, accent, true, -1.0, true)
	var head := _aim_direction * reach
	var tip_scale := 1.0 if mine else 0.72
	draw_set_transform(head, _aim_direction.angle(), Vector2.ONE * tip_scale)
	draw_colored_polygon(_arrow_tip, SIGHT_INK if mine else CREAM)
	draw_set_transform(head - _aim_direction * 3.0, _aim_direction.angle(), Vector2.ONE * tip_scale * 0.65)
	draw_colored_polygon(_arrow_tip, accent)
	draw_set_transform(Vector2.ZERO)


static func seat_color(id: int) -> Color:
	return SEAT_COLORS[posmod(id, SEAT_COLORS.size())]

func _mine() -> bool:
	return seat == maxi(0, online_seat)

func _tint() -> Color:
	return identity_color if identity_color.a > 0.0 else seat_color(seat)
