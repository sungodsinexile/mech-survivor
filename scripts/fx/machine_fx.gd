class_name MachineFx
extends Node3D
## Every mark a machine makes on the world: dust, sparks, chips, hits, skate tracks.
## Shared by all racers in a scene. Four fixed pools, one draw call each. Nothing is created
## or freed while racing, and particles cost nothing after they are born (see fx_common).
##
## Look and size: the constants below and shaders/fx/. When things fire: MachineFx.of(self)
## in RacerModel and RacerMech. Guide: docs/MACHINE_FX.md.

## Overall amounts, to turn a whole effect up or down.
const DUST := 1.0
const SPARKS := 1.0
const TRACKS := 1.0
## Racers further than this from the camera don't raise dust.
const DUST_RANGE := 260.0

const POOL := {"puff": 1400, "spark": 700, "star": 24, "track": 900}

var now := 0.0
var born := {"puff": 0, "spark": 0, "star": 0, "track": 0}     ## totals, for tests
var ground_color := Color(0.8, 0.74, 0.64)
var pave_color := Color(0.62, 0.62, 0.58)
var track_color := Color(0.3, 0.28, 0.3)

var _mm := {}
var _mat := {}
var _next := {"puff": 0, "spark": 0, "star": 0, "track": 0}
var _seen_look := -1
var _scraping := {}         # racer id -> [tick, still going since]
var _surface := {}          # collider id -> "dust" | "pave" | "steel" | "none"
var _rng := RandomNumberGenerator.new()


## The scene's effects node, made on first use.
static func of(n: Node) -> MachineFx:
	var scene := n.get_tree().current_scene
	if scene == null:
		scene = n.get_tree().root
	if scene.has_meta("machine_fx") and is_instance_valid(scene.get_meta("machine_fx")):
		return scene.get_meta("machine_fx")
	var fx := MachineFx.new()
	fx.name = "MachineFx"
	scene.set_meta("machine_fx", fx)
	scene.add_child(fx)
	return fx


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for key: String in POOL:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = key == "track"
		if key == "track":
			var pm := PlaneMesh.new()
			pm.size = Vector2.ONE
			mm.mesh = pm
		else:
			mm.mesh = QuadMesh.new()
		mm.instance_count = POOL[key]
		var off := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
		for i in mm.instance_count:
			mm.set_instance_transform(i, off)
			if key == "track":
				mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
		var mi := MultiMeshInstance3D.new()
		mi.name = key.capitalize()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3.ONE * -20000.0, Vector3.ONE * 40000.0)
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/fx/%s.gdshader" % key)
		mi.material_override = mat
		add_child(mi)
		_mm[key] = mm
		_mat[key] = mat


func _process(dt: float) -> void:
	now += dt
	for key: String in _mat:
		(_mat[key] as ShaderMaterial).set_shader_parameter("now", now)
	exhaust_material().set_shader_parameter("now", now)
	var look := Game.style * 100 + Game.palette
	if look != _seen_look:
		_seen_look = look
		_match_palette()


## Dust is the colour of the ground it came from, so it always belongs to the palette.
func _match_palette() -> void:
	var ink := Color(0.1, 0.08, 0.14)
	ground_color = Color(0.8, 0.74, 0.64)
	pave_color = Color(0.62, 0.62, 0.58)
	if Game.style == 5:
		var p: Dictionary = StyleDirector.PALETTES[Game.palette]
		# The road's own colour, brighter and a little richer than the lit road reads.
		ground_color = (p["sand"] as Color).lerp(p["rock_low"], 0.12)
		ground_color = Color.from_hsv(ground_color.h, minf(ground_color.s * 1.1, 1.0), minf(ground_color.v * 1.04, 1.0))
		pave_color = (p["sand"] as Color).lerp(p["dark_low"], 0.25)
		ink = p["ink"]
	elif Game.style == 4:
		ground_color = Color(0.1, 0.35, 0.42)
		pave_color = ground_color
	track_color = ground_color.lerp(ink, 0.4)
	for key in ["puff", "star"]:
		(_mat[key] as ShaderMaterial).set_shader_parameter("ink", ink)


static var _exhaust: ShaderMaterial
static var _flame_mesh: ArrayMesh


static func exhaust_material() -> ShaderMaterial:
	if _exhaust == null:
		_exhaust = ShaderMaterial.new()
		_exhaust.shader = load("res://shaders/fx/exhaust.gdshader")
	return _exhaust


