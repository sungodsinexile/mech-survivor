class_name RacerModel
extends Node3D
## The skating mech. A boxy humanoid (the grunt frame from Tempo's MobFrame, in the
## spirit of the first prototype's mech) that skates on heel boosters, Armored Core
## ground-boost style: crouched, leaning into the push, heels sparking.
## LIGHT: slim, white and teal, tall antenna fins. HEAVY: broad, gunmetal and orange,
## big shoulder blocks and thick legs.
## Faces -Z. The RacerMech sets this node's global basis each frame (heading, floor
## normal, lean); the model animates its own joints from the mech's state.

var mech: Node3D
var frame_id := "light"
var ghost := false

var mat_shell: StandardMaterial3D
var mat_dark: StandardMaterial3D
var mat_trim: StandardMaterial3D
var mat_glow: StandardMaterial3D
var mat_flame: StandardMaterial3D
var bulk := 1.0

var hips: Node3D
var torso: Node3D
var head: Node3D
var arm := {}
var leg := {}
var heel_glows: Array[MeshInstance3D] = []
var back_flames: Array[MeshInstance3D] = []
var heel_flames: Array[MeshInstance3D] = []
var spin := 0.0
var _bob := 0.0
var _spark_t := 0.0

## name -> {pitch, sR, eR, sL, eL, hR, kR, hL, kL}
const POSES := {
	# Crouched skate: lean in, arms back for balance, one leg pushing.
	"skate": {"pitch": 0.55, "sR": Vector3(-0.5, 0, 0.35), "eR": 0.5, "sL": Vector3(-0.45, 0, -0.35), "eL": 0.55,
		"hR": Vector3(0.9, 0, 0.08), "kR": -1.25, "hL": Vector3(0.35, 0, -0.08), "kL": -0.8},
	"coast": {"pitch": 0.3, "sR": Vector3(-0.15, 0, 0.25), "eR": 0.6, "sL": Vector3(-0.15, 0, -0.25), "eL": 0.6,
		"hR": Vector3(0.55, 0, 0.08), "kR": -0.9, "hL": Vector3(0.55, 0, -0.08), "kL": -0.9},
	"brake": {"pitch": -0.1, "sR": Vector3(0.4, 0, 0.7), "eR": 0.9, "sL": Vector3(0.4, 0, -0.7), "eL": 0.9,
		"hR": Vector3(-0.2, 0, 0.2), "kR": -0.5, "hL": Vector3(0.7, 0, -0.2), "kL": -1.3},
	"air": {"pitch": 0.35, "sR": Vector3(-0.8, 0, 0.6), "eR": 0.3, "sL": Vector3(-0.8, 0, -0.6), "eL": 0.3,
		"hR": Vector3(1.0, 0, 0.12), "kR": -1.7, "hL": Vector3(0.7, 0, -0.12), "kL": -1.4},
	"jet": {"pitch": 0.1, "sR": Vector3(-0.3, 0, 0.9), "eR": 0.2, "sL": Vector3(-0.3, 0, -0.9), "eL": 0.2,
		"hR": Vector3(0.2, 0, 0.1), "kR": -0.4, "hL": Vector3(0.1, 0, -0.1), "kL": -0.3},
	"land": {"pitch": 0.9, "sR": Vector3(0.6, 0, 0.6), "eR": 1.0, "sL": Vector3(0.6, 0, -0.6), "eL": 1.0,
		"hR": Vector3(1.3, 0, 0.15), "kR": -2.0, "hL": Vector3(1.2, 0, -0.15), "kL": -1.9},
	"spin": {"pitch": 0.2, "sR": Vector3(-0.2, 0, 1.3), "eR": 0.1, "sL": Vector3(-0.2, 0, -1.3), "eL": 0.1,
		"hR": Vector3(0.5, 0, 0.4), "kR": -0.6, "hL": Vector3(-0.3, 0, -0.4), "kL": -0.4},
}
var cur := "coast"
var rate := 8.0
var land_t := 0.0


func setup(id: String, as_ghost := false) -> void:
	frame_id = id
	ghost = as_ghost
	var heavy := id == "heavy"
	bulk = 1.4 if heavy else 0.9
	var shell_c := Color(0.32, 0.33, 0.36) if heavy else Color(0.92, 0.93, 0.95)
	var trim_c := Color(1.0, 0.5, 0.1) if heavy else Color(0.1, 0.8, 0.85)
	var glow_c := Color(1.0, 0.6, 0.2) if heavy else Color(0.4, 1.0, 0.95)
	mat_shell = Game.standard_mat(shell_c, 0.45, 0.45)
	mat_dark = Game.standard_mat(Color(0.12, 0.12, 0.14), 0.5, 0.55)
	mat_trim = Game.standard_mat(trim_c, 0.35, 0.45)
	mat_glow = Game.glow_mat(glow_c, 3.0)
	mat_flame = StandardMaterial3D.new()
	mat_flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_flame.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_flame.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat_flame.albedo_color = Color(glow_c.r, glow_c.g, glow_c.b, 0.85)
	if ghost:
		for m in [mat_shell, mat_dark, mat_trim, mat_glow]:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(0.55, 0.8, 1.0, 0.28)
			m.emission_enabled = false
		set_meta("no_style", true)
	_build(heavy)
	if heavy:
		scale = Vector3.ONE * 1.12


