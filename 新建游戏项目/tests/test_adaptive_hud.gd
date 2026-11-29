extends RefCounted

const HUD := preload("res://ui/drum_hud.gd")

## Resize one live viewport. The same panels and buttons must move with it.
static func run(tree: SceneTree) -> PackedStringArray:
	var errors := PackedStringArray()
	var viewport := SubViewport.new()
	tree.root.add_child(viewport)
	var hud := HUD.new()
	viewport.add_child(hud)
	var submissions: Array[String] = []
	hud.nickname_submitted.connect(func(value: String) -> void:
		submissions.append(value)
		hud.set_nickname("大杯奶茶" if value == "写入故障" else value, value == "写入故障"))
	hud.set_nickname("冠军选手")
	var nickname: LineEdit = hud.find_child("PlayerNickname", true, false)
	hud._tag._pen.pressed.emit()
	if not nickname.has_focus() or nickname.max_length != 10:
		errors.append("edit nickname action did not open the limited name editor")
	nickname.text = "大杯奶茶"
	nickname.text_submitted.emit(nickname.text)
	nickname.grab_focus()
	nickname.text = "  "
	nickname.release_focus()
	if submissions != ["大杯奶茶"] or nickname.text != "大杯奶茶":
		errors.append("submit or empty nickname did not preserve the saved value")
	nickname.grab_focus()
	nickname.text = "写入故障"
	nickname.release_focus()
	if nickname.text != "大杯奶茶" or hud._tag._pen.text != "未保存":
		errors.append("failed nickname save did not show the original value and feedback")
	var ordered: Array[Dictionary] = []
	for seat: int in [1, 2, 3, 4, 0, 5, 6]:
		var index := ordered.size()
		ordered.append({"seat": seat, "name": "奶蛙" if seat == 0 else "人机 %d" % seat,
				"score": 70 - 10 * maxi(index - 1, 0), "rank": 1 if index < 2 else index + 1,
				"best_combo": 12 if seat == 0 else 4})
	var signals := []
	hud.start_requested.connect(func() -> void: signals.append("start"))
	hud.restart_requested.connect(func() -> void: signals.append("restart"))
	hud.setup_requested.connect(func() -> void: signals.append("setup"))
	hud.pause_requested.connect(func() -> void: signals.append("pause"))
	hud.resume_requested.connect(func() -> void: signals.append("resume"))
	if hud.selected_difficulty != 1:
		errors.append("new practice should start with medium AI")
	for shape: Vector2i in [Vector2i(1152, 648), Vector2i(1440, 648), Vector2i(640, 360),
			Vector2i(380, 720), Vector2i(480, 720), Vector2i(960, 432), Vector2i(720, 450), Vector2i(1024, 768)]:
		viewport.size = shape
		hud.show_intro()
		await tree.process_frame
		await tree.process_frame
		var frame := Rect2(Vector2.ZERO, Vector2(shape)).grow(1.0)
		var card := hud._menu.get_global_rect()
		var button := hud._button.get_global_rect()
		var art := hud._art.get_global_rect()
		var gallery := hud._mode_buttons.get_global_rect()
		if not frame.encloses(card) or not card.encloses(button) or not card.encloses(gallery):
			errors.append("controls clipped at %s, card=%s button=%s gallery=%s" % [shape, card, button, gallery])
		var header := hud._tag.get_global_rect()
		var shop := hud._boutique.get_global_rect()
		if not frame.encloses(header) or not frame.encloses(shop) or shop.intersects(header):
			errors.append("nickname and wardrobe entrance overlap at %s" % shape)
		var levels := hud._levels.get_global_rect()
		if levels.intersects(button) or not card.encloses(levels) or not frame.encloses(hud._change.get_global_rect()):
			errors.append("practice controls overlap or exceed the viewport at %s" % shape)
		if art.intersects(gallery) or gallery.intersects(levels) or (shape.x < shape.y and art.end.y > gallery.position.y):
			errors.append("art and mode gallery failed to reflow at %s" % shape)
		for line: Label in [hud._eyebrow, hud._headline, hud._detail, hud._description]:
			if line.is_visible_in_tree():
				errors.append("redundant lobby copy is visible at %s" % shape)
		for tile: Button in hud._mode_buttons.get_children():
			var bounds := tile.get_global_rect()
			if not gallery.grow(1).encloses(bounds) or bounds.size.y < 76 or tile._image.texture == null:
				errors.append("mode cover clipped, blank or too small at %s" % shape)
		for level in 3:
			var option: Button = hud._levels.get_child(level)
			option.button_pressed = true
			option.pressed.emit()
			if hud.selected_difficulty != level or not card.encloses(option.get_global_rect()):
				errors.append("difficulty %d not selectable at %s" % [level, shape])
		hud.start_button.pressed.emit()
		hud.update_standings(ordered)
		if hud._live_board.rows.map(func(row: Dictionary) -> int: return row.seat) != [1, 2, 3, 0]:
			errors.append("top three and player's own row should remain visible")
		hud.show_result(40, 12)
		await tree.process_frame
		await tree.process_frame
		var result_card := hud.modal_card.get_global_rect()
		if not result_card.encloses(hud.start_button.get_global_rect()) or hud.start_button.text != "再来一局":
			errors.append("result action not visible at %s" % shape)
		if not result_card.encloses(hud._change.get_global_rect()) or not hud._final_scroll.is_visible_in_tree():
			errors.append("result list or difficulty action clipped at %s" % shape)
		if hud._final_board.rows != ordered or not hud._headline.text.contains("第 5 名") or not hud._detail.text.contains("2 位选手并列第一"):
			errors.append("final standings lost an entrant, tie or player's rank")
		hud.start_button.pressed.emit()
		hud._change.pressed.emit()
		hud.show_play()
		hud.show_countdown(3)
		if hud._count.text != "3" or not hud.blocks_input(Vector2.ONE):
			errors.append("ready countdown allowed an early launch")
		hud.show_countdown(0)
		hud.update_status(29, 12340, 3, 12, true)
		hud.play_launch()
		hud.update_items(7, 3)
		hud.show_pickup(&"grow")
		var occupied: Array[Rect2] = []
		for panel: Control in [hud._brand, hud._clock, hud._ranking, hud._items_box, hud._pickup_box, hud._combo_box, hud._pause]:
			var box := panel.get_global_rect()
			if not frame.encloses(box) or not hud.blocks_input(box.get_center()):
				errors.append("HUD visibility or hit test failed at %s" % shape)
			for other in occupied:
				if box.intersects(other):
					errors.append("HUD panels overlap at %s" % shape)
			occupied.append(box)
		if not hud._items.text.contains("7 秒") or not hud._items.text.contains("3 秒"):
			errors.append("concurrent pickup timers not visible")
		hud._pause.pressed.emit()
		hud.show_paused()
		if not hud.blocks_input(Vector2.ONE) or not hud._pickup_timer.paused or hud._change.text != "返回设置":
			errors.append("pause did not lock play or give a return route")
		hud.start_button.pressed.emit()
		hud.hide_paused()
		if not hud._play.is_visible_in_tree() or not hud._items_box.is_visible_in_tree() or hud._pickup_timer.paused:
			errors.append("resume did not preserve gameplay HUD")
		if signals != ["start", "restart", "setup", "pause", "resume"]:
			errors.append("unexpected practice action signals: %s" % [signals])
		signals.clear()
		hud.update_items(0, 0)
		if hud._items_box.visible:
			errors.append("expired pickup still displayed")
	hud.show_intro(180, 30, 2, 0)
	if hud._levels.is_visible_in_tree() or hud._eyebrow.is_visible_in_tree():
		errors.append("zero-bot practice should hide bot difficulty and roster")
	viewport.queue_free()
	await tree.create_timer(0.25).timeout
	return errors
