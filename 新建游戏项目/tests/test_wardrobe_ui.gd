extends SceneTree
## Run headless, or pass -- --capture-dir=... to save actual rendered game windows.
const Wardrobe := preload("res://ui/wardrobe.gd")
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
	_check(root.gui_get_focus_owner() == page._page_buttons.shop, "shop did not acquire keyboard focus")
	for index in 22:
		await _key(KEY_TAB)
		_check(page.is_ancestor_of(root.gui_get_focus_owner()), "tab escaped the shop")
	_check(page._stage_name.text == "鲸鱼娘" and page._tiles.size() == 11, "shop should list eleven skins and preview the first locked one")
	await _tap("Page_closet")
	_check(page._tiles.keys() == ["milk_frog", "chubby", "bean_bun"], "offline closet should include starters with legacy cache")
	await _tap("Page_shop")
	await _tap("Item_bean_bun")
	await _tap("Slot_trail")
	await _tap("Item_stars")
	page._stage.motion("roll")
	for i in 18:
		page._stage._sample_motion()
	var preview_ball = page._stage.ball
	var visible_stars := false
	for point: Vector2 in preview_ball._stars:
		if point.distance_to(preview_ball.position) > preview_ball._radius:
			visible_stars = true
	_check(visible_stars, "star trail obscured by the preview ball")
	if not captures.is_empty() and DisplayServer.get_name() != "headless":
		await _capture("bean_bun_stars")
	for pose: String in ["bounce", "aim", "roll", "still"]:
		await _tap("Pose_" + pose)
		_check(page._pose == pose, "preview motion failed " + pose)
	await _tap("Trial")
	_check(actions.back() == {"verb": "try", "payload": {"skin": "bean_bun", "trail": "stars"}}, "off-grid two-slot trial")
	_check(profile.balance == 0 and profile.owned.size() == 2 and profile.equipped.skin == "milk_frog", "preview wrote formal state")
	await _tap("Primary")
	_check(actions.back().verb == "connect", "offline unlock should open connection")
	page.update_profile(profile, true)
	await _tap("Slot_skin")
	await _tap("Item_chubby")
	_check(page._primary.disabled and page._primary.text == "等待服务器更新", "do not offer an old host's paid skin as a zero-cost purchase")
	await _tap("Item_bean_bun")
	await _tap("Slot_trail")
	page.hide()
	profile.owned.append_array(["chubby", "bean_bun"])
	page.resume(profile, true)
	_check(page._slot == "trail" and page._preview_outfit == {"skin": "bean_bun", "trail": "stars"}, "connecting reset preview")
	_check(root.gui_get_focus_owner() == page._page_buttons.shop, "return from connection page kept stale focus")
	_check(page._primary.disabled and page._primary.text == "还差 80 币", "insufficient funds feedback")
	profile.balance = 80
	page.update_profile(profile, true)
	await _tap("Primary")
	_check(page._primary.text == "确认支付 80 币" and page._secondary.text == "取消", "purchase cost confirmation")
	await _tap("Trial")
	_check(page._primary.text == "解锁 · 80 币", "cancel purchase")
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
		for entry: Array in [["wawa", "娃娃"], ["milk_mouse", "奶鼠"]]:
			await _tap("Item_" + entry[0])
			_check(page._stage_name.text == entry[1], "%s could not be selected at %s" % [entry[1], extent])
			await _tap("Trial")
			_check(actions.back().verb == "try" and actions.back().payload.skin == entry[0], "%s trial unavailable at %s" % [entry[1], extent])
		page._scroll.scroll_vertical = 0
		if not captures.is_empty() and DisplayServer.get_name() != "headless":
			await _tap("Item_wawa" if extent.x > 960 else "Item_milk_mouse")
			await _capture("shop_%dx%d" % [extent.x, extent.y])
	await _key(KEY_ESCAPE)
	_check(actions.back().verb == "back", "Escape should return to the previous screen")
	page.free()
	for problem in errors:
		printerr("FAIL ", problem)
	print("WARDROBE_UI_ERRORS=", errors.size())
	quit(int(not errors.is_empty()))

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

func _tap(node_name: String) -> void:
	var target := page.find_child(node_name, true, false) as Button
	if target == null or not target.is_visible_in_tree() or target.disabled:
		_check(false, "missing or disabled " + node_name)
		return
	if page._scroll.is_ancestor_of(target):
		page._scroll.ensure_control_visible(target)
	await _settle()
	var p := target.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = p
		event.global_position = p
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
	await _settle()

func _check(ok: bool, reason: String) -> void:
	if not ok:
		errors.append(reason)

func _capture(id: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png(captures.path_join(id + ".png")) == OK, "screenshot " + id)
