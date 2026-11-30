extends "res://tests/test_network_play.gd"
## Actual client, dedicated UDP server and five peers. Earn every coin through matches.
const PAID_SKINS := ["whale_girl", "doudou", "baobao", "haha", "jiji", "mimi", "wawa", "milk_mouse", "milk_kun", "kunkun", "daodun"]
const STAR_ORBIT := "fx_d5084253771d73478bba" # 星轨回廊
const DRUM_WAVE := "fx_22588a7b541366f6d47f" # 鼓浪破空
var peers: Array[Client] = []
var client_files: String
var address: String
var expected_coins := 0

func _initialize() -> void:
	create_timer(300).timeout.connect(func(): _check(false, "shop journey deadline"); _finish())
	_run.call_deferred()

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			capture_dir = arg.trim_prefix("--capture-dir=")
	mode = "wardrobe"
	if not _launch_server(2, 0):
		_finish()
		return
	client_files = "user://test_runs/%d_%d/shop-client" % [OS.get_process_id(), port]
	address = "%s:%d" % [ADDRESS, port]
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1152, 648)
	_new_game()
	if await _wear_offline("bean_bun") and await _try_unowned_skins() and await _connect_from_shop(true) and await _equip_starters() and await _open_friends():
		for n in 5:
			peers.append(_make_client())
		if await _until(func(): return peers.all(func(c: Client): return c.online), "five network opponents"):
			await _earn_and_buy()
	game.queue_free()
	await process_frame
	await process_frame
	if failures.is_empty():
		_new_game()
		var owned: Array = game.account.profile.owned
		var expected := PAID_SKINS + ["milk_frog", "chubby", "bean_bun", "basic", "stars", "comet", "tap", "prism", STAR_ORBIT, DRUM_WAVE]
		_check(game.account.profile.coins == expected_coins and owned.size() == expected.size()
				and expected.all(func(id): return id in owned), "restarted client's offline wardrobe")
		_check(game.account.outfit() == {"skin":PAID_SKINS.back(),"trail":STAR_ORBIT,"impact":DRUM_WAVE}, "last confirmed outfit recovered offline")
		if await _try_once("chubby", "basic") and await _wear_offline("mimi"):
			game.queue_free()
			await process_frame
			await process_frame
			_new_game()
			_check(game.account.outfit() == {"skin":"mimi","trail":STAR_ORBIT,"impact":DRUM_WAVE}, "owned skin equipped offline survives restart")
			await _connect_from_shop()
			await _until(func(): return game.account.pending.is_empty() and game.account.profile.equipped.skin == "mimi", "same authority confirmed paid outfit chosen offline")
			_check(game.account.profile.coins == expected_coins and game.account.profile.equipped.trail == STAR_ORBIT and game.account.profile.equipped.impact == DRUM_WAVE, "sync kept balance and both effect slots")
		game.queue_free()
		await process_frame
	print("SHOP_JOURNEY_ERRORS=", failures.size())
	_finish()

func _new_game() -> void:
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	game.account.storage = client_files
	root.add_child(game)
	current_scene = game
	game.account.endpoint = address

func _wear_offline(skin: String) -> bool:
	if not await _press("商店与衣柜") or not await _shop_click("Item_" + skin) or not await _shop_click("Primary"):
		return false
	if not _check(not game.account.online and game.wardrobe._primary.text == "已装备" and game.account.outfit().skin == skin,
			"owned skin equips without connecting: " + skin):
		return false
	return await _shop_click("Back")

func _try_unowned_skins() -> bool:
	for skin: String in ["mimi", "wawa", "milk_mouse", "milk_kun", "kunkun", "daodun"]:
		if not _check(skin not in game.account.profile.owned, "locked before practice: " + skin):
			return false
		if not await _try_once(skin, STAR_ORBIT, DRUM_WAVE):
			return false
	return true

func _try_once(skin: String, trail: String, impact := "tap") -> bool:
	var official: Dictionary = game.account.outfit()
	var inventory: Array = game.account.profile.owned.duplicate()
	var coins := int(game.account.profile.coins)
	if not await _press("商店与衣柜"):
		return false
	if not await _shop_click("Item_" + skin) or not await _shop_click("Slot_trail") or not await _shop_click("Item_" + trail):
		return false
	if not await _shop_click("Slot_impact") or not await _shop_click("Item_" + impact):
		return false
	if not await _shop_click("Trial"):
		return false
	var actor: Node = game.court._balls[0].view
	_check(actor.skin_id == skin and actor.trail_id == trail and actor.impact_id == impact, "practice applies all three trial slots")
	game._return_to_menu()
	actor = game.court._balls[0].view
	return _check(actor.skin_id == official.skin and actor.trail_id == official.trail and actor.impact_id == official.impact
			and game.account.profile.coins == coins and game.account.profile.owned == inventory, "leaving practice restored all slots, inventory and balance")

