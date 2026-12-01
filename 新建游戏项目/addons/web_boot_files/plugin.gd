@tool
extends EditorPlugin

class BootFiles extends EditorExportPlugin:
	func _get_name() -> String:
		return "WebBootFiles"

	func _export_begin(features: PackedStringArray, _is_debug: bool, path: String, _flags: int) -> void:
		if "web" not in features or path.get_extension().to_lower() != "html":
			return
		var directory := ProjectSettings.globalize_path(path).get_base_dir()
		_copy("res://ui/boot/arena.webp", directory.path_join("boot-arena.webp"))
		_copy("res://audio/web_music.js", directory.path_join("game-music.js"))
		var tracks := directory.path_join("music")
		if DirAccess.make_dir_recursive_absolute(tracks) != OK:
			get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_ERROR, "网页音乐", tracks)
			return
		for group: String in ["lobby", "drum", "paint", "escape"]:
			for i in range(1, 4):
				var file := "%s_%d.ogg" % [group, i]
				_copy("res://audio/music/" + file, tracks.path_join(file))

	func _copy(source: String, destination: String) -> void:
		var error := DirAccess.copy_absolute(ProjectSettings.globalize_path(source), destination)
		if error != OK:
			get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_ERROR,
					"网页启动资源", "%s → %s (%s)" % [source, destination, error_string(error)])

var _exporter := BootFiles.new()

func _enter_tree() -> void:
	add_export_plugin(_exporter)

func _exit_tree() -> void:
	remove_export_plugin(_exporter)
