extends SceneTree
## Generates res://scenes/level_01.tscn (CSG graybox) and its grid materials.
## Run:  godot --headless --script res://tools/build_level.gd
## After that, edit the level in the editor like any scene. Re-running this
## script OVERWRITES level_01.tscn, so only re-run it if you haven't hand-edited.
##
## Layout (north = -Z). Ground is y=0.
##   South: start area, warehouse, Building A with a long ramp to its roof.
##   z=11..29: a 10 m deep trench across the map. Crossings: a high bridge
##     (roof to roof, y=14), a broken low bridge (8 m gap), a narrow girder,
##     and ramps out of the trench at each end.
##   Middle: Building B (bridge anchor), hollow building C (walk-through),
##     Tower D (32 m) with ledges at 12 m and 22 m.
##   North: an elevated overpass (y=10) with a ramp down at its east end,
##     ruins, and a mesa with the checkpoint beacon.

var lvl: Node3D
var _n := 0
var m_ground: Material
var m_wall: Material
var m_dark: Material
var m_path: Material
var m_trench: Material


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("res://materials")
	m_ground = _mat("res://materials/grid_ground.tres", Color(0.44, 0.39, 0.33), Color(0.33, 0.29, 0.25), 2.0)
	m_wall = _mat("res://materials/grid_concrete.tres", Color(0.56, 0.55, 0.52), Color(0.42, 0.41, 0.39), 2.0)
	m_dark = _mat("res://materials/grid_dark.tres", Color(0.3, 0.31, 0.33), Color(0.22, 0.23, 0.25), 2.0)
	m_path = _mat("res://materials/grid_path.tres", Color(0.62, 0.52, 0.32), Color(0.45, 0.37, 0.22), 1.0)
	m_trench = _mat("res://materials/grid_trench.tres", Color(0.32, 0.29, 0.26), Color(0.24, 0.21, 0.19), 2.0)

	lvl = Node3D.new()
	lvl.name = "Level01"
	_environment()
	_terrain()
	_south()
	_crossings()
	_middle()
	_north()
	_bounds()
	_markers()

	var ps := PackedScene.new()
	var err := ps.pack(lvl)
	if err != OK:
		push_error("pack failed %d" % err)
	err = ResourceSaver.save(ps, "res://scenes/level_01.tscn")
	print("level saved: ", err, "  nodes: ", _n)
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


func _own(n: Node, parent: Node) -> void:
	parent.add_child(n)
	n.owner = lvl
	_n += 1


func box(name: String, size: Vector3, pos: Vector3, mat: Material, rot_deg := Vector3.ZERO, parent: Node = null, op := -1) -> CSGBox3D:
	var b := CSGBox3D.new()
	b.name = name
	b.size = size
	b.position = pos
	b.rotation_degrees = rot_deg
	b.material = mat
	if parent == null:
		b.use_collision = true
		parent = lvl
	if op >= 0:
		b.operation = op
	_own(b, parent)
	return b


## Box whose top surface runs from a to b (centerline). Used for ramps and slanted slabs.
func ramp(name: String, a: Vector3, b: Vector3, width: float, mat: Material, thick := 1.5, parent: Node = null) -> CSGBox3D:
	var d := b - a
	var basis := Basis.looking_at(d.normalized(), Vector3.UP)
	var r := CSGBox3D.new()
	r.name = name
	r.size = Vector3(width, thick, d.length() + 0.6)
	r.transform = Transform3D(basis, (a + b) * 0.5 - basis.y * thick * 0.5)
	r.material = mat
	if parent == null:
		r.use_collision = true
		parent = lvl
	_own(r, parent)
	return r


## A building: solid box sitting on the ground, footprint centered at (x, z).
func building(name: String, x: float, z: float, w: float, h: float, d: float, mat: Material = null) -> CSGBox3D:
	return box(name, Vector3(w, h, d), Vector3(x, h * 0.5, z), mat if mat else m_wall)


func _environment() -> void:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.42, 0.45, 0.5)
	sm.sky_horizon_color = Color(0.78, 0.66, 0.52)
	sm.ground_horizon_color = Color(0.6, 0.5, 0.4)
	sm.ground_bottom_color = Color(0.25, 0.22, 0.2)
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.6, 0.5)
	env.fog_density = 0.003
	env.fog_sky_affect = 0.3
	env.ssao_enabled = true
	we.environment = env
	_own(we, lvl)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-38, 35, 0)
	sun.light_color = Color(1.0, 0.88, 0.72)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220.0
	_own(sun, lvl)