func _connect_from_shop(leave_open := false) -> bool:
	if not await _press("商店与衣柜") or not await _shop_click("Slot_trail") or not await _shop_click("Item_stars") or not await _shop_click("Wallet"):
		return false
	if not await _until(func(): return game.account.online and game.screen == Game.Screen.WARDROBE, "login returns to wardrobe"):
		return false
	_check(game.wardrobe._slot == "trail" and game.wardrobe._selected() == "stars" and not game.lobby.visible and not game.hud.visible,
			"authenticated wardrobe preserves selected item and isolates keyboard focus")
	await _capture("connected_shop")
	return true if leave_open else await _shop_click("Back")

func _open_friends() -> bool:
	if not await _press("好友同玩"):
		return false
	return await _until(func(): return game.account.online and _button("创建房间") != null, "open friend lobby from main")

func _shop_click(control_name: String) -> bool:
	await process_frame
	await process_frame
	var button := game.wardrobe.find_child(control_name, true, false) as Button
	var shop = game.wardrobe
	var context := "%s / %s / %s / %s" % [shop._page, shop._slot, shop._selected(), shop._primary.text]
	if not _check(button != null and button.is_visible_in_tree() and not button.disabled, "wardrobe action " + control_name + " in " + context):
		return false
	if game.wardrobe._scroll.is_ancestor_of(button):
		game.wardrobe._scroll.reveal_card(button)
		# Container layout applies the scroll offset after the process-frame signal.
		if not await _until(func(): return shop._scroll.get_global_rect().has_point(button.get_global_rect().get_center()), "showing product " + control_name + " in " + context):
			return false
	var center := button.get_global_rect().get_center()
	_touch_at(center, true)
	_touch_at(center, false)
	await process_frame
	if control_name.begins_with("Item_"):
		return _check(shop._selected() == control_name.trim_prefix("Item_"), "item touch missed " + control_name + " at %s, selected %s; %s" % [center, shop._selected(), context])
	return true

func _equip_starters() -> bool:
	if not await _until(func(): return game.account.pending.is_empty() and game.account.profile.equipped.skin == "bean_bun",
			"first host at a custom address accepts the fresh offline outfit"):
		return false
	if not await _shop_click("Page_closet") or not await _shop_click("Slot_skin"):
		return false
	for skin: String in ["chubby", "bean_bun"]:
		if not await _shop_click("Item_" + skin) or not await _shop_click("Primary"):
			return false
		if not await _until(func(): return game.account.profile.equipped.skin == skin and game.account.pending.is_empty(), "equip starter " + skin):
			return false
	return _check(game.account.profile.coins == 0, "fresh account equipped both starters for free") and await _shop_click("Back")

func _earn_and_buy() -> void:
	if not await _press("输入房间码"):
		return
	var field: LineEdit = game.lobby._panel.find_child("RoomCode", true, false)
	field.grab_focus()
	field.text = "123"
	field.caret_column = 2
	game.account.changed.emit()
	_check(root.gui_get_focus_owner() == field and field.text == "123" and field.caret_column == 2,
			"wallet refresh preserves active room-code editor")
	if not await _press("返回大厅"):
		return
	var last_skin_match := 14 + 6 * PAID_SKINS.size()
	var final_match := last_skin_match + 11
	var unlocks := PAID_SKINS.duplicate()
	for number in range(1, final_match + 1):
		if not await _one_match(number, number == final_match):
			return
		if number == 4:
			if not await _pay("trail", "stars", 80): return
		elif number == 9:
			if not await _pay("trail", "comet", 100): return
		elif number == 14:
			if not await _pay("impact", "prism", 100): return
		elif number == last_skin_match + 5:
			if not await _pay("trail", STAR_ORBIT, 100): return
		elif number == last_skin_match + 10:
			if not await _pay("impact", DRUM_WAVE, 100): return
		elif number >= 20 and not unlocks.is_empty() and (number - 20) % 6 == 0:
			if not await _pay("skin", unlocks.pop_front(), 120): return
	if _check(unlocks.is_empty() and game.account.profile.coins == expected_coins, "all purchases in this run paid from match rewards"):
		print("Completed ", final_match, " matches, owned ", game.account.profile.owned.size(), " cosmetics, balance ", game.account.profile.coins)

