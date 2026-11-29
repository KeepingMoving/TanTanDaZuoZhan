@tool
extends RefCounted
## Length and digest catch interrupted writes before decoding any local record.

class Writer:
	var socket := TCPServer.new()
	var marker := ""

	func close() -> void:
		if not marker.is_empty() and DirAccess.remove_absolute(marker) == OK:
			DirAccess.remove_absolute(marker.get_base_dir())
		marker = ""
		socket.stop()

## The directory names an ephemeral loopback port held by its writer. The kernel
## releases it on hard exit, including when the new writer is an unrelated process.
static func claim_writer(directory: String) -> Writer:
	var root := ProjectSettings.globalize_path(directory)
	if DirAccess.make_dir_recursive_absolute(root) != OK:
		return null
	var lease := Writer.new()
	if lease.socket.listen(0, "127.0.0.1") != OK:
		return null
	var port := lease.socket.get_local_port()
	var candidate := root.path_join(".writer-" + Crypto.new().generate_random_bytes(12).hex_encode())
	if DirAccess.make_dir_absolute(candidate) != OK:
		return null
	lease.marker = candidate.path_join(str(port))
	if DirAccess.make_dir_absolute(lease.marker) != OK:
		DirAccess.remove_absolute(candidate)
		return null
	var lock_path := root.path_join("writer.lock")
	var previous := TCPServer.new()
	if DirAccess.dir_exists_absolute(lock_path):
		var owners := DirAccess.get_directories_at(lock_path)
		if owners.size() != 1 or not owners[0].is_valid_int():
			lease.close()
			return null
		var old_port := owners[0].to_int()
		if old_port <= 0 or old_port > 65535 or (old_port != port and previous.listen(old_port, "127.0.0.1") != OK):
			lease.close()
			return null
		if DirAccess.remove_absolute(lock_path.path_join(owners[0])) != OK:
			lease.close()
			return null
		DirAccess.remove_absolute(lock_path)
	# Rename a populated directory so concurrent claims cannot replace a live one.
	if DirAccess.rename_absolute(candidate, lock_path) != OK:
		lease.close()
		return null
	lease.marker = lock_path.path_join(str(port))
	return lease

static func read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 36:
		return {}
	var size := file.get_32()
	if size == 0 or size != file.get_length() - 36:
		return {}
	var digest := file.get_buffer(32)
	var bytes := file.get_buffer(size)
	if _digest(bytes) != digest:
		return {}
	var value: Variant = bytes_to_var(bytes)
	return value if value is Dictionary else {}

static func _digest(bytes: PackedByteArray) -> PackedByteArray:
	var hash_ctx := HashingContext.new()
	hash_ctx.start(HashingContext.HASH_SHA256)
	hash_ctx.update(bytes)
	return hash_ctx.finish()

static func write(path: String, value: Dictionary, preserve_backup := false) -> bool:
	var temp := path + ".new"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	var bytes := var_to_bytes(value)
	file.store_32(bytes.size())
	file.store_buffer(_digest(bytes))
	file.store_buffer(bytes)
	file.flush()
	var flushed := file.get_error() == OK
	file.close()
	if not flushed or read(temp) != value:
		return false
	# Move only a verified old primary into the recovery slot. If it is corrupt,
	# keep its existing backup. A crash between the renames can use that backup.
	if FileAccess.file_exists(path):
		if preserve_backup or read(path).is_empty():
			if DirAccess.rename_absolute(path, path + ".damaged") != OK:
				return false
		elif DirAccess.rename_absolute(path, path + ".bak") != OK:
			return false
	return DirAccess.rename_absolute(temp, path) == OK
