class_name Cutter
extends Node3D
## THE CUTTER (December 19). A trench-cutting machine, about 220 m long, running
## down the canyon on the maglev guideway. Claude's design from the user's
## references (tunnel-boring machines, the Bagger 293 bucket-wheel excavator,
## refineries at night, reef and giant squid):
##
##   head      a TBM cutter disc, spinning, a squid's eye at the hub
##   mantle    a tunnel shield with a squid's skin: chromatophore spots whose waves
##             of light are its tells (calm green running aft; red running toward
##             whatever is about to act; white when the eye opens)
##   back      a refinery deck: pipe racks, lit columns, four FLARE STACKS that
##             vent fire. The valve heads are weak points, open between vents.
##   arms      two bucket-wheel booms folded along its flanks. In the basins they
##             swing out and sweep. The SHOULDERS are weak points, only while out.
##   belly     a SIPHON that jets backward (from the canyon after the mesa on).
##             Its intake is a weak point, only from below.
##   tail      a squid's fins, and umbilical tentacles that trail and whip.
##
## The fight moves with it: the rigs in the first canyon, the arms in the first
## basin, the siphon after the mesa, and in the last basin it stops and fights
## face to face: the eye opens between spins. Weak points you don't destroy
## stay in the final fight with you.

const SEG_N := 5
const SEG_GAP := 56.0
const R := 16.0
const RIDE_V := 29.0
const SPEED := 58.0
const SLOW := 20.0
## chase speed per stage (stage 0 and 2 are drilling)
const CHASE_SPEED := [0.0, 50.0, 0.0, 62.0]
## head centre to the front of the cutter disc
const HEAD_FRONT := 30.0
const BOOM_L := 84.0

var s_head := 520.0
var stage := 0
var drilling := true
var drill_t := 0.0
var reached_target := false
## the vulnerability cycle: all valves down -> it stops and opens its mouth
var mouth := false
var mouth_t := 0.0
var cycles := 0
const MOUTH_TIME := 5.0
var speed := SPEED
var carrier_velocity := Vector3.ZERO
var mission: Node
var segs: Array[AnimatableBody3D] = []
var skins: Array[ShaderMaterial] = []
var parts: Array[CutterPart] = []
var stacks := []        # {part, flame, period, offset, venting, warn}
var booms := []         # {pivot, body, wheel, joint, side, out, alive, hurt_cd}
var tentacles := []     # {anchor, nodes (PackedVector3Array), meshes, phase, cd}
var head_disc: Node3D
var eye: CutterPart
var petals: Array[Node3D] = []
var siphon: CutterPart
var jet: MeshInstance3D
var jet_t := 3.0
var jet_on := 0.0
var jet_cd := 0.0
var phase := "A"
var t := 0.0
var dead := false
var death_t := 0.0
var drone_t := 3.0
var drones: Array = []
var eye_cycle := 0.0
var eye_open := false
var head_cd := 0.0
var debris_t := 0.0
var spin := 1.0
var total_hp := 0.0
var rng := RandomNumberGenerator.new()
var _prev_head := Vector3.ZERO
var flak_t := 2.0
var flak_shots := 0
var flak_gap := 0.0
var stats := {"flak_hits": 0, "vents_hit": 0, "boom_hits": 0, "jet_hits": 0, "tentacle_hits": 0, "head_hits": 0}


static func u_off(s: float) -> float:
	# takes the left channel round the mesa
	if CanyonPath.BRANCH.size() != 2:
		return 0.0
	var a := smoothstep(1440.0, 1515.0, s) * (1.0 - smoothstep(1885.0, 1960.0, s))
	return -63.0 * a


func _ready() -> void:
	add_to_group("boss")
	if CanyonPath.DRILL_WALLS.size() > 0:
		s_head = float(CanyonPath.DRILL_WALLS[0]) - HEAD_FRONT
	rng.seed = 1919
	_build()
	_place(0.0)


func boss_name() -> String:
	return "THE CUTTER"


