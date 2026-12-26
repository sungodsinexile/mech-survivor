class_name MachineFx
extends Node3D
## Every mark a machine makes on the world: dust, sparks, chips, hits, skate tracks.
## Shared by all racers in a scene. Four fixed pools, one draw call each. Nothing is created
## or freed while racing, and particles cost nothing after they are born (see fx_common).
##
## Amounts, sizes and switches: Esc -> Visuals (FxSettings). Look: shaders/fx/. When things fire: MachineFx.of(self)
## in RacerModel and RacerMech. Guide: docs/MACHINE_FX.md.

## Kinds of puff. The order matches the vec4 settings in puff_body.gdshaderinc.
enum {DUST, GAS, SOOT, BURST}
## Racers further than this from the camera don't raise dust.
const DUST_RANGE := 260.0
const PUFF := preload("res://shaders/fx/puff.gdshader")
const PUFF_SOFT := preload("res://shaders/fx/puff_soft.gdshader")

const POOL := {"puff": 2400, "spark": 900, "star": 24, "track": 4800}

var _set := Game.fx_settings
var now := 0.0           ## stands still while a menu is open, so effects can be adjusted on screen
var _flame_now := 0.0    # flames keep burning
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
	_set.changed.connect(apply_settings)
	apply_settings()


## Everything here is read by the shaders, so it changes what is already on screen.
func apply_settings() -> void:
	var puff_mat: ShaderMaterial = _mat["puff"]
	var solid := _set.number("dust_opacity") >= 0.995
	puff_mat.shader = PUFF if solid else PUFF_SOFT
	puff_mat.set_shader_parameter("opacity", _set.number("dust_opacity"))
	puff_mat.set_shader_parameter("edge", _set.number("dust_edge"))
	puff_mat.set_shader_parameter("kick", _set.number("dust_kick"))
	puff_mat.set_shader_parameter("clear_distance", _set.number("dust_clear"))
	puff_mat.set_shader_parameter("rivals", _set.number("dust_rivals"))
	puff_mat.set_shader_parameter("amount_of", Vector4(amount(DUST), amount(GAS), amount(SOOT), amount(BURST)))
	var size := _set.number("dust_size")
	var life := _set.number("dust_life")
	puff_mat.set_shader_parameter("size_of", Vector4(size, 1.0, 1.0, size))
	puff_mat.set_shader_parameter("life_of", Vector4(life, 1.0, 1.0, life))
	var track_mat: ShaderMaterial = _mat["track"]
	track_mat.set_shader_parameter("opacity", _set.amount("marks_opacity", "marks"))
	track_mat.set_shader_parameter("width", _set.number("marks_width"))
	track_mat.set_shader_parameter("life", _set.number("marks_life"))
	var spark_mat: ShaderMaterial = _mat["spark"]
	spark_mat.set_shader_parameter("amount", _set.amount("spark_amount", "sparks"))
	spark_mat.set_shader_parameter("debris", _set.amount("impact_debris", "impacts"))
	spark_mat.set_shader_parameter("thick", _set.number("spark_size"))
	spark_mat.set_shader_parameter("life", _set.number("spark_life"))
	_mat["star"].set_shader_parameter("flash", _set.amount("impact_flash", "impacts"))
	var flame := exhaust_material()
	flame.set_shader_parameter("length_scale", _set.amount("flame_length", "flames"))
	flame.set_shader_parameter("width_scale", _set.amount("flame_width", "flames"))
	flame.set_shader_parameter("glow", _set.number("flame_glow"))


## How much of one kind of puff to raise. 1 is the original amount.
func amount(kind: int) -> float:
	match kind:
		GAS:
			return _set.amount("flame_burst", "flames")
		SOOT:
			return _set.amount("flame_soot", "flames")
		BURST:
			return _set.amount("dust_burst", "dust")
	return _set.amount("dust_amount", "dust")


## A whole number that averages out to x, so small amounts still show now and then.
func _some(x: float) -> int:
	return int(x) + (1 if _rng.randf() < fposmod(x, 1.0) else 0)


