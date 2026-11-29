extends RefCounted
## One authoritative writer per store directory. An account mutation is durable before publication.
const Catalog := preload("res://cosmetics/catalog.tres")
const Files := preload("res://profile/ledger_files.gd")
const DEFAULT_GEAR := preload("res://cosmetics/catalog.gd").DEFAULT_OUTFIT
var _directory := ""
var _accounts := {}
var _loaded_backup := {}
var pending := {}

func open(directory: String) -> bool:
	_directory = ProjectSettings.globalize_path(directory) if not directory.is_empty() else ""
	if _directory.is_empty():
		return true
	for folder: String in ["accounts", "payouts"]:
		if DirAccess.make_dir_recursive_absolute(_directory.path_join(folder)) != OK:
			return false
	var outbox := _directory.path_join("payouts")
	for filename in DirAccess.get_files_at(outbox):
		if not filename.ends_with(".payout"):
			continue
		var batch := Files.read(outbox.path_join(filename))
		if batch.get("version") != 1 or not batch.get("accounts") is Array or not batch.get("amount") is int:
			return false
		pending[filename.trim_suffix(".payout")] = batch
	return true

func _account_path(account: String) -> String:
	return _directory.path_join("accounts").path_join(account + ".wallet")

func _account(account: String) -> Dictionary:
	if account.length() != 64 or not account.is_valid_hex_number(false):
		return {}
	if _accounts.has(account):
		return _accounts[account]
	if not _directory.is_empty():
		var path := _account_path(account)
		if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak"):
			for source: String in [path, path + ".bak"]:
				var restored := Files.read(source)
				if restored.is_empty():
					continue
				# Never overwrite a wallet written by a newer server.
				if restored.get("version") != 1:
					return {}
				if _valid_account(restored, account):
					restored.get_or_add("operations", {})
					restored.get_or_add("rewards", {})
					restored.get_or_add("revision", 0)
					if source != path:
						_loaded_backup[account] = true
					var entitled := Catalog.include_starters(restored.owned)
					var equipped := DEFAULT_GEAR.merged(restored.equipped, true)
					if entitled != restored.owned or equipped != restored.equipped:
						restored.owned = entitled
						restored.equipped = equipped
						restored.revision += 1
						if not _save(restored):
							return {}
					else:
						_accounts[account] = restored
					return restored
			return {}
	var record := {"version": 1, "account": account, "coins": 0, "owned": Catalog.starter_ids(),
			"equipped": DEFAULT_GEAR.duplicate(), "operations": {}, "rewards": {}, "revision": 0}
	if not _save(record):
		return {}
	return record

func _save(record: Dictionary) -> bool:
	if not _directory.is_empty() and not Files.write(_account_path(record.account), record, _loaded_backup.has(record.account)):
		return false
	_accounts[record.account] = record
	_loaded_backup.erase(record.account)
	return true

func _valid_account(record: Dictionary, account: String) -> bool:
	if record.get("account") != account or not record.get("coins") is int or record.coins < 0:
		return false
	if not record.get("owned") is Array or not record.get("equipped") is Dictionary:
		return false
	if record.equipped.get("skin") not in record.owned or record.equipped.get("trail") not in record.owned:
		return false
	if record.equipped.has("impact") and record.equipped.impact not in record.owned:
		return false
	return record.get("operations", {}) is Dictionary and record.get("rewards", {}) is Dictionary and record.get("revision", 0) is int

func profile(account: String) -> Dictionary:
	var record := _account(account)
	if record.is_empty():
		return {}
	return {"account": account, "coins": record.coins, "revision": record.revision,
			"owned": record.owned.duplicate(), "equipped": record.equipped.duplicate()}

func transaction(account: String, action: String, item_id: String, op: String, quoted_price := -1) -> Dictionary:
	var record := _account(account)
	var code := "storage"
	if not record.is_empty():
		if op.length() != 32 or not op.is_valid_hex_number(false):
			code = "invalid_op"
		elif record.operations.has(op):
			var receipt: Dictionary = record.operations[op]
			code = receipt.code if receipt.action == action and receipt.item == item_id else "conflict"
		else:
			Catalog.refresh_source()
			code = _transact(record, action, item_id, op, quoted_price)
	return {"op": op, "item": item_id, "ok": code in ["purchased","equipped","owned"],
			"code": code, "profile": profile(account)}

func _transact(record: Dictionary, action: String, item_id: String, op: String, quoted_price: int) -> String:
	var item: Resource = Catalog.item(item_id)
	if item == null:
		return "unknown_item"
	var next := record.duplicate(true)
	var code: String
	if action == "shop_equip":
		code = "not_owned"
		if item_id in next.owned:
			next.equipped[item.slot] = item_id
			code = "equipped"
	elif item_id in next.owned:
		code = "owned"
	elif not item.listed:
		code = "unlisted"
	elif quoted_price >= 0 and quoted_price != item.price:
		code = "price_changed"
	elif next.coins < item.price:
		code = "insufficient"
	else:
		next.coins -= item.price
		next.owned.append(item_id)
		code = "purchased"
	next.revision += 1
	next.operations[op] = {"item": item_id, "action": action, "code": code}
	return code if _save(next) else "storage"

func begin_payout(match_id: String, accounts: Array) -> void:
	if accounts.is_empty() or pending.has(match_id):
		return
	pending[match_id] = {"version": 1, "accounts": accounts.duplicate(), "amount": Catalog.finish_reward}

## Save the sealed result before crediting its first participant. A crash after a
## partial payout replays the durable batch; each per-account receipt is unique.
func pay(match_id: String) -> Dictionary:
	var batch: Dictionary = pending[match_id]
	var path := _directory.path_join("payouts").path_join(match_id + ".payout")
	if not _directory.is_empty() and not FileAccess.file_exists(path):
		if not Files.write(path, batch):
			return {}
	var credited := {}
	for account: String in batch.accounts:
		var record := _account(account)
		if record.is_empty():
			continue
		if not record.rewards.has(match_id):
			var next := record.duplicate(true)
			next.rewards[match_id] = batch.amount
			next.coins += int(batch.amount)
			next.revision += 1
			if not _save(next):
				continue
		credited[account] = batch.amount
	if credited.size() == batch.accounts.size():
		if _directory.is_empty() or DirAccess.remove_absolute(path) == OK:
			pending.erase(match_id)
	return credited
