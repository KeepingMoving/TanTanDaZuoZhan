@tool
extends Resource
const EffectRecipe := preload("res://vfx/effect_recipe.gd")

@export var id := ""
@export_enum("skin", "trail", "impact") var slot: String = "skin"
@export var label := ""
@export var starter := false
@export var listed := true
@export_storage var revision := 0
@export_range(0, 1000000) var price := 0
@export var portrait: Texture2D
@export var preview_color := Color("#c5e6d7")
@export_group("球体动效")
@export_range(0.5, 2.0) var squash_multiplier := 1.0
@export_range(0, 0.5) var rolling_tilt := 0.0
@export_group("拖尾与碰撞特效")
@export var vfx: EffectRecipe
