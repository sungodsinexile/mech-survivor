class_name CanyonDresser
extends RefCounted
## The level kit. Dresses the canyon's collision boxes (canyon.tscn) with real
## shapes at load, so gameplay is untouched:
##   walls      -> continuous sandstone cliffs: hard/soft strata ledges, erosion
##                 alcoves, crags on the skyline
##   mesa       -> a strata butte with rail-tunnel portals
##   pillars    -> prismatic rock columns   overhangs -> tapered ledges
##   boulders   -> faceted rocks            islands   -> hovering ore barges
##   gold arches-> steel truss gantries with lamps
## and adds the trench's machinery: a maglev ore guideway down the canyon floor
## (pods on it, some fallen off), masts with floating rings and conduits along the
## rims, conduits in grooves along the walls, radiator banks, kilometre plates,
## hangar doors in the arena basins, lock-gate frames around every arena barrier,
## scrap and the wrecks of dead frames. Stencilled labels follow the palette.
##
## The rule: nothing visible sits in front of a collision surface (so you never
## clip through rock that looks solid), and nothing solid is invisible. Every new
## solid thing (the wagons) brings its own collision.

var WALL_H := 130.0
var DS := 5.0              # wall column spacing along the canyon (coarser on long levels)
var DV := 2.5              # wall row spacing
const CHUNK := 24          # columns per wall mesh (frustum culling)
const STRATA := 11.0       # layer thickness; matches haze_rock's painted bands
const BUCKET := 250.0

var lvl: Node3D
var out: Node3D
var M := {}
var kits := {}             # "bucket|mat" -> KitMesh
var X := Transform3D.IDENTITY
var bucket := ""
var rng := RandomNumberGenerator.new()
var n_ero := FastNoiseLite.new()
var n_fine := FastNoiseLite.new()
var n_crag := FastNoiseLite.new()
var n_floor := FastNoiseLite.new()
var cuts := {}             # face key -> [[p0, p1, v_top, depth]]
var grooves := {}          # face key -> [[p0, p1, v, depth]]
var to_local := Transform3D.IDENTITY
var stats := {}


static func dress(level: Node3D) -> Node3D:
	var d := CanyonDresser.new()
	return d._run(level)


func _run(level: Node3D) -> Node3D:
	var t0 := Time.get_ticks_msec()
	lvl = level
	to_local = lvl.global_transform.affine_inverse()
	rng.seed = 7171
	WALL_H = CanyonPath.WALL_H
	if CanyonPath.LENGTH > 5000.0:
		DS = 7.0
		DV = 3.5
	_materials()
	_noises()
	out = Node3D.new()
	out.name = "Dressing"
	_plan()
	_walls()
	_mesa()
	_caps()
	_tunnel_roof()
	_drill_walls()
	_storehouse()
	_floor()
	_talus()
	_rail()
	_props()
	_lock_gates()
	_pylons()
	_pipes_geo()
	_doors_geo()
	_plates_geo()
	_scrap()
	_wrecks()
	_hide_boxes()
	_flush()
	level.add_child(out)
	stats["ms"] = Time.get_ticks_msec() - t0
	out.set_meta("stats", stats)
	return out


# --- setup ---------------------------------------------------------------------
func _materials() -> void:
	M["rock"] = load("res://materials/rock.tres")
	M["dark"] = load("res://materials/rock_dark.tres")
	M["sand"] = load("res://materials/sand.tres")
	M["gold"] = load("res://materials/grid_path.tres")
	M["steel"] = load("res://materials/kit_steel.tres")
	M["paint"] = load("res://materials/kit_paint.tres")
	M["lamp"] = load("res://materials/kit_lamp.tres")
	M["strip"] = load("res://materials/kit_strip.tres")
	var hole := StandardMaterial3D.new()
	hole.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hole.albedo_color = Color(0.05, 0.03, 0.06)
	M["hole"] = hole


func _noises() -> void:
	n_ero.seed = 11
	n_ero.frequency = 0.011
	n_ero.fractal_octaves = 3
	n_fine.seed = 12
	n_fine.frequency = 0.09
	n_fine.fractal_octaves = 2
	n_crag.seed = 13
	n_crag.frequency = 0.012
	n_crag.fractal_octaves = 4
	n_floor.seed = 14
	n_floor.frequency = 0.02
	n_floor.fractal_octaves = 3


func _k(mat: String) -> KitMesh:
	var key := bucket + "|" + mat
	if not kits.has(key):
		kits[key] = KitMesh.new()
	var k: KitMesh = kits[key]
	k.xf = X
	return k


## Put subsequent geometry in the culling bucket around `p` (level space).
func _at(p: Vector3, xf := Transform3D.IDENTITY) -> void:
	bucket = "b%d_%d" % [floori(p.x / BUCKET), floori(p.z / BUCKET)]
	X = xf


func _flush() -> void:
	var tris := 0
	for key in kits:
		var k: KitMesh = kits[key]
		var mesh := k.commit()
		if mesh == null:
			continue
		tris += k.verts.size() / 3
		var mi := MeshInstance3D.new()
		mi.name = String(key).replace("|", "_")
		mi.mesh = mesh
		mi.material_override = M[String(key).get_slice("|", 1)]
		out.add_child(mi)
	stats["tris"] = tris
	stats["meshes"] = out.get_child_count()


func _hash(x: float) -> float:
	return fposmod(sin(x * 12.9898 + 4.1414) * 43758.5453, 1.0)


func _local(n: Node3D) -> Transform3D:
	return to_local * n.global_transform


func _size(body: Node) -> Vector3:
	var cs := body.get_node_or_null("Shape") as CollisionShape3D
	if cs and cs.shape is BoxShape3D:
		return (cs.shape as BoxShape3D).size
	return Vector3.ONE


# --- feature plan (pipes and doors carve the walls, so plan them first) ----------
func _plan() -> void:
	for side in [-1.0, 1.0]:
		var key := "L" if side < 0.0 else "R"
		grooves[key] = []
		cuts[key] = []
		var s := 180.0 + (0.0 if side < 0.0 else 120.0)
		while s < CanyonPath.LENGTH - 400.0:
			var ln := rng.randf_range(140.0, 320.0)
			var ok := true
			var q := s - 20.0
			while q < s + ln + 20.0:
				if CanyonPath.in_node(q, 70.0) or CanyonPath.in_branch(q, 40.0):
					ok = false
				q += 20.0
			if not ok:
				s += 40.0
				continue
			if rng.randf() < 0.85:
				grooves[key].append([s, s + ln, rng.randf_range(16.0, 92.0), 3.3])
			s += ln + rng.randf_range(90.0, 280.0)
		# Hangar doors in the arena basins.
		for n in CanyonPath.NODES:
			for sd in [n[0] + 70.0, n[1] - 70.0]:
				cuts[key].append([sd - 19.0, sd + 19.0, 31.0, 2.4, sd, "door", -100.0])
	# Trench kilometre plates (alternating walls) and radiator banks.
	var ps := 500.0
	var pside := -1.0
	while ps < CanyonPath.LENGTH:
		if not CanyonPath.in_branch(ps, 40.0):
			var key := "L" if pside < 0.0 else "R"
			var vc := 52.0
			for g in grooves[key]:
				if ps > g[0] - 20.0 and ps < g[1] + 20.0 and absf(g[2] - vc) < 12.0:
					vc = g[2] + 16.0 if g[2] < 70.0 else g[2] - 16.0
			cuts[key].append([ps - 7.0, ps + 7.0, vc + 4.0, 0.75, ps, "plate", vc - 4.0])
		pside = -pside
		ps += 500.0
	for side in [-1.0, 1.0]:
		var key := "L" if side < 0.0 else "R"
		var placed := 0
		var tries := 0
		while placed < 3 and tries < 60:
			tries += 1
			var rs := rng.randf_range(250.0, CanyonPath.LENGTH - 300.0)
			if CanyonPath.in_node(rs, 80.0) or CanyonPath.in_branch(rs, 60.0):
				continue
			var clash := false
			for g in grooves[key]:
				if rs > g[0] - 30.0 and rs < g[1] + 30.0:
					clash = true
			for c in cuts[key]:
				if absf(rs - float(c[4])) < 40.0:
					clash = true
			if clash:
				continue
			cuts[key].append([rs - 12.0, rs + 12.0, 46.0, 2.3, rs, "radiator", 18.0])
			placed += 1
	# Rail tunnel portals: start cap, end cap and both ends of the mesa.
	for key in ["SC", "EC", "MF", "MB"]:
		cuts[key] = [[-7.5, 7.5, 12.0, 2.4, 0.0, "portal", -100.0]]
		grooves[key] = []
	for key in ["ML", "MR", "DW", "PL", "TR"]:
		cuts[key] = []
		grooves[key] = []
	if CanyonPath.DRILL_WALLS.size() > 0:
		cuts["EC"].append([-62.0, 62.0, 118.0, 3.6, 0.0, "store", -100.0])


