class_name RigMoves
extends RefCounted
## Shoves, kicks and spins, layered ON TOP of whatever the racer is already doing.
##
## A move never replaces the pose and never touches velocity. It borrows a hand or a foot,
## sends it at a point, and gives it back. The rest of the body keeps skating underneath.
## The aim point is re-read every tick, so the limb tracks a rival who is also moving.
##
## Add a move: add its timings to MOVES and a branch in apply(). Nothing else.

signal struck(move: String, side: String, world_point: Vector3)

## Seconds: wind-up, strike, hold, give the limb back.
const MOVES := {
	"shove": [0.08, 0.07, 0.07, 0.24],
	"blade": [0.07, 0.09, 0.07, 0.24],
	"kick": [0.12, 0.08, 0.06, 0.28],
	"spin": [0.10, 0.34, 0.02, 0.24],
}

var current := ""
var side := "R"
var aim_at: Node3D = null     ## a rival, or null to strike straight out sideways
var t := 0.0
var time_scale := 1.0        ## from RigFrames: heavier machines take longer
var fade := 1.0
var _cancelled := false
var _hit_sent := false


func strike_delay(move: String) -> float:
	return (float(MOVES[move][0]) + float(MOVES[move][1])) * time_scale


func start(move: String, to_side: String, target: Node3D = null) -> bool:
	if current != "" or not MOVES.has(move):
		return false
	current = move
	side = to_side
	aim_at = target
	t = 0.0
	fade = 1.0
	_cancelled = false
	_hit_sent = false
	return true


## Crashed, respawned, landed badly: hand the limb back quickly without a snap.
func cancel() -> void:
	_cancelled = true


func reset() -> void:
	current = ""
	aim_at = null


func apply(tg: RigTargets, rig: RacerModel, dt: float) -> void:
	if current == "":
		return
	t += dt / time_scale
	if _cancelled:
		fade = maxf(0.0, fade - dt / 0.12)
	var m: Array = MOVES[current]
	var strike_end: float = m[0] + m[1]
	var total: float = strike_end + m[2] + m[3]
	if t >= total or fade <= 0.0:
		reset()
		return
	# w: how much of the limb the move owns. s: 0 wound up, 1 fully extended.
	var w := smoothstep(0.0, m[0], t) * (1.0 - smoothstep(strike_end + m[2], total, t)) * fade
	var s := clampf((t - m[0]) / m[1], 0.0, 1.0)
	s = 1.0 - (1.0 - s) * (1.0 - s)
	var sx := 1.0 if side == "R" else -1.0
	var other := "L" if side == "R" else "R"

	match current:
		"shove":
			var shoulder := rig.shoulder_now(side)
			var aim := _aim(rig, shoulder, Vector3(sx * 1.6, -0.45, -0.25), 2.7, rig.arm_reach)
			tg.hips.x += sx * 0.26 * s * w                 # drive from the legs
			tg.hips.y -= 0.12 * w
			tg.roll += sx * 0.22 * s * w
			tg.twist -= sx * lerpf(-0.25, 0.4, s) * w      # wind the shoulder back, then through
			tg.foot[other].x -= sx * 0.22 * w              # brace
			tg.hand[side] = tg.hand[side].lerp((shoulder + Vector3(sx * 0.35, -0.55, 0.15)).lerp(aim, s), w)
			tg.hand[other] = tg.hand[other].lerp(tg.hand[other] + Vector3(0, 0.1, 0.35), s * w)
		"blade":
			# Deploy the forward weapon without twisting the whole frame off its line.
			var shoulder := rig.shoulder_now(side)
			var aim := _aim(rig, shoulder, Vector3(sx * 0.6, -0.25, -2.0), 2.2, rig.arm_reach)
			tg.twist -= sx * lerpf(-0.22, 0.35, s) * w
			tg.hand[side] = tg.hand[side].lerp((shoulder + Vector3(sx * 0.65, -0.3, 0.15)).lerp(aim, s), w)
		"kick":
			var hip := rig.hip_now(side)
			var aim := _aim(rig, hip, Vector3(sx * 1.9, -0.75, -0.3), 1.9, rig.leg_reach)
			var grounded: float = tg.planted[other]
			tg.hips += Vector3(-sx * 0.2, 0.0, 0.0) * w * grounded
			tg.roll -= sx * 0.32 * s * w                   # lean away to balance
			tg.foot[other].x = lerpf(tg.foot[other].x, -sx * 0.3, w * grounded)
			tg.foot[side] = tg.foot[side].lerp((hip + Vector3(sx * 0.45, -0.95, -0.45)).lerp(aim, s), w)
			tg.planted[side] = lerpf(tg.planted[side], 0.0, w)
			tg.toe[side] = lerpf(tg.toe[side], -0.2, w)
			tg.sole[side] = 1.15 * s * w
			tg.hand[side] += Vector3(sx * 0.15, 0.5, 0.25) * w   # lift the arm clear of the thigh
			tg.hand[other] += Vector3(-sx * 0.3, 0.25, -0.3) * s * w
		"spin":
			# Momentum carries on down the road; only the body turns over it.
			var turn := smoothstep(0.0, 1.0, clampf(t / (strike_end + m[2] + 0.06), 0.0, 1.0))
			tg.yaw -= sx * TAU * turn * (fade if _cancelled else 1.0)
			var out := smoothstep(0.0, m[0], t) * (1.0 - smoothstep(strike_end, total, t)) * fade
			tg.hips.y -= 0.15 * out
			tg.pitch = lerpf(tg.pitch, 0.25, out)
			tg.foot[other] = tg.foot[other].lerp(Vector3(-sx * 0.2, tg.foot[other].y, 0.0), out)
			tg.foot[side] = tg.foot[side].lerp(Vector3(sx * rig.leg_reach * 0.86, 1.2, -0.1), out)
			tg.planted[side] = lerpf(tg.planted[side], 0.0, out)
			tg.sole[side] = 0.8 * out
			for h: String in ["L", "R"]:
				var hx := 1.0 if h == "R" else -1.0
				tg.hand[h] = tg.hand[h].lerp(rig.shoulder_now(h) + Vector3(hx * 1.15, -0.5, 0.1), out)

	if not _hit_sent and not _cancelled and t >= strike_end - 0.001:
		_hit_sent = true
		var local: Vector3 = tg.hand[side] if current in ["shove", "blade"] else tg.foot[side]
		struck.emit(current, side, rig.global_transform * local)


## Strike point in the racer's space: at the rival if there is one, never further than the
## limb can reach, never on the wrong side of the body, never through a wall.
func _aim(rig: RacerModel, joint: Vector3, default_offset: Vector3, target_height: float, reach: float) -> Vector3:
	var sx := 1.0 if side == "R" else -1.0
	var off := default_offset
	if aim_at != null and is_instance_valid(aim_at):
		var world := aim_at.global_position + rig.global_basis.y.normalized() * target_height
		off = rig.global_transform.affine_inverse() * world - joint
		off.x = sx * maxf(sx * off.x, 0.5)
	off = off.limit_length(reach * 0.97)
	return rig.stop_at_wall(joint, joint + off)