# --- building ------------------------------------------------------------------
func _skin(body_z: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/cutter_skin.gdshader")
	m.set_shader_parameter("body_z", body_z)
	var tex := NoiseTexture2D.new()
	var n := FastNoiseLite.new()
	n.frequency = 0.05
	tex.noise = n
	tex.seamless = true
	m.set_shader_parameter("grain", tex)
	skins.append(m)
	return m


func _commit(parent: Node3D, kits: Dictionary) -> void:
	var mats := {"steel": load("res://materials/kit_steel.tres"), "paint": load("res://materials/kit_paint.tres"),
		"strip": load("res://materials/kit_strip.tres"), "dark": load("res://materials/rock_dark.tres"), "lamp": load("res://materials/kit_lamp.tres")}
	for key in kits:
		if String(key).begins_with("_"):
			continue
		var k: KitMesh = kits[key]
		var mesh := k.commit()
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		if key == "skin":
			mi.material_override = kits["_skin_mat"]
			mi.set_meta("no_style", true)
		elif key.begins_with("_"):
			continue
		else:
			mi.material_override = mats[key]
		parent.add_child(mi)


func _kits() -> Dictionary:
	return {"skin": KitMesh.new(), "steel": KitMesh.new(), "paint": KitMesh.new(), "strip": KitMesh.new(), "dark": KitMesh.new(), "lamp": KitMesh.new()}


func _hull(k: KitMesh, z0: float, z1: float, r0: float, r1: float, n := 16) -> void:
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	for i in n:
		var an := TAU * i / n
		a.append(Vector3(cos(an) * r0, sin(an) * r0, z0))
		b.append(Vector3(cos(an) * r1, sin(an) * r1, z1))
	k.prism(a, b, false, false)


func _part(seg: Node3D, kind: String, pos: Vector3, hp: float, r: float) -> CutterPart:
	var p := CutterPart.new()
	p.cutter = self
	p.part_kind = kind
	p.max_hp = hp
	p.radius = r
	p.visual_r = r * 0.8
	p.position = pos
	p.set_meta("arena", -1)
	seg.add_child(p)
	parts.append(p)
	total_hp += hp
	return p


func _add_flame(parent: Node3D, pos: Vector3, h: float, r: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r * 0.25
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 10
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = col
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.set_meta("no_style", true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.visible = false
	parent.add_child(mi)
	return mi


func _build() -> void:
	for i in SEG_N:
		var body := AnimatableBody3D.new()
		body.name = "Seg%d" % i
		body.sync_to_physics = false
		body.collision_layer = Game.LAYER_WORLD
		body.collision_mask = 0
		body.top_level = true
		add_child(body)
		segs.append(body)
		var L := 54.0 if i in [1, 2, 3] else (38.0 if i == 0 else 58.0)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = R
		cyl.height = L
		cs.shape = cyl
		cs.rotation = Vector3(PI * 0.5, 0, 0)
		if i == 4:
			cyl.radius = R * 0.7
			cs.position = Vector3(0, 0, -6)
			cyl.height = 40.0
		body.add_child(cs)
		var k := _kits()
		k["_skin_mat"] = _skin(i * SEG_GAP)
		var hz := L * 0.5
		if i == 4:
			# the mantle tapering to a point, with fins
			_hull(k["skin"], -hz, hz * 0.2, R, R * 0.75)
			_hull(k["skin"], hz * 0.2, hz, R * 0.75, 2.0)
			for sd in [-1.0, 1.0]:
				var fin := PackedVector3Array([Vector3(sd * R * 0.6, 0, -hz * 0.4), Vector3(sd * R * 2.1, 0, hz * 0.45), Vector3(sd * R * 0.35, 0, hz * 0.95)])
				var fin2 := PackedVector3Array()
				for v in fin:
					fin2.append(v + Vector3(0, 0.8, 0))
				k["skin"].prism(fin, fin2, true, true)
		else:
			_hull(k["skin"], -hz, hz, R, R)
		# bellows rings and bolted bands (the TBM shield)
		for z in [-hz, hz]:
			_hull(k["steel"], z - 1.2, z + 1.2, R + 0.6, R + 0.6)
		# maglev pads underneath, glowing onto the guideway
		k["steel"].cbox(Vector3(0, -R + 0.5, 0), Vector3(7.0, 3.0, L * 0.6), 0.8)
		k["strip"].box(Vector3(0, -R - 1.05, 0), Vector3(5.0, 0.15, L * 0.55))
		if i in [1, 3]:
			_refinery(body, k, hz, i)
		if i == 2:
			_build_booms(body, k)
		if i == 3:
			_build_siphon(body, k)
		if i == 0:
			_build_head(body, k, hz)
		if i == 4:
			_build_tentacles(body, hz)
		_commit(body, k)


## The back is a refinery: pipe racks, lit columns, two flare stacks per deck.
func _refinery(body: Node3D, k: Dictionary, hz: float, i: int) -> void:
	var top := R - 1.0
	for x in [-6.0, 6.0]:
		k["steel"].beam(Vector3(x, top + 5.0, -hz + 2.0), Vector3(x, top + 5.0, hz - 2.0), 0.7)
		k["steel"].tube(Vector3(x * 0.6, top + 3.0, -hz + 2.0), Vector3(x * 0.6, top + 3.0, hz - 2.0), 0.9, 6)
		var z := -hz + 4.0
		while z < hz - 2.0:
			k["steel"].beam(Vector3(x, top, z), Vector3(x, top + 6.0, z), 0.5)
			k["strip"].box(Vector3(x, top + 6.2, z), Vector3(0.6, 0.3, 0.6))
			z += 6.0
	# lit columns (distillation towers)
	for c in [Vector3(-7.5, top, -hz * 0.6), Vector3(7.5, top, hz * 0.5)]:
		k["steel"].tube(c, c + Vector3(0, 14.0, 0), 1.6, 8)
		for y in [4.0, 8.0, 12.0]:
			k["strip"].tube(c + Vector3(0, y, 0), c + Vector3(0, y + 0.4, 0), 1.75, 8)
	for sz in [-hz * 0.35, hz * 0.3]:
		var base := Vector3(0, top, sz)
		for j in 5:
			k["paint" if j % 2 == 0 else "steel"].tube(base + Vector3(0, j * 3.8, 0), base + Vector3(0, (j + 1) * 3.8, 0), 2.0, 8)
		var head := base + Vector3(0, 21.0, 0)
		var part := _part(body, "stack", head, 520.0, 3.6)
		var flame := _add_flame(body, head + Vector3(0, 21.0, 0), 40.0, 4.5, Color(1.0, 0.55, 0.15, 0.55))
		stacks.append({"part": part, "flame": flame, "period": 5.5, "offset": float(stacks.size()) * 1.4 + (0.6 if i == 3 else 0.0), "venting": false, "warn": false, "cd": 0.0})


func _build_booms(body: Node3D, k: Dictionary) -> void:
	for sd in [-1.0, 1.0]:
		var piv := Node3D.new()
		piv.position = Vector3(sd * (R - 1.0), R - 3.0, -8.0)
		body.add_child(piv)
		k["steel"].cbox(piv.position, Vector3(7.0, 7.0, 9.0), 1.5)
		var bk := _kits()
		bk["_skin_mat"] = null
		# the boom: a truss arm out along its -Z, the bucket wheel at the end
		for x in [-2.8, 2.8]:
			for y in [-2.8, 2.8]:
				bk["paint" if y > 0.0 else "steel"].beam(Vector3(x, y, -4.0), Vector3(x * 0.55, y * 0.55, -BOOM_L), 1.1)
		bk["steel"].cbox(Vector3(0, 0, -10.0), Vector3(6.5, 6.5, 14.0), 1.2)
		var z := -6.0
		var flip := false
		while z > -BOOM_L + 4.0:
			var w := lerpf(2.8, 1.55, -z / BOOM_L)
			bk["steel"].beam(Vector3(-w, -w if flip else w, z), Vector3(w, w if flip else -w, z - 6.0), 0.6)
			bk["steel"].beam(Vector3(-w, w, z), Vector3(-w, -w, z), 0.6)
			bk["steel"].beam(Vector3(w, w, z), Vector3(w, -w, z), 0.6)
			flip = not flip
			z -= 6.0
		bk["strip"].beam(Vector3(0, -1.7, -4.0), Vector3(0, -1.1, -BOOM_L + 2.0), 0.2)
		_commit(piv, bk)
		var wheel := Node3D.new()
		wheel.position = Vector3(0, 0, -BOOM_L)
		piv.add_child(wheel)
		var wk := _kits()
		var rim_prev := Vector3.ZERO
		for j in 13:
			var a := TAU * j / 12.0
			var p := Vector3(0, cos(a) * 10.0, sin(a) * 10.0)
			if j > 0:
				wk["steel"].beam(rim_prev, p, 1.0)
			rim_prev = p
			if j == 12:
				break
			wk["steel"].beam(Vector3.ZERO, p * 0.95, 0.8)
			# buckets with teeth
			wk["paint"].cbox(p * 1.08, Vector3(3.4, 3.6, 3.2), 0.6, Basis(Vector3.RIGHT, a))
			wk["steel"].cbox(p * 1.24, Vector3(2.8, 0.8, 1.0), 0.2, Basis(Vector3.RIGHT, a))
		wk["steel"].tube(Vector3(-2.0, 0, 0), Vector3(2.0, 0, 0), 3.0, 10)
		_commit(wheel, wk)
		var bb := AnimatableBody3D.new()
		bb.sync_to_physics = false
		bb.collision_layer = Game.LAYER_WORLD
		bb.collision_mask = 0
		bb.top_level = true
		var bcs := CollisionShape3D.new()
		var bsh := BoxShape3D.new()
		bsh.size = Vector3(3.6, 3.6, BOOM_L - 8.0)
		bcs.shape = bsh
		bb.add_child(bcs)
		add_child(bb)
		var joint := _part(body, "joint", piv.position + Vector3(sd * 1.5, 4.5, 0), 700.0, 4.0)
		booms.append({"pivot": piv, "body": bb, "wheel": wheel, "joint": joint, "side": sd, "out": 0.0, "alive": true, "cd": 0.0})


func _build_siphon(body: Node3D, k: Dictionary) -> void:
	k["steel"].tube(Vector3(0, -R + 1.0, 0), Vector3(0, -R - 2.5, 18.0), 3.2, 10)
	k["paint"].tube(Vector3(0, -R - 2.5, 18.0), Vector3(0, -R - 3.2, 21.0), 4.2, 10)
	siphon = _part(body, "siphon", Vector3(0, -R - 1.5, -5.0), 700.0, 4.2)
	jet = _add_flame(body, Vector3(0, -R - 4.0, 21.0 + 40.0), 80.0, 14.0, Color(0.7, 0.95, 1.0, 0.35))
	jet.rotation = Vector3(-PI * 0.5 + 0.08, 0, 0)


func _build_head(body: Node3D, k: Dictionary, hz: float) -> void:
	head_disc = Node3D.new()
	head_disc.position = Vector3(0, 0, -hz - 3.0)
	body.add_child(head_disc)
	var hk := _kits()
	var DR := R + 1.2
	# the face plate behind the spokes, and the bearing hub
	_hull(hk["dark"], 1.0, 2.6, DR - 0.5, DR - 0.5, 24)
	var face := PackedVector3Array()
	var face2 := PackedVector3Array()
	for j in 24:
		var a := TAU * j / 24.0
		face.append(Vector3(cos(a), sin(a), 0) * (DR - 0.5) + Vector3(0, 0, 1.0))
		face2.append(Vector3(cos(a), sin(a), 0) * (DR - 0.5) + Vector3(0, 0, 2.6))
	hk["dark"].prism(face, face2, true, false)
	hk["steel"].tube(Vector3(0, 0, 1.0), Vector3(0, 0, -2.5), 6.0, 12)
	for j in 6:
		var a := TAU * j / 6.0
		var dir := Vector3(cos(a), sin(a), 0)
		hk["steel"].cbox(dir * (DR * 0.55), Vector3(DR * 0.9, 3.6, 3.4), 0.7, Basis(Vector3.BACK, a))
		# cutter discs and scrapers along each spoke
		for tk in 6:
			var rr := 6.5 + tk * (DR - 7.5) / 5.0
			hk["paint" if tk % 2 == 0 else "steel"].cbox(dir * rr + Vector3(0, 0, -2.2), Vector3(1.6, 1.6, 1.8), 0.4, Basis(Vector3.BACK, a))
	# scrapers between spokes
	for j in 6:
		var a := TAU * (j + 0.5) / 6.0
		for tk in 3:
			var rr := 9.0 + tk * 3.0
			hk["steel"].cbox(Vector3(cos(a), sin(a), 0) * rr + Vector3(0, 0, -0.2), Vector3(2.4, 0.9, 1.4), 0.25, Basis(Vector3.BACK, a + PI * 0.5))
	for j in 32:
		var a0 := TAU * j / 32.0
		var a1 := TAU * (j + 1) / 32.0
		hk["steel"].beam(Vector3(cos(a0), sin(a0), -0.5) * Vector3(DR, DR, 1), Vector3(cos(a1), sin(a1), -0.5) * Vector3(DR, DR, 1), 2.0)
		if j % 2 == 0:
			hk["paint"].cbox(Vector3(cos(a0), sin(a0), 0) * DR + Vector3(0, 0, -1.8), Vector3(1.4, 1.4, 1.6), 0.3, Basis(Vector3.BACK, a0))
	_commit(head_disc, hk)
	eye = _part(body, "eye", Vector3(0, 0, -hz - 6.5), 1400.0, 5.5)
	# the eye's socket: an iridescent ring and a dark W pupil band, like a cuttlefish
	var ek := _kits()
	ek["strip"].tube(Vector3(0, 0, -hz - 4.8), Vector3(0, 0, -hz - 5.4), 6.4, 16)
	ek["dark"].cbox(Vector3(0, 0, -hz - 10.4), Vector3(5.8, 1.6, 0.6), 0.5)
	_commit(body, ek)
	for j in 4:
		var pet := Node3D.new()
		pet.position = Vector3(0, 0, -hz - 7.5)
		pet.rotation = Vector3(0, 0, TAU * j / 4.0)
		body.add_child(pet)
		var pk := _kits()
		pk["paint"].cbox(Vector3(0, 3.2, 0), Vector3(6.4, 6.6, 1.0), 1.0)
		_commit(pet, pk)
		petals.append(pet)
	# lamps around the bearing, like a TBM working face
	for j in 8:
		var a := TAU * j / 8.0
		k["lamp"].box(Vector3(cos(a) * (R + 0.8), sin(a) * (R + 0.8), -hz + 1.0), Vector3(1.0, 1.0, 1.0))


func _build_tentacles(body: Node3D, hz: float) -> void:
	var unit := CylinderMesh.new()
	unit.top_radius = 0.7
	unit.bottom_radius = 0.9
	unit.height = 1.0
	unit.radial_segments = 6
	var club := SphereMesh.new()
	club.radius = 1.8
	club.height = 3.0
	for j in 4:
		var tip_mat := Game.glow_mat(Color(1.0, 0.45, 0.7), 2.5).duplicate() as StandardMaterial3D
		var a := Vector3(-3.5 if j % 2 == 0 else 3.5, -3.0 if j < 2 else 2.5, hz - 2.0)
		var nodes := PackedVector3Array()
		var meshes: Array[MeshInstance3D] = []
		for n in 12:
			nodes.append(Vector3.ZERO)
			var mi := MeshInstance3D.new()
			mi.mesh = club if n == 11 else unit
			mi.material_override = tip_mat if n == 11 else skins[skins.size() - 1]
			mi.set_meta("no_style", true)
			mi.top_level = true
			add_child(mi)
			meshes.append(mi)
		tentacles.append({"anchor": a, "body": body, "nodes": nodes, "meshes": meshes, "ph": j * 1.7, "cd": 0.0, "init": false})


# --- running ---------------------------------------------------------------------
func _frame(s: float) -> Transform3D:
	var f := CanyonPath.frame(s)
	var r := CanyonPath.right(f[1])
	var fw := CanyonPath.fwd(f[1])
	return Transform3D(Basis(r, Vector3.UP, -fw), CanyonPath.world(s, u_off(s), RIDE_V))


func _place(dt: float) -> void:
	for i in SEG_N:
		var xf := _frame(s_head - i * SEG_GAP)
		if i == 0 and dt > 0.0:
			carrier_velocity = (xf.origin - _prev_head) / dt
			_prev_head = xf.origin
		elif i == 0:
			_prev_head = xf.origin
		segs[i].global_transform = xf


func _process(dt: float) -> void:
	# purely visual: the head spins, the wheels turn, flames flicker
	if head_disc:
		head_disc.rotate_z(dt * 2.4 * spin)
		if not dead and spin > 0.5 and rng.randf() < dt * (30.0 if speed > 5.0 else 10.0):
			var a := rng.randf() * TAU
			var pos := head_disc.global_transform * Vector3(cos(a) * (R + 1.0), sin(a) * (R + 1.0), -2.0)
			Game.flash(pos, Color(1.0, 0.75, 0.35) if rng.randf() < 0.6 else Color(0.9, 0.75, 0.55), rng.randf_range(1.5, 4.0), 0.25)
		if not dead and speed > 5.0 and rng.randf() < dt * 12.0:
			var tail := segs[SEG_N - 1].global_transform * Vector3(rng.randf_range(-R, R), -R - 2.0, rng.randf_range(10.0, 30.0))
			Game.flash(tail, Color(0.85, 0.72, 0.55, 0.6), rng.randf_range(4.0, 9.0), 0.6)
	for b in booms:
		(b["wheel"] as Node3D).rotate_x(dt * 3.0 * (1.0 if b["alive"] else 0.0))


func _physics_process(dt: float) -> void:
	t += dt
	var p := Game.player() as FlightMech
	if dead:
		_dying(dt)
		return
	_cycle(dt)
	_drive(dt, p)
	_place(dt)
	_booms(dt, p)
	_stacks(dt, p)
	_siphon(dt, p)
	_tentacles(dt, p)
	_head(dt, p)
	_flak(dt, p)
	_drones(dt)
	_tells()


## The run: drilling at the first wall when you arrive; break through, chase to
## the second wall; drill; break through; the last run at the storehouse.
## stage 0 drill wall 1 / 1 chase / 2 drill wall 2 / 3 final run.
func _drive(dt: float, _p: FlightMech) -> void:
	var walls: Array = CanyonPath.DRILL_WALLS
	if drilling:
		speed = 0.0
		drill_t += dt
		return
	var target: float = CHASE_SPEED[mini(stage, CHASE_SPEED.size() - 1)]
	if mouth:
		target = 0.0
	speed = move_toward(speed, target, (30.0 if mouth else 10.0) * dt)
	s_head += speed * dt
	if stage == 1 and walls.size() > 1 and s_head >= float(walls[1]) - HEAD_FRONT:
		s_head = float(walls[1]) - HEAD_FRONT
		_start_drilling()
	if stage >= 3 and s_head >= fail_s():
		s_head = fail_s()
		speed = 0.0
		if mission != null and not reached_target:
			reached_target = true
			mission.fail()


## Valves down -> it stops, the mouth opens (MOUTH_TIME), then fresh valves rise.
func _cycle(dt: float) -> void:
	if drilling:
		return
	if mouth:
		mouth_t -= dt
		if mouth_t <= 0.0:
			mouth = false
			cycles += 1
			for st in stacks:
				(st["part"] as CutterPart).revive()
			Game.say("IT'S CLOSING — NEW VALVES", Color(1.0, 0.7, 0.4))
		return
	for st in stacks:
		if (st["part"] as CutterPart).is_alive():
			return
	mouth = true
	mouth_t = MOUTH_TIME
	Game.say("THE MOUTH IS OPEN — GET IN FRONT OF IT", Color(1.0, 0.9, 0.5))


func fail_s() -> float:
	return CanyonPath.LENGTH + 20.0 - HEAD_FRONT


func _start_drilling() -> void:
	drilling = true
	drill_t = 0.0
	stage = 2 if stage == 1 else stage
	speed = 0.0
	if mission != null:
		mission.on_drilling(stage / 2)


## Called by the mission when it's time: through the wall and away.
func break_through() -> void:
	drilling = false
	stage += 1
	Game.shake_at(segs[0].global_position, 0.9, 300.0)
	for i in 14:
		var pos := segs[0].global_transform * Vector3(rng.randf_range(-R * 1.6, R * 1.6), rng.randf_range(-R, R * 2.0), -30.0 - rng.randf() * 30.0)
		Game.flash(pos, Color(0.85, 0.7, 0.5), rng.randf_range(8.0, 18.0), 0.9)
	Game.say("IT'S THROUGH — CATCH IT", Color(1.0, 0.6, 0.4))


func _behind(p: FlightMech) -> bool:
	var to := p.global_position - segs[0].global_position
	return to.dot(-segs[0].global_basis.z) < 0.0


## Basins (and the last stand): the arms swing out and sweep.
func _booms(dt: float, p: FlightMech) -> void:
	var s_arms := s_head - 2.0 * SEG_GAP
	var deploy := drilling
	for n in CanyonPath.NODES:
		if s_arms > n[0] + 30.0 and s_arms < n[1] - 30.0:
			deploy = true
	for b in booms:
		var sd: float = b["side"]
		b["out"] = move_toward(b["out"], 1.0 if (deploy and b["alive"]) else 0.0, dt * 0.6)
		var o: float = smoothstep(0.0, 1.0, b["out"])
		var sweep := sin(t * 0.9 + (0.0 if sd < 0.0 else 1.6))
		var yaw := lerpf(PI, PI * 0.5 * -sd + 0.35 * sweep * -sd, o)
		var pitch := lerpf(-0.04, -0.15 + 0.45 * sin(t * 0.7 + sd), o)
		if not b["alive"]:
			pitch = lerpf(pitch, -1.2, 0.5)
		var piv: Node3D = b["pivot"]
		piv.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
		var bb: AnimatableBody3D = b["body"]
		bb.global_transform = piv.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0, -(BOOM_L * 0.5 + 2.0)))
		b["cd"] = maxf(0.0, b["cd"] - dt)
		var wheel_pos: Vector3 = (b["wheel"] as Node3D).global_position
		if b["alive"] and o > 0.3:
			if wheel_pos.y < 7.0 and rng.randf() < dt * 14.0:
				Game.flash(wheel_pos + Vector3(rng.randf_range(-4, 4), -2, rng.randf_range(-4, 4)), Color(1.0, 0.75, 0.4), 3.0, 0.25)
			if p != null and b["cd"] <= 0.0 and p.aim_center().distance_to(wheel_pos) < 12.5:
				b["cd"] = 1.0
				stats["boom_hits"] += 1
				p.take_damage(80.0, wheel_pos)
				Game.style_event.emit("THE WHEEL", 0.0)


func _stacks(dt: float, p: FlightMech) -> void:
	for st in stacks:
		var part: CutterPart = st["part"]
		var ph := fposmod(t + float(st["offset"]), float(st["period"]))
		var alive := part.is_alive()
		st["venting"] = alive and ph > float(st["period"]) - 1.6
		st["warn"] = alive and ph > float(st["period"]) - 2.4 and not st["venting"]
		var fl: MeshInstance3D = st["flame"]
		fl.visible = st["venting"]
		if fl.visible:
			fl.scale = Vector3(1.0 + 0.15 * sin(t * 40.0), 0.9 + 0.2 * sin(t * 23.0), 1.0 + 0.15 * cos(t * 37.0))
		st["cd"] = maxf(0.0, float(st["cd"]) - dt)
		if st["venting"] and p != null and st["cd"] <= 0.0:
			var base := part.global_position
			var rel := p.aim_center() - base
			if rel.y > -2.0 and rel.y < 44.0 and Vector2(rel.x, rel.z).length() < 5.5:
				st["cd"] = 0.6
				stats["vents_hit"] += 1
				p.take_damage(45.0, base)
				p.velocity += Vector3.UP * 25.0


func _siphon(dt: float, p: FlightMech) -> void:
	var active := stage >= 1 and siphon.is_alive()
	jet_cd = maxf(0.0, jet_cd - dt)
	if not active:
		jet.visible = false
		jet_on = 0.0
		return
	jet_t -= dt
	if jet_on > 0.0:
		jet_on -= dt
		jet.visible = true
		jet.scale = Vector3(1.0 + 0.1 * sin(t * 30.0), 1.0, 1.0 + 0.1 * sin(t * 27.0))
		if p != null:
			var mouth := segs[3].global_transform * Vector3(0, -R - 3.5, 21.0)
			var back := segs[3].global_basis.z
			var rel := p.aim_center() - mouth
			var along := rel.dot(back)
			var lat := (rel - back * along).length()
			if along > 0.0 and along < 85.0 and lat < 4.0 + along * 0.2:
				p.velocity += back * 70.0 * dt + (segs[3].global_basis.z) * 0.0
				if jet_cd <= 0.0:
					jet_cd = 0.6
					stats["jet_hits"] += 1
					p.take_damage(30.0, mouth)
					Game.style_event.emit("SIPHON JET — SPEED LOST", 0.0)
		if jet_on <= 0.0:
			jet_t = 6.5
	else:
		jet.visible = false
		if jet_t <= 0.0:
			jet_on = 1.8


func _tentacles(dt: float, p: FlightMech) -> void:
	var angry := 1.0 if stage == 0 else (2.2 if stage == 1 else 3.5)
	for tc in tentacles:
		var body: Node3D = tc["body"]
		var nodes: PackedVector3Array = tc["nodes"]
		var anchor: Vector3 = body.global_transform * (tc["anchor"] as Vector3)
		var back := body.global_basis.z
		var side := body.global_basis.x
		var up := body.global_basis.y
		if not tc["init"]:
			for n in nodes.size():
				nodes[n] = anchor + back * 5.0 * n
			tc["init"] = true
		nodes[0] = anchor
		for n in range(1, nodes.size()):
			var k := float(n) / nodes.size()
			var sway := (side * sin(t * 1.6 + n * 0.55 + float(tc["ph"])) + up * cos(t * 1.1 + n * 0.4 + float(tc["ph"]))) * angry * 1.6 * k
			var want := nodes[n - 1] + back * 5.0 + sway
			nodes[n] = nodes[n].lerp(want, 1.0 - exp(-9.0 * dt))
			var d := nodes[n] - nodes[n - 1]
			if d.length() > 5.5:
				nodes[n] = nodes[n - 1] + d.normalized() * 5.5
		# the strike: wind up (the club flares), then lunge at where you'll be
		tc["strike"] = maxf(-3.0, float(tc.get("strike", -3.0)) - dt)
		if p != null and float(tc["strike"]) <= -3.0 and p.aim_center().distance_to(nodes[nodes.size() - 1]) < 45.0 and rng.randf() < dt * 0.8:
			tc["strike"] = 1.3
			tc["aim"] = p.aim_center() + (p.velocity - carrier_velocity) * 0.6
		var sk: float = tc["strike"]
		var club_mat: StandardMaterial3D = (tc["meshes"][11] as MeshInstance3D).material_override
		club_mat.emission_energy_multiplier = 9.0 if sk > 0.6 else 2.5
		if sk > 0.0 and sk <= 0.6:
			var aim: Vector3 = tc["aim"]
			for n in range(6, nodes.size()):
				var k := float(n - 5) / (nodes.size() - 6)
				nodes[n] = nodes[n].lerp(nodes[n - 1] + (aim - nodes[n - 1]).normalized() * 5.5, k * (1.0 - exp(-18.0 * dt)))
		tc["nodes"] = nodes
		var meshes: Array = tc["meshes"]
		for n in meshes.size():
			var a := nodes[maxi(n - 1, 0)] if n > 0 else anchor
			var b := nodes[n]
			var mi: MeshInstance3D = meshes[n]
			if n == meshes.size() - 1:
				mi.global_position = b
				continue
			var mid := (a + b) * 0.5
			var dir := b - a
			var ln := maxf(dir.length(), 0.1)
			var yax := dir / ln
			var xax := yax.cross(Vector3.UP if absf(yax.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT).normalized()
			var zax := xax.cross(yax)
			var th := lerpf(1.0, 0.45, float(n) / meshes.size())
			mi.global_transform = Transform3D(Basis(xax * th, yax * ln, zax * th), mid)
		tc["cd"] = maxf(0.0, float(tc["cd"]) - dt)
		if p != null and tc["cd"] <= 0.0:
			for n in range(3, nodes.size()):
				if p.aim_center().distance_to(nodes[n]) < 3.4:
					tc["cd"] = 1.2
					stats["tentacle_hits"] += 1
					p.take_damage(50.0, nodes[n])
					p.velocity += (p.aim_center() - nodes[n]).normalized() * 30.0
					break


## Deck flak: the refinery columns shoot at anything hovering above its back.
## There's no safe perch: above is flak, the flanks are arms and tentacles,
## behind is the siphon jet, in front are the teeth.
func _flak(dt: float, p: FlightMech) -> void:
	if p == null or mouth:
		return
	var deck := segs[2]
	var rel := deck.global_transform.affine_inverse() * p.aim_center()
	var above := rel.y > R + 14.0 and absf(rel.z) < 140.0 and Vector2(rel.x, rel.z).length() < 160.0
	flak_t -= dt
	if flak_shots > 0:
		flak_gap -= dt
		if flak_gap <= 0.0:
			flak_gap = 0.13
			flak_shots -= 1
			var gun := segs[1 if flak_shots % 2 == 0 else 3].global_transform * Vector3(-7.5 if flak_shots % 2 == 0 else 7.5, R + 14.0, 0)
			var lead := p.aim_center() + (p.velocity - carrier_velocity) * 0.35
			var v := (lead - gun).normalized() * 130.0 + carrier_velocity
			Projectile.fire(get_tree().current_scene, gun, v, 35.0, false, Color(1.0, 0.85, 0.3), 1.3, 0.0, 2.0)
	elif above and flak_t <= 0.0:
		flak_t = 3.2
		flak_shots = 4
		flak_gap = 0.5      # the wind-up: the tells go red first
		Game.flash(segs[1].global_position + Vector3.UP * (R + 16.0), Color(1.0, 0.8, 0.3), 3.0, 0.3)


## The last stand: the head spins (teeth, flying debris), slows, opens the eye.
func _head(dt: float, p: FlightMech) -> void:
	head_cd = maxf(0.0, head_cd - dt)
	if mouth:
		eye_open = mouth_t < MOUTH_TIME - 0.8
		spin = maxf(0.0, spin - dt * 1.5)
	elif drilling:
		eye_open = false
		spin = 1.0
		debris_t -= dt
		if spin > 0.9 and debris_t <= 0.0 and p != null:
			debris_t = 0.8
			var rim := head_disc.global_transform * Vector3(cos(t * 3.0) * R, sin(t * 3.0) * R, -3.0)
			var aim := (p.aim_center() + p.velocity * 0.4 - rim).normalized()
			Projectile.fire(get_tree().current_scene, rim, aim * 110.0, 40.0, false, Color(1.0, 0.6, 0.3), 2.0, 0.0, 2.5)
	else:
		eye_open = false
		spin = 1.0
	for j in petals.size():
		var pet: Node3D = petals[j]
		var target := 1.0 if eye_open else 0.0
		var cur: float = pet.get_meta("open", 0.0)
		cur = move_toward(cur, target, dt * 2.5)
		pet.set_meta("open", cur)
		pet.rotation = Vector3(cur * 1.2, 0, TAU * j / 4.0)
	# the teeth: don't hang in front of a spinning disc
	if p != null and spin > 0.3 and head_cd <= 0.0:
		var rel := segs[0].global_transform.affine_inverse() * p.aim_center()
		if rel.z < -18.0 and rel.z > -32.0 and Vector2(rel.x, rel.y).length() < R + 2.0:
			head_cd = 0.8
			stats["head_hits"] += 1
			p.take_damage(70.0, head_disc.global_position)
			p.velocity += -segs[0].global_basis.z * 40.0


func _drones(dt: float) -> void:
	drone_t -= dt
	drones = drones.filter(func(d): return is_instance_valid(d) and d.is_alive())
	if drone_t <= 0.0 and drones.size() < 4 and mission != null:
		drone_t = 11.0
		for j in 3:
			var pos := segs[3].global_transform * Vector3(rng.randf_range(-6, 6), R + 10.0, rng.randf_range(-8, 8))
			var d: Enemy = mission.main._spawn("swarm", Transform3D(Basis.IDENTITY, pos), -1)
			d.engage_range = 300.0
			d.leash = 200.0
			drones.append(d)
		Game.flash(segs[3].global_position + Vector3.UP * (R + 6.0), Color(0.9, 1.0, 0.6), 8.0, 0.4)


## Chromatophores: the machine's tells.
func _tells() -> void:
	var col := Color(0.4, 1.0, 0.7)
	var amt := 0.35
	var spd := 8.0
	var warn := false
	for st in stacks:
		if st["warn"] or st["venting"]:
			warn = true
	if jet_t < 1.2 and stage >= 1 and siphon.is_alive():
		warn = true
	for b in booms:
		if float(b["out"]) > 0.05 and float(b["out"]) < 0.95:
			warn = true
	if flak_shots > 0:
		warn = true
	for tc in tentacles:
		if float(tc.get("strike", -3.0)) > 0.0:
			warn = true
	if warn:
		col = Color(1.0, 0.25, 0.2)
		amt = 1.0
		spd = -30.0
	if mouth:
		col = Color(1.0, 1.0, 1.0)
		amt = 1.4
		spd = 70.0
	for m in skins:
		m.set_shader_parameter("tell_color", col)
		m.set_shader_parameter("tell_amount", amt)
		m.set_shader_parameter("wave_speed", spd)


# --- weak points -----------------------------------------------------------------
func part_open(p: CutterPart) -> bool:
	if drilling:
		return false
	match p.part_kind:
		"stack":
			for st in stacks:
				if st["part"] == p:
					return not st["venting"]
		"joint":
			for b in booms:
				if b["joint"] == p:
					return float(b["out"]) > 0.6
		"siphon":
			var pl := Game.player() as FlightMech
			return stage >= 1 and pl != null and pl.aim_center().y < p.global_position.y - 1.0
		"eye":
			return eye_open
	return false


func part_hint(p: CutterPart) -> String:
	if drilling:
		return "SHUT WHILE IT DRILLS — clear the enemies"
	if part_open(p):
		return "OPEN — HIT IT"
	match p.part_kind:
		"stack":
			return "VENTING (wait for the flame)"
		"joint":
			return "ARMS FOLDED (they swing out in the basins)"
		"siphon":
			return "get UNDER it" if stage >= 1 else "SHUT (opens once it's moving)"
		"eye":
			return "SHUT (take out the valves: it opens its mouth)"
	return ""


func part_mult(_p: CutterPart) -> float:
	return 1.0


func on_part_destroyed(p: CutterPart) -> void:
	Game.hitstop(0.1, 0.05)
	match p.part_kind:
		"stack":
			Game.say("VALVE DESTROYED", Color(1.0, 0.85, 0.3))
		"joint":
			for b in booms:
				if b["joint"] == p:
					b["alive"] = false
					(b["body"] as AnimatableBody3D).collision_layer = 0
			Game.say("ARM DOWN", Color(1.0, 0.85, 0.3))
		"siphon":
			jet.visible = false
			Game.say("SIPHON DOWN", Color(1.0, 0.85, 0.3))
		"eye":
			dead = true
			death_t = 0.0
			Game.say("THE CUTTER IS DOWN", Color(0.6, 1.0, 0.7))


func integrity() -> float:
	var h := 0.0
	for p in parts:
		if is_instance_valid(p) and p.is_alive():
			h += p.hp
	return h / maxf(total_hp, 1.0)


func bar_info() -> Dictionary:
	var names := ["DRILLING — WALL 1", "BREAKING OUT", "DRILLING — WALL 2", "LAST RUN — THE STOREHOUSE"]
	var alive := {"stack": 0, "joint": 0, "siphon": 0}
	for p in parts:
		if is_instance_valid(p) and p.is_alive() and alive.has(p.part_kind):
			alive[p.part_kind] += 1
	var st: String = names[mini(stage, 3)]
	if mouth:
		st = "MOUTH OPEN — HIT THE EYE"
	var start_s: float = CanyonPath.DRILL_WALLS[0] if CanyonPath.DRILL_WALLS.size() > 0 else 0.0
	return {"name": boss_name(), "status": st, "frac": integrity(),
		"progress": clampf((s_head - start_s) / maxf(fail_s() - start_s, 1.0), 0.0, 1.0),
		"sub": "VALVES %d/4 (all four down: it opens)   EYE %d%%" % [alive["stack"], roundi(100.0 * eye.hp / eye.max_hp) if is_instance_valid(eye) else 0]}


func _dying(dt: float) -> void:
	death_t += dt
	speed = 0.0
	carrier_velocity = Vector3.ZERO
	spin = 0.0
	jet.visible = false
	for st in stacks:
		(st["flame"] as MeshInstance3D).visible = false
	if death_t < 3.5 and rng.randf() < dt * 10.0:
		var sg := segs[rng.randi() % SEG_N]
		var pos := sg.global_transform * Vector3(rng.randf_range(-R, R), rng.randf_range(-R, R), rng.randf_range(-20, 20))
		Game.flash(pos, Color(1.0, 0.7, 0.35), rng.randf_range(6.0, 14.0), 0.5)
		Game.shake_at(pos, 0.5, 200.0)
	for m in skins:
		m.set_shader_parameter("tell_amount", maxf(0.0, 1.0 - death_t * 0.3))
		m.set_shader_parameter("tell_color", Color(1.0, 0.3, 0.2))
	if death_t >= 3.5 and death_t - dt < 3.5:
		Game.flash(segs[0].global_position, Color(1.0, 0.9, 0.7), 40.0, 1.0)
		Game.ring(segs[0].global_position, 60.0, Color(1.0, 0.7, 0.4), 0.8)
		for d in drones:
			if is_instance_valid(d) and d.is_alive():
				d.take_hit(9999.0, Vector3.ZERO, false)
		if mission != null:
			mission.finish()
