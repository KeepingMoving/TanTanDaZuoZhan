extends RefCounted
## Highest personal score from completed points-based matches in this local player slot.
var score := 0
var _directory: String

func _init(profile_path: String) -> void:
	_directory = profile_path.path_join("scores")
	refresh()

func finish(mode: String, points: int) -> void:
	if mode not in ["drum", "paint"] or points <= score:
		return
	score = points
	refresh()

func refresh() -> void:
	var saved := 0
	var markers := PackedStringArray()
	if DirAccess.dir_exists_absolute(_directory):
		markers = DirAccess.get_files_at(_directory)
		for filename in markers:
			saved = maxi(saved, _points_from_marker(filename))
	if saved >= score:
		score = saved
		return
	# Publishing one immutable marker per record prevents a second game window
	# from replacing a higher score with a stale one. Keep the largest marker.
	if DirAccess.make_dir_recursive_absolute(_directory) != OK:
		push_warning("历史最高分暂时无法保存")
		return
	var marker := FileAccess.open(_directory.path_join("%d.best" % score), FileAccess.WRITE)
	if marker == null:
		push_warning("历史最高分暂时无法保存")
		return
	marker.close()
	for filename in markers:
		var previous := _points_from_marker(filename)
		if previous > 0 and previous < score:
			DirAccess.remove_absolute(_directory.path_join(filename))

static func _points_from_marker(filename: String) -> int:
	var points := filename.to_int()
	return points if points > 0 and filename == "%d.best" % points else 0
