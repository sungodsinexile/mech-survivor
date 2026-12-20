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
## the arm: shoulder -> upper arm -> ELBOW -> forearm -> bucket wheel
const UP_L := 34.0
const FORE_L := 56.0
## the big telegraphed attacks: about a third of your AP if you eat one
const BIG_DMG := 330.0
const RAISE_T := 1.9
const SLAM_T := 0.42
const DOWN_T := 4.0
## each mouth opening it lets you take at most this much of the eye; before the
## last run it seals at EYE_FLOOR (the fight always reaches the storehouse run)
const EYE_PER_OPEN := 0.3
const EYE_FLOOR := 0.45
## it speeds up every time it closes its mouth, and every phase
const CYCLE_SPEEDUP := 6.0

var s_head := 520.0
var stage := 0
var drilling := true
var drill_t := 0.0
var reached_target := false
## the vulnerability cycle: all valves down -> it stops and opens its mouth
var mouth := false
var mouth_t := 0.0
var cycles := 0
var stage_cycles := 0
## which weak points open the mouth this cycle: "valves" or "shoulders"
var wp_set := "valves"
var eye_open_hp := 0.0
var big_cd := 6.0
var big_side := 0
var seg_len: Array[float] = []
var seg_back: Array[float] = []
var sleeves: Array[Node3D] = []
const MOUTH_TIME := 8.0
var speed := SPEED
var carrier_velocity := Vector3.ZERO
var mission: Node
var segs: Array[AnimatableBody3D] = []
var skins: Array[ShaderMaterial] = []
var parts: Array[CutterPart] = []
var stacks := []        # {part, flame, period, offset, venting, warn}
var booms := []         # {pivot, elbow, body, body2, wheel, joint, side, out, alive, cd, state, st_t, pose}
var tentacles := []     # {anchor, nodes (PackedVector3Array), meshes, phase, cd}
var head_disc: Node3D
var eye: CutterPart
var jaws: Array[Node3D] = []
var eye_light: OmniLight3D
var beacon: MeshInstance3D
var eye_rig: Node3D
var jaw_open := 0.0
var chomp_warned := false
var chomp_hit := false
## the eye's z on its rig (minus half the head length): hidden inside the hub, out in front
const EYE_HIDDEN_Z := 2.0
const EYE_OUT_Z := -9.5
const CHOMP_WARN := 1.3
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
		var amp := minf(lerpf(28.0, 70.0, node_blend(s)), CanyonPath.width(s) * 0.5 - R - 22.0)
		return maxf(amp, 0.0) * snake_amp(s) * sin(s / 150.0)
	var a := smoothstep(1440.0, 1515.0, s) * (1.0 - smoothstep(1885.0, 1960.0, s))
	return -63.0 * a


## 0 in the trench, 1 inside a basin, easing across the edges (a hard switch
## here made the spine jump sideways as it entered the second basin).
static func node_blend(s: float) -> float:
	var b := 0.0
	for n in CanyonPath.NODES:
		b = maxf(b, smoothstep(float(n[0]) - 40.0, float(n[0]) + 160.0, s) * (1.0 - smoothstep(float(n[1]) - 160.0, float(n[1]) + 40.0, s)))
	return b


## It snakes: side to side and up and down, straight only where it has to be
## (the tunnel, the bores in the drill walls, the storehouse).
static func snake_amp(s: float) -> float:
	if CanyonPath.DRILL_WALLS.is_empty():
		return 0.0
	var a := 1.0
	for w in CanyonPath.DRILL_WALLS:
		a = minf(a, smoothstep(0.0, 240.0, absf(s - (float(w) + CanyonPath.DRILL_T * 0.5)) - 70.0))
	if CanyonPath.TUNNEL.size() == 2:
		a = minf(a, smoothstep(float(CanyonPath.TUNNEL[1]), float(CanyonPath.TUNNEL[1]) + 250.0, s))
	a = minf(a, 1.0 - smoothstep(CanyonPath.LENGTH - 500.0, CanyonPath.LENGTH - 200.0, s))
	return a


static func v_off(s: float) -> float:
	var amp := lerpf(36.0, 60.0, node_blend(s)) * snake_amp(s)
	return amp * (0.5 - 0.5 * cos(s / 210.0))


## Its spine, in the world.
static func spine(s: float) -> Vector3:
	return CanyonPath.world(s, u_off(s), RIDE_V + v_off(s))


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


