extends Resource
## 只影响练习节奏与提示，不改变正式对局数值。

@export_group("教学节奏")
@export_range(1.5, 14.0, 0.1) var help_delay := 5.0
@export_range(0.7, 3.0, 0.05) var retry_seconds := 1.50
@export_range(0.6, 2.5, 0.05) var celebration_seconds := 1.20
@export_group("视觉指引")
@export var lettering := Color("#164d48")
@export_range(30, 60, 1) var heading_size := 46
@export_range(14, 28, 1) var hint_size := 22
@export var accent := Color("#287f73")
@export var glint := Color("#fff4cb")
@export var gold := Color("#edb956")
@export_range(30, 70, 1) var hand_size := 44.0
@export_range(35, 92, 1) var demonstration_pull := 68.0
@export_range(1.3, 3.5, 0.05) var gesture_period := 2.12
@export_range(14, 62, 1) var target_halo := 43.0
