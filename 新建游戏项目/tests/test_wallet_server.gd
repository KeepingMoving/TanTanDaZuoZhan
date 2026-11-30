extends SceneTree
## Wallet failure/replay fixtures and the normal authority's eligibility decisions.
const Fixture := preload("res://tests/test_drum_server.gd")
const Store := preload("res://profile/wallet_store.gd")
const ClientAccount := preload("res://profile/client_account.gd")
const Records := preload("res://profile/ledger_files.gd")
const Catalog := preload("res://cosmetics/catalog.tres")
var errors := PackedStringArray()
var crypto := Crypto.new()

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, label: String) -> bool:
	if not condition:
		errors.append(label)
	return condition

func _run() -> void:
	var suffix := crypto.generate_random_bytes(8).hex_encode()
	var base := "user://tests/wallet/" + suffix
	var writer := Records.claim_writer(base)
	_check(writer != null and Records.claim_writer(base) == null, "refuse a second writer for a live server")
	if writer != null:
		writer.close()
	_disk_wallet(base)
	_ranked_wallet(base.path_join("ranked"))
	_pending_award(base.path_join("pending"))
	_match_awards(false)
	_match_awards(true)
	_upgrade_starters(base)
	_cached_starters(base.path_join("client"))
	_qualifying_exit(false)
	_qualifying_exit(true)
	_authorized_session()
	_restart_quick_match()
	_quick_rewards()
	for message in errors:
		printerr("FAIL ", message)
	print("WALLET_SERVER_ERRORS=", errors.size())
	quit(0 if errors.is_empty() else 1)

func _ranked_wallet(directory: String) -> void:
	var store := Store.new()
	_check(store.open(directory), "open ranked ledger")
	var ranks := {}
	for rank: int in [1, 2, 3, 4]:
		ranks[("rank%d" % rank).sha256_text()] = rank
	var accounts := ranks.keys()
	store.begin_payout("ranked", accounts, ranks)
	var sealed: Dictionary = store.pending.ranked.duplicate(true)
	var paid := store.pay("ranked")
	for i in accounts.size():
		_check(paid[accounts[i]].total == [50, 40, 30, 20][i] and store.profile(accounts[i]).coins == [50, 40, 30, 20][i], "durable reward for rank %d" % (i+1))
	var path := ProjectSettings.globalize_path(directory).path_join("payouts/ranked.payout")
	# The last wallet had not been written when the authority stopped.
	var last: String = accounts.back()
	var wallet := ProjectSettings.globalize_path(directory).path_join("accounts/" + last + ".wallet")
	var before := Records.read(wallet)
	before.coins = 0
	before.rewards.clear()
	_check(Records.write(wallet, before) and Records.write(path, sealed), "seed interrupted ranked payments")
	var restart := Store.new()
	_check(restart.open(directory), "reopen ranked wallet")
	restart.pay("ranked")
	restart.begin_payout("ranked", accounts) # Re-delivery with different inputs must return the sealed receipts.
	var replay := restart.pay("ranked")
	for account: String in accounts:
		_check(replay[account] == paid[account] and restart.profile(account).coins == paid[account].total, "ranked receipt survives restart and duplicate settlement")