func _hull(k: KitMesh, z0: float, z1: float, r0: float, r1: float, n := 16, caps := false) -> void:
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	for i in n:
		var an := TAU * i / n
		a.append(Vector3(cos(an) * r0, sin(an) * r0, z0))
		b.append(Vector3(cos(an) * r1, sin(an) * r1, z1))
	k.prism(a, b, caps, caps)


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
		body.set_meta("cutter_body", true)
		var L := 54.0 if i in [1, 2, 3] else (38.0 if i == 0 else 58.0)
		seg_len.append(L)
		seg_back.append(L * 0.5 + (10.0 if i == 0 else 0.0))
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
			_hull(k["skin"], -hz, hz * 0.2, R, R * 0.75, 16, true)
			_hull(k["skin"], hz * 0.2, hz, R * 0.75, 2.0, 16, true)
			for sd in [-1.0, 1.0]:
				var fin := PackedVector3Array([Vector3(sd * R * 0.6, 0, -hz * 0.4), Vector3(sd * R * 2.1, 0, hz * 0.45), Vector3(sd * R * 0.35, 0, hz * 0.95)])
				var fin2 := PackedVector3Array()
				for v in fin:
					fin2.append(v + Vector3(0, 0.8, 0))
				k["skin"].prism(fin, fin2, true, true)
		elif i == 0:
			# the head's shield runs back to meet the next segment (no daylight)
			_hull(k["skin"], -hz, hz + 10.0, R, R, 16, true)
		else:
			_hull(k["skin"], -hz, hz, R, R, 16, true)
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
	# bellows sleeves (unit length, stretched each frame between segments)
	for i in SEG_N - 1:
		var sl := Node3D.new()
		sl.name = "Sleeve%d" % i
		sl.top_level = true
		add_child(sl)
		var sk := _kits()
		sk["_skin_mat"] = null
		_hull(sk["dark"], -0.5, 0.5, R * 0.9, R * 0.9, 16, false)
		for j in 4:
			var z := -0.4 + j * 0.27
			_hull(sk["steel"], z - 0.06, z + 0.06, R * 0.97, R * 0.97, 16, false)
		_commit(sl, sk)
		sleeves.append(sl)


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
		k["steel"].cbox(piv.position, Vector3(10.0, 10.0, 12.0), 1.8)
		k["dark"].tube(piv.position + Vector3(-5.6, 0, 0), piv.position + Vector3(5.6, 0, 0), 4.4, 12)
		# the upper arm: a heavy box girder with hydraulic rams
		var uk := _kits()
		uk["_skin_mat"] = null
		uk["paint"].cbox(Vector3(0, 0, -UP_L * 0.5), Vector3(9.0, 9.5, UP_L + 3.0), 2.0)
		uk["steel"].cbox(Vector3(0, 5.2, -UP_L * 0.5), Vector3(6.0, 1.6, UP_L * 0.9), 0.5)
		for x in [-5.4, 5.4]:
			uk["steel"].tube(Vector3(x, -3.0, -3.0), Vector3(x, -1.5, -UP_L + 4.0), 1.4, 8)
			uk["strip"].tube(Vector3(x, -2.9, -UP_L * 0.55), Vector3(x, -2.4, -UP_L * 0.45), 1.45, 8)
		uk["dark"].tube(Vector3(-5.6, 0, -UP_L), Vector3(5.6, 0, -UP_L), 4.4, 12)
		_commit(piv, uk)
		# the ELBOW, then the forearm: the old truss boom, ending in the wheel
		var elbow := Node3D.new()
		elbow.position = Vector3(0, 0, -UP_L)
		piv.add_child(elbow)
		var bk := _kits()
		bk["_skin_mat"] = null
		for x in [-3.8, 3.8]:
			for y in [-3.8, 3.8]:
				bk["paint" if y > 0.0 else "steel"].beam(Vector3(x, y, -2.0), Vector3(x * 0.6, y * 0.6, -FORE_L), 1.7)
		bk["steel"].cbox(Vector3(0, 0, -6.0), Vector3(8.5, 8.5, 11.0), 1.6)
		var z := -5.0
		var flip := false
		while z > -FORE_L + 4.0:
			var w := lerpf(3.8, 2.3, -z / FORE_L)
			bk["steel"].beam(Vector3(-w, -w if flip else w, z), Vector3(w, w if flip else -w, z - 6.0), 0.9)
			bk["steel"].beam(Vector3(-w, w, z), Vector3(-w, -w, z), 0.9)
			bk["steel"].beam(Vector3(w, w, z), Vector3(w, -w, z), 0.9)
			flip = not flip
			z -= 6.0
		bk["strip"].beam(Vector3(0, -1.7, -3.0), Vector3(0, -1.1, -FORE_L + 2.0), 0.2)
		_commit(elbow, bk)
		var wheel := Node3D.new()
		wheel.position = Vector3(0, 0, -FORE_L)
		elbow.add_child(wheel)
		var wk := _kits()
		var rim_prev := Vector3.ZERO
		for j in 13:
			var an := TAU * j / 12.0
			var p := Vector3(0, cos(an) * 12.0, sin(an) * 12.0)
			if j > 0:
				wk["steel"].beam(rim_prev, p, 1.5)
				wk["steel"].beam(rim_prev + Vector3(2.4, 0, 0), p + Vector3(2.4, 0, 0), 1.1)
				wk["steel"].beam(rim_prev - Vector3(2.4, 0, 0), p - Vector3(2.4, 0, 0), 1.1)
			rim_prev = p
			if j == 12:
				break
			wk["steel"].beam(Vector3.ZERO, p * 0.95, 1.1)
			# buckets with teeth
			wk["paint"].cbox(p * 1.08, Vector3(5.0, 4.4, 4.0), 0.8, Basis(Vector3.RIGHT, an))
			wk["steel"].cbox(p * 1.25, Vector3(4.2, 1.0, 1.2), 0.25, Basis(Vector3.RIGHT, an))
		wk["steel"].tube(Vector3(-3.0, 0, 0), Vector3(3.0, 0, 0), 4.0, 10)
		_commit(wheel, wk)
		var bodies := []
		for sz in [Vector3(8.0, 8.0, UP_L), Vector3(6.0, 6.0, FORE_L - 6.0)]:
			var bb := AnimatableBody3D.new()
			bb.sync_to_physics = false
			# the arms don't shove you around (a box swung at 100 m/s launched people);
			# they hurt you through the slam's own hit check instead
			bb.collision_layer = 0
			bb.collision_mask = 0
			bb.top_level = true
			var bcs := CollisionShape3D.new()
			var bsh := BoxShape3D.new()
			bsh.size = sz
			bcs.shape = bsh
			bb.add_child(bcs)
			add_child(bb)
			bodies.append(bb)
		# the shoulder hub sticks out the side, clear of the arm's own bulk in every
		# pose (on top of the pivot it sat inside the upper arm: unhittable)
		k["dark"].tube(piv.position + Vector3(sd * 4.0, 0, 0), piv.position + Vector3(sd * 8.5, 0, 0), 3.8, 12)
		var joint := _part(body, "joint", piv.position + Vector3(sd * 10.0, 0.0, 0), 700.0, 4.5)
		booms.append({"pivot": piv, "elbow": elbow, "body": bodies[0], "body2": bodies[1], "wheel": wheel, "joint": joint,
			"side": sd, "out": 0.0, "alive": true, "cd": 0.0, "state": "fold", "st_t": 0.0,
			"pose": Vector3(PI * -sd, 0.1, -0.3), "hit": false})


