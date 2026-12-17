extends SceneTree
## Generates res://scenes/arena.tscn: a sealed circular arena (300 m across,
## 140 m tall, invisible ceiling) with cover to drift around: four tall pillars,
## floating rock islands and gold rings to fly through.
## Run:  godot --headless --script res://tools/build_arena.gd   (overwrites arena.tscn)

const SEED := 777
const R := 150.0
const H := 140.0
const SIDES := 20

var lvl: Node3D
var rng := RandomNumberGenerator.new()
var _n := 0
var m_rock: Material
var m_rock_dark: Material
var m_sand: Material
var m_gold: Material


func _initialize() -> void:
	rng.seed = SEED
	m_rock = load("res://materials/rock.tres")
	m_rock_dark = load("res://materials/rock_dark.tres")
	m_sand = load("res://materials/sand.tres")
	m_gold = load("res://materials/grid_path.tres")
	lvl = Node3D.new()
	lvl.name = "Arena"
	_environment()
	box("Floor", Vector3(R * 2.4, 4, R * 2.4), Transform3D(Basis.IDENTITY, Vector3(0, -2, 0)), m_sand)
	box("Ceiling", Vector3(R * 2.4, 4, R * 2.4), Transform3D(Basis.IDENTITY, Vector3(0, H + 2, 0)), m_rock, false)
	for i in SIDES:
		var a := TAU * i / SIDES
		var dir := Vector3(sin(a), 0, cos(a))
		var w := 2.0 * (R + 20.0) * tan(PI / SIDES) + 4.0
		box("Wall", Vector3(w, H + 10, 40), Transform3D(Basis(Vector3.UP, a), dir * (R + 20.0) + Vector3.UP * (H * 0.5)), m_rock)
	for i in 4:
		var a := TAU * i / 4 + PI * 0.25
		box("Pillar", Vector3(12, H, 12), Transform3D(Basis(Vector3.UP, a), Vector3(sin(a), 0, cos(a)) * 55.0 + Vector3.UP * H * 0.5), m_rock_dark)
	var placed := 0
	for i in 40:
		if placed >= 12:
			break
		var a := rng.randf() * TAU
		var r := rng.randf_range(25.0, R - 25.0)
		var p := Vector3(sin(a) * r, rng.randf_range(20.0, 110.0), cos(a) * r)
		if Vector2(p.x, p.z).distance_to(Vector2(0, 110)) < 30.0:
			continue
		var s := rng.randf_range(12.0, 26.0)
		box("Island", Vector3(s * 1.6, s * 0.5, s), Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))), p), m_rock_dark)
		placed += 1
	# Gold rings (square frames) to thread at speed.
	for i in 3:
		var a := TAU * i / 3.0
		var c := Vector3(sin(a) * 95.0, rng.randf_range(40.0, 90.0), cos(a) * 95.0)
		var basis := Basis(Vector3.UP, a + PI * 0.5)
		for side in [[Vector3(0, 9, 0), Vector3(20, 2.5, 2.5)], [Vector3(0, -9, 0), Vector3(20, 2.5, 2.5)], [Vector3(9, 0, 0), Vector3(2.5, 20, 2.5)], [Vector3(-9, 0, 0), Vector3(2.5, 20, 2.5)]]:
			box("Ring", side[1], Transform3D(basis, c + basis * (side[0] as Vector3)), m_gold)
	_marker("PlayerSpawn", "player_spawn", Vector3(0, 40, 110), 0.0)
	for i in 16:
		var a := TAU * i / 16.0
		_marker("Spawn%d" % i, "arena_spawn", Vector3(sin(a) * 120.0, rng.randf_range(25.0, 100.0), cos(a) * 120.0))
	var ps := PackedScene.new()
	ps.pack(lvl)
	print("arena saved: ", ResourceSaver.save(ps, "res://scenes/arena.tscn"), "  bodies: ", _n)
	quit()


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


func _marker(name: String, group: String, pos: Vector3, yaw := 0.0) -> void:
	var m := Marker3D.new()
	m.name = name
	m.position = pos
	m.rotation.y = yaw
	m.add_to_group(group, true)
	_own(m, lvl)


func _environment() -> void:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.22, 0.3, 0.55)
	sm.sky_horizon_color = Color(0.95, 0.65, 0.45)
	sm.ground_horizon_color = Color(0.7, 0.5, 0.38)
	sm.ground_bottom_color = Color(0.25, 0.18, 0.14)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.06
	env.fog_enabled = true
	env.fog_light_color = Color(0.85, 0.68, 0.55)
	env.fog_density = 0.0015
	env.fog_sky_affect = 0.2
	env.ssao_enabled = true
	we.environment = env
	_own(we, lvl)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-35, 40, 0)
	sun.light_color = Color(1.0, 0.85, 0.7)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 350.0
	_own(sun, lvl)