func _match_awards(quick: bool) -> void:
	var lobby := Fixture.Lobby.new()
	var accounts := []
	for peer in range(10, 14):
		var view := _login(lobby, peer, crypto.generate_rsa(2048))
		accounts.append(view.account)
		if quick:
			lobby.request(peer, "quick_join")
		elif peer == 10:
			lobby.request(peer, "room_create")
		else:
			lobby.request(peer, "room_join", {"code": lobby.wire.last(10, "room").code})
	if quick:
		lobby.tick(30)
	else:
		for peer in range(10, 14):
			lobby.request(peer, "room_ready", {"ready": true})
		lobby.request(10, "room_start")
	var id: String = lobby.wire.last(10, "match").id
	var game = lobby.server._games[id]
	lobby.tick(236)
	var scores := [40000, 30000, 30000 if quick else 20000, 10000, 0, 0]
	var ranks := [1, 2, 2 if quick else 3, 4]
	var amounts := [50, 40, 40 if quick else 30, 20]
	for i in game.seats.size():
		game.sim.rules.seats[i].score = scores[i]
	lobby.tick(5)
	for i in accounts.size():
		var result: Dictionary = lobby.wire.last(10 + i, "result")
		var amount: int = amounts[i]
		_check(result.get("reward") == amount and result.reward_detail.rank == ranks[i] and result.reward_detail.finish == 20
				and not result.reward_pending and lobby.wire.last(10 + i, "profile").coins == amount,
				"authoritative %s rank %d reward" % ["quick" if quick else "room", ranks[i]])
	_check(lobby.server._economy.store._accounts.size() == accounts.size(), "only verified human accounts credited")
	lobby.close()

func _pending_award(directory: String) -> void:
	var lobby := Fixture.Lobby.new()
	var economy = lobby.server._economy
	_check(economy.store.open(directory), "open disk-backed authority")
	var profile := _login(lobby, 10, crypto.generate_rsa(2048))
	for peer in range(10, 16):
		lobby.request(peer, "queue_join")
	var id: String = lobby.wire.last(10, "match").id
	var staged := ProjectSettings.globalize_path(directory).path_join("payouts/" + id + ".payout.new")
	_check(DirAccess.make_dir_absolute(staged) == OK, "simulate unwritable payout")
	lobby.tick(240)
	var pending: Dictionary = lobby.wire.last(10, "result").duplicate(true)
	_check(pending.get("reward_pending", false) and pending.reward == 0 and pending.reward_detail.is_empty() and economy.store.profile(profile.account).coins == 0, "unwritten award never published as paid")
	_check(DirAccess.remove_absolute(staged) == OK, "unblock payout storage")
	economy.retry_payouts()
	var confirmed: Dictionary = lobby.wire.last(10, "result")
	_check(not confirmed.reward_pending and confirmed.reward_detail.total == confirmed.reward and confirmed.reward > 0, "pending result gains a confirmed receipt on retry")
	var reopened := Store.new()
	_check(reopened.open(directory) and reopened.profile(profile.account).coins == confirmed.reward, "awarded amount is already durable when seat receives confirmation")
	lobby.close()

