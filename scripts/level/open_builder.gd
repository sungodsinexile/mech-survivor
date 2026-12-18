class_name OpenBuilder
extends CanyonDresser
## Builds the OPEN FIELD from the level kit. Unlike the canyon (dressing baked
## boxes), every solid thing here gets its collision from the same numbers as its
## visuals: the ground is a trimesh of its own surface, columns are their boxes,
## domes their spheres, towers their cylinders.

var placed := []          # [x, z, radius, y_top]  (cylinders, for spacing and spawns)
var mounts := []          # [position, facing, arena]
var n_plain := FastNoiseLite.new()
var n_rip := FastNoiseLite.new()


func build(f: Node3D) -> void:
	lvl = f
	to_local = Transform3D.IDENTITY
	rng.seed = 9090
	_materials()
	_noises()
	n_plain.seed = 21
	n_plain.frequency = 0.0035
	n_plain.fractal_octaves = 3
	n_rip.seed = 22
	n_rip.frequency = 0.03
	out = Node3D.new()
	out.name = "Dressing"
	_ground()
	_arena_sets()
	_buttes()
	_rock_fields()
	_domes(4)
	_towers(5)
	_guideways()
	_survey()
	_horizon()
	_starliner()
	_surface()
	_flush()
	f.add_child(out)


## Ground height (dunes and swells, gentle).
func g(x: float, z: float) -> float:
	return 3.0 + 5.0 * n_plain.get_noise_2d(x, z) + 0.6 * n_rip.get_noise_2d(x * 1.7, z)


func blocked(p: Vector3, r: float) -> bool:
	for c in placed:
		if Vector2(p.x - c[0], p.z - c[1]).length() < r + c[2] and p.y < c[3] + r:
			return true
	return p.y < g(p.x, p.z) + r


## Something already standing here (ignores the ground)?
func crowded(x: float, z: float, r: float) -> bool:
	for c in placed:
		if Vector2(x - c[0], z - c[1]).length() < r + c[2]:
			return true
	return false


func _body(xf: Transform3D, shape: Shape3D) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = Game.LAYER_WORLD
	b.transform = xf
	var cs := CollisionShape3D.new()
	cs.shape = shape
	b.add_child(cs)
	out.add_child(b)


func _box_body(xf: Transform3D, size: Vector3) -> void:
	var bs := BoxShape3D.new()
	bs.size = size
	_body(xf, bs)


func _route_clear(p: Vector3, r: float) -> bool:
	var s := -p.z
	var u := p.x - OpenField.cx(s)
	return absf(u) > r + 30.0 or absf(p.y - OpenField.line_v(s)) > r + 30.0


# --- ground --------------------------------------------------------------------
func _ground() -> void:
	var cell := 12.5
	var x0 := -1150.0
	var z := 300.0
	var chunks := 0
	while z > -(OpenField.LENGTH + 400.0):
		var x := x0
		while x < 1150.0:
			var k := KitMesh.new()
			for i in 16:
				for j in 16:
					var ax := x + i * cell
					var az := z - j * cell
					var p00 := Vector3(ax, g(ax, az), az)
					var p10 := Vector3(ax + cell, g(ax + cell, az), az)
					var p11 := Vector3(ax + cell, g(ax + cell, az - cell), az - cell)
					var p01 := Vector3(ax, g(ax, az - cell), az - cell)
					k.quad(p00, p10, p11, p01, (p00 + p11) * 0.5 - Vector3.UP * 30.0)
			var mi := MeshInstance3D.new()
			mi.mesh = k.commit()
			mi.material_override = M["sand"]
			out.add_child(mi)
			var sh := ConcavePolygonShape3D.new()
			sh.backface_collision = true
			sh.set_faces(k.verts)
			_body(Transform3D.IDENTITY, sh)
			chunks += 1
			x += 200.0
		z -= 200.0
	stats["ground_chunks"] = chunks


