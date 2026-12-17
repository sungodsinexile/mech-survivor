extends SceneTree
## Generates res://scenes/city.tscn: a dense vertical city for high-speed flight.
## Run:  godot --headless --script res://tools/build_city.gd
## Re-running OVERWRITES city.tscn (same seed = same city).
##
## Layout: 8x8 grid of blocks (48 m pitch, 14 m streets), center 2x2 is an open
## plaza with a 170 m spire that has a tunnel through it. Blocks hold 1, 2 or 4
## towers (2 and 4 leave 7 m alleys to thread). Gold = skybridges and arch gates
## (things to fly under/through). Streets are at x/z = 0, ±48, ±96, ±144.

const SEED := 20261217
const PITCH := 48.0
const BLOCK := 34.0
const ALLEY := 7.0

var lvl: Node3D
var rng := RandomNumberGenerator.new()
var _n := 0
var m_ground: Material
var m_wall: Material
var m_dark: Material
var m_gold: Material
var heights := {}   # Vector2i block -> max height


func _initialize() -> void:
	rng.seed = SEED
	m_ground = load("res://materials/grid_ground.tres")
	m_wall = load("res://materials/grid_concrete.tres")
	m_dark = load("res://materials/grid_dark.tres")
	m_gold = load("res://materials/grid_path.tres")
	lvl = Node3D.new()
	lvl.name = "City"
	_environment()
	box("Ground", Vector3(380, 4, 380), Vector3(0, -2, 0), m_ground)
	_blocks()
	_spire()
	_skybridges()
	_gates()
	_bounds()
	_markers()
	var ps := PackedScene.new()
	ps.pack(lvl)
	var err := ResourceSaver.save(ps, "res://scenes/city.tscn")
	print("city saved: ", err, "  bodies: ", _n)
	quit()


func _own(n: Node, parent: Node) -> void:
	parent.add_child(n)
	n.owner = lvl


func box(name: String, size: Vector3, pos: Vector3, mat: Material, visible_mesh := true) -> void:
	var sb := StaticBody3D.new()
	sb.name = "%s_%d" % [name, _n]
	sb.position = pos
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


func tower(x: float, z: float, w: float, d: float, h: float) -> void:
	box("Tower", Vector3(w, h, d), Vector3(x, h * 0.5, z), m_wall if rng.randf() < 0.6 else m_dark)
	# A cap or ledge on some towers, for silhouette.
	if h > 40.0 and rng.randf() < 0.5:
		box("Cap", Vector3(w * 0.6, 4, d * 0.6), Vector3(x, h + 2.0, z), m_dark)


func _height() -> float:
	var r := rng.randf()
	return lerpf(18.0, 50.0, rng.randf()) if r < 0.45 else (lerpf(50.0, 90.0, rng.randf()) if r < 0.85 else lerpf(90.0, 130.0, rng.randf()))


func _blocks() -> void:
	for ix in 8:
		for iz in 8:
			var cx := -168.0 + ix * PITCH
			var cz := -168.0 + iz * PITCH
			if absf(cx) < 30.0 and absf(cz) < 30.0:
				continue   # plaza
			var key := Vector2i(ix, iz)
			var r := rng.randf()
			var maxh := 0.0
			if r < 0.12:
				# Open lot with rubble
				for k in 3:
					var h := rng.randf_range(3.0, 8.0)
					box("Rubble", Vector3(rng.randf_range(5, 10), h, rng.randf_range(5, 10)), Vector3(cx + rng.randf_range(-10, 10), h * 0.5, cz + rng.randf_range(-10, 10)), m_dark)
				maxh = 8.0
			elif r < 0.35:
				var h := _height()
				tower(cx, cz, BLOCK, BLOCK, h)
				maxh = h
			elif r < 0.7:
				var half := (BLOCK - ALLEY) * 0.5
				var off := (half + ALLEY) * 0.5
				var along_x := rng.randf() < 0.5
				for sgn in [-1.0, 1.0]:
					var h := _height()
					maxh = maxf(maxh, h)
					if along_x:
						tower(cx + off * sgn, cz, half, BLOCK, h)
					else:
						tower(cx, cz + off * sgn, BLOCK, half, h)
			else:
				var q := (BLOCK - ALLEY) * 0.5
				var o := (q + ALLEY) * 0.5
				for sx in [-1.0, 1.0]:
					for sz in [-1.0, 1.0]:
						var h := _height()
						maxh = maxf(maxh, h)
						tower(cx + o * sx, cz + o * sz, q, q, h)
			heights[key] = maxh


