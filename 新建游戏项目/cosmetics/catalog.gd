extends Resource
## Shared by the shop, the authoritative ledger and the court's visual shell.
const Product := preload("res://cosmetics/catalog_item.gd")
const DEFAULT_SKIN := "milk_frog"
const DEFAULT_TRAIL := "basic"

@export var products: Array[Product] = []
@export_range(0, 1000000) var finish_reward := 20

func item(id: String) -> Product:
	for product in products:
		if product.id == id:
			return product
	return null

func ids(slot: String) -> PackedStringArray:
	var result := PackedStringArray()
	for product in products:
		if product.slot == slot:
			result.append(product.id)
	return result
