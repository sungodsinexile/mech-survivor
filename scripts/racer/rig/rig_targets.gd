class_name RigTargets
extends RefCounted
## Everything the rig needs to know for one frame. Code writes these; the IK does the rest.
## Space: the racer's own. +X right, +Y away from the road, -Z forward, origin on the road.
## Because it is the racer's own space, a pose written here already works on banks, slopes,
## jumps and at any speed.

var hips := Vector3.ZERO                              ## hip centre
var pitch := 0.0                                      ## lean forward (radians)
var roll := 0.0                                       ## lean right
var twist := 0.0                                      ## chest turns right, hips turn half as much
var yaw := 0.0                                        ## whole machine turns, travel direction doesn't
var foot := {"L": Vector3.ZERO, "R": Vector3.ZERO}    ## ankles
var hand := {"L": Vector3.ZERO, "R": Vector3.ZERO}    ## machine wrists
var planted := {"L": 1.0, "R": 1.0}                   ## 1 = follows the road, 0 = free
var toe := {"L": 0.0, "R": 0.0}                       ## toe-down angle when the foot is free
var sole := {"L": 0.0, "R": 0.0}                      ## turns the sole outward (radians), for kicks
var fins := 0.0                                       ## 0 streamlined, 1 airbrake
var engine := 0.0                                     ## nozzle tilt down (radians)
var split := 0.0                                      ## left and right thrusters tilt apart, + in a right turn
var wrist := {"L": Vector3.ZERO, "R": Vector3.ZERO}   ## claw trailing behind the arm (radians)
var thruster := {"L": Vector3.ZERO, "R": Vector3.ZERO} ## x tilt, y yaw (radians), z slide along the mount (metres)
