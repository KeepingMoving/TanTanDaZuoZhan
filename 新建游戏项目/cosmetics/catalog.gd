@tool
extends Resource
## Shared by the shop, the authoritative ledger and the court's visual shell.
const Product := preload("res://cosmetics/catalog_item.gd")
const DEFAULT_SKIN := "milk_frog"
const DEFAULT_TRAIL := "basic"
const DEFAULT_IMPACT := "tap"
const DEFAULT_OUTFIT := {"skin": DEFAULT_SKIN, "trail": DEFAULT_TRAIL, "impact": DEFAULT_IMPACT}

@export var products: Array[Product] = []
@export_dir var published_directory := ""
@export_range(0, 1000000) var finish_reward := 20
var _published: Dictionary[String, Product] = {}
var _published_loaded := false

## Each workshop offer is an immutable two-resource directory, committed by a single rename.
func refresh_published() -> void:
	_published_loaded = true
	_published.clear()
	if published_directory.is_empty() or not DirAccess.dir_exists_absolute(published_directory):
		return
	for id: String in DirAccess.get_directories_at(published_directory):
		var path := published_directory.path_join(id).path_join("product.tres")
		if not ResourceLoader.exists(path):
			continue
		var offer := ResourceLoader.load(path) as Product
		if offer != null and offer.id == id and offer.vfx != null and offer.slot in ["trail", "impact"]:
			_published[id] = offer

func item(id: String) -> Product:
	for product in products:
		if product.id == id:
			return product
	if not _published_loaded:
		refresh_published()
	return _published.get(id)

func ids(slot: String) -> PackedStringArray:
	var result := PackedStringArray()
	for product in products:
		if product.slot == slot:
			result.append(product.id)
	if not _published_loaded:
		refresh_published()
	for product: Product in _published.values():
		if product.slot == slot:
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
