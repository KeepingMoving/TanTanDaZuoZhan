extends SceneTree
## Run in source or CI. All fixture products and recipes stay in the test user's directory.
const Publisher := preload("res://vfx/workshop_publisher.gd")
const Model := preload("res://cosmetics/catalog.gd")
const Recipe := preload("res://vfx/effect_recipe.gd")
const Builtins := preload("res://cosmetics/catalog.tres")
const Authoring := preload("res://vfx/workshop_resources.gd")
var failures: Array[String] = []

class LegacyRecipe extends Resource:
	@export var trigger := 1
	@export var palette := PackedColorArray([Color.BLUE])
	@export var count := 26

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 3 and args[0] == "--fixture-worker":
		_worker.call_deferred(args[1], args[2])
		return
	_run.call_deferred()

func _check(passed: bool, message: String) -> void:
	if not passed:
		failures.append(message)

func _run() -> void:
	var older := LegacyRecipe.new()
	var migrated := Authoring.editable_recipe(older)
	_check(migrated.count == 26 and migrated.drag == 0.0 and migrated.end_scale == Recipe.new().end_scale,
			"legacy serialized values survive and missing motion properties get current defaults")
	migrated.palette[0] = Color.RED
	_check(older.palette[0] == Color.BLUE, "editing the recovered palette cannot change the source")
	_check(not Publisher._write_to(null, Publisher.Action.CREATE, "", 0, migrated, "缺目录", 100).get("ok", true),
			"temporarily unavailable catalog reports a save failure")
	var folder := "user://test_runs/workshop-%s" % Crypto.new().generate_random_bytes(8).hex_encode()
	# The developer may already have renamed or retired the built-in templates in their project.
	var shared: Model = Builtins
	shared.published_directory = ""
	shared.refresh_published()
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
		_test_manage(catalog, draft, first.id)
	draft.trigger = Recipe.Trigger.TRAIL
	var second := Publisher._publish_to(catalog, draft, "晨星拖尾", 0)
	_check(second.ok and catalog.ids("trail").size() == 1, "zero-price trail uses the rolling slot")
	_check(not Publisher._publish_to(catalog, draft, catalog.item("prism").label, 8).ok, "built-in name collision")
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

func _test_manage(catalog: Model, draft: Recipe, id: String) -> void:
	var edited := Publisher._write_to(catalog, Publisher.Action.EDIT, id, 0, draft, "霜夜花", 30)
	_check(edited.ok and catalog.item(id).label == "霜夜花" and catalog.item(id).price == 30
			and catalog.item(id).vfx.count == 2, "edit changes name, price and recipe together under the same ID")
	var stale := Publisher._write_to(catalog, Publisher.Action.EDIT, id, 0, draft, "旧版本", 90)
	_check(not stale.ok and catalog.item(id).revision == 1, "stale draft preserves the winner")
	var wrong := draft.duplicate(true) as Recipe
	wrong.trigger = Recipe.Trigger.TRAIL
	_check(not Publisher._write_to(catalog, Publisher.Action.EDIT, id, 1, wrong, "跨分类", 10).ok, "slot stays stable")
	var collision := Publisher._write_to(catalog, Publisher.Action.EDIT, id, 1, draft, "棱彩迸发", 77)
	_check(not collision.ok and not Publisher._publish_to(catalog, draft, "霜夜花", 20).ok, "all current names reserved")
	var hidden := Publisher._write_to(catalog, Publisher.Action.DELIST, id, 1)
	_check(hidden.ok and id in catalog.management_ids("impact") and id not in catalog.ids("impact")
			and not catalog.item(id).listed, "delist retains product and removes it from discovery")
	var cold := Model.new()
	cold.published_directory = catalog.published_directory
	_check(cold.item(id).price == 30 and cold.item(id).revision == 2 and not cold.item(id).listed
			and cold.draw_bot_impacts(4, RandomNumberGenerator.new()).is_empty(), "fresh process resolves hidden save and excludes bots")
	var relist := Publisher._write_to(catalog, Publisher.Action.LIST, id, 2)
	_check(relist.ok and catalog.item(id).listed and catalog.ids("impact").count(id) == 1, "relisting keeps original ID")
	var restored_name := Publisher._publish_to(catalog, draft, "测试晶花", 5)
	_check(restored_name.ok and restored_name.id != id, "old title can be reused without hijacking existing ownership")
	var builtin := Publisher._write_to(catalog, Publisher.Action.EDIT, "prism", 0, draft, "内置霓光", 36)
	_check(builtin.ok and catalog.item("prism").label == "内置霓光" and Builtins.item("prism").label == "棱彩迸发",
			"built-in has editable overlay without changing the shipping reference asset")
	if builtin.ok:
		_test_checkout(catalog.published_directory, "prism")