func _disk_wallet(directory: String) -> void:
	var store := Store.new()
	if not _check(store.open(directory), "open durable test ledger"):
		return
	var id := "test account".sha256_text()
	var peer_id := "another account".sha256_text()
	var starter_set := ["milk_frog", "chubby", "bean_bun", "basic", "tap"]
	var initial := store.profile(id)
	_check(initial.coins == 0 and initial.owned.size() == starter_set.size()
			and starter_set.all(func(item): return item in initial.owned), "initial three skins and basic trail")
	var denied := "11".repeat(16)
	_check(store.transaction(id, "shop_buy", "stars", denied).code == "insufficient", "insufficient funds")
	_check(store.transaction(id, "shop_equip", "whale_girl", "12".repeat(16)).code == "not_owned", "equip locked")
	for i in 4:
		var match_id := "test-match-%d" % i
		for repeat in 2:
			store.begin_payout(match_id, [id])
			store.pay(match_id)
	_check(store.profile(id).coins == 80, "four matches, same award twice")
	_check(store.transaction(id, "shop_buy", "stars", denied).code == "insufficient", "failed operation remains idempotent")
	var op := "13".repeat(16)
	var purchase := store.transaction(id, "shop_buy", "stars", op)
	_check(purchase.ok and purchase.profile.coins == 0 and "stars" in purchase.profile.owned, "exact balance unlock")
	_check(store.transaction(id, "shop_buy", "stars", op).code == "purchased", "repeat receipt")
	_check(store.transaction(id, "shop_buy", "stars", "14".repeat(16)).code == "owned", "second operation, no double debit")
	_check(store.transaction(id, "shop_buy", "chubby", op).code == "conflict", "different item with same transaction")
	_check(store.transaction(id, "shop_equip", "stars", "15".repeat(16)).profile.equipped == {"skin":"milk_frog", "trail":"stars", "impact":"tap"}, "independent gear slots")
	var restart := Store.new()
	_check(restart.open(directory) and restart.profile(id) == store.profile(id), "restart restores wallet, inventory and gear")
	_check(restart.transaction(id, "shop_buy", "stars", op).code == "purchased", "receipt survives restart")
	# Simulate a sealed result partly applied before process loss. The first
	# recipient's historical receipt prevents their payout a second time.
	var batch := {"version":1, "accounts":[id, peer_id], "amount":Catalog.finish_reward}
	var path := ProjectSettings.globalize_path(directory).path_join("payouts/test-match-0.payout")
	_check(Records.write(path, batch), "prepare interrupted payout")
	var recovered := Store.new()
	_check(recovered.open(directory) and recovered.pending.has("test-match-0"), "read unacknowledged result")
	recovered.pay("test-match-0")
	_check(recovered.profile(id).coins == 0 and recovered.profile(peer_id).coins == 20, "recover partial payout exactly once")
	_check(recovered.pending.is_empty() and not FileAccess.file_exists(path), "clear completed payout")
	# A crash after rotating the primary leaves the last complete revision in .bak.
	var wallet := ProjectSettings.globalize_path(directory).path_join("accounts").path_join(id + ".wallet")
	_check(DirAccess.rename_absolute(wallet, wallet + ".bak") == OK, "prepare interrupted account replacement")
	var backup := Store.new()
	_check(backup.open(directory) and backup.profile(id) == recovered.profile(id), "backup restores surviving account")
	var staged := wallet + ".new"
	_check(DirAccess.make_dir_absolute(staged) == OK, "simulate unavailable wallet destination")
	var attempt := "16".repeat(16)
	var original := backup.profile(id)
	_check(backup.transaction(id, "shop_equip", "basic", attempt).code == "storage" and backup.profile(id) == original,
			"failed save exposed uncommitted gear")
	DirAccess.remove_absolute(staged)
	_check(backup.transaction(id, "shop_equip", "basic", attempt).profile.equipped.trail == "basic",
			"retry committed cleanly after storage recovered")
	# A well-framed but inconsistent primary must not replace its good backup.
	var last_good := Records.read(wallet + ".bak")
	var broken := Records.read(wallet)
	broken.owned = []
	var broken_path := wallet + ".fixture"
	_check(Records.write(broken_path, broken) and DirAccess.rename_absolute(broken_path, wallet) == OK, "seed a logically invalid wallet")
	var restored := Store.new()
	_check(restored.open(directory) and restored.profile(id).equipped == last_good.equipped, "select valid backup")
	_check(restored.transaction(id, "shop_equip", "basic", "17".repeat(16)).ok and Records.read(wallet + ".bak") == last_good
			and Records.read(wallet + ".damaged") == broken, "first post-recovery write preserves trusted backup")

