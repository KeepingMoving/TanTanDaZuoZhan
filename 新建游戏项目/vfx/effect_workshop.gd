@tool
extends Control
## In the scene canvas this is a live inspector preview. F6 and the editor workspace share the interactive studio.
const Recipe := preload("res://vfx/effect_recipe.gd")
const Particles := preload("res://vfx/effect_emitter.gd")
const Preview := preload("res://vfx/workshop_preview.gd")
const Studio := preload("res://vfx/workshop_panel.gd")

@export var recipe: Recipe:
	set(value):
		if is_instance_valid(_studio) and value != _studio.draft and value != null:
			_studio.adopt(value)
			return
		recipe = value
		if is_instance_valid(_preview):
			_preview.recipe = value
			_preview.replay()
@export var playing := true:
	set(value):
		playing = value
		if is_instance_valid(_preview):
			_preview.paused = not value
		if is_instance_valid(_studio):
			_studio.set_playing(value)
@export_range(0.25, 2.0, 0.05) var playback_speed := 1.0
@export_tool_button("重播预览") var replay_action := replay
@export_tool_button("复制为独立配方") var duplicate_action := duplicate_recipe
## The editor main-screen plugin enables authoring input outside the editable scene canvas.
var editor_interactive := false
var _preview: Preview
var particles: Particles:
	get:
		return _preview.particles if is_instance_valid(_preview) else null
var _studio: Studio
var _standalone_window: Window
var _original_scale_mode: Window.ContentScaleMode

func _ready() -> void:
	_bind_preview()
	if not Engine.is_editor_hint() or editor_interactive:
		if not Engine.is_editor_hint() and get_parent() == get_tree().root:
			_standalone_window = get_window()
			_original_scale_mode = _standalone_window.content_scale_mode
			_standalone_window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		_bind_studio()
	else:
		duplicate_recipe()
		var hint := Label.new()
		hint.text = "按 F6 打开特效工作台，调参并上架"
		hint.position = Vector2(26, 20)
		hint.add_theme_color_override("font_color", Color("#b3e8db"))
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(hint)
	replay()

func _bind_studio() -> void:
	_studio = get_node_or_null("Studio") as Studio
	if is_instance_valid(_studio):
		return
	var view := _bind_preview()
	_studio = Studio.new()
	_studio.name = "Studio"
	add_child(_studio)
	_studio.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_studio.recipe_selected.connect(func(value: Recipe) -> void: recipe = value)
	_studio.replay_requested.connect(replay)
	_studio.sample_requested.connect(_sample)
	_studio.magnification_changed.connect(func(value: float) -> void:
		_bind_preview().zoom_override = value
		replay()
		_sample()
	)
	_studio.playback_toggled.connect(func() -> void: playing = not playing)
	_studio.build(view, recipe, playing)

func _exit_tree() -> void:
	if is_instance_valid(_standalone_window):
		_standalone_window.content_scale_mode = _original_scale_mode

func duplicate_recipe() -> void:
	if recipe:
		recipe = recipe.duplicate(true)
		notify_property_list_changed()

func replay() -> void:
	if is_instance_valid(_preview):
		_preview.replay()

## The panel reparents Preview. During a tool reload the node can outlive its script fields.
## Scenes opened with the original workshop can also still contain only a root-level Particles node.
func _bind_preview() -> Preview:
	if is_instance_valid(_preview):
		return _preview
	_preview = find_child("Preview", true, false) as Preview
	if _preview == null:
		_preview = Preview.new()
		_preview.name = "Preview"
		var slot := find_child("PreviewSlot", true, false) as Control
		if slot == null:
			add_child(_preview)
			_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		else:
			slot.add_child(_preview)
			_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.recipe = recipe
	_preview.paused = not playing
	return _preview

func _sample() -> void:
	_bind_preview().sample_now()

func _process(delta: float) -> void:
	if not is_node_ready() or not is_visible_in_tree():
		return
	if not is_instance_valid(_studio) and (not Engine.is_editor_hint() or editor_interactive or get_parent().name == &"VFXStudioScreen"):
		_bind_studio()
	if playing and recipe:
		_bind_preview().advance(minf(delta, 0.12) * playback_speed)
