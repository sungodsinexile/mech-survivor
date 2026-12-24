class_name RigFrames
extends RefCounted
## What makes each machine look and move like itself. FACTORY VALUES.
## Play with them in the game: Esc -> Visuals -> Racer motion & IK. Saving there writes
## tuning/rig_<machine>.cfg, which wins over the numbers here. RigSettings lists every slider.
## None of this affects handling: that lives in FrameStats and res://tuning/.
##
## pace       how quickly the body chases a pose. Lower = heavier.
## damp       multiplies damping. Lower = more wobble after a landing or a turn.
## sway       how far the body is thrown by braking, bumps and turns.
## stride     size of the skating push.
## move_time  stretches every shove, kick and spin. 1.2 = 20% slower.
## fin_axis   hinge the airbrakes turn on (right side; mirrored for the left).
##
## flame / heel_flame    nozzle radius.   flame_boost  extra metres of flame on full boost.
## flame_square  0 round, 1 box.   soot  dark smoke on boost.   dust  how much it raises.
##
## follow: what the arms and thrusters do on top of the stance. Metres, radians, hertz.
##   arm_hz, arm_damp    how loose the arms are. Low hz = long slow swing. Low damp = whippy.
##   swing, swing_max    metres of swing per m/s2 of push, and the most it can reach.
##   inside, outside     where each hand goes at full steer. +x away from the body, +y up, -z forward.
##                       The chase camera sees x and y. Movement in z alone hardly shows.
##   elbow               which way the elbow points: x out, y up, z back.
##   wrist               how far the claw trails a moving arm.
##   buffet, buffet_hz   shake of the arms at speed.
##   thr_hz, thr_damp    how quickly thrusters find their angle, and how much they overshoot.
##   aim, aim_shunt      yaw at full steer, and at full side thrust.   splay  nozzles apart off boost.
##   kick_tilt, kick_push, kick_arms   the jolt when boost lights (speeds: rad/s, m/s, m/s).
##
## body: the springs and reactions under all of that. The same for all three until you change it,
## because pace, damp and sway already scale them. A machine can have its own "body" block.
##
## stances: hips = offset from the modelled hip centre. fR/fL = ankles, y above the road.
## hR/hL = offset from the modelled wrist, carried by the chest. -z is forward.
## x means "outward" on both sides. engine = nozzle tilt down, fins 0..1 = airbrake.

## The order frames are listed and switched in.
const ORDER: Array[String] = ["light", "medium", "heavy"]

const BODY := {
	# Springs that carry the body from one pose to the next.
	"hips_hz": 3.6, "hips_damp": 0.62, "lean_hz": 3.0, "lean_damp": 0.8, "hand_hz": 3.4, "hand_damp": 0.7,
	"foot_hz": 4.0, "foot_damp": 0.8, "fins_hz": 5.0, "fins_damp": 0.7, "engine_hz": 4.0, "engine_damp": 0.8,
	# Thrown about by acceleration, steering, side thrust and landings.
	"lag": 0.006, "lag_max": 0.28, "lag_hz": 3.0, "lag_damp": 0.7,
	"steer_twist": 0.22, "steer_shift": 0.12, "steer_fins": 0.12, "steer_split": 0.16, "steer_hz": 3.0, "steer_damp": 0.8,
	"shunt_push": 0.45, "shunt_shift": 0.22, "shunt_dip": 0.12, "shunt_roll": 0.18, "shunt_split": 0.2, "shunt_hz": 7.0, "shunt_damp": 0.7,
	"land_sink": 0.32, "land_max": 6.5, "land_hard": 3.0,
	# How level the thrusters stay while the chest leans: 0 stays level, 1 leans with it.
	"level_tilt": 0.22, "level_yaw": 0.6, "level_roll": 0.7,
	# Skating stride.
	"stride_rate": 4.5, "stride_out": 0.28, "stride_fwd": 0.5, "stride_arms": 0.22, "stride_fade": 0.75,
	# Which way joints point (x out, y up, z back) and how the pilot rides.
	"knee": Vector3(0.3, 0.15, -1.0), "pilot_knee": Vector3(0.15, 0.0, -1.0), "pilot_elbow": Vector3(0.5, -0.6, 0.7),
	"pilot_grip": 0.45, "pilot_look": 0.35,
}

