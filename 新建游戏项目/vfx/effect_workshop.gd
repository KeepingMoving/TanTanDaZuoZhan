@tool
extends Control
## In the scene canvas this is a live inspector preview. F6 and the editor workspace share the interactive studio.
const Recipe := preload("res://vfx/effect_recipe.gd")
const Particles := preload("res://vfx/effect_emitter.gd")
const Preview := preload("res://vfx/workshop_preview.gd")
const Studio := preload("res://vfx/workshop_panel.gd")
const Authoring := preload("res://vfx/workshop_resources.gd")

@export var recipe: Recipe:
	set(value):
		if is_instance_valid(_studio) and _studio.has_live_draft():
			if value != null and value != _studio.draft:
				_studio.adopt(value)
				return
			value = _studio.draft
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
	var view := _bind_preview()
	if is_instance_valid(_studio) and not _studio.restore_controls(recipe):
		if _studio.is_ancestor_of(view):
			view.reparent(self, false)
		remove_child(_studio)
		_studio.queue_free()
		_studio = null
	var fresh := _studio == null
	if fresh:
		_studio = Studio.new()
		_studio.name = "Studio"
		add_child(_studio)
		_studio.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_connect_control(_studio.recipe_selected, _select_recipe)
	_connect_control(_studio.replay_requested, replay)
	_connect_control(_studio.sample_requested, _sample)
	_connect_control(_studio.magnification_changed, _zoom)
	_connect_control(_studio.playback_toggled, _toggle_playing)
	if fresh:
		_studio.build(view, recipe, playing)
	elif recipe != _studio.draft or view.recipe != _studio.draft:
		_select_recipe(_studio.draft)
		_sample()

func _connect_control(event: Signal, handler: Callable) -> void:
	if event.is_connected(handler):
		return
	# Older live panels used anonymous callbacks bound to this same workshop.
	for connection in event.get_connections():
		var previous: Callable = connection.callable
		if previous.get_object() == self:
			event.disconnect(previous)
	event.connect(handler)

func ensure_authoring_ready() -> bool:
	if not is_node_ready():
		return false
	_bind_studio()
	return _studio.has_live_draft() and recipe == _studio.draft and _preview.recipe == recipe

func _select_recipe(value: Recipe) -> void:
	recipe = value

func _zoom(value: float) -> void:
	_bind_preview().zoom_override = value
	replay()
	if playing:
		_sample()

func _toggle_playing() -> void:
	playing = not playing

func _exit_tree() -> void:
	if is_instance_valid(_standalone_window):
		_standalone_window.content_scale_mode = _original_scale_mode

func duplicate_recipe() -> void:
	if recipe:
		recipe = Authoring.editable_recipe(recipe)
		notify_property_list_changed()

func replay() -> void:
	if is_instance_valid(_preview):
		_preview.replay()
		if not playing:
			_preview.sample_now()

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
	var view := _bind_preview()
	if is_instance_valid(_studio) and _studio.draft:
		view.recipe = _studio.draft
	view.sample_now()

func _process(delta: float) -> void:
	if not is_node_ready() or not is_visible_in_tree():
		return
	if not Engine.is_editor_hint() or editor_interactive or get_parent().name == &"VFXStudioScreen":
		if not is_instance_valid(_studio) or not _studio.has_live_draft():
			_bind_studio()
		elif recipe != _studio.draft or _bind_preview().recipe != _studio.draft:
			_select_recipe(_studio.draft)
			_sample()
	if playing and recipe:
		_bind_preview().advance(minf(delta, 0.12) * playback_speed)
