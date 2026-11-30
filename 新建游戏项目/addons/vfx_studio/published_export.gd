@tool
extends EditorExportPlugin
## Include dynamically loaded workshop offers and arena floors in selective exports.
const CATALOG_PATH := "res://cosmetics/catalog.tres"
const WORKSHOP_SCENE := "res://vfx/effect_workshop.tscn"
const Library := preload("res://vfx/effect_library.gd")
const Recipe := preload("res://vfx/effect_recipe.gd")
const VARIANT_FLOORS_PATH := "res://arena/floors/variant_floors.gd"
const VariantFloors := preload(VARIANT_FLOORS_PATH)
var _packed_templates: Dictionary[String, bool] = {}
var _packed_floors := false

func _get_name() -> String:
	return "WorkshopOffers"

func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	_packed_templates.clear()
	_packed_floors = false
	for library: String in ["godot_vfx", "vfx_2d_free"]:
		for notice: String in ["LICENSE.txt", "SOURCE.md"]:
			var path := "res://vfx/library/%s/%s" % [library, notice]
			add_file(path, FileAccess.get_file_as_bytes(path), false)

func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	var uses_floors := path in ["res://app/drum_game.tscn", "res://arena/court_surface.gd", VARIANT_FLOORS_PATH]
	if path != CATALOG_PATH and path != WORKSHOP_SCENE and not uses_floors:
		return
	var filter := get_export_preset().get_export_filter()
	if filter not in [EditorExportPreset.EXPORT_SELECTED_RESOURCES, EditorExportPreset.EXPORT_SELECTED_SCENES]:
		return
	if uses_floors:
		# Matches load one floor at a time. Include the imported textures in scene-only packs.
		if not _packed_floors:
			_packed_floors = true
			for paths: Array in VariantFloors.TEXTURES.values():
				for texture_path: String in paths:
					_add_imported_floor(texture_path)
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

func _add_imported_floor(path: String) -> void:
	var remap := ConfigFile.new()
	var import_path := path + ".import"
	if remap.load(import_path) != OK:
		push_error("地图地面尚未导入：" + path)
		return
	for imported_path: String in remap.get_value("deps", "dest_files"):
		add_file(imported_path, FileAccess.get_file_as_bytes(imported_path), false)
	add_file(import_path, FileAccess.get_file_as_bytes(import_path), false)
