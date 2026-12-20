class_name FoxAceModel
extends FlightModel
## The first designed ace: a black-and-silver fox crossed with a wasp (the user's
## references: black/silver fox, mud-dauber and tarantula hawk wasps, a Gundam with an
## oversized rifle). Our machines do biomimicry.
##
## Fox: a pointed snout, tall ears with silver tips, amber eye slits, a silver chest ruff
## and cheeks, claws, a long brush tail with a silver tip.
## Wasp: a thread-thin waist (mud-dauber), long thin limbs with orange joint bands, two
## pairs of narrow orange wings (tarantula hawk), a stinger at the end of the tail.
## Gundam: an oversized twin-barrel rifle with gold fins and a pink beam line.
##
## It builds the same rig as FlightModel (arms, legs, wings, nozzles), so every attack
## clip and flight pose plays on it. On top of that, it reads its driver's sting_tell()
## (0..1): the tail curls up over its back like a wasp lining up its sting, and the ears
## flatten. That is the lunge tell, along with the eyes flaring.

var mat_silver: StandardMaterial3D
var mat_gold: StandardMaterial3D
var mat_beam: StandardMaterial3D

var ears: Array[Node3D] = []
var tail: Array[Node3D] = []   # root first
var tail_tip: Node3D
var tell := 0.0
var _tail_bob := 0.0

const TAIL_SEG := 0.44
## Half-widths of the brush, root to tip: thin at the root, full, then tapering.
const TAIL_W := [0.18, 0.38, 0.56, 0.64, 0.58, 0.42, 0.2]


func _init() -> void:
	palette = {
		"body": Color(0.065, 0.07, 0.1),      # black, with a blue sheen from the metal
		"dark": Color(0.022, 0.022, 0.03),
		"accent": Color(1.0, 0.42, 0.06),     # tarantula hawk orange
		"glow": Color(1.0, 0.6, 0.1),         # amber eyes
		"flame": Color(1.0, 0.42, 0.7),
	}


func _build() -> void:
	mat_body.metallic = 0.75
	mat_body.roughness = 0.26
	mat_silver = Game.standard_mat(Color(0.8, 0.82, 0.88), 0.85, 0.22)
	mat_silver.emission = Color.WHITE
	mat_gold = Game.standard_mat(Color(0.95, 0.7, 0.22), 0.9, 0.25)
	mat_gold.emission_enabled = true
	mat_gold.emission = Color(0.95, 0.6, 0.15)
	mat_gold.emission_energy_multiplier = 0.15
	mat_beam = Game.glow_mat(Color(1.0, 0.3, 0.72), 4.0)
	mat_accent.emission_energy_multiplier = 0.5
	accent_base = 0.5

	body = _node(self, Vector3.ZERO)
	torso = _node(body, Vector3(0, 0.25, 0))
	var T := torso
	_build_thorax(T)
	_build_head(T)
	_build_wings(T)
	_build_engines(T)
	for side in ["L", "R"]:
		_build_arm(T, side)
		_build_leg(side)
	_build_tail(T)
	_build_rifle()
	for tip in wingtips:
		var c := Contrail.new()
		c.target = tip
		c.color = Color(1.0, 0.55, 0.2)
		add_child(c)
		trails.append(c)
	var tc := Contrail.new()
	tc.target = tail_tip
	tc.color = Color(0.8, 0.85, 1.0)
	add_child(tc)
	trails.append(tc)


