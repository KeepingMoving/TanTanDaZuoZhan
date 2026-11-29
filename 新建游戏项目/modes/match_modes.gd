extends RefCounted
## Insertion order is the menu order. The fixed-drum court supplies its own scoring and view.
const ENTRIES := {
	"drum": {"title": "鼓点狂想", "rules": null, "view": null},
	"paint": {"title": "彩墨漫游", "rules": preload("res://modes/paint/paint_mode.gd"),
			"view": preload("res://modes/paint/paint_view.gd")},
	"escape": {"title": "云圈突围", "rules": preload("res://modes/escape/escape_mode.gd"),
			"view": preload("res://modes/escape/escape_ring_view.gd")}
}

static func valid(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING and ENTRIES.has(value)

static func title(id: String) -> String:
	return ENTRIES[id].title

static func make_rules(id: String, tuning: Resource, seats: int) -> RefCounted:
	var script: Script = ENTRIES[id].rules
	return script.new(tuning, seats) if script != null else null

static func make_view(id: String) -> Node2D:
	var script: Script = ENTRIES[id].view
	return script.new() if script != null else null