# --- the three arenas' set pieces --------------------------------------------------
func _arena_sets() -> void:
	# 1, THE RELAY: three comm towers in a triangle, two ore tenders overhead.
	var c1 := OpenField.at(OpenField.ARENAS[0][0])
	for i in 3:
		var a := TAU * i / 3.0 + 0.4
		var tp := c1 + Vector3(cos(a), 0, sin(a)) * 70.0
		_tower(tp, 165.0, 0, c1)
	for i in 2:
		var p := c1 + Vector3(rng.randf_range(-120, 120), 70.0 + i * 45.0, rng.randf_range(-120, 120))
		var bs := rng.randf_range(18.0, 26.0)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p)
		_barge(xf, Vector3(bs * 1.6, bs * 0.6, bs))
		_box_body(xf, Vector3(bs * 1.6, bs * 0.6, bs))
		placed.append([p.x, p.z, bs, p.y + bs * 0.3])
	# 2, THE DOMES: two habitat domes and a floating rock field.
	var c2 := OpenField.at(OpenField.ARENAS[1][0])
	_dome(c2 + Vector3(-85, 0, 40), 72.0, 1)
	_dome(c2 + Vector3(95, 0, -70), 48.0, 1)
	_rock_cluster(c2 + Vector3(20, 130, 20), 7, 1)
	# 3, OPEN SKY: two short towers for the turrets, a few rocks high up. The ace
	# fight happens in clear air.
	var c3 := OpenField.at(OpenField.ARENAS[2][0])
	for sd in [-1.0, 1.0]:
		_tower(c3 + Vector3(sd * 120.0, 0, sd * 30.0), 130.0, 2, c3)
	_rock_cluster(c3 + Vector3(-60, 190, -90), 4, 2)


# --- columns, rocks, domes, towers --------------------------------------------------
func _buttes() -> void:
	var n := 0
	for attempt in 60:
		if n >= 18:
			break
		var s := rng.randf_range(150.0, OpenField.LENGTH - 150.0)
		var r := rng.randf_range(22.0, 55.0)
		var u := (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(r + 45.0, 560.0)
		var base := OpenField.at(s, u)
		if OpenField._in_arena(s, r + 40.0) or crowded(base.x, base.z, r + 30.0):
			continue
		var h := rng.randf_range(60.0, 230.0)
		var gy := g(base.x, base.z) - 3.0
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(base.x, gy + h * 0.5, base.z))
		_column_rock(xf, Vector3(r * 2.0, h, r * 2.0))
		_box_body(xf, Vector3(r * 2.0, h, r * 2.0))
		placed.append([base.x, base.z, r * 1.42, gy + h])
		n += 1
	stats["buttes"] = n


func _rock_fields() -> void:
	var n := 0
	for attempt in 40:
		if n >= 10:
			break
		var s := rng.randf_range(200.0, OpenField.LENGTH - 200.0)
		if OpenField._in_arena(s, 80.0):
			continue
		var c := OpenField.at(s, rng.randf_range(-450.0, 450.0), rng.randf_range(50.0, 200.0))
		_rock_cluster(c, rng.randi_range(5, 9), -1)
		n += 1
	stats["rock_fields"] = n


func _rock_cluster(c: Vector3, count: int, _arena: int) -> void:
	for i in count:
		var r := rng.randf_range(5.0, 16.0)
		var p := c + Vector3(rng.randf_range(-40, 40), rng.randf_range(-20, 20), rng.randf_range(-40, 40))
		if not _route_clear(p, r) or blocked(p, r + 4.0):
			continue
		_at(p, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p))
		_k("dark").blob(Vector3.ZERO, r, rng)
		var sh := SphereShape3D.new()
		sh.radius = r * 0.9
		_body(Transform3D(Basis.IDENTITY, p), sh)
		placed.append([p.x, p.z, r, p.y + r])


