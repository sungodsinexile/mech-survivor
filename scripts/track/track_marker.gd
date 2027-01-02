@tool
class_name TrackMarker
extends Marker3D
## By default, markers snap to the nearest road cross-section when generated.
## On a circuit, "Start / finish" is both lines. An A to B race starts there and ends at "Finish".
@export_enum("Start / finish", "Checkpoint + reset", "Section start", "Section end", "Finish (A to B)") var kind := 1

@export_group("World checkpoint")
## Checkpoints only, with world boundaries. Place the marker at the base of the opening.
## The nearest guide sample still sets race order and the default forward direction.
@export var custom_gate := false
@export_range(1,2000,1) var gate_width := 80.0
@export_range(1,1000,1) var gate_above := 40.0
@export_range(0,1000,1) var gate_below := 5.0
## Turn relative to the direction of the guide, in degrees.
@export_range(-89,89,1) var gate_yaw := 0.0
## On open ground only. Preferred fallback offset from the guide, positive to the right.
## Racers still prefer recent safe poses and seek clear floor around this offset.
@export_range(-500,500,1) var restart_side := 0.0

func gate_settings() -> Array:
	return [gate_width,gate_above,gate_below,gate_yaw,restart_side] if kind==1 and custom_gate else []