## How far a rock face sits behind its collision plane at param p, height v.
func _recess(key: String, p: float, v: float, at: Vector3) -> float:
	var yw := at.y + sin(at.x * 0.045) * 3.0 + sin(at.z * 0.061 + 1.7) * 2.5
	var layer := floorf(yw / STRATA)
	var f := yw / STRATA - layer
	var hard := _hash(layer * 1.618 + (0.0 if key == "L" else 31.0))
	var d := 0.35 + (1.0 - hard) * 3.4 + 0.7 * (1.0 - f)
	d += (n_ero.get_noise_2d(p + key.unicode_at(0) * 997.0, v * 2.5) * 0.5 + 0.5) * 4.2
	d += n_fine.get_noise_3d(at.x, at.y, at.z) * 0.55
	if v < 6.0:
		d = minf(d, 4.5)
	for g in grooves[key]:
		var fade := smoothstep(g[0] - 14.0, g[0], p) * (1.0 - smoothstep(g[1], g[1] + 14.0, p))
		if fade > 0.0 and absf(v - g[2]) < 3.8:
			d = maxf(d, g[3] * fade)
	for c in cuts[key]:
		if p > c[0] - 1.5 and p < c[1] + 1.5 and v < c[2] + 1.5 and v > c[6] - 1.5:
			d = c[3]
	return clampf(d, 0.3, 9.5)


func _crag(key: String, p: float) -> float:
	var n := n_crag.get_noise_1d(p + key.unicode_at(0) * 3001.0) * 0.5 + 0.5
	return 4.0 + 44.0 * pow(n, 1.6)


## One column of a rock face: base point B (v = 0) on the collision plane, N into
## the rock. Returns points bottom to top, then over the crag and back.
func _column(key: String, p: float, B: Vector3, N: Vector3, back: float, crag_scale := 1.0) -> PackedVector3Array:
	var col := PackedVector3Array()
	var v := -6.0
	var d := 0.0
	while v <= WALL_H + 0.01:
		d = _recess(key, p, v, B + Vector3.UP * v)
		col.append(B + N * d + Vector3.UP * v)
		v += DV
	var c := _crag(key, p) * crag_scale
	col.append(B + N * (d + 2.0 + c * 0.12) + Vector3.UP * (WALL_H + c * 0.55))
	col.append(B + N * (d + 6.0 + c * 0.2) + Vector3.UP * (WALL_H + c))
	col.append(B + N * minf(d + 14.0, back * 0.6) + Vector3.UP * (WALL_H + c * 0.9))
	col.append(B + N * back + Vector3.UP * (WALL_H + c * 0.6))
	return col


## Stitch columns into a face; `out_dir` is the direction the face looks.
func _face(cols: Array, out_dir: Vector3, tang: Vector3) -> void:
	var flip := tang.cross(Vector3.UP).dot(out_dir) < 0.0
	var k := _k("rock")
	for i in cols.size() - 1:
		var a: PackedVector3Array = cols[i]
		var b: PackedVector3Array = cols[i + 1]
		for r in a.size() - 1:
			var p00 := a[r]
			var p10 := b[r]
			var p11 := b[r + 1]
			var p01 := a[r + 1]
			if flip:
				k.tri_raw(p00, p11, p10)
				k.tri_raw(p00, p01, p11)
			else:
				k.tri_raw(p00, p10, p11)
				k.tri_raw(p00, p11, p01)


# --- walls ---------------------------------------------------------------------
func _walls() -> void:
	for side in [-1.0, 1.0]:
		var key := "L" if side < 0.0 else "R"
		var cols := []
		var s := -80.0
		var first_s := s
		while s <= CanyonPath.LENGTH + 80.0:
			var f := CanyonPath.frame(s)
			var r := CanyonPath.right(f[1])
			var w := CanyonPath.width(s)
			var B: Vector3 = (f[0] as Vector3) + r * side * w * 0.5
			cols.append(_column(key, s, B, r * side, 62.0))
			if cols.size() == CHUNK + 1:
				_emit_wall(cols, first_s, side)
				cols = [cols[-1]]
				first_s = s
			s += DS
		if cols.size() > 1:
			_emit_wall(cols, first_s, side)


func _emit_wall(cols: Array, s: float, side: float) -> void:
	var f := CanyonPath.frame(s)
	_at((cols[0] as PackedVector3Array)[0])
	bucket += "w"
	_face(cols, CanyonPath.right(f[1]) * -side, CanyonPath.fwd(f[1]))


func _mesa() -> void:
	if CanyonPath.BRANCH.size() != 2:
		stats["mesa"] = [-1e9, -1e9]
		return
	var s0: float = CanyonPath.BRANCH[0] + 30.0 - 4.0
	var s1: float = CanyonPath.BRANCH[1] - 70.0 + 44.0
	var hw := CanyonPath.MESA_W * 0.5
	for side in [-1.0, 1.0]:
		var key := "ML" if side < 0.0 else "MR"
		var cols := []
		var s := s0
		while s <= s1 + 0.01:
			var f := CanyonPath.frame(s)
			var r := CanyonPath.right(f[1])
			cols.append(_column(key, s, (f[0] as Vector3) + r * side * hw, -r * side, hw + 1.0, 0.6))
			s += DS
		var fm := CanyonPath.frame((s0 + s1) * 0.5)
		_at((cols[0] as PackedVector3Array)[0])
		_face(cols, CanyonPath.right(fm[1]) * side, CanyonPath.fwd(fm[1]))
	stats["mesa"] = [s0, s1]
	for e in [[s0, "MF", 1.0], [s1, "MB", -1.0]]:
		var f := CanyonPath.frame(e[0])
		var r := CanyonPath.right(f[1])
		var fw := CanyonPath.fwd(f[1])
		var cols := []
		var u := -hw
		while u <= hw + 0.01:
			cols.append(_column(e[1], u, (f[0] as Vector3) + r * u, fw * e[2], 24.0, 0.6))
			u += 4.0
		_at(f[0])
		_face(cols, -fw * e[2], r)
		_portal(f[0], r, fw * e[2])


## Start and end caps: rock faces across the canyon with the rail tunnel in them.
func _caps() -> void:
	for e in [[-55.0, "SC", -1.0], [CanyonPath.LENGTH + 55.0, "EC", 1.0]]:
		var f := CanyonPath.frame(e[0])
		var r := CanyonPath.right(f[1])
		var fw := CanyonPath.fwd(f[1])
		var cols := []
		var u := -100.0
		while u <= 100.01:
			cols.append(_column(e[1], u, (f[0] as Vector3) + r * u, fw * e[2], 40.0))
			u += 5.0
		_at(f[0])
		_face(cols, -fw * e[2], r)
		_portal(f[0], r, fw * e[2])


