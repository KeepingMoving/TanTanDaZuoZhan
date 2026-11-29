@tool
extends RefCounted
## Workshop sources are independent of store inventory. Published recipes are snapshots.
const Recipe := preload("res://vfx/effect_recipe.gd")

const DIRECTORY := "res://vfx/library/"
const TRAILS := ["dash_wake", "fireball_wake", "sakura_drift", "music_staff",
		"frost_lace", "soap_rings", "thunder_dash", "orbit_stars", "cloud_puffs"]
const IMPACTS := ["combo_ring", "hit_sparks", "sonic_pop", "blossom_spin",
		"ice_crown", "lightning_fan", "encore", "phoenix_flare", "solar_bloom"]

## The exporter and editor use the same manifest. An unfinished import only affects its entry.
static func paths(trigger: int) -> PackedStringArray:
	var result := PackedStringArray()
	for filename: String in (TRAILS if trigger == Recipe.Trigger.TRAIL else IMPACTS):
		result.append(DIRECTORY.path_join(filename + ".tres"))
	return result

static func templates(trigger: int, unavailable := PackedStringArray()) -> Array[Recipe]:
	return load_paths(trigger, paths(trigger), unavailable)

static func load_paths(trigger: int, candidates: PackedStringArray, unavailable: PackedStringArray) -> Array[Recipe]:
	var result: Array[Recipe] = []
	for path in candidates:
		var sample: Recipe
		if ResourceLoader.exists(path):
			sample = ResourceLoader.load(path) as Recipe
		if sample and sample.trigger == trigger:
			result.append(sample)
		else:
			unavailable.append(path)
	return result
