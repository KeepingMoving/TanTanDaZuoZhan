@tool
extends VBoxContainer
## The same form creates new content and edits an existing offer using its stable ID.
signal saved(id: String)
signal availability_changed
signal reload_requested

const Recipe := preload("res://vfx/effect_recipe.gd")
const Product := preload("res://cosmetics/catalog_item.gd")
const Publisher := preload("res://vfx/workshop_publisher.gd")
const Colors := preload("res://vfx/workshop_theme.gd")

var draft: Recipe
var dirty := false
var _id := ""
var _revision := 0
var _listed := true
var _fields := BoxContainer.new()
var _heading := Label.new()
var _price_label := Label.new()
var _title := LineEdit.new()
var _price := SpinBox.new()
var _submit := Button.new()
var _availability := Button.new()
var _reload := Button.new()
var _feedback := Label.new()
var _loading := false

func _ready() -> void:
	add_theme_constant_override("separation", 7)
	_heading.add_theme_font_size_override("font_size", 18)
	add_child(_heading)
	_fields.add_theme_constant_override("separation", 8)
	add_child(_fields)
	var product := VBoxContainer.new()
	product.size_flags_horizontal = SIZE_EXPAND_FILL
	_fields.add_child(product)
	var label := Label.new()
	label.text = "商品名称"
	label.add_theme_font_size_override("font_size", 13)
	product.add_child(label)
	_title.name = "ProductName"
	_title.placeholder_text = "例如：薄荷星爆"
	_title.max_length = 16
	_title.accessibility_name = label.text
	product.add_child(_title)
	var pricing := VBoxContainer.new()
	_fields.add_child(pricing)
	_price_label.add_theme_font_size_override("font_size", 13)
	pricing.add_child(_price_label)
	_price.name = "ProductPrice"
	_price.min_value = 0
	_price.max_value = 1000000
	_price.custom_minimum_size.x = 118
	_price.accessibility_name = "售价（游戏币）"
	pricing.add_child(_price)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	add_child(actions)
	_submit.name = "PublishButton"
	_submit.size_flags_horizontal = SIZE_EXPAND_FILL
	_submit.custom_minimum_size.y = 38
	Colors.button_state(_submit, true)
	_submit.add_theme_stylebox_override("disabled", Colors.box(Color("#dce9e4"), Colors.LINE, 8, 9, 5))
	_submit.add_theme_color_override("font_disabled_color", Color("#46675b"))
	_submit.pressed.connect(_save)
	actions.add_child(_submit)
	_availability.name = "ListingButton"
	Colors.button_state(_availability, false)
	_availability.pressed.connect(_toggle_listing)
	actions.add_child(_availability)
	_feedback.name = "PublishStatus"
	_feedback.add_theme_font_size_override("font_size", 13)
	_feedback.custom_minimum_size.y = 18
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_feedback)
	_reload.name = "ReloadProduct"
	_reload.text = "放弃草稿，读取最新商品"
	Colors.button_state(_reload, false)
	_reload.pressed.connect(func() -> void: reload_requested.emit())
	add_child(_reload)
	_title.text_changed.connect(func(_text: String) -> void: mark_dirty())
	_price.value_changed.connect(func(_value: float) -> void: mark_dirty())
	_price.get_line_edit().text_changed.connect(func(_text: String) -> void: mark_dirty())
	resized.connect(func() -> void: _fields.vertical = size.x < 335)

func show_product(offer: Product, pending: Dictionary) -> void:
	_loading = true
	_id = offer.id if offer else ""
	_listed = offer.listed if offer else false
	_revision = pending.get("revision", offer.revision if offer else 0)
	_heading.text = "商品管理" if offer else "商品上架"
	_title.text = pending.get("label", offer.label if offer else "")
	_price.editable = not offer or not offer.starter
	_price_label.text = "默认赠送" if not _price.editable else "售价（游戏币）"
	_price.set_value_no_signal(pending.get("price", offer.price if offer else 100))
	_price.update_on_text_changed = false
	# A direct value assignment may match the previous item's price while its text is still being edited.
	_price.get_line_edit().text = str(int(_price.value))
	_feedback.text = ""
	_reload.hide()
	_loading = false
	dirty = not pending.is_empty()
	_update_actions()
	if dirty:
		_message("有未保存的修改。", Colors.SECONDARY)

func snapshot(source: Recipe) -> Dictionary:
	_price.apply()
	return {"source": source, "draft": draft, "revision": _revision, "label": _title.text, "price": _price.value}

func mark_dirty() -> void:
	if _loading:
		return
	dirty = true
	_update_actions()
	if not _reload.visible:
		_feedback.text = ""

func _update_actions() -> void:
	_submit.text = "保存并上架" if _id.is_empty() else "保存修改"
	_submit.disabled = not _id.is_empty() and not dirty
	_availability.visible = not _id.is_empty()
	_availability.text = "下架" if _listed else "重新上架"
	_availability.tooltip_text = "从商店移除，已拥有的玩家仍可装备" if _listed else "恢复商店展示"

func _save() -> void:
	if _submit.disabled:
		return
	if not draft:
		_message("请先选择一个特效模板。", Color("#a33e37"))
		return
	_price.apply()
	var label := _title.text.strip_edges()
	var result: Dictionary
	if _id.is_empty():
		result = Publisher.publish(draft, label, int(_price.value))
	else:
		result = Publisher.update_product(_id, draft, label, int(_price.value), _revision)
	if result.get("ok", false):
		dirty = false
		saved.emit(result.id)
	_result(result)
	if label.is_empty():
		_title.grab_focus()

func _toggle_listing() -> void:
	var result: Dictionary = Publisher.set_listed(_id, not _listed, _revision)
	if result.get("ok", false):
		_listed = not _listed
		_revision = result.revision
		_update_actions()
		availability_changed.emit()
	_result(result)
	if result.get("ok", false) and dirty:
		_feedback.text += " 当前草稿仍可保存。"

func _result(result: Dictionary) -> void:
	var ok: bool = result.get("ok", false)
	_reload.visible = not ok and not _id.is_empty()
	_message(result.get("message", "工作台未收到保存结果，请重新打开后核对商品列表。"),
			Colors.ACCENT if ok else Color("#a33e37"))

func _message(message: String, tint: Color) -> void:
	_feedback.add_theme_color_override("font_color", tint)
	_feedback.text = message
	_feedback.show()
