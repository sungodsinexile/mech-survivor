class_name MobFrame
extends Node3D
## The grunt humanoid: a chunky boxy mech in the spirit of the first prototype's
## frame (Mech Survivor), shared by the LANCER and the GRAPPLER. Faces -Z, about
## 4.6 m tall at scale 1 (set `scale` on it). The owner calls pose(name); joints
## ease toward that pose, with a hover bob on top.
##
## Joints: torso (pitch), head, arm[side] {shoulder, elbow, hand}, leg[side] {hip, knee}.
## Conventions: shoulder/hip rotation.x > 0 swings the limb forward; elbow > 0 bends the
## forearm forward; knee < 0 bends the shin back; torso pitch > 0 leans forward.

var mat_shell: StandardMaterial3D
var mat_dark: StandardMaterial3D
var mat_trim: StandardMaterial3D
var mat_glow: StandardMaterial3D
var bulk := 1.0          # >1: broader shoulders and limbs (the grappler)

var hips: Node3D
var torso: Node3D
var head: Node3D
var arm := {}
var leg := {}
var nozzles: Array[Node3D] = []
var cur_pose := "fly"
var rate := 8.0
var _bob := 0.0
var shake := 0.0

## name -> {pitch, sR, eR, sL, eL, hR, kR, hL, kL} (left mirrors y/z of vectors given for it).
const POSES := {
	"fly": {"pitch": 0.25, "sR": Vector3(0.25, 0, 0.22), "eR": 0.6, "sL": Vector3(0.25, 0, -0.22), "eL": 0.6,
		"hR": Vector3(0.15, 0, 0.06), "kR": -0.55, "hL": Vector3(0.3, 0, -0.06), "kL": -0.8},
	"charge": {"pitch": 1.35, "sR": Vector3(1.45, 0, 0.05), "eR": 0.0, "sL": Vector3(0.5, 0, -0.35), "eL": 1.2,
		"hR": Vector3(-0.15, 0, 0.04), "kR": -0.2, "hL": Vector3(-0.05, 0, -0.04), "kL": -0.35},
	"couch": {"pitch": 0.6, "sR": Vector3(1.35, 0, 0.12), "eR": 0.15, "sL": Vector3(0.9, 0, -0.3), "eL": 1.5,
		"hR": Vector3(0.5, 0, 0.1), "kR": -1.3, "hL": Vector3(-0.2, 0, -0.1), "kL": -0.9},
	"reach": {"pitch": 0.75, "sR": Vector3(1.25, 0, 0.75), "eR": 0.35, "sL": Vector3(1.25, 0, -0.75), "eL": 0.35,
		"hR": Vector3(0.6, 0, 0.15), "kR": -1.4, "hL": Vector3(0.6, 0, -0.15), "kL": -1.4},
	"clutch": {"pitch": 0.35, "sR": Vector3(1.3, 0, -0.3), "eR": 1.0, "sL": Vector3(1.3, 0, 0.3), "eL": 1.0,
		"hR": Vector3(0.4, 0, 0.1), "kR": -0.9, "hL": Vector3(0.2, 0, -0.1), "kL": -0.7},
	"throw": {"pitch": -0.2, "sR": Vector3(2.6, 0, 0.3), "eR": 0.2, "sL": Vector3(2.6, 0, -0.3), "eL": 0.2,
		"hR": Vector3(-0.3, 0, 0.1), "kR": -0.4, "hL": Vector3(-0.2, 0, -0.1), "kL": -0.4},
	"slump": {"pitch": 0.9, "sR": Vector3(-0.2, 0, 0.5), "eR": 0.2, "sL": Vector3(-0.3, 0, -0.6), "eL": 0.1,
		"hR": Vector3(0.1, 0, 0.3), "kR": -0.2, "hL": Vector3(0.2, 0, -0.3), "kL": -0.3},
}


func setup(shell: StandardMaterial3D, trim: Color, glow: Color, bulk_k := 1.0) -> void:
	mat_shell = shell
	mat_dark = Game.standard_mat(Color(0.14, 0.14, 0.16), 0.5, 0.55)
	mat_trim = Game.standard_mat(trim, 0.35, 0.45)
	mat_glow = Game.glow_mat(glow, 2.5)
	bulk = bulk_k
	_build()