func _domes(count: int) -> void:
	var n := 0
	for attempt in 40:
		if n >= count:
			break
		var s := rng.randf_range(200.0, OpenField.LENGTH - 200.0)
		var R := rng.randf_range(35.0, 70.0)
		var p := OpenField.at(s, (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(R + 60.0, 450.0))
		if OpenField._in_arena(s, R + 40.0) or crowded(p.x, p.z, R + 30.0):
			continue
		_dome(p, R, -1)
		n += 1
	stats["domes"] = n + 2


## A habitat dome: geodesic-ish hemisphere (collision: its sphere), airlocks.
func _dome(p: Vector3, R: float, arena: int) -> void:
	var gy := g(p.x, p.z) - 2.0
	var c := Vector3(p.x, gy, p.z)
	_at(c, Transform3D(Basis.IDENTITY, c))
	var seg := 24
	var lats := [0.0, 12.0, 26.0, 40.0, 55.0, 70.0, 90.0]
	var rings := []
	for e in lats:
		var er := deg_to_rad(e)
		var ring := PackedVector3Array()
		for i in seg:
			var a := TAU * i / seg + (0.13 if int(e) % 2 == 0 else 0.0)
			ring.append(Vector3(cos(er) * cos(a), sin(er), cos(er) * sin(a)) * R)
		rings.append(ring)
	for li in rings.size() - 1:
		var mat := "paint" if li == 1 else "steel"
		var k := _k(mat)
		var r0: PackedVector3Array = rings[li]
		var r1: PackedVector3Array = rings[li + 1]
		for i in seg:
			var j := (i + 1) % seg
			k.quad(r0[i], r0[j], r1[j], r1[i], Vector3.ZERO)
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		_k("strip").beam(Vector3(cos(a0) * R * 0.985, 9.0, sin(a0) * R * 0.985), Vector3(cos(a1) * R * 0.985, 9.0, sin(a1) * R * 0.985), 0.5)
	var sh := SphereShape3D.new()
	sh.radius = R
	_body(Transform3D(Basis.IDENTITY, c), sh)
	placed.append([c.x, c.z, R, c.y + R])
	# airlocks, each solid
	for i in 3:
		var a := TAU * i / 3.0 + rng.randf()
		var dir := Vector3(cos(a), 0, sin(a))
		var ap := c + dir * (R - 2.0) + Vector3.UP * 5.0
		var xf := Transform3D(Basis.looking_at(dir, Vector3.UP), ap)
		_at(ap, xf)
		_k("steel").cbox(Vector3.ZERO, Vector3(10.0, 9.0, 12.0), 1.2)
		_k("strip").box(Vector3(0, 3.2, -6.02), Vector3(6.0, 0.4, 0.1))
		_label("HAB-%d" % (int(absf(c.z)) % 9 + 1), Transform3D(Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD), Vector3(0, 0.5, -6.05)), 1.8, xf)
		_box_body(xf, Vector3(10.0, 9.0, 12.0))
	if arena >= 0:
		for i in 3:
			var a := TAU * i / 3.0 + 0.9
			var e := deg_to_rad(rng.randf_range(25.0, 45.0))
			var nrm := Vector3(cos(e) * cos(a), sin(e), cos(e) * sin(a))
			mounts.append([c + nrm * (R + 2.5), nrm, arena])


func _towers(count: int) -> void:
	var n := 0
	for attempt in 40:
		if n >= count:
			break
		var s := rng.randf_range(250.0, OpenField.LENGTH - 250.0)
		var p := OpenField.at(s, (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(80.0, 380.0))
		if OpenField._in_arena(s, 60.0) or crowded(p.x, p.z, 30.0):
			continue
		_tower(p, rng.randf_range(120.0, 170.0), -1, OpenField.at(s))
		n += 1
	stats["towers"] = n + 5


## Comm tower: faceted spire (collision: a cylinder), lit bands, a dish. Turret
## mounts on its sides face `toward`.
func _tower(p: Vector3, h: float, arena: int, toward: Vector3) -> void:
	var gy := g(p.x, p.z) - 2.0
	var base := Vector3(p.x, gy, p.z)
	var xf := Transform3D(Basis.IDENTITY, base)
	_at(base, xf)
	var st := _k("steel")
	st.cbox(Vector3(0, 3.0, 0), Vector3(14.0, 14.0, 8.0), 2.0, Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN))
	var prev := PackedVector3Array()
	var ys := [6.0, h * 0.3, h * 0.3 + 1.5, h * 0.6, h * 0.6 + 1.5, h * 0.88, h * 0.88 + 1.5, h]
	for i in ys.size():
		var rad := lerpf(4.4, 2.0, ys[i] / h)
		var ring := KitMesh.ring(Vector3(0, ys[i], 0), rad, 6, 0.3)
		if prev.size() > 0:
			(_k("strip") if i % 2 == 0 and i < 7 else st).prism(prev, ring, false, i == ys.size() - 1)
		prev = ring
	_k("paint").cbox(Vector3(0, h * 0.75, 3.0), Vector3(9.0, 6.0, 1.4), 0.8, Basis(Vector3.RIGHT, Vector3.UP, Vector3.BACK).rotated(Vector3.RIGHT, -0.35))
	_k("lamp").box(Vector3(0, h + 1.0, 0), Vector3(1.2, 2.0, 1.2))
	var cyl := CylinderShape3D.new()
	cyl.radius = 4.5
	cyl.height = h
	_body(Transform3D(Basis.IDENTITY, base + Vector3.UP * h * 0.5), cyl)
	var sh2 := BoxShape3D.new()
	sh2.size = Vector3(14.0, 8.0, 14.0)
	_body(Transform3D(Basis.IDENTITY, base + Vector3.UP * 3.0), sh2)
	placed.append([base.x, base.z, 8.0, gy + h])
	var out_dir := Vector3(toward.x - base.x, 0, toward.z - base.z)
	out_dir = out_dir.normalized() if out_dir.length() > 1.0 else Vector3.FORWARD
	var nm := 3 if arena >= 0 else 1
	for i in nm:
		var d := out_dir.rotated(Vector3.UP, (i - (nm - 1) * 0.5) * 0.7)
		mounts.append([base + d * 7.0 + Vector3.UP * lerpf(45.0, h * 0.7, float(i) / maxf(nm - 1, 1)), d, arena])


