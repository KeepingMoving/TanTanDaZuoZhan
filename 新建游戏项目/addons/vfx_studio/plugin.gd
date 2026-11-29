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
	_host = Control.new()
	_host.name = "VFXStudioScreen"
	_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_host.hide()
	EditorInterface.get_editor_main_screen().add_child(_host)
	_host.resized.connect(_fit_workshop)

func _exit_tree() -> void:
	remove_export_plugin(_published_export)
	_published_export = null
	if is_instance_valid(_host):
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
	if not is_instance_valid(_host):
		return
	_host.visible = active
	if active and not is_instance_valid(_workshop):
		var scene := load(SCENE_PATH) as PackedScene
		if scene == null:
			return
		_workshop = scene.instantiate()
		_workshop.set("editor_interactive", true)
		_host.add_child(_workshop)
		_workshop.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		_fit_workshop()

func _fit_workshop() -> void:
	if not is_instance_valid(_workshop):
		return
	var editor_scale := EditorInterface.get_editor_scale()
	_workshop.scale = Vector2.ONE * editor_scale
	_workshop.size = _host.size / editor_scale