## A unit tube, open at the tail, with a disc across the hot end. The shader gives it its shape.
static func flame_mesh() -> ArrayMesh:
	if _flame_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var sides := 16
		var rings := 18
		for r in rings + 1:
			for s in sides + 1:
				var a := TAU * s / sides
				st.set_uv(Vector2(float(s) / sides, float(r) / rings))
				st.set_uv2(Vector2.ONE)
				st.set_normal(Vector3(cos(a), sin(a), 0))
				st.add_vertex(Vector3(cos(a), sin(a), float(r) / rings))
		for r in rings:
			for s in sides:
				var i := r * (sides + 1) + s
				for k: int in [i, i + 1, i + sides + 1, i + 1, i + sides + 2, i + sides + 1]:
					st.add_index(k)
		var hub := (rings + 1) * (sides + 1)
		st.set_uv(Vector2.ZERO)
		st.set_uv2(Vector2.ZERO)
		st.set_normal(Vector3.BACK)
		st.add_vertex(Vector3.ZERO)
		for s in sides:
			for k: int in [hub, s, s + 1]:
				st.add_index(k)
		_flame_mesh = st.commit()
	return _flame_mesh


# ------------------------------------------------------------------ what is it standing on
func surface(collider: Object) -> String:
	if collider == null:
		return "none"
	var id := collider.get_instance_id()
	if not _surface.has(id):
		var kind := "dust"
		var n := collider as Node
		while n != null:
			if n is KitPiece:
				kind = "steel"
				for mi: MeshInstance3D in n.find_children("*_concrete", "MeshInstance3D", true, false):
					kind = "pave"
				break
			n = n.get_parent()
		_surface[id] = kind
	return _surface[id]


# ------------------------------------------------------------------ single particles
func _put(key: String, at: Vector3, vel: Vector3, life: float, size: float, color: Color, kind := 0.0, ground := -99999.0) -> void:
	var mm: MultiMesh = _mm[key]
	var i: int = _next[key]
	_next[key] = (i + 1) % mm.instance_count
	mm.set_instance_transform(i, Transform3D(Basis(vel, Vector3(now, life, size), Vector3(_rng.randf(), kind, ground)), at))
	mm.set_instance_color(i, color.srgb_to_linear())       # instance colours are not converted for us
	born[key] += 1


## hot = glowing gas rather than dust.
func puff(at: Vector3, vel: Vector3, size: float, life: float, color: Color, hot := false) -> void:
	_put("puff", at, vel, life * _rng.randf_range(0.8, 1.2), size * _rng.randf_range(0.75, 1.25), color, 1.0 if hot else 0.0)


func star(at: Vector3, size: float, color: Color, life := 0.13) -> void:
	_put("star", at, Vector3.ZERO, life, size, color)


## A length of skate mark lying on the ground.
func track(from: Vector3, to: Vector3, normal: Vector3, width: float, strength: float, life := 3.5) -> void:
	var d := to - from
	if d.length() < 0.05 or d.length() > 12.0 or TRACKS <= 0.0:
		return
	var mm: MultiMesh = _mm["track"]
	var i: int = _next["track"]
	_next["track"] = (i + 1) % mm.instance_count
	var side := d.cross(normal).normalized() * width
	mm.set_instance_transform(i, Transform3D(Basis(side, normal, d * 1.04), (from + to) * 0.5 + normal * 0.07))
	mm.set_instance_color(i, track_color.srgb_to_linear())
	mm.set_instance_custom_data(i, Color(fmod(now, 64.0), life, strength * TRACKS, 0.0))
	born["track"] += 1


# ------------------------------------------------------------------ whole effects
## A shower thrown along `dir` with some spread. `ground` is the height they bounce at.
func sparks(at: Vector3, dir: Vector3, count: int, speed: float, spread: float, ground: float, size := 0.05) -> void:
	for i in roundi(count * SPARKS):
		var v := dir + Vector3(_rng.randfn(0, spread), absf(_rng.randfn(0, spread)) * 0.8, _rng.randfn(0, spread))
		_put("spark", at + v * 0.1, v * speed * _rng.randf_range(0.45, 1.15), _rng.randf_range(0.22, 0.6), size * _rng.randf_range(0.7, 1.4), Color.WHITE, 0.0, ground)


func chips(at: Vector3, dir: Vector3, count: int, speed: float, ground: float, color: Color) -> void:
	for i in count:
		var v := dir + Vector3(_rng.randfn(0, 0.5), absf(_rng.randfn(0.3, 0.5)), _rng.randfn(0, 0.5))
		_put("spark", at, v * speed * _rng.randf_range(0.4, 1.0), _rng.randf_range(0.6, 1.3), _rng.randf_range(0.14, 0.4), color.darkened(_rng.randf_range(0.0, 0.4)), 1.0, ground)


