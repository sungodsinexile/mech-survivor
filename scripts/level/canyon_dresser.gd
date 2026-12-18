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
## and adds the trench's industrial bones: the ore rail down the canyon floor
## (with wagons, some derailed), pylons and cables along the rims, pipe runs in
## grooves along the walls, hangar doors in the arena basins, and lock-gate frames
## around every arena barrier.
##
## The rule: nothing visible sits in front of a collision surface (so you never
## clip through rock that looks solid), and nothing solid is invisible. Every new
## solid thing (the wagons) brings its own collision.

const WALL_H := CanyonPath.WALL_H
const DS := 5.0            # wall column spacing along the canyon
const DV := 2.5            # wall row spacing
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
	_materials()
	_noises()
	out = Node3D.new()
	out.name = "Dressing"
	_plan()
	_walls()
	_mesa()
	_caps()
	_floor()
	_talus()
	_rail()
	_props()
	_lock_gates()
	_pylons()
	_pipes_geo()
	_doors_geo()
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
				cuts[key].append([sd - 19.0, sd + 19.0, 31.0, 2.4, sd])
	# Rail tunnel portals: start cap, end cap and both ends of the mesa.
	for key in ["SC", "EC", "MF", "MB"]:
		cuts[key] = [[-7.5, 7.5, 12.0, 2.4, 0.0]]
		grooves[key] = []
	for key in ["ML", "MR"]:
		cuts[key] = []
		grooves[key] = []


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
		if p > c[0] - 1.5 and p < c[1] + 1.5 and v < c[2] + 1.5:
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
	var s0 := CanyonPath.BRANCH[0] + 30.0 - 4.0
	var s1 := CanyonPath.BRANCH[1] - 70.0 + 44.0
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
			s += 9.0
	stats["rubble"] = n


# --- the ore rail ----------------------------------------------------------------
func _rail() -> void:
	var mesa: Array = stats["mesa"]
	var s := -60.0
	var last_sleeper := -100.0
	while s < CanyonPath.LENGTH + 55.0:
		var s2 := s + DS
		if s2 > mesa[0] and s < mesa[1]:
			s = s2
			continue
		var f := CanyonPath.frame(s)
		var f2 := CanyonPath.frame(s2)
		var r: Vector3 = CanyonPath.right(f[1])
		var r2: Vector3 = CanyonPath.right(f2[1])
		var a: Vector3 = f[0]
		var b: Vector3 = f2[0]
		_at(a)
		var bed := _k("dark")
		var c := (a + b) * 0.5 - Vector3.UP * 5.0
		var up := Vector3.UP
		bed.quad(a - r * 2.2 + up * 0.3, b - r2 * 2.2 + up * 0.3, b + r2 * 2.2 + up * 0.3, a + r * 2.2 + up * 0.3, c)
		bed.quad(a - r * 3.4 - up * 0.5, b - r2 * 3.4 - up * 0.5, b - r2 * 2.2 + up * 0.3, a - r * 2.2 + up * 0.3, c)
		bed.quad(a + r * 3.4 - up * 0.5, b + r2 * 3.4 - up * 0.5, b + r2 * 2.2 + up * 0.3, a + r * 2.2 + up * 0.3, c)
		var st := _k("steel")
		for side in [-0.9, 0.9]:
			st.beam(a + r * side + up * 0.62, b + r2 * side + up * 0.62, 0.3)
		if s - last_sleeper >= 2.5:
			var sb := _k("dark")
			var fw := CanyonPath.fwd(f[1])
			sb.box(a + up * 0.38, Vector3(3.0, 0.2, 0.55), Basis(r, up, -fw))
			last_sleeper = s
		s = s2
	_wagons()


