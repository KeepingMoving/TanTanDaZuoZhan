extends Node
## Both peers mount this RPC endpoint at DrumNet, directly below their multiplayer root.

signal request_received(peer_id: int, verb: String, payload: Dictionary)
signal event_received(verb: String, payload: Dictionary)
signal frame_received(snapshot: Dictionary)
signal connected
signal connection_failed
signal connection_lost

const DEFAULT_PORT := 24680
const CHANNELS := 3
## The original map pool used a boolean. Revision 2 includes the enlarged outlines.
const MAP_POOL_REVISION := 2
const MAX_FRAME_BYTES := 64 * 1024
var _cached_frame: Dictionary = {}
var _compressed := PackedByteArray()

func _ready() -> void:
	if multiplayer is SceneMultiplayer:
		# Clients only communicate with the authority, across all rooms on this host.
		(multiplayer as SceneMultiplayer).server_relay = false
	multiplayer.connected_to_server.connect(func(): connected.emit())
	multiplayer.connection_failed.connect(func(): connection_failed.emit())
	multiplayer.server_disconnected.connect(func(): connection_lost.emit())

func listen(port: int, bind_address: String = "*", capacity: int = 128) -> Error:
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip(bind_address)
	var status := peer.create_server(port, capacity, CHANNELS)
	if status == OK:
		multiplayer.multiplayer_peer = peer
	return status

func connect_host(host: String, port: int) -> Error:
	close_connection()
	var peer := ENetMultiplayerPeer.new()
	var status := peer.create_client(host, port, CHANNELS)
	if status == OK:
		multiplayer.multiplayer_peer = peer
	return status

func close_connection() -> void:
	var peer := multiplayer.multiplayer_peer
	if peer is ENetMultiplayerPeer:
		peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func send_request(verb: String, payload: Dictionary = {}) -> void:
	if _online() and not multiplayer.is_server():
		_request.rpc_id(1, verb, payload)

func send_event(peer_id: int, verb: String, payload: Dictionary) -> void:
	if _online() and multiplayer.is_server():
		_event.rpc_id(peer_id, verb, payload)

func send_frame(peer_id: int, payload: Dictionary) -> void:
	if _online() and multiplayer.is_server():
		# Compress each match sample once for all recipients, before ENet fragments it.
		if not is_same(_cached_frame, payload):
			_cached_frame = payload
			_compressed = var_to_bytes(payload).compress(FileAccess.COMPRESSION_DEFLATE)
		_frame.rpc_id(peer_id, _compressed)

func _online() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer is ENetMultiplayerPeer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

@rpc("any_peer", "call_remote", "reliable", 0)
func _request(verb: String, payload: Dictionary) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and sender > 1 and verb.length() <= 24 and payload.size() <= 8:
		request_received.emit(sender, verb, payload)

@rpc("authority", "call_remote", "reliable", 0)
func _event(verb: String, payload: Dictionary) -> void:
	event_received.emit(verb, payload)

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _frame(packed: PackedByteArray) -> void:
	var raw := packed.decompress_dynamic(MAX_FRAME_BYTES, FileAccess.COMPRESSION_DEFLATE)
	if not raw.is_empty():
		var frame: Variant = bytes_to_var(raw)
		if frame is Dictionary:
			frame_received.emit(frame)
