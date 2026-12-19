extends SceneTree
## Generates a canyon level from a profile in CanyonPath.PROFILES:
##   godot --headless --script res://tools/build_canyon.gd                       -> canyon.tscn (the demo)
##   godot --headless --script res://tools/build_canyon.gd -- --profile=trench   -> trench.tscn (THE CUTTER)
## Re-running OVERWRITES the scene (same SEED = same canyon). The path maths is
## CanyonPath's, shared with the runtime (dresser, Cutter, missions).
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
const SEG := 40.0
const WALL_T := 60.0
const CLEAR := 10.0

var LENGTH := 4000.0
var WALL_H := 130.0
var NODES: Array = []
var BRANCH: Array = []
var MESA_W := 64.0
var NODE_W := 240.0
var BRANCH_W := 190.0
var profile := "canyon"
var hk := 1.0          # height scale vs the demo canyon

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
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--profile="):
			profile = a.substr(10)
	CanyonPath.use(profile)
	LENGTH = CanyonPath.LENGTH
	WALL_H = CanyonPath.WALL_H
	NODES = CanyonPath.NODES
	BRANCH = CanyonPath.BRANCH
	MESA_W = CanyonPath.MESA_W
	NODE_W = CanyonPath.NODE_W
	BRANCH_W = CanyonPath.BRANCH_W
	hk = WALL_H / 130.0
	DirAccess.make_dir_recursive_absolute("res://materials")
	m_rock = _mat("res://materials/rock.tres", Color(0.6, 0.38, 0.27), Color(0.48, 0.3, 0.21), 4.0)
	m_rock_dark = _mat("res://materials/rock_dark.tres", Color(0.42, 0.27, 0.21), Color(0.33, 0.21, 0.16), 4.0)
	m_sand = _mat("res://materials/sand.tres", Color(0.7, 0.56, 0.4), Color(0.6, 0.47, 0.33), 4.0)
	m_gold = load("res://materials/grid_path.tres")
	lvl = Node3D.new()
	lvl.name = "Canyon"
	lvl.set_meta("profile", profile)
	_environment()
	_walls()
	_mesa()
	_tunnel()
	_drill_walls()
	_obstacles()
	_node_islands()
	_gates()
	_markers()
	var ps := PackedScene.new()
	ps.pack(lvl)
	var out := "res://scenes/canyon.tscn" if profile == "canyon" else "res://scenes/%s.tscn" % profile
	var err := ResourceSaver.save(ps, out)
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


# --- path (CanyonPath's maths) ---------------------------------------------------
func frame(s: float) -> Array:
	return CanyonPath.frame(s)


func fwd(yaw: float) -> Vector3:
	return CanyonPath.fwd(yaw)


func right(yaw: float) -> Vector3:
	return CanyonPath.right(yaw)


func _ramp_in(s: float, a: float, b: float) -> float:
	return CanyonPath._ramp_in(s, a, b)


func width(s: float) -> float:
	return CanyonPath.width(s)


func in_node(s: float) -> bool:
	return CanyonPath.in_node(s)


func in_branch(s: float) -> bool:
	return CanyonPath.in_branch(s)


## Racing line (lateral u, height v) at s.
func line(s: float) -> Vector2:
	var u := 10.0 * sin(s / 170.0)
	var v := (32.0 + 14.0 * sin(s / 260.0 + 0.7)) * hk
	if BRANCH.size() == 2:
		var bf := _ramp_in(s, BRANCH[0] + 30.0, BRANCH[1] - 30.0)
		u = lerpf(u, -(MESA_W * 0.5 + (BRANCH_W * 0.5 - MESA_W * 0.5) * 0.5), bf)
	if CanyonPath.in_tunnel(s - 40.0) or CanyonPath.in_tunnel(s + 40.0):
		v = minf(v, CanyonPath.TUNNEL_H * 0.5)
	return Vector2(u, v)


func world(s: float, u: float, v: float) -> Vector3:
	return CanyonPath.world(s, u, v)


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
	if BRANCH.size() != 2:
		return
	var s: float = BRANCH[0] + 30.0
	while s < BRANCH[1] - 30.0:
		pbox("Mesa", s + SEG * 0.5, 0.0, WALL_H * 0.5, Vector3(MESA_W, WALL_H, SEG + 8.0), m_rock_dark)
		s += SEG
	print("mesa from ", BRANCH[0] + 30.0, " to ", BRANCH[1] - 30.0)


## The bored approach (trench): a rock roof over the first stretch.
func _tunnel() -> void:
	if CanyonPath.TUNNEL.size() != 2:
		return
	var s: float = CanyonPath.TUNNEL[0]
	while s < CanyonPath.TUNNEL[1]:
		var sm := s + SEG * 0.5
		var w := width(sm)
		var th := WALL_H - CanyonPath.TUNNEL_H
		pbox("Roof", sm, 0.0, CanyonPath.TUNNEL_H + th * 0.5, Vector3(w + WALL_T * 2.0, th, SEG + 8.0), m_rock)
		s += SEG