const FRAMES := {
	# C, number 13. Tall and springy: big stride, deep crouch, arms swept back.
	"light": {
		"scene": "res://art/frame_c.glb",
		"colors": {"shell": Color(0.86, 0.8, 0.68), "metal": Color(0.56, 0.52, 0.46), "trim": Color(0.42, 0.82, 0.68),
			"suit": Color(0.1, 0.46, 0.58), "stripe": Color(0.93, 0.9, 0.8), "glow": Color(0.4, 1.0, 0.95)},
		"pace": 1.0, "damp": 1.0, "sway": 1.0, "stride": 1.0, "move_time": 1.0,
		"fin_axis": Vector3(0.34, 0.94, 0), "flame": 0.34, "heel_flame": 0.13,
		"flame_boost": 4.6, "flame_square": 0.0, "soot": 0.0, "dust": 0.85,
		# Long light arms: they swing the furthest and rock once before they settle. The one big
		# engine works like a tail.
		"follow": {"arm_hz": 2.3, "arm_damp": 0.62, "swing": 0.0055, "swing_max": 0.32,
			"inside": Vector3(0.0, -0.15, 0.3), "outside": Vector3(0.7, 0.6, 0.15), "elbow": Vector3(0.45, 0.35, 0.9),
			"wrist": 0.11, "buffet": 0.006, "buffet_hz": 4.3,
			"thr_hz": 2.3, "thr_damp": 0.42, "aim": 0.3, "aim_shunt": 0.42, "splay": 0.0,
			"kick_tilt": -2.2, "kick_push": -1.4, "kick_arms": Vector3(0, 0.8, 2.6)},
		"stances": {
			"coast": {"hips": Vector3(0, -0.28, 0.0), "pitch": 0.3, "fR": Vector3(1.0, 0, -0.2), "fL": Vector3(1.0, 0, 0.2), "hR": Vector3(0, 0, 0.05), "hL": Vector3(0, 0, 0.05), "toe": 0.0, "fins": 0.05, "engine": 0.0},
			"skate": {"hips": Vector3(0, -0.48, 0.0), "pitch": 0.62, "fR": Vector3(0.95, 0, -0.5), "fL": Vector3(1.0, 0, 0.55), "hR": Vector3(-0.02, -0.1, 0.45), "hL": Vector3(-0.02, -0.1, 0.45), "toe": 0.0, "fins": 0.0, "engine": 0.0},
			"boost": {"hips": Vector3(0, -0.62, 0.0), "pitch": 0.9, "fR": Vector3(0.82, 0, -0.35), "fL": Vector3(0.82, 0, 0.6), "hR": Vector3(-0.08, -0.15, 0.75), "hL": Vector3(-0.08, -0.15, 0.75), "toe": 0.0, "fins": 0.0, "engine": 0.0},
			"brake": {"hips": Vector3(0, -0.55, 0.3), "pitch": -0.08, "fR": Vector3(1.1, 0, -0.75), "fL": Vector3(1.0, 0, -0.35), "hR": Vector3(0.35, 0.35, -0.05), "hL": Vector3(0.35, 0.35, -0.05), "toe": 0.0, "fins": 1.0, "engine": 0.3},
			"drift": {"hips": Vector3(0, -0.72, 0.1), "pitch": 0.45, "fR": Vector3(1.2, 0, -0.3), "fL": Vector3(1.2, 0, 0.3), "hR": Vector3(0.2, 0.1, 0.1), "hL": Vector3(0.2, 0.1, 0.1), "toe": 0.0, "fins": 0.35, "engine": 0.0},
			"air": {"hips": Vector3(0, -0.15, 0.0), "pitch": 0.75, "fR": Vector3(0.62, 0.95, 0.75), "fL": Vector3(0.62, 0.8, 1.0), "hR": Vector3(-0.1, -0.1, 0.65), "hL": Vector3(-0.1, -0.1, 0.65), "toe": 0.75, "fins": 0.1, "engine": 0.0},
			"jet": {"hips": Vector3(0, 0.0, 0.0), "pitch": 0.2, "fR": Vector3(0.75, 0.25, 0.1), "fL": Vector3(0.75, 0.1, 0.4), "hR": Vector3(0.25, 0.05, 0.25), "hL": Vector3(0.25, 0.05, 0.25), "toe": 0.45, "fins": 0.25, "engine": 0.7},
			"spin": {"hips": Vector3(0, -0.6, 0.0), "pitch": 0.15, "fR": Vector3(1.2, 0, -0.3), "fL": Vector3(1.2, 0, 0.3), "hR": Vector3(0.4, 0.2, 0.0), "hL": Vector3(0.4, 0.2, 0.0), "toe": 0.0, "fins": 0.6, "engine": 0.0},
		},
	},
	# A, number 07. A sprinter: deep staggered crouch, claws spread wide, fast to react.
	"medium": {
		"scene": "res://art/frame_a.glb",
		"colors": {"shell": Color(0.86, 0.2, 0.16), "metal": Color(0.58, 0.53, 0.46), "trim": Color(0.94, 0.88, 0.77),
			"suit": Color(0.92, 0.88, 0.8), "stripe": Color(0.9, 0.22, 0.18), "glow": Color(1.0, 0.88, 0.55)},
		"pace": 1.15, "damp": 0.92, "sway": 1.15, "stride": 1.2, "move_time": 0.9,
		"fin_axis": Vector3(0.29, 0.96, 0), "flame": 0.3, "heel_flame": 0.13,
		"flame_boost": 3.4, "flame_square": 0.0, "soot": 0.0, "dust": 1.0,
		# Arms balance like a sprinter's: inside claw reaches down for the road, outside one goes
		# up and back. Twin engines snap to their angle one after the other.
		"follow": {"arm_hz": 3.0, "arm_damp": 0.55, "swing": 0.004, "swing_max": 0.28,
			"inside": Vector3(0.4, -0.65, -0.2), "outside": Vector3(0.4, 0.85, 0.2), "elbow": Vector3(0.9, 0.25, 0.6),
			"wrist": 0.16, "buffet": 0.02, "buffet_hz": 5.3,
			"thr_hz": 4.6, "thr_damp": 0.5, "aim": 0.2, "aim_shunt": 0.36, "splay": 0.1,
			"kick_tilt": -2.6, "kick_push": -1.2, "kick_arms": Vector3(0, 0.4, 1.6)},
		"stances": {
			"coast": {"hips": Vector3(0, -0.24, 0.0), "pitch": 0.32, "fR": Vector3(1.05, 0, -0.3), "fL": Vector3(1.05, 0, 0.3), "hR": Vector3(0.1, 0.0, 0.0), "hL": Vector3(0.1, 0.0, 0.0), "toe": 0.0, "fins": 0.05, "engine": 0.0},
			"skate": {"hips": Vector3(0, -0.5, -0.05), "pitch": 0.75, "fR": Vector3(1.0, 0, -0.55), "fL": Vector3(1.05, 0, 0.6), "hR": Vector3(0.25, 0.15, 0.3), "hL": Vector3(0.25, 0.15, 0.3), "toe": 0.0, "fins": 0.0, "engine": 0.0},
			"boost": {"hips": Vector3(0, -0.66, -0.05), "pitch": 1.02, "fR": Vector3(0.85, 0, -0.35), "fL": Vector3(0.9, 0, 0.75), "hR": Vector3(0.05, 0.1, 0.8), "hL": Vector3(0.05, 0.1, 0.8), "toe": 0.0, "fins": 0.0, "engine": 0.0},
			"brake": {"hips": Vector3(0, -0.6, 0.35), "pitch": 0.0, "fR": Vector3(1.2, 0, -0.7), "fL": Vector3(1.1, 0, -0.3), "hR": Vector3(0.4, 0.5, -0.25), "hL": Vector3(0.4, 0.5, -0.25), "toe": 0.0, "fins": 1.0, "engine": 0.2},
			"drift": {"hips": Vector3(0, -0.72, 0.05), "pitch": 0.55, "fR": Vector3(1.3, 0, -0.4), "fL": Vector3(1.3, 0, 0.35), "hR": Vector3(0.35, 0.3, 0.1), "hL": Vector3(0.35, 0.3, 0.1), "toe": 0.0, "fins": 0.4, "engine": 0.0},
			"air": {"hips": Vector3(0, -0.1, 0.0), "pitch": 0.9, "fR": Vector3(0.75, 0.8, 0.7), "fL": Vector3(0.75, 0.65, 0.95), "hR": Vector3(0.3, 0.3, 0.45), "hL": Vector3(0.3, 0.3, 0.45), "toe": 0.75, "fins": 0.1, "engine": 0.0},
			"jet": {"hips": Vector3(0, 0.0, 0.0), "pitch": 0.25, "fR": Vector3(0.9, 0.35, -0.05), "fL": Vector3(0.9, 0.1, 0.4), "hR": Vector3(0.35, 0.2, 0.15), "hL": Vector3(0.35, 0.2, 0.15), "toe": 0.45, "fins": 0.3, "engine": 0.55},
			"spin": {"hips": Vector3(0, -0.5, 0.0), "pitch": 0.2, "fR": Vector3(1.25, 0, -0.35), "fL": Vector3(1.25, 0, 0.35), "hR": Vector3(0.5, 0.35, 0.0), "hL": Vector3(0.5, 0.35, 0.0), "toe": 0.0, "fins": 0.6, "engine": 0.0},
		},
	},
	# B, number 44. Low and wide: small stride, shields held forward like a linebacker.
	"heavy": {
		"scene": "res://art/frame_b.glb",
		"colors": {"shell": Color(0.95, 0.66, 0.16), "metal": Color(0.46, 0.43, 0.41), "trim": Color(0.93, 0.87, 0.8),
			"suit": Color(0.27, 0.28, 0.33), "stripe": Color(0.93, 0.87, 0.8), "glow": Color(1.0, 0.6, 0.2)},
		"pace": 0.72, "damp": 1.15, "sway": 0.8, "stride": 0.45, "move_time": 1.2,
		"fin_axis": Vector3(0, 1, 0), "flame": 0.27, "heel_flame": 0.17,
		"flame_boost": 2.3, "flame_square": 1.0, "soot": 1.0, "dust": 1.35,
		# Arms are shields: slow, then they arrive. The outside one comes up and forward to guard.
		# Four square thrusters swing round late and clunk past their angle once.
		"follow": {"arm_hz": 1.5, "arm_damp": 0.72, "swing": 0.005, "swing_max": 0.24,
			"inside": Vector3(0.3, -0.4, 0.05), "outside": Vector3(0.3, 0.9, -0.3), "elbow": Vector3(1.0, -0.25, 0.45),
			"wrist": 0.1, "buffet": 0.012, "buffet_hz": 7.0,
			"thr_hz": 1.9, "thr_damp": 0.5, "aim": 0.26, "aim_shunt": 0.4, "splay": 0.14,
			"kick_tilt": -1.7, "kick_push": -1.6, "kick_arms": Vector3(0, -0.5, 0.9)},
		"stances": {
			"coast": {"hips": Vector3(0, -0.16, 0.0), "pitch": 0.2, "fR": Vector3(1.15, 0, -0.15), "fL": Vector3(1.15, 0, 0.15), "hR": Vector3(0, 0, 0), "hL": Vector3(0, 0, 0), "toe": 0.0, "fins": 0.0, "engine": 0.0},
			"skate": {"hips": Vector3(0, -0.32, 0.0), "pitch": 0.5, "fR": Vector3(1.15, 0, -0.4), "fL": Vector3(1.2, 0, 0.4), "hR": Vector3(-0.05, 0.15, -0.1), "hL": Vector3(-0.05, 0.15, -0.1), "toe": 0.0, "fins": 0.0, "engine": 0.0},
			"boost": {"hips": Vector3(0, -0.45, 0.0), "pitch": 0.78, "fR": Vector3(1.1, 0, -0.35), "fL": Vector3(1.1, 0, 0.5), "hR": Vector3(-0.2, 0.3, -0.1), "hL": Vector3(-0.2, 0.3, -0.1), "toe": 0.0, "fins": 0.0, "engine": 0.0},
			"brake": {"hips": Vector3(0, -0.5, 0.3), "pitch": -0.05, "fR": Vector3(1.3, 0, -0.65), "fL": Vector3(1.3, 0, -0.5), "hR": Vector3(0.1, 0.45, -0.2), "hL": Vector3(0.1, 0.45, -0.2), "toe": 0.0, "fins": 1.0, "engine": -0.5},
			"drift": {"hips": Vector3(0, -0.55, 0.05), "pitch": 0.35, "fR": Vector3(1.4, 0, -0.25), "fL": Vector3(1.4, 0, 0.25), "hR": Vector3(0.1, 0.15, 0.0), "hL": Vector3(0.1, 0.15, 0.0), "toe": 0.0, "fins": 0.3, "engine": 0.0},
			"air": {"hips": Vector3(0, -0.05, 0.0), "pitch": 0.5, "fR": Vector3(0.9, 0.6, 0.45), "fL": Vector3(0.9, 0.5, 0.6), "hR": Vector3(-0.15, 0.1, 0.1), "hL": Vector3(-0.15, 0.1, 0.1), "toe": 0.55, "fins": 0.1, "engine": 0.15},
			"jet": {"hips": Vector3(0, 0.05, 0.0), "pitch": 0.12, "fR": Vector3(1.0, 0.2, 0.1), "fL": Vector3(1.0, 0.1, 0.25), "hR": Vector3(0.15, 0.1, 0.1), "hL": Vector3(0.15, 0.1, 0.1), "toe": 0.3, "fins": 0.2, "engine": 1.1},
			"spin": {"hips": Vector3(0, -0.45, 0.0), "pitch": 0.1, "fR": Vector3(1.35, 0, -0.25), "fL": Vector3(1.35, 0, 0.25), "hR": Vector3(0.3, 0.2, 0.0), "hL": Vector3(0.3, 0.2, 0.0), "toe": 0.0, "fins": 0.6, "engine": 0.0},
		},
	},
}


static var _live := {}


## The numbers in use, shared by every racer of this kind, so an edit shows on all of them.
static func of(id: String) -> Dictionary:
	if not FRAMES.has(id):
		id = "light"
	if not _live.has(id):
		_live[id] = factory(id)
	return _live[id]


## A fresh copy of the numbers in this file.
static func factory(id: String) -> Dictionary:
	var d: Dictionary = FRAMES[id].duplicate(true)
	d["body"] = BODY.merged(d.get("body", {}), true)
	return d


## The frame after (or before) this one, wrapping round.
static func next(id: String, step := 1) -> String:
	return ORDER[posmod(ORDER.find(id) + step, ORDER.size())]