func _spire() -> void:
	# 18x18, 170 m tall, with a 10x10 tunnel through it at y=40..50 (north-south).
	var s := 18.0
	box("SpireBase", Vector3(s, 40, s), Vector3(0, 20, 0), m_dark)
	box("SpireTop", Vector3(s, 120, s), Vector3(0, 110, 0), m_dark)
	box("SpireWallW", Vector3(4, 10, s), Vector3(-7, 45, 0), m_dark)
	box("SpireWallE", Vector3(4, 10, s), Vector3(7, 45, 0), m_dark)
	box("SpireRing", Vector3(30, 3, 30), Vector3(0, 100, 0), m_gold)
	box("SpireTip", Vector3(4, 20, 4), Vector3(0, 180, 0), m_gold)


func _skybridges() -> void:
	var count := 0
	for ix in 8:
		for iz in 8:
			var key := Vector2i(ix, iz)
			if not heights.has(key):
				continue
			for dir in [Vector2i(1, 0), Vector2i(0, 1)]:
				var other: Vector2i = key + dir
				if not heights.has(other) or rng.randf() > 0.3:
					continue
				var low := minf(heights[key], heights[other])
				if low < 30.0:
					continue
				var y := low * rng.randf_range(0.35, 0.8)
				var cx: float = -168.0 + ix * PITCH + dir.x * PITCH * 0.5
				var cz: float = -168.0 + iz * PITCH + dir.y * PITCH * 0.5
				var size := Vector3(20, 2.5, 6) if dir.x == 1 else Vector3(6, 2.5, 20)
				box("Skybridge", size, Vector3(cx, y, cz), m_gold)
				count += 1
	print("skybridges: ", count)


func _gates() -> void:
	# Arch frames standing in street intersections.
	var spots := [Vector2(48, 48), Vector2(-96, 0), Vector2(96, -96), Vector2(-48, -144), Vector2(144, 48), Vector2(-144, 96), Vector2(0, 96), Vector2(48, -48)]
	for p in spots:
		var h := rng.randf_range(18.0, 40.0)
		var along_x := rng.randf() < 0.5
		var off := Vector3(7.5, 0, 0) if along_x else Vector3(0, 0, 7.5)
		box("GatePillar", Vector3(2.5, h, 2.5), Vector3(p.x, h * 0.5, p.y) + off, m_gold)
		box("GatePillar", Vector3(2.5, h, 2.5), Vector3(p.x, h * 0.5, p.y) - off, m_gold)
		var lintel := Vector3(17.5, 2.5, 2.5) if along_x else Vector3(2.5, 2.5, 17.5)
		box("GateLintel", lintel, Vector3(p.x, h + 1.25, p.y), m_gold)


func _bounds() -> void:
	box("BoundN", Vector3(380, 300, 4), Vector3(0, 150, -192), m_dark)
	box("BoundS", Vector3(380, 300, 4), Vector3(0, 150, 192), m_dark)
	box("BoundE", Vector3(4, 300, 380), Vector3(192, 150, 0), m_dark)
	box("BoundW", Vector3(4, 300, 380), Vector3(-192, 150, 0), m_dark)
	box("Ceiling", Vector3(380, 4, 380), Vector3(0, 262, 0), m_dark, false)


func _marker(name: String, group: String, pos: Vector3, yaw := 0.0) -> void:
	var m := Marker3D.new()
	m.name = name
	m.position = pos
	m.rotation.y = yaw
	m.add_to_group(group, true)
	_own(m, lvl)


func _markers() -> void:
	_marker("PlayerSpawn", "player_spawn", Vector3(0, 40, 144), 0.0)
	var k := 0
	for sx in [-144.0, -96.0, -48.0, 0.0, 48.0, 96.0, 144.0]:
		for sz in [-144.0, -96.0, -48.0, 0.0, 48.0, 96.0, 144.0]:
			if rng.randf() < 0.55:
				_marker("EnemySpawn%d" % k, "enemy_spawn", Vector3(sx, rng.randf_range(20.0, 90.0), sz))
				k += 1
	print("enemy spawns: ", k)


func _environment() -> void:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.22, 0.27, 0.42)
	sm.sky_horizon_color = Color(0.95, 0.62, 0.38)
	sm.ground_horizon_color = Color(0.7, 0.48, 0.35)
	sm.ground_bottom_color = Color(0.18, 0.15, 0.15)
	sm.sun_angle_max = 25.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.06
	env.fog_enabled = true
	env.fog_light_color = Color(0.8, 0.65, 0.55)
	env.fog_density = 0.0009
	env.fog_sky_affect = 0.25
	env.ssao_enabled = true
	we.environment = env
	_own(we, lvl)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-22, 55, 0)
	sun.light_color = Color(1.0, 0.82, 0.62)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 300.0
	_own(sun, lvl)