# --- body --------------------------------------------------------------------------
func _build_thorax(T: Node3D) -> void:
	# Thorax: a deep, rounded wasp chest.
	_loft(T, _qy(0.42, 0.62, 0.5), _qy(1.08, 1.12, 0.82, Vector3(0, 0, 0.04)), mat_body)
	_loft(T, _qy(1.08, 1.12, 0.82, Vector3(0, 0, 0.04)), _qy(1.3, 0.62, 0.52, Vector3(0, 0, 0.1)), mat_body)
	# The fox's silver chest ruff, pushed forward.
	_loft(T, _qz(-0.36, 0.6, 0.66, Vector3(0, 0.86, 0)), _qz(-0.56, 0.24, 0.3, Vector3(0, 0.66, 0)), mat_silver)
	_loft(T, _qz(-0.3, 0.36, 0.3, Vector3(0, 0.5, 0)), _qz(-0.48, 0.06, 0.06, Vector3(0, 0.3, 0)), mat_silver)
	# Orange chevrons down the flanks.
	for sx in [-1.0, 1.0]:
		_loft(T, _qy(0.6, 0.05, 0.42, Vector3(0.34 * sx, 0, -0.18)), _qy(1.04, 0.05, 0.14, Vector3(0.56 * sx, 0, -0.34)), mat_accent)
	# The thread waist (mud-dauber): long and thin, with an orange band.
	_loft(T, _qy(-0.62, 0.15, 0.15), _qy(0.45, 0.2, 0.2), mat_dark)
	_loft(T, _qy(-0.12, 0.22, 0.22), _qy(0.0, 0.22, 0.22), mat_accent)
	# Pelvis.
	_loft(T, _qy(-1.0, 0.36, 0.32), _qy(-0.6, 0.56, 0.42), mat_body)
	_loft(T, _qy(-0.66, 0.58, 0.44), _qy(-0.6, 0.58, 0.44), mat_accent)
	# Back hump, where the wings and engines mount.
	_loft(T, _qz(0.3, 0.78, 0.6, Vector3(0, 0.88, 0)), _qz(0.62, 0.48, 0.4, Vector3(0, 0.84, 0)), mat_dark)


func _build_head(T: Node3D) -> void:
	var head := _node(T, Vector3(0, 1.5, -0.06))
	# Skull, then a long, pointed snout.
	_loft(head, _qz(0.2, 0.4, 0.36), _qz(-0.14, 0.36, 0.3, Vector3(0, -0.02, 0)), mat_body)
	_loft(head, _qz(-0.14, 0.32, 0.22, Vector3(0, -0.06, 0)), _qz(-0.82, 0.09, 0.07, Vector3(0, -0.13, 0)), mat_body)
	# Silver muzzle underneath, a dark nose.
	_loft(head, _qz(-0.08, 0.32, 0.1, Vector3(0, -0.16, 0)), _qz(-0.74, 0.08, 0.035, Vector3(0, -0.16, 0)), mat_silver)
	_loft(head, _qz(-0.78, 0.1, 0.08, Vector3(0, -0.12, 0)), _qz(-0.88, 0.05, 0.05, Vector3(0, -0.13, 0)), mat_dark)
	for sx in [-1.0, 1.0]:
		# Amber eye slits, angled up and out.
		_loft(head, _qz(-0.1, 0.13, 0.04, Vector3(0.12 * sx, 0.04, 0)), _qz(-0.22, 0.07, 0.025, Vector3(0.1 * sx, 0.01, 0)), mat_glow)
		# Silver cheek ruff, swept back.
		_loft(head, _qz(-0.06, 0.08, 0.16, Vector3(0.2 * sx, -0.1, 0)), _qz(0.3, 0.02, 0.05, Vector3(0.34 * sx, -0.18, 0)), mat_silver)
		# Tall ears with silver tips, on pivots so they can flatten.
		var ear := _node(head, Vector3(0.13 * sx, 0.14, 0.06))
		ear.rotation.z = -0.22 * sx
		_loft(ear, _qy(0.0, 0.17, 0.12), _qy(0.36, 0.08, 0.05, Vector3(0.02 * sx, 0, 0.04)), mat_body)
		_loft(ear, _qy(0.36, 0.08, 0.05, Vector3(0.02 * sx, 0, 0.04)), _qy(0.54, 0.01, 0.01, Vector3(0.03 * sx, 0, 0.07)), mat_silver)
		_loft(ear, _qy(0.04, 0.09, 0.02, Vector3(0, 0, -0.06)), _qy(0.3, 0.03, 0.01, Vector3(0.01 * sx, 0, -0.02)), mat_accent)
		ears.append(ear)


