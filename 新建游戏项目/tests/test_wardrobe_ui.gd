extends SceneTree
## Run headless, or pass -- --capture-dir=... to save actual rendered game windows.
const Wardrobe := preload("res://ui/wardrobe.gd")
const RHYTHM_IMPACT := "fx_9920eb4d88666e3ab285"
var page := Wardrobe.new()
var actions: Array[Dictionary] = []
var errors := PackedStringArray()
var captures := ""

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			captures = arg.trim_prefix("--capture-dir=")
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1152, 648)
	root.add_child(page)
	page.action_requested.connect(func(verb: String, payload: Dictionary):
		actions.append({"verb": verb, "payload": payload.duplicate()}))
	var profile := {"balance": 0, "owned": ["milk_frog", "basic"], "equipped": {"skin": "milk_frog", "trail": "basic"}}
	page.open(profile, false)
	await _settle()
	_check(page._wallet.text == "—" and page._hint.visible and page._hint.text.contains("售价 120 币"), "first offline browse shows the skin price while the wallet is unknown")
	_check(page._emblem.texture != null and page._stage.platform != null, "shop artwork loaded")
	_check(page._wallet.find_prev_valid_focus() == page._page_buttons.closet,
			"keyboard navigation goes straight from closet to wallet")
	if not captures.is_empty() and DisplayServer.get_name() != "headless":
		await _capture("shop_open")
	var start: Vector2 = page._tiles.bean_bun.get_global_rect().get_center()
	var before_swipe := page._selected()
	await _swipe_grid(start, Vector2(0, -80))
	_check(page._scroll.scroll_vertical > 0 and before_swipe == page._selected(), "swiping a product card should scroll without selecting it")
	page._scroll.scroll_vertical = 0
	page._page_buttons.shop.grab_focus()
	_check(root.gui_get_focus_owner() == page._page_buttons.shop, "shop did not acquire keyboard focus")
	for index in 22:
		await _key(KEY_TAB)
		_check(page.is_ancestor_of(root.gui_get_focus_owner()), "tab escaped the shop")
	_check(page._stage_name.text == "鲸鱼娘" and page._tiles.size() == 14, "shop should list fourteen skins and preview the first locked one")
	await _tap("Page_closet")
	_check(page._tiles.keys() == ["milk_frog", "chubby", "bean_bun"], "offline closet should include starters with legacy cache")
	await _tap("Page_shop")
	await _tap("Item_bean_bun")
	_check(page._primary.text == "装备" and page._secondary.text == "离线试用", "simple offline actions on an owned skin")
	await _tap("Primary")
	_check(actions.back() == {"verb":"equip", "payload":{"item":"bean_bun"}}, "owned starter equips without a login action")
	page.update_profile(profile, false)
	await _tap("Slot_trail")
	await _tap("Item_stars")
	page._stage.motion("roll")
	for i in 18:
		page._stage._sample_motion()
	var preview_ball = page._stage.ball
	var visible_stars := false
	for i in preview_ball.vfx.particle_count():
		if preview_ball.vfx.particle_position(i).distance_to(preview_ball.position) > preview_ball._radius:
			visible_stars = true
	_check(visible_stars, "star trail obscured by the preview ball")
	if not captures.is_empty() and DisplayServer.get_name() != "headless":
		await _capture("bean_bun_stars")
	for pose: String in ["bounce", "aim", "roll", "still"]:
		await _tap("Pose_" + pose)
		_check(page._pose == pose, "preview motion failed " + pose)
	await _tap("Trial")
	_check(actions.back() == {"verb": "try", "payload": {"skin": "bean_bun", "trail": "stars", "impact": "tap"}}, "off-grid trial includes default contact effect")
	await _tap("Slot_impact")
	var shelf := page._scroll.get_global_rect()
	var swipe_start := shelf.position + shelf.size * Vector2(0.16, 0.72)
	for gesture in 2:
		await _swipe_grid(swipe_start, Vector2.UP * shelf.size.y * 0.62)
	var rhythm_card := page._tiles.get(RHYTHM_IMPACT) as Button
	_check(rhythm_card != null and shelf.has_point(rhythm_card.get_global_rect().get_center())
			and rhythm_card.accessibility_name == "节奏律动，100 币", "swiping the shelf should reveal the rhythm impact at 100 coins")
	await _tap("Item_" + RHYTHM_IMPACT)
	_check(page._stage_name.text == "节奏律动" and page._pose == "bounce" and page._stage.ball.impact_id == RHYTHM_IMPACT,
			"selecting the rhythm impact should open its bounce preview")
	if not captures.is_empty() and DisplayServer.get_name() != "headless":
		page._stage.motion("bounce")
		for i in 41:
			page._stage._sample_motion()
		await _capture("rhythm_impact_100")
	await _tap("Item_prism")
	_check(page._pose == "bounce" and page._stage.ball.impact_id == "prism", "selected contact effect previews its actual bounce")
	await _tap("Trial")
	_check(actions.back().payload == {"skin": "bean_bun", "trail": "stars", "impact": "prism"}, "three independent trial slots")
	if not captures.is_empty() and DisplayServer.get_name() != "headless":
		page._stage.motion("bounce")
		for i in 41:
			page._stage._sample_motion()
		await _capture("prism_contact")
	await _tap("Slot_trail")
	_check(profile.balance == 0 and profile.owned.size() == 2 and profile.equipped.skin == "milk_frog", "preview wrote formal state")
	await _tap("Primary")
	_check(actions.back().verb == "connect", "offline unlock should request wallet authentication")
	page.update_profile(profile, true)
	await _tap("Slot_skin")
	await _tap("Item_chubby")
	_check(page._primary.disabled and page._primary.text == "解锁" and page._hint.text.contains("服务器更新"), "old host's missing starter has a separate explanation")
	await _tap("Item_bean_bun")
	await _tap("Slot_trail")
	profile.owned.append_array(["chubby", "bean_bun"])
	page.update_profile(profile, true)
	_check(page._slot == "trail" and page._preview_outfit == {"skin": "bean_bun", "trail": "stars", "impact": "prism"}, "wallet refresh preserves the current preview")
	_check(page._wallet.text == "0", "connected browsing retains the compact wallet")
	_check(page._primary.disabled and page._hint.text.contains("售价 80 币") and page._hint.text.contains("还差 80 币"), "insufficient funds feedback")
	profile.balance = 80
	page.update_profile(profile, true)
	await _tap("Primary")
	_check(page._primary.text == "确认支付 80 币" and page._secondary.text == "取消", "purchase cost confirmation")
	_check(page._hint.visible and page._hint.text.contains("余额"), "confirmation gives the remaining balance")
	await _tap("Trial")
	_check(page._primary.text == "解锁" and page._secondary.text == "离线试用", "cancel purchase")
	page.update_profile(profile, false)
	await _tap("Primary")
	await _tap("Trial")
	var cancelled := actions.size()
	page.update_profile(profile, true)
	_check(actions.size() == cancelled and page._primary.text == "解锁" and not page._confirming, "cancelling during authentication discards the pending purchase confirmation")
	page.update_profile(profile, false)
	await _tap("Primary")
	var requests := actions.size()
	page.update_profile(profile, true)
	_check(page._primary.text == "确认支付 80 币" and actions.size() == requests, "reconnect resumes the selected unlock at confirmation without spending")
	await _tap("Trial")
	page.update_profile(profile, false)
	await _tap("Wallet")
	page.update_profile(profile, true)
	_check(page._primary.text == "解锁" and not page._confirming, "connecting from the wallet does not start a purchase")
	await _tap("Primary")
	await _key(KEY_ESCAPE)
	_check(not page._confirming and actions.back().verb != "back", "Escape must first cancel payment confirmation")
	await _tap("Primary")
	await _tap("Primary")
	_check(actions.back() == {"verb": "buy", "payload": {"item": "stars"}} and page._primary.disabled, "single pending purchase")
	profile.balance = 0
	profile.owned.append("stars")
	page.update_profile(profile, true, "已解锁跳跳星")
	await _tap("Primary")
	_check(actions.back() == {"verb": "equip", "payload": {"item": "stars"}}, "equip unlocked item")
	profile.equipped.trail = "stars"
	page.update_profile(profile, true)
	_check(page._primary.text == "已装备" and page._primary.disabled, "wearing label")
	await _tap("Page_closet")
	await _tap("Slot_skin")
	_check(page._tiles.keys() == ["milk_frog", "chubby", "bean_bun"], "online closet should show all three owned skins")
	await _tap("Slot_trail")
	await _tap("Item_basic")
	_check(page._tiles.size() == 2 and not page._primary.disabled, "owned slot selection")
	if not captures.is_empty() and DisplayServer.get_name() != "headless":
		await _capture("closet_equipped")
	await _tap("Primary")
	_check(actions.back().verb == "equip" and actions.back().payload.item == "basic", "equip default trail again")
	profile.equipped.trail = "basic"
	page.update_profile(profile, false)
	for extent: Vector2i in [Vector2i(1152, 648), Vector2i(960, 432), Vector2i(640, 360), Vector2i(480, 720)]:
		root.size = extent
		page.open(profile, false)
		await _settle()
		var bounds := root.get_visible_rect().grow(2)
		_check(bounds.encloses(page._sheet.get_global_rect()), "sheet clipped at %s" % extent)
		_check(page._sheet.get_global_rect().grow(2).encloses(page._header.get_global_rect()), "header clipped at %s" % extent)
		var stage_before_scroll := page._stage.get_global_rect()
		_check(bounds.encloses(page._primary.get_global_rect()) and bounds.encloses(page._secondary.get_global_rect()), "purchase or trial clipped at %s" % extent)
		for entry: Array in [["wawa", "娃娃"], ["milk_mouse", "奶鼠"], ["milk_kun", "奶坤"], ["kunkun", "坤坤"], ["daodun", "刀盾"]]:
			await _tap("Item_" + entry[0])
			_check(page._stage_name.text == entry[1], "%s could not be selected at %s" % [entry[1], extent])
			await _tap("Trial")
			_check(actions.back().verb == "try" and actions.back().payload.skin == entry[0], "%s trial unavailable at %s" % [entry[1], extent])
		_check(stage_before_scroll.is_equal_approx(page._stage.get_global_rect()), "scroll moved the preview at %s" % extent)
		page._scroll.scroll_vertical = 0
		if not captures.is_empty() and DisplayServer.get_name() != "headless":
			await _tap("Item_kunkun" if extent.x > 960 else "Item_daodun")
			await _capture("shop_%dx%d" % [extent.x, extent.y])
	await _key(KEY_ESCAPE)
	_check(actions.back().verb == "back", "Escape should return to the previous screen")
	await _purchase_last_row()
	page.free()
	for problem in errors:
		printerr("FAIL ", problem)
	print("WARDROBE_UI_ERRORS=", errors.size())
	quit(int(not errors.is_empty()))