## A rail-tunnel mouth: steel frame flush with the face, dark hole behind it.
func _portal(base: Vector3, r: Vector3, into: Vector3) -> void:
	_at(base, Transform3D(Basis(r, Vector3.UP, into), base))
	var st := _k("steel")
	st.box(Vector3(-8.6, 6.0, 1.2), Vector3(2.2, 12.0, 2.4))
	st.box(Vector3(8.6, 6.0, 1.2), Vector3(2.2, 12.0, 2.4))
	st.box(Vector3(0.0, 13.0, 1.2), Vector3(19.4, 2.0, 2.4))
	var pt := _k("paint")
	for i in 5:
		pt.box(Vector3(-7.0 + i * 3.5, 13.0, 0.05), Vector3(1.6, 1.4, 0.1))
	_k("lamp").box(Vector3(0.0, 14.6, 0.4), Vector3(4.0, 0.6, 0.6))
	var h := _k("hole")
	h.quad(Vector3(-7.5, 0.0, 2.2), Vector3(7.5, 0.0, 2.2), Vector3(7.5, 12.0, 2.2), Vector3(-7.5, 12.0, 2.2), Vector3(0, 6, 8))


## Stitch columns, skipping quads `keep` rejects (holes).
func _face_masked(cols: Array, out_dir: Vector3, tang: Vector3, mat: String, keep: Callable) -> void:
	var flip := tang.cross(Vector3.UP).dot(out_dir) < 0.0
	var k := _k(mat)
	for i in cols.size() - 1:
		var a: PackedVector3Array = cols[i]
		var b: PackedVector3Array = cols[i + 1]
		for r in a.size() - 1:
			if not keep.call(i, r):
				continue
			if flip:
				k.tri_raw(a[r], b[r + 1], b[r])
				k.tri_raw(a[r], a[r + 1], b[r + 1])
			else:
				k.tri_raw(a[r], b[r], b[r + 1])
				k.tri_raw(a[r], b[r + 1], a[r + 1])


## The bored approach: a rock ceiling (seen from below), lit like a working bore.
func _tunnel_roof() -> void:
	if CanyonPath.TUNNEL.size() != 2:
		return
	var th := CanyonPath.TUNNEL_H
	var s: float = CanyonPath.TUNNEL[0] - 10.0
	var prev := PackedVector3Array()
	var n := 16
	while s <= CanyonPath.TUNNEL[1] + 4.0:
		var w := CanyonPath.width(s) * 0.5 + 6.0
		var row := PackedVector3Array()
		for i in n + 1:
			var u := lerpf(-w, w, float(i) / n)
			var d := 0.4 + (n_ero.get_noise_2d(s * 2.0, u * 2.0) * 0.5 + 0.5) * 3.0
			row.append(CanyonPath.world(s, u, th - d))
		if prev.size() > 0:
			_at(row[n / 2])
			var k := _k("rock")
			for i in n:
				k.quad(prev[i], prev[i + 1], row[i + 1], row[i], (prev[i] + row[i + 1]) * 0.5 + Vector3.UP * 20.0)
		prev = row
		s += DS
	# light strips down the bore, every 14 m, and the mouth's rock face above the opening
	s = CanyonPath.TUNNEL[0]
	while s < CanyonPath.TUNNEL[1]:
		var f := CanyonPath.frame(s)
		var r := CanyonPath.right(f[1])
		for u in [-14.0, 14.0]:
			var p := CanyonPath.world(s, u, th - 3.2)
			_at(p, Transform3D(Basis(r, Vector3.UP, -CanyonPath.fwd(f[1])), p))
			_k("strip").box(Vector3.ZERO, Vector3(0.5, 0.3, 6.0))
		s += 14.0
	var e: float = CanyonPath.TUNNEL[1] + 4.0
	var fe := CanyonPath.frame(e)
	var re := CanyonPath.right(fe[1])
	var fwe := CanyonPath.fwd(fe[1])
	var cols := []
	var w2 := CanyonPath.width(e) * 0.5 + 4.0
	var u2 := -w2
	while u2 <= w2 + 0.01:
		var col := PackedVector3Array()
		var v := th
		while v <= WALL_H + 0.01:
			col.append(CanyonPath.world(e, u2, v) - fwe * (0.4 + (n_ero.get_noise_2d(u2 * 3.0, v * 3.0) * 0.5 + 0.5) * 3.0))
			v += DV * 2.0
		cols.append(col)
		u2 += 6.0
	_at(fe[0])
	_face_masked(cols, fwe, re, "rock", func(_i, _r): return true)


## Drill walls: rock right across the trench with the plug the Cutter bores out.
## The plug's dressing is its own node (PlugVis_k) so the mission can drop it.
func _drill_walls() -> void:
	var k := 0
	for ws in CanyonPath.DRILL_WALLS:
		var hw := CanyonPath.BORE_HW
		var bh := CanyonPath.BORE_H
		for face in [[float(ws), 1.0], [float(ws) + CanyonPath.DRILL_T, -1.0]]:
			var fs: float = face[0]
			var f := CanyonPath.frame(fs)
			var r := CanyonPath.right(f[1])
			var fw: Vector3 = CanyonPath.fwd(f[1]) * float(face[1])
			var w := CanyonPath.width(fs) * 0.5 + 5.0
			var cols := []
			var us := []
			var u := -w
			while u <= w + 0.01:
				cols.append(_column("DW", u + fs, CanyonPath.world(fs, u, 0.0), fw, 30.0, 0.5))
				us.append(u)
				u += 4.0
			_at(f[0])
			var rows_v := []
			var v := -6.0
			while v <= WALL_H + 0.01:
				rows_v.append(v)
				v += DV
			_face_masked(cols, -fw, r, "rock", func(i: int, ri: int) -> bool:
				if ri >= rows_v.size() - 1:
					return true
				var uc: float = (us[i] + us[i + 1]) * 0.5
				return not (absf(uc) < hw - 1.0 and rows_v[ri] < bh - 1.0))
		# the bore's lining (visible once the plug is gone), grooved by the cutter
		var s: float = ws
		var prev := PackedVector3Array()
		var n := 14
		while s <= ws + CanyonPath.DRILL_T + 0.01:
			var row := PackedVector3Array()
			var groove := 0.6 if int(s / 4.0) % 2 == 0 else 0.0
			for i in n + 1:
				var t := float(i) / n
				var pt: Vector3
				if t < 0.3:
					pt = CanyonPath.world(s, -hw - 0.5 - groove, lerpf(0.0, bh, t / 0.3))
				elif t < 0.7:
					pt = CanyonPath.world(s, lerpf(-hw, hw, (t - 0.3) / 0.4), bh + 0.5 + groove)
				else:
					pt = CanyonPath.world(s, hw + 0.5 + groove, lerpf(bh, 0.0, (t - 0.7) / 0.3))
				row.append(pt)
			if prev.size() > 0:
				_at(row[n / 2])
				var kk := _k("dark")
				var c := CanyonPath.world(s, 0.0, bh * 0.45)
				for i in n:
					# faces point into the bore (toward its centre line)
					kk.quad(prev[i], prev[i + 1], row[i + 1], row[i], c + (prev[i] + row[i + 1] - c * 2.0) * 3.0)
			prev = row
			s += 4.0
		# the plug: fresh dark rock filling the bore, both faces; its own node
		var pk := KitMesh.new()
		for face in [[float(ws), 1.0], [float(ws) + CanyonPath.DRILL_T, -1.0]]:
			var fs2: float = face[0]
			var fw2: Vector3 = CanyonPath.fwd(CanyonPath.frame(fs2)[1]) * float(face[1])
			var rr := PackedVector3Array()
			var cols2 := []
			var u3 := -hw
			while u3 <= hw + 0.01:
				var col := PackedVector3Array()
				var v3 := -2.0
				while v3 <= bh + 0.01:
					col.append(CanyonPath.world(fs2, u3, v3) + fw2 * (0.3 + (n_fine.get_noise_2d(u3 * 4.0, v3 * 4.0) * 0.5 + 0.5) * 1.6))
					v3 += 4.0
				cols2.append(col)
				u3 += 4.0
			var cen: Vector3 = CanyonPath.world(fs2, 0.0, bh * 0.5) + fw2 * 30.0
			for i in cols2.size() - 1:
				var a: PackedVector3Array = cols2[i]
				var b: PackedVector3Array = cols2[i + 1]
				for ri in a.size() - 1:
					pk.quad(a[ri], b[ri], b[ri + 1], a[ri + 1], cen)
		var mi := MeshInstance3D.new()
		mi.name = "PlugVis_%d" % k
		mi.mesh = pk.commit()
		mi.material_override = M["dark"]
		out.add_child(mi)
		k += 1
	stats["drill_walls"] = k


