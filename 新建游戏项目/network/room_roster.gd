extends Container
## Public room seats keyed by their stable lobby index, including reserved disconnected seats.

const GAP := 8.0
const CARD_WIDTH := 108.0
const CARD_HEIGHT := 113.0
const MAX_COLUMNS := 5

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(update_minimum_size)

func set_room(room: Dictionary, face: Font = null, bold: Font = null) -> void:
	var capacity := clampi(int(room.get("max", 10)), 1, 20)
	while get_child_count() > capacity:
		var last := get_child(-1)
		remove_child(last)
		last.queue_free()
	while get_child_count() < capacity:
		var seat := SeatCard.new()
		seat.name = "Seat%d" % get_child_count()
		if face:
			seat.status.add_theme_font_override("font", face)
			seat.host_badge.add_theme_font_override("font", face)
			seat.self_badge.add_theme_font_override("font", face)
		if bold:
			seat.player_name.add_theme_font_override("font", bold)
		add_child(seat)
	var occupied := {}
	for player: Dictionary in room.get("members", []):
		occupied[int(player.seat)] = player
	for index in capacity:
		var card := get_child(index) as SeatCard
		card.display(occupied.get(index, {}), index == int(room.get("host", -1)), index == int(room.get("self", -1)))
	update_minimum_size()
	queue_sort()

func _columns() -> int:
	return clampi(floori((size.x + GAP) / (CARD_WIDTH + GAP)), 1, mini(MAX_COLUMNS, maxi(1, get_child_count())))

func _get_minimum_size() -> Vector2:
	var rows := ceili(float(get_child_count()) / _columns())
	return Vector2(CARD_WIDTH, rows * CARD_HEIGHT + maxi(0, rows - 1) * GAP)

func _notification(what: int) -> void:
	if what != NOTIFICATION_SORT_CHILDREN or get_child_count() == 0:
		return
	var columns := _columns()
	var rows := ceili(float(get_child_count()) / columns)
	var cell := Vector2((size.x - (columns - 1) * GAP) / columns,
			clampf((size.y - (rows - 1) * GAP) / rows, CARD_HEIGHT, 136.0))
	for index in get_child_count():
		@warning_ignore("integer_division")
		var origin := Vector2(index % columns, index / columns) * (cell + Vector2(GAP, GAP))
		fit_child_in_rect(get_child(index) as Control, Rect2(origin.round(), cell.floor()))

class SeatCard extends Control:
	const Catalog := preload("res://cosmetics/catalog.tres")
	const Pavilion := preload("res://network/art/seat_pavilion.webp")
	const INK := Color("#f2f7f3")
	const GOLD := Color("#ffdaa0")
	const MINT := Color("#9af1de")
	const SILVER := Color("#b2cad4")
	const FADED := Color("#849fa9")
	const CORAL := Color("#ffc6ac")
	var player_name := Label.new()
	var status := Label.new()
	var host_badge := Label.new()
	var self_badge := Label.new()
	var frame := StyleBoxFlat.new()
	var portrait: Texture2D
	var occupied := false
	var online := true
	var tint := SILVER
	var prepared := false

	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mouse_filter = Control.MOUSE_FILTER_PASS
		frame.set_corner_radius_all(10)
		frame.set_border_width_all(1)
		frame.corner_detail = 6
		_label(player_name, "PlayerName", 16, INK)
		_label(status, "Status", 13, SILVER)
		_label(host_badge, "Host", 11, GOLD)
		_label(self_badge, "Self", 11, MINT)
		host_badge.text = "房主"
		self_badge.text = "我"
		for badge in [host_badge, self_badge]:
			var enamel := StyleBoxFlat.new()
			enamel.bg_color = Color("#123947")
			enamel.set_corner_radius_all(5)
			badge.add_theme_stylebox_override("normal", enamel)
		player_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	func _label(label: Label, node_name: String, font_size: int, color: Color) -> void:
		label.name = node_name
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.clip_text = true
		label.add_theme_font_size_override("font_size", font_size)
		label.add_theme_color_override("font_color", color)
		add_child(label)

	func display(player: Dictionary, host: bool, mine: bool) -> void:
		occupied = not player.is_empty()
		online = player.get("connected", true)
		prepared = online and player.get("ready", false)
		var product := Catalog.item(str(player.get("skin", ""))) if occupied else null
		portrait = product.portrait if product and product.slot == "skin" else null
		host_badge.visible = occupied and host
		self_badge.visible = occupied and mine
		player_name.visible = occupied
		player_name.text = str(player.get("name", "弹友"))
		status.text = ("已准备" if prepared else "待准备") if online else "掉线"
		tint = (MINT if prepared else SILVER) if online else CORAL
		if occupied:
			tooltip_text = " · ".join(PackedStringArray([player_name.text, status.text]))
		else:
			frame.bg_color = Color("#0f2e3caf")
			frame.border_color = Color("#446574a3")
			status.text = "空席"
			tint = FADED
			tooltip_text = ""
		status.add_theme_color_override("font_color", tint)
		_arrange()
		queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_arrange()

	func _arrange() -> void:
		var middle := size.y * 0.5
		player_name.position = Vector2(5, roundf(size.y * 0.58))
		player_name.size = Vector2(maxf(0.0, size.x - 10), 24)
		status.position = Vector2(2, roundf(size.y * 0.78) if occupied else middle + 5)
		status.size = Vector2(maxf(0.0, size.x - 4), 20)
		host_badge.position = Vector2(6, 5)
		host_badge.size = Vector2(29, 16)
		self_badge.position = Vector2(size.x - 25, 5)
		self_badge.size = Vector2(19, 16)

	func _draw() -> void:
		var center := Vector2(size.x * 0.5, size.y * 0.5 - 11.0)
		if not occupied:
			draw_style_box(frame, Rect2(Vector2.ZERO, size))
			draw_circle(center, 12, Color("#4b6b79"), false, 1, true)
			draw_line(center - Vector2(5, 0), center + Vector2(5, 0), FADED, 1.3, true)
			draw_line(center - Vector2(0, 5), center + Vector2(0, 5), FADED, 1.3, true)
			return
		# The portrait stands on the painted dais; the lower nameplate stays clear.
		var finish := Color.WHITE if prepared else Color("#c7d3d3") if online else Color("#88959b")
		draw_texture_rect(Pavilion, Rect2(Vector2.ZERO, size), false, finish)
		var radius := minf(size.x * 0.225, size.y * 0.245)
		center.y = size.y * 0.315
		if portrait:
			var source := portrait.get_size()
			var extent := source * (radius * 2.1 / maxf(source.x, source.y))
			draw_texture_rect(portrait, Rect2(center - extent * 0.5, extent), false, Color.WHITE if online else Color("#b0b7bb"))
		else:
			draw_circle(center - Vector2(0, radius * 0.23), radius * 0.24, SILVER, true, -1, true)
			draw_arc(center + Vector2(0, radius * 0.45), radius * 0.38, PI, TAU, 16, SILVER, 3.0, true)
