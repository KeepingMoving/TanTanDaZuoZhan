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
## When TCP is backed up, leave room for the next fresh sample and reliable events.
const MOTION_BACKLOG_BYTES := 4 * 1024
## Along with regular snapshots, a socket can receive full paint boards and results.
const SOCKET_BUFFER_BYTES := 256 * 1024
const WEB_CONNECT_SECONDS := 20.0
const EDITOR_HOST_CONNECT_SECONDS := 15.0
const LedgerFiles := preload("res://profile/ledger_files.gd")
var editor_host_error := ""
var _editor_launch: LedgerFiles.Writer
var _cached_frame: Dictionary = {}
var _compressed := PackedByteArray()

func _ready() -> void:
	if multiplayer is SceneMultiplayer:
		# Clients only communicate with the authority, across all rooms on this host.
		(multiplayer as SceneMultiplayer).server_relay = false
	multiplayer.connected_to_server.connect(func(): connected.emit())
	multiplayer.connection_failed.connect(func(): connection_failed.emit())
	multiplayer.server_disconnected.connect(func(): connection_lost.emit())
	connected.connect(_release_editor_launch)

func listen(port: int, bind_address: String = "*", capacity: int = 128) -> Error:
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip(bind_address)
	var status := peer.create_server(port, capacity, CHANNELS)
	if status == OK:
		multiplayer.multiplayer_peer = peer
	return status

func listen_websocket(port: int, bind_address: String, capacity: int) -> Error:
	var peer := _websocket_peer()
	var status := peer.create_server(port, bind_address)
	if status == OK:
		multiplayer.multiplayer_peer = peer
		# WebSocketMultiplayerPeer has no max_clients argument like ENet.
		multiplayer.peer_connected.connect(func(id: int) -> void:
			if multiplayer.get_peers().size() > capacity:
				peer.disconnect_peer(id))
	return status

func connect_websocket(url: String) -> Error:
	close_connection()
	editor_host_error = ""
	var peer := _websocket_peer()
	peer.handshake_timeout = WEB_CONNECT_SECONDS
	var status := peer.create_client(url)
	if status == OK:
		multiplayer.multiplayer_peer = peer
	return status

static func _websocket_peer() -> WebSocketMultiplayerPeer:
	var peer := WebSocketMultiplayerPeer.new()
	peer.inbound_buffer_size = SOCKET_BUFFER_BYTES
	peer.outbound_buffer_size = SOCKET_BUFFER_BYTES
	return peer

func connect_host(host: String, port: int) -> Error:
	close_connection()
	editor_host_error = ""
	var peer := ENetMultiplayerPeer.new()
	var status := peer.create_client(host, port, CHANNELS)
	if status == OK:
		multiplayer.multiplayer_peer = peer
		if uses_editor_host(host, port):
			# Give an existing localhost authority time to answer before starting one.
			get_tree().create_timer(0.35).timeout.connect(_start_editor_host.bind(peer))
	return status

static func uses_editor_host(host: String, port: int) -> bool:
	return host == "127.0.0.1" and port == DEFAULT_PORT and OS.has_feature("editor") and OS.get_name() in ["Windows", "macOS", "Linux"]

func _start_editor_host(peer: ENetMultiplayerPeer) -> void:
	if not is_inside_tree() or multiplayer.multiplayer_peer != peer or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTING:
		return
	# Multiple F5 windows may enter together. One launcher checks for an existing
	# listener and keeps the startup lease until its ENet handshake or cancellation.
	_editor_launch = LedgerFiles.claim_writer("user://editor_host_startup")
	if _editor_launch == null:
		return
	var probe := PacketPeerUDP.new()
	if probe.bind(DEFAULT_PORT, "127.0.0.1") != OK:
		_release_editor_launch()
		return
	probe.close()
	var pid := OS.create_process(OS.get_executable_path(), [
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", ProjectSettings.globalize_path("user://logs/editor-server.log"),
		"--script", "res://network/server_main.gd", "--", "--editor-local"
	], false)
	if pid <= 0:
		_release_editor_launch()
		editor_host_error = "无法启动本机匹配服务，请检查 Godot 的运行权限后重试。"
		connection_failed.emit()

func _release_editor_launch() -> void:
	if _editor_launch != null:
		_editor_launch.close()
		_editor_launch = null

func close_connection() -> void:
	_release_editor_launch()
	var peer := multiplayer.multiplayer_peer
	if peer != null and not peer is OfflineMultiplayerPeer:
		peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func send_request(verb: String, payload: Dictionary = {}) -> void:
	if _online() and not multiplayer.is_server():
		_request.rpc_id(1, verb, payload)

func send_event(peer_id: int, verb: String, payload: Dictionary) -> void:
	if _can_send_to(peer_id, false):
		_event.rpc_id(peer_id, verb, payload)

func send_frame(peer_id: int, payload: Dictionary) -> void:
	if not _can_send_to(peer_id, true):
		return
	# Compress each match sample once for all recipients.
	if not is_same(_cached_frame, payload):
		_cached_frame = payload
		_compressed = var_to_bytes(payload).compress(FileAccess.COMPRESSION_DEFLATE)
	_frame.rpc_id(peer_id, _compressed)

func _can_send_to(peer_id: int, motion_sample: bool) -> bool:
	if not _online() or not multiplayer.is_server():
		return false
	var transport := multiplayer.multiplayer_peer
	if transport is ENetMultiplayerPeer:
		# A room update can run between two disconnect notifications in the same poll.
		if not motion_sample and not multiplayer.get_peers().has(peer_id):
			return false
		var remote: ENetPacketPeer = transport.get_peer(peer_id)
		return remote != null and remote.is_active() and remote.get_state() == ENetPacketPeer.STATE_CONNECTED and remote.get_channels() > 0
	var peer := transport as WebSocketMultiplayerPeer
	if not peer:
		return true
	# Several tabs can close together. A room update may run before the
	# disconnect notification for the next socket in the same poll.
	var socket := peer.get_peer(peer_id)
	if socket == null or socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return false
	# Only superseded motion samples can be skipped on a congested live link.
	return not motion_sample or socket.get_current_outbound_buffered_amount() <= MOTION_BACKLOG_BYTES

func _online() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and not peer is OfflineMultiplayerPeer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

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
