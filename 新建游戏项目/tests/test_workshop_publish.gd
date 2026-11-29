extends SceneTree
## Run in source or CI. All fixture products and recipes stay in the test user's directory.
const Publisher := preload("res://vfx/workshop_publisher.gd")
const Model := preload("res://cosmetics/catalog.gd")
const Recipe := preload("res://vfx/effect_recipe.gd")
const Builtins := preload("res://cosmetics/catalog.tres")
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _check(passed: bool, message: String) -> void:
	if not passed:
		failures.append(message)

func _run() -> void:
	var folder := "user://test_runs/workshop-%s" % Crypto.new().generate_random_bytes(8).hex_encode()
	var catalog := Model.new()
	catalog.published_directory = folder.path_join("published")
	catalog.products.append(Builtins.item("prism"))
	var draft: Recipe = Builtins.item("prism").vfx.duplicate(true)
	var first := Publisher._publish_to(catalog, draft, " 测试晶花 ", 70)
	_check(first.ok, "independent collision product should publish")
	if first.ok:
		var stored := catalog.item(first.id)
		_check(stored != null and stored.label == "测试晶花" and stored.price == 70, "official label and price")
		_check(first.slot == "impact" and catalog.ids("impact").has(first.id), "impact in the current catalog")
		draft.count = 2
		var from_disk := ResourceLoader.load(first.product_path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as Model.Product
		_check(from_disk.vfx.resource_path == first.recipe_path and from_disk.vfx.count != draft.count,
				"published offer resolves its independent saved recipe")
		var repeated := Publisher._publish_to(catalog, draft, "测试晶花", 10)
		_check(not repeated.ok and catalog.item(first.id).price == 70, "double click cannot replace a sold item")
		var reopened := Model.new()
		reopened.published_directory = catalog.published_directory
		_check(reopened.item(first.id) != null and reopened.draw_bot_impacts(1, RandomNumberGenerator.new())[0] == first.id,
				"fresh shop and bot pool discover the same offer")
	draft.trigger = Recipe.Trigger.TRAIL
	var second := Publisher._publish_to(catalog, draft, "晨星拖尾", 0)
	_check(second.ok and catalog.ids("trail").size() == 1, "zero-price trail uses the rolling slot")
	_check(not Publisher._publish_to(catalog, draft, "棱彩迸发", 8).ok, "built-in name collision")
	for name_to_test: String in ["  ", "多行\n商品", "一二三四五六七八九十一二三四五六七"]:
		_check(not Publisher._publish_to(catalog, draft, name_to_test, 8).ok, "invalid shop name")
	_check(not Publisher._publish_to(catalog, draft, "越界价", -1).ok, "invalid price")
	_check(not Publisher._publish_to(catalog, null, "损坏草稿", 10).ok, "empty recipe cannot publish")
	var blocked := Model.new()
	blocked.published_directory = folder.path_join("blocked")
	var obstacle := FileAccess.open(blocked.published_directory, FileAccess.WRITE)
	obstacle.store_string("do not overwrite")
	obstacle.close()
	_check(not Publisher._publish_to(blocked, draft, "写入失败", 8).ok and
			FileAccess.get_file_as_string(blocked.published_directory) == "do not overwrite",
			"failed write reports failure and preserves existing data")
	for detail in failures:
		printerr(detail)
	print("WORKSHOP_PUBLISH_ERRORS=", failures.size())
	quit(0 if failures.is_empty() else 1)