func _build_siphon(body: Node3D, k: Dictionary) -> void:
	k["steel"].tube(Vector3(0, -R + 1.0, 0), Vector3(0, -R - 2.5, 18.0), 3.2, 10)
	k["paint"].tube(Vector3(0, -R - 2.5, 18.0), Vector3(0, -R - 3.2, 21.0), 4.2, 10)
	siphon = _part(body, "siphon", Vector3(0, -R - 1.5, -5.0), 700.0, 4.2)
	jet = _add_flame(body, Vector3(0, -R - 4.0, 21.0 + 40.0), 80.0, 14.0, Color(0.7, 0.95, 1.0, 0.35))
	jet.rotation = Vector3(-PI * 0.5 + 0.08, 0, 0)


## The head: a TBM cutter disc made of six JAWS (each a spoke and its slice of
## the face and rim). Shut, it's a disc. When the mouth opens the jaws peel back
## like a squid's arms, and the eye pushes forward out of the hub.
func _build_head(body: Node3D, k: Dictionary, hz: float) -> void:
	head_disc = Node3D.new()
	head_disc.position = Vector3(0, 0, -hz - 3.0)
	body.add_child(head_disc)
	var DR := R + 1.2
	for j in 6:
		var a := TAU * j / 6.0
		var dir := Vector3(cos(a), sin(a), 0)
		var hinge := Node3D.new()
		hinge.position = dir * (DR - 1.0)
		head_disc.add_child(hinge)
		jaws.append(hinge)
		var jk := _kits()
		var o := -hinge.position   # build in disc space, offset to the hinge
		# the face wedge
		var face := PackedVector3Array([o + Vector3(0, 0, 1.0)])
		var face2 := PackedVector3Array([o + Vector3(0, 0, 2.6)])
		for q in 5:
			var aq := a - PI / 6.0 + (PI / 3.0) * q / 4.0
			face.append(o + Vector3(cos(aq), sin(aq), 0) * (DR - 0.5) + Vector3(0, 0, 1.0))
			face2.append(o + Vector3(cos(aq), sin(aq), 0) * (DR - 0.5) + Vector3(0, 0, 2.6))
		jk["dark"].prism(face, face2, true, true)
		# the spoke, with cutter discs and scrapers along it
		jk["steel"].cbox(o + dir * (DR * 0.55), Vector3(DR * 0.9, 3.6, 3.4), 0.7, Basis(Vector3.BACK, a))
		for tk in 6:
			var rr := 2.5 + tk * (DR - 3.5) / 5.0
			jk["paint" if tk % 2 == 0 else "steel"].cbox(o + dir * rr + Vector3(0, 0, -2.2), Vector3(1.6, 1.6, 1.8), 0.4, Basis(Vector3.BACK, a))
		var ab := a + PI / 6.0
		for tk in 3:
			var rr := 7.0 + tk * 3.0
			jk["steel"].cbox(o + Vector3(cos(ab), sin(ab), 0) * rr + Vector3(0, 0, -0.2), Vector3(2.4, 0.9, 1.4), 0.25, Basis(Vector3.BACK, ab + PI * 0.5))
		# the jaw's slice of the rim, with its teeth (a hooked tooth at the tip, like a sucker ring)
		for q in 6:
			var a0 := a - PI / 6.0 + (PI / 3.0) * q / 6.0
			var a1 := a - PI / 6.0 + (PI / 3.0) * (q + 1) / 6.0
			jk["steel"].beam(o + Vector3(cos(a0) * DR, sin(a0) * DR, -0.5), o + Vector3(cos(a1) * DR, sin(a1) * DR, -0.5), 2.0)
			if q % 2 == 0:
				jk["paint"].cbox(o + Vector3(cos(a0), sin(a0), 0) * DR + Vector3(0, 0, -1.8), Vector3(1.4, 1.4, 1.6), 0.3, Basis(Vector3.BACK, a0))
		jk["paint"].cbox(o + Vector3(0, 0, -2.8), Vector3(2.2, 2.2, 2.6), 0.5)   # the tooth at the hub
		_commit(hinge, jk)
	# the eye, on a rig that slides forward out of the hub when the mouth opens
	eye_rig = Node3D.new()
	eye_rig.position = Vector3(0, 0, EYE_HIDDEN_Z - hz)
	body.add_child(eye_rig)
	eye = _part(eye_rig, "eye", Vector3.ZERO, 1400.0, 5.5)
	var ek := _kits()
	ek["strip"].tube(Vector3(0, 0, 1.7), Vector3(0, 0, 1.1), 6.4, 16)   # iridescent socket ring
	ek["dark"].cbox(Vector3(0, 0, -3.9), Vector3(5.8, 1.6, 0.6), 0.5)  # the W pupil band
	ek["dark"].tube(Vector3(0, 0, 2.0), Vector3(0, 0, 9.0), 6.8, 14)   # the stalk it rides out on
	_commit(eye_rig, ek)
	# while the mouth is open: the eye lights the canyon, and a beacon stands over
	# the head you can see from anywhere (where to go, right now)
	eye_light = OmniLight3D.new()
	eye_light.light_color = Color(1.0, 0.45, 0.7)
	eye_light.omni_range = 70.0
	eye_light.light_energy = 0.0
	eye_light.position = Vector3(0, 0, -6.0)
	eye_rig.add_child(eye_light)
	beacon = MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.6
	bm.bottom_radius = 3.5
	bm.height = 260.0
	bm.radial_segments = 12
	bm.cap_top = false
	bm.cap_bottom = false
	beacon.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bmat.albedo_color = Color(1.0, 0.45, 0.75, 0.55)
	beacon.material_override = bmat
	beacon.set_meta("no_style", true)
	beacon.top_level = true
	beacon.visible = false
	add_child(beacon)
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
	# follow the spine's real 3D tangent, so it banks and pitches through its curves
	var o := spine(s)
	var fw := (spine(s + 4.0) - spine(s - 4.0)).normalized()
	var z := -fw
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x)
	return Transform3D(Basis(x, y, z), o)


