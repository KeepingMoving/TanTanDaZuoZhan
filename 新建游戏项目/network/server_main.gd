extends SceneTree
## Editor/CLI entry. The Linux release uses the same bootstrap as its main scene.
const ServerBoot := preload("res://network/server_boot.gd")

func _initialize() -> void:
	root.add_child.call_deferred(ServerBoot.new())
