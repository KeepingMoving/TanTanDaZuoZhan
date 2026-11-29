extends RefCounted
## One participant's authoritative physical state in the offline court.

const View := preload("res://ball/milk_ball.gd")

var seat: int
var active := true
var exited := false
var protection := 0.0
var center: Vector2
var velocity := Vector2.ZERO
var radius: float
var grow_left := 0.0
var speed_left := 0.0
var touching := PackedByteArray()
var view := View.new()


func reset(id: int, spawn: Vector2, base_radius: float, drum_count: int) -> void:
	seat = id
	active = true
	exited = false
	protection = 0.0
	center = spawn
	velocity = Vector2.ZERO
	radius = base_radius
	grow_left = 0.0
	speed_left = 0.0
	touching.resize(drum_count)
	touching.fill(0)
	view.seat = id
	view.identity_color = Color.TRANSPARENT
	view.show()
	view.reset(spawn, radius)
