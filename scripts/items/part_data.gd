class_name PartData
extends Resource
## An internal part. `mods` maps MechTuning property names to multipliers.
## FRAME parts are the legs; leg_type changes how the mech jumps and looks.

@export var slot := "BOOSTER"   # BOOSTER, GENERATOR, FRAME (legs)
@export var display_name := ""
@export var quality := 1
@export var archetype := ""
@export var weight := 8.0
@export var mods := {}
## "biped" or "reverse" (reverse-joint: hold jump on the ground to crouch, release to leap).
@export var leg_type := "biped"


func stat_rows() -> Array:
	var rows := []
	for k in mods:
		var m: float = mods[k]
		var lower_better: bool = k in Loot.LOWER_IS_BETTER
		rows.append([Loot.PROP_LABELS.get(k, k), m, lower_better, "mult"])
	rows.append(["Weight", weight, true, "%.1f"])
	return rows
