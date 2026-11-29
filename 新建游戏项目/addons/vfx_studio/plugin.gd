@tool
extends EditorPlugin

const SCENE_PATH := "res://vfx/effect_workshop.tscn"
const PublishedExport := preload("res://addons/vfx_studio/published_export.gd")

var _published_export: EditorExportPlugin
var _host: Control
var _workshop: Control

func _enter_tree() -> void:
	_published_export = PublishedExport.new()
	add_export_plugin(_published_export)
	_bind_host()

func _bind_host() -> void:
	if is_instance_valid(_host):
		return
	var main := EditorInterface.get_editor_main_screen()
	_host = main.get_node_or_null("VFXStudioScreen") as Control
	if _host == null:
		_host = Control.new()
		_host.name = "VFXStudioScreen"
		_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_host.hide()
		main.add_child(_host)
	if not _host.resized.is_connected(_fit_workshop):
		_host.resized.connect(_fit_workshop)

func _exit_tree() -> void:
	if is_instance_valid(_published_export):
		remove_export_plugin(_published_export)
	_published_export = null
	if is_instance_valid(_host):
		_host.get_parent().remove_child(_host)
		_host.queue_free()
	_host = null
	_workshop = null

func _has_main_screen() -> bool:
	return true

func _get_plugin_name() -> String:
	return "特效工作台"

func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_editor_theme().get_icon("GPUParticles2D", "EditorIcons")

func _make_visible(active: bool) -> void:
	if not is_inside_tree():
		return
	_bind_host()
	_host.visible = active
	if not active:
		return
	if not is_instance_valid(_workshop):
		_workshop = _host.get_node_or_null("特效工作台") as Control
	if _authoring_ready():
		_fit_workshop()
		return
	for child in _host.get_children():
		_host.remove_child(child)
		child.queue_free()
	_workshop = null
	var scene := load(SCENE_PATH) as PackedScene
	if scene:
		_workshop = scene.instantiate() as Control
		if _workshop and "editor_interactive" in _workshop:
			_workshop.set("editor_interactive", true)
			_host.add_child(_workshop)
			_workshop.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			_fit_workshop()
			if _authoring_ready():
				return
		if is_instance_valid(_workshop):
			if _workshop.get_parent() == _host:
				_host.remove_child(_workshop)
			_workshop.queue_free()
			_workshop = null
	var retry := Button.new()
	retry.text = "工作台未加载，点击重试"
	retry.pressed.connect(_make_visible.bind(true), CONNECT_DEFERRED)
	_host.add_child(retry)
	retry.set_anchors_and_offsets_preset(Control.PRESET_CENTER)

func _authoring_ready() -> bool:
	# A retained panel can still have its controls while a script reload has lost the editing recipe.
	return is_instance_valid(_workshop) and _workshop.has_method("ensure_authoring_ready") and _workshop.call("ensure_authoring_ready") == true

func _fit_workshop() -> void:
	if not is_instance_valid(_workshop):
		return
	var editor_scale := EditorInterface.get_editor_scale()
	_workshop.scale = Vector2.ONE * editor_scale
	_workshop.size = _host.size / editor_scale
