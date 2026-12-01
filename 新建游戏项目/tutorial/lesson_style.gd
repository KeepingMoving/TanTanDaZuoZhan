extends Resource
## 只影响实战提示的阅读时间、手势及场边瓷牌。

const BADGES := {
	&"basic": preload("res://tutorial/hit_star.webp"),
	&"drum": preload("res://tutorial/drum_seal.webp"),
	&"paint": preload("res://tutorial/paint_seal.webp"),
	&"escape": preload("res://tutorial/escape_seal.webp")
}

@export_group("教学节奏")
@export_range(1.5, 14.0, 0.1) var help_delay := 5.0
@export_range(1.5, 5.0, 0.1) var minimum_rule_seconds := 2.5
@export_range(5.0, 12.0, 0.1) var rule_seconds := 6.5
@export_range(2.0, 8.0, 0.1) var victory_seconds := 3.5
@export_group("场内光效")
@export var accent := Color("#42e0bf")
@export var drum_glow := Color("#ffb256")
@export var paint_glow := Color("#fc81c9")
@export var escape_glow := Color("#50e4f0")
@export var glint := Color("#fff8d7")
@export var gold := Color("#ffc454")
@export var contour := Color("#194557")
@export_range(0.9, 3.5, 0.05) var pulse_period := 1.65
@export_range(1.0, 6.0, 0.25) var path_width := 3.0
@export_range(4, 14, 1) var burst_count := 10
@export_range(14, 62, 1) var target_halo := 43.0
@export_group("手势")
@export_range(30, 85, 1) var hand_size := 55.0
@export_range(35, 92, 1) var demonstration_pull := 68.0
@export_range(1.3, 3.5, 0.05) var gesture_period := 2.12
@export_group("场边提示")
@export var lettering := Color("#503523")
@export_range(16, 28, 1) var hint_size := 21

func glow_for(mode: StringName) -> Color:
	match mode:
		&"drum": return drum_glow
		&"paint": return paint_glow
		&"escape": return escape_glow
		_: return accent

static func badge_for(mode: StringName) -> Texture2D:
	return BADGES.get(mode, BADGES[&"basic"])