func _one_match(number: int, final_match: bool) -> bool:
	var prior := int(game.account.profile.coins)
	var previous_best := game.record.score
	var outfit: Dictionary = game.account.profile.equipped.duplicate()
	var public_game := number % 2 == 1
	var roster: Array[Client] = peers if public_game else peers.slice(0, 3)
	var id := ""
	var variant: String = ["drum","paint","escape"][(number - 1) % 3]
	game.lobby._on_action("mode_" + variant)
	if public_game:
		game.lobby._on_action("queue")
		for peer in roster:
			peer.request("quick_join", {"mode":variant})
	else:
		game.lobby._on_action("create")
		if not await _until(func(): return game.lobby._page == "room", "friend room created"):
			return false
		for peer in roster:
			peer.request("room_join", {"code":game.lobby._room.code})
		if not await _until(func(): return game.lobby._room.members.size() == 4, "four room members"):
			return false
		for peer in roster:
			peer.request("room_ready", {"ready":true})
		if not await _until(func(): return _ready_count(game.lobby._room) == 3, "guests ready"):
			return false
		game.lobby._on_action("ready")
		if not await _until(func(): return _ready_count(game.lobby._room) == 4, "host ready"):
			return false
		game.lobby._on_action("start")
	if not await _until(func(): return game.screen == Game.Screen.NET_MATCH and roster[0].latest("match").get("id","") == game.remote_play.match_id, "new match shown on both clients"):
		return false
	id = game.remote_play.match_id
	var seat: int = game.remote_play.seat
	var view: Node = game.court._balls[seat].view
	if not _check(roster[0].latest("match").snapshot.appearances[seat] == outfit and view.skin_id == outfit.skin
			and view.trail_id == outfit.trail and view.impact_id == outfit.impact, "official three-slot outfit visible locally and to an opponent"):
		return false
	if not await _until(func(): return game.screen == Game.Screen.NET_RESULT, "result for " + id):
		return false
	if not await _until(func(): return roster[0].latest("result").get("id", "") == id, "opponent received the sealed result"):
		return false
	var sealed_score := int(roster[0].latest("result").snapshot.seats[seat].score)
	var reward_rank := 0
	for row: Dictionary in roster[0].latest("result").snapshot.standings:
		if row.seat == seat:
			reward_rank = row.rank
	var podium: Dictionary = {1: 30, 2: 20, 3: 10}
	var bonus: int = podium.get(reward_rank, 0)
	expected_coins += 20 + bonus
	if not _check(reward_rank > 0 and prior + 20 + bonus == expected_coins, "account balance includes each sealed finish once"):
		return false
	if not await _until(func(): return game.account.profile.coins == expected_coins, "wallet reflects final placement " + id):
		return false
	var expected_best := previous_best if variant == "escape" else maxi(previous_best, sealed_score)
	if not _check(game.record.score == expected_best, "personal best from own seat in %s, match %d" % [variant, number]):
		return false
	_check(game.hud._earnings.visible and game.hud._earnings.text.contains("完赛 +20") and game.hud._earnings.text.contains("第 %d 名 +%d" % [reward_rank, bonus]) and game.hud._earnings.text.contains("合计 +%d 币" % (20 + bonus)), "sealed reward breakdown visible")
	if final_match:
		await _capture("reward")
	game.lobby.return_from_match()
	if not public_game:
		if not await _until(func(): return game.lobby._page == "room", "friend returned to room"):
			return false
		game.lobby._on_action("leave")
	for peer in roster:
		peer.request("leave")
	if not await _until(func(): return game.lobby._page == "home" and game.lobby._pending.is_empty(), "online lobby after result"):
		return false
	game._display_lobby()
	return true

func _pay(slot: String, id: String, price: int) -> bool:
	if not await _press("商店与衣柜  ·  %d 币" % expected_coins):
		return false
	if not await _shop_click("Slot_" + slot) or not await _shop_click("Item_" + id) or not await _shop_click("Primary"):
		return false
	_check(game.account.profile.coins == expected_coins and expected_coins >= price and id not in game.account.profile.owned, "preview and confirmation do not spend")
	if id == "stars":
		# Observe the real acknowledgement at the transport, but simulate losing it
		# before the wallet controller sees it. Restart with the saved operation ID.
		var responses := []
		game.wire.event_received.disconnect(game.account._receive)
		game.wire.event_received.connect(func(verb: String, data: Dictionary):
			if verb == "shop_reply": responses.append(data))
		if not await _shop_click("Primary") or not await _until(func(): return responses.size() == 1, "server committed before lost response"):
			return false
		var operation: String = responses[0].op
		_check(responses[0].ok and game.account.pending.has(operation), "unanswered operation retained locally")
		game.queue_free()
		await process_frame
		await process_frame
		_new_game()
		_check(game.account.pending.has(operation), "same operation restored after client restart")
		if not await _connect_from_shop(true):
			return false
	elif not await _shop_click("Primary"):
		return false
	if not await _until(func(): return id in game.account.profile.owned and game.account.pending.is_empty(), "permanently purchased " + id):
		return false
	expected_coins -= price
	_check(game.account.profile.coins == expected_coins, "exact catalog charge")
	if not await _shop_click("Page_closet") or not await _shop_click("Slot_" + slot) or not await _shop_click("Item_" + id):
		return false
	if not await _shop_click("Primary") or not await _until(func(): return game.account.profile.equipped[slot] == id and game.account.pending.is_empty(), "equipped through closet"):
		return false
	if id == PAID_SKINS.back():
		await _capture("complete_closet")
	print("Purchased and equipped ", id, " for ", price, " through completed online matches")
	if not await _shop_click("Back"):
		return false
	return await _open_friends() if game.screen == Game.Screen.INTRO else true
