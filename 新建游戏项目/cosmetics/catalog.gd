@tool
extends Resource
## Shared by the shop, the authoritative ledger and the court's visual shell.
const Product := preload("res://cosmetics/catalog_item.gd")
const Recipe := preload("res://vfx/effect_recipe.gd")
const DEFAULT_SKIN := "milk_frog"
const DEFAULT_TRAIL := "basic"
const DEFAULT_IMPACT := "tap"
const DEFAULT_OUTFIT := {"skin": DEFAULT_SKIN, "trail": DEFAULT_TRAIL, "impact": DEFAULT_IMPACT}

@export var products: Array[Product] = []
## Stable shop IDs map to optional recipes. An earlier workshop publication with that ID wins.
@export var template_offers: Dictionary[String, String] = {}
@export_range(0, 1000000) var template_price := 100
@export_dir var published_directory := ""
@export_range(0, 1000000) var finish_reward := 20
@export var podium_bonuses := PackedInt32Array([30, 20, 10])
var _published: Dictionary[String, Product] = {}
var _template_stock: Dictionary[String, Product] = {}
var _published_loaded := false
var _generation := 0
var _source_stamp := ""
var _last_source_scan := 0

func match_reward(rank: int) -> Dictionary:
	var bonus := maxi(0, podium_bonuses[rank - 1]) if rank > 0 and rank <= podium_bonuses.size() else 0
	return {"rank": rank, "finish": finish_reward, "bonus": bonus, "total": finish_reward + bonus}

func change_number() -> int:
	return _generation

func author_cache() -> String:
	var scratch := "res://.godot" if published_directory.begins_with("res://") else published_directory.get_base_dir()
	return scratch.path_join("vfx-writer-" + published_directory.sha256_text().left(12))

## Source clients poll one small marker. Occasional full scans also pick up a Git update.
func refresh_source() -> void:
	if not OS.has_feature("editor") or published_directory.is_empty():
		return
	var path := author_cache().path_join("last-change")
	var stamp := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	var now := Time.get_ticks_msec()
	if not _published_loaded or stamp != _source_stamp or now - _last_source_scan >= 10000:
		_source_stamp = stamp
		_last_source_scan = now
		refresh_published()

## The root pair is the original workshop format. Each later save commits a whole version.
func refresh_published() -> bool:
	_published_loaded = true
	var latest := _available_templates()
	if not published_directory.is_empty() and DirAccess.dir_exists_absolute(published_directory):
		for id: String in DirAccess.get_directories_at(published_directory):
			var folder := published_directory.path_join(id)
			var path := latest_folder(folder).path_join("product.tres")
			if not ResourceLoader.exists(path):
				continue
			var offer := ResourceLoader.load(path) as Product
			if offer != null and offer.id == id and offer.vfx != null and offer.slot in ["trail", "impact"]:
				latest[id] = offer
	var changed_catalog := latest != _published
	_published = latest
	if changed_catalog:
		_generation += 1
	return changed_catalog

func _available_templates() -> Dictionary[String, Product]:
	var available: Dictionary[String, Product] = {}
	for id: String in template_offers:
		var path := template_offers[id]
		if not ResourceLoader.exists(path):
			continue
		var recipe := ResourceLoader.load(path) as Recipe
		if not recipe or recipe.resource_name.is_empty():
			continue
		var colors: Variant = recipe.get("palette")
		var trigger: Variant = recipe.get("trigger")
		if not colors is PackedColorArray or colors.is_empty() or trigger not in [Recipe.Trigger.TRAIL, Recipe.Trigger.BURST]:
			continue
		var slot := "trail" if trigger == Recipe.Trigger.TRAIL else "impact"
		var offer: Product = _template_stock.get(id)
		if (not offer or offer.vfx != recipe or offer.label != recipe.resource_name or offer.price != template_price
				or offer.slot != slot or offer.preview_color != colors[0]):
			offer = Product.new()
			offer.id = id
			offer.label = recipe.resource_name
			offer.price = template_price
			offer.slot = slot
			offer.vfx = recipe
			offer.preview_color = colors[0]
		available[id] = offer
	_template_stock = available
	return available.duplicate()

static func latest_folder(folder: String) -> String:
	var newest := 0
	for entry in DirAccess.get_directories_at(folder):
		if entry.begins_with("v") and entry.substr(1).is_valid_int():
			newest = maxi(newest, entry.substr(1).to_int())
	return folder.path_join("v%08d" % newest) if newest > 0 else folder

func item(id: String) -> Product:
	if not _published_loaded:
		refresh_published()
	if _published.has(id):
		return _published[id]
	for product in products:
		if product.id == id:
			return product
	return null

func ids(slot: String) -> PackedStringArray:
	var result := PackedStringArray()
	for id in management_ids(slot):
		if item(id).listed:
			result.append(id)
	return result

func management_ids(slot: String) -> PackedStringArray:
	if not _published_loaded:
		refresh_published()
	var result := PackedStringArray()
	for product in products:
		if product.slot == slot:
			result.append(product.id)
	for product: Product in _published.values():
		if product.slot == slot and product.id not in result:
			result.append(product.id)
	return result

func draw_bot_skins(count: int, player_skin: String, rng: RandomNumberGenerator) -> PackedStringArray:
	var pool := ids("skin")
	# Ball rendering also falls back to the default if an old outfit is no longer in the catalog.
	var reserved := player_skin if pool.has(player_skin) else DEFAULT_SKIN
	return _draw_items(pool, count, rng, reserved)

func draw_bot_trails(count: int, rng: RandomNumberGenerator) -> PackedStringArray:
	return _draw_items(ids("trail"), count, rng)

func draw_bot_impacts(count: int, rng: RandomNumberGenerator) -> PackedStringArray:
	return _draw_items(ids("impact"), count, rng)

func _draw_items(pool: PackedStringArray, count: int, rng: RandomNumberGenerator, reserved := "") -> PackedStringArray:
	var result := PackedStringArray()
	if count <= 0 or pool.is_empty():
		return result
	var reserved_index := pool.find(reserved)
	if reserved_index >= 0:
		pool.remove_at(reserved_index)
	while result.size() < count:
		# Each item appears once per pass. The player's skin, when reserved, goes last.
		for i in mini(pool.size(), count - result.size()):
			var pick := rng.randi_range(i, pool.size() - 1)
			var selected := pool[pick]
			pool[pick] = pool[i]
			pool[i] = selected
			result.append(selected)
		if reserved_index >= 0 and result.size() < count:
			result.append(reserved)
	return result

func starter_ids() -> Array[String]:
	var result: Array[String] = []
	for product in products:
		if product.starter:
			result.append(product.id)
	return result

func include_starters(owned: Array) -> Array:
	var result := owned.duplicate()
	for id in starter_ids():
		if id not in result:
			result.append(id)
	return result