## Rubbing along a wall. Called every tick while it lasts. into = speed into the wall.
func scrape(who: Object, at: Vector3, normal: Vector3, velocity: Vector3, into: float, collider: Object, ground: float) -> void:
	# One touch can report several contacts in a tick; draw it once.
	var tick := Engine.get_physics_frames()
	var last: int = _scraping.get(who.get_instance_id(), -100)
	if last == tick:
		return
	_scraping[who.get_instance_id()] = tick
	var first := tick - last > 8
	var along := velocity - normal * velocity.dot(normal)
	var speed := along.length()
	var hard := clampf(into / 20.0, 0.0, 1.0)
	var way := (along.normalized() * 0.75 + normal * 0.35 + Vector3.UP * 0.15).normalized()
	sparks(at, way, 2 + int(hard * 3.0 + speed * 0.02) + (10 if first else 0), 10.0 + speed * 0.45, 0.22, ground)
	if surface(collider) != "steel" and _rng.randf() < 0.5 + hard:
		puff(at + normal * 0.4, along * 0.25 + normal * 3.0, 0.8 + hard * 0.8, 0.4, ground_color)      # rock powders
	if first and hard > 0.2:
		star(at + normal * 0.3, 0.7 + hard, Color(1.0, 0.66, 0.25), 0.09)


## Square into something.
func crash(at: Vector3, normal: Vector3, velocity: Vector3, collider_is_steel: bool, plate: Color, ground: float) -> void:
	var speed := velocity.length()
	var big := clampf(speed / 60.0, 0.5, 1.6)
	var bounce := (velocity.bounce(normal) if normal.length() > 0.5 else velocity).normalized()
	var way := (bounce * 0.5 + normal * 0.6 + Vector3.UP * 0.25).normalized()
	star(at + normal * 0.6, 3.4 * big, Color(1.0, 0.55, 0.22), 0.16)
	sparks(at, way, int(38 * big), 34.0, 0.55, ground, 0.07)
	chips(at, way, int(12 * big), 20.0, ground, plate)
	for i in 16:
		var out := (Vector3(_rng.randfn(), absf(_rng.randfn()) * 0.6, _rng.randfn()) + normal * 1.2).normalized()
		puff(at + out * 0.5, out * _rng.randf_range(6.0, 15.0), 1.7 * big, 0.75, Color(0.36, 0.34, 0.36) if collider_is_steel else ground_color)


## Machine on machine. n points from the one hitting to the one hit.
func hit(at: Vector3, n: Vector3, power: float, color: Color, ground: float) -> void:
	star(at, lerpf(1.3, 2.8, power), color, 0.14)
	sparks(at, (n * 0.4 + Vector3.UP * 0.4).normalized(), 10 + int(16 * power), 20.0, 0.6, ground, 0.06)
	if power > 0.6:
		chips(at, n, 5, 14.0, ground, Color(0.4, 0.38, 0.38))


## Coming down. A skirt of dust thrown outward along the ground, not a floating hoop.
func land(at: Vector3, normal: Vector3, velocity: Vector3, power: float, kind: String) -> void:
	var u := normal.cross(Vector3.FORWARD if absf(normal.z) < 0.9 else Vector3.RIGHT).normalized()
	var w := normal.cross(u)
	var flat := velocity - normal * velocity.dot(normal)
	if kind == "steel":
		for i in 3:
			sparks(at + normal * 0.2, (flat.normalized() * 0.6 + normal * 0.3).normalized(), int(9 * power), 22.0, 0.5, at.y)
		star(at + normal * 0.4, 1.2 * power, Color(1.0, 0.7, 0.3), 0.1)
		return
	var n := int(10 + 12 * power)
	for i in n:
		var a := TAU * (i + _rng.randf()) / n
		var out := u * cos(a) + w * sin(a)
		puff(at + out * (0.8 + power * 0.5) + normal * 0.35, out * (7.0 + 9.0 * power) + flat * 0.3 + normal * 1.2, 0.85 + 0.55 * power, 0.45 + 0.25 * power, dust_for(kind))


## A thruster firing hard: a flat cough of gas. Used for ignition and side thrust.
func blast(at: Vector3, dir: Vector3, color: Color, size: float, carry: Vector3) -> void:
	for i in 7:
		var v := (dir + Vector3(_rng.randfn(0, 0.22), _rng.randfn(0, 0.22), _rng.randfn(0, 0.22))) * _rng.randf_range(12.0, 30.0)
		puff(at + dir * 0.4 * i * size, v + carry, 1.05 * size, 0.26 + 0.03 * i, color.lerp(Color.WHITE, 0.45 if i < 3 else 0.0), true)


func dust_for(kind: String) -> Color:
	return pave_color if kind == "pave" else ground_color