## Ore wagons on the rail, some derailed. Solid (they bring collision).
func _wagons() -> void:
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
			var pos: Vector3 = (f[0] as Vector3) + Vector3.UP * 2.3
			if derail:
				var sd := 1.0 if rng.randf() < 0.5 else -1.0
				basis = basis * Basis(Vector3.BACK, sd * deg_to_rad(rng.randf_range(70.0, 100.0)))
				basis = Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)) * basis
				pos += r * sd * 6.5 - Vector3.UP * 0.4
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
			_wagon_geo(xf, count)
			count += 1
	stats["wagons"] = count


func _wagon_geo(xf: Transform3D, i: int) -> void:
	_at(xf.origin, xf)
	var st := _k("steel")
	st.box(Vector3(0, -1.55, 0), Vector3(3.2, 0.5, 9.2))
	for z in [-3.2, 3.2]:
		for x in [-1.25, 1.25]:
			st.box(Vector3(x, -1.75, z), Vector3(0.4, 0.9, 0.9))
	# The bin: tapered, painted, ribbed.
	var r0 := PackedVector3Array([Vector3(-1.5, -1.3, -4.4), Vector3(1.5, -1.3, -4.4), Vector3(2.05, 1.6, -4.7), Vector3(-2.05, 1.6, -4.7)])
	var r1 := PackedVector3Array([Vector3(-1.5, -1.3, 4.4), Vector3(1.5, -1.3, 4.4), Vector3(2.05, 1.6, 4.7), Vector3(-2.05, 1.6, 4.7)])
	_k("paint" if i % 3 != 1 else "steel").prism(r0, r1, true, true)
	for z in [-3.0, -1.0, 1.0, 3.0]:
		st.box(Vector3(-1.95, 0.2, z), Vector3(0.25, 2.6, 0.4))
		st.box(Vector3(1.95, 0.2, z), Vector3(0.25, 2.6, 0.4))
	_k("dark").blob(Vector3(0, 1.4, 0), 2.6, rng, Vector3(0.7, 0.32, 1.6))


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


## Hovering ore barge (box local: x length, y height, z beam).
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
	var xs := [-L * 0.5, -L * 0.36, L * 0.36, L * 0.5]
	var sc := [0.78, 1.0, 1.0, 0.78]
	var lift := [0.22 * H, 0.0, 0.0, 0.22 * H]
	for i in 3:
		st.prism(hull.call(xs[i], sc[i], lift[i]), hull.call(xs[i + 1], sc[i + 1], lift[i + 1]), i == 0, i == 2)
	var pt := _k("paint")
	for z in [-1.0, 1.0]:
		pt.box(Vector3(0, yd - 0.05 * H, z * (W * 0.5 - 0.2)), Vector3(L * 0.7, 0.09 * H, 0.45))
		for i in 6:
			st.box(Vector3(lerpf(-L * 0.33, L * 0.33, i / 5.0), yd - 0.14 * H, z * (W * 0.47)), Vector3(0.7, 0.26 * H, 0.5))
	# The cargo: a lumpy ore ridge.
	var ore := _k("dark")
	var prev := PackedVector3Array()
	for i in 6:
		var x := lerpf(-L * 0.38, L * 0.38, i / 5.0)
		var pk := yd + (H * 0.5 - yd) * rng.randf_range(0.55, 0.95) * (0.6 if i == 0 or i == 5 else 1.0)
		var off := rng.randf_range(-0.1, 0.1) * W
		var ring := PackedVector3Array([Vector3(x, yd, -0.43 * W), Vector3(x, yd, 0.43 * W), Vector3(x, lerpf(yd, pk, 0.55), 0.3 * W + off),
			Vector3(x, pk, 0.06 * W + off), Vector3(x, pk, -0.08 * W + off), Vector3(x, lerpf(yd, pk, 0.6), -0.3 * W + off)])
		if prev.size() > 0:
			ore.prism(prev, ring, i == 1, i == 5)
		prev = ring
	# Maglev pods with lamps underneath.
	for x in [-L * 0.26, L * 0.26]:
		st.box(Vector3(x, -H * 0.5 + 0.07 * H, 0), Vector3(0.2 * L, 0.12 * H, 0.42 * W))
		_k("lamp").box(Vector3(x, -H * 0.5 + 0.008 * H, 0), Vector3(0.15 * L, 0.012 * H + 0.1, 0.3 * W))