## Drill walls (trench): rock walls right across the trench, each with a plug
## where the Cutter bores through. The plug is removed when it breaks through.
func _drill_walls() -> void:
	var k := 0
	for ws in CanyonPath.DRILL_WALLS:
		var sm: float = ws + CanyonPath.DRILL_T * 0.5
		var w := width(sm) + WALL_T * 2.0
		var hw := CanyonPath.BORE_HW
		var bh := CanyonPath.BORE_H
		var side_w := (w - hw * 2.0) * 0.5
		pbox("DrillWallL_%d" % k, sm, -(hw + side_w * 0.5), WALL_H * 0.5, Vector3(side_w, WALL_H, CanyonPath.DRILL_T), m_rock)
		pbox("DrillWallR_%d" % k, sm, hw + side_w * 0.5, WALL_H * 0.5, Vector3(side_w, WALL_H, CanyonPath.DRILL_T), m_rock)
		pbox("DrillWallT_%d" % k, sm, 0.0, bh + (WALL_H - bh) * 0.5, Vector3(hw * 2.0, WALL_H - bh, CanyonPath.DRILL_T), m_rock)
		pbox("Plug_%d" % k, sm, 0.0, bh * 0.5, Vector3(hw * 2.0, bh, CanyonPath.DRILL_T), m_rock_dark)
		k += 1


# --- obstacles ----------------------------------------------------------------
func _overlaps_line(s0: float, s1: float, u0: float, u1: float, v0: float, v1: float) -> bool:
	var s := s0
	while s <= s1:
		var l := line(s)
		if u1 > l.x - CLEAR and u0 < l.x + CLEAR and v1 > l.y - CLEAR and v0 < l.y + CLEAR:
			return true
		s += 5.0
	return false


func _near_drill(s: float) -> bool:
	for ws in CanyonPath.DRILL_WALLS:
		if s > ws - 40.0 and s < ws + CanyonPath.DRILL_T + 40.0:
			return true
	return false


func _try_place(s: float, kind: String) -> bool:
	if CanyonPath.in_tunnel(s - 30.0) or CanyonPath.in_tunnel(s + 30.0) or _near_drill(s):
		return false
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
				var v := rng.randf_range(6.0, 105.0) * hk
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
				v1 = rng.randf_range(30.0, 115.0) * hk
				ln = pw
			"boulder":
				var bs := rng.randf_range(7.0, 15.0)
				var c := rng.randf_range(-half + bs, half - bs)
				var v := rng.randf_range(8.0, 110.0) * hk
				# Conservative bound for a randomly rotated cube.
				u0 = c - bs * 0.87
				u1 = c + bs * 0.87
				v0 = v - bs * 0.87
				v1 = v + bs * 0.87
				ln = bs
			"arch":
				var v := rng.randf_range(15.0, 95.0) * hk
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
				var v := rng.randf_range(20.0, 100.0) * hk
				if not _overlaps_line(s - bs, s + bs, u - bs, u + bs, v - bs, v + bs):
					pbox("Island", s, u, v, Vector3(bs * 1.6, bs * 0.6, bs), m_rock_dark, Vector3(0, rng.randf() * TAU, rng.randf_range(-0.2, 0.2)))
			s += 70.0


func _gates() -> void:
	if profile != "canyon":
		return   # the trench ends at the storehouse, not a finish gate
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
	if profile != "canyon":
		_trench_markers(i)
		return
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


## The trench's encounter markers (used by the Cutter mission, not main.gd):
## wave spawns and turret mounts at each drilling basin, and the gauntlet: turrets
## and mobs lining the final stretch to the storehouse.
func _trench_markers(paths: int) -> void:
	var k := 0
	for bi in NODES.size():
		var n: Array = NODES[bi]
		for j in 16:
			var ss := lerpf(n[0] + 30.0, n[1] - 40.0, rng.randf())
			_marker_meta("WaveSpawn_%d_%d" % [bi, j], "wave_spawn", world(ss, rng.randf_range(-NODE_W * 0.4, NODE_W * 0.4), rng.randf_range(25.0, 150.0)), Vector3.FORWARD, {"basin": bi})
		for j in 6:
			var ss := lerpf(n[0] + 20.0, n[1] - 20.0, (j + 0.5) / 6.0)
			var sd := -1.0 if j % 2 == 0 else 1.0
			var f2 := frame(ss)
			_marker_meta("BasinTurret_%d_%d" % [bi, j], "turret_mount", world(ss, sd * (NODE_W * 0.5 - 2.5), rng.randf_range(40.0, 120.0)), right(f2[1]) * -sd, {"arena": -10 - bi})
	# the gauntlet: last stretch, from the second wall to the storehouse
	var g0: float = CanyonPath.DRILL_WALLS[-1] + CanyonPath.DRILL_T + 200.0
	var s := g0
	var side := 1.0
	while s < LENGTH - 250.0:
		var w := width(s)
		var f := frame(s)
		_marker_meta("GauntletTurret_%d" % k, "turret_mount", world(s, side * (w * 0.5 - 2.5), rng.randf_range(50.0, 140.0)), right(f[1]) * -side, {"arena": -20})
		side = -side
		k += 1
		if k % 2 == 0:
			var l := line(s)
			for j in 3:
				_marker_meta("GauntletMob_%d_%d" % [k, j], "gauntlet_enemy", world(s + rng.randf_range(-20.0, 20.0), l.x + rng.randf_range(-30.0, 30.0), l.y + rng.randf_range(-10.0, 30.0)), Vector3.FORWARD,
					{"type": ["swarm", "swarm", "lancer", "shield"][rng.randi() % 4]})
		s += rng.randf_range(160.0, 240.0)
	print("trench markers: gauntlet turrets ", k, "  path markers: ", paths)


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
