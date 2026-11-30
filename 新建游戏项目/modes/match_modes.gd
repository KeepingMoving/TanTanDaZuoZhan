extends RefCounted
## Insertion order is the menu order. The fixed-drum court supplies its own scoring and view.
const ENTRIES := {
	"drum": {"title": "鼓点狂想", "rules": null, "view": null},
	"paint": {"title": "彩墨漫游", "rules": preload("res://modes/paint/paint_mode.gd"),
			"view": preload("res://modes/paint/paint_view.gd")},
	"escape": {"title": "云圈突围", "rules": preload("res://modes/escape/escape_mode.gd"),
			"view": preload("res://modes/escape/escape_ring_view.gd")}
}
## Array positions are the map IDs carried by the server. Index zero is the original court.
const MAPS := {
	"drum": ["音乐盒", "金枫鼓庭", "青瓷乐坊", "星盘奏鸣", "樱瓣心鼓", "琥珀蜂巢"],
	"paint": ["水彩工坊", "碧荷印坊", "珊瑚画室", "星砂调色盘", "纸鸢花信", "六棱琉璃"],
	"escape": ["青瓷云台", "晨曦气港", "极光冰庭", "流星瞭望台", "玫瑰云岛", "风晶要塞"]
}

static func choose_map(mode: String, seed_value: int, selection := -1) -> int:
	var count: int = MAPS[mode].size()
	return selection if selection >= 0 and selection < count else posmod(seed_value, count)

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
