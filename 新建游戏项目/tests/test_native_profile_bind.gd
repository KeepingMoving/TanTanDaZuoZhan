extends SceneTree
## First-launch key generation must leave the native matchmaking UI responsive.
const Account := preload("res://profile/client_account.gd")
const Wire := preload("res://network/drum_wire.gd")
var failures := PackedStringArray()
var storage := "user://test_runs/native_bind_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]

class Endpoint extends Wire:
	var hellos := PackedStringArray()

	func send_request(verb: String, payload: Dictionary = {}) -> void:
		if verb == "profile_hello":
			hellos.append(str(payload.public_key).sha256_text())

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var wire := Endpoint.new()
	var account := _account(wire)
	var start := Time.get_ticks_usec()
	account.bind("cold")
	var bind_ms := (Time.get_ticks_usec() - start) / 1000.0
	var inline_hello := not wire.hellos.is_empty()
	var waiting_frames := await _wait(account)
	_check(not inline_hello and waiting_frames > 0 and wire.hellos.size() == 1, "cold bind must yield during RSA generation")
	if wire.hellos.is_empty():
		_finish(account, wire)
		return
	var first := wire.hellos[0]
	start = Time.get_ticks_usec()
	account.bind("cold")
	var hot_ms := (Time.get_ticks_usec() - start) / 1000.0
	_check(wire.hellos.size() == 2 and wire.hellos[1] == first, "existing key must survive rebinding")
	print("NATIVE_BIND cold_main_ms=%.2f hot_main_ms=%.2f frames_while_generating=%d" % [bind_ms, hot_ms, waiting_frames])

	wire.hellos.clear()
	account.bind("cancel")
	account.disconnect_account()
	await _wait(account)
	_check(wire.hellos.is_empty() and not _published(account, "cancel"), "a canceled connection must not publish its unused key")
	account.bind("old")
	account.bind("new")
	await _wait(account)
	_check(wire.hellos.size() == 1 and not _published(account, "old") and _published(account, "new"),
			"only the latest cold endpoint should receive a key")
	wire.hellos.clear()
	account.bind("old-to-existing")
	account.bind("cold")
	await _wait(account)
	_check(wire.hellos == PackedStringArray([first]) and not _published(account, "old-to-existing"),
			"pending generation must not overwrite or reannounce an existing identity")

	wire.hellos.clear()
	var second_wire := Endpoint.new()
	var second := _account(second_wire)
	account.bind("shared")
	second.bind("shared")
	await _wait(account)
	await _wait(second)
	_check(wire.hellos.size() == 1 and wire.hellos == second_wire.hellos,
			"two first-launch clients must both load the single winning identity")
	second.bind("exit")
	second.free()
	_check(second_wire.hellos.size() == 1 and not _published(account, "exit"), "scene exit published a stale identity")
	second_wire.free()
	_finish(account, wire)

func _account(endpoint: Endpoint) -> Account:
	var account := Account.new()
	account.storage = storage
	root.add_child(account)
	account.attach(endpoint)
	return account

func _wait(account: Account) -> int:
	var frames := 0
	var deadline := Time.get_ticks_msec() + 12000
	while account.is_processing() and Time.get_ticks_msec() < deadline:
		await process_frame
		frames += 1
	_check(not account.is_processing(), "native bind did not finish before the deadline")
	return frames

func _published(account: Account, address: String) -> bool:
	return FileAccess.file_exists(account.storage.path_join(address.sha256_text()).path_join("identity/device.key"))

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func _finish(account: Account, wire: Endpoint) -> void:
	account.free()
	wire.free()
	for reason in failures:
		push_error(reason)
	print("NATIVE_BIND_ERRORS=", failures.size())
	quit(0 if failures.is_empty() else 1)
