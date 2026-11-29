@tool
extends RefCounted
## Authoring only. The final directory appears in the shared catalog in one operation.
const Catalog := preload("res://cosmetics/catalog.tres")
const CatalogModel := preload("res://cosmetics/catalog.gd")
const Product := preload("res://cosmetics/catalog_item.gd")
const Recipe := preload("res://vfx/effect_recipe.gd")

static func publish(recipe: Recipe, display_name: String, price: int) -> Dictionary:
	if not OS.has_feature("editor") or not FileAccess.file_exists(ProjectSettings.globalize_path("res://project.godot")):
		return _failure("请在 Godot 源工程中打开工作台上架。")
	return _publish_to(Catalog, recipe, display_name, price)

static func _publish_to(catalog: CatalogModel, recipe: Recipe, display_name: String, price: int) -> Dictionary:
	var title := display_name.strip_edges()
	if title.is_empty() or title.length() > 16:
		return _failure("商品名称需填 1 至 16 个字符。")
	for i in title.length():
		if title.unicode_at(i) < 32 or title.unicode_at(i) == 127:
			return _failure("商品名称请使用单行文字。")
	if price < 0 or price > 1000000:
		return _failure("价格需在 0 至 1000000 金币之间。")
	if recipe == null or recipe.palette.is_empty() or recipe.trigger not in [Recipe.Trigger.TRAIL, Recipe.Trigger.BURST]:
		return _failure("请选择有效的拖尾或碰撞配方和颜色。")
	var id := "fx_" + title.to_lower().sha256_text().left(20)
	var folder: String = catalog.published_directory
	var target: String = folder.path_join(id)
	for built_in in catalog.products:
		if built_in.id == id or built_in.label.nocasecmp_to(title) == 0:
			return _failure("商店里已有同名商品，请换一个名字。")
	if DirAccess.dir_exists_absolute(target):
		return _failure("商店里已有同名商品，请换一个名字。")
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return _failure("无法创建上架目录，请检查工程的写入权限。")
	# A killed editor can only leave files in .godot. Different publishers never share drafts.
	var staging_root: String = "res://.godot" if folder.begins_with("res://") else folder.get_base_dir()
	var staging: String = staging_root.path_join(".vfx-publish-" + Crypto.new().generate_random_bytes(12).hex_encode())
	if DirAccess.make_dir_recursive_absolute(staging) != OK:
		return _failure("无法创建保存草稿，请检查磁盘空间与目录权限。")
	var slot := "trail" if recipe.trigger == Recipe.Trigger.TRAIL else "impact"
	var error := _save_pair(staging, target, id, title, price, slot, recipe)
	if error == OK:
		# On both Windows and POSIX a nonempty destination directory cannot be replaced.
		error = DirAccess.rename_absolute(staging, target)
	if error != OK:
		for file: String in ["product.tres", "recipe.tres"]:
			var path: String = staging.path_join(file)
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(staging)
		if DirAccess.dir_exists_absolute(target):
			return _failure("商店里已有同名商品，请换一个名字。")
		return _failure("保存失败（%s）。可以保留当前配方再试一次。" % error_string(error))
	catalog.refresh_published()
	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		Engine.get_singleton("EditorInterface").get_resource_filesystem().scan.call_deferred()
	return {"ok": true, "message": "「%s」已上架。" % title, "id": id, "slot": slot,
			"product_path": target.path_join("product.tres"), "recipe_path": target.path_join("recipe.tres")}

static func _save_pair(staging: String, target: String, id: String, title: String,
		price: int, slot: String, recipe: Recipe) -> Error:
	var snapshot: Recipe = recipe.duplicate(true)
	var err := ResourceSaver.save(snapshot, staging.path_join("recipe.tres"))
	if err != OK:
		return err
	# Serialize an external reference to its final path, independent of the live preview.
	snapshot.resource_path = target.path_join("recipe.tres")
	var offer := Product.new()
	offer.id = id
	offer.label = title
	offer.slot = slot
	offer.price = price
	offer.preview_color = snapshot.palette[0]
	offer.vfx = snapshot
	return ResourceSaver.save(offer, staging.path_join("product.tres"))

static func _failure(message: String) -> Dictionary:
	return {"ok": false, "message": message}