func _build_wings(T: Node3D) -> void:
	# Two pairs of narrow orange blades per side on one pivot (tarantula hawk wings).
	for sx in [-1.0, 1.0]:
		var w := _node(T, Vector3(0.3 * sx, 1.06, 0.4))
		_loft(w, _qx(0.0, 0.85, 0.05, Vector3(0, 0.04, 0.3)), _qx(2.15 * sx, 0.5, 0.02, Vector3(0, 0.46, 1.25)), mat_accent)
		_loft(w, _qx(0.0, 0.08, 0.08, Vector3(0, 0.06, -0.1)), _qx(2.15 * sx, 0.05, 0.04, Vector3(0, 0.48, 1.0)), mat_dark)
		_loft(w, _qx(0.4 * sx, 0.3, 0.06, Vector3(0, 0.12, 0.55)), _qx(1.7 * sx, 0.18, 0.03, Vector3(0, 0.38, 1.15)), mat_dark)
		_loft(w, _qx(0.0, 0.6, 0.05, Vector3(0, -0.18, 0.32)), _qx(1.5 * sx, 0.36, 0.02, Vector3(0, -0.34, 1.12)), mat_accent)
		_loft(w, _qx(0.0, 0.06, 0.07, Vector3(0, -0.16, 0.04)), _qx(1.5 * sx, 0.04, 0.03, Vector3(0, -0.33, 0.92)), mat_dark)
		var tip := _node(w, Vector3(2.15 * sx, 0.47, 1.3))
		var tl := MeshInstance3D.new()
		var tb := BoxMesh.new()
		tb.size = Vector3(0.1, 0.06, 0.2)
		tl.mesh = tb
		tl.material_override = mat_glow
		tip.add_child(tl)
		wings.append(w)
		wingtips.append(tip)


func _build_engines(T: Node3D) -> void:
	for sx in [-1.0, 1.0]:
		_loft(T, _qz(0.36, 0.22, 0.24, Vector3(0.26 * sx, 0.62, 0)), _qz(1.0, 0.26, 0.28, Vector3(0.3 * sx, 0.42, 0)), mat_body)
		_loft(T, _qz(1.0, 0.28, 0.3, Vector3(0.3 * sx, 0.42, 0)), _qz(1.14, 0.22, 0.24, Vector3(0.31 * sx, 0.39, 0)), mat_gold)
		var nozzle := _node(T, Vector3(0.31 * sx, 0.39, 1.16))
		var ring := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.18, 0.18, 0.04)
		ring.mesh = rm
		ring.material_override = mat_beam
		nozzle.add_child(ring)
		var flame := _node(nozzle, Vector3.ZERO)
		var fm := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.12
		cyl.bottom_radius = 0.01
		cyl.height = 1.0
		cyl.radial_segments = 8
		fm.mesh = cyl
		fm.position = Vector3(0, -0.5, 0)
		fm.material_override = mat_flame
		fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.add_child(fm)
		nozzles.append(nozzle)
		flames.append(flame)


func _build_arm(T: Node3D, side: String) -> void:
	var sx := -1.0 if side == "L" else 1.0
	var sh := _node(T, Vector3(0.76 * sx, 1.02, 0.02))
	# A small, sharp pauldron with an orange edge.
	_loft(sh, _qz(-0.26, 0.34, 0.26, Vector3(0.08 * sx, 0.1, 0)), _qz(0.46, 0.12, 0.08, Vector3(0.18 * sx, 0.28, 0)), mat_body)
	_loft(sh, _qz(-0.22, 0.05, 0.06, Vector3(0.24 * sx, 0.16, 0)), _qz(0.48, 0.03, 0.03, Vector3(0.22 * sx, 0.32, 0)), mat_accent)
	# Long, thin upper arm (wasp limb).
	_loft(sh, _qy(-0.06, 0.2, 0.22), _qy(-1.05, 0.13, 0.15), mat_dark)
	_loft(sh, _qy(-0.3, 0.22, 0.24, Vector3(0.02 * sx, 0, 0)), _qy(-0.8, 0.17, 0.19, Vector3(0.02 * sx, 0, 0)), mat_body)
	var elbow := _node(sh, Vector3(0, -1.1, 0))
	_loft(elbow, _qy(0.06, 0.19, 0.19), _qy(-0.06, 0.19, 0.19), mat_accent)   # joint band
	_loft(elbow, _qy(-0.02, 0.22, 0.24), _qy(-0.9, 0.15, 0.17), mat_body)
	# Silver blade fin down the outside of the forearm.
	_loft(elbow, _qy(-0.1, 0.03, 0.1, Vector3(0.13 * sx, 0, 0.1)), _qy(-0.82, 0.02, 0.42, Vector3(0.15 * sx, 0, 0.28)), mat_silver)
	# Hand: three long claws.
	_loft(elbow, _qy(-0.88, 0.2, 0.2), _qy(-1.02, 0.17, 0.17), mat_dark)
	for c in [-1.0, 0.0, 1.0]:
		_loft(elbow, _qy(-1.0, 0.05, 0.05, Vector3(c * 0.06, 0, -0.04)), _qy(-1.4, 0.01, 0.01, Vector3(c * 0.09, 0, -0.14)), mat_silver)
	arm[side] = {"shoulder": sh, "elbow": elbow}