func _place(dt: float) -> void:
	for i in SEG_N:
		var xf := _frame(s_head - i * SEG_GAP)
		if i == 0 and dt > 0.0:
			carrier_velocity = (xf.origin - _prev_head) / dt
			_prev_head = xf.origin
		elif i == 0:
			_prev_head = xf.origin
		segs[i].global_transform = xf
	# bellows sleeves close the gaps between segments, however it bends
	for i in sleeves.size():
		var a := segs[i].global_transform * Vector3(0, 0, seg_back[i] - 2.0)
		var b := segs[i + 1].global_transform * Vector3(0, 0, -seg_len[i + 1] * 0.5 + 2.0)
		var mid := (a + b) * 0.5
		var d := maxf(a.distance_to(b), 0.5)
		var sl := sleeves[i]
		var up := segs[i].global_basis.y
		sl.global_transform = Transform3D(Basis.looking_at(b - a, up), mid).scaled_local(Vector3(1, 1, d))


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
	_big(dt, p)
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
	var target: float = CHASE_SPEED[mini(stage, CHASE_SPEED.size() - 1)] + CYCLE_SPEEDUP * mini(stage_cycles, 4)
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
			stage_cycles += 1
			_next_set()
		return
	for p in set_parts():
		if p.is_alive():
			return
	mouth = true
	mouth_t = MOUTH_TIME
	eye_open_hp = eye.hp
	Game.say("THE MOUTH IS OPEN — GET IN FRONT OF IT", Color(1.0, 0.9, 0.5))
	Sfx.play("mouth_open", segs[0].global_position, 0.0, 900.0)
	# make the moment land: a beat of slow-mo, a flash you see from anywhere
	Game.hitstop(0.22, 0.2)
	Game.flash(head_disc.global_position, Color(1.0, 0.5, 0.75), R * 3.0, 0.6)
	Game.shake_at(head_disc.global_position, 0.5, 400.0)


## The weak points that open the mouth this cycle.
func set_parts() -> Array[CutterPart]:
	var out: Array[CutterPart] = []
	if wp_set == "shoulders":
		for b in booms:
			out.append(b["joint"])
	else:
		for st in stacks:
			out.append(st["part"])
	return out


## Alternate: four valves, then the two shoulders (which only open after a slam).
func _next_set() -> void:
	wp_set = "shoulders" if wp_set == "valves" else "valves"
	if wp_set == "shoulders":
		for b in booms:
			(b["joint"] as CutterPart).revive()
			b["alive"] = true
		big_cd = minf(big_cd, 2.5)
		Game.say("IT'S CLOSING — NOW THE SHOULDERS (bait the slam)", Color(1.0, 0.7, 0.4))
	else:
		for st in stacks:
			(st["part"] as CutterPart).revive()
		Game.say("IT'S CLOSING — NEW VALVES", Color(1.0, 0.7, 0.4))


## How much more the eye can take this opening.
func eye_budget() -> float:
	var floor_hp := EYE_FLOOR * eye.max_hp if stage < 3 else 0.0
	var open_floor := eye_open_hp - EYE_PER_OPEN * eye.max_hp
	return eye.hp - maxf(floor_hp, open_floor)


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
	if stage + 1 >= 3 and mission != null and mission.has_method("_start_gauntlet") and not mission.gauntlet_on:
		mission._start_gauntlet.call_deferred()
	Sfx.play("breakthrough", segs[0].global_position + segs[0].global_basis.z * -30.0, 0.0, 1200.0)
	stage_cycles = 0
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
## The arms. Folded along its back while it runs; out and sweeping in the basins
## and while it drills; and, one at a time, THE SLAM: the arm rears up and cocks
## its wheel (a long, loud tell), whips over the top across its back, and lies
## there grinding — its shoulder open — before it hauls itself back.
## pose = (shoulder yaw, shoulder pitch, elbow bend)
func _pose_fold(sd: float) -> Vector3:
	return Vector3(PI * -sd, 0.1, -0.3)   # (±PI: both point back, each swings out its own side)
## (worked out in the arm's plane: shoulder 15 m out, 13 up; reared, the wheel is
## ~67 m out and ~89 m up; down, it lies ~20 m past the spine, just on the hull)
func _pose_raise(b: Dictionary) -> Vector3:
	return Vector3(float(b.get("yaw", PI * 0.5 * -float(b["side"]))), 1.45, -0.6)
func _pose_down(b: Dictionary) -> Vector3:
	return Vector3(float(b.get("yaw", PI * 0.5 * -float(b["side"]))), 1.0, 2.43)


## It aims the slam at you: swing the arm's plane so the wheel lands where you are.
func _aim_yaw(b: Dictionary, p: FlightMech) -> float:
	var sd: float = b["side"]
	var side_yaw := PI * 0.5 * -sd
	if p == null:
		return side_yaw
	var piv: Node3D = b["pivot"]
	var rel := segs[2].global_transform.affine_inverse() * p.aim_center() - piv.position
	rel.y = 0.0
	if rel.length() < 1.0:
		return side_yaw
	var out := -rel.normalized()
	var yaw := atan2(-out.x, -out.z)
	return side_yaw + clampf(wrapf(yaw - side_yaw, -PI, PI), -0.85, 0.85)


func _arm_wheel_local(b: Dictionary, pose: Vector3) -> Vector3:
	var piv: Node3D = b["pivot"]
	var bs := Basis(Vector3.UP, pose.x) * Basis(Vector3.RIGHT, pose.y)
	return piv.position + bs * (Vector3(0, 0, -UP_L) + Basis(Vector3.RIGHT, pose.z) * Vector3(0, 0, -FORE_L))


