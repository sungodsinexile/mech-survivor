class_name LimbIK
extends RefCounted
## The only IK in the rig: two straight segments that must reach a point.
## Everything is a plain Vector3. No Skeleton3D, no bones, no pole nodes.


## Where the knee (or elbow) goes. `pole` is the DIRECTION the joint should point.
## Returns [joint, end]. `end` is `target` unless the target was out of reach.
static func solve(root: Vector3, target: Vector3, pole: Vector3, a: float, b: float) -> Array[Vector3]:
	var d := target - root
	var dist := clampf(d.length(), absf(a - b) + 0.03, (a + b) * 0.998)
	var dir := d.normalized() if d.length() > 0.001 else Vector3.DOWN
	var along := (a * a - b * b + dist * dist) / (2.0 * dist)
	var out := sqrt(maxf(a * a - along * along, 0.0))
	return [root + dir * along + _perp(dir, pole) * out, root + dir * dist]


## Rotation that carries a segment from how it was modelled to where it is now, keeping
## the hinge axis square to the limb so knees never roll.
static func turn(rest_seg: Vector3, rest_axis: Vector3, seg: Vector3, axis: Vector3) -> Basis:
	return _frame(seg, axis) * _frame(rest_seg, rest_axis).transposed()


## Hinge axis of a limb: at right angles to the limb and to its pole.
static func hinge(root: Vector3, end: Vector3, pole: Vector3) -> Vector3:
	var dir := (end - root).normalized()
	return dir.cross(_perp(dir, pole)).normalized()


## Shortest turn from one direction to another, then stretch along it (pistons, coils).
static func stretch(rest: Vector3, now: Vector3, scale_len: bool) -> Basis:
	var r := rest.normalized()
	var b := Basis(Quaternion(r, now.normalized()))
	if not scale_len:
		return b
	var k := now.length() / rest.length() - 1.0
	return b * Basis(Vector3.RIGHT + r * r.x * k, Vector3.UP + r * r.y * k, Vector3.BACK + r * r.z * k)


static func _perp(dir: Vector3, pole: Vector3) -> Vector3:
	var p := pole - dir * pole.dot(dir)
	if p.length() < 0.02:
		p = Vector3.UP - dir * dir.y
		if p.length() < 0.02:
			p = Vector3.FORWARD
	return p.normalized()


static func _frame(seg: Vector3, axis: Vector3) -> Basis:
	var y := seg.normalized()
	var x := (axis - y * axis.dot(y)).normalized()
	return Basis(x, y, x.cross(y))


## A solved limb in root-relative coordinates. Reuse only within a small absolute
## tolerance of the last SOLVED inputs, never the previous tick (no creeping error).
## Rotations remain rigid; sockets and dependent linkages are evaluated every tick.
class Pose:
	var offset := Vector3.ZERO
	var pole := Vector3.ZERO
	var joint := Vector3.ZERO
	var end := Vector3.ZERO
	var upper := Basis.IDENTITY
	var lower := Basis.IDENTITY
	var valid := false

	func matches(target: Vector3, direction: Vector3) -> bool:
		return valid and target.distance_squared_to(offset) <= 0.000004 and direction.distance_squared_to(pole) <= 0.000004

	func update(target: Vector3, direction: Vector3, a: float, b: float, upper_rest: Basis, lower_rest: Basis) -> void:
		offset = target
		pole = direction
		var length := target.length()
		var dist := clampf(length, absf(a - b) + 0.03, (a + b) * 0.998)
		var dir := target / length if length > 0.001 else Vector3.DOWN
		var bend := LimbIK._perp(dir, direction)
		var along := (a * a - b * b + dist * dist) / (2.0 * dist)
		var out := sqrt(maxf(a * a - along * along, 0.0))
		joint = dir * along + bend * out
		end = dir * dist
		# One shared hinge axis, not three independent frame constructions.
		# The segments are already in its plane and have known lengths.
		var axis := dir.cross(bend).normalized()
		var u := joint.normalized()
		var l := (end - joint).normalized()
		upper = Basis(axis, u, axis.cross(u)) * upper_rest
		lower = Basis(axis, l, axis.cross(l)) * lower_rest
		# At singularities the pole fallback may jump sides. Do not cache those.
		valid = length > 0.01 and (direction - dir * direction.dot(dir)).length_squared() > 0.0225
