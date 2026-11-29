extends Node2D
## Owns the lifetime, placement and rendering of collectible gems.

const Tuning := preload("res://modes/drum/drum_tuning.gd")
const GROW: StringName = &"grow"
const SPEED: StringName = &"speed"
const RADIUS := 23.0
const GROW_ICON := preload("res://items/art/grow.webp")
const SPEED_ICON := preload("res://items/art/speed.webp")
static var _setting := PackedVector2Array([
	Vector2(0, -25), Vector2(25, 0), Vector2(0, 25), Vector2(-25, 0)])
const OFFSETS := [
	Vector2(-126, -104), Vector2(126, -104), Vector2(-126, 104), Vector2(126, 104),
	Vector2(-211, -125), Vector2(211, -125), Vector2(-211, 125), Vector2(211, 125)
]
const EDGE_OFFSETS := [
	Vector2(-108, -235), Vector2(108, -235), Vector2(-108, 235), Vector2(108, 235),
	Vector2(-310, -85), Vector2(310, -85), Vector2(-310, 85), Vector2(310, 85)
]

class Drop:
	var position: Vector2
	var kind: StringName
	var expires_at: float

class Contact:
	var index: int
	var distance: float

var drops: Array[Drop] = []
var _config: Tuning
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _next_spawn := 0.0
var _label_font := SystemFont.new()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func reset(config: Tuning, seed_value: int) -> void:
	_config = config
	if seed_value < 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value
	drops.clear()
	_time = 0.0
	_next_spawn = config.pickup_interval
	_label_font.font_names = PackedStringArray(["Microsoft YaHei UI", "PingFang SC", "Noto Sans CJK SC", "Droid Sans Fallback"])
	_label_font.font_weight = 700
	queue_redraw()


func advance(delta: float, player: Vector2, can_spawn: Callable, fallback_area := Rect2()) -> void:
	_time += delta
	for index in range(drops.size() - 1, -1, -1):
		if _time + 0.000001 >= drops[index].expires_at:
			drops.remove_at(index)
	if _time + 0.000001 >= _next_spawn:
		_next_spawn += _config.pickup_interval
		spawn_near(player, can_spawn, fallback_area)
	queue_redraw()


func spawn_near(player: Vector2, can_spawn: Callable, fallback_area := Rect2()) -> void:
	if drops.size() >= _config.pickup_capacity:
		return
	# Start near the player. Along walls and in corners, try a wider ring too.
	for offsets: Array in [OFFSETS, EDGE_OFFSETS]:
		var first := _rng.randi_range(0, offsets.size() - 1)
		for offset_index in offsets.size():
			var point: Vector2 = player + offsets[(first + offset_index) % offsets.size()]
			if _try_spawn(point, can_spawn):
				return
	# Near the end of escape every regular offset can lie outside the safe zone.
	if fallback_area.has_area():
		for trial in 32:
			var point := Vector2(_rng.randf_range(fallback_area.position.x, fallback_area.end.x),
					_rng.randf_range(fallback_area.position.y, fallback_area.end.y))
			if _try_spawn(point, can_spawn):
				return

func _try_spawn(point: Vector2, can_spawn: Callable) -> bool:
	if not can_spawn.call(point) or not _clear_of_drops(point):
		return false
	var drop := Drop.new()
	drop.position = point
	drop.kind = GROW if _rng.randf() < _config.grow_probability else SPEED
	drop.expires_at = _time + _config.pickup_lifetime
	drops.append(drop)
	queue_redraw()
	return true


func _clear_of_drops(point: Vector2) -> bool:
	for drop in drops:
		if drop.position.distance_squared_to(point) < (RADIUS * 2.0 + 18.0) ** 2:
			return false
	return true


# Return first eligible circle crossing on the actual path segment, including an
# overlap at its origin. A drum/wall collision bounds max_distance for this query.
func first_contact(origin: Vector2, direction: Vector2, max_distance: float,
		ball_radius: float, can_collect: Callable) -> Contact:
	var result: Contact
	var reach := ball_radius + RADIUS
	for index in drops.size():
		var drop := drops[index]
		var offset := drop.position - origin
		var gap := offset.length_squared() - reach * reach
		var distance := 0.0
		if gap > 0.0:
			var along := offset.dot(direction)
			var discriminant := along * along - gap
			if along <= 0.0 or discriminant < 0.0:
				continue
			distance = along - sqrt(discriminant)
		if distance <= max_distance and can_collect.call(drop.kind, origin + direction * distance):
			if result == null:
				result = Contact.new()
			result.index = index
			result.distance = distance
			max_distance = distance
	return result


func take(index: int) -> StringName:
	var kind := drops[index].kind
	drops.remove_at(index)
	queue_redraw()
	return kind


func _draw() -> void:
	for drop in drops:
		var grow := drop.kind == GROW
		var accent := Color("#752449") if grow else Color("#164875")
		var bob := sin(_time * 3.2 + drop.position.x) * 1.8
		draw_set_transform(drop.position + Vector2(0, 16), 0, Vector2(1, 0.25))
		draw_circle(Vector2.ZERO, 18, Color("#2e3a4b47"), true, -1, true)
		draw_set_transform(drop.position + Vector2(0, bob))
		draw_colored_polygon(_setting, Color("#fff8df"))
		var icon := GROW_ICON if grow else SPEED_ICON
		draw_texture_rect(icon, Rect2(-RADIUS, -RADIUS, RADIUS * 2, RADIUS * 2), false)
		var label := "变大" if grow else "加速"
		draw_set_transform(drop.position)
		draw_string_outline(_label_font, Vector2(-28, 40), label, HORIZONTAL_ALIGNMENT_CENTER, 56, 16, 4, Color("#fff9e9"))
		draw_string(_label_font, Vector2(-28, 40), label, HORIZONTAL_ALIGNMENT_CENTER, 56, 16, accent)
