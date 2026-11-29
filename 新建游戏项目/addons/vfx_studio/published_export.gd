@tool
extends EditorExportPlugin
## Workshop offers are discovered at runtime. Include them even in a scene-only export.
const Catalog := preload("res://cosmetics/catalog.tres")

func _get_name() -> String:
	return "WorkshopOffers"

func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if path != Catalog.resource_path:
		return
	var filter := get_export_preset().get_export_filter()
	if filter not in [EditorExportPreset.EXPORT_SELECTED_RESOURCES, EditorExportPreset.EXPORT_SELECTED_SCENES]:
		return
	var root_dir: String = Catalog.published_directory
	if not DirAccess.dir_exists_absolute(root_dir):
		return
	for id in DirAccess.get_directories_at(root_dir):
		var folder := Catalog.latest_folder(root_dir.path_join(id))
		for file: String in ["recipe.tres", "product.tres"]:
			var resource_path := folder.path_join(file)
			if FileAccess.file_exists(resource_path):
				add_file(resource_path, FileAccess.get_file_as_bytes(resource_path), false)
