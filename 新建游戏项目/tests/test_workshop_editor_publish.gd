extends SceneTree
## Run with --editor --script. Exercise a live workshop whose script was updated while open.
const Authoring := preload("res://vfx/workshop_resources.gd")
const Product := preload("res://cosmetics/catalog_item.gd")
const TITLE := "节奏律动"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not Engine.is_editor_hint():
		printerr("Run the workshop editor test with --editor.")
		quit(1)
		return
	root.size = Vector2i(1800, 1100)
	var files := EditorInterface.get_resource_filesystem()
	var startup_deadline := Time.get_ticks_msec() + 30000
	while files.is_scanning() or not files.get_filesystem_path("res://vfx"):
		if Time.get_ticks_msec() > startup_deadline:
			printerr("编辑器未完成初次扫描")
			quit(1)
			return
		await process_frame
	var catalog := Authoring.catalog()
	var previous := catalog.published_directory
	var folder := "res://cosmetics/workshop-test-" + Crypto.new().generate_random_bytes(8).hex_encode()
	catalog.published_directory = folder
	catalog.refresh_published()
	var cache := catalog.author_cache()
	EditorInterface.set_main_screen_editor("特效工作台")
	for frame in 6:
		await process_frame
	var host := EditorInterface.get_editor_main_screen().get_node_or_null("VFXStudioScreen")
	var error := "特效工作台未打开"
	if host and host.is_visible_in_tree():
		error = await _publish_and_inspect(host, folder, files)
	catalog.published_directory = previous
	catalog.refresh_published()
	var product_dir := folder.path_join("fx_" + TITLE.sha256_text().left(20))
	for path in [product_dir.path_join("product.tres"), product_dir.path_join("recipe.tres"),
			product_dir, folder, cache.path_join("last-change"), cache]:
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			DirAccess.remove_absolute(path)
	if not error.is_empty():
		printerr(error)
	print("WORKSHOP_EDITOR_PUBLISH_ERRORS=", int(not error.is_empty()))
	quit(int(not error.is_empty()))

func _publish_and_inspect(host: Control, folder: String, files: EditorFileSystem) -> String:
	var title := host.find_child("ProductName", true, false) as LineEdit
	var save := host.find_child("PublishButton", true, false) as Button
	if not title or not save or save.text != "保存并上架":
		return "找不到新品上架表单"
	var templates := host.find_child("Template", true, false) as OptionButton
	var index := -1
	for i in templates.item_count:
		if templates.get_item_text(i) == "鼓浪破空":
			index = i
	if index < 0:
		return "缺少碰撞模板「鼓浪破空」"
	templates.select(index)
	templates.item_selected.emit(index)
	(host.find_child("Palette5", true, false) as Button).pressed.emit()
	(host.find_child("Count", true, false) as HSlider).value = 7
	title.text = TITLE
	title.text_changed.emit(title.text)
	# These members were introduced after the first editor panel shipped. A soft reload
	# preserves the live controls but does not run initializers for newly added members.
	var panel_script := host.find_child("Studio", true, false).get_script() as GDScript
	var current := panel_script.source_code
	panel_script.source_code = current.replace("_missing_templates", "_legacy_missing").replace("_retry_templates", "_legacy_retry")
	var legacy_error := panel_script.reload(true)
	panel_script.source_code = current
	if panel_script.reload(true) != OK or legacy_error != OK:
		return "未能在已打开的工作台上重载脚本"
	var id := "fx_" + title.text.sha256_text().left(20)
	var product_dir := folder.path_join(id)
	var product_path := product_dir.path_join("product.tres")
	var recipe_path := product_dir.path_join("recipe.tres")
	var scroll := save.find_parent("PageScroll") as ScrollContainer
	scroll.ensure_control_visible(save)
	for frame in 4:
		await process_frame
	var point := save.get_global_transform_with_canvas() * (save.size / 2)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	save.get_viewport().push_input(motion, true)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		save.get_viewport().push_input(event, true)
	await process_frame
	if save.text != "保存修改" or not FileAccess.file_exists(product_path):
		return "点击后没有进入新品管理页：" + (host.find_child("PublishStatus", true, false) as Label).text
	# A successful write alone is insufficient. Wait for the editor to register both resources.
	var deadline := Time.get_ticks_msec() + 10000
	while files.is_scanning() or files.get_file_type(product_path).is_empty() or files.get_file_type(recipe_path).is_empty():
		if Time.get_ticks_msec() > deadline:
			return "保存后编辑器未完成两份新资源的索引"
		await process_frame
	var persisted := ResourceLoader.load(product_path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as Product
	if not persisted or persisted.id != id or persisted.price != 100 or not persisted.vfx or persisted.vfx.resource_path != recipe_path:
		return "编辑器索引完成后无法重新读取新品和配方"
	if persisted.vfx.count != 7 or persisted.vfx.palette[0] != Color("#ffb2cf"):
		return "热重载后保存的粒子数或颜色与原草稿不符"
	EditorInterface.set_main_screen_editor("2D")
	EditorInterface.set_main_screen_editor("特效工作台")
	await process_frame
	if not save.is_visible_in_tree() or save.text != "保存修改" or title.text != TITLE:
		return "切回工作台后无法继续管理刚刚上架的商品"
	return ""