func _node(parent: Node3D, p: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = p
	parent.add_child(n)
	return n


func box(parent: Node3D, size: Vector3, p: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = p
	mi.material_override = mat
	if ghost:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("no_style", true)
	parent.add_child(mi)
	return mi


func _flame(parent: Node3D, p: Vector3, r: float) -> MeshInstance3D:
	var fm := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = r
	cyl.bottom_radius = 0.02
	cyl.height = 1.0
	cyl.radial_segments = 8
	fm.mesh = cyl
	fm.material_override = mat_flame
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fm.position = p
	fm.set_meta("no_style", true)
	parent.add_child(fm)
	return fm


func _build(heavy: bool) -> void:
	var b := bulk
	# Hip height ~2.4 m above the skates.
	hips = _node(self, Vector3(0, 2.4, 0))
	box(hips, Vector3(1.2 * b, 0.45, 0.85), Vector3.ZERO, mat_dark)
	torso = _node(hips, Vector3(0, 0.25, 0))
	box(torso, Vector3(1.6 * b, 1.1, 1.15), Vector3(0, 0.65, 0), mat_shell)
	box(torso, Vector3(1.95 * b, 0.55, 1.1), Vector3(0, 1.32, 0.05), mat_shell)
	box(torso, Vector3(1.0 * b, 0.6, 0.3), Vector3(0, 0.8, -0.62), mat_dark)
	box(torso, Vector3(0.9 * b, 0.1, 0.05), Vector3(0, 1.05, -0.78), mat_trim)
	head = _node(torso, Vector3(0, 1.75, -0.12))
	box(head, Vector3(0.72, 0.48, 0.86), Vector3.ZERO, mat_dark)
	var visor := box(head, Vector3(0.6, 0.1, 0.06), Vector3(0, 0.02, -0.44), mat_glow)
	visor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if heavy:
		box(head, Vector3(0.95, 0.24, 0.6), Vector3(0, 0.3, 0.05), mat_trim)
	else:
		for sx: float in [-1.0, 1.0]:
			box(head, Vector3(0.06, 0.6, 0.5), Vector3(0.33 * sx, 0.45, 0.15), mat_trim)   # antenna fins
	# Backpack: the main booster, firing back.
	box(torso, Vector3(1.3 * b, 1.0, 0.6), Vector3(0, 0.9, 0.85), mat_dark)
	for sx: float in [-1.0, 1.0]:
		var nz := _node(torso, Vector3(0.42 * sx * b, 0.75, 1.2))
		box(nz, Vector3(0.42, 0.42, 0.36), Vector3.ZERO, mat_shell)
		var g := box(nz, Vector3(0.3, 0.3, 0.05), Vector3(0, 0, 0.2), mat_glow)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var f := _flame(nz, Vector3(0, 0, 0.75), 0.17)
		f.rotation.x = -PI * 0.5
		back_flames.append(f)
	for side in ["L", "R"]:
		var sx := -1.0 if side == "L" else 1.0
		var sh := _node(torso, Vector3(1.2 * sx * b, 1.28, 0))
		box(sh, Vector3((1.05 if heavy else 0.8) * b, 0.62, 0.95), Vector3(0.14 * sx, 0.12, 0), mat_shell)
		box(sh, Vector3((1.07 if heavy else 0.82) * b, 0.13, 0.97), Vector3(0.14 * sx, 0.4, 0), mat_trim)
		box(sh, Vector3(0.42 * b, 0.95, 0.48 * b), Vector3(0, -0.52, 0), mat_dark)
		var el := _node(sh, Vector3(0, -0.95, 0))
		box(el, Vector3(0.52 * b, 0.95, 0.56 * b), Vector3(0, -0.43, 0), mat_shell)
		box(el, Vector3(0.46 * b, 0.36, 0.46 * b), Vector3(0, -1.0, 0), mat_dark)
		arm[side] = {"shoulder": sh, "elbow": el}
		var hip := _node(hips, Vector3(0.52 * sx * b, -0.1, 0))
		box(hip, Vector3(0.52 * b, 1.1, 0.68), Vector3(0, -0.52, 0), mat_shell)
		box(hip, Vector3(0.56 * b, 0.32, 0.18), Vector3(0, -0.34, -0.4), mat_trim)
		var kn := _node(hip, Vector3(0, -1.05, 0))
		box(kn, Vector3(0.58 * b, 0.4, 0.58), Vector3(0, 0, -0.12), mat_dark)
		box(kn, Vector3(0.5 * b, 1.1, 0.66), Vector3(0, -0.52, 0.05), mat_shell)
		# The skate: a long foot with a heel booster.
		var foot := _node(kn, Vector3(0, -1.12, 0))
		box(foot, Vector3(0.66 * b, 0.26, 1.5), Vector3(0, -0.02, -0.25), mat_dark)
		box(foot, Vector3(0.7 * b, 0.08, 1.2), Vector3(0, -0.16, -0.3), mat_trim)
		var hg := box(foot, Vector3(0.36 * b, 0.22, 0.08), Vector3(0, 0.02, 0.52), mat_glow)
		hg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		heel_glows.append(hg)
		var hf := _flame(foot, Vector3(0, 0.02, 0.95), 0.14)
		hf.rotation.x = -PI * 0.5
		heel_flames.append(hf)
		leg[side] = {"hip": hip, "knee": kn, "foot": foot}


func pose(name: String, ease_rate := 8.0) -> void:
	cur = name
	rate = ease_rate


func impact_land() -> void:
	land_t = 0.35


func _process(dt: float) -> void:
	_bob += dt
	var m := mech
	var throttle := 0.0
	var jet := false
	var grounded := true
	var spd := 0.0
	if m != null and is_instance_valid(m):
		throttle = float(m.get("throttle_in"))
		jet = bool(m.get("jetting"))
		grounded = bool(m.get("grounded"))
		spd = (m.get("velocity") as Vector3).length()
		var want := "coast"
		if float(m.get("spin_t")) > 0.0:
			want = "spin"
		elif land_t > 0.0:
			want = "land"
		elif not grounded:
			want = "jet" if jet else "air"
		elif float(m.get("brake_in")) > 0.3 and not bool(m.get("drifting")):
			want = "brake"
		elif throttle > 0.2:
			want = "skate"
		pose(want, 14.0 if want in ["land", "spin"] else 8.0)
	land_t = maxf(0.0, land_t - dt)
	var p: Dictionary = POSES.get(cur, POSES["coast"])
	var k := 1.0 - exp(-rate * dt)
	torso.rotation.x = lerp_angle(torso.rotation.x, -float(p["pitch"]) * 0.6, k)
	hips.rotation.x = lerp_angle(hips.rotation.x, -float(p["pitch"]) * 0.4, k)
	# Skating stride: the push leg swings at a rate that rises with speed.
	var stride := 0.0
	if cur == "skate":
		stride = sin(_bob * (4.0 + spd * 0.05)) * 0.35
	hips.position.y = 2.4 + (sin(_bob * 2.0) * 0.06 if grounded else 0.0) - (0.5 if cur == "land" else 0.0)
	for side in ["R", "L"]:
		var a: Dictionary = arm[side]
		var l: Dictionary = leg[side]
		var sgn := 1.0 if side == "R" else -1.0
		(a["shoulder"] as Node3D).rotation = (a["shoulder"] as Node3D).rotation.lerp(p["s" + side] + Vector3(-stride * sgn * 0.5, 0, 0), k)
		(a["elbow"] as Node3D).rotation.x = lerp_angle((a["elbow"] as Node3D).rotation.x, float(p["e" + side]), k)
		(l["hip"] as Node3D).rotation = (l["hip"] as Node3D).rotation.lerp(p["h" + side] + Vector3(stride * sgn, 0, 0), k)
		(l["knee"] as Node3D).rotation.x = lerp_angle((l["knee"] as Node3D).rotation.x, float(p["k" + side]) - absf(stride) * 0.4, k)
		# Keep the skates flat to the ground: undo the leg's pitch at the foot.
		var hipx: float = (l["hip"] as Node3D).rotation.x
		var knx: float = (l["knee"] as Node3D).rotation.x
		(l["foot"] as Node3D).rotation.x = -(hipx + knx + hips.rotation.x) if grounded else -0.4
	# Flames: the back booster with throttle, the heels skating, everything when jetting.
	var push := clampf(throttle, 0.0, 1.0)
	if m != null and bool(m.get("boosting")):
		push = 1.6
	for f in back_flames:
		var len := (0.4 + push * 1.6 + (1.2 if jet else 0.0)) * (0.85 + 0.15 * sin(_bob * 40.0))
		f.scale = Vector3(1.0, len, 1.0)
		f.position.z = 0.2 + len * 0.5
		f.visible = push > 0.05 or jet
	for i in heel_flames.size():
		var f := heel_flames[i]
		var len := (0.3 + push * 0.9) if grounded else (2.2 if jet else 0.0)
		f.visible = len > 0.05
		f.scale = Vector3(1.0, len, 1.0)
		f.position.z = 0.55 + len * 0.5
		f.rotation.x = -PI * 0.5 if grounded else -PI * 0.15   # in the air, jets fire down
	mat_glow.emission_energy_multiplier = 3.0 + push * 3.0 + (4.0 if jet else 0.0)
	# Heel sparks on the ground at speed.
	if grounded and spd > 25.0 and not ghost and m != null and not bool(m.get("is_rival")):
		_spark_t -= dt
		if _spark_t <= 0.0:
			_spark_t = 0.05
			for l in leg.values():
				var foot: Node3D = l["foot"]
				Game.flash(foot.global_position + foot.global_basis.z * 0.6, Color(1.0, 0.75, 0.4, 0.7), 0.5, 0.12)
