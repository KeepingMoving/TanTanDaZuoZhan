extends SceneTree
## Run with a renderer to measure the first draw of an uncached arena.
const Surface := preload("res://arena/court_surface.gd")
var failures := PackedStringArray()

class TimedFloor extends Surface:
	var draws := 0
	var first_ms := 0.0
	var placeholder := false

	func _draw() -> void:
		var start := Time.get_ticks_usec()
		super()
		if draws == 0:
			first_ms = (Time.get_ticks_usec() - start) / 1000.0
			placeholder = _variant == null
		draws += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var floor_view := TimedFloor.new()
	root.add_child(floor_view)
	await _wait_until(func(): return floor_view.draws > 0)
	print("FLOOR first_draw_ms=%.2f placeholder=%s" % [floor_view.first_ms, floor_view.placeholder])
	_check(floor_view.placeholder, "a cold court must display its own rails while the requested texture loads")
	# Replace a request before its worker publishes. Only the newest layout is drawable.
	floor_view.layout_index = 3
	floor_view.mode = "escape"
	floor_view.size = Surface.Layout.size_for(3)
	await _wait_until(func(): return floor_view.draws > 1)
	var requested := str(Surface.Gallery.TEXTURES.escape[2])
	await _texture(floor_view, requested)
	_check(floor_view._cloud_bank != null or await _wait_until(func(): return floor_view._cloud_bank != null),
			"the sky texture did not arrive")
	floor_view.mode = "paint"
	floor_view.layout_index = 4
	floor_view.size = Surface.Layout.size_for(4)
	await _texture(floor_view, Surface.Gallery.TEXTURES.paint[3])
	floor_view.mode = "drum"
	floor_view.set_ice(true)
	await _texture(floor_view, Surface.Gallery.TEXTURES.drum[3])
	floor_view.layout_index = 0
	floor_view.size = Surface.Layout.ORIGINAL_SIZE
	await _texture(floor_view, Surface.FROST)
	# Simulate a stale completion followed by a failed current request. The fallback
	# can draw the same boundary on subsequent frames, then switch to a valid floor.
	if floor_view.has_method("_texture_ready"):
		floor_view.call("_texture_ready", requested, null)
		_check(floor_view._variant != null, "stale texture completion displaced the current ice floor")
		var before := floor_view.draws
		floor_view.call("_texture_ready", Surface.FROST, null)
		await _wait_until(func(): return floor_view.draws > before)
		_check(floor_view._variant == null and not floor_view._sky.visible, "failed rectangular floor lost its fallback")
	floor_view.mode = "escape"
	await _texture(floor_view, Surface.FLOORS.escape)
	for path: String in Surface.Gallery.TEXTURES.paint:
		if path != Surface.Gallery.TEXTURES.paint[3]:
			_check(not ResourceLoader.has_cached(path), "an unselected map was preloaded")
	floor_view.free()
	for reason in failures:
		push_error(reason)
	print("FLOOR_STREAM_ERRORS=", failures.size())
	quit(0 if failures.is_empty() else 1)

func _texture(floor_view: TimedFloor, path: String) -> void:
	var ready := await _wait_until(func(): return floor_view._variant != null and floor_view._variant.resource_path == path)
	_check(ready, "floor never displayed " + path)

func _wait_until(condition: Callable) -> bool:
	var until := Time.get_ticks_msec() + 5000
	while not condition.call() and Time.get_ticks_msec() < until:
		await process_frame
	return condition.call()

func _check(ok: bool, reason: String) -> void:
	if not ok:
		failures.append(reason)