func _node(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _build() -> void:
	var b := bulk
	hips = _node(self, Vector3(0, 0, 0))
	box(hips, Vector3(1.3 * b, 0.45, 0.9), Vector3.ZERO, mat_dark)
	torso = _node(hips, Vector3(0, 0.25, 0))
	box(torso, Vector3(1.75 * b, 1.15, 1.25), Vector3(0, 0.7, 0), mat_shell)
	box(torso, Vector3(2.1 * b, 0.6, 1.2), Vector3(0, 1.42, 0.05), mat_shell)
	box(torso, Vector3(1.1 * b, 0.7, 0.3), Vector3(0, 0.85, -0.7), mat_dark)
	box(torso, Vector3(0.95 * b, 0.12, 0.05), Vector3(0, 1.1, -0.86), mat_trim)
	head = _node(torso, Vector3(0, 1.86, -0.1))
	box(head, Vector3(0.8, 0.52, 0.92), Vector3.ZERO, mat_dark)
	var visor := box(head, Vector3(0.66, 0.12, 0.06), Vector3(0, 0.02, -0.47), mat_glow)
	visor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	box(head, Vector3(0.9, 0.1, 0.3), Vector3(0, 0.28, 0.1), mat_trim)
	# Backpack with two jets.
	box(torso, Vector3(1.4 * b, 1.05, 0.65), Vector3(0, 0.95, 0.9), mat_dark)
	for sx in [-1.0, 1.0]:
		var nz := _node(torso, Vector3(0.45 * sx * b, 0.5, 1.25))
		box(nz, Vector3(0.44, 0.44, 0.4), Vector3.ZERO, mat_shell)
		var g := box(nz, Vector3(0.32, 0.32, 0.06), Vector3(0, 0, 0.22), mat_glow)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		nozzles.append(nz)
	for side in ["L", "R"]:
		var sx := -1.0 if side == "L" else 1.0
		var sh := _node(torso, Vector3(1.3 * sx * b, 1.32, 0))
		box(sh, Vector3(0.9 * b, 0.64, 0.98), Vector3(0.14 * sx, 0.12, 0), mat_shell)
		box(sh, Vector3(0.92 * b, 0.14, 1.0), Vector3(0.14 * sx, 0.4, 0), mat_trim)
		box(sh, Vector3(0.46 * b, 1.0, 0.52 * b), Vector3(0, -0.55, 0), mat_dark)
		var el := _node(sh, Vector3(0, -1.0, 0))
		box(el, Vector3(0.56 * b, 1.0, 0.6 * b), Vector3(0, -0.45, 0), mat_shell)
		var hand := _node(el, Vector3(0, -1.0, 0))
		box(hand, Vector3(0.5 * b, 0.4, 0.5 * b), Vector3(0, -0.1, 0), mat_dark)
		arm[side] = {"shoulder": sh, "elbow": el, "hand": hand}
		var hip := _node(hips, Vector3(0.58 * sx * b, -0.1, 0))
		box(hip, Vector3(0.56 * b, 1.15, 0.72), Vector3(0, -0.55, 0), mat_shell)
		box(hip, Vector3(0.6 * b, 0.35, 0.2), Vector3(0, -0.35, -0.42), mat_trim)
		var kn := _node(hip, Vector3(0, -1.1, 0))
		box(kn, Vector3(0.62 * b, 0.42, 0.62), Vector3(0, 0, -0.12), mat_dark)
		box(kn, Vector3(0.54 * b, 1.15, 0.72), Vector3(0, -0.55, 0.05), mat_shell)
		box(kn, Vector3(0.7 * b, 0.26, 1.3), Vector3(0, -1.15, -0.18), mat_dark)
		leg[side] = {"hip": hip, "knee": kn}


func pose(name: String, ease_rate := 8.0) -> void:
	cur_pose = name
	rate = ease_rate


func _process(dt: float) -> void:
	var p: Dictionary = POSES.get(cur_pose, POSES["fly"])
	var k := 1.0 - exp(-rate * dt)
	_bob += dt
	torso.rotation.x = lerp_angle(torso.rotation.x, -float(p["pitch"]) * 0.5, k)
	hips.rotation.x = lerp_angle(hips.rotation.x, -float(p["pitch"]) * 0.5, k)
	hips.position.y = sin(_bob * 2.2) * 0.12
	for side in ["R", "L"]:
		var a: Dictionary = arm[side]
		var l: Dictionary = leg[side]
		var sn: Node3D = a["shoulder"]
		var en: Node3D = a["elbow"]
		var hn: Node3D = l["hip"]
		var kn: Node3D = l["knee"]
		sn.rotation = sn.rotation.lerp(p["s" + side], k)
		en.rotation.x = lerp_angle(en.rotation.x, float(p["e" + side]), k)
		hn.rotation = hn.rotation.lerp(p["h" + side], k)
		kn.rotation.x = lerp_angle(kn.rotation.x, float(p["k" + side]), k)
	if shake > 0.0:
		shake = maxf(0.0, shake - dt)
		position = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.4 * shake / 0.3
	else:
		position = Vector3.ZERO