## The storehouse at the end of the trench: what the Cutter is aimed at.
func _storehouse() -> void:
	if CanyonPath.DRILL_WALLS.size() == 0:
		return
	var s := CanyonPath.LENGTH + 55.0
	var f := CanyonPath.frame(s)
	var r := CanyonPath.right(f[1])
	var fw := CanyonPath.fwd(f[1])
	var o: Vector3 = f[0]
	# local: x across, y up, z into the rock
	var xf := Transform3D(Basis(r, Vector3.UP, fw), o)
	_at(o, xf)
	var st := _k("steel")
	var pt := _k("paint")
	var sp := _k("strip")
	st.cbox(Vector3(0, 58.0, 2.6), Vector3(124.0, 116.0, 1.6), 4.0, Basis.IDENTITY)
	for sx in [-1.0, 1.0]:
		# the doors, chevroned, and a light frame
		var y := 0.0
		var i := 0
		while y < 82.0:
			(pt if i % 2 == 0 else st).cbox(Vector3(sx * 22.0, y + 3.0, 1.8), Vector3(42.0, 5.6, 0.6), 0.3)
			y += 6.0
			i += 1
		sp.beam(Vector3(sx * 44.5, 0.0, 1.2), Vector3(sx * 44.5, 86.0, 1.2), 0.5)
		st.cbox(Vector3(sx * 52.0, 58.0, 1.4), Vector3(14.0, 116.0, 2.0), 1.2)
	sp.beam(Vector3(-44.5, 86.0, 1.2), Vector3(44.5, 86.0, 1.2), 0.5)
	st.cbox(Vector3(0, 92.0, 1.2), Vector3(100.0, 10.0, 2.2), 1.0)
	for i in 9:
		sp.box(Vector3(lerpf(-48.0, 48.0, i / 8.0), 104.0, 1.0), Vector3(6.0, 2.4, 0.2))
	_label("STOREHOUSE 4 · COLONY SUPPLY", Transform3D(Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD), Vector3(0, 92.0, 0.05)), 6.5, xf, 0.95)
	# silos and a flare on the rim above it
	for i in 5:
		var x := lerpf(-90.0, 90.0, i / 4.0)
		var b := Vector3(x, WALL_H - 4.0, 40.0)
		st.tube(b, b + Vector3.UP * (36.0 + 10.0 * (i % 2)), 11.0, 12)
		sp.tube(b + Vector3.UP * 20.0, b + Vector3.UP * 21.0, 11.3, 12)
	st.tube(Vector3(0, WALL_H - 4.0, 70.0), Vector3(0, WALL_H + 90.0, 70.0), 3.5, 8)
	_k("lamp").box(Vector3(0, WALL_H + 91.0, 70.0), Vector3(3, 3, 3))


# --- floor -----------------------------------------------------------------------
func _floor() -> void:
	var prev := PackedVector3Array()
	var s := -80.0
	var n := 18
	while s <= CanyonPath.LENGTH + 80.0:
		var w := CanyonPath.width(s) * 0.5 + 6.0
		var row := PackedVector3Array()
		for i in n + 1:
			var u := lerpf(-w, w, float(i) / n)
			var pos := CanyonPath.world(s, u, 0.0)
			var dune := n_floor.get_noise_2d(s, u * 1.6) * 0.5 + 0.5
			var near_rail := 1.0 - smoothstep(3.5, 9.0, absf(u))
			pos.y -= 0.15 + 1.5 * dune * (1.0 - near_rail * 0.9)
			row.append(pos)
		if prev.size() > 0:
			_at(row[n / 2])
			var k := _k("sand")
			for i in n:
				var c := (prev[i] + row[i + 1]) * 0.5 - Vector3.UP * 20.0
				k.quad(prev[i], prev[i + 1], row[i + 1], row[i], c)
		prev = row
		s += DS


## Rubble along the wall feet (visual only, low and mostly buried).
func _talus() -> void:
	var n := 0
	for side in [-1.0, 1.0]:
		var s := -60.0
		while s < CanyonPath.LENGTH + 50.0:
			var w := CanyonPath.width(s)
			for j in rng.randi_range(0, 2):
				var r := rng.randf_range(0.6, 1.9)
				var ss := s + rng.randf_range(-4.0, 4.0)
				var p := CanyonPath.world(ss, side * (w * 0.5 + rng.randf_range(-0.2, 1.2) * r), -0.35 * r)
				_at(p, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p))
				_k("dark").blob(Vector3.ZERO, r, rng, Vector3(1.3, 0.7, 1.0))
				n += 1
			s += 9.0 if CanyonPath.LENGTH < 5000.0 else 15.0
	stats["rubble"] = n


# --- dressing the boxes ------------------------------------------------------------
func _props() -> void:
	var n := {}
	for c in lvl.get_children():
		if not (c is StaticBody3D):
			continue
		var nm := String(c.name).get_slice("_", 0)
		n[nm] = n.get(nm, 0) + 1
		var xf := _local(c)
		var size := _size(c)
		match nm:
			"Pillar":
				_column_rock(xf, size)
			"Overhang":
				_ledge(xf, size)
			"Boulder":
				_at(xf.origin, Transform3D(Basis.IDENTITY, xf.origin))
				_k("dark").blob(Vector3.ZERO, size.x * 0.6, rng)
			"Island":
				_barge(xf, size)
			"Arch":
				_at(xf.origin, xf)
				_truss(size, true)
				var st := _k("steel")
				st.box(Vector3(-size.x * 0.5, 0, 0), Vector3(6.0, 9.0, 9.0))
				st.box(Vector3(size.x * 0.5, 0, 0), Vector3(6.0, 9.0, 9.0))
			"FinishPostL", "FinishPostR":
				_at(xf.origin, xf * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO))
				_truss(Vector3(size.y, size.x, size.z), false)
			"FinishBar":
				_at(xf.origin, xf)
				_truss(size, true)
	stats["dressed"] = n


## Prismatic rock column filling a square pillar box (12-sided, hugging the square).
func _column_rock(xf: Transform3D, size: Vector3) -> void:
	_at(xf.origin, xf)
	var k := _k("dark")
	var a := size.x * 0.5
	var h := size.y
	var jit: Array[float] = []
	for j in 12:
		jit.append(rng.randf_range(0.86, 0.99))
	var prev := PackedVector3Array()
	var y := -h * 0.5
	var ri := 0
	while true:
		var wy := xf.origin.y + y
		var lay := floorf(wy / STRATA)
		var band := 0.84 + 0.16 * _hash(lay * 1.618 + 7.0)
		if y > h * 0.5 - 4.5:
			band = 1.0           # cap rock
		elif y > h * 0.5 - 9.0:
			band = 0.8           # the neck under it
		var off := Vector3(_hash(lay * 3.1) - 0.5, 0, _hash(lay * 5.7) - 0.5) * a * 0.1
		var ring := PackedVector3Array()
		for j in 12:
			var th := TAU * j / 12.0 + 0.26
			var rs := a / maxf(absf(cos(th)), absf(sin(th)))
			var jj := jit[j] * (0.92 + 0.08 * _hash(ri * 13.0 + j))
			ring.append(off + Vector3(cos(th) * rs * jj * band, y, sin(th) * rs * jj * band))
		if prev.size() > 0:
			k.prism(prev, ring)
		prev = ring
		ri += 1
		if y >= h * 0.5:
			break
		y = minf(y + 3.0, h * 0.5)
	var top := Vector3(0, h * 0.5 + 0.6, 0)
	for j in 12:
		k.tri(top, prev[j], prev[(j + 1) % 12], Vector3(0, 0, 0))