func _upgrade_starters(directory: String) -> void:
	var store := Store.new()
	if not _check(store.open(directory), "open grant migration ledger"):
		return
	var id := "legacy grant migration".sha256_text()
	var path := ProjectSettings.globalize_path(directory).path_join("accounts").path_join(id + ".wallet")
	var op := "ab".repeat(16)
	# An older player bought chubby and a trail, but has never acquired bean_bun.
	var old := {"version": 1, "account": id, "revision": 12, "coins": 40,
			"owned": ["milk_frog", "basic", "chubby", "stars"], "equipped": {"skin": "chubby", "trail": "stars"},
			"operations": {}, "rewards": {"previous-game": 20}}
	old.operations[op] = {"item": "chubby", "action": "shop_buy", "code": "purchased"}
	if not _check(Records.write(path, old), "seed a pre-grant wallet on disk"):
		return
	var staged := path + ".new"
	_check(DirAccess.make_dir_absolute(staged) == OK, "block grant migration write")
	_check(store.profile(id).is_empty() and Records.read(path) == old, "do not publish an unsaved migration")
	DirAccess.remove_absolute(staged)
	var migrated := store.profile(id)
	var expected := old.duplicate(true)
	expected.owned.append_array(["bean_bun", "tap"])
	expected.equipped.impact = "tap"
	expected.revision += 1
	_check(migrated.get("revision") == expected.revision and Records.read(path) == expected,
			"grant only missing starter, preserve currency, paid items, gear and receipts")
	var restarted := Store.new()
	_check(restarted.open(directory) and restarted.profile(id) == migrated, "reopening migrated wallet does not increment revision")
	_check(restarted.transaction(id, "shop_buy", "chubby", op).code == "purchased", "old paid receipt still replays")
	restarted.begin_payout("previous-game", [id])
	restarted.pay("previous-game")
	_check(Records.read(path) == expected, "replaying an existing purchase and match award does not alter migrated wallet")
	_check(restarted.transaction(id, "shop_equip", "bean_bun", "ac".repeat(16)).profile.equipped.skin == "bean_bun",
			"newly granted skin can be equipped on the authority")

func _cached_starters(directory: String) -> void:
	var client := ClientAccount.new()
	client.storage = directory
	root.add_child(client)
	_check(client.profile.owned == Catalog.starter_ids() and client.profile.equipped == Store.DEFAULT_GEAR,
			"first offline launch can use all starter gear")
	var old := {"account": "legacy client".sha256_text(), "revision": 8, "coins": 25,
			"owned": ["milk_frog", "basic", "stars"], "equipped": {"skin": "milk_frog", "trail": "stars"}}
	var folder := directory.path_join(client.endpoint.sha256_text())
	var file := folder.path_join("wardrobe.json")
	var cached_text := JSON.stringify(old)
	if _check(DirAccess.make_dir_recursive_absolute(folder) == OK and ClientAccount._write_text(file, cached_text),
			"seed last confirmed offline wardrobe"):
		client._load_endpoint(client.endpoint)
		_check(client.profile.owned == Catalog.include_starters(old.owned) and client.profile.balance == 25
				and client.profile.revision == 8 and client.profile.equipped == old.equipped,
				"old offline cache exposes free skins while retaining last confirmed currency and outfit")
		_check(FileAccess.get_file_as_string(file) == cached_text, "offline view leaves the last server-confirmed cache intact")
		client.submit("equip", "chubby")
		client.submit("equip", "bean_bun")
		client.submit("equip", "basic")
		client.submit("equip", "whale_girl")
		client.submit("buy", "whale_girl")
		_check(client.outfit() == {"skin":"bean_bun","trail":"basic","impact":"tap"} and client.profile.equipped == old.equipped
				and client.wardrobe_profile().equipped == client.outfit() and client.profile.coins == 25
				and not client.profile.owned.has("whale_girl"), "only owned slots change offline, latest choice wins")
		var restart := ClientAccount.new()
		restart.storage = directory
		root.add_child(restart)
		_check(restart.outfit() == client.outfit() and FileAccess.get_file_as_string(file) == cached_text, "restart restores choices separately from authority")
		restart.submit("equip", "stars")
		var op: String = restart._local_wear.trail.op
		restart.pending[op] = {"verb":"shop_equip","item":"stars"}
		restart.online = true
		var updated := old.duplicate(true)
		updated.revision += 1
		updated.owned = Catalog.starter_ids()
		updated.equipped.trail = "basic"
		restart._receive("shop_reply", {"op":op,"ok":false,"code":"not_owned","profile":updated})
		_check(restart.outfit().trail == "basic" and not restart._local_wear.has("trail")
				and restart.profile.coins == 25, "authority can reject a stale cached choice without charging")
		restart.disconnect_account()
		restart._load_endpoint("a second host")
		_check(restart.outfit() == Store.DEFAULT_GEAR and "stars" not in restart.profile.owned, "host gear and purchases are isolated")
		restart.free()
	client.free()

