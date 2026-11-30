@tool
extends EditorExportPlugin
## Workshop offers are discovered at runtime. Include them even in a scene-only export.
const CATALOG_PATH := "res://cosmetics/catalog.tres"
const WORKSHOP_SCENE := "res://vfx/effect_workshop.tscn"
const Library := preload("res://vfx/effect_library.gd")
const Recipe := preload("res://vfx/effect_recipe.gd")
var _packed_templates: Dictionary[String, bool] = {}

func _get_name() -> String:
	return "WorkshopOffers"

func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	_packed_templates.clear()
	for library: String in ["godot_vfx", "vfx_2d_free"]:
		for notice: String in ["LICENSE.txt", "SOURCE.md"]:
			var path := "res://vfx/library/%s/%s" % [library, notice]
			add_file(path, FileAccess.get_file_as_bytes(path), false)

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
				_add_template(template_path)
		return
	# Resolve the authoring catalog only once the editor has imported its textures.
	var catalog = load("res://vfx/workshop_resources.gd").catalog()
	if catalog == null:
		push_error("无法读取商店目录，未能导出模板商品。")
		return
	for recipe_path: String in catalog.template_offers.values():
		_add_template(recipe_path)
	var root_dir: String = catalog.published_directory
	if not DirAccess.dir_exists_absolute(root_dir):
		return
	for id in DirAccess.get_directories_at(root_dir):
		var folder: String = catalog.latest_folder(root_dir.path_join(id))
		for file: String in ["recipe.tres", "product.tres"]:
			var resource_path := folder.path_join(file)
			if FileAccess.file_exists(resource_path):
				add_file(resource_path, FileAccess.get_file_as_bytes(resource_path), false)

func _add_template(path: String) -> void:
	if not _packed_templates.has(path) and FileAccess.file_exists(path):
		add_file(path, FileAccess.get_file_as_bytes(path), false)
		_packed_templates[path] = true