## A tapered ledge growing out of the wall (box local: x lateral, y up, z along).
func _ledge(xf: Transform3D, size: Vector3) -> void:
	_at(xf.origin, xf)
	var k := _k("dark")
	# Which end is the wall: the end farther from the canyon centre.
	var p_neg := xf * Vector3(-size.x * 0.5, 0, 0)
	var p_pos := xf * Vector3(size.x * 0.5, 0, 0)
	var f := _nearest_frame(xf.origin)
	var r: Vector3 = CanyonPath.right(f[1])
	var centre: Vector3 = f[0]
	var ws := -1.0 if absf((p_neg - centre).dot(r)) > absf((p_pos - centre).dot(r)) else 1.0
	var t := size.y
	var rings := []
	for st in 5:
		var u := st / 4.0
		var x := lerpf(ws, -ws, u) * size.x * 0.5
		var zh := size.z * 0.5 * (1.0 - 0.25 * u) * rng.randf_range(0.9, 1.0)
		var yt := t * 0.5 - rng.randf_range(0.0, 0.35) - u * 0.4
		var yb := -t * 0.5 + t * 0.55 * pow(u, 1.3)
		var ym := (yt + yb) * 0.5 + t * 0.1
		rings.append(PackedVector3Array([Vector3(x, yt, -zh * 0.85), Vector3(x, yt, zh * 0.85), Vector3(x, ym, zh),
			Vector3(x, yb, zh * 0.75), Vector3(x, yb, -zh * 0.75), Vector3(x, ym, -zh)]))
	for i in rings.size() - 1:
		k.prism(rings[i], rings[i + 1], i == 0, i == rings.size() - 2)


func _nearest_frame(p: Vector3) -> Array:
	var best := 0.0
	var bd := INF
	var s := -80.0
	while s < CanyonPath.LENGTH + 80.0:
		var d := CanyonPath.world(s, 0, 0).distance_squared_to(Vector3(p.x, 0, p.z))
		if d < bd:
			bd = d
			best = s
		s += 20.0
	var s2 := best - 20.0
	var fine := best
	while s2 < best + 20.0:
		var d := CanyonPath.world(s2, 0, 0).distance_squared_to(Vector3(p.x, 0, p.z))
		if d < bd:
			bd = d
			fine = s2
		s2 += 1.0
	return CanyonPath.frame(fine)


# --- the ore line: a maglev guideway ------------------------------------------------
func _rail() -> void:
	var mesa: Array = stats["mesa"]
	var s := -60.0
	var last_coil := -100.0
	var last_foot := -100.0
	var prev := PackedVector3Array()
	var pa := Vector3.ZERO
	var pr := Vector3.ZERO
	var sec := [Vector2(-2.0, -0.4), Vector2(-1.7, 0.7), Vector2(-1.35, 1.0), Vector2(1.35, 1.0), Vector2(1.7, 0.7), Vector2(2.0, -0.4)]
	while s <= CanyonPath.LENGTH + 55.0:
		if s > mesa[0] and s < mesa[1]:
			prev = PackedVector3Array()
			s += DS
			continue
		var f := CanyonPath.frame(s)
		var r: Vector3 = CanyonPath.right(f[1])
		var fw := CanyonPath.fwd(f[1])
		var a: Vector3 = f[0]
		var ring := PackedVector3Array()
		for p in sec:
			ring.append(a + r * p.x + Vector3.UP * p.y)
		if prev.size() > 0:
			_at(a)
			var st := _k("steel")
			var c := (prev[2] + ring[3]) * 0.5 - Vector3.UP * 3.0
			for i in sec.size() - 1:
				st.quad(prev[i], prev[i + 1], ring[i + 1], ring[i], c)
			# guide lights down both shoulders: leading lines, pointing the way at speed
			var sp := _k("strip")
			for side in [-1.0, 1.0]:
					sp.beam(pa + pr * side * 1.56 + Vector3.UP * 0.86, a + r * side * 1.56 + Vector3.UP * 0.86, 0.16)
		if s - last_coil >= 6.0:
			_at(a, Transform3D(Basis(r, Vector3.UP, -fw), a))
			_k("dark").cbox(Vector3(0, 1.12, 0), Vector3(1.8, 0.26, 1.3), 0.25)
			last_coil = s
		if s - last_foot >= 24.0:
			_at(a, Transform3D(Basis(r, Vector3.UP, -fw), a))
			_k("steel").cbox(Vector3(0, -0.2, 0), Vector3(5.4, 1.1, 2.2), 0.4)
			last_foot = s
		prev = ring
		pa = a
		pr = r
		s += DS
	_wagons()


## Ore pods on the guideway, some fallen off it. Solid (they bring collision).
func _wagons() -> void:
	if lvl.has_meta("no_wagons"):
		stats["wagons"] = 0
		return
	var layer := 1
	var wall := lvl.find_child("WallL_*", false, false) as CollisionObject3D
	if wall:
		layer = wall.collision_layer
	var spots := [[300.0, 1, false], [660.0, 3, false], [1340.0, 2, true], [2080.0, 1, true], [2230.0, 3, false], [3020.0, 2, false], [3230.0, 1, true]]
	var count := 0
	for sp in spots:
		for j in int(sp[1]):
			var s: float = sp[0] + j * 10.5
			var derail: bool = sp[2] and j == 0
			var f := CanyonPath.frame(s)
			var r := CanyonPath.right(f[1])
			var fw := CanyonPath.fwd(f[1])
			var basis := Basis(r, Vector3.UP, -fw)
			var pos: Vector3 = (f[0] as Vector3) + Vector3.UP * 2.6
			if derail:
				var sd := 1.0 if rng.randf() < 0.5 else -1.0
				basis = basis * Basis(Vector3.BACK, sd * deg_to_rad(rng.randf_range(70.0, 100.0)))
				basis = Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)) * basis
				pos += r * sd * 6.5 - Vector3.UP * 0.9
			var xf := Transform3D(basis, pos)
			var body := StaticBody3D.new()
			body.name = "Wagon_%d" % count
			body.collision_layer = layer
			body.transform = xf
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(4.2, 4.0, 9.6)
			cs.shape = bs
			body.add_child(cs)
			out.add_child(body)
			_pod_geo(xf, count, derail)
			if derail:
				_scrap_around(pos, 10, 9.0)
			count += 1
	stats["wagons"] = count


func _pod_geo(xf: Transform3D, i: int, dead: bool) -> void:
	_at(xf.origin, xf)
	var zs := [-4.7, -4.1, -3.3, 3.3, 4.1, 4.7]
	var sc := [0.5, 0.86, 1.0, 1.0, 0.86, 0.5]
	var body := _k("paint" if i % 3 != 1 else "steel")
	var rings := []
	for j in zs.size():
		rings.append(KitMesh.oct(3.6 * sc[j], 2.8 * sc[j], 0.8 * sc[j], zs[j], Vector2(0, 0.55)))
	for j in rings.size() - 1:
		body.prism(rings[j], rings[j + 1], j == 0, j == rings.size() - 2)
	var st := _k("steel")
	st.cbox(Vector3(0, -1.0, 0), Vector3(2.4, 0.5, 7.6), 0.2)
	for z in [-2.3, 0.0, 2.3]:
		st.cbox(Vector3(0, 0.55, z), Vector3(3.75, 2.95, 0.45), 0.6)
	if not dead:
		_k("strip").box(Vector3(0, -1.28, 0), Vector3(1.5, 0.08, 7.0))
		_k("strip").box(Vector3(0, 0.75, -4.72), Vector3(1.2, 0.2, 0.08))
	for sd in [-1.0, 1.0]:
		_label("ORE %04d" % (417 + i * 37), Transform3D(Basis(Vector3(0, 0, -sd), Vector3.UP, Vector3(sd, 0, 0)), Vector3(sd * 1.83, 1.2, 1.1)), 0.75, xf)


