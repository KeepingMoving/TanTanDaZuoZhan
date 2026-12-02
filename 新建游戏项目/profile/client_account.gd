extends Node
## Wallet and ownership come from the host. Local files hold the device key,
## the last confirmed wardrobe, offline equipment choices and outstanding requests.
signal changed
signal authenticated
signal authentication_failed(message: String)

const Wire := preload("res://network/drum_wire.gd")
const Catalog := preload("res://cosmetics/catalog.tres")
const Names := preload("res://profile/player_names.gd")
const DEFAULT_OUTFIT := preload("res://cosmetics/catalog.gd").DEFAULT_OUTFIT
var storage := "user://players/default"
var endpoint := "127.0.0.1:24680"
var profile := {}
var nickname := ""
var online := false
var notice := ""
var pending := {}
var _wire: Wire
var _key: CryptoKey
var _binding := false
var _bind_generation := 0
var _web_key_callback: JavaScriptObject
var _native_key_thread: Thread
var _native_key_request := -1
var _last_synced := ""
var _local_wear := {}
var _wear_file := ""
var _retry := Timer.new()
var _crypto := Crypto.new()
var _basic_learned := false
var _finished_mode_lessons := {}

func _ready() -> void:
	set_process(false)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--client-profile="):
			var slot := arg.trim_prefix("--client-profile=")
			if slot.length() > 0 and slot.length() <= 64 and slot.is_valid_identifier():
				storage = "user://players/" + slot
	nickname = Names.clean(_read(storage.path_join("nickname.json")).get("name"))
	# An unfinished new player can visit the lobby repeatedly before shooting.
	# Distinguish that slot from an older release which only stored a nickname.
	if not _has_lesson_marker("live_coach"):
		if not nickname.is_empty() or _has_previous_activity():
			finish_basic_lesson()
		_save_lesson_marker("live_coach")
	if nickname.is_empty():
		nickname = Names.guest(RandomNumberGenerator.new().randi())
		_save_nickname(nickname)
	add_child(_retry)
	_retry.wait_time = 6.0
	_retry.timeout.connect(_retry_pending)
	var last := _read(storage.path_join("last.json"))
	_last_synced = str(last.get("endpoint", endpoint))
	_load_endpoint(_last_synced)

func _has_previous_activity() -> bool:
	if not DirAccess.dir_exists_absolute(storage):
		return false
	if FileAccess.file_exists(storage.path_join("last.json")) or FileAccess.file_exists(storage.path_join("first_outfit.json")):
		return true
	for folder in DirAccess.get_directories_at(storage):
		if folder == "scores" or (folder.length() == 64 and folder.is_valid_hex_number(false)):
			return true
	return false

func needs_basic_lesson() -> bool:
	if not _basic_learned:
		_basic_learned = _has_lesson_marker("first_shot")
	return not _basic_learned

func finish_basic_lesson() -> void:
	if needs_basic_lesson():
		_basic_learned = true
		_save_lesson_marker("first_shot")

func needs_mode_lesson(mode: String) -> bool:
	if mode not in ["drum", "paint", "escape"] or _finished_mode_lessons.has(mode):
		return false
	var key := "mode_" + mode
	if _has_lesson_marker(key):
		_finished_mode_lessons[mode] = true
		return false
	return true

func finish_mode_lesson(mode: String) -> void:
	if not needs_mode_lesson(mode):
		return
	_finished_mode_lessons[mode] = true
	_save_lesson_marker("mode_" + mode)

func _has_lesson_marker(tag: String) -> bool:
	return DirAccess.dir_exists_absolute(storage.path_join(tag + ".seen")) or _web_lesson_seen(tag, false)

func _save_lesson_marker(tag: String) -> void:
	_web_lesson_seen(tag, true)
	if DirAccess.make_dir_recursive_absolute(storage.path_join(tag + ".seen")) != OK:
		push_warning("模式教学记录暂时无法保存。")

func _web_lesson_seen(tag: String, remember: bool) -> bool:
	if not OS.has_feature("web"):
		return false
	# A page reload can precede the IndexedDB flush. The Web template returns
	# numeric Variants for JS booleans, so exchange an explicit string here.
	var result: Variant = JavaScriptBridge.eval("""
		(() => {
			try {
				const key = %s;
				const seen = localStorage.getItem(key) === "1";
				if (%s) localStorage.setItem(key, "1");
				return seen ? "seen" : "new";
			} catch {
				return "new";
			}
		})()
	""" % [JSON.stringify("tantan." + tag + ":" + storage), "true" if remember else "false"])
	return str(result) == "seen"