func _build_leg(side: String) -> void:
	var sx := -1.0 if side == "L" else 1.0
	var hip := _node(body, Vector3(0.27 * sx, -0.8, 0.02))
	_loft(hip, _qy(0.06, 0.3, 0.36), _qy(-1.15, 0.17, 0.21), mat_body)
	_loft(hip, _qy(-0.2, 0.05, 0.3, Vector3(0.14 * sx, 0, 0)), _qy(-0.9, 0.04, 0.18, Vector3(0.1 * sx, 0, 0)), mat_accent)
	var knee := _node(hip, Vector3(0, -1.2, 0))
	_loft(knee, _qy(0.07, 0.2, 0.2), _qy(-0.05, 0.2, 0.2), mat_accent)   # joint band
	_loft(knee, _qz(0.04, 0.2, 0.26, Vector3(0, -0.03, 0)), _qz(-0.3, 0.05, 0.06, Vector3(0, 0.08, 0)), mat_silver)
	_loft(knee, _qy(-0.02, 0.2, 0.24), _qy(-1.15, 0.12, 0.16, Vector3(0, 0, 0.05)), mat_dark)
	_loft(knee, _qy(-0.15, 0.22, 0.2, Vector3(0, 0, 0.08)), _qy(-0.9, 0.15, 0.14, Vector3(0, 0, 0.12)), mat_body)
	# A long pointed foot (the wasp's tarsus), with a silver claw.
	_loft(knee, _qz(0.2, 0.14, 0.12, Vector3(0, -1.18, 0.04)), _qz(-0.4, 0.05, 0.05, Vector3(0, -1.26, 0)), mat_body)
	_loft(knee, _qz(-0.4, 0.05, 0.05, Vector3(0, -1.26, 0)), _qz(-0.62, 0.01, 0.01, Vector3(0, -1.3, 0)), mat_silver)
	var cg := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(0.1, 0.36, 0.04)
	cg.mesh = cb
	cg.position = Vector3(0, -0.62, 0.21)
	cg.material_override = mat_glow
	cg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	knee.add_child(cg)
	calf_glows.append(cg)
	leg[side] = {"hip": hip, "knee": knee}


func _build_tail(T: Node3D) -> void:
	# The brush tail, also the wasp's gaster: black segments with orange bands, a silver
	# tip, and a stinger. Each segment pivots on the one before, along +Z (back).
	var parent: Node3D = _node(T, Vector3(0, -0.9, 0.22))
	tail.append(parent)
	for i in TAIL_W.size():
		var w0: float = TAIL_W[i]
		var w1: float = TAIL_W[i + 1] if i + 1 < TAIL_W.size() else 0.05
		var mat := mat_silver if i >= TAIL_W.size() - 2 else mat_body
		_loft(parent, _qz(0.0, w0 * 1.1, w0), _qz(TAIL_SEG, w1 * 1.1, w1), mat)
		if i > 0 and i < TAIL_W.size() - 2:
			_loft(parent, _qz(0.02, w0 * 1.16, w0 * 1.06), _qz(0.08, w0 * 1.16, w0 * 1.06), mat_accent)
		var nxt := _node(parent, Vector3(0, 0, TAIL_SEG))
		tail.append(nxt)
		parent = nxt
	_loft(parent, _qz(0.0, 0.06, 0.06), _qz(0.5, 0.01, 0.01), mat_silver)   # stinger
	tail_tip = _node(parent, Vector3(0, 0, 0.5))