## Hovering ore barge (box local: x length, y height, z beam). Stern is +x.
func _barge(xf: Transform3D, size: Vector3) -> void:
	_at(xf.origin, xf)
	var L := size.x
	var H := size.y
	var W := size.z
	var yb := -H * 0.5 + 0.12 * H
	var yd := -H * 0.5 + 0.5 * H
	var hull := func(x: float, sc: float, lift: float) -> PackedVector3Array:
		return PackedVector3Array([Vector3(x, yd, -W * 0.5 * sc), Vector3(x, yd, W * 0.5 * sc), Vector3(x, yb + 0.15 * H + lift, W * 0.46 * sc),
			Vector3(x, yb + lift, W * 0.3 * sc), Vector3(x, yb + lift, -W * 0.3 * sc), Vector3(x, yb + 0.15 * H + lift, -W * 0.46 * sc)])
	var st := _k("steel")
	var xs := [-L * 0.5, -L * 0.36, L * 0.3, L * 0.42]
	var sc := [0.6, 1.0, 1.0, 0.9]
	var lift := [0.3 * H, 0.0, 0.0, 0.06 * H]
	for i in 3:
		st.prism(hull.call(xs[i], sc[i], lift[i]), hull.call(xs[i + 1], sc[i + 1], lift[i + 1]), i == 0, i == 2)
	var pt := _k("paint")
	for z in [-1.0, 1.0]:
		pt.cbox(Vector3(-L * 0.03, yd - 0.05 * H, z * (W * 0.5 - 0.25)), Vector3(0.5, 0.1 * H, L * 0.66), 0.15, Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT))
		for i in 6:
			st.cbox(Vector3(lerpf(-L * 0.33, L * 0.27, i / 5.0), yd - 0.14 * H, z * (W * 0.47)), Vector3(0.8, 0.26 * H, 0.55), 0.2)
	# Engine block and twin drives at the stern.
	st.cbox(Vector3(L * 0.44, yb + 0.22 * H, 0), Vector3(W * 0.7, 0.34 * H, L * 0.12), 0.5, Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT))
	for z in [-0.26, 0.26]:
		var r := 0.13 * H
		st.tube(Vector3(L * 0.3, yb + 0.2 * H, z * W), Vector3(L * 0.49, yb + 0.2 * H, z * W), r, 8)
		_k("strip").cbox(Vector3(L * 0.493, yb + 0.2 * H, z * W), Vector3(r * 1.3, r * 1.3, 0.14), r * 0.35, Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT))
	# The cargo: a lumpy ore ridge, strapped down.
	var ore := _k("dark")
	var prev := PackedVector3Array()
	for i in 6:
		var x := lerpf(-L * 0.34, L * 0.26, i / 5.0)
		var pk := yd + (H * 0.5 - yd) * rng.randf_range(0.55, 0.9) * (0.6 if i == 0 or i == 5 else 1.0)
		var off := rng.randf_range(-0.1, 0.1) * W
		var ring := PackedVector3Array([Vector3(x, yd, -0.43 * W), Vector3(x, yd, 0.43 * W), Vector3(x, lerpf(yd, pk, 0.55), 0.3 * W + off),
			Vector3(x, pk, 0.06 * W + off), Vector3(x, pk, -0.08 * W + off), Vector3(x, lerpf(yd, pk, 0.6), -0.3 * W + off)])
		if prev.size() > 0:
			ore.prism(prev, ring, i == 1, i == 5)
		prev = ring
	var top := H * 0.5 - 0.04 * H
	for x in [-L * 0.22, -L * 0.04, L * 0.14]:
		for z in [-1.0, 1.0]:
			st.beam(Vector3(x, yd, z * 0.46 * W), Vector3(x, top, z * 0.3 * W), 0.45)
		st.beam(Vector3(x, top, -0.3 * W), Vector3(x, top, 0.3 * W), 0.45)
	# Maglev pads with a glow underneath.
	for x in [-L * 0.24, L * 0.18]:
		st.cbox(Vector3(x, -H * 0.5 + 0.07 * H, 0), Vector3(0.42 * W, 0.12 * H, 0.2 * L), 0.3, Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT))
		_k("strip").box(Vector3(x, -H * 0.5 + 0.006 * H, 0), Vector3(0.15 * L, 0.05, 0.3 * W))
	for sd in [-1.0, 1.0]:
		var b := Basis.IDENTITY if sd > 0.0 else Basis(Vector3(-1, 0, 0), Vector3.UP, Vector3(0, 0, -1))
		_label("TENDER %02d" % (int(absf(xf.origin.x) + absf(xf.origin.z)) % 60 + 3), Transform3D(b, Vector3(-L * 0.12, yd - 0.05 * H, sd * (W * 0.5 + 0.05))), 0.09 * H, xf)


## A steel truss filling a box (local x = length). Painted top chords, light
## strips along the bottom, a crane carriage riding it.
func _truss(size: Vector3, lamps: bool) -> void:
	var hy := size.y * 0.5 - 0.5
	var hz := size.z * 0.5 - 0.5
	var hx := size.x * 0.5
	var pt := _k("paint")
	var st := _k("steel")
	for z in [-hz, hz]:
		pt.beam(Vector3(-hx, hy, z), Vector3(hx, hy, z), 1.0)
		st.beam(Vector3(-hx, -hy, z), Vector3(hx, -hy, z), 1.0)
	var n := maxi(2, int(size.x / 6.0))
	for i in n + 1:
		var x := lerpf(-hx, hx, float(i) / n)
		for z in [-hz, hz]:
			st.beam(Vector3(x, -hy, z), Vector3(x, hy, z), 0.55)
			if i < n:
				var x2 := lerpf(-hx, hx, float(i + 1) / n)
				var flipd := (i % 2 == 0)
				st.beam(Vector3(x, -hy if flipd else hy, z), Vector3(x2, hy if flipd else -hy, z), 0.45)
		st.beam(Vector3(x, hy, -hz), Vector3(x, hy, hz), 0.5)
		st.beam(Vector3(x, -hy, -hz), Vector3(x, -hy, hz), 0.5)
	if lamps:
		for z in [-hz + 0.7, hz - 0.7]:
			_k("strip").beam(Vector3(-hx, -hy - 0.4, z), Vector3(hx, -hy - 0.4, z), 0.2)
		if size.x > 30.0:
			var cx := hx * (0.6 * rng.randf() - 0.3)
			_k("paint").cbox(Vector3(cx, 0, 0), Vector3(size.z - 0.3, size.y - 0.4, 7.0), 0.9, Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT))
			_k("strip").box(Vector3(cx, -size.y * 0.5 + 0.35, 0), Vector3(4.0, 0.12, size.z * 0.5))


func _label(text: String, local: Transform3D, height: float, xf := Transform3D.IDENTITY, alpha := 0.85) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 192
	l.pixel_size = height / 160.0
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	l.transform = xf * local
	l.set_meta("alpha", alpha)
	l.add_to_group("kit_label")
	out.add_child(l)
	stats["labels"] = int(stats.get("labels", 0)) + 1