func _login(lobby, peer: int, key: CryptoKey) -> Dictionary:
	lobby.request(peer, "profile_hello", {"public_key": key.save_to_string(true)})
	var nonce: String = lobby.wire.last(peer, "profile_challenge").get("nonce", "")
	if not _check(nonce.length() == 64, "receive signed account challenge"):
		return {}
	var signature := crypto.sign(HashingContext.HASH_SHA256, nonce.sha256_buffer(), key)
	lobby.request(peer, "profile_prove", {"signature": signature})
	return lobby.wire.last(peer, "profile")

func _qualifying_exit(empty_room: bool) -> void:
	var lobby := Fixture.Lobby.new()
	var key := crypto.generate_rsa(2048)
	var view := _login(lobby, 10, key)
	if view.is_empty():
		_check(false, "authenticate eligible peer")
		lobby.close()
		return
	for peer in range(10, 16):
		lobby.request(peer, "queue_join", {"mode": "escape"})
	var info: Dictionary = lobby.wire.last(10, "match")
	var game = lobby.server._games[info.id]
	var receipts: Array[Dictionary] = []
	lobby.server._economy.credited.connect(func(account: String, match_id: String, reward: Dictionary):
		if account == view.account and match_id == info.id:
			receipts.append(reward))
	# Cause a normal last-life ring crossing for the local account.
	lobby.tick(1)
	game.sim.variant_rules.lives[0] = 1
	var outside: Vector2 = game.sim.variant_rules.center + Vector2.RIGHT * (game.sim.variant_rules.radius + 7.0)
	game.sim.court.respawn_seat(0, outside, 0.0)
	lobby.tick(1)
	_check(not game.sim.variant_rules.can_play(0) and not game.sim.finished(), "eliminated while opponents still play")
	lobby.request(10, "leave")
	_check(lobby.wire.last(10, "profile").coins == 0, "departed spectator waits for actual finish")
	for peer in range(11, 16 if empty_room else 15):
		lobby.request(peer, "leave")
	lobby.tick(2)
	_check(receipts.size() == 1 and receipts[0].finish == 20 and lobby.wire.last(10, "profile").coins == receipts[0].total and not lobby.server._games.has(info.id),
			"departed spectator credited once at their sealed finishing rank")
	lobby.close()

func _authorized_session() -> void:
	var lobby := Fixture.Lobby.new()
	var key := crypto.generate_rsa(2048)
	var view := _login(lobby, 10, key)
	_login(lobby, 20, key)
	lobby.request(10, "shop_equip", {"item": "chubby", "op": "1b".repeat(16)})
	lobby.request(10, "room_create", {"skin": "whale_girl"})
	lobby.request(11, "room_join", {"code": lobby.wire.last(10, "room").code})
	var room: Dictionary = lobby.wire.last(11, "room")
	var host: Dictionary = room.members[0]
	_check(host.skin == "chubby" and room.members[1].skin == Store.DEFAULT_GEAR.skin,
			"room sends the equipped skin for verified and guest seats")
	_check(host.size() == 5 and host.has_all(["seat", "name", "skin", "ready", "connected"]),
			"room exposes only the public seat fields")
	lobby.request(10, "leave")
	lobby.request(11, "leave")
	lobby.request(10, "shop_equip", {"item": Store.DEFAULT_GEAR.skin, "op": "1c".repeat(16)})
	for peer in range(10, 16):
		lobby.request(peer, "queue_join")
	var info: Dictionary = lobby.wire.last(10, "match")
	lobby.request(20, "queue_join")
	_check(lobby.wire.last(20, "error").get("code") == "account_busy", "same account occupied twice")
	_check(info.snapshot.appearances.size() == 6 and info.snapshot.appearances[0] == Store.DEFAULT_GEAR, "freeze authoritative starting gear")
	lobby.server.peer_lost(10)
	lobby.request(31, "reconnect", {"token":info.token})
	_check(lobby.wire.last(31, "error").get("code") == "reconnect_failed", "no unauthenticated recovery of identified player")
	lobby.request(20, "reconnect", {"token":info.token})
	_check(lobby.wire.last(20, "match").id == info.id, "same account restored original seat")
	lobby.request(20, "leave")
	lobby.tick(240)
	lobby.request(20, "profile_get")
	_check(lobby.wire.last(20, "profile").coins == 0 and not view.is_empty(), "active withdrawal earns zero")
	lobby.close()

