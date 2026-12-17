extends SceneTree
## Generates res://scenes/canyon.tscn: a long, linear, branching canyon built for
## speed. Run:  godot --headless --script res://tools/build_canyon.gd
## Re-running OVERWRITES canyon.tscn (same SEED = same canyon).
##
## The canyon follows a meandering centerline for LENGTH meters (forward = away
## from the start). Steep walls, no way over the top (invisible ceiling at the
## wall tops). Sections:
##   start straight → canyon (overhangs, pillars, boulders, gold arches, wall turrets)
##   → ARENA 1 (opens to ~240 m wide; barriers lock it until its waves are cleared)
##   → canyon → BRANCH (a mesa splits the canyon in two channels that re-merge)
##   → canyon → ARENA 2 → canyon → ARENA 3 → FINISH gate.
## A "racing line" tube (radius CLEAR) is kept free of obstacles everywhere, so the
## canyon can always be flown at full speed if you find the line. Path markers
## (group "path") sit on the racing line; main.gd uses them for progress, the
## finish and respawns.

const SEED := 4242
const LENGTH := 4000.0
const SEG := 40.0
const WALL_H := 130.0
const WALL_T := 60.0
const CLEAR := 10.0
## Arena nodes: open areas that lock (barriers at both ends) until their waves are cleared.
const NODES := [[800.0, 1100.0], [2350.0, 2650.0], [3350.0, 3650.0]]
const BRANCH := [1500.0, 1900.0]
const MESA_W := 64.0
const NODE_W := 240.0
const BRANCH_W := 190.0
const RAMP := 200.0

var lvl: Node3D
var rng := RandomNumberGenerator.new()
var _n := 0
var m_rock: Material
var m_rock_dark: Material
var m_sand: Material
var m_gold: Material
var pts := {}   # s -> [pos, yaw]


func _initialize() -> void:
	rng.seed = SEED
	DirAccess.make_dir_recursive_absolute("res://materials")
	m_rock = _mat("res://materials/rock.tres", Color(0.6, 0.38, 0.27), Color(0.48, 0.3, 0.21), 4.0)
	m_rock_dark = _mat("res://materials/rock_dark.tres", Color(0.42, 0.27, 0.21), Color(0.33, 0.21, 0.16), 4.0)
	m_sand = _mat("res://materials/sand.tres", Color(0.7, 0.56, 0.4), Color(0.6, 0.47, 0.33), 4.0)
	m_gold = load("res://materials/grid_path.tres")
	lvl = Node3D.new()
	lvl.name = "Canyon"
	_environment()
	_integrate_path()
	_walls()
	_mesa()
	_obstacles()
	_node_islands()
	_gates()
	_markers()
	var ps := PackedScene.new()
	ps.pack(lvl)
	var err := ResourceSaver.save(ps, "res://scenes/canyon.tscn")
	print("canyon saved: ", err, "  bodies: ", _n)
	quit()


func _mat(path: String, base: Color, line: Color, cell: float) -> Material:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/grid.gdshader")
	m.set_shader_parameter("base_color", base)
	m.set_shader_parameter("line_color", line)
	m.set_shader_parameter("cell", cell)
	m.set_shader_parameter("major", cell * 5.0)
	ResourceSaver.save(m, path)
	return load(path)


# --- path ----------------------------------------------------------------------
func yaw_at(s: float) -> float:
	return 0.32 * sin(s / 520.0) + 0.18 * sin(s / 210.0 + 1.3)


func _integrate_path() -> void:
	var p := Vector3.ZERO
	var s := -80.0
	while s <= LENGTH + 120.0:
		pts[s] = [p, yaw_at(s)]
		var y := yaw_at(s + SEG * 0.5)
		p += Vector3(-sin(y), 0.0, -cos(y)) * SEG
		s += SEG


func frame(s: float) -> Array:
	# Interpolate position and yaw at arc length s.
	var s0 := floorf(s / SEG) * SEG
	s0 = clampf(s0, -80.0, LENGTH + 80.0)
	var a: Array = pts[s0]
	var b: Array = pts.get(s0 + SEG, a)
	var t := clampf((s - s0) / SEG, 0.0, 1.0)
	var pos: Vector3 = (a[0] as Vector3).lerp(b[0], t)
	var yaw := lerp_angle(a[1], b[1], t)
	return [pos, yaw]