func set_nickname(value: String) -> bool:
	var proposed := Names.clean(value)
	if proposed.is_empty():
		return false
	if proposed != nickname:
		if not _save_nickname(proposed):
			return false
		nickname = proposed
	return true

func _save_nickname(value: String) -> bool:
	return DirAccess.make_dir_recursive_absolute(storage) == OK and _write_text(storage.path_join("nickname.json"), JSON.stringify({"name": value}))

func attach(wire: Wire) -> void:
	_wire = wire
	_wire.event_received.connect(_receive)

func outfit() -> Dictionary:
	var result := DEFAULT_OUTFIT.merged(profile.get("equipped", {}), true)
	for slot: String in _local_wear:
		var item: String = _local_wear[slot].item
		if item in profile.owned:
			result[slot] = item
	return result

func wardrobe_profile() -> Dictionary:
	var view := profile.duplicate()
	view.equipped = outfit()
	return view

func _load_endpoint(address: String) -> void:
	endpoint = address
	_key = null
	profile = {"coins": 0, "balance": 0, "owned": Catalog.starter_ids(), "equipped": DEFAULT_OUTFIT.duplicate(), "revision": -1}
	var cache := _read(_file("wardrobe.json"))
	if _valid_profile(cache):
		profile = cache
		profile.balance = int(profile.coins)
		profile.owned = Catalog.include_starters(cache.owned)
	_wear_file = _file("offline_outfit.json")
	# A new installation can dress its starters before choosing its first host.
	if cache.is_empty() and not FileAccess.file_exists(storage.path_join("last.json")) and not FileAccess.file_exists(_wear_file):
		_wear_file = storage.path_join("first_outfit.json")
	_local_wear.clear()
	var saved := _read(_wear_file)
	for slot: String in DEFAULT_OUTFIT:
		var entry: Variant = saved.get(slot)
		if not entry is Dictionary or not entry.get("item") is String or not entry.get("op") is String or not _valid_id(entry.op):
			continue
		var product := Catalog.item(entry.item)
		if product != null and product.slot == slot:
			_local_wear[slot] = entry
	pending.clear()
	if DirAccess.dir_exists_absolute(_folder()):
		for filename in DirAccess.get_files_at(_folder()):
			if filename.begins_with("op_") and filename.ends_with(".json"):
				var record := _read(_file(filename))
				var id := filename.trim_prefix("op_").trim_suffix(".json")
				if _valid_id(id) and record.get("verb") in ["shop_buy", "shop_equip"] and record.get("item") is String:
					pending[id] = record
	changed.emit()

func bind(address: String) -> void:
	disconnect_account()
	_load_endpoint(address)
	_binding = true
	if DirAccess.make_dir_recursive_absolute(_folder()) != OK:
		_fail("无法创建本机账户目录，请检查存储空间。")
		return
	if not DirAccess.dir_exists_absolute(_file("identity")):
		if not OS.has_feature("web"):
			_request_native_key()
			return
		var generator := JavaScriptBridge.get_interface("tantanIdentity")
		if generator != null:
			if _web_key_callback == null:
				_web_key_callback = JavaScriptBridge.create_callback(_on_web_key)
			generator.create(_bind_generation, _web_key_callback)
			return
	_finish_bind()

func _request_native_key() -> void:
	_native_key_request = _bind_generation
	if _native_key_thread != null:
		return
	_native_key_thread = Thread.new()
	if _native_key_thread.start(_generate_native_key, Thread.PRIORITY_LOW) != OK:
		_native_key_thread = null
		_fail("设备凭据生成失败，请重新连接。")
		return
	set_process(true)

static func _generate_native_key() -> CryptoKey:
	# The worker owns its crypto context. It never accesses a node, socket or file.
	return Crypto.new().generate_rsa(2048)

func _process(_delta: float) -> void:
	if _native_key_thread.is_alive():
		return
	var generated: CryptoKey = _native_key_thread.wait_to_finish()
	_native_key_thread = null
	set_process(false)
	# A quick cancel drops the unpublished key. A new cold bind can claim it
	# once, while a hot bind continues using its own existing identity.
	if not _binding or _native_key_request != _bind_generation:
		return
	if generated == null:
		_fail("设备凭据生成失败，请重新连接。")
	else:
		_finish_bind(generated)

func _exit_tree() -> void:
	_bind_generation += 1
	_binding = false
	if _native_key_thread != null:
		_native_key_thread.wait_to_finish()
		_native_key_thread = null
	set_process(false)