func _terrain() -> void:
	var t := CSGCombiner3D.new()
	t.name = "Terrain"
	t.use_collision = true
	_own(t, lvl)
	box("Ground", Vector3(260, 20, 260), Vector3(0, -10, 0), m_ground, Vector3.ZERO, t)
	box("TrenchCut", Vector3(262, 12, 18), Vector3(0, -4, 20), m_trench, Vector3.ZERO, t, CSGShape3D.OPERATION_SUBTRACTION)
	# Ramps out of the trench (18 deg), east and west ends.
	ramp("TrenchRampEast", Vector3(80, -10, 20), Vector3(110, 0, 20), 18, m_path, 2.0, t)
	ramp("TrenchRampWest", Vector3(-85, -10, 20), Vector3(-115, 0, 20), 18, m_path, 2.0, t)
	# Rubble in the trench floor
	box("TrenchRubble1", Vector3(6, 3, 5), Vector3(20, -8.5, 16), m_dark, Vector3(0, 20, 8), t)
	box("TrenchRubble2", Vector3(4, 2, 7), Vector3(-25, -9, 24), m_dark, Vector3(0, -15, 0), t)


func _south() -> void:
	# Building A + long ramp to its roof (the high bridge's south anchor).
	building("BuildingA", 0, 52, 20, 14, 20)
	ramp("RampA", Vector3(-15, 0, 94), Vector3(-15, 14, 57), 8, m_path)
	box("RampALanding", Vector3(10, 1.5, 10), Vector3(-15, 13.25, 52), m_path)
	box("RampARail", Vector3(0.5, 1.2, 40), Vector3(-19.2, 7.6, 75.5), m_dark, Vector3(20.7, 0, 0))
	building("BuildingE", 42, 70, 16, 9, 22)
	building("Warehouse", -60, 60, 26, 8, 18)
	box("WarehouseRoofUnit", Vector3(6, 2.5, 5), Vector3(-66, 9.25, 57), m_dark)
	building("ShackSW", -95, 95, 10, 5, 10, m_dark)
	building("ShackSE", 90, 100, 12, 6, 8, m_dark)
	# Cover and debris
	box("Cover1", Vector3(4, 3, 4), Vector3(20, 1.5, 88), m_dark)
	box("Cover2", Vector3(5, 2.5, 3), Vector3(-34, 1.25, 84), m_dark, Vector3(0, 25, 0))
	box("Cover3", Vector3(3, 4, 6), Vector3(14, 2, 38), m_dark, Vector3(0, -10, 0))
	box("Cover4", Vector3(6, 2, 2), Vector3(-30, 1, 40), m_dark)
	box("FallenSlab1", Vector3(12, 1.2, 6), Vector3(60, 2.2, 44), m_wall, Vector3(0, 30, 18))
	box("FallenSlab2", Vector3(10, 1, 5), Vector3(-80, 1.8, 36), m_wall, Vector3(0, -40, -14))
	building("RuinTowerSE", 100, 50, 10, 26, 10, m_dark)


func _crossings() -> void:
	# High bridge, roof to roof at y=14, supported from the trench floor.
	box("HighBridgeDeck", Vector3(8, 1, 46), Vector3(0, 13.5, 19), m_path)
	box("HighBridgeRailW", Vector3(0.4, 1.2, 20), Vector3(-3.8, 14.6, 32), m_dark)
	box("HighBridgeRailW2", Vector3(0.4, 1.2, 12), Vector3(-3.8, 14.6, 2), m_dark)
	box("HighBridgeRailE", Vector3(0.4, 1.2, 46), Vector3(3.8, 14.6, 19), m_dark)
	box("HighBridgePier1", Vector3(3, 23, 3), Vector3(0, 1.5, 15), m_dark)
	box("HighBridgePier2", Vector3(3, 23, 3), Vector3(0, 1.5, 25), m_dark)
	# Broken low bridge at x=-60: 8 m gap over the trench.
	box("LowBridgeSouth", Vector3(10, 1.5, 7), Vector3(-60, -0.75, 27.5), m_path)
	box("LowBridgeNorth", Vector3(10, 1.5, 7), Vector3(-60, -0.75, 12.5), m_path)
	box("LowBridgeBroken", Vector3(10, 1.2, 6), Vector3(-60, -3.2, 21), m_path, Vector3(-35, 0, 6))
	# Narrow girder at x=60 (3 m wide).
	box("Girder", Vector3(3, 1, 22), Vector3(60, -0.5, 20), m_dark)


func _middle() -> void:
	building("BuildingB", 0, -13, 18, 14, 18)
	box("BuildingBRoofHut", Vector3(5, 3, 5), Vector3(5, 15.5, -18), m_dark)
	# Hollow building C: two crossing tunnels and a hole in the roof.
	var c := CSGCombiner3D.new()
	c.name = "HollowC"
	c.use_collision = true
	_own(c, lvl)
	box("Shell", Vector3(26, 12, 20), Vector3(45, 6, -5), m_wall, Vector3.ZERO, c)
	box("TunnelNS", Vector3(9, 7.5, 22), Vector3(45, 3.75, -5), m_wall, Vector3.ZERO, c, CSGShape3D.OPERATION_SUBTRACTION)
	box("TunnelEW", Vector3(28, 7.5, 8), Vector3(45, 3.75, -5), m_wall, Vector3.ZERO, c, CSGShape3D.OPERATION_SUBTRACTION)
	box("RoofHole", Vector3(6, 6, 6), Vector3(50, 10, -9), m_wall, Vector3.ZERO, c, CSGShape3D.OPERATION_SUBTRACTION)
	# Tower D with two ledges for staged jump-boost climbing.
	building("TowerD", -40, -15, 10, 32, 10, m_dark)
	box("TowerLedge12", Vector3(7, 1, 10), Vector3(-48.5, 11.5, -15), m_path)
	box("TowerLedge22", Vector3(10, 1, 7), Vector3(-40, 21.5, -6.5), m_path)
	building("LowBlockMid", 20, -30, 12, 5, 8)
	building("LowBlockMid2", -15, -32, 8, 7, 8, m_dark)
	box("Cover5", Vector3(4, 3, 4), Vector3(25, 1.5, 0), m_dark)
	box("Cover6", Vector3(3, 2.5, 7), Vector3(-20, 1.25, 0), m_dark, Vector3(0, 35, 0))
	box("FallenSlab3", Vector3(14, 1.2, 7), Vector3(-70, 2.5, -15), m_wall, Vector3(0, 70, -20))
	building("RuinWest", -95, -10, 14, 12, 16)