func slam_available() -> bool:
	return not drilling and not mouth and not dead and stage in [1, 3]


func _booms(dt: float, p: FlightMech) -> void:
	var s_arms := s_head - 2.0 * SEG_GAP
	var deploy := drilling
	for n in CanyonPath.NODES:
		if s_arms > n[0] + 30.0 and s_arms < n[1] - 30.0:
			deploy = true
	var seg2 := segs[2].global_transform
	for b in booms:
		var sd: float = b["side"]
		b["st_t"] = float(b["st_t"]) + dt
		var stt: float = b["st_t"]
		var target := _pose_fold(sd)
		var rate := 1.6
		match String(b["state"]):
			"fold", "out":
				b["state"] = "out" if (deploy and b["alive"]) else "fold"
				b["out"] = move_toward(b["out"], 1.0 if b["state"] == "out" else 0.0, dt * 0.6)
				var o: float = smoothstep(0.0, 1.0, b["out"])
				var sweep := sin(t * 0.9 + (0.0 if sd < 0.0 else 1.6))
				var out_pose := Vector3(PI * 0.5 * -sd + 0.35 * sweep * -sd, -0.15 + 0.45 * sin(t * 0.7 + sd), 0.35 * sin(t * 0.8 + sd))
				target = _pose_fold(sd).lerp(out_pose, o)
				rate = 40.0   # (o already eases it)
				if not b["alive"]:
					target = Vector3(PI * 0.5 * -sd, -1.0, 0.6)   # hanging dead
					rate = 1.0
			"raise":
				# rear up and cock it: slow, loud, unmistakable
				if stt < RAISE_T - 0.45:
					b["yaw"] = lerp_angle(float(b["yaw"]), _aim_yaw(b, p), clampf(dt * 3.0, 0.0, 1.0))   # tracks you, then commits
				target = _pose_raise(b)
				rate = 2.2
				var land := seg2 * _arm_wheel_local(b, _pose_down(b))
				if fmod(stt, 0.3) < dt:
					Game.ring(land, 22.0 - 10.0 * stt / RAISE_T, Color(1.0, 0.25, 0.2), 0.3)
				if rng.randf() < dt * 20.0:
					Game.flash((b["wheel"] as Node3D).global_position, Color(1.0, 0.3, 0.2), 6.0, 0.15)
				if stt >= RAISE_T:
					b["state"] = "slam"
					b["st_t"] = 0.0
			"slam":
				target = _pose_down(b)
				rate = 7.5
				_slam_hits(b, p)
				if stt >= SLAM_T:
					b["state"] = "down"
					Sfx.play("slam_impact", (b["wheel"] as Node3D).global_position, 0.0, 700.0)
					b["st_t"] = 0.0
					var wp := (b["wheel"] as Node3D).global_position
					Game.shake_at(wp, 1.0, 260.0)
					Game.ring(wp, 30.0, Color(1.0, 0.7, 0.4), 0.6)
					Game.flash(wp, Color(1.0, 0.75, 0.4), 18.0, 0.4)
			"down":
				# lying across its back, grinding: the shoulder is OPEN
				target = _pose_down(b) + Vector3(0, 0.05 * sin(t * 9.0), 0)
				rate = 4.0
				if rng.randf() < dt * 16.0:
					Game.flash((b["wheel"] as Node3D).global_position + Vector3(rng.randf_range(-5, 5), -3, rng.randf_range(-5, 5)), Color(1.0, 0.75, 0.4), 3.5, 0.25)
				if stt >= DOWN_T or not b["alive"]:
					b["state"] = "back"
					b["st_t"] = 0.0
			"back":
				target = _pose_fold(sd)
				rate = 1.3
				if stt > 1.6:
					b["state"] = "fold"
		var pose: Vector3 = b["pose"]
		pose = pose.lerp(target, clampf(rate * dt, 0.0, 1.0)) if rate < 30.0 else target
		if not b["alive"] and String(b["state"]) in ["fold", "out"]:
			pose = (b["pose"] as Vector3).lerp(target, clampf(dt, 0.0, 1.0))
		b["pose"] = pose
		var piv: Node3D = b["pivot"]
		piv.basis = Basis(Vector3.UP, pose.x) * Basis(Vector3.RIGHT, pose.y)
		(b["elbow"] as Node3D).basis = Basis(Vector3.RIGHT, pose.z)
		(b["body"] as AnimatableBody3D).global_transform = piv.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0, -UP_L * 0.5))
		(b["body2"] as AnimatableBody3D).global_transform = (b["elbow"] as Node3D).global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0, -(FORE_L * 0.5 + 2.0)))
		b["cd"] = maxf(0.0, b["cd"] - dt)
		var wheel_pos: Vector3 = (b["wheel"] as Node3D).global_position
		if b["alive"] and b["state"] == "out" and float(b["out"]) > 0.3:
			if wheel_pos.y < 7.0 and rng.randf() < dt * 14.0:
				Game.flash(wheel_pos + Vector3(rng.randf_range(-4, 4), -2, rng.randf_range(-4, 4)), Color(1.0, 0.75, 0.4), 3.0, 0.25)
			if p != null and b["cd"] <= 0.0 and p.aim_center().distance_to(wheel_pos) < 12.5:
				b["cd"] = 1.0
				stats["boom_hits"] += 1
				p.take_damage(80.0, wheel_pos)
				Game.style_event.emit("THE WHEEL", 0.0)


## The slam connects along the whole forearm, and hardest at the wheel.
func _start_slam(p: FlightMech) -> bool:
	for k in 2:
		var j := (big_side + k) % 2
		if booms[j]["alive"]:
			big_side = j + 1
			var bb: Dictionary = booms[j]
			bb["state"] = "raise"
			bb["st_t"] = 0.0
			bb["hit"] = false
			bb["yaw"] = _aim_yaw(bb, p)
			Game.say("⚠ THE ARM IS UP — GET CLEAR OF ITS BACK", Color(1.0, 0.35, 0.25))
			Sfx.play("slam_warning")   # flat, not positional: you must always hear this one
			return true
	return false