func _process(dt: float) -> void:
	_flame_now += dt
	if not Game.ui_open:
		now += dt
	for key: String in _mat:
		(_mat[key] as ShaderMaterial).set_shader_parameter("now", now)
	exhaust_material().set_shader_parameter("now", _flame_now)
	var look := Game.style * 100 + Game.palette
	if look != _seen_look:
		_seen_look = look
		_match_palette()


## Dust is the colour of the ground it came from, so it always belongs to the palette.
func _match_palette() -> void:
	var ink := Color(0.1, 0.08, 0.14)
	ground_color = Color(0.8, 0.74, 0.64)
	pave_color = Color(0.62, 0.62, 0.58)
	if Game.style == Game.STYLE_HAZE_INK:
		var p: Dictionary = StyleDirector.PALETTES[Game.palette]
		# The road's own colour, brighter and a little richer than the lit road reads.
		ground_color = (p["sand"] as Color).lerp(p["rock_low"], 0.12)
		ground_color = Color.from_hsv(ground_color.h, minf(ground_color.s * 1.1, 1.0), minf(ground_color.v * 1.04, 1.0))
		pave_color = (p["sand"] as Color).lerp(p["dark_low"], 0.25)
		ink = p["ink"]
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
func _put(key: String, at: Vector3, vel: Vector3, life: float, size: float, color: Color, kind := 0.0, ground := -99999.0, rank := 0.0) -> void:
	var mm: MultiMesh = _mm[key]
	var i: int = _next[key]
	_next[key] = (i + 1) % mm.instance_count
	mm.set_instance_transform(i, Transform3D(Basis(vel, Vector3(now, life, size), Vector3(_rng.randf(), kind, ground)), at))
	mm.set_instance_color(i, Color(color.srgb_to_linear(), rank))       # instance colours are not converted for us
	born[key] += 1


## One puff. Its place in the queue (rank) lets the shader thin puffs out when an amount drops.
func puff(at: Vector3, vel: Vector3, size: float, life: float, color: Color, kind := DUST, rival := false) -> void:
	var share := amount(kind) * (_set.number("dust_rivals") if rival else 1.0)
	if share > 0.0:
		_put("puff", at, vel, life * _rng.randf_range(0.8, 1.2), size * _rng.randf_range(0.75, 1.25), color, float(kind), 1.0 if rival else 0.0, _rng.randf() * share * 0.999)


## Same, but the amount setting decides whether (or how often) it happens.
func some_puff(at: Vector3, vel: Vector3, size: float, life: float, color: Color, kind: int) -> void:
	for i in _some(amount(kind)):
		puff(at, vel * _rng.randf_range(0.85, 1.15), size, life, color, kind)


func star(at: Vector3, size: float, color: Color, life := 0.13) -> void:
	_put("star", at, Vector3.ZERO, life, size, color)


## A length of skate mark lying on the ground.
func track(from: Vector3, to: Vector3, normal: Vector3, width: float, strength: float) -> void:
	var d := to - from
	if d.length() < 0.05 or d.length() > 12.0 or not _set.on("marks"):
		return
	var mm: MultiMesh = _mm["track"]
	var i: int = _next["track"]
	_next["track"] = (i + 1) % mm.instance_count
	var side := d.cross(normal).normalized() * width
	mm.set_instance_transform(i, Transform3D(Basis(side, normal, d * 1.04), (from + to) * 0.5 + normal * 0.07))
	mm.set_instance_color(i, track_color.srgb_to_linear())
	mm.set_instance_custom_data(i, Color(fmod(now, 64.0), 1.0, strength, 0.0))
	born["track"] += 1


# ------------------------------------------------------------------ whole effects
## A shower thrown along `dir` with some spread. `ground` is the height they bounce at.
func sparks(at: Vector3, dir: Vector3, count: int, speed: float, spread: float, ground: float, size := 0.05) -> void:
	var share := _set.amount("spark_amount", "sparks")
	for i in _some(count * share):
		var v := dir + Vector3(_rng.randfn(0, spread), absf(_rng.randfn(0, spread)) * 0.8, _rng.randfn(0, spread))
		_put("spark", at + v * 0.1, v * speed * _rng.randf_range(0.45, 1.15), _rng.randf_range(0.22, 0.6), size * _rng.randf_range(0.7, 1.4), Color.WHITE, 0.0, ground, _rng.randf() * share * 0.999)