func fwd(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func right(yaw: float) -> Vector3:
	return fwd(yaw).cross(Vector3.UP).normalized()


func _ramp_in(s: float, a: float, b: float) -> float:
	# 0 outside [a, b], 1 inside, smooth RAMP on each side.
	if s < a - RAMP or s > b + RAMP:
		return 0.0
	if s < a:
		return smoothstep(a - RAMP, a, s)
	if s > b:
		return 1.0 - smoothstep(b, b + RAMP, s)
	return 1.0


func width(s: float) -> float:
	var w := 72.0 + 8.0 * sin(s / 300.0)
	for n in NODES:
		w = lerpf(w, NODE_W, _ramp_in(s, n[0], n[1]))
	w = lerpf(w, BRANCH_W, _ramp_in(s, BRANCH[0], BRANCH[1]))
	if s < 160.0:
		w = 90.0
	return w


func in_node(s: float) -> bool:
	for n in NODES:
		if s > n[0] - 60.0 and s < n[1] + 60.0:
			return true
	return false


func in_branch(s: float) -> bool:
	return s > BRANCH[0] + 10.0 and s < BRANCH[1] - 10.0


## Racing line (lateral u, height v) at s.
func line(s: float) -> Vector2:
	var u := 10.0 * sin(s / 170.0)
	var v := 32.0 + 14.0 * sin(s / 260.0 + 0.7)
	var bf := _ramp_in(s, BRANCH[0] + 30.0, BRANCH[1] - 30.0)
	u = lerpf(u, -(MESA_W * 0.5 + (BRANCH_W * 0.5 - MESA_W * 0.5) * 0.5), bf)
	return Vector2(u, v)


func world(s: float, u: float, v: float) -> Vector3:
	var f := frame(s)
	return (f[0] as Vector3) + right(f[1]) * u + Vector3.UP * v


# --- building blocks ----------------------------------------------------------
func _own(n: Node, parent: Node) -> void:
	parent.add_child(n)
	n.owner = lvl


func box(name: String, size: Vector3, xform: Transform3D, mat: Material, visible_mesh := true) -> void:
	var sb := StaticBody3D.new()
	sb.name = "%s_%d" % [name, _n]
	sb.transform = xform
	_own(sb, lvl)
	if visible_mesh:
		var mi := MeshInstance3D.new()
		mi.name = "Mesh"
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = mat
		_own(mi, sb)
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	_own(cs, sb)
	_n += 1


## Box in path space: centered at (s, u, v), size (across, up, along), aligned to the path.
func pbox(name: String, s: float, u: float, v: float, size: Vector3, mat: Material, extra_rot := Vector3.ZERO, visible_mesh := true) -> void:
	var f := frame(s)
	var basis := Basis(Vector3.UP, f[1])
	if extra_rot != Vector3.ZERO:
		basis = basis * Basis.from_euler(extra_rot)
	box(name, size, Transform3D(basis, world(s, u, v)), mat, visible_mesh)


func _walls() -> void:
	var s := -80.0
	while s <= LENGTH + 80.0:
		var sm := s + SEG * 0.5
		var w := width(sm)
		var len := SEG + 8.0
		pbox("WallL", sm, -(w * 0.5 + WALL_T * 0.5), WALL_H * 0.5, Vector3(WALL_T, WALL_H, len), m_rock)
		pbox("WallR", sm, w * 0.5 + WALL_T * 0.5, WALL_H * 0.5, Vector3(WALL_T, WALL_H, len), m_rock)
		pbox("Floor", sm, 0.0, -2.0, Vector3(w + WALL_T * 2.0, 4.0, len), m_sand)
		pbox("Ceiling", sm, 0.0, WALL_H + 2.0, Vector3(w + WALL_T * 2.0, 4.0, len), m_rock, Vector3.ZERO, false)
		s += SEG
	# Caps at both ends
	pbox("StartCap", -60.0, 0.0, WALL_H * 0.5, Vector3(200, WALL_H, 10), m_rock)
	pbox("EndCap", LENGTH + 60.0, 0.0, WALL_H * 0.5, Vector3(200, WALL_H, 10), m_rock)


func _mesa() -> void:
	var s := BRANCH[0] + 30.0
	while s < BRANCH[1] - 30.0:
		pbox("Mesa", s + SEG * 0.5, 0.0, WALL_H * 0.5, Vector3(MESA_W, WALL_H, SEG + 8.0), m_rock_dark)
		s += SEG
	# Tunnel through the mesa near its middle: a hole you can thread.
	print("mesa from ", BRANCH[0] + 30.0, " to ", BRANCH[1] - 30.0)


# --- obstacles ----------------------------------------------------------------
func _overlaps_line(s0: float, s1: float, u0: float, u1: float, v0: float, v1: float) -> bool:
	var s := s0
	while s <= s1:
		var l := line(s)
		if u1 > l.x - CLEAR and u0 < l.x + CLEAR and v1 > l.y - CLEAR and v0 < l.y + CLEAR:
			return true
		s += 5.0
	return false


func _try_place(s: float, kind: String) -> bool:
	var w := width(s)
	var half := w * 0.5
	if in_branch(s):
		half = BRANCH_W * 0.5
	for attempt in 8:
		var ln := rng.randf_range(10.0, 26.0)
		var u0: float
		var u1: float
		var v0: float
		var v1: float
		match kind:
			"overhang":
				var d := rng.randf_range(14.0, w * 0.5)
				var t := rng.randf_range(5.0, 10.0)
				var v := rng.randf_range(6.0, 105.0)
				if rng.randf() < 0.5:
					u0 = -half - 2.0
					u1 = -half + d
				else:
					u0 = half - d
					u1 = half + 2.0
				v0 = v
				v1 = v + t
			"pillar":
				var pw := rng.randf_range(7.0, 15.0)
				var c := rng.randf_range(-half + pw, half - pw)
				u0 = c - pw * 0.5
				u1 = c + pw * 0.5
				v0 = -1.0
				v1 = rng.randf_range(30.0, 115.0)
				ln = pw
			"boulder":
				var bs := rng.randf_range(7.0, 15.0)
				var c := rng.randf_range(-half + bs, half - bs)
				var v := rng.randf_range(8.0, 110.0)
				# Conservative bound for a randomly rotated cube.
				u0 = c - bs * 0.87
				u1 = c + bs * 0.87
				v0 = v - bs * 0.87
				v1 = v + bs * 0.87
				ln = bs
			"arch":
				var v := rng.randf_range(15.0, 95.0)
				u0 = -half - 2.0
				u1 = half + 2.0
				v0 = v
				v1 = v + 5.0
				ln = 6.0
		if in_branch(s) and u1 > -MESA_W * 0.5 and u0 < MESA_W * 0.5 and kind != "arch":
			continue
		if _overlaps_line(s - ln * 0.5 - 6.0, s + ln * 0.5 + 6.0, u0, u1, v0, v1):
			continue
		var uc := (u0 + u1) * 0.5
		var vc := (v0 + v1) * 0.5
		match kind:
			"overhang":
				pbox("Overhang", s, uc, vc, Vector3(u1 - u0, v1 - v0, ln), m_rock_dark, Vector3(rng.randf_range(-0.08, 0.08), 0, rng.randf_range(-0.1, 0.1)))
			"pillar":
				pbox("Pillar", s, uc, vc, Vector3(u1 - u0, v1 - v0, ln), m_rock_dark)
			"boulder":
				var bs := ln
				pbox("Boulder", s, uc, vc, Vector3(bs, bs, bs), m_rock_dark, Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
			"arch":
				if in_branch(s):
					return false
				pbox("Arch", s, 0.0, vc, Vector3(u1 - u0, v1 - v0, ln), m_gold)
		return true
	return false


func _obstacles() -> void:
	var s := 200.0
	var placed := 0
	while s < LENGTH - 200.0:
		if not in_node(s):
			var count := rng.randi_range(1, 3)
			for k in count:
				var r := rng.randf()
				var kind := "overhang" if r < 0.45 else ("pillar" if r < 0.68 else ("boulder" if r < 0.9 else "arch"))
				if _try_place(s + rng.randf_range(-15.0, 15.0), kind):
					placed += 1
		s += SEG
	print("obstacles: ", placed)


func _node_islands() -> void:
	for n in NODES:
		var s: float = n[0]
		while s < n[1]:
			for k in 2:
				var bs := rng.randf_range(14.0, 28.0)
				var u := rng.randf_range(-NODE_W * 0.45, NODE_W * 0.45)
				var v := rng.randf_range(20.0, 100.0)
				if not _overlaps_line(s - bs, s + bs, u - bs, u + bs, v - bs, v + bs):
					pbox("Island", s, u, v, Vector3(bs * 1.6, bs * 0.6, bs), m_rock_dark, Vector3(0, rng.randf() * TAU, rng.randf_range(-0.2, 0.2)))
			s += 70.0


func _gates() -> void:
	# Finish gate: a gold frame across the canyon.
	var s := LENGTH - 120.0
	var w := width(s)
	pbox("FinishPostL", s, -w * 0.5 + 3.0, 60.0, Vector3(6, 120, 6), m_gold)
	pbox("FinishPostR", s, w * 0.5 - 3.0, 60.0, Vector3(6, 120, 6), m_gold)
	pbox("FinishBar", s, 0.0, 118.0, Vector3(w, 6, 6), m_gold)


# --- markers ------------------------------------------------------------------
## Marker whose -Z points along `facing`, with metadata for main.gd.
func _marker_meta(name: String, group: String, pos: Vector3, facing: Vector3, meta: Dictionary) -> void:
	var m := Marker3D.new()
	m.name = name
	var up := Vector3.UP if absf(facing.normalized().dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	m.transform = Transform3D(Basis.looking_at(facing.normalized(), up), pos)
	for key in meta:
		m.set_meta(key, meta[key])
	m.add_to_group(group, true)
	_own(m, lvl)


func _marker(name: String, group: String, pos: Vector3, yaw := 0.0) -> void:
	var m := Marker3D.new()
	m.name = name
	m.position = pos
	m.rotation.y = yaw
	m.add_to_group(group, true)
	_own(m, lvl)


func _markers() -> void:
	var l0 := line(40.0)
	_marker("PlayerSpawn", "player_spawn", world(40.0, l0.x, l0.y), frame(40.0)[1])
	var i := 0
	var s := 0.0
	while s <= LENGTH - 120.0:
		var l := line(s)
		_marker("Path_%04d" % i, "path", world(s, l.x, l.y), frame(s)[1])
		i += 1
		s += 20.0
	_marker("Finish", "finish", world(LENGTH - 120.0, 0.0, 60.0), frame(LENGTH - 120.0)[1])
	# Enemy groups along the canyon: 3 wasps near the racing line every ~330 m.
	var k := 0
	s = 420.0
	while s < LENGTH - 300.0:
		if not in_node(s):
			var l := line(s)
			for j in 3:
				var off := Vector2(rng.randf_range(-22.0, 22.0), rng.randf_range(-12.0, 16.0))
				var ss := s + rng.randf_range(-20.0, 30.0)
				_marker("Wasp_%d" % k, "spawn_wasp", world(ss, clampf(l.x + off.x, -25.0, 25.0), clampf(l.y + off.y, 12.0, 100.0)))
				k += 1
		s += 330.0
	# Wall turrets along the canyon (not in arenas): high on the walls, facing inward.
	s = 500.0
	var side := 1.0
	while s < LENGTH - 300.0:
		if not in_node(s) and not in_branch(s):
			var w := width(s)
			var v := rng.randf_range(35.0, 85.0)
			var f := frame(s)
			var inward: Vector3 = right(f[1]) * -side
			_marker_meta("CanyonTurret_%d" % k, "turret_mount", world(s, side * (w * 0.5 - 2.5), v), inward, {"arena": -1})
			k += 1
			side = -side
		s += rng.randf_range(260.0, 380.0)
	# Arenas: zone, barriers at both ends, spawn points, turret mounts.
	for ai in NODES.size():
		var n: Array = NODES[ai]
		var s0: float = n[0]
		var s1: float = n[1]
		_marker_meta("Arena_%d" % ai, "arena_zone", world((s0 + s1) * 0.5, 0.0, 60.0), Vector3.FORWARD, {"arena": ai, "s0": s0, "s1": s1})
		for be in [["entry", s0 - 40.0], ["exit", s1 + 40.0]]:
			var bs: float = be[1]
			var bf := frame(bs)
			_marker_meta("Barrier_%d_%s" % [ai, be[0]], "barrier", world(bs, 0.0, WALL_H * 0.5), fwd(bf[1]), {"arena": ai, "kind": be[0], "width": width(bs) + 20.0, "height": WALL_H + 4.0})
		for j in 14:
			var ss := lerpf(s0 + 30.0, s1 - 30.0, rng.randf())
			_marker_meta("ArenaSpawn_%d_%d" % [ai, j], "arena_spawn", world(ss, rng.randf_range(-95.0, 95.0), rng.randf_range(20.0, 100.0)), Vector3.FORWARD, {"arena": ai})
		for j in 6:
			var ss := lerpf(s0 + 20.0, s1 - 20.0, (j + 0.5) / 6.0)
			var sd := -1.0 if j % 2 == 0 else 1.0
			var f2 := frame(ss)
			_marker_meta("ArenaTurret_%d_%d" % [ai, j], "turret_mount", world(ss, sd * (NODE_W * 0.5 - 2.5), rng.randf_range(30.0, 80.0)), right(f2[1]) * -sd, {"arena": ai})
	print("enemy markers: ", k, "  path markers: ", i)


func _environment() -> void:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.3, 0.48, 0.78)
	sm.sky_horizon_color = Color(0.92, 0.78, 0.62)
	sm.ground_horizon_color = Color(0.75, 0.55, 0.4)
	sm.ground_bottom_color = Color(0.3, 0.2, 0.15)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.85, 0.72, 0.6)
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.2
	env.ssao_enabled = true
	we.environment = env
	_own(we, lvl)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_color = Color(1.0, 0.92, 0.8)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 350.0
	_own(sun, lvl)
