extends RefCounted

const HUD := preload("res://ui/drum_hud.gd")

## Resize one live viewport. The same panels and buttons must move with it.
static func run(tree: SceneTree) -> PackedStringArray:
	var errors := PackedStringArray()
	var viewport := SubViewport.new()
	tree.root.add_child(viewport)
	var hud := HUD.new()
	viewport.add_child(hud)
	hud.set_personal_best(12840)
	if hud._best_badge.accessibility_name != "历史最高得分 12840":
		errors.append("record plaque did not receive the player's score")
	var shop_entries: Array[bool] = []
	hud.wardrobe_requested.connect(func() -> void: shop_entries.append(true))
	hud.set_outfit("milk_mouse", "stars", true)
	if hud._postcard.portrait != hud.Catalog.item("milk_mouse").portrait:
		errors.append("trial skin did not reach the clickable avatar")
	hud.set_outfit("chubby", "basic")
	if hud._postcard.portrait != hud.Catalog.item("chubby").portrait:
		errors.append("official skin did not replace the trial avatar")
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
		for action_art in [hud._practice_art, hud._online_art]:
			var area := Rect2(Vector2.ZERO, action_art.size)
			if not action_art._title_rect.has_area() or not area.encloses(action_art._title_rect):
				errors.append("lobby action lettering clipped at %s" % shape)
		var prefix: Rect2 = hud._practice_art._start_rect
		if not prefix.has_area() or prefix.end.x > hud._practice_art._title_rect.position.x or prefix.position.x < 0:
			errors.append("start lettering overlaps mode or extends outside button at %s" % shape)
		var badge := hud._best_badge.get_global_rect()
		var name_plate := hud._tag.get_global_rect()
		var portrait_button := hud._postcard.avatar_button
		var portrait := portrait_button.get_global_rect()
		var artwork := hud._postcard.get_global_transform()
		var title := artwork * hud._postcard._title_rect
		var podium := artwork * hud._postcard._podium_rect
		var shop := hud._boutique.get_global_rect()
		if not art.grow(1).encloses(badge) or not art.grow(1).encloses(name_plate) or not frame.encloses(shop):
			errors.append("profile control clipped at %s" % shape)
		if badge.end.y > title.position.y or title.end.y > portrait.get_center().y or podium.end.y > name_plate.position.y or shop.intersects(badge):
			errors.append("record, title, avatar and nickname out of order at %s" % shape)
		portrait_button.pressed.emit()
		hud.focus_wardrobe_button()
		if not portrait_button.has_focus() or shop_entries.size() != 1:
			errors.append("avatar shop action or return focus failed at %s" % shape)
		hud._boutique.pressed.emit()
		hud.focus_wardrobe_button()
		if not hud._boutique.has_focus() or shop_entries.size() != 2:
			errors.append("boutique sign shop action or return focus failed at %s" % shape)
		if not hud._boutique.get_theme_stylebox("focus") is StyleBoxEmpty:
			errors.append("the focused boutique sign has an outer frame at %s" % shape)
		shop_entries.clear()
		var levels := hud._levels.get_global_rect()
		if levels.intersects(button) or not card.encloses(levels) or not frame.encloses(hud._change.get_global_rect()):
			errors.append("practice controls overlap or exceed the viewport at %s" % shape)
		if art.intersects(gallery) or gallery.intersects(levels) or (shape.x < shape.y and art.end.y > gallery.position.y):
			errors.append("art and mode gallery failed to reflow at %s" % shape)
		for line: Label in [hud._eyebrow, hud._headline, hud._detail, hud._description]:
			if line.is_visible_in_tree():
				errors.append("redundant lobby copy is visible at %s" % shape)
		var first_baseline := -1.0
		for tile: Button in hud._mode_buttons.get_children():
			var bounds := tile.get_global_rect()
			if not gallery.grow(1).encloses(bounds) or bounds.size.y < 76 or tile._image.texture == null:
				errors.append("mode cover clipped, blank or too small at %s" % shape)
			if tile._wordmark.texture == null or tile.accessibility_name != hud.Modes.title(str(tile.name)) or not bounds.grow(1).encloses(tile._wordmark.get_global_rect()):
				errors.append("illustrated mode title missing, clipped or inaccessible at %s" % shape)
			else:
				var art_box: Rect2 = tile._wordmark.get_global_rect()
				var baseline: float = art_box.position.y + art_box.size.y * float(tile.FACE_BASELINES[str(tile.name)]) / tile._wordmark.texture.get_height()
				if first_baseline >= 0.0 and absf(first_baseline - baseline) > 1.0:
					errors.append("illustrated titles have uneven baselines at %s" % shape)
				first_baseline = baseline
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
		if hud._practice_art.is_visible_in_tree() or hud._button.get_theme_color("font_color").a < 1.0:
			errors.append("result button did not restore its native label")
		if portrait_button.is_visible_in_tree() or hud._tag.is_visible_in_tree() or hud._best_badge.is_visible_in_tree():
			errors.append("lobby controls appeared over the result board")
		await tree.process_frame
		await tree.process_frame
		var result_card := hud.modal_card.get_global_rect()
		if not result_card.encloses(hud.start_button.get_global_rect()) or hud.start_button.text != "再来一局":
			errors.append("result action not visible at %s" % shape)
		if not result_card.encloses(hud._change.get_global_rect()) or not hud._final_scroll.is_visible_in_tree():
			errors.append("result list or difficulty action clipped at %s" % shape)
		if hud._final_scroll.get_global_rect().intersects(hud._actions.get_global_rect()):
			errors.append("result list overlaps the action buttons at %s" % shape)
		if hud._final_board.rows != ordered or not hud._headline.text.contains("第 5 名") or not hud._detail.text.contains("2 位选手并列第一"):
			errors.append("final standings lost an entrant, tie or player's rank")
		if not hud._medal.is_visible_in_tree() or hud._change.text != "返回大厅" or hud._sheet._particles.particle_count() == 0:
			errors.append("result lost its local rank celebration or lobby route")
		hud.start_button.pressed.emit()
		hud._change.pressed.emit()
		hud.show_play()
		hud.show_countdown(3)
		if hud._count.text != "3" or not hud.blocks_input(Vector2.ONE):
			errors.append("ready countdown allowed an early launch")
		hud.show_countdown(0)
		hud.update_status(150, 10, 1, 1, false)
		var regular_clock_height := hud._clock.size.y
		if hud._phase.visible or hud._time.text != "02:30":
			errors.append("ordinary timer should show only the time")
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
		if hud._grow_label.text != "变大 7 秒" or hud._speed_label.text != "加速 3 秒":
			errors.append("concurrent pickup timers not visible")
		if hud._points_label.text != "12340" or hud._mode_mark.texture == null or not hud._phase.text.contains("双倍") or hud._clock.size.y <= regular_clock_height:
			errors.append("personal points, illustrated match title or phase missing")
		hud.set_playing_mode("escape")
		hud.escape_status({"phase":"open", "lives":[3], "protected_left":[0.0]}, 0)
		if hud._phase.visible or not hud._phase.text.is_empty() or hud._clock.size.y != regular_clock_height:
			errors.append("safe phase should return to the time-only clock")
		hud.escape_status({"phase":"warning", "lives":[2], "protected_left":[1.5]}, 0)
		if hud._phase.text != "即将缩圈" or hud._points_label.text != "2" or not hud._combo.text.contains("保护  2 秒"):
			errors.append("escape phase, lives or protection missing")
		hud.show_respawn()
		if not hud._pickup_box.visible:
			errors.append("living seat should receive its respawn notice")
		hud.escape_status({"phase":"shrink", "lives":[0], "protected_left":[0]}, 0)
		if not hud._combo.text.contains("观战") or not hud._combo_box.visible or hud._pickup_box.visible or not hud._pickup_timer.is_stopped():
			errors.append("eliminated player must see spectator status without a stale respawn notice")
		hud.set_playing_mode("drum")
		hud._pause.pressed.emit()
		hud.show_paused()
		if not hud.blocks_input(Vector2.ONE) or not hud._pickup_timer.paused or hud._change.text != "返回大厅":
			errors.append("pause did not lock play or give a return route")
		if hud._medal.is_visible_in_tree() or not hud._pause_progress.is_visible_in_tree() or hud._sheet.is_processing():
			errors.append("offline pause should display remaining time without the finale effects")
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
		hud.set_playing_mode("drum")
		var expanded := hud._ranking.get_global_rect()
		var bottom_row := Vector2(expanded.position.x + expanded.size.x * 0.4, expanded.end.y - 10)
		hud._rank_tab.button_pressed = true
		hud._rank_tween.custom_step(0.20)
		if hud._live_board.visible or hud._rank_tab.text != "第 5 名" or hud.blocks_input(bottom_row):
			errors.append("folding the rankings lost personal rank or did not free aiming space at %s" % shape)
		hud._rank_tab.button_pressed = false
		hud._rank_tween.custom_step(0.20)
		if not hud._live_board.visible or not hud.blocks_input(bottom_row) or hud._ranking.get_global_rect() != expanded:
			errors.append("expanding the rankings failed to restore correct bounds at %s" % shape)
	viewport.size = Vector2i(1152, 648)
	var last_font_size := 100
	for count: int in [1, 4, 7, 10, 20]:
		var entrants: Array[Dictionary] = []
		for seat in count:
			entrants.append({"seat":seat, "name":"第十名的十字昵称测试", "rank":seat + 1,
				"score":12345 - seat, "status":"disconnected" if seat == count - 1 else ""})
		hud.update_standings(entrants)
		hud.show_result(12345, 3)
		await tree.process_frame
		await tree.process_frame
		var board := hud._final_board
		var font_size := board._result_font_size(board._result_row_height())
		if board.rows.size() != count or font_size > last_font_size or (count == 7 and font_size < 20):
			errors.append("result type did not fit %d entrants (%d px)" % [count, font_size])
		if count <= 10 and hud._final_scroll.get_v_scroll_bar().visible:
			errors.append("standard landscape result scrolls unnecessarily at %d entrants" % count)
		if count == 20:
			hud._final_scroll.scroll_vertical = 10000
			if hud._final_scroll.scroll_vertical == 0 or font_size < 16:
				errors.append("long results should scroll all seats at a legible font size")
		last_font_size = font_size
	for placement in [1, 2, 3, 4, 7, 10]:
		hud.show_play()
		var finishers: Array[Dictionary] = [
			{"name":"同名次选手","seat":1,"score":80,"rank":placement},
			{"name":"本机选手","seat":0,"score":80,"rank":placement},
		]
		hud.update_standings(finishers)
		hud.show_result(80, 1)
		if hud._medal.tier != mini(placement, 4) or hud._medal.is_processing() != (placement <= 3):
			errors.append("incorrect medal or animation for rank %d" % placement)
		hud._sheet._process(0.32)
		hud.show_result(80, 1)
		if not hud._sheet._second_volley:
			errors.append("duplicate finish restarted the confetti for rank %d" % placement)
		if placement <= 3:
			hud._medal._process(1.6)
			if hud._medal.is_processing():
				errors.append("podium medal must settle after its entrance")
	hud.show_intro(180, 30, 2, 0)
	if hud._sheet._particles.particle_count() > 0 or hud._medal.is_processing():
		errors.append("result effects leaked back into the lobby")
	var has_difficulty := hud._level_group.get_buttons().any(func(b: BaseButton) -> bool: return b.is_visible_in_tree())
	if has_difficulty or hud._eyebrow.is_visible_in_tree() or not hud._map_picker.is_visible_in_tree():
		errors.append("solo practice keeps map selection and hides bot difficulty and roster")
	viewport.queue_free()
	await tree.create_timer(0.25).timeout
	return errors
