class_name CanyonPath
extends RefCounted
## The canyon's centreline maths, mirrored from tools/build_canyon.gd (keep them in
## step: tests/kit_probe.gd checks this against the wall boxes in canyon.tscn).

const LENGTH := 4000.0
const SEG := 40.0
const WALL_H := 130.0
const WALL_T := 60.0
const NODES := [[800.0, 1100.0], [2350.0, 2650.0], [3350.0, 3650.0]]
const BRANCH := [1500.0, 1900.0]
const MESA_W := 64.0
const NODE_W := 240.0
const BRANCH_W := 190.0
const RAMP := 200.0

static var pts := {}


static func yaw_at(s: float) -> float:
	return 0.32 * sin(s / 520.0) + 0.18 * sin(s / 210.0 + 1.3)


static func _ensure() -> void:
	if not pts.is_empty():
		return
	var p := Vector3.ZERO
	var s := -80.0
	while s <= LENGTH + 120.0:
		pts[s] = [p, yaw_at(s)]
		var y := yaw_at(s + SEG * 0.5)
		p += Vector3(-sin(y), 0.0, -cos(y)) * SEG
		s += SEG


static func frame(s: float) -> Array:
	_ensure()
	var s0 := floorf(s / SEG) * SEG
	s0 = clampf(s0, -80.0, LENGTH + 80.0)
	var a: Array = pts[s0]
	var b: Array = pts.get(s0 + SEG, a)
	var t := clampf((s - s0) / SEG, 0.0, 1.0)
	return [(a[0] as Vector3).lerp(b[0], t), lerp_angle(a[1], b[1], t)]


static func fwd(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


static func right(yaw: float) -> Vector3:
	return fwd(yaw).cross(Vector3.UP).normalized()


static func _ramp_in(s: float, a: float, b: float) -> float:
	if s < a - RAMP or s > b + RAMP:
		return 0.0
	if s < a:
		return smoothstep(a - RAMP, a, s)
	if s > b:
		return 1.0 - smoothstep(b, b + RAMP, s)
	return 1.0


static func width(s: float) -> float:
	var w := 72.0 + 8.0 * sin(s / 300.0)
	for n in NODES:
		w = lerpf(w, NODE_W, _ramp_in(s, n[0], n[1]))
	w = lerpf(w, BRANCH_W, _ramp_in(s, BRANCH[0], BRANCH[1]))
	if s < 160.0:
		w = 90.0
	return w


static func in_node(s: float, margin := 60.0) -> bool:
	for n in NODES:
		if s > n[0] - margin and s < n[1] + margin:
			return true
	return false


static func in_branch(s: float, margin := -10.0) -> bool:
	return s > BRANCH[0] - margin and s < BRANCH[1] + margin


static func world(s: float, u: float, v: float) -> Vector3:
	var f := frame(s)
	return (f[0] as Vector3) + right(f[1]) * u + Vector3.UP * v


## Nearest (s, u) on the canyon for a point (coarse then fine search).
static func project(p: Vector3) -> Vector2:
	var best := 0.0
	var bd := INF
	var s := -80.0
	while s <= LENGTH + 80.0:
		var d := world(s, 0, 0).distance_squared_to(Vector3(p.x, 0, p.z))
		if d < bd:
			bd = d
			best = s
		s += 20.0
	var fine := best
	s = best - 20.0
	while s <= best + 20.0:
		var d := world(s, 0, 0).distance_squared_to(Vector3(p.x, 0, p.z))
		if d < bd:
			bd = d
			fine = s
		s += 1.0
	var f := frame(fine)
	return Vector2(fine, (Vector3(p.x, 0, p.z) - (f[0] as Vector3)).dot(right(f[1])))