func _arm_busy() -> bool:
	for b in booms:
		if b["state"] in ["raise", "slam", "down"]:
			return true
	return false


# --- the big attacks ----------------------------------------------------------
## One big, telegraphed attack at a time (the token), about a third of your AP
## each, never during the mouth or while it drills. Every one opens with the same
## warning sound and a long tell you can read:
##   SLAM   an arm rears up and whips over its back (opens the shoulder)
##   BURST  the flare stacks build and erupt: columns of fire above the deck
##   BLAST  the siphon swings round, paints you with a line, and fires along it
const BURST_TELL := 1.8
const BURST_ON := 1.1
const BURST_R := 17.0
const BLAST_TELL := 1.7
const BLAST_LOCK := 0.45
const BLAST_ON := 0.7
const BLAST_LEN := 280.0
var big_name := ""
var big_t := 0.0
var big_last := ""
var big_hit := false
var blast_dir := Vector3.FORWARD


func big_active() -> bool:
	return big_name != "" or _arm_busy()


func _big(dt: float, p: FlightMech) -> void:
	big_cd -= dt
	if big_name == "" and not _arm_busy() and big_cd <= 0.0 and slam_available() and p != null \
			and p.aim_center().distance_to(segs[2].global_position) < 170.0:
		var opts: Array[String] = []
		for b in booms:
			if b["alive"]:
				opts.append("slam")
				break
		if wp_set == "shoulders" and not opts.is_empty():
			opts.append("slam")   # the shoulders need slams: weight them
			opts.append("slam")
		for st in stacks:
			if (st["part"] as CutterPart).is_alive():
				opts.append("burst")
				break
		if stage >= 1 and siphon.is_alive():
			opts.append("blast")
		if opts.size() > 1:
			opts = opts.filter(func(o): return o != big_last) if opts.any(func(o): return o != big_last) else opts
		if not opts.is_empty():
			var pick: String = opts[rng.randi() % opts.size()]
			big_last = pick
			match pick:
				"slam":
					_start_slam(p)
				"burst":
					big_name = "burst"
					big_t = 0.0
					big_hit = false
					Game.say("⚠ THE STACKS ARE BUILDING — GET OFF ITS BACK", Color(1.0, 0.35, 0.25))
					Sfx.play("slam_warning")
				"blast":
					big_name = "blast"
					big_t = 0.0
					big_hit = false
					blast_dir = (p.aim_center() - _nozzle()).normalized()
					Game.say("⚠ THE SIPHON IS ON YOU — MOVE OFF THE LINE", Color(1.0, 0.35, 0.25))
					Sfx.play("slam_warning")
		big_cd = (4.5 if wp_set == "shoulders" else 7.5) + rng.randf() * 2.5
	if big_name == "":
		return
	big_t += dt
	if mouth or drilling or dead:
		big_name = ""
		return
	match big_name:
		"burst":
			_burst(dt, p)
		"blast":
			_blast(dt, p)


func burst_erupting() -> bool:
	return big_name == "burst" and big_t >= BURST_TELL


func _burst(dt: float, p: FlightMech) -> void:
	var live: Array[Vector3] = []
	for st in stacks:
		if (st["part"] as CutterPart).is_alive():
			live.append((st["part"] as Node3D).global_position)
	if big_t < BURST_TELL:
		# rings climb the columns where the fire will be
		if fmod(big_t, 0.3) < dt:
			var h := 12.0 + 40.0 * big_t / BURST_TELL
			for lp in live:
				Game.ring(lp + Vector3.UP * h, BURST_R * (0.6 + 0.4 * big_t / BURST_TELL), Color(1.0, 0.3, 0.15), 0.3)
		return
	if big_t - dt < BURST_TELL:
		Game.shake_at(segs[2].global_position, 0.7, 260.0)
		for lp in live:
			Game.flash(lp + Vector3.UP * 20.0, Color(1.0, 0.6, 0.25), BURST_R * 1.5, 0.5)
		Sfx.play("flare_blast", segs[2].global_position)
	if p != null and not big_hit:
		for lp in live:
			var rel := p.aim_center() - lp
			if rel.y > -6.0 and rel.y < 75.0 and Vector2(rel.x, rel.z).length() < BURST_R:
				big_hit = true
				stats["burst_hits"] = int(stats.get("burst_hits", 0)) + 1
				p.take_damage(BIG_DMG, lp, 40.0)
				p.velocity += Vector3.UP * 30.0
				Game.style_event.emit("BURNED", 0.0)
				break
	if big_t >= BURST_TELL + BURST_ON:
		big_name = ""


func _nozzle() -> Vector3:
	return segs[3].global_transform * Vector3(0, -R - 3.5, 21.0)


func _blast(dt: float, p: FlightMech) -> void:
	var from := _nozzle()
	if big_t < BLAST_TELL:
		# it tracks you, then commits BLAST_LOCK s before it fires
		if p != null and big_t < BLAST_TELL - BLAST_LOCK:
			var want := (p.aim_center() + p.velocity * 0.15 - from).normalized()
			blast_dir = blast_dir.slerp(want, clampf(dt * 4.0, 0.0, 1.0)).normalized()
		var locked := big_t >= BLAST_TELL - BLAST_LOCK
		Game.beam(from, from + blast_dir * BLAST_LEN, Color(1.0, 0.15, 0.1, 0.95 if locked else 0.6), 1.8 if locked else 0.8, dt * 1.5)
		if fmod(big_t, 0.15) < dt:
			Game.flash(from, Color(1.0, 0.3, 0.2), 4.0 + 4.0 * big_t / BLAST_TELL, 0.15)
		return
	if big_t - dt < BLAST_TELL:
		Sfx.play("blast", from)
		Game.flash(from, Color(0.7, 0.9, 1.0), 10.0, 0.3)
	Game.beam(from, from + blast_dir * BLAST_LEN, Color(0.75, 0.9, 1.0, 0.95), 7.0, dt * 1.5)
	if p != null and not big_hit:
		var rel := p.aim_center() - from
		var along := rel.dot(blast_dir)
		var lat := (rel - blast_dir * along).length()
		if along > 0.0 and along < BLAST_LEN and lat < 8.0:
			big_hit = true
			stats["blast_hits"] = int(stats.get("blast_hits", 0)) + 1
			p.take_damage(BIG_DMG, from, 45.0)
			p.velocity += blast_dir * 60.0
			Game.style_event.emit("BLASTED", 0.0)
	if big_t >= BLAST_TELL + BLAST_ON:
		big_name = ""


