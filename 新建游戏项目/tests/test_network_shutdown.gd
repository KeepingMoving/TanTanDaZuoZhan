extends "res://tests/test_drum_game.gd"
## Run with --headless --script res://tests/test_network_shutdown.gd.
## Script exceptions during SceneTree shutdown can leave the process exit code at zero.

var loopback: PacketPeerUDP

func _initialize() -> void:
	if "--quit-from-matchmaking" in OS.get_cmdline_user_args():
		_quit_from_matchmaking.call_deferred()
	else:
		_check_shutdown.call_deferred()

func _check_shutdown() -> void:
	var output: Array = []
	var status := OS.execute(OS.get_executable_path(), [
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", get_script().resource_path, "--", "--quit-from-matchmaking"
	], output, true)
	var log := "\n".join(output)
	if status != 0 or not log.contains("MATCHMAKING_TRANSPORT_CLOSED") or log.contains("ERROR:"):
		printerr(log)
		quit(1)
		return
	print("PASS: quitting the main scene with a live matchmaking endpoint")
	quit()

func _quit_from_matchmaking() -> void:
	root.size = Vector2i(1152, 648)
	var main: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	game = main.instantiate()
	game.account.storage = "user://test_runs/network_shutdown_%d" % OS.get_process_id()
	LobbyFixture.open(self, game)
	loopback = PacketPeerUDP.new()
	if loopback.bind(0, "127.0.0.1") != OK:
		printerr("Could not reserve a loopback port for the shutdown test")
		quit(1)
		return
	game.account.endpoint = "127.0.0.1:%d" % loopback.get_local_port()
	if not await _press_action("快速匹配") or not is_instance_valid(game.wire):
		printerr("Could not enter quick matchmaking from the main scene")
		quit(1)
		return
	if game.screen != Game.Screen.NET_LOBBY or not game.wire.is_inside_tree():
		printerr("Quick matchmaking did not mount the network endpoint")
		quit(1)
		return
	var transport := game.wire.multiplayer.multiplayer_peer
	if transport == null or transport is OfflineMultiplayerPeer:
		printerr("Quick matchmaking did not start a client transport")
		quit(1)
		return
	game.wire.tree_exiting.connect(func() -> void:
		if transport.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
			print("MATCHMAKING_TRANSPORT_CLOSED"))
	# Keep the live transport in the tree while the dummy mixer retires the lobby track.
	for deck: AudioStreamPlayer in game.music.find_children("*", "AudioStreamPlayer", false, false):
		deck.stop()
	await create_timer(0.4).timeout
	quit()
