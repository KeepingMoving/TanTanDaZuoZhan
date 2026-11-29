extends RefCounted

const HUD := preload("res://ui/drum_hud.gd")

## Resize one live viewport. The same panels and buttons must move with it.
static func run(tree: SceneTree) -> PackedStringArray:
	var errors := PackedStringArray()
	var viewport := SubViewport.new()
	tree.root.add_child(viewport)
	var hud := HUD.new()
	viewport.add_child(hud)
	for shape: Vector2i in [Vector2i(1152, 648), Vector2i(1440, 648), Vector2i(640, 360),
			Vector2i(380, 720), Vector2i(1024, 768)]:
		viewport.size = shape
		hud.show_intro()
		await tree.process_frame
		await tree.process_frame
		var frame := Rect2(Vector2.ZERO, Vector2(shape)).grow(1.0)
		var card := hud._menu.get_global_rect()
		var button := hud._button.get_global_rect()
		var art := hud._art.get_global_rect()
		var head := hud._headline.get_global_rect()
		if not frame.encloses(card) or not card.encloses(button) or not card.encloses(head):
			errors.append("controls clipped at %s, card=%s button=%s heading=%s" % [shape, card, button, head])
		if art.intersects(head) or (shape.x < shape.y and art.end.y > head.position.y):
			errors.append("card art and heading failed to reflow at %s" % shape)
		hud.show_result(12340, 12)
		await tree.process_frame
		if not frame.encloses(hud._button.get_global_rect()) or hud._button.text != "再来一局":
			errors.append("result action not visible at %s" % shape)
		hud.show_play()
		hud.update_status(29, 12340, 3, 12, true)
		hud.play_launch()
		hud.update_items(7, 3)
		hud.show_pickup(&"grow")
		var occupied: Array[Rect2] = []
		for panel: Control in [hud._brand, hud._clock, hud._ranking, hud._items_box, hud._pickup_box, hud._combo_box]:
			var box := panel.get_global_rect()
			if not frame.encloses(box) or not hud.blocks_input(box.get_center()):
				errors.append("HUD visibility or hit test failed at %s" % shape)
			for other in occupied:
				if box.intersects(other):
					errors.append("HUD panels overlap at %s" % shape)
			occupied.append(box)
		if not hud._items.text.contains("7 秒") or not hud._items.text.contains("3 秒"):
			errors.append("concurrent pickup timers not visible")
		hud.update_items(0, 0)
		if hud._items_box.visible:
			errors.append("expired pickup still displayed")
	viewport.queue_free()
	await tree.create_timer(0.25).timeout
	return errors
