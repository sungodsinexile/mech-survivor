class_name CanyonPath
extends RefCounted
## The canyon's centreline maths, mirrored from tools/build_canyon.gd (keep them in
## step: tests/kit_probe.gd checks this against the wall boxes in canyon.tscn).

## Level shapes. "canyon" is the original demo (baked in canyon.tscn); "trench"
## is the Cutter's level: three times longer, wider and taller, a bored tunnel at
## the start, two drilling walls, the storehouse at the end.
const PROFILES := {
	"canyon": {"length": 4000.0, "wall_h": 130.0, "base_w": 72.0, "w_amp": 8.0, "start_w": 90.0,
		"nodes": [[800.0, 1100.0], [2350.0, 2650.0], [3350.0, 3650.0]], "node_w": 240.0,
		"branch": [1500.0, 1900.0], "branch_w": 190.0, "mesa_w": 64.0, "tunnel": [], "tunnel_w": 0.0, "tunnel_h": 0.0, "drill_walls": []},
	"trench": {"length": 9900.0, "wall_h": 200.0, "base_w": 130.0, "w_amp": 14.0, "start_w": 96.0,
		"nodes": [[700.0, 1000.0], [5000.0, 5300.0]], "node_w": 330.0,
		"branch": [], "branch_w": 0.0, "mesa_w": 0.0, "tunnel": [60.0, 520.0], "tunnel_w": 96.0, "tunnel_h": 76.0,
		"drill_walls": [1000.0, 5300.0]},
}
const SEG := 40.0
const WALL_T := 60.0
const RAMP := 200.0
## The bore a drill wall leaves: half-width and height.
const BORE_HW := 34.0
const BORE_H := 80.0
const DRILL_T := 60.0

static var profile := "canyon"
static var LENGTH := 4000.0
static var WALL_H := 130.0
static var NODES: Array = [[800.0, 1100.0], [2350.0, 2650.0], [3350.0, 3650.0]]
static var BRANCH: Array = [1500.0, 1900.0]
static var MESA_W := 64.0
static var NODE_W := 240.0
static var BRANCH_W := 190.0
static var BASE_W := 72.0
static var W_AMP := 8.0
static var START_W := 90.0
static var TUNNEL: Array = []
static var TUNNEL_W := 0.0
static var TUNNEL_H := 0.0
static var DRILL_WALLS: Array = []

static var pts := {}


static func use(name: String) -> void:
	var P: Dictionary = PROFILES[name]
	profile = name
	LENGTH = P["length"]
	WALL_H = P["wall_h"]
	NODES = P["nodes"]
	BRANCH = P["branch"]
	MESA_W = P["mesa_w"]
	NODE_W = P["node_w"]
	BRANCH_W = P["branch_w"]
	BASE_W = P["base_w"]
	W_AMP = P["w_amp"]
	START_W = P["start_w"]
	TUNNEL = P["tunnel"]
	TUNNEL_W = P["tunnel_w"]
	TUNNEL_H = P["tunnel_h"]
	DRILL_WALLS = P["drill_walls"]
	pts = {}


static func in_tunnel(s: float) -> bool:
	return TUNNEL.size() == 2 and s > TUNNEL[0] and s < TUNNEL[1]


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
	var w := BASE_W + W_AMP * sin(s / 300.0)
	for n in NODES:
		w = lerpf(w, NODE_W, _ramp_in(s, n[0], n[1]))
	if BRANCH.size() == 2:
		w = lerpf(w, BRANCH_W, _ramp_in(s, BRANCH[0], BRANCH[1]))
	if TUNNEL.size() == 2:
		# the bored approach: narrow, then opening out into the trench
		w = lerpf(w, TUNNEL_W, 1.0 - smoothstep(TUNNEL[1], TUNNEL[1] + 120.0, s))
	if s < 160.0:
		w = START_W
	return w


static func in_node(s: float, margin := 60.0) -> bool:
	for n in NODES:
		if s > n[0] - margin and s < n[1] + margin:
			return true
	return false


static func in_branch(s: float, margin := -10.0) -> bool:
	return BRANCH.size() == 2 and s > BRANCH[0] - margin and s < BRANCH[1] + margin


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
