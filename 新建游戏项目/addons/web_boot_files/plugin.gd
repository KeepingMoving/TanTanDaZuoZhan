@tool
extends EditorPlugin

class BootFiles extends EditorExportPlugin:
	func _get_name() -> String:
		return "WebBootFiles"

	func _export_begin(features: PackedStringArray, _is_debug: bool, path: String, _flags: int) -> void:
		if "web" not in features or path.get_extension().to_lower() != "html":
			return
		var directory := ProjectSettings.globalize_path(path).get_base_dir()
		for asset: String in ["arena", "bean_bun"]:
			var source := ProjectSettings.globalize_path("res://ui/boot/%s.webp" % asset)
			var destination := directory.path_join("boot-%s.webp" % asset.replace("_", "-"))
			var error := DirAccess.copy_absolute(source, destination)
			if error != OK:
				get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_ERROR,
						"网页启动资源", "%s → %s (%s)" % [source, destination, error_string(error)])

var _exporter := BootFiles.new()

func _enter_tree() -> void:
	add_export_plugin(_exporter)

func _exit_tree() -> void:
	remove_export_plugin(_exporter)
