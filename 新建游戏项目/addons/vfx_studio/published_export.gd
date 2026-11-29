@tool
extends EditorExportPlugin
## Workshop offers are discovered at runtime. Include them even in a scene-only export.
const CATALOG_PATH := "res://cosmetics/catalog.tres"
const WORKSHOP_SCENE := "res://vfx/effect_workshop.tscn"
const Library := preload("res://vfx/effect_library.gd")
const Recipe := preload("res://vfx/effect_recipe.gd")

func _get_name() -> String:
	return "WorkshopOffers"

func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if path != CATALOG_PATH and path != WORKSHOP_SCENE:
		return
	var filter := get_export_preset().get_export_filter()
	if filter not in [EditorExportPreset.EXPORT_SELECTED_RESOURCES, EditorExportPreset.EXPORT_SELECTED_SCENES]:
		return
	if path == WORKSHOP_SCENE:
		# The studio loads each template independently so one failed import cannot disable the others.
		for trigger in [Recipe.Trigger.TRAIL, Recipe.Trigger.BURST]:
			for template_path in Library.paths(trigger):
				if FileAccess.file_exists(template_path):
					add_file(template_path, FileAccess.get_file_as_bytes(template_path), false)
		return
	var catalog = load(CATALOG_PATH)
	var root_dir: String = catalog.published_directory
	if not DirAccess.dir_exists_absolute(root_dir):
		return
	for id in DirAccess.get_directories_at(root_dir):
		var folder: String = catalog.latest_folder(root_dir.path_join(id))
		for file: String in ["recipe.tres", "product.tres"]:
			var resource_path := folder.path_join(file)
			if FileAccess.file_exists(resource_path):
				add_file(resource_path, FileAccess.get_file_as_bytes(resource_path), false)