# --- elevated maglev lines to weave under and over ---------------------------------
func _guideways() -> void:
	var lines := [[OpenField.at(1550.0, -650.0), OpenField.at(1750.0, 650.0)], [OpenField.at(2900.0, 650.0), OpenField.at(3100.0, -650.0)]]
	var pods := 0
	var y := 14.0
	for ln in lines:
		var a: Vector3 = ln[0]
		var b: Vector3 = ln[1]
		var d := Vector3(b.x - a.x, 0, b.z - a.z)
		var L := d.length()
		var dir := d / L
		var n := int(L / 60.0)
		for i in n + 1:
			var p := a + dir * (L * i / n)
			var gy := g(p.x, p.z) - 1.0
			var pp := Vector3(p.x, (gy + y) * 0.5, p.z)
			var ph := y - gy
			var xf := Transform3D(Basis.looking_at(dir, Vector3.UP), pp)
			_at(pp, xf)
			_k("steel").cbox(Vector3.ZERO, Vector3(4.0, 4.0, ph), 0.8, Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN))
			_box_body(xf, Vector3(4.0, ph, 4.0))
			placed.append([p.x, p.z, 6.0, y + 2.0])
			if i < n:
				var q := a + dir * (L * (i + 0.5) / n)
				var bx := Transform3D(Basis.looking_at(dir, Vector3.UP), Vector3(q.x, y + 1.3, q.z))
				_at(bx.origin, bx)
				_k("steel").cbox(Vector3.ZERO, Vector3(5.0, 2.6, L / n + 0.2), 0.5)
				for sd in [-1.0, 1.0]:
					_k("strip").box(Vector3(sd * 2.55, 0.6, 0), Vector3(0.12, 0.2, L / n))
				_box_body(bx, Vector3(5.0, 2.6, L / n + 0.2))
				placed.append([q.x, q.z, 5.0, y + 3.0])
		for j in 3:
			var t := rng.randf_range(0.15, 0.85)
			var c := a + dir * L * t
			var px := Transform3D(Basis.looking_at(dir, Vector3.UP), Vector3(c.x, y + 2.6 + 1.35, c.z))
			_pod_geo(px, 40 + pods, false)
			_box_body(px, Vector3(4.2, 4.0, 9.6))
			pods += 1
	stats["guideway_pods"] = pods


