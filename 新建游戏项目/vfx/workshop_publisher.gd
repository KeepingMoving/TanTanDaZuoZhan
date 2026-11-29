@tool
extends RefCounted
## An edit keeps the original ID. Readers see a complete product and recipe at every revision.
const Authoring := preload("res://vfx/workshop_resources.gd")
const CatalogModel := preload("res://cosmetics/catalog.gd")
const Product := preload("res://cosmetics/catalog_item.gd")
const Recipe := preload("res://vfx/effect_recipe.gd")
const Files := preload("res://profile/ledger_files.gd")

enum Action { CREATE, EDIT, LIST, DELIST }

static func publish(recipe: Recipe, display_name: String, price: int) -> Dictionary:
	if not _source_project():
		return _failure("请在 Godot 源工程中打开工作台上架。")
	return _publish_to(Authoring.catalog(), recipe, display_name, price)

static func update_product(id: String, recipe: Recipe, display_name: String, price: int, expected_revision: int) -> Dictionary:
	if not _source_project():
		return _failure("请在 Godot 源工程中编辑商品。")
	return _write_to(Authoring.catalog(), Action.EDIT, id, expected_revision, recipe, display_name, price)

static func set_listed(id: String, listed: bool, expected_revision: int) -> Dictionary:
	if not _source_project():
		return _failure("请在 Godot 源工程中管理商品。")
	return _write_to(Authoring.catalog(), Action.LIST if listed else Action.DELIST, id, expected_revision)

static func _source_project() -> bool:
	return OS.has_feature("editor") and FileAccess.file_exists(ProjectSettings.globalize_path("res://project.godot"))

static func _publish_to(catalog: CatalogModel, recipe: Recipe, display_name: String, price: int) -> Dictionary:
	return _write_to(catalog, Action.CREATE, "", 0, recipe, display_name, price)

static func _write_to(catalog: CatalogModel, action: Action, id: String, expected_revision: int,
		recipe: Recipe = null, display_name := "", price := 0) -> Dictionary:
	if catalog == null:
		return _failure("商品目录尚未载入。请等待工程导入完成后重试。")
	var folder := catalog.published_directory
	if folder.is_empty() or DirAccess.make_dir_recursive_absolute(folder) != OK:
		return _failure("无法创建上架目录，请检查工程的写入权限。")
	var scratch := "res://.godot" if folder.begins_with("res://") else folder.get_base_dir()
	var lock_dir := catalog.author_cache()
	# Serialize naming and compare-and-swap across editor and F6 processes.
	var lease := Files.claim_writer(lock_dir)
	for retry in 8:
		if lease != null:
			break
		OS.delay_msec(12)
		lease = Files.claim_writer(lock_dir)
	if lease == null:
		return _failure("暂时无法写入，另一工作台可能正在保存。请稍后重试。")
	catalog.refresh_published()
	var result := _commit(catalog, scratch, action, id, expected_revision, recipe, display_name.strip_edges(), price)
	if result.is_empty():
		result = _failure("写入中断，请重新打开工作台并核对商品列表。")
	if result.ok:
		var marker := FileAccess.open(lock_dir.path_join("last-change"), FileAccess.WRITE)
		if marker:
			marker.store_string(Crypto.new().generate_random_bytes(12).hex_encode())
			marker.close()
	lease.close()
	if result.ok:
		catalog.refresh_published()
		if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
			Engine.get_singleton("EditorInterface").get_resource_filesystem().scan.call_deferred()
	return result

