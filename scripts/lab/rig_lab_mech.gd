extends Node3D
## A pretend racer: just the values RacerModel reads, so poses can be tried standing still.
var velocity := Vector3.ZERO
var grounded := true
var jetting := false
var boosting := false
var drifting := false
var is_rival := true
var throttle_in := 0.0
var brake_in := 0.0
var steer_in := 0.0
var spin_t := 0.0
var slip := 0.0
var side_direction := Vector3.ZERO


func set_state(n: String) -> void:
	grounded = n not in ["air", "jet"]
	jetting = n == "jet"
	boosting = n == "boost"
	drifting = n == "drift"
	throttle_in = 1.0 if n in ["skate", "boost", "drift"] else 0.0
	brake_in = 1.0 if n == "brake" else 0.0