func _north() -> void:
	# Overpass at y=10 from x=-80 to x=60, ramp down at the east end.
	box("OverpassDeck", Vector3(140, 1.5, 14), Vector3(-10, 9.25, -50), m_path)
	box("OverpassRailN", Vector3(140, 1.2, 0.4), Vector3(-10, 10.6, -56.8), m_dark)
	box("OverpassRailS", Vector3(60, 1.2, 0.4), Vector3(20, 10.6, -43.2), m_dark)
	for i in 7:
		var x := -70.0 + i * 20.0
		box("OverpassPier%d" % i, Vector3(3, 8.5, 3), Vector3(x, 4.25, -50), m_dark)
	ramp("OverpassRampEast", Vector3(60, 10, -50), Vector3(100, 0, -50), 14, m_path)
	# West end is broken: a slab hangs down to a 4 m drop.
	ramp("OverpassBrokenEnd", Vector3(-80, 10, -50), Vector3(-92, 5, -50), 14, m_path, 1.2)
	# Ruins
	building("RuinTowerNE", 85, -80, 12, 22, 12, m_dark)
	building("RuinTowerNW", -90, -95, 14, 18, 14)
	building("BlockN1", 45, -95, 18, 10, 12)
	building("BlockN2", -45, -90, 12, 6, 20, m_dark)
	box("Cover7", Vector3(5, 3, 3), Vector3(-10, 1.5, -75), m_dark, Vector3(0, -20, 0))
	box("Cover8", Vector3(4, 4, 4), Vector3(25, 2, -70), m_dark)
	# Mesa with the checkpoint, ramp from the south.
	box("Mesa", Vector3(34, 6, 26), Vector3(0, 3, -108), m_wall)
	ramp("MesaRamp", Vector3(0, 0, -78), Vector3(0, 6, -95), 10, m_path)
	box("Mast", Vector3(1.5, 40, 1.5), Vector3(13, 26, -116), m_dark)
	box("MastArm", Vector3(10, 0.8, 0.8), Vector3(9, 44, -116), m_dark)


func _bounds() -> void:
	box("BoundN", Vector3(264, 40, 2), Vector3(0, 20, -131), m_dark)
	box("BoundS", Vector3(264, 40, 2), Vector3(0, 20, 131), m_dark)
	box("BoundE", Vector3(2, 40, 264), Vector3(131, 20, 0), m_dark)
	box("BoundW", Vector3(2, 40, 264), Vector3(-131, 20, 0), m_dark)


func _marker(name: String, group: String, pos: Vector3, yaw_deg := 0.0) -> void:
	var m := Marker3D.new()
	m.name = name
	m.position = pos
	m.rotation_degrees.y = yaw_deg
	m.add_to_group(group, true)
	_own(m, lvl)


func _markers() -> void:
	_marker("PlayerSpawn", "player_spawn", Vector3(0, 0.2, 108), 0.0)
	_marker("Checkpoint", "checkpoint", Vector3(0, 6, -112))
	# Salvage spots: 2 are picked at random each run.
	_marker("Loot_Bridge", "loot_spawn", Vector3(0, 14, 19))
	_marker("Loot_TowerTop", "loot_spawn", Vector3(-40, 32, -15))
	_marker("Loot_HollowC", "loot_spawn", Vector3(45, 0, -5))
	_marker("Loot_TrenchFloor", "loot_spawn", Vector3(30, -10, 20))
	_marker("Loot_Overpass", "loot_spawn", Vector3(-30, 10, -50))
	_marker("Loot_WarehouseRoof", "loot_spawn", Vector3(-55, 8, 62))
	_marker("Loot_UnderOverpass", "loot_spawn", Vector3(20, 0, -46))
	# Drone homes (they hover ~7 m above these).
	_marker("Drone_South", "enemy_spawn", Vector3(-30, 0, 48))
	_marker("Drone_Mid", "enemy_spawn", Vector3(25, 0, -25))
	_marker("Drone_Overpass", "enemy_spawn", Vector3(-50, 10, -65))
	_marker("Drone_Mesa", "enemy_spawn", Vector3(15, 6, -98))
