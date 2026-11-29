@tool
extends RefCounted
## Resources retained by an open editor can still have a placeholder from an older script.
const Catalog := preload("res://cosmetics/catalog.tres")
const CatalogModel := preload("res://cosmetics/catalog.gd")
const Recipe := preload("res://vfx/effect_recipe.gd")

static var _recovered_catalog: CatalogModel
static var _definition_version := -1

static func catalog() -> CatalogModel:
	# A placeholder advertises the same methods, but has no private runtime state.
	if not Engine.is_editor_hint():
		return Catalog
	if Catalog.get(&"_published_loaded") is bool and Catalog.get(&"template_offers") is Dictionary:
		return Catalog
	var version := FileAccess.get_modified_time(Catalog.resource_path)
	if _recovered_catalog == null or version != _definition_version:
		var definition := ResourceLoader.load(Catalog.resource_path, "", ResourceLoader.CACHE_MODE_IGNORE)
		if definition == null:
			return null
		var model := CatalogModel.new()
		_copy_stored(definition, model)
		_recovered_catalog = model
		_definition_version = version
	return _recovered_catalog

static func editable_recipe(source: Resource) -> Recipe:
	var result := Recipe.new()
	_copy_stored(source, result)
	return result

static func live_recipe(source: Recipe) -> Recipe:
	if needs_recipe_defaults(source):
		return editable_recipe(source)
	return source

static func needs_recipe_defaults(source: Recipe) -> bool:
	return source != null and Engine.is_editor_hint() and (source.get(&"drag") == null or source.get(&"emission_radius") == null)

## Use the current script's defaults for fields absent from an older resource. Copy mutable
## containers so the editor can change a palette or inventory without modifying the source.
static func _copy_stored(source: Resource, target: Resource) -> void:
	target.resource_name = source.resource_name
	for field in target.get_script().get_script_property_list():
		if not (field.usage & PROPERTY_USAGE_STORAGE and field.usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var value: Variant = source.get(field.name)
		if typeof(value) != field.type:
			continue
		if value is Array or value is Dictionary or value is PackedColorArray:
			value = value.duplicate()
		target.set(field.name, value)
