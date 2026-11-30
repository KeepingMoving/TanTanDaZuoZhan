extends Node
## Room invitations use native clipboard actions, or the browser's trusted paste event.

signal copy_finished(code: String, success: bool)
signal paste_unavailable

var _editor: WeakRef
var _window: JavaScriptObject
var _key_listener: JavaScriptObject
var _paste_listener: JavaScriptObject
var _requests := {}
var _next_id := 0

func _ready() -> void:
	if OS.has_feature("web"):
		_window = JavaScriptBridge.get_interface("window")
		_key_listener = JavaScriptBridge.create_callback(_web_key)
		_paste_listener = JavaScriptBridge.create_callback(_web_paste)
		_window.addEventListener("keydown", _key_listener, true)
		_window.addEventListener("paste", _paste_listener, true)

func _exit_tree() -> void:
	if _window:
		_window.removeEventListener("keydown", _key_listener, true)
		_window.removeEventListener("paste", _paste_listener, true)
	_requests.clear()

func use_editor(field: LineEdit) -> void:
	_editor = weakref(field)

func copy_code(code: String) -> void:
	if not OS.has_feature("web"):
		var supported := DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
		if supported:
			DisplayServer.clipboard_set(code)
		copy_finished.emit(code, supported)
		return
	var clipboard: JavaScriptObject = JavaScriptBridge.get_interface("navigator").clipboard
	if clipboard == null or clipboard.writeText == null:
		copy_finished.emit(code, false)
		return
	_wait_for_clipboard(clipboard.writeText(code), code, null)

func paste_code() -> void:
	var field := _active_editor()
	if not field:
		return
	if not OS.has_feature("web"):
		_fill(field, DisplayServer.clipboard_get())
		return
	var clipboard: JavaScriptObject = JavaScriptBridge.get_interface("navigator").clipboard
	if clipboard == null or clipboard.readText == null:
		paste_unavailable.emit()
		return
	_wait_for_clipboard(clipboard.readText(), "", _editor)

func _active_editor() -> LineEdit:
	var field: LineEdit = _editor.get_ref() if _editor else null
	return field if field and field.is_visible_in_tree() and field.editable else null

func _is_game_editor(event: JavaScriptObject) -> bool:
	var field := _active_editor()
	if field == null or not field.has_focus():
		return false
	var target: JavaScriptObject = event.target
	# The Web engine moves keyboard focus into its contentEditable IME when editing a LineEdit.
	return target.tagName == "CANVAS" or (target.tagName == "DIV" and target.classList.contains("ime") and target.isContentEditable)

func _web_key(args: Array) -> void:
	var event: JavaScriptObject = args[0]
	if not _is_game_editor(event):
		return
	var key := str(event.key).to_lower()
	if (key == "v" and (event.ctrlKey or event.metaKey)) or (key == "insert" and event.shiftKey):
		# Godot's canvas key handler suppresses the default browser paste and reads its old cache.
		event.stopPropagation()

func _web_paste(args: Array) -> void:
	var event: JavaScriptObject = args[0]
	if _is_game_editor(event) and event.clipboardData != null:
		event.preventDefault()
		_fill(_active_editor(), str(event.clipboardData.getData("text/plain")))

func _wait_for_clipboard(promise: JavaScriptObject, code: String, editor: WeakRef) -> void:
	_next_id += 1
	var id := _next_id
	var success := JavaScriptBridge.create_callback(_settled.bind(id, code, editor, true))
	var failure := JavaScriptBridge.create_callback(_settled.bind(id, code, editor, false))
	_requests[id] = [success, failure]
	promise.then(success, failure)

func _settled(args: Array, id: int, code: String, editor: WeakRef, success: bool) -> void:
	_requests.erase(id)
	if not code.is_empty():
		copy_finished.emit(code, success)
	elif editor == _editor and _active_editor() != null:
		if success and not args.is_empty():
			_fill(_active_editor(), str(args[0]))
		else:
			paste_unavailable.emit()

func _fill(field: LineEdit, raw: String) -> void:
	if raw.is_empty():
		paste_unavailable.emit()
		return
	field.grab_focus()
	field.text = raw
	field.caret_column = raw.length()
	field.text_changed.emit(raw)