func _on_web_key(args: Array) -> void:
	if args.size() != 2 or int(args[0]) != _bind_generation or not _binding:
		return
	var key := CryptoKey.new()
	if str(args[1]).is_empty() or key.load_from_string(str(args[1])) != OK:
		_finish_bind()
		return
	_finish_bind(key)

func _finish_bind(generated: CryptoKey = null) -> void:
	_key = _device_key(generated)
	if _key == null:
		_fail("设备凭据无法读取或保存，请检查存储空间；已有账户可从设备备份恢复。")
		return
	_wire.send_request("profile_hello", {"public_key": _key.save_to_string(true)})

func _device_key(generated: CryptoKey = null) -> CryptoKey:
	var identity := _file("identity")
	var key_file := identity.path_join("device.key")
	if not DirAccess.dir_exists_absolute(identity):
		# Publish a complete nonempty directory. A second first-launch process
		# cannot overwrite the winning key when both use the same profile slot.
		var draft := _file("new_" + _crypto.generate_random_bytes(12).hex_encode())
		var key := generated
		if key == null and OS.has_feature("web"):
			# Compatibility fallback for browsers without Web Crypto.
			key = _crypto.generate_rsa(2048)
		if key == null or DirAccess.make_dir_absolute(draft) != OK:
			return null
		var draft_key := draft.path_join("device.key")
		if key.save(draft_key) == OK:
			if OS.get_name() != "Windows":
				FileAccess.set_unix_permissions(draft_key, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)
			if DirAccess.rename_absolute(draft, identity) == OK:
				return key
		if FileAccess.file_exists(draft_key):
			DirAccess.remove_absolute(draft_key)
		DirAccess.remove_absolute(draft)
	var stored := CryptoKey.new()
	if not FileAccess.file_exists(key_file) or stored.load(key_file) != OK or stored.is_public_only():
		return null
	return stored

func disconnect_account() -> void:
	_bind_generation += 1
	var restore := _binding and endpoint != _last_synced
	_binding = false
	online = false
	notice = ""
	if _retry.is_inside_tree():
		_retry.stop()
	for entry: Dictionary in _local_wear.values():
		pending.erase(entry.op)
	if restore:
		_load_endpoint(_last_synced)
	changed.emit()

func submit(verb: String, item: String) -> void:
	if not online:
		if verb == "equip" and not _binding:
			_equip_offline(item)
		return
	if not pending.is_empty() or verb not in ["buy", "equip"]:
		return
	var op := _crypto.generate_random_bytes(16).hex_encode()
	var record := {"verb": "shop_" + verb, "item": item}
	if verb == "buy" and Catalog.item(item) != null:
		record.price = Catalog.item(item).price
	if not _write_text(_file("op_" + op + ".json"), JSON.stringify(record)):
		notice = "无法保存交易请求，请检查存储空间后再试。"
		changed.emit()
		return
	pending[op] = record
	notice = "正在等待服务器确认…"
	_retry_pending()
	_retry.start()
	changed.emit()

func _equip_offline(item: String) -> void:
	var product := Catalog.item(item)
	if product == null or item not in profile.owned:
		notice = "请先解锁这件外观。"
	else:
		var next := _local_wear.duplicate()
		next[product.slot] = {"item": item, "op": _crypto.generate_random_bytes(16).hex_encode()}
		if DirAccess.make_dir_recursive_absolute(_wear_file.get_base_dir()) == OK and _write_text(_wear_file, JSON.stringify(next)):
			_local_wear = next
			notice = ""
		else:
			notice = "无法保存装备，请检查存储空间后再试。"
	changed.emit()

func _retry_pending() -> void:
	if online:
		for op: String in pending:
			var record: Dictionary = pending[op]
			var payload := {"op": op, "item": record.item}
			if record.has("price"):
				payload.price = int(record.price)
			_wire.send_request(record.verb, payload)