func _restart_quick_match() -> void:
	var lobby := Fixture.Lobby.new(0, {"editor_local_enet": true})
	var key := crypto.generate_rsa(2048)
	_login(lobby, 10, key)
	var drum := {"mode": "drum", "map_pool": Fixture.Wire.MAP_POOL_REVISION}
	lobby.request(10, "quick_join", drum)
	_login(lobby, 11, crypto.generate_rsa(2048))
	lobby.request(11, "quick_join", drum)
	lobby.tick(30)
	var original := lobby.wire.last(10, "match")
	_login(lobby, 20, key)
	lobby.request(20, "quick_join", drum)
	var active := lobby.wire.last(20, "error")
	_check(active.get("code") == "account_busy" and active.get("retry_quick", false), "a live quick seat can only be retried on the editor host")
	lobby.server.peer_lost(10)
	lobby.request(30, "quick_join", drum)
	_check(lobby.wire.last(30, "match").is_empty(), "guest cannot recover someone else's disconnected seat")
	lobby.request(30, "queue_cancel")
	lobby.request(20, "quick_join", drum)
	var restored := lobby.wire.last(20, "match")
	_check(restored.get("id") == original.id and restored.get("seat") == original.seat and restored.get("token") != original.token,
			"verified returning player resumes the same quick match with a new session")
	lobby.server.peer_lost(20)
	_login(lobby, 40, key)
	lobby.request(40, "quick_join", {"mode": "paint", "map_pool": Fixture.Wire.MAP_POOL_REVISION})
	lobby.tick(30)
	var switched := lobby.wire.last(40, "match")
	_check(switched.get("mode") == "paint" and switched.get("id") != original.id, "returning player can choose a different quick mode")
	_check(lobby.wire.last(40, "profile").coins == 0, "no early completion reward for switching modes")
	lobby.request(40, "leave")
	lobby.tick(240)
	var teammate := lobby.wire.last(11, "result")
	_check(teammate.get("id") == original.id and teammate.get("reward", 0) >= 20, "other human finishes and earns the original match reward")
	lobby.request(40, "profile_get")
	_check(lobby.wire.last(40, "profile").coins == 0, "a player who withdrew earns no reward for the original or abandoned new match")
	lobby.close()

func _quick_rewards() -> void:
	var lobby := Fixture.Lobby.new()
	var profile := _login(lobby, 10, crypto.generate_rsa(2048))
	var payouts: Array[String] = []
	lobby.server._economy.credited.connect(func(account: String, _id: String, _receipt: Dictionary): payouts.append(account))
	lobby.request(10, "quick_join")
	lobby.tick(30 + 240)
	var result := lobby.wire.last(10, "result")
	_check(result.get("reward", 0) > 0 and result.reward == result.reward_detail.total and payouts == [profile.account],
			"only the real participant in a five-bot quick match is paid")
	lobby.close()