func chips(at: Vector3, dir: Vector3, count: int, speed: float, ground: float, color: Color) -> void:
	var share := _set.amount("impact_debris", "impacts")
	for i in _some(count * share):
		var v := dir + Vector3(_rng.randfn(0, 0.5), absf(_rng.randfn(0.3, 0.5)), _rng.randfn(0, 0.5))
		_put("spark", at, v * speed * _rng.randf_range(0.4, 1.0), _rng.randf_range(0.6, 1.3), _rng.randf_range(0.14, 0.4), color.darkened(_rng.randf_range(0.0, 0.4)), 1.0, ground, _rng.randf() * share * 0.999)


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
		some_puff(at + normal * 0.4, along * 0.25 + normal * 3.0, 0.8 + hard * 0.8, 0.4, ground_color, BURST)      # rock powders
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
	for i in _some(16 * amount(BURST)):
		var out := (Vector3(_rng.randfn(), absf(_rng.randfn()) * 0.6, _rng.randfn()) + normal * 1.2).normalized()
		puff(at + out * 0.5, out * _rng.randf_range(6.0, 15.0), 1.7 * big, 0.75, Color(0.36, 0.34, 0.36) if collider_is_steel else ground_color, BURST)


## Machine on machine. n points from the one hitting to the one hit.
func hit(at: Vector3, n: Vector3, power: float, color: Color, ground: float) -> void:
	star(at, lerpf(1.3, 2.8, power), color, 0.14)
	sparks(at, (n * 0.4 + Vector3.UP * 0.4).normalized(), 10 + int(16 * power), 20.0, 0.6, ground, 0.06)
	if power > 0.6:
		chips(at, n, 5, 14.0, ground, Color(0.4, 0.38, 0.38))


## Prototype concussive shell: warm flash, expanding smoke and metal sparks.
## Uses existing pooled visual effects only; no damage or physics in the FX node.
func concussion_burst(at: Vector3, normal: Vector3, ground: float) -> void:
	star(at, 5.0, Color(1.0, 0.63, 0.22), 0.20)
	sparks(at, (normal * 0.35 + Vector3.UP * 0.4).normalized(), 42, 28.0, 0.8, ground, 0.09)
	chips(at, normal, 8, 16.0, ground, Color(0.3, 0.28, 0.27))
	for i in _some(18 * amount(BURST)):
		var out := (Vector3(_rng.randfn(), absf(_rng.randfn()) * 0.7, _rng.randfn()) + normal * 0.3).normalized()
		puff(at + out * 0.5, out * _rng.randf_range(7.0, 17.0), 1.8, 0.6 + _rng.randf() * 0.3, Color(0.38, 0.35, 0.32), BURST)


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
	var n := _some((10 + 12 * power) * amount(BURST))
	for i in n:
		var a := TAU * (i + _rng.randf()) / n
		var out := u * cos(a) + w * sin(a)
		puff(at + out * (0.8 + power * 0.5) + normal * 0.35, out * (7.0 + 9.0 * power) + flat * 0.3 + normal * 1.2, 0.85 + 0.55 * power, 0.45 + 0.25 * power, dust_for(kind), BURST)


## A thruster firing hard: a flat cough of gas. Used for ignition and side thrust.
func blast(at: Vector3, dir: Vector3, color: Color, size: float, carry: Vector3) -> void:
	for i in _some(7 * amount(GAS)):
		var v := (dir + Vector3(_rng.randfn(0, 0.22), _rng.randfn(0, 0.22), _rng.randfn(0, 0.22))) * _rng.randf_range(12.0, 30.0)
		puff(at + dir * 0.4 * i * size, v + carry, 1.05 * size, 0.26 + 0.03 * i, color.lerp(Color.WHITE, 0.45 if i < 3 else 0.0), GAS)


func dust_for(kind: String) -> Color:
	return pave_color if kind == "pave" else ground_color
