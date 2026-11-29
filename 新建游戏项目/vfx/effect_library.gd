@tool
extends RefCounted
## Workshop sources are independent of store inventory. Published recipes are snapshots.
const Recipe := preload("res://vfx/effect_recipe.gd")

const TRAILS: Array[Recipe] = [
	preload("res://vfx/library/dash_wake.tres"),
	preload("res://vfx/library/fireball_wake.tres"),
	preload("res://vfx/library/sakura_drift.tres"),
	preload("res://vfx/library/music_staff.tres"),
	preload("res://vfx/library/frost_lace.tres"),
	preload("res://vfx/library/soap_rings.tres"),
	preload("res://vfx/library/thunder_dash.tres"),
	preload("res://vfx/library/orbit_stars.tres"),
	preload("res://vfx/library/cloud_puffs.tres"),
]

const IMPACTS: Array[Recipe] = [
	preload("res://vfx/library/combo_ring.tres"),
	preload("res://vfx/library/hit_sparks.tres"),
	preload("res://vfx/library/sonic_pop.tres"),
	preload("res://vfx/library/blossom_spin.tres"),
	preload("res://vfx/library/ice_crown.tres"),
	preload("res://vfx/library/lightning_fan.tres"),
	preload("res://vfx/library/encore.tres"),
	preload("res://vfx/library/phoenix_flare.tres"),
	preload("res://vfx/library/solar_bloom.tres"),
]

static func templates(trigger: int) -> Array[Recipe]:
	return TRAILS if trigger == Recipe.Trigger.TRAIL else IMPACTS