# --- lock gates (around every arena barrier) ---------------------------------------
func _lock_gates() -> void:
	var count := 0
	for m in lvl.get_tree().get_nodes_in_group("barrier"):
		if not lvl.is_ancestor_of(m):
			continue
		var xf := _local(m as Node3D)
		var gx := Transform3D(xf.basis.orthonormalized(), xf.origin)
		var hw := (float(m.get_meta("width", 100.0)) - 20.0) * 0.5
		_at(xf.origin, gx)
		var st := _k("steel")
		var pt := _k("paint")
		var sp := _k("strip")
		var hh := WALL_H * 0.5
		for sd in [-1.0, 1.0]:
			st.cbox(Vector3(sd * (hw + 6.2), 13.0, 0), Vector3(12.0, 11.0, WALL_H + 34.0), 1.6, Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN))
			var y := -hh + 2.0
			var band := 0
			while y < hh:
				if band % 2 == 0:
					pt.box(Vector3(sd * (hw + 0.12), y + 3.0, 0), Vector3(0.2, 5.6, 6.0))
				y += 7.0
				band += 1
			for z in [-4.3, 4.3]:
				sp.beam(Vector3(sd * (hw + 0.12), -hh, z), Vector3(sd * (hw + 0.12), hh + 14.0, z), 0.3)
			# rams that drive the gate leaf (above the rim, out of the flight space)
			for z in [-3.0, 3.0]:
				st.tube(Vector3(sd * (hw + 9.0), hh + 4.0, z), Vector3(sd * (hw + 4.0), hh + 16.0, z), 1.1, 8)
				st.tube(Vector3(sd * (hw + 4.0), hh + 16.0, z), Vector3(sd * (hw - 2.0), hh + 18.5, z), 0.55, 6)
		pt.cbox(Vector3(0, hh + 24.0, 0), Vector3(10.0, 10.0, hw * 2.0 + 30.0), 2.0, Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT))
		st.cbox(Vector3(0, hh + 17.5, 0), Vector3(13.0, 3.0, hw * 2.0 + 24.0), 0.8, Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT))
		sp.box(Vector3(0, hh + 15.9, 0), Vector3(hw * 2.0, 0.3, 1.2))
		var tag := "LOCK %d-%s" % [int(m.get_meta("arena", 0)) + 1, "A" if String(m.get_meta("kind", "")) == "entry" else "B"]
		_label(tag, Transform3D(Basis.IDENTITY, Vector3(0, hh + 24.0, 5.08)), 6.0, gx, 0.9)
		count += 1
	stats["gates"] = count


# --- masts and conduits along the rims ---------------------------------------------
func _pylons() -> void:
	var tops := {-1.0: [], 1.0: []}
	for side in [-1.0, 1.0]:
		var key := "L" if side < 0.0 else "R"
		var s := 40.0 + (0.0 if side < 0.0 else 85.0)
		while s < CanyonPath.LENGTH:
			var f := CanyonPath.frame(s)
			var r := CanyonPath.right(f[1])
			var w := CanyonPath.width(s)
			var base: Vector3 = (f[0] as Vector3) + r * side * (w * 0.5 + 18.0)
			base.y = WALL_H + _crag(key, s) * 0.85 - 4.0
			var xf := Transform3D(Basis(r, Vector3.UP, -CanyonPath.fwd(f[1])), base)
			_at(base, xf)
			var st := _k("steel")
			st.cbox(Vector3(0, 2.0, 0), Vector3(9.0, 9.0, 7.0), 1.5, Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN))
			# a tapering faceted spire
			var ys := [5.0, 20.0, 21.0, 34.0, 35.0, 47.0, 48.0, 56.0]
			var prev := PackedVector3Array()
			for i in ys.size():
				var rad := lerpf(2.8, 0.7, ys[i] / 56.0)
				var ring := KitMesh.ring(Vector3(0, ys[i], 0), rad, 6, 0.3)
				if prev.size() > 0:
					(_k("strip") if i % 2 == 0 and i < 7 else st).prism(prev, ring, false, i == ys.size() - 1)
				prev = ring
			# the floating ring: no visible support
			var pr := _k("paint")
			for i in 8:
				var a0 := TAU * i / 8.0
				var a1 := TAU * (i + 1) / 8.0
				pr.beam(Vector3(cos(a0) * 5.5, 51.0, sin(a0) * 5.5), Vector3(cos(a1) * 5.5, 51.0, sin(a1) * 5.5), 0.6)
				if i % 2 == 0:
					_k("strip").box(Vector3(cos(a0) * 5.5, 51.0, sin(a0) * 5.5), Vector3(0.9, 0.9, 0.9))
			_k("lamp").box(Vector3(0, 57.0, 0), Vector3(1.0, 1.4, 1.0))
			tops[side].append(xf * Vector3(0, 40.0, 0))
			s += 170.0
	var cables := 0
	for side in [-1.0, 1.0]:
		var t: Array = tops[side]
		for i in t.size() - 1:
			_conduit(t[i], t[i + 1], 0.6)
			cables += 1
	var tl: Array = tops[-1.0]
	var tr: Array = tops[1.0]
	for i in range(0, mini(tl.size(), tr.size()), 3):
		_conduit(tl[i] + Vector3.UP * 8.0, tr[i] + Vector3.UP * 8.0, 0.35)
		cables += 1
	stats["pylons"] = tl.size() + tr.size()
	stats["cables"] = cables


## A rigid, straight conduit with glowing nodes.
func _conduit(a: Vector3, b: Vector3, r: float) -> void:
	_at((a + b) * 0.5)
	_k("steel").tube(a, b, r, 6, false)
	var n := int(a.distance_to(b) / 24.0)
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		_k("strip").tube(p - (b - a).normalized() * 0.5, p + (b - a).normalized() * 0.5, r * 1.6, 6)


# --- pipes in their wall grooves ---------------------------------------------------
func _pipes_geo() -> void:
	var count := 0
	for side in [-1.0, 1.0]:
		var key := "L" if side < 0.0 else "R"
		for g in grooves[key]:
			var s: float = g[0] - 8.0
			var prev := PackedVector3Array()
			var last_bracket := -100.0
			var last_collar: float = g[0]
			var last_box: float = g[0] + 20.0
			while s <= g[1] + 8.0:
				var f := CanyonPath.frame(s)
				var r := CanyonPath.right(f[1])
				var fw := CanyonPath.fwd(f[1])
				var w := CanyonPath.width(s)
				var c: Vector3 = CanyonPath.world(s, side * (w * 0.5 + 1.7), g[2])
				_at(c)
				var ring := PackedVector3Array()
				for j in 6:
					var a := TAU * j / 6.0
					ring.append(c + (r * cos(a) + Vector3.UP * sin(a)) * 1.25)
				if prev.size() > 0:
					_k("steel").prism(prev, ring)
				prev = ring
				var bas := Basis(r, Vector3.UP, -fw)
				if s - last_bracket >= 12.0 and s > g[0] and s < g[1]:
					_k("steel").cbox(CanyonPath.world(s, side * (w * 0.5 + 1.95), g[2]), Vector3(3.3, 3.3, 0.8), 0.4, bas)
					last_bracket = s
				if s - last_collar >= 24.0 and s < g[1]:
					_k("strip").tube(c + fw * 0.4, c - fw * 0.4, 1.42, 6)
					last_collar = s
				if s - last_box >= 70.0 and s < g[1] - 10.0:
					_k("paint").cbox(CanyonPath.world(s, side * (w * 0.5 + 1.75), g[2]), Vector3(3.0, 3.6, 2.8), 0.5, bas)
					last_box = s
				s += DS
			count += 1
	stats["pipes"] = count