func _test_checkout(fixture_directory: String, id: String) -> void:
	var shared: Model = Builtins
	var original_directory := shared.published_directory
	shared.published_directory = fixture_directory
	Builtins.refresh_published()
	var store := preload("res://profile/wallet_store.gd").new()
	store.open("")
	var buyer := "a".repeat(64)
	var other := "b".repeat(64)
	var payees := [buyer, other]
	for n in 3:
		var round_id := str(n)
		store.begin_payout(round_id, payees)
		store.pay(round_id)
	var stale := store.transaction(buyer, "shop_buy", id, "a".repeat(32), 100)
	_check(stale.code == "price_changed" and stale.profile.coins == 60, "previous quote cannot silently charge a new price")
	var bought := store.transaction(buyer, "shop_buy", id, "b".repeat(32), 36)
	_check(bought.ok and bought.profile.coins == 24 and id in bought.profile.owned, "wallet charges the current value")
	var hidden := Publisher._write_to(Builtins, Publisher.Action.DELIST, id, 1)
	_check(hidden.ok and not Builtins.item(id).listed, "authoritative ledger sees the same retirement")
	var blocked := store.transaction(other, "shop_buy", id, "c".repeat(32), 36)
	var can_wear := store.transaction(buyer, "shop_equip", id, "d".repeat(32))
	_check(blocked.code == "unlisted" and blocked.profile.coins == 60, "withdrawn item cannot be bought by direct request")
	_check(can_wear.ok and can_wear.profile.equipped.impact == id, "old buyer can still equip a withdrawn effect")
	var award := Builtins.item("tap")
	var gratis := Publisher._write_to(Builtins, Publisher.Action.EDIT, "tap", award.revision, award.vfx, "轻响", 33)
	_check(not gratis.ok, "required starter grants always remain free")
	_test_live_shop(shared, fixture_directory, can_wear.profile)
	shared.published_directory = original_directory
	Builtins.refresh_published()

func _worker(folder: String, operation: String) -> void:
	if not folder.begins_with("user://test_runs/workshop-") or not folder.ends_with("/published") or ".." in folder:
		quit(2)
		return
	var catalog: Model = Builtins
	catalog.published_directory = folder
	catalog.refresh_published()
	var offer := catalog.item("prism")
	var result: Dictionary
	if operation == "edit":
		var draft := offer.vfx.duplicate(true) as Recipe
		draft.count = 37
		result = Publisher._write_to(catalog, Publisher.Action.EDIT, offer.id, offer.revision, draft, "隔窗星屑", 47)
	elif operation == "hide":
		result = Publisher._write_to(catalog, Publisher.Action.DELIST, offer.id, offer.revision)
	quit(0 if result.get("ok", false) else 1)

func _other_process(folder: String, operation: String) -> bool:
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script",
			"res://tests/test_workshop_publish.gd", "--", "--fixture-worker", folder, operation])
	return OS.execute(OS.get_executable_path(), args) == 0

func _test_live_shop(catalog: Model, fixture_directory: String, profile: Dictionary) -> void:
	var restored := Publisher._write_to(catalog, Publisher.Action.LIST, "prism", 2)
	_check(restored.ok, "restore shelf for live window")
	var page := preload("res://ui/wardrobe.gd").new()
	root.add_child(page)
	page.open(profile, true)
	page._set_slot("impact")
	page._select("prism")
	_check(_other_process(fixture_directory, "edit"), "independent author saves while this shop stays open")
	page._process(1.01)
	_check(page._selected() == "prism" and page._stage_name.text == "隔窗星屑" and page._tiles.prism.product.price == 47
			and page._stage.ball._impact.vfx.count == 37, "running shop keeps selection and updates title, price and actual ball")
	_check(_other_process(fixture_directory, "hide"), "independent author can retire it")
	page._process(1.01)
	_check(not page._tiles.has("prism") and page._selected() != "prism", "open shop removes retired selection")
	page._set_page("closet")
	_check(page._tiles.has("prism") and page._selected() == "prism", "owner retains retired item in the closet")
	for other in catalog.ids("impact"):
		var offer := catalog.item(other)
		Publisher._write_to(catalog, Publisher.Action.DELIST, other, offer.revision)
	page._set_page("shop")
	_check(page._tiles.is_empty() and not page._primary.visible and not page._stage.visible and page._hint.visible,
			"empty shelf offers no invalid purchase or preview")
	page.free()
