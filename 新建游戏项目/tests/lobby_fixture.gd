extends RefCounted
## Start menu, match and shop regressions at their common player entry point.


static func open(tree: SceneTree, game: Node) -> void:
	tree.root.add_child(game)
	tree.current_scene = game
	var skip := game.find_child("SkipLesson", true, false) as Button
	if skip != null and skip.is_visible_in_tree():
		skip.pressed.emit()
	# These suites start with a returning player who already knows each mode.
	for mode: StringName in [&"drum", &"paint", &"escape"]:
		game.account.finish_mode_lesson(mode)
