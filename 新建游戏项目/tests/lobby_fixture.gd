extends RefCounted
## Start menu, match and shop regressions at their common player entry point.


static func open(tree: SceneTree, game: Node) -> void:
	tree.root.add_child(game)
	tree.current_scene = game
	game.account.finish_basic_lesson()
	for mode: StringName in [&"drum", &"paint", &"escape"]:
		game.account.finish_mode_lesson(mode)