func _purchase_last_row() -> void:
	root.size = Vector2i(1152, 648)
	var owned := ["milk_frog", "chubby", "bean_bun", "whale_girl", "doudou", "baobao", "haha", "jiji", "mimi", "basic", "stars"]
	var profile := {"balance": 600, "owned": owned, "equipped": {"skin": "mimi", "trail": "stars"}}
	page.open(profile, true)
	await _settle()
	for skin: String in ["wawa", "milk_mouse", "milk_kun", "kunkun", "daodun"]:
		await _tap("Page_shop")
		await _tap("Item_" + skin)
		await _tap("Primary")
		await _tap("Primary")
		_check(actions.back() == {"verb": "buy", "payload": {"item": skin}}, "buy last-row item " + skin)
		profile.owned.append(skin)
		profile.balance -= 120
		page.update_profile(profile, true)
		await _tap("Page_closet")
		await _tap("Slot_skin")
		await _tap("Item_" + skin)
		await _tap("Primary")
		_check(actions.back() == {"verb": "equip", "payload": {"item": skin}}, "equip from newly expanded closet " + skin)
		profile.equipped.skin = skin
		page.update_profile(profile, true)

func _settle() -> void:
	for n in 3:
		await process_frame

func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)
	await _settle()

func _swipe_grid(start: Vector2, distance: Vector2) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = start
	touch.pressed = true
	root.push_input(touch, true)
	for index in range(1, 5):
		var drag := InputEventScreenDrag.new()
		drag.relative = distance / 4.0
		drag.position = start + index * drag.relative
		root.push_input(drag, true)
		await process_frame
	touch = InputEventScreenTouch.new()
	touch.position = start + distance
	touch.pressed = false
	root.push_input(touch, true)
	await _settle()

func _touch_tap(point: Vector2) -> void:
	for pressed in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.position = point
		touch.pressed = pressed
		root.push_input(touch, true)

func _tap(node_name: String) -> void:
	var target := page.find_child(node_name, true, false) as Button
	if target == null or not target.is_visible_in_tree() or target.disabled:
		_check(false, "missing or disabled " + node_name)
		return
	if page._scroll.is_ancestor_of(target):
		page._scroll.reveal_card(target)
	await _settle()
	var p := target.get_global_rect().get_center()
	if node_name.begins_with("Item_"):
		_check(page._scroll.get_global_rect().has_point(p), "item outside catalog after scrolling: %s at %s" % [node_name, p])
		_touch_tap(p)
	else:
		for down in [true, false]:
			var event := InputEventMouseButton.new()
			event.position = p
			event.global_position = p
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = down
			root.push_input(event, true)
	await _settle()
	if node_name.begins_with("Item_"):
		_check(page._selected() == node_name.trim_prefix("Item_"), "touch did not choose " + node_name)

func _check(ok: bool, reason: String) -> void:
	if not ok:
		errors.append(reason)

func _capture(id: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png(captures.path_join(id + ".png")) == OK, "screenshot " + id)