func _receive(verb: String, data: Dictionary) -> void:
	match verb:
		"profile_challenge":
			if _binding and _key != null and typeof(data.get("nonce")) == TYPE_STRING and data.nonce.length() == 64 and data.nonce.is_valid_hex_number(false):
				var proof := _crypto.sign(HashingContext.HASH_SHA256, str(data.nonce).sha256_buffer(), _key)
				_wire.send_request("profile_prove", {"signature": proof})
		"profile":
			if not _binding and not online:
				return
			var first := _binding
			# Bind a first-launch selection to the chosen host before replacing the
			# cached profile. A failed connection can still restore the original choice.
			if first and _valid_profile(data) and _wear_file != _file("offline_outfit.json"):
				if not _local_wear.is_empty() and not _write_text(_file("offline_outfit.json"), JSON.stringify(_local_wear)):
					_fail("无法保存本机装备，请检查存储空间后再试。")
					return
				_wear_file = _file("offline_outfit.json")
			if not _accept(data, first):
				return
			online = true
			_binding = false
			if first:
				_last_synced = endpoint
				var first_wear := storage.path_join("first_outfit.json")
				if _write_text(storage.path_join("last.json"), JSON.stringify({"endpoint": endpoint})) and FileAccess.file_exists(first_wear):
					DirAccess.remove_absolute(first_wear)
				for entry: Dictionary in _local_wear.values():
					pending[entry.op] = {"verb": "shop_equip", "item": entry.item}
				if not pending.is_empty():
					notice = "正在核对上次交易…"
					_retry_pending()
					_retry.start()
				authenticated.emit()
			changed.emit()
		"profile_error":
			if _binding:
				_fail(str(data.get("message", "账户验证失败，请重新连接。")))
		"shop_reply":
			var op: String = data.get("op", "")
			if not online or not pending.has(op):
				return
			if data.get("profile") is Dictionary:
				_accept(data.profile, false)
			if data.get("code") == "storage":
				notice = "服务器暂时无法保存，正在重试同一笔操作。"
				changed.emit()
				return
			var was_buy: bool = pending[op].verb == "shop_buy"
			var product := Catalog.item(pending[op].item)
			if data.get("ok", false):
				var label := str(product.label) if product != null else "外观"
				notice = "已解锁%s，已收入衣柜。" % label if was_buy else "已装备%s，下场对局生效。" % label
			else:
				var reasons := {"insufficient": "当前余额不足，完赛后可再来解锁。", "not_owned": "请先解锁这件外观。",
						"unlisted": "这款商品已下架。", "price_changed": "商品价格已更新，请核对后再解锁。",
						"unknown_item": "服务器没有这件商品，请核对客户端版本。", "unbound": "账户连接已失效，请重新连接。"}
				notice = str(reasons.get(data.get("code"), "操作未完成，请核对余额和拥有状态。"))
			pending.erase(op)
			if product != null and _local_wear.get(product.slot, {}).get("op") == op:
				_local_wear.erase(product.slot)
				_write_text(_wear_file, JSON.stringify(_local_wear))
			else:
				DirAccess.remove_absolute(_file("op_" + op + ".json"))
			if pending.is_empty():
				_retry.stop()
			changed.emit()

func _accept(data: Dictionary, first: bool) -> bool:
	if not _valid_profile(data):
		if first:
			_fail("服务器返回的衣柜数据无效，请核对版本。")
		return false
	if not first and (data.account != profile.get("account") or int(data.revision) < int(profile.revision)):
		return false
	profile = data.duplicate(true)
	profile.balance = int(data.coins)
	if not _write_text(_file("wardrobe.json"), JSON.stringify(profile)):
		notice = "账户已同步，本机衣柜缓存暂时无法保存。"
	return true

func _fail(message: String) -> void:
	disconnect_account()
	notice = message
	authentication_failed.emit(message)
	changed.emit()

static func _valid_profile(data: Dictionary) -> bool:
	if not data.get("account") is String or data.account.length() != 64 or not data.account.is_valid_hex_number(false):
		return false
	if typeof(data.get("coins")) not in [TYPE_INT, TYPE_FLOAT] or typeof(data.get("revision")) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	return (data.coins >= 0 and data.revision >= 0
			and data.get("owned") is Array and data.get("equipped") is Dictionary
			and data.equipped.get("skin") is String and data.equipped.get("trail") is String
			and data.equipped.get("impact", DEFAULT_OUTFIT.impact) is String)

static func _valid_id(value: String) -> bool:
	return value.length() == 32 and value.is_valid_hex_number(false)

func _folder() -> String:
	return storage.path_join(endpoint.sha256_text())

func _file(name_part: String) -> String:
	return _folder().path_join(name_part)

static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary else {}

static func _write_text(path: String, content: String) -> bool:
	var tmp := path + "." + str(OS.get_process_id()) + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	var wrote := file.store_string(content)
	file.flush()
	var ok := wrote and file.get_error() == OK
	file.close()
	if ok and DirAccess.rename_absolute(tmp, path) == OK:
		return true
	DirAccess.remove_absolute(tmp)
	return false