## A steel truss filling a box (local x = length). Painted top chords, lamps below.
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
		if lamps and i % 3 == 1:
			_k("lamp").box(Vector3(x, -hy - 0.45, 0), Vector3(1.4, 0.35, 1.0))


# --- lock gates (around every arena barrier) ---------------------------------------
func _lock_gates() -> void:
	var count := 0
	for m in lvl.get_tree().get_nodes_in_group("barrier"):
		if not lvl.is_ancestor_of(m):
			continue
		var xf := _local(m as Node3D)
		var hw := (float(m.get_meta("width", 100.0)) - 20.0) * 0.5
		_at(xf.origin, Transform3D(xf.basis.orthonormalized(), xf.origin))
		var st := _k("steel")
		var pt := _k("paint")
		var lp := _k("lamp")
		var hh := WALL_H * 0.5
		for sd in [-1.0, 1.0]:
			st.box(Vector3(sd * (hw + 6.2), 13.0, 0), Vector3(12.0, WALL_H + 34.0, 11.0))
			var y := -hh + 2.0
			var band := 0
			while y < hh:
				if band % 2 == 0:
					pt.box(Vector3(sd * (hw + 0.12), y + 3.0, 0), Vector3(0.2, 5.6, 9.0))
				else:
					lp.box(Vector3(sd * (hw + 0.1), y + 3.0, 3.6), Vector3(0.2, 1.0, 1.0))
					lp.box(Vector3(sd * (hw + 0.1), y + 3.0, -3.6), Vector3(0.2, 1.0, 1.0))
				y += 7.0
				band += 1
		pt.box(Vector3(0, hh + 24.0, 0), Vector3(hw * 2.0 + 30.0, 10.0, 10.0))
		st.box(Vector3(0, hh + 17.5, 0), Vector3(hw * 2.0 + 24.0, 3.0, 13.0))
		for i in 7:
			lp.box(Vector3(lerpf(-hw, hw, i / 6.0), hh + 15.6, 0), Vector3(2.4, 0.6, 1.6))
		count += 1
	stats["gates"] = count


# --- pylons and cables along the rims ----------------------------------------------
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
			var hgt := 48.0
			var b := 4.5
			var tp := 1.3
			for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				st.beam(Vector3(c.x * b, 0, c.y * b), Vector3(c.x * tp, hgt, c.y * tp), 0.55)
			var y := 0.0
			while y < hgt - 4.0:
				var y2 := y + 9.0
				var w0 := lerpf(b, tp, y / hgt)
				var w1 := lerpf(b, tp, y2 / hgt)
				for e in [[Vector2(-1, -1), Vector2(1, -1)], [Vector2(1, -1), Vector2(1, 1)], [Vector2(1, 1), Vector2(-1, 1)], [Vector2(-1, 1), Vector2(-1, -1)]]:
					var a0: Vector2 = e[0]
					var a1: Vector2 = e[1]
					st.beam(Vector3(a0.x * w0, y, a0.y * w0), Vector3(a1.x * w1, y2, a1.y * w1), 0.3)
					st.beam(Vector3(a0.x * w1, y2, a0.y * w1), Vector3(a1.x * w1, y2, a1.y * w1), 0.3)
				y = y2
			_k("paint").box(Vector3(0, hgt, 0), Vector3(20.0, 1.2, 1.6))
			_k("lamp").box(Vector3(0, hgt + 1.4, 0), Vector3(1.2, 1.2, 1.2))
			tops[side].append([xf * Vector3(-9.5, hgt - 0.4, 0), xf * Vector3(9.5, hgt - 0.4, 0), xf * Vector3(0, hgt, 0)])
			s += 170.0
	var cables := 0
	for side in [-1.0, 1.0]:
		var t: Array = tops[side]
		for i in t.size() - 1:
			for j in 2:
				_cable(t[i][j], t[i + 1][j], 7.0)
				cables += 1
	var tl: Array = tops[-1.0]
	var tr: Array = tops[1.0]
	for i in range(0, mini(tl.size(), tr.size()), 2):
		_cable(tl[i][2], tr[i][2], 16.0)
		cables += 1
	stats["pylons"] = tl.size() + tr.size()
	stats["cables"] = cables