# --- hangar doors in the arena basins ---------------------------------------------
func _doors_geo() -> void:
	var count := 0
	for side in [-1.0, 1.0]:
		var key := "L" if side < 0.0 else "R"
		for c in cuts[key]:
			if String(c[5]) != "door":
				continue
			var sd: float = c[4]
			var f := CanyonPath.frame(sd)
			var r := CanyonPath.right(f[1])
			var fw := CanyonPath.fwd(f[1])
			var w := CanyonPath.width(sd)
			var o: Vector3 = CanyonPath.world(sd, side * w * 0.5, 0.0)
			# local: x along the canyon, y up, z into the rock
			var dx := Transform3D(Basis(fw, Vector3.UP, r * side), o)
			_at(o, dx)
			var hw: float = (c[1] - c[0]) * 0.5
			var h: float = c[2] - 1.0
			var st := _k("steel")
			var pt := _k("paint")
			var sp := _k("strip")
			var up := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
			st.cbox(Vector3(-hw - 1.3, h * 0.5, 1.25), Vector3(2.6, 2.3, h + 2.0), 0.5, up)
			st.cbox(Vector3(hw + 1.3, h * 0.5, 1.25), Vector3(2.6, 2.3, h + 2.0), 0.5, up)
			st.cbox(Vector3(0, h + 1.6, 1.25), Vector3(2.3, 3.2, hw * 2.0 + 5.2), 0.5, Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT))
			for sx in [-1.0, 1.0]:
				st.cbox(Vector3(sx * (hw - 2.2), h - 2.2, 1.25), Vector3(2.3, 1.8, 6.5), 0.3, Basis(Vector3.BACK, deg_to_rad(sx * 45.0)) * Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT))
			var y := 0.0
			var i := 0
			while y < h - 0.1:
				var hh := minf(2.5, h - y)
				(pt if i % 3 == 0 else st).cbox(Vector3(0, y + hh * 0.5, 2.15), Vector3(0.4, hh - 0.15, hw * 2.0), 0.12, Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT))
				y += 2.5
				i += 1
			st.box(Vector3(0, h * 0.5, 1.9), Vector3(0.6, h, 0.2))
			for sx in [-1.0, 1.0]:
				sp.beam(Vector3(sx * (hw + 0.1), 0.0, 0.08), Vector3(sx * (hw + 0.1), h, 0.08), 0.22)
			sp.beam(Vector3(-hw, h + 0.1, 0.08), Vector3(hw, h + 0.1, 0.08), 0.22)
			var ai := 0
			for k in CanyonPath.NODES.size():
				if sd > CanyonPath.NODES[k][0] - 100.0 and sd < CanyonPath.NODES[k][1] + 100.0:
					ai = k
			_label("BAY %d-%s%d" % [ai + 1, "W" if side < 0.0 else "E", count % 2 + 1], Transform3D(Basis(Vector3(-1, 0, 0), Vector3.UP, Vector3(0, 0, -1)), Vector3(0, h + 1.6, 0.05)), 2.2, dx)
			count += 1
	stats["doors"] = count


# --- trench markers, radiator banks, scrap, wrecks -----------------------------------
func _plates_geo() -> void:
	for side in [-1.0, 1.0]:
		var key := "L" if side < 0.0 else "R"
		for c in cuts[key]:
			if String(c[5]) == "plate":
				var s: float = c[4]
				var f := CanyonPath.frame(s)
				var r := CanyonPath.right(f[1])
				var fw := CanyonPath.fwd(f[1])
				var w := CanyonPath.width(s)
				var N: Vector3 = r * side
				var vc: float = (c[2] + c[6]) * 0.5
				var o: Vector3 = CanyonPath.world(s, side * w * 0.5, vc)
				var px := Transform3D(Basis(fw, Vector3.UP, N), o)
				_at(o, px)
				_k("steel").cbox(Vector3(0, 0, 0.45), Vector3(0.5, 7.0, 13.0), 0.5, Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT))
				for y in [-3.7, 3.7]:
					_k("strip").box(Vector3(0, y, 0.18), Vector3(12.0, 0.22, 0.12))
				var viewer_right: Vector3 = N.cross(Vector3.UP)
				var lb := Basis(px.basis.inverse() * viewer_right, Vector3.UP, px.basis.inverse() * -N)
				_label("T-7  KM %.1f" % (s / 1000.0), Transform3D(lb, Vector3(0, 0.2, 0.15)), 3.6, px, 0.92)
			elif String(c[5]) == "radiator":
				var s0: float = c[0]
				var s1: float = c[1]
				var s := s0 + 0.6
				while s < s1:
					var f := CanyonPath.frame(s)
					var r := CanyonPath.right(f[1])
					var fw := CanyonPath.fwd(f[1])
					var w := CanyonPath.width(s)
					var o: Vector3 = CanyonPath.world(s, side * w * 0.5, (c[2] + c[6]) * 0.5)
					_at(o, Transform3D(Basis(r * side, Vector3.UP, -fw), o))
					_k("steel").cbox(Vector3(1.2, 0, 0), Vector3(2.0, c[2] - c[6] - 2.0, 0.24), 0.08)
					s += 1.1
				for vv in [c[6] + 0.6, c[2] - 0.6]:
					var sm: float = (s0 + s1) * 0.5
					var f := CanyonPath.frame(sm)
					var r := CanyonPath.right(f[1])
					var w := CanyonPath.width(sm)
					var o: Vector3 = CanyonPath.world(sm, side * w * 0.5, vv)
					_at(o, Transform3D(Basis(r * side, Vector3.UP, -CanyonPath.fwd(f[1])), o))
					_k("paint").cbox(Vector3(1.2, 0, 0), Vector3(2.3, 1.2, s1 - s0 + 1.0), 0.3)
					_k("strip").box(Vector3(0.12, 0.7 if vv < 30.0 else -0.7, 0), Vector3(0.1, 0.15, s1 - s0))


## Junk half-buried in the sand: torn plates, conduit lengths, crates.
func _scrap_around(c: Vector3, n: int, rad: float) -> void:
	for i in n:
		var p := c + Vector3(rng.randf_range(-rad, rad), 0, rng.randf_range(-rad, rad))
		p.y = rng.randf_range(-0.4, 0.1)
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.6, 0.6), rng.randf() * TAU, rng.randf_range(-0.6, 0.6)))
		_at(p, Transform3D(b, p))
		match rng.randi() % 3:
			0:
				_k("steel" if rng.randf() < 0.6 else "paint").cbox(Vector3.ZERO, Vector3(rng.randf_range(1.5, 4.0), 0.25, rng.randf_range(1.0, 3.0)), 0.1)
			1:
				_k("steel").tube(Vector3(-rng.randf_range(1.0, 3.0), 0, 0), Vector3(rng.randf_range(1.0, 3.0), 0, 0), rng.randf_range(0.3, 0.6), 6)
			_:
				var sz := rng.randf_range(0.8, 1.6)
				_k("paint" if rng.randf() < 0.5 else "steel").cbox(Vector3(0, sz * 0.3, 0), Vector3(sz, sz * 0.8, sz * 1.3), sz * 0.15)
	stats["scrap"] = int(stats.get("scrap", 0)) + n


func _scrap() -> void:
	var s := 120.0
	while s < CanyonPath.LENGTH - 60.0:
		if rng.randf() < 0.45 and not CanyonPath.in_branch(s, 40.0):
			var w := CanyonPath.width(s)
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			_scrap_around(CanyonPath.world(s, side * rng.randf_range(4.0, w * 0.5 - 4.0), 0.0), rng.randi_range(2, 5), 5.0)
		s += 45.0


## Dead frames from earlier fights, half sunk in the sand.
func _wrecks() -> void:
	var spots := [[620.0, 18.0, 2.4], [1352.0, 15.0, 2.6], [2480.0, -60.0, 3.0], [2560.0, 70.0, 2.2], [3240.0, -14.0, 2.5]]
	for sp in spots:
		var m := FlightModel.new()
		m.palette = {"body": Color(0.3, 0.28, 0.27), "dark": Color(0.1, 0.09, 0.09), "accent": Color(0.28, 0.1, 0.08),
			"glow": Color(0.06, 0.06, 0.06), "flame": Color(0, 0, 0)}
		m.process_mode = Node.PROCESS_MODE_DISABLED
		var p := CanyonPath.world(sp[0], sp[1], 0.35 * sp[2])
		m.transform = Transform3D(Basis.from_euler(Vector3(rng.randf_range(-1.7, -1.3), rng.randf() * TAU, rng.randf_range(-0.6, 0.6))).scaled(Vector3.ONE * sp[2]), p)
		out.add_child(m)
		_scrap_around(p, 8, 8.0)
	stats["wrecks"] = spots.size()


# --- hide the old box visuals (collision stays) ---------------------------------
func _hide_boxes() -> void:
	var hidden := 0
	for c in lvl.get_children():
		if not (c is StaticBody3D):
			continue
		var nm := String(c.name).get_slice("_", 0)
		if nm in ["WallL", "WallR", "Floor", "Mesa", "Pillar", "Overhang", "Boulder", "Island", "Arch", "FinishPostL", "FinishPostR", "FinishBar", "StartCap", "EndCap",
				"Roof", "DrillWallL", "DrillWallR", "DrillWallT", "Plug"]:
			var mi := c.get_node_or_null("Mesh") as MeshInstance3D
			if mi:
				mi.visible = false
				hidden += 1
	stats["hidden"] = hidden
