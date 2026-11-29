extends SceneTree
## Dedicated server entry: godot --headless --path <project> --script res://network/server_main.gd
const Wire := preload("res://network/drum_wire.gd")
const Server := preload("res://network/drum_server.gd")
const Settings := preload("res://modes/drum/drum_tuning.tres")
const Hosting := preload("res://network/hosting_config.tres")

var wire := Wire.new()
var server := Server.new()

func _initialize() -> void:
	_boot.call_deferred()

func _boot() -> void:
	var config := Settings.duplicate()
	var port := Wire.DEFAULT_PORT
	var bind_ip := "*"
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=", true, 1)
		if pair.size() != 2:
			_fail("选项需要 --名称=值")
			return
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
	wire.name = "DrumNet"
	root.add_child(wire)
	var status := wire.listen(port, bind_ip, Hosting.max_peers)
	if status != OK:
		_fail("UDP %s:%d 启动失败：%s" % [bind_ip, port, error_string(status)])
		return
	root.add_child(server)
	server.configure(wire, config, Hosting.room_options())
	wire.multiplayer.peer_disconnected.connect(server.peer_lost)
	print("Drum server ready: %s:%d UDP — %ds match, %ds ready, %ds ice" % [bind_ip, port, config.round_seconds, config.ready_seconds, config.ice_seconds])

func _fail(reason: String) -> void:
	printerr(reason)
	if not wire.is_inside_tree():
		wire.free()
	if not server.is_inside_tree():
		server.free()
	quit(2)