func _cable(a: Vector3, b: Vector3, sag: float) -> void:
	_at((a + b) * 0.5)
	var st := _k("steel")
	var prev := a
	for i in range(1, 11):
		var t := i / 10.0
		var p := a.lerp(b, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t)
		st.beam(prev, p, 0.35)
		prev = p


# --- pipes in their wall grooves ---------------------------------------------------
func _pipes_geo() -> void:
	var count := 0
	for side in [-1.0, 1.0]:
		var key := "L" if side < 0.0 else "R"
		for g in grooves[key]:
			var s: float = g[0] - 8.0
			var prev := PackedVector3Array()
			var last_bracket := -100.0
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
				if s - last_bracket >= 12.0 and s > g[0] and s < g[1]:
					var bc: Vector3 = CanyonPath.world(s, side * (w * 0.5 + 1.95), g[2])
					_k("paint").box(bc, Vector3(3.3, 3.3, 0.8), Basis(r, Vector3.UP, -fw))
					last_bracket = s
				s += DS
			count += 1
	stats["pipes"] = count


# --- hangar doors in the arena basins ---------------------------------------------
func _doors_geo() -> void:
	var count := 0
	for side in [-1.0, 1.0]:
		var key := "L" if side < 0.0 else "R"
		for c in cuts[key]:
			var sd: float = c[4]
			var f := CanyonPath.frame(sd)
			var r := CanyonPath.right(f[1])
			var fw := CanyonPath.fwd(f[1])
			var w := CanyonPath.width(sd)
			var o: Vector3 = CanyonPath.world(sd, side * w * 0.5, 0.0)
			# local: x along the canyon, y up, z into the rock
			_at(o, Transform3D(Basis(fw, Vector3.UP, r * side), o))
			var hw: float = (c[1] - c[0]) * 0.5
			var h: float = c[2] - 1.0
			var st := _k("steel")
			var pt := _k("paint")
			st.box(Vector3(-hw - 1.3, h * 0.5, 1.25), Vector3(2.6, h + 2.0, 2.3))
			st.box(Vector3(hw + 1.3, h * 0.5, 1.25), Vector3(2.6, h + 2.0, 2.3))
			st.box(Vector3(0, h + 1.6, 1.25), Vector3(hw * 2.0 + 5.2, 3.2, 2.3))
			var x: float = -hw
			var i := 0
			while x < hw - 0.1:
				(pt if i % 2 == 0 else st).box(Vector3(x + 1.0, h * 0.5, 2.15), Vector3(2.0, h, 0.4))
				x += 2.0
				i += 1
			for lx in [-hw * 0.6, 0.0, hw * 0.6]:
				_k("lamp").box(Vector3(lx, h + 3.6, 0.4), Vector3(2.0, 0.7, 0.7))
			count += 1
	stats["doors"] = count


# --- hide the old box visuals (collision stays) ---------------------------------
func _hide_boxes() -> void:
	var hidden := 0
	for c in lvl.get_children():
		if not (c is StaticBody3D):
			continue
		var nm := String(c.name).get_slice("_", 0)
		if nm in ["WallL", "WallR", "Floor", "Mesa", "Pillar", "Overhang", "Boulder", "Island", "Arch", "FinishPostL", "FinishPostR", "FinishBar", "StartCap", "EndCap"]:
			var mi := c.get_node_or_null("Mesh") as MeshInstance3D
			if mi:
				mi.visible = false
				hidden += 1
	stats["hidden"] = hidden
