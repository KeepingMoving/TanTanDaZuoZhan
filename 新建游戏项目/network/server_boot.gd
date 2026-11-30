extends Node
## Shared authority bootstrap for the exported server scene and the local headless CLI.
const Wire := preload("res://network/drum_wire.gd")
const Server := preload("res://network/drum_server.gd")
const Settings := preload("res://modes/drum/drum_tuning.tres")
const Hosting := preload("res://network/hosting_config.tres")
const LedgerFiles := preload("res://profile/ledger_files.gd")

var wire := Wire.new()
var server := Server.new()
var _wallet_writer: LedgerFiles.Writer
var _idle_seconds := 0.0

func _ready() -> void:
	set_physics_process(false)
	_boot.call_deferred()

func _boot() -> void:
	var config := Settings.duplicate()
	var port := Wire.DEFAULT_PORT
	var bind_ip := "*"
	var transport := "enet"
	var profile_dir := ""
	var editor_local := false
	for arg in OS.get_cmdline_user_args():
		if arg == "--editor-local":
			editor_local = true
			continue
		var pair := arg.trim_prefix("--").split("=", true, 1)
		if pair.size() != 2:
			_fail("选项需要 --名称=值")
			return
		if pair[0] == "profile-dir":
			profile_dir = pair[1]
			if not profile_dir.is_absolute_path():
				_fail("账户目录应为绝对路径")
				return
			continue
		if pair[0] == "transport":
			transport = pair[1]
			if transport not in ["enet", "websocket"]:
				_fail("传输方式应为 enet 或 websocket")
				return
			continue
		if pair[0] == "bind":
			bind_ip = pair[1]
			if bind_ip != "*" and not bind_ip.is_valid_ip_address():
				_fail("监听地址应为 IP 地址或 *")
				return
			continue
		if not pair[1].is_valid_int():
			_fail("请为 %s 提供整数" % pair[0])
			return
		var value := int(pair[1])
		match pair[0]:
			"port": port = value
			"round-seconds": config.round_seconds = value
			"ready-seconds": config.ready_seconds = value
			"ice-seconds": config.ice_seconds = value
			_:
				_fail("未知选项 %s" % pair[0])
				return
	if port < 1 or port > 65535 or config.round_seconds <= 0 or config.ice_seconds < 0 or config.ice_seconds > config.round_seconds or config.ready_seconds < 0:
		_fail("端口或比赛时间配置越界")
		return
	if editor_local:
		bind_ip = "127.0.0.1"
	wire.name = "DrumNet"
	get_tree().root.add_child(wire)
	var protocol := "WebSocket" if transport == "websocket" else "UDP"
	var status := wire.listen_websocket(port, bind_ip, Hosting.max_peers) if transport == "websocket" else wire.listen(port, bind_ip, Hosting.max_peers)
	if status != OK:
		_fail("%s %s:%d 启动失败：%s" % [protocol, bind_ip, port, error_string(status)])
		return
	get_tree().root.add_child(server)
	var options := Hosting.room_options()
	options["editor_local_enet"] = editor_local and transport == "enet"
	if options.editor_local_enet:
		wire.multiplayer.peer_connected.connect(_watch_editor_peer)
	options["profile_dir"] = "user://server_wallets/%d" % port if profile_dir.is_empty() else profile_dir
	_wallet_writer = LedgerFiles.claim_writer(options.profile_dir)
	if _wallet_writer == null:
		_fail("无法独占账户目录。请检查 --profile-dir 的写权限，或为另一台服务指定单独目录。")
		return
	if not server.configure(wire, config, options):
		_fail("账户账本或待发奖励无法打开，请检查 --profile-dir 指定目录的文件和权限。")
		return
	wire.multiplayer.peer_disconnected.connect(server.peer_lost)
	set_physics_process(editor_local)
	print("Drum server ready: %s:%d %s — %ds match, %ds ready, %ds ice" % [bind_ip, port, protocol, config.round_seconds, config.ready_seconds, config.ice_seconds])

func _watch_editor_peer(id: int) -> void:
	# F8 can kill the game process before it sends a disconnect packet on loopback.
	var peer := (wire.multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(id)
	peer.ping_interval(250)
	peer.set_timeout(4, 900, 2000)

func _physics_process(delta: float) -> void:
	if not wire.multiplayer.get_peers().is_empty() or server.has_live_sessions():
		_idle_seconds = 0.0
		return
	_idle_seconds += delta
	if _idle_seconds >= Hosting.reconnect_seconds:
		get_tree().quit()

func _exit_tree() -> void:
	if _wallet_writer != null:
		_wallet_writer.close()

func _fail(reason: String) -> void:
	printerr(reason)
	if not wire.is_inside_tree():
		wire.free()
	if not server.is_inside_tree():
		server.free()
	get_tree().quit(2)