static func _commit(catalog: CatalogModel, scratch: String, action: Action, id: String,
		expected_revision: int, recipe: Recipe, title: String, price: int) -> Dictionary:
	var offer := Product.new()
	if action != Action.CREATE:
		var previous := catalog.item(id)
		if previous == null or previous.slot not in ["trail", "impact"]:
			return _failure("找不到这款特效，请刷新商品列表。")
		if previous.revision != expected_revision:
			return _failure("这款商品已被其他工作台修改，请重新选择后再保存。")
		offer = previous.duplicate(false)
		offer.revision += 1
		if action in [Action.LIST, Action.DELIST]:
			offer.listed = action == Action.LIST
			recipe = previous.vfx
			price = previous.price
			title = previous.label
	var problem := _validate(catalog, id, recipe, title, price)
	if not problem.is_empty():
		return _failure(problem)
	var slot := "trail" if recipe.trigger == Recipe.Trigger.TRAIL else "impact"
	if action == Action.CREATE:
		id = "fx_" + title.to_lower().sha256_text().left(20)
		# A renamed product may retain the ID derived from its former title.
		if catalog.item(id) != null:
			id = "fx_" + Crypto.new().generate_random_bytes(10).hex_encode()
		offer.id = id
		offer.slot = slot
	elif slot != offer.slot:
		return _failure("已有商品的分类固定，请选择同一分类的特效。")
	if offer.starter and price != 0:
		return _failure("默认赠送的特效售价为 0。")
	offer.label = title
	offer.price = price
	offer.preview_color = recipe.palette[0]
	var folder := catalog.published_directory.path_join(id)
	var target := folder
	if offer.revision > 0:
		if DirAccess.make_dir_recursive_absolute(folder) != OK:
			return _failure("无法创建商品版本目录，请检查写入权限。")
		target = folder.path_join("v%08d" % offer.revision)
	var staging := scratch.path_join(".vfx-publish-" + Crypto.new().generate_random_bytes(12).hex_encode())
	if DirAccess.make_dir_recursive_absolute(staging) != OK:
		return _failure("无法保存草稿，请检查磁盘空间与权限。")
	var error := _save_pair(staging, target, offer, recipe)
	if error == OK:
		error = DirAccess.rename_absolute(staging, target)
	if error != OK:
		for file: String in ["product.tres", "recipe.tres"]:
			var path := staging.path_join(file)
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(staging)
		return _failure("保存失败（%s），原商品仍然有效。" % error_string(error))
	var verb: String = ["已上架", "已保存", "已重新上架", "已下架"][action]
	return {"ok": true, "message": "「%s」%s。" % [title, verb], "id": id, "slot": slot,
			"revision": offer.revision, "listed": offer.listed,
			"product_path": target.path_join("product.tres"), "recipe_path": target.path_join("recipe.tres")}

static func _validate(catalog: CatalogModel, editing_id: String, recipe: Recipe, title: String, price: int) -> String:
	if title.is_empty() or title.length() > 16:
		return "商品名称需填 1 至 16 个字符。"
	for i in title.length():
		if title.unicode_at(i) < 32 or title.unicode_at(i) == 127:
			return "商品名称请使用单行文字。"
	if price < 0 or price > 1000000:
		return "价格需在 0 至 1000000 游戏币之间。"
	if recipe == null or recipe.palette.is_empty() or recipe.trigger not in [Recipe.Trigger.TRAIL, Recipe.Trigger.BURST]:
		return "请选择有效的拖尾或碰撞配方和颜色。"
	for slot: String in ["skin", "trail", "impact"]:
		for other in catalog.management_ids(slot):
			if other != editing_id and catalog.item(other).label.nocasecmp_to(title) == 0:
				if slot == "skin":
					return "已有同名皮肤，请给特效另取名称。"
				return "已有同名商品「%s」。修改原款请点「管理商品」，制作新款请另取名称。" % title
	return ""

static func _save_pair(staging: String, target: String, offer: Product, recipe: Recipe) -> Error:
	var snapshot := Authoring.editable_recipe(recipe)
	var err := ResourceSaver.save(snapshot, staging.path_join("recipe.tres"))
	if err != OK:
		return err
	snapshot.resource_path = target.path_join("recipe.tres")
	offer.vfx = snapshot
	return ResourceSaver.save(offer, staging.path_join("product.tres"))

static func _failure(message: String) -> Dictionary:
	return {"ok": false, "message": message}