func _slam_hits(b: Dictionary, p: FlightMech) -> void:
	if p == null or b["hit"]:
		return
	var el: Node3D = b["elbow"]
	var pc := p.aim_center()
	var hit := pc.distance_to((b["wheel"] as Node3D).global_position) < 15.0
	for k in 6:
		if hit:
			break
		var q := el.global_transform * Vector3(0, 0, -FORE_L * (k + 0.5) / 6.0)
		hit = pc.distance_to(q) < 7.5
	if hit:
		b["hit"] = true
		stats["slam_hits"] = int(stats.get("slam_hits", 0)) + 1
		p.take_damage(BIG_DMG, (b["wheel"] as Node3D).global_position, 45.0)
		Game.hitstop(0.12, 0.05)
		Game.style_event.emit("SLAMMED", 0.0)


func _stacks(dt: float, p: FlightMech) -> void:
	for st in stacks:
		var part: CutterPart = st["part"]
		var ph := fposmod(t + float(st["offset"]), float(st["period"]))
		var alive := part.is_alive()
		var was_venting: bool = st.get("venting", false)
		st["venting"] = alive and ph > float(st["period"]) - 1.6
		if st["venting"] and not was_venting:
			Sfx.play("flare_dump", part.global_position)
		st["warn"] = alive and ph > float(st["period"]) - 2.4 and not st["venting"]
		var fl: MeshInstance3D = st["flame"]
		var erupt := alive and burst_erupting()
		var building := alive and big_name == "burst" and not erupt
		fl.visible = st["venting"] or erupt or building
		if erupt:
			fl.scale = Vector3(4.2 + 0.4 * sin(t * 40.0), 3.6 + 0.3 * sin(t * 23.0), 4.2 + 0.4 * cos(t * 37.0))
		elif building:
			var g := 0.3 + 0.5 * big_t / BURST_TELL
			fl.scale = Vector3(g + 0.1 * sin(t * 60.0), g, g + 0.1 * cos(t * 55.0))
		elif fl.visible:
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
	var active := stage >= 1 and siphon.is_alive() and big_name != "blast"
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
	if p == null or mouth or big_name != "":   # (quiet during a big attack, so its tell reads)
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
	_jaws(dt, p)
	# the teeth: don't hang in front of a spinning disc
	if p != null and spin > 0.3 and head_cd <= 0.0:
		var rel := segs[0].global_transform.affine_inverse() * p.aim_center()
		if rel.z < -18.0 and rel.z > -32.0 and Vector2(rel.x, rel.y).length() < R + 2.0:
			head_cd = 0.8
			stats["head_hits"] += 1
			p.take_damage(70.0, head_disc.global_position)
			p.velocity = carrier_velocity - segs[0].global_basis.z * 18.0   # shoved off the teeth, not flung


## The jaws peel open over 0.8 s and the eye rides out. CHOMP_WARN seconds before
## the mouth shuts they shudder, everything goes red and it says so; then they
## SNAP. Anyone still inside the mouth eats a big hit.
func _jaws(dt: float, p: FlightMech) -> void:
	var target := 0.0
	var rate := 2.0
	if mouth:
		target = 1.0
		if mouth_t < CHOMP_WARN:
			if not chomp_warned:
				chomp_warned = true
				chomp_hit = false
				Game.say("⚠ IT'S CLOSING — GET OUT OF ITS MOUTH", Color(1.0, 0.35, 0.25))
				Sfx.play("slam_warning")
			target = 0.82 + 0.08 * sin(t * 40.0)   # the shudder
			rate = 6.0
			if fmod(mouth_t, 0.25) < dt:
				Game.ring(head_disc.global_position - segs[0].global_basis.z * 8.0, R + 6.0, Color(1.0, 0.2, 0.15), 0.25, segs[0].global_basis.z)
	else:
		if chomp_warned:
			# the snap
			chomp_warned = false
			rate = 14.0
			Game.flash(head_disc.global_position - segs[0].global_basis.z * 6.0, Color(1.0, 0.6, 0.4), R * 1.4, 0.3)
			Game.shake_at(head_disc.global_position, 0.8, 200.0)
			Sfx.play("chomp", head_disc.global_position)
			if p != null and not chomp_hit:
				var rel := segs[0].global_transform.affine_inverse() * p.aim_center()
				if rel.z < -14.0 and rel.z > -52.0 and Vector2(rel.x, rel.y).length() < R + 7.0:
					chomp_hit = true
					stats["chomp_hits"] = int(stats.get("chomp_hits", 0)) + 1
					p.take_damage(BIG_DMG, head_disc.global_position, 45.0)
					p.velocity = c_away(p) * 55.0 + carrier_velocity
					Game.style_event.emit("CHOMPED", 0.0)
		rate = maxf(rate, 14.0) if jaw_open > 0.3 else 2.0
	jaw_open = move_toward(jaw_open, target, dt * rate)
	var o := smoothstep(0.0, 1.0, jaw_open)
	for j in jaws.size():
		var a := TAU * j / 6.0
		var tng := Vector3(-sin(a), cos(a), 0)
		jaws[j].basis = Basis(tng, -1.75 * o)
	if eye_rig != null:
		var hz := seg_len[0] * 0.5
		eye_rig.position.z = lerpf(EYE_HIDDEN_Z, EYE_OUT_Z, o) - hz
	if eye_light != null:
		var pulse := 0.5 + 0.5 * sin(t * (16.0 if mouth and mouth_t < CHOMP_WARN else 6.0))
		eye_light.light_energy = (4.0 + 6.0 * pulse) * o
		eye_light.light_color = Color(1.0, 0.2, 0.15) if mouth and mouth_t < CHOMP_WARN else Color(1.0, 0.45, 0.7)
	if beacon != null:
		beacon.visible = mouth and o > 0.2
		if beacon.visible:
			beacon.global_position = head_disc.global_position + Vector3.UP * 140.0
			(beacon.material_override as StandardMaterial3D).albedo_color = (Color(1.0, 0.2, 0.15, 0.6) if mouth_t < CHOMP_WARN else Color(1.0, 0.45, 0.75, 0.35 + 0.25 * sin(t * 6.0)))


