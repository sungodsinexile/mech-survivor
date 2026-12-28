extends "res://tests/probe_base.gd"
const Intent := preload("res://scripts/race/momentum_propulsion_intent.gd")

func _run() -> void:
	# Isolated decision checks; no altered resources or physics.
	var up := Vector2.UP
	var zero := Vector2.ZERO
	var lateral := Vector2.RIGHT
	check("fresh gesture needs useful speed room",Intent.forward_intent(up,false,zero,true,"attack",136.0,140.0,140.0,0.0,0.0,14.0)==zero)
	check("fresh gesture can spend for meaningful acceleration",Intent.forward_intent(up,false,zero,true,"attack",100.0,140.0,140.0,0.0,0.0,14.0)==up)
	check("continuous forward near ceiling avoids rearming",Intent.forward_intent(zero,true,up,true,"attack",140.0,140.0,140.0,0.0,0.0,14.0)==up)
	check("no hold across corner speed restriction",Intent.forward_intent(zero,true,up,true,"attack",110.0,110.0,140.0,0.0,0.0,14.0)==zero)
	check("no new hold in recovery",Intent.forward_intent(zero,true,up,true,"recovery brake",136.0,140.0,140.0,0.0,0.0,14.0)==zero)
	check("no hold without resource authorization",Intent.forward_intent(up,true,up,false,"attack",140.0,140.0,140.0,0.0,0.0,14.0)==zero)
	check("lateral active correction untouched",Intent.forward_intent(lateral,true,up,true,"attack",140.0,140.0,140.0,0.0,0.0,14.0)==lateral)
	check("switch from held lateral does not need re-ignition room",Intent.forward_intent(up,true,lateral,true,"attack",136.0,140.0,140.0,0.0,0.0,14.0)==up)
	get_tree().quit(1 if fails else 0)