# --- edges, horizon, landmarks, surface detail -------------------------------------
func _survey() -> void:
	var s := -100.0
	while s < OpenField.LENGTH + 100.0:
		for sd in [-1.0, 1.0]:
			var p := OpenField.at(s, sd * (OpenField.HALF_W + 40.0))
			_spire(Vector3(p.x, g(p.x, p.z) - 1.0, p.z), 60.0, 2.2)
		# stakes along the route: something close to the ground to read speed by
		for sd in [-1.0, 1.0]:
			var q := OpenField.at(s, sd * 45.0)
			var base := Vector3(q.x, g(q.x, q.z), q.z)
			_at(base, Transform3D(Basis.IDENTITY, base))
			_k("steel").cbox(Vector3(0, 1.8, 0), Vector3(0.8, 0.8, 4.0), 0.2, Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN))
			_k("strip").box(Vector3(0, 3.95, 0), Vector3(0.9, 0.3, 0.9))
		s += 100.0


func _spire(base: Vector3, h: float, r: float) -> void:
	_at(base, Transform3D(Basis.IDENTITY, base))
	var prev := PackedVector3Array()
	var ys := [0.0, h * 0.45, h * 0.47, h * 0.8, h * 0.82, h]
	for i in ys.size():
		var ring := KitMesh.ring(Vector3(0, ys[i], 0), lerpf(r, r * 0.3, ys[i] / h), 6)
		if prev.size() > 0:
			(_k("strip") if i % 2 == 0 and i < 5 else _k("steel")).prism(prev, ring, false, i == ys.size() - 1)
		prev = ring


func _horizon() -> void:
	for i in 34:
		var s := rng.randf_range(-600.0, OpenField.LENGTH + 600.0)
		var u := (1.0 if i % 2 == 0 else -1.0) * rng.randf_range(950.0, 1700.0)
		var p := OpenField.at(s, u)
		var r := rng.randf_range(80.0, 240.0)
		var h := rng.randf_range(120.0, 460.0)
		_column_rock(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(p.x, h * 0.5 - 10.0, p.z)), Vector3(r * 2.0, h, r * 2.0))
	for s in [-700.0, OpenField.LENGTH + 700.0]:
		for j in 5:
			var p := OpenField.at(s, (j - 2) * 400.0)
			_column_rock(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(p.x, 140.0, p.z)), Vector3(300.0, 300.0, 300.0))


## A dead starliner half sunk on the horizon: the landmark you navigate by.
func _starliner() -> void:
	var o := Vector3(-1550.0, 20.0, -2500.0)
	var xf := Transform3D(Basis(Vector3.UP, 0.35) * Basis(Vector3.BACK, 0.12), o)
	_at(o, xf)
	var st := _k("steel")
	var pt := _k("paint")
	var segs := [[0.0, 170.0, 130.0], [170.0, 200.0, 150.0], [360.0, 210.0, 160.0], [550.0, 190.0, 150.0], [720.0, 150.0, 110.0], [850.0, 90.0, 70.0]]
	for sg in segs:
		st.cbox(Vector3(0, 0, -sg[0]), Vector3(sg[1], sg[2], 175.0), 30.0)
		pt.cbox(Vector3(0, sg[2] * 0.18, -sg[0]), Vector3(sg[1] + 2.0, 12.0, 160.0), 4.0)
		for rz in [-60.0, 0.0, 60.0]:
			st.cbox(Vector3(0, 0, -sg[0] + rz), Vector3(sg[1] + 6.0, sg[2] + 6.0, 6.0), 26.0)
	# the drive section at the stern, and a broken spine
	for x in [-55.0, 55.0]:
		st.tube(Vector3(x, -10, 60), Vector3(x, -10, 150), 38.0, 8)
	st.beam(Vector3(0, 70, -900), Vector3(30, 110, -1050), 14.0)
	_label("CSV ORISON", Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3(-106.0, 30.0, -300.0)), 40.0, xf, 0.8)


func _surface() -> void:
	var n := 0
	var s := -60.0
	while s < OpenField.LENGTH + 60.0:
		for j in rng.randi_range(1, 3):
			var u := rng.randf_range(-380.0, 380.0)
			var p := OpenField.at(s + rng.randf_range(-8, 8), u)
			var r := rng.randf_range(0.6, 2.6)
			var c := Vector3(p.x, g(p.x, p.z) - 0.35 * r, p.z)
			_at(c, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), c))
			_k("dark").blob(Vector3.ZERO, r, rng, Vector3(1.3, 0.7, 1.0))
			n += 1
		s += 18.0
	stats["rubble"] = n