func c_away(p: FlightMech) -> Vector3:
	var d := p.aim_center() - head_disc.global_position
	d -= segs[0].global_basis.z * d.dot(segs[0].global_basis.z) * 0.5
	return (d.normalized() - segs[0].global_basis.z).normalized()


func _drones(dt: float) -> void:
	if drilling:
		return   # (while it drills, the mission's waves guard it)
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
	var big := big_name != ""
	for b in booms:
		if b["state"] in ["raise", "slam"]:
			big = true
	if flak_shots > 0:
		warn = true
	for tc in tentacles:
		if float(tc.get("strike", -3.0)) > 0.0:
			warn = true
	if warn:
		col = Color(1.0, 0.25, 0.2)
		amt = 1.0
		spd = -30.0
	if big:
		# the big one: the whole body floods red and the pattern races to the arm
		col = Color(1.0, 0.1, 0.05)
		amt = 2.2
		spd = -90.0
	if mouth:
		col = Color(1.0, 1.0, 1.0)
		amt = 1.4
		spd = 70.0
		if mouth_t < CHOMP_WARN:
			col = Color(1.0, 0.1, 0.05)   # the chomp
			amt = 2.4
			spd = 120.0
	for m in skins:
		m.set_shader_parameter("tell_color", col)
		m.set_shader_parameter("tell_amount", amt)
		m.set_shader_parameter("wave_speed", spd)


# --- weak points -----------------------------------------------------------------
## Every collision body of the machine (rays that ask "is the hull in the way?").
func body_rids() -> Array[RID]:
	var ex: Array[RID] = []
	for sg in segs:
		ex.append(sg.get_rid())
	for b in booms:
		ex.append((b["body"] as AnimatableBody3D).get_rid())
	return ex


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
					return b["state"] == "down"
		"siphon":
			var pl := Game.player() as FlightMech
			return stage >= 1 and pl != null and pl.aim_center().y < p.global_position.y - 1.0
		"eye":
			return eye_open
	return false


func part_hint(p: CutterPart) -> String:
	if drilling:
		return "SHUT WHILE IT DRILLS — clear the enemies"
	if p.part_kind == "eye" and eye_open and eye_budget() <= 0.0:
		return "SEALED — it won't open any further here"
	if part_open(p):
		return "OPEN — HIT IT"
	match p.part_kind:
		"stack":
			return "VENTING (wait for the flame)"
		"joint":
			return "SHUT (opens when the arm has slammed down)"
		"siphon":
			return "get UNDER it" if stage >= 1 else "SHUT (opens once it's moving)"
		"eye":
			return "SHUT (take out the %s: it opens its mouth)" % ("valves" if wp_set == "valves" else "shoulders")
	return ""


func part_mult(_p: CutterPart) -> float:
	return 1.0


## No single hit takes more than this share of a weak point: a valve needs ~5
## clean hits, the eye ~16, so one mouth opening can't end the fight.
const HIT_CAP := {"stack": 0.2, "joint": 0.34, "siphon": 0.15, "eye": 0.065}
func hit_cap(p: CutterPart) -> float:
	return p.max_hp * float(HIT_CAP.get(p.part_kind, 0.2))


func on_part_destroyed(p: CutterPart) -> void:
	Game.hitstop(0.1, 0.05)
	Sfx.play("weak_destroyed", p.global_position, 0.0, 600.0)
	match p.part_kind:
		"stack":
			Game.say("VALVE DESTROYED", Color(1.0, 0.85, 0.3))
		"joint":
			for b in booms:
				if b["joint"] == p:
					b["alive"] = false
					(b["body"] as AnimatableBody3D).collision_layer = 0
					(b["body2"] as AnimatableBody3D).collision_layer = 0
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
	var sub := ("VALVES %d/4 (all four down: it opens)" % alive["stack"] if wp_set == "valves" else "SHOULDERS %d/2 (bait the slam, hit the shoulder)" % alive["joint"])
	if drilling and mission != null and mission.has_method("drill_status"):
		sub = mission.drill_status()
	var start_s: float = CanyonPath.DRILL_WALLS[0] if CanyonPath.DRILL_WALLS.size() > 0 else 0.0
	var info := {"name": boss_name(), "status": st, "frac": integrity(),
		"progress": clampf((s_head - start_s) / maxf(fail_s() - start_s, 1.0), 0.0, 1.0),
		"sub": sub + "   EYE %d%%" % (roundi(100.0 * eye.hp / eye.max_hp) if is_instance_valid(eye) else 0)}
	if mouth and is_instance_valid(eye):
		var chomp := mouth_t < CHOMP_WARN
		info["vuln"] = {"text": "GET OUT — IT'S BITING" if chomp else ("THE EYE IS EXPOSED — HIT IT" if eye_budget() > 0.0 else "SEALED — GET CLEAR"),
			"frac": mouth_t / MOUTH_TIME, "pos": eye.aim_center(), "warn": chomp, "label": "EYE"}
	return info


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