func _build_rifle() -> void:
	# The oversized rifle, held in the left hand, along the forearm and well past the
	# claws: a receiver, a stock under the forearm, twin barrels, gold radiator fins.
	var e: Node3D = arm["L"]["elbow"]
	var o := Vector3(-0.32, 0, 0.0)
	_loft(e, _qy(-0.15, 0.14, 0.26, o + Vector3(0, 0, 0.06)), _qy(-0.65, 0.2, 0.36, o), mat_dark)
	_loft(e, _qy(-0.65, 0.24, 0.42, o), _qy(-1.6, 0.24, 0.44, o + Vector3(0, 0, -0.02)), mat_dark)
	_loft(e, _qy(-0.8, 0.26, 0.06, o + Vector3(0, 0, -0.24)), _qy(-1.5, 0.26, 0.06, o + Vector3(0, 0, -0.25)), mat_gold)
	for bx in [-0.065, 0.065]:
		_loft(e, _qy(-1.6, 0.09, 0.09, o + Vector3(bx, 0, -0.06)), _qy(-3.45, 0.075, 0.075, o + Vector3(bx, 0, -0.06)), mat_body)
	# Pink beam line along the top.
	_loft(e, _qy(-1.6, 0.04, 0.03, o + Vector3(0, 0, -0.15)), _qy(-3.3, 0.03, 0.025, o + Vector3(0, 0, -0.14)), mat_beam)
	# Gold fins: swept plates around the barrels, near the muzzle.
	for k in 4:
		var y := -2.15 - k * 0.3
		_loft(e, _qy(y, 0.62, 0.025, o + Vector3(0, 0, -0.06)), _qy(y - 0.2, 0.36, 0.02, o + Vector3(0, 0, -0.06)), mat_gold)
		_loft(e, _qy(y, 0.025, 0.46, o + Vector3(0, 0, -0.12)), _qy(y - 0.2, 0.02, 0.24, o + Vector3(0, 0, -0.1)), mat_gold)
	_loft(e, _qy(-3.45, 0.26, 0.14, o + Vector3(0, 0, -0.06)), _qy(-3.6, 0.22, 0.12, o + Vector3(0, 0, -0.06)), mat_dark)
	_gun_muzzle = _node(e, o + Vector3(0, -3.65, -0.06))


# --- animation ----------------------------------------------------------------------
func _process(dt: float) -> void:
	super(dt)
	var p: Node3D = driver if driver != null else get_parent() as Node3D
	if p == null or not ("velocity" in p):
		return
	var want := 0.0
	if p.has_method("sting_tell"):
		want = float(p.call("sting_tell"))
	tell = lerpf(tell, want, 1.0 - exp(-(14.0 if want > tell else 5.0) * dt))
	var spd: float = (p.velocity as Vector3).length()
	var fast := clampf(spd / maxf(ref_boost, 1.0), 0.0, 1.0)
	_tail_bob += dt
	# Tail: back and down when hovering, trailing along the legs at speed (the body
	# pitches flat), curled up over the back when lining up the sting.
	var root_x := lerpf(0.95, 1.5, fast)
	root_x = lerpf(root_x, -0.55, tell)
	var k := 1.0 - exp(-10.0 * dt)
	tail[0].rotation.x = lerpf(tail[0].rotation.x, root_x, k)
	var hover := 1.0 - fast
	for i in range(1, tail.size()):
		var seg := tail[i]
		var curl := lerpf(-0.2 * hover - 0.02, -0.46, tell)
		var sway := sin(_tail_bob * 1.4 - i * 0.55) * (0.1 + 0.12 * hover) * (1.0 - tell)
		seg.rotation.x = lerpf(seg.rotation.x, curl, k)
		seg.rotation.y = lerpf(seg.rotation.y, sway, k)
	# Ears: up and alert; flat back while it winds up.
	for i in ears.size():
		var sx := -1.0 if i == 0 else 1.0
		ears[i].rotation.x = lerpf(ears[i].rotation.x, -0.1 + 1.0 * tell + 0.35 * fast, k)
		ears[i].rotation.z = -0.22 * sx - 0.25 * sx * tell
	mat_beam.emission_energy_multiplier = 4.0 + gun_kick * 10.0
