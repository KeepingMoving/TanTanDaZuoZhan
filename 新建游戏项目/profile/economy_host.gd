extends RefCounted
## Handles private account messages independently of room membership and public match frames.
signal reply(peer: int, verb: String, payload: Dictionary)
signal credited(account: String, match_id: String, reward: Dictionary)
const Wallet := preload("res://profile/wallet_store.gd")
var store := Wallet.new()
var _crypto := Crypto.new()
var _challenges := {}
var _bindings := {}

func account_for(peer: int) -> String:
	return _bindings.get(peer, "")

func lost(peer: int) -> void:
	_challenges.erase(peer)
	_bindings.erase(peer)

func appearance(account: String) -> Dictionary:
	return store.profile(account).get("equipped", Wallet.DEFAULT_GEAR.duplicate())

func handle(peer: int, verb: String, data: Dictionary, in_seat: bool) -> void:
	var account := account_for(peer)
	if verb == "profile_hello":
		if in_seat and account.is_empty():
			_error(peer, "in_seat", "离开当前席位后可连接衣柜。")
			return
		_hello(peer, data.get("public_key"))
	elif verb == "profile_prove":
		if in_seat and account.is_empty():
			_challenges.erase(peer)
			_error(peer, "in_seat", "离开当前席位后可连接衣柜。")
		else:
			_prove(peer, data.get("signature"))
	elif account.is_empty():
		if verb == "profile_get":
			_error(peer, "unbound", "请先验证衣柜身份。")
		else:
			reply.emit(peer, "shop_reply", {"op": _short(data.get("op")), "item": _short(data.get("item")),
					"ok": false, "code": "unbound", "profile": {}})
	elif verb == "profile_get":
		reply.emit(peer, "profile", store.profile(account))
	else:
		var quote: Variant = data.get("price", -1)
		var response := store.transaction(account, verb, _short(data.get("item")), _short(data.get("op")),
				quote if quote is int else -1)
		reply.emit(peer, "shop_reply", response)
		if response.ok:
			_publish(account, peer)

func _short(value: Variant) -> String:
	return value if value is String and value.length() <= 64 else ""

func _hello(peer: int, pem: Variant) -> void:
	_challenges.erase(peer)
	if not pem is String or pem.length() > 512 or not pem.begins_with("-----BEGIN PUBLIC KEY-----"):
		_error(peer, "auth_failed", "衣柜公钥无效。")
		return
	var key := CryptoKey.new()
	if key.load_from_string(pem, true) != OK:
		_error(peer, "auth_failed", "衣柜公钥无法识别。")
		return
	var account := key.save_to_string(true).sha256_text()
	if _bindings.has(peer) and _bindings[peer] != account:
		_error(peer, "auth_failed", "请重新连接以更换账户。")
		return
	var nonce := _crypto.generate_random_bytes(32).hex_encode()
	_challenges[peer] = {"key": key, "account": account, "nonce": nonce, "until": Time.get_ticks_msec() + 15000}
	reply.emit(peer, "profile_challenge", {"nonce": nonce})

func _prove(peer: int, signature: Variant) -> void:
	var challenge: Dictionary = _challenges.get(peer, {})
	_challenges.erase(peer)
	if challenge.is_empty() or Time.get_ticks_msec() > challenge.until or not signature is PackedByteArray or signature.size() != 256:
		_error(peer, "auth_failed", "请重新连接以验证衣柜身份。")
		return
	if not _crypto.verify(HashingContext.HASH_SHA256, String(challenge.nonce).sha256_buffer(), signature, challenge.key):
		_error(peer, "auth_failed", "衣柜身份校验失败。")
		return
	var view := store.profile(challenge.account)
	if view.is_empty():
		_error(peer, "storage", "账户数据暂时无法读取，请稍后重试。")
		return
	_bindings[peer] = challenge.account
	reply.emit(peer, "profile", view)

func _error(peer: int, code: String, message: String) -> void:
	reply.emit(peer, "profile_error", {"code": code, "message": message})

func _publish(account: String, exclude := 0) -> void:
	var view := store.profile(account)
	for peer: int in _bindings:
		if peer != exclude and _bindings[peer] == account:
			reply.emit(peer, "profile", view)

func settle(match_id: String, ranks: Dictionary) -> Dictionary:
	store.begin_payout(match_id, ranks.keys(), ranks)
	return _pay(match_id) if store.pending.has(match_id) else {}

func retry_payouts() -> void:
	for match_id: String in store.pending.keys():
		_pay(match_id)

func _pay(match_id: String) -> Dictionary:
	var paid := store.pay(match_id)
	for account: String in paid:
		_publish(account)
		credited.emit(account, match_id, paid[account])
	return paid
