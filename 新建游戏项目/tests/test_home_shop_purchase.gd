extends "res://tests/test_shop_journey.gd"
## A player starts on the home screen with no network session and follows the shop's unlock button.

const OFFER := "milk_kun"
const OTHER_OFFER := "kunkun"

func _run() -> void:
	if not _launch_server(2, 0):
		_finish()
		return
	client_files = "user://test_runs/%d_%d/home-shop" % [OS.get_process_id(), port]
	address = _client_endpoint()
	root.size = Vector2i(1152, 648)
	_new_game()
	if await _check_empty_wallet() and await _earn_skin_price():
		var before := int(game.account.profile.coins)
		await _restart()
		if await _change_selection_while_connecting(before):
			await _restart()
			if await _purchase_from_home(before):
				await _restart()
				await _verify_receipt_after_restart(before)
	game.queue_free()
	# The cold lobby can still have an Ogg voice on the audio thread after cleanup.
	await create_timer(0.4).timeout
	print("HOME_SHOP_PURCHASE_ERRORS=", failures.size())
	_finish()

func _restart() -> void:
	game.queue_free()
	await process_frame
	await process_frame
	_new_game()

func _choose_from_home() -> bool:
	if not _check(game.screen == Game.Screen.INTRO and not game.account.online, "cold home entry before authentication"):
		return false
	return await _press("商店与衣柜") and await _shop_click("Item_" + OFFER)

func _check_empty_wallet() -> bool:
	if not await _choose_from_home() or not await _shop_click("Primary"):
		return false
	if not _check(game.screen == Game.Screen.WARDROBE and game.wardrobe.is_visible_in_tree(), "first unlock must stay on the selected product"):
		return false
	if not await _until(func(): return game.account.online, "first unlock authenticated in-place"):
		return false
	var shop = game.wardrobe
	if not _check(shop._selected() == OFFER and shop._primary.disabled and shop._hint.text.contains("还差 120 币")
			and game.account.profile.coins == 0 and OFFER not in game.account.profile.owned and game.account.pending.is_empty(), "new wallet explains the shortfall without buying"):
		return false
	if not await _shop_click("Back"):
		return false
	return _check(game.screen == Game.Screen.INTRO, "shop opened from home returns to home")

func _earn_skin_price() -> bool:
	if not await _press("快速匹配"):
		return false
	for round_index in 6:
		if not await _until(func(): return game.screen == Game.Screen.NET_RESULT, "complete a quick match to fund the test", 15.0):
			return false
		if not await _until(func(): return game.account.profile.coins >= (round_index + 1) * 20, "finish reward credited"):
			return false
		if game.account.profile.coins >= 120:
			return await _press("返回大厅")
		if not await _press("再来一局"):
			return false
	return _check(false, "six completed matches cover one paid skin")

func _change_selection_while_connecting(before: int) -> bool:
	if not await _choose_from_home():
		return false
	multiplayer_poll = false
	var clicked := await _shop_click("Primary") and await _shop_click("Item_" + OTHER_OFFER)
	multiplayer_poll = true
	if not clicked or not await _until(func(): return game.account.online, "finish wallet authentication after changing skins"):
		return false
	var shop = game.wardrobe
	return _check(game.screen == Game.Screen.WARDROBE and shop._selected() == OTHER_OFFER and not shop._confirming
			and game.account.profile.coins == before and OFFER not in game.account.profile.owned and OTHER_OFFER not in game.account.profile.owned, "a late wallet reply cannot confirm the original or replacement skin")

func _purchase_from_home(before: int) -> bool:
	if not await _choose_from_home() or not await _shop_click("Primary"):
		return false
	var shop = game.wardrobe
	if not await _until(func(): return game.account.online and shop._primary.text == "确认支付 120 币", "cold unlock opens confirmation on the same skin"):
		return false
	if not _check(game.screen == Game.Screen.WARDROBE and shop._selected() == OFFER and game.account.profile.coins == before and game.account.pending.is_empty(), "confirmation leaves the balance intact"):
		return false
	if not await _shop_click("Trial") or not _check(not shop._confirming and game.account.profile.coins == before, "cancelling confirmation does not charge"):
		return false
	if not await _shop_click("Primary") or not _check(shop._confirming, "same product can be explicitly confirmed after cancellation"):
		return false
	var center: Vector2 = shop._primary.get_global_rect().get_center()
	for click in 2:
		_touch_at(center, true)
		_touch_at(center, false)
	if not await _until(func(): return OFFER in game.account.profile.owned and game.account.pending.is_empty(), "server acknowledged the paid skin"):
		return false
	return _check(shop._selected() == OFFER and game.account.profile.coins == before - 120 and game.account.profile.owned.count(OFFER) == 1, "double-click charges and grants once")

func _verify_receipt_after_restart(before: int) -> void:
	if not _check(game.account.profile.owned.count(OFFER) == 1 and game.account.profile.coins == before - 120, "cold cache retains the paid skin and balance"):
		return
	if not await _press("商店与衣柜") or not await _shop_click("Wallet"):
		return
	if not await _until(func(): return game.account.online, "verify the persisted receipt against the server"):
		return
	if _check(game.account.profile.owned.count(OFFER) == 1 and game.account.profile.coins == before - 120, "authoritative inventory and balance after restart"):
		print("PASS first home unlock: stayed on skin, exact shortfall, explicit confirmation, switch/cancel/double-click, persistent charge 120")
