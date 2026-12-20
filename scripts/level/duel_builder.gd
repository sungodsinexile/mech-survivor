class_name DuelBuilder
extends OpenBuilder
## THE DUEL: a crater basin built for a 1v1. Room to fly fast in any direction,
## a ring of cliffs, and a few things to fight round and over (buttes, towers,
## domes, floating rock), so there's terrain to use without a maze.

const R_PLAY := 480.0      # soft edge
const R_RIM := 590.0       # the cliffs
const CEIL := 380.0


func build(f: Node3D) -> void:
	lvl = f
	to_local = Transform3D.IDENTITY
	rng.seed = 7171
	_materials()
	_noises()
	n_plain.seed = 31
	n_plain.frequency = 0.004
	n_plain.fractal_octaves = 3
	n_rip.seed = 32
	n_rip.frequency = 0.03
	out = Node3D.new()
	out.name = "Dressing"
	_crater_floor()
	_rim()
	_set_pieces()
	_flush()
	f.add_child(out)


func _route_clear(p: Vector3, r: float) -> bool:
	# keep the spawn approach open
	return Vector2(p.x, p.z - 400.0).length() > r + 60.0


func _crater_floor() -> void:
	var cell := 12.5
	var chunks := 0
	var z := 800.0
	while z > -800.0:
		var x := -800.0
		while x < 800.0:
			if Vector2(x + 100.0, z - 100.0).length() < R_RIM + 260.0:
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
	stats["floor_chunks"] = chunks


## The crater wall: big overlapping column rocks all the way round.
func _rim() -> void:
	var n := 44
	for i in n:
		var a := TAU * i / n + rng.randf_range(-0.03, 0.03)
		var rr := R_RIM + rng.randf_range(-20.0, 40.0)
		var w := rng.randf_range(110.0, 150.0)
		var h := rng.randf_range(230.0, 360.0)
		var p := Vector3(cos(a) * rr, h * 0.5 - 6.0, sin(a) * rr)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p)
		_column_rock(xf, Vector3(w, h, w))
		_box_body(xf, Vector3(w * 0.9, h, w * 0.9))
		placed.append([p.x, p.z, w * 0.7, h])
	# a far ring of mesas beyond the rim, for the skyline
	for i in 16:
		var a := TAU * i / 16.0 + 0.1
		var rr := rng.randf_range(1100.0, 1600.0)
		var r := rng.randf_range(120.0, 260.0)
		var h := rng.randf_range(200.0, 480.0)
		_column_rock(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(cos(a) * rr, h * 0.5 - 10.0, sin(a) * rr)), Vector3(r * 2.0, h, r * 2.0))


## Things to fight round: a central spire, buttes, two towers, two domes,
## floating rock. Kept off the spawn approach.
func _set_pieces() -> void:
	_spire(Vector3(0, g(0, 0) - 2.0, 0), 210.0, 22.0)
	_box_body(Transform3D(Basis.IDENTITY, Vector3(0, 105.0, 0)), Vector3(30.0, 210.0, 30.0))
	placed.append([0.0, 0.0, 24.0, 210.0])
	var butte_spots := [[-230, -120], [210, -210], [-150, 220], [280, 90], [-320, -280]]
	for b in butte_spots:
		var r := rng.randf_range(24.0, 42.0)
		var h := rng.randf_range(70.0, 190.0)
		var gy := g(b[0], b[1]) - 3.0
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(b[0], gy + h * 0.5, b[1]))
		_column_rock(xf, Vector3(r * 2.0, h, r * 2.0))
		_box_body(xf, Vector3(r * 2.0, h, r * 2.0))
		placed.append([float(b[0]), float(b[1]), r * 1.42, gy + h])
	_tower(Vector3(120, 0, -330), 170.0, -1, Vector3.ZERO)
	_tower(Vector3(-330, 0, 60), 150.0, -1, Vector3.ZERO)
	_dome(Vector3(330, 0, -60), 55.0, -1)
	_dome(Vector3(-90, 0, -360), 45.0, -1)
	for c in [Vector3(-120, 150, 40), Vector3(150, 210, -60), Vector3(40, 120, 250), Vector3(-260, 230, -200)]:
		_rock_cluster(c, 5, -1)
	stats["set_pieces"] = placed.size()
