class_name OpenField
extends Node3D
## OPEN FIELD: the test of "is it the level or the mechanics?" (December 18).
## The moon's surface above the trenches: 4.2 km of open plain, a few buttes,
## floating rock fields, habitat domes, comm towers, two elevated maglev lines to
## weave under, a dead starliner on the horizon. Mobs of 3-4 enemies along the way,
## and three ring arenas (fences instead of gates) with the same waves as the canyon,
## the ace in the last one, in open sky.
##
## Same markers as the canyon, so main.gd, the HUD and the bots all just work.
## Soft edges: drift past the survey masts (about 620 m off the route) or above
## 420 m and you're turned back gently, never stopped.

const LENGTH := 4200.0
const HALF_W := 620.0
const CEIL := 420.0
const PATH_STEP := 20.0
## [centre s, radius, name]
const ARENAS := [[950.0, 260.0, "THE RELAY"], [2250.0, 260.0, "THE DOMES"], [3550.0, 300.0, "OPEN SKY"]]

var player: FlightMech
var _warn_t := 0.0


static func cx(s: float) -> float:
	return 200.0 * sin(s / 700.0) + 60.0 * sin(s / 260.0 + 1.0)


## Route point: s along, u sideways (world x), v height.
static func at(s: float, u := 0.0, v := 0.0) -> Vector3:
	return Vector3(cx(s) + u, v, -s)


static func fwd(s: float) -> Vector3:
	return Vector3(cx(s + 1.0) - cx(s), 0.0, -1.0).normalized()


static func line_v(s: float) -> float:
	return 42.0 + 18.0 * sin(s / 380.0)


func _ready() -> void:
	set_meta("open", true)
	_environment()
	var b := OpenBuilder.new()
	b.build(self)
	set_meta("stats", b.stats)
	_markers(b)


func _environment() -> void:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.3, 0.48, 0.78)
	sm.sky_horizon_color = Color(0.92, 0.78, 0.62)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.fog_enabled = true
	env.fog_light_color = Color(0.85, 0.72, 0.6)
	env.fog_density = 0.0009
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_color = Color(1.0, 0.92, 0.8)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 500.0
	add_child(sun)


func _marker(name: String, group: String, pos: Vector3, facing: Vector3, meta := {}) -> Marker3D:
	var m := Marker3D.new()
	m.name = name
	var f := facing.normalized()
	var up := Vector3.UP if absf(f.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	m.transform = Transform3D(Basis.looking_at(f, up), pos)
	for k in meta:
		m.set_meta(k, meta[k])
	m.add_to_group(group, true)
	add_child(m)
	return m


func _markers(b: OpenBuilder) -> void:
	_marker("PlayerSpawn", "player_spawn", at(40.0, 0.0, line_v(40.0)), fwd(40.0))
	var i := 0
	var s := 0.0
	while s <= LENGTH - 120.0:
		_marker("Path_%04d" % i, "path", at(s, 0.0, line_v(s)), fwd(s))
		i += 1
		s += PATH_STEP
	_marker("Finish", "finish", at(LENGTH - 120.0, 0.0, 60.0), fwd(LENGTH - 120.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4243
	# Arenas: zone, ring fence, spawn points; turret mounts come from the builder.
	for ai in ARENAS.size():
		var sc: float = ARENAS[ai][0]
		var r: float = ARENAS[ai][1]
		var c := at(sc)
		_marker("Arena_%d" % ai, "arena_zone", c + Vector3.UP * 60.0, fwd(sc),
			{"arena": ai, "s0": sc - r * 0.6, "s1": sc + r * 0.8, "radius": r})
		_marker("Ring_%d" % ai, "barrier", c, fwd(sc), {"arena": ai, "kind": "ring", "radius": r, "height": CEIL + 20.0})
		for j in 14:
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * r * 0.75
			var p := c + Vector3(cos(a) * d, rng.randf_range(25.0, 140.0), sin(a) * d)
			if b.blocked(p, 12.0):
				p.y += 60.0
			_marker("ArenaSpawn_%d_%d" % [ai, j], "arena_spawn", p, Vector3.FORWARD, {"arena": ai})
	for m in b.mounts:
		_marker("Turret_%d" % i, "turret_mount", m[0], m[1], {"arena": m[2]})
		i += 1
	# Mobs of 3-4 along the way (the "bounce off all four" case), in the open and
	# near structures, never inside an arena ring.
	var mobs := [["swarm", "swarm", "swarm", "swarm"], ["swarm", "swarm", "swarm", "lancer"], ["swarm", "swarm", "shield"],
		["lancer", "lancer", "swarm"], ["shield", "swarm", "swarm", "swarm"]]
	s = 320.0
	var k := 0
	while s < LENGTH - 250.0:
		if not _in_arena(s, 40.0):
			var u := rng.randf_range(-140.0, 140.0)
			var v := rng.randf_range(25.0, 90.0)
			var c := at(s, u, v)
			if b.blocked(c, 20.0):
				c.y += 50.0
			var mob: Array = mobs[k % mobs.size()]
			for j in mob.size():
				var off := Vector3(rng.randf_range(-16.0, 16.0), rng.randf_range(-6.0, 8.0), rng.randf_range(-16.0, 16.0))
				_marker("Mob_%d_%d" % [k, j], "spawn_enemy", c + off, Vector3.FORWARD, {"type": mob[j]})
			k += 1
		s += rng.randf_range(190.0, 260.0)
	set_meta("mobs", k)


static func _in_arena(s: float, margin: float) -> bool:
	for a in ARENAS:
		if absf(s - float(a[0])) < float(a[1]) + margin:
			return true
	return false


## Soft edges: turned back, never stopped.
func _physics_process(dt: float) -> void:
	if player == null:
		player = get_tree().get_first_node_in_group("player") as FlightMech
		if player == null:
			return
	_warn_t -= dt
	var p := player.global_position
	var s := clampf(-p.z, -200.0, LENGTH + 200.0)
	var lat := p.x - cx(s)
	var push := Vector3.ZERO
	if absf(lat) > HALF_W:
		push.x = -signf(lat) * (absf(lat) - HALF_W)
	if p.y > CEIL:
		push.y = -(p.y - CEIL)
	if -p.z < -150.0:
		push.z = -(-150.0 - -p.z)
	elif -p.z > LENGTH + 150.0:
		push.z = (-p.z - LENGTH - 150.0)
	if push == Vector3.ZERO:
		return
	var v := player.velocity
	var spd := v.length()
	var want := push.normalized()
	# Turn the velocity toward the inside, keeping speed; harder the further out.
	var k := clampf(push.length() / 60.0, 0.1, 1.0) * 2.5 * dt
	var into := v.dot(-want)
	if into > 0.0:
		v += want * into * k * 2.0
	v += want * 30.0 * k
	player.velocity = v.normalized() * maxf(spd, 1.0) if spd > 1.0 else v
	if _warn_t <= 0.0:
		_warn_t = 3.0
		Game.say("EDGE OF THE SURVEY ZONE", Color(0.8, 1.0, 0.6))
