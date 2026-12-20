class_name FlightModel
extends Node3D
## The mech: a sleek, faceted jet-robot built from tapered hulls (no imported assets).
## Leans into its velocity (superhero pose at speed), sweeps its wings back as it
## speeds up, leaves wingtip contrails, barrel-rolls on dodge, and animates every
## attack. Faces -Z. Driven by its parent FlightMech, or by `driver` (the ace) with
## the `palette` set before it enters the tree.

## Colors: body, dark, accent, glow, flame.
var palette := {
	"body": Color(0.9, 0.91, 0.94), "dark": Color(0.13, 0.14, 0.17), "accent": Color(0.1, 0.55, 1.0),
	"glow": Color(0.4, 0.95, 1.0), "flame": Color(0.45, 0.8, 1.0),
}
## Anything with `velocity` (and optionally `boosting`); defaults to the parent.
var driver: Node3D
## Reference speeds when not driven by a FlightMech (the ace sets these).
var ref_boost := 80.0
var ref_cruise := 30.0
var ref_roll := 0.25

var mat_body: StandardMaterial3D
var mat_dark: StandardMaterial3D
var mat_accent: StandardMaterial3D
var mat_glow: StandardMaterial3D
var mat_flame: StandardMaterial3D

var body: Node3D      # everything; tilted toward velocity
var torso: Node3D
var arm := {}
var leg := {}
var wings: Array[Node3D] = []
var wingtips: Array[Node3D] = []
var trails: Array[Contrail] = []
var flames: Array[Node3D] = []
var nozzles: Array[Node3D] = []
var calf_glows: Array[MeshInstance3D] = []

var tilt := Vector2.ZERO
var roll_t := 0.0
var roll_dir := 1.0
var punch_t := {"L": 0.0, "R": 0.0}
var punch_kind := {"L": "jab", "R": "jab"}
var spike_t := 0.0
var slash_t := 0.0
var slash_dir := 1.0
var kick_t := 0.0
var kick_side := "R"
var flip_t := 0.0
var spin_t := 0.0
var burst_t := 0.0
var gun_kick := 0.0
var hit_t := 0.0
var clip_flare := 0.0
## Resting glow of the accent paint (the ace raises it in phase 2).
var accent_base := 0.35
var _gun_muzzle: Node3D
var bob := 0.0
var trail_t := 0.0
var sweep := 0.0

# --- attack clips -------------------------------------------------------------------
## Each attack is a short keyframed clip: wind-up -> snap -> hold -> recover. Channels:
## body (pitch, twist, roll offsets), sR/sL shoulders (x fwd/up, y, z out), eR/eL elbows,
## hR/hL hips, kR/kL knees, wing (+ = flare open), lunge (body forward, m). Written for
## the right side; `mirror` plays it with the left limbs. Keys: [t 0..1, pose, ease]
## where ease "snap" = fast-out (the hit) and "smooth" = smoothstep.
const GUARD_R := {"sR": Vector3(0.9, 0, 0.2), "eR": 1.4}
const CLIPS := {
	"punch": {"dur": 0.24, "keys": [
		[0.0, {"sR": Vector3(0.7, 0, 0.35), "eR": 2.1, "sL": Vector3(1.3, 0, -0.2), "eL": 1.6, "body": Vector3(0.0, -0.35, 0.0), "lunge": 0.3}, "smooth"],
		[0.35, {"sR": Vector3(1.62, 0, -0.12), "eR": 0.0, "sL": Vector3(0.6, 0, -0.1), "eL": 1.9, "body": Vector3(0.15, 0.42, 0.05), "lunge": -0.7}, "snap"],
		[0.62, {"sR": Vector3(1.6, 0, -0.1), "eR": 0.05, "sL": Vector3(0.6, 0, -0.1), "eL": 1.9, "body": Vector3(0.12, 0.38, 0.05), "lunge": -0.6}, "smooth"],
		[1.0, {"sR": Vector3(0.9, 0, 0.2), "eR": 1.4, "sL": Vector3(0.9, 0, -0.2), "eL": 1.4, "body": Vector3.ZERO, "lunge": 0.0}, "smooth"]]},
	"vanish": {"dur": 0.38, "keys": [
		[0.0, {"sR": Vector3(2.9, 0, 0.3), "eR": 0.6, "sL": Vector3(2.6, 0, -0.3), "eL": 0.8, "body": Vector3(-0.55, 0, 0), "wing": 0.5, "hR": Vector3(-0.3, 0, 0), "kR": -1.2, "hL": Vector3(-0.3, 0, 0), "kL": -1.2}, "smooth"],
		[0.35, {"sR": Vector3(0.3, 0, 0.05), "eR": 0.05, "sL": Vector3(0.45, 0, -0.1), "eL": 0.2, "body": Vector3(0.75, 0, 0), "wing": -0.3, "hR": Vector3(0.3, 0, 0), "kR": -0.2, "hL": Vector3(0.1, 0, 0), "kL": -0.4, "lunge": -0.8}, "snap"],
		[0.6, {"sR": Vector3(0.3, 0, 0.05), "eR": 0.05, "sL": Vector3(0.45, 0, -0.1), "eL": 0.2, "body": Vector3(0.7, 0, 0), "wing": -0.2, "hR": Vector3(0.3, 0, 0), "kR": -0.2, "hL": Vector3(0.1, 0, 0), "kL": -0.4, "lunge": -0.6}, "smooth"],
		[1.0, {"sR": Vector3(0.9, 0, 0.2), "eR": 1.4, "sL": Vector3(0.9, 0, -0.2), "eL": 1.4, "body": Vector3.ZERO, "wing": 0.0, "hR": Vector3.ZERO, "kR": -0.3, "hL": Vector3.ZERO, "kL": -0.3, "lunge": 0.0}, "smooth"]]},
	"slash": {"dur": 0.3, "keys": [
		[0.0, {"sR": Vector3(2.4, 0, -1.2), "eR": 1.1, "sL": Vector3(0.9, 0, -0.2), "eL": 1.6, "body": Vector3(-0.15, 0.75, 0.2), "wing": 0.25, "lunge": 0.3}, "smooth"],
		[0.38, {"sR": Vector3(1.25, 0, 1.0), "eR": 0.0, "sL": Vector3(1.5, 0, -0.7), "eL": 1.9, "body": Vector3(0.2, -0.85, -0.35), "wing": -0.3, "lunge": -0.7}, "snap"],
		[0.7, {"sR": Vector3(0.55, 0, 1.25), "eR": 0.35, "sL": Vector3(1.5, 0, -0.7), "eL": 1.9, "body": Vector3(0.25, -1.05, -0.3), "wing": -0.15, "lunge": -0.5}, "smooth"],
		[1.0, {"sR": Vector3(0.9, 0, 0.2), "eR": 1.4, "sL": Vector3(0.9, 0, -0.2), "eL": 1.4, "body": Vector3.ZERO, "wing": 0.0, "lunge": 0.0}, "smooth"]]},
	"spin": {"dur": 0.4, "keys": [
		[0.0, {"sR": Vector3(1.2, 0, -0.9), "eR": 0.8, "sL": Vector3(1.2, 0, 0.9), "eL": 0.8, "body": Vector3(0, 0.5, 0), "wing": 0.3, "hR": Vector3(0.2, 0, 0.3), "hL": Vector3(0.2, 0, -0.3)}, "smooth"],
		[0.25, {"sR": Vector3(1.57, 0, 1.45), "eR": 0.0, "sL": Vector3(1.57, 0, -1.45), "eL": 0.0, "body": Vector3(0.1, 0, 0), "wing": -0.4, "hR": Vector3(0.1, 0, 0.45), "hL": Vector3(0.1, 0, -0.45)}, "snap"],
		[0.75, {"sR": Vector3(1.57, 0, 1.45), "eR": 0.0, "sL": Vector3(1.57, 0, -1.45), "eL": 0.0, "body": Vector3(0.1, 0, 0), "wing": -0.4, "hR": Vector3(0.1, 0, 0.45), "hL": Vector3(0.1, 0, -0.45)}, "smooth"],
		[1.0, {"sR": Vector3(0.9, 0, 0.2), "eR": 1.4, "sL": Vector3(0.9, 0, -0.2), "eL": 1.4, "body": Vector3.ZERO, "wing": 0.0, "hR": Vector3.ZERO, "hL": Vector3.ZERO}, "smooth"]]},
	"wave": {"dur": 0.46, "keys": [
		[0.0, {"sR": Vector3(2.7, 0, 0.95), "eR": 0.5, "sL": Vector3(2.7, 0, -0.95), "eL": 0.5, "body": Vector3(-0.55, 0, 0), "wing": 0.7, "lunge": 0.6}, "smooth"],
		[0.42, {"sR": Vector3(1.05, 0, -0.55), "eR": 0.0, "sL": Vector3(1.05, 0, 0.55), "eL": 0.0, "body": Vector3(0.5, 0, 0), "wing": -0.5, "lunge": -1.1}, "snap"],
		[0.75, {"sR": Vector3(0.8, 0, -0.65), "eR": 0.15, "sL": Vector3(0.8, 0, 0.65), "eL": 0.15, "body": Vector3(0.45, 0, 0), "wing": -0.3, "lunge": -0.9}, "smooth"],
		[1.0, {"sR": Vector3(0.9, 0, 0.2), "eR": 1.4, "sL": Vector3(0.9, 0, -0.2), "eL": 1.4, "body": Vector3.ZERO, "wing": 0.0, "lunge": 0.0}, "smooth"]]},
	"slam": {"dur": 0.36, "keys": [
		[0.0, {"sR": Vector3(3.0, 0, 0.2), "eR": 0.9, "sL": Vector3(3.0, 0, -0.2), "eL": 0.9, "body": Vector3(-0.5, 0, 0), "wing": 0.35, "hR": Vector3(-0.3, 0, 0), "kR": -0.9, "hL": Vector3(-0.3, 0, 0), "kL": -0.9}, "smooth"],
		[0.42, {"sR": Vector3(0.45, 0, 0.1), "eR": 0.1, "sL": Vector3(0.45, 0, -0.1), "eL": 0.1, "body": Vector3(0.8, 0, 0), "wing": -0.35, "hR": Vector3(0.25, 0, 0), "kR": -0.2, "hL": Vector3(0.25, 0, 0), "kL": -0.2, "lunge": -0.6}, "snap"],
		[0.7, {"sR": Vector3(0.45, 0, 0.1), "eR": 0.1, "sL": Vector3(0.45, 0, -0.1), "eL": 0.1, "body": Vector3(0.75, 0, 0), "wing": -0.25, "hR": Vector3(0.25, 0, 0), "kR": -0.2, "hL": Vector3(0.25, 0, 0), "kL": -0.2, "lunge": -0.5}, "smooth"],
		[1.0, {"sR": Vector3(0.9, 0, 0.2), "eR": 1.4, "sL": Vector3(0.9, 0, -0.2), "eL": 1.4, "body": Vector3.ZERO, "wing": 0.0, "hR": Vector3.ZERO, "kR": -0.3, "hL": Vector3.ZERO, "kL": -0.3, "lunge": 0.0}, "smooth"]]},
	"meteor": {"dur": 0.55, "keys": [
		[0.0, {"sR": Vector3(3.1, 0, 0.35), "eR": 0.7, "sL": Vector3(3.1, 0, -0.35), "eL": 0.7, "body": Vector3(-0.9, 0, 0), "wing": 0.7, "hR": Vector3(-0.6, 0, 0), "kR": -1.6, "hL": Vector3(-0.6, 0, 0), "kL": -1.6, "lunge": 0.5}, "smooth"],
		[0.5, {"sR": Vector3(0.3, 0, 0.05), "eR": 0.0, "sL": Vector3(0.3, 0, -0.05), "eL": 0.0, "body": Vector3(1.05, 0, 0), "wing": -0.6, "hR": Vector3(0.4, 0, 0), "kR": -0.1, "hL": Vector3(0.4, 0, 0), "kL": -0.1, "lunge": -1.0}, "snap"],
		[0.78, {"sR": Vector3(0.3, 0, 0.05), "eR": 0.0, "sL": Vector3(0.3, 0, -0.05), "eL": 0.0, "body": Vector3(0.95, 0, 0), "wing": -0.5, "hR": Vector3(0.4, 0, 0), "kR": -0.1, "hL": Vector3(0.4, 0, 0), "kL": -0.1, "lunge": -0.8}, "smooth"],
		[1.0, {"sR": Vector3(0.9, 0, 0.2), "eR": 1.4, "sL": Vector3(0.9, 0, -0.2), "eL": 1.4, "body": Vector3.ZERO, "wing": 0.0, "hR": Vector3.ZERO, "kR": -0.3, "hL": Vector3.ZERO, "kL": -0.3, "lunge": 0.0}, "smooth"]]},
	"uppercut": {"dur": 0.3, "keys": [
		[0.0, {"sR": Vector3(0.2, 0, 0.3), "eR": 2.2, "sL": Vector3(1.2, 0, -0.3), "eL": 1.6, "body": Vector3(0.35, -0.25, 0), "hR": Vector3(-0.4, 0, 0), "kR": -1.3, "hL": Vector3(-0.4, 0, 0), "kL": -1.3, "lunge": 0.2}, "smooth"],
		[0.38, {"sR": Vector3(3.0, 0, 0.15), "eR": 0.1, "sL": Vector3(0.6, 0, -0.4), "eL": 1.2, "body": Vector3(-0.45, 0.3, 0.1), "hR": Vector3(0.1, 0, 0), "kR": -0.2, "hL": Vector3(0.1, 0, 0), "kL": -0.3, "wing": -0.3, "lunge": -0.4}, "snap"],
		[0.65, {"sR": Vector3(3.0, 0, 0.15), "eR": 0.1, "sL": Vector3(0.6, 0, -0.4), "eL": 1.2, "body": Vector3(-0.4, 0.25, 0.1), "hR": Vector3(0.1, 0, 0), "kR": -0.2, "hL": Vector3(0.1, 0, 0), "kL": -0.3, "wing": -0.2, "lunge": -0.3}, "smooth"],
		[1.0, {"sR": Vector3(0.9, 0, 0.2), "eR": 1.4, "sL": Vector3(0.9, 0, -0.2), "eL": 1.4, "body": Vector3.ZERO, "hR": Vector3.ZERO, "kR": -0.3, "hL": Vector3.ZERO, "kL": -0.3, "wing": 0.0, "lunge": 0.0}, "smooth"]]},
	"kick": {"dur": 0.32, "keys": [
		[0.0, {"hR": Vector3(1.3, 0, 0.1), "kR": -2.0, "hL": Vector3(0.1, 0, 0), "kL": -0.5, "body": Vector3(-0.35, -0.3, 0.1), "sR": Vector3(0.8, 0, 0.9), "eR": 0.6, "sL": Vector3(0.8, 0, -0.9), "eL": 0.6, "lunge": 0.3}, "smooth"],
		[0.35, {"hR": Vector3(1.8, 0, 0.0), "kR": 0.0, "hL": Vector3(-0.2, 0, 0), "kL": -0.3, "body": Vector3(-0.6, 0.4, 0.15), "sR": Vector3(0.5, 0, 1.2), "eR": 0.3, "sL": Vector3(0.5, 0, -1.2), "eL": 0.3, "wing": -0.2, "lunge": -0.5}, "snap"],
		[0.65, {"hR": Vector3(1.75, 0, 0.0), "kR": 0.0, "hL": Vector3(-0.2, 0, 0), "kL": -0.3, "body": Vector3(-0.55, 0.35, 0.15), "sR": Vector3(0.5, 0, 1.2), "eR": 0.3, "sL": Vector3(0.5, 0, -1.2), "eL": 0.3, "wing": -0.1, "lunge": -0.4}, "smooth"],
		[1.0, {"hR": Vector3.ZERO, "kR": -0.3, "hL": Vector3.ZERO, "kL": -0.3, "body": Vector3.ZERO, "sR": Vector3(0.9, 0, 0.2), "eR": 1.4, "sL": Vector3(0.9, 0, -0.2), "eL": 1.4, "wing": 0.0, "lunge": 0.0}, "smooth"]]},
}
var clip: Dictionary = {}
var clip_name := ""
var clip_t := 0.0
var clip_mirror := false
var _alt := false


func _ready() -> void:
	mat_body = Game.standard_mat(palette["body"], 0.55, 0.32)
	mat_dark = Game.standard_mat(palette["dark"], 0.6, 0.45)
	mat_accent = Game.standard_mat(palette["accent"], 0.4, 0.3)
	mat_accent.emission_enabled = true
	mat_accent.emission = palette["accent"]
	mat_accent.emission_energy_multiplier = 0.35
	mat_glow = Game.glow_mat(palette["glow"], 5.0)
	mat_flame = StandardMaterial3D.new()
	mat_flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_flame.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat_flame.albedo_color = palette["flame"]
	for m in [mat_body, mat_dark]:
		m.emission = Color.WHITE
		m.emission_energy_multiplier = 0.0
	_build()


## Hit flash (white-hot for a moment).
func hit_flash(t := 0.1) -> void:
	hit_t = t


func _node(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


# --- faceted hull builder ---------------------------------------------------------
func _qy(y: float, w: float, d: float, off := Vector3.ZERO) -> PackedVector3Array:
	return PackedVector3Array([Vector3(-w * 0.5, y, -d * 0.5) + off, Vector3(w * 0.5, y, -d * 0.5) + off,
		Vector3(w * 0.5, y, d * 0.5) + off, Vector3(-w * 0.5, y, d * 0.5) + off])


func _qz(z: float, w: float, h: float, off := Vector3.ZERO) -> PackedVector3Array:
	return PackedVector3Array([Vector3(-w * 0.5, -h * 0.5, z) + off, Vector3(w * 0.5, -h * 0.5, z) + off,
		Vector3(w * 0.5, h * 0.5, z) + off, Vector3(-w * 0.5, h * 0.5, z) + off])


func _qx(x: float, d: float, h: float, off := Vector3.ZERO) -> PackedVector3Array:
	return PackedVector3Array([Vector3(x, -h * 0.5, -d * 0.5) + off, Vector3(x, -h * 0.5, d * 0.5) + off,
		Vector3(x, h * 0.5, d * 0.5) + off, Vector3(x, h * 0.5, -d * 0.5) + off])


## A closed, flat-shaded hull lofted between two quads (same corner order).
func _loft(parent: Node3D, a: PackedVector3Array, b: PackedVector3Array, mat: Material) -> MeshInstance3D:
	var c := Vector3.ZERO
	for v in a:
		c += v
	for v in b:
		c += v
	c /= 8.0
	var tris: Array = [[a[0], a[1], a[2]], [a[0], a[2], a[3]], [b[0], b[1], b[2]], [b[0], b[2], b[3]]]
	for i in 4:
		var j := (i + 1) % 4
		tris.append([a[i], a[j], b[j]])
		tris.append([a[i], b[j], b[i]])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in tris:
		var v0: Vector3 = t[0]
		var v1: Vector3 = t[1]
		var v2: Vector3 = t[2]
		var n := (v1 - v0).cross(v2 - v0)
		if n.length() < 1e-7:
			continue
		if n.dot((v0 + v1 + v2) / 3.0 - c) > 0.0:
			# Godot front faces wind clockwise: emit so the cross product points inward.
			var tmp := v1
			v1 = v2
			v2 = tmp
		var nn := -(v1 - v0).cross(v2 - v0).normalized()
		st.set_normal(nn)
		st.add_vertex(v0)
		st.set_normal(nn)
		st.add_vertex(v1)
		st.set_normal(nn)
		st.add_vertex(v2)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _build() -> void:
	body = _node(self, Vector3.ZERO)
	torso = _node(body, Vector3(0, 0.2, 0))
	var T := torso
	# Chest: wedge, broad shoulders to a narrow waist.
	_loft(T, _qy(0.15, 0.62, 0.5), _qy(1.05, 1.3, 0.78, Vector3(0, 0, 0.05)), mat_body)
	_loft(T, _qy(1.05, 1.3, 0.78, Vector3(0, 0, 0.05)), _qy(1.22, 0.7, 0.48, Vector3(0, 0, 0.12)), mat_body)
	# Cockpit nose: a jet's nose cone pointing forward off the chest, with a glowing canopy.
	_loft(T, _qz(-0.2, 0.78, 0.6, Vector3(0, 0.72, 0)), _qz(-0.85, 0.14, 0.1, Vector3(0, 0.6, 0)), mat_body)
	_loft(T, _qz(-0.28, 0.36, 0.08, Vector3(0, 1.0, 0)), _qz(-0.74, 0.05, 0.04, Vector3(0, 0.68, 0)), mat_glow)
	for sx in [-1.0, 1.0]:
		# Side intakes + accent chevrons.
		_loft(T, _qz(-0.25, 0.16, 0.34, Vector3(0.5 * sx, 0.6, 0)), _qz(0.3, 0.1, 0.22, Vector3(0.42 * sx, 0.55, 0)), mat_dark)
		_loft(T, _qy(0.55, 0.06, 0.5, Vector3(0.33 * sx, 0, -0.27)), _qy(1.0, 0.06, 0.12, Vector3(0.58 * sx, 0, -0.4)), mat_accent)
	# Abdomen + waist.
	_loft(T, _qy(-0.45, 0.42, 0.38), _qy(0.18, 0.56, 0.44), mat_dark)
	_loft(T, _qy(-0.75, 0.34, 0.32), _qy(-0.42, 0.72, 0.5), mat_body)
	_loft(T, _qy(-0.5, 0.74, 0.52), _qy(-0.44, 0.74, 0.52), mat_accent)
	# Backpack, dorsal fin.
	_loft(T, _qz(0.3, 0.82, 0.72, Vector3(0, 0.75, 0)), _qz(0.66, 0.56, 0.48, Vector3(0, 0.7, 0)), mat_dark)
	_loft(T, _qz(0.35, 0.05, 0.3, Vector3(0, 1.15, 0)), _qz(0.95, 0.03, 0.08, Vector3(0, 1.32, 0)), mat_accent)
	# Twin engines, angled down and back.
	for sx in [-1.0, 1.0]:
		_loft(T, _qz(0.28, 0.3, 0.3, Vector3(0.32 * sx, 0.56, 0)), _qz(1.2, 0.36, 0.36, Vector3(0.38 * sx, 0.34, 0)), mat_body)
		_loft(T, _qz(1.2, 0.38, 0.38, Vector3(0.38 * sx, 0.34, 0)), _qz(1.38, 0.3, 0.3, Vector3(0.39 * sx, 0.3, 0)), mat_dark)
		var nozzle := _node(T, Vector3(0.39 * sx, 0.3, 1.4))
		var ring := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.22, 0.22, 0.04)
		ring.mesh = rm
		ring.material_override = mat_glow
		nozzle.add_child(ring)
		var flame := _node(nozzle, Vector3.ZERO)
		var fm := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.15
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
	# Delta wings off the back. They pivot at the root: spread when slow, swept when fast.
	for sx in [-1.0, 1.0]:
		var w := _node(T, Vector3(0.38 * sx, 0.95, 0.42))
		_loft(w, _qx(0.0, 1.1, 0.1, Vector3(0, 0, 0.2)), _qx(1.95 * sx, 0.32, 0.04, Vector3(0, 0.24, 1.18)), mat_body)
		_loft(w, _qx(0.05 * sx, 0.2, 0.12, Vector3(0, 0.01, -0.28)), _qx(1.9 * sx, 0.08, 0.05, Vector3(0, 0.24, 1.0)), mat_accent)
		_loft(w, _qx(0.3 * sx, 0.5, 0.11, Vector3(0, 0.0, 0.55)), _qx(1.2 * sx, 0.3, 0.07, Vector3(0, 0.15, 0.95)), mat_dark)
		var tip := _node(w, Vector3(1.95 * sx, 0.24, 1.18))
		var tl := MeshInstance3D.new()
		var tb := BoxMesh.new()
		tb.size = Vector3(0.1, 0.07, 0.22)
		tl.mesh = tb
		tl.material_override = mat_glow
		tip.add_child(tl)
		wings.append(w)
		wingtips.append(tip)
	# Head: a sharp swept helmet, a visor slit and a swept V-fin.
	var head := _node(T, Vector3(0, 1.4, -0.06))
	_loft(head, _qz(0.24, 0.42, 0.4), _qz(-0.3, 0.3, 0.2, Vector3(0, -0.06, 0)), mat_body)
	_loft(head, _qz(-0.02, 0.36, 0.16, Vector3(0, -0.15, 0)), _qz(-0.36, 0.14, 0.08, Vector3(0, -0.13, 0)), mat_dark)
	_loft(head, _qz(-0.1, 0.43, 0.07, Vector3(0, 0.03, 0)), _qz(-0.32, 0.27, 0.04, Vector3(0, -0.02, 0)), mat_glow)
	for sx in [-1.0, 1.0]:
		_loft(head, _qx(0.0, 0.18, 0.05, Vector3(0, 0.14, -0.2)), _qx(0.46 * sx, 0.04, 0.02, Vector3(0, 0.42, 0.3)), mat_accent)
	# Arms.
	for side in ["L", "R"]:
		var sx := -1.0 if side == "L" else 1.0
		var sh := _node(T, Vector3(0.84 * sx, 0.92, 0.02))
		# Swept pauldron with a fin.
		_loft(sh, _qz(-0.34, 0.44, 0.36, Vector3(0.1 * sx, 0.08, 0)), _qz(0.58, 0.2, 0.12, Vector3(0.16 * sx, 0.24, 0)), mat_body)
		_loft(sh, _qz(-0.2, 0.06, 0.1, Vector3(0.18 * sx, 0.3, 0)), _qz(0.62, 0.04, 0.04, Vector3(0.2 * sx, 0.45, 0)), mat_accent)
		_loft(sh, _qy(-0.1, 0.26, 0.28), _qy(-0.82, 0.22, 0.24), mat_dark)
		var elbow := _node(sh, Vector3(0, -0.85, 0))
		_loft(elbow, _qy(-0.02, 0.3, 0.32), _qy(-0.72, 0.36, 0.4), mat_body)
		# Forearm blade, swept back: what the slashes cut with.
		_loft(elbow, _qy(-0.08, 0.05, 0.12, Vector3(0.17 * sx, 0, 0.18)), _qy(-0.68, 0.04, 0.6, Vector3(0.2 * sx, 0, 0.42)), mat_accent)
		_loft(elbow, _qy(-0.72, 0.3, 0.33), _qy(-1.0, 0.25, 0.28), mat_dark)   # fist
		arm[side] = {"shoulder": sh, "elbow": elbow}
		if side == "L":
			_loft(elbow, _qz(0.05, 0.14, 0.14, Vector3(-0.22, -0.55, 0)), _qz(-0.95, 0.08, 0.08, Vector3(-0.22, -0.6, 0)), mat_dark)
			_gun_muzzle = _node(elbow, Vector3(-0.22, -0.6, -1.0))
		# Legs: long and tapered, with pointed feet that trail like a tail at speed.
		var hip := _node(body, Vector3(0.3 * sx, -0.55, 0.02))
		_loft(hip, _qy(0.05, 0.36, 0.42), _qy(-0.9, 0.26, 0.32), mat_body)
		var knee := _node(hip, Vector3(0, -0.95, 0))
		_loft(knee, _qz(0.05, 0.24, 0.3, Vector3(0, -0.05, 0)), _qz(-0.32, 0.06, 0.08, Vector3(0, 0.06, 0)), mat_accent)
		_loft(knee, _qy(0.0, 0.26, 0.32), _qy(-0.6, 0.3, 0.4), mat_dark)
		_loft(knee, _qy(-0.2, 0.34, 0.36, Vector3(0, 0, 0.06)), _qy(-1.0, 0.24, 0.5, Vector3(0, 0, 0.12)), mat_body)
		_loft(knee, _qz(0.25, 0.24, 0.2, Vector3(0, -1.07, 0)), _qz(-0.58, 0.07, 0.05, Vector3(0, -1.13, 0)), mat_body)
		var cg := MeshInstance3D.new()
		var cb := BoxMesh.new()
		cb.size = Vector3(0.16, 0.3, 0.05)
		cg.mesh = cb
		cg.position = Vector3(0, -0.75, 0.38)
		cg.material_override = mat_glow
		cg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		knee.add_child(cg)
		calf_glows.append(cg)
		leg[side] = {"hip": hip, "knee": knee}
	for tip in wingtips:
		var c := Contrail.new()
		c.target = tip
		c.color = Color(palette["glow"].r, palette["glow"].g, palette["glow"].b)
		add_child(c)
		trails.append(c)


func roll(dir: float) -> void:
	roll_t = 1.0
	roll_dir = dir


## n: hit number in the combo (alternates arms). launch: uppercut.
func punch(n: int, launch: bool) -> void:
	var side := "R" if n % 2 == 1 else "L"
	punch_t[side] = 1.0
	punch_kind[side] = "upper" if launch else "jab"


func spike() -> void:
	spike_t = 1.0


## Dispatch for FlightCombat: m = strike/slash/slam/kick, tier 1-3.
func play(name: String, mirror := false) -> void:
	clip = CLIPS[name]
	clip_name = name
	clip_t = 0.0
	clip_mirror = mirror


## Play the animation for a move (FlightCombat.MOVE_NAMES keys).
func attack(m: String) -> void:
	_alt = not _alt
	match m:
		"punch":
			play("punch", _alt)
		"spin":
			play("spin", _alt)
			spin()
		"slam":
			play("slam")
		"meteor":
			play("meteor")
			burst()
		"uppercut":
			play("uppercut", _alt)
		"ram":
			play("kick", _alt)
			burst()
		"counter":
			play("wave")
			burst()
		"vanish":
			play("vanish")
			burst()
		"hook":
			play("kick", _alt)
		"heavy":
			play("slam")
			burst()
		"grab":
			play("uppercut", _alt)
		_:
			play("punch", _alt)


func flip() -> void:
	flip_t = 1.0


func spin() -> void:
	spin_t = 1.0


func burst() -> void:
	burst_t = 1.0


func gun_recoil() -> void:
	gun_kick = 1.0


func gun_muzzle() -> Vector3:
	return _gun_muzzle.global_position


static func _ease(k: float, mode: String) -> float:
	if mode == "snap":
		return 1.0 - pow(1.0 - k, 3.0)
	return k * k * (3.0 - 2.0 * k)


## The clip's pose at normalized time t: {channel: value}, mirrored if needed.
func _clip_pose(c: Dictionary, t: float, mirror: bool) -> Dictionary:
	var keys: Array = c["keys"]
	var i := 0
	while i < keys.size() - 2 and t > float(keys[i + 1][0]):
		i += 1
	var a: Array = keys[i]
	var b: Array = keys[mini(i + 1, keys.size() - 1)]
	var span := maxf(float(b[0]) - float(a[0]), 0.0001)
	var k := _ease(clampf((t - float(a[0])) / span, 0.0, 1.0), b[2])
	var out := {}
	var pa: Dictionary = a[1]
	var pb: Dictionary = b[1]
	for ch in pa:
		var va = pa[ch]
		var vb = pb.get(ch, va)
		out[ch] = lerp(va, vb, k)
	if mirror:
		var m := {}
		for ch in out:
			var v = out[ch]
			var name: String = ch
			if ch.ends_with("R"):
				name = ch.substr(0, ch.length() - 1) + "L"
			elif ch.ends_with("L"):
				name = ch.substr(0, ch.length() - 1) + "R"
			if v is Vector3 and ch != "body":
				v = Vector3(v.x, -v.y, -v.z)
			elif ch == "body":
				v = Vector3(v.x, -v.y, -v.z)
			m[name] = v
		out = m
	return out


func _set_joints(pose: Dictionary, w: float) -> void:
	for side in ["R", "L"]:
		var a: Dictionary = arm[side]
		var l: Dictionary = leg[side]
		if pose.has("s" + side):
			var sn: Node3D = a["shoulder"]
			sn.rotation = sn.rotation.lerp(pose["s" + side], w)
		if pose.has("e" + side):
			var en: Node3D = a["elbow"]
			en.rotation.x = lerpf(en.rotation.x, pose["e" + side], w)
		if pose.has("h" + side):
			var hn: Node3D = l["hip"]
			hn.rotation = hn.rotation.lerp(pose["h" + side], w)
		if pose.has("k" + side):
			var kn: Node3D = l["knee"]
			kn.rotation.x = lerpf(kn.rotation.x, pose["k" + side], w)


func _apply_clip(dt: float) -> void:
	var flare := 0.0
	var lunge := 0.0
	var bodyoff := Vector3.ZERO
	if not clip.is_empty():
		var dur: float = clip["dur"]
		clip_t += dt / dur
		if clip_t >= 1.0:
			clip = {}
		else:
			var w := smoothstep(0.0, 0.1, clip_t) * (1.0 - smoothstep(0.85, 1.0, clip_t))
			w = maxf(w, 0.85 if clip_t < 0.85 else w)
			var pose := _clip_pose(clip, clip_t, clip_mirror)
			_set_joints(pose, w)
			flare = float(pose.get("wing", 0.0)) * w
			lunge = float(pose.get("lunge", 0.0)) * w
			bodyoff = (pose.get("body", Vector3.ZERO) as Vector3) * w
	body.rotation += bodyoff
	body.position.z = lunge
	clip_flare = flare
	mat_accent.emission_energy_multiplier = lerpf(mat_accent.emission_energy_multiplier, accent_base, 1.0 - exp(-12.0 * dt))


func _process(dt: float) -> void:
	var p: Node3D = driver if driver != null else get_parent() as Node3D
	if p == null or not ("velocity" in p):
		return
	var boost_ref := ref_boost
	var cruise_ref := ref_cruise
	var roll_time := ref_roll
	var boosting := false
	if p is FlightMech:
		var tun := (p as FlightMech).tuning
		boost_ref = maxf(tun.boost_speed, 1.0)
		cruise_ref = tun.cruise_speed
		roll_time = tun.dodge_time
		boosting = (p as FlightMech).boosting
	elif p.get("boosting") != null:
		boosting = p.get("boosting")
	var vel: Vector3 = p.velocity
	var local_v := global_basis.orthonormalized().inverse() * vel
	var spd := vel.length()
	var fast := clampf(spd / boost_ref, 0.0, 1.5)

	# Lean into motion: forward speed pitches the body toward horizontal (superhero pose),
	# sideways speed banks, diving pitches further.
	var fwd := -local_v.z / boost_ref
	var target := Vector2(
		-clampf(fwd, -0.3, 1.0) * 1.25 - maxf(0.0, -local_v.y / boost_ref) * 0.4 + maxf(0.0, local_v.y / boost_ref) * 0.2,
		-clampf(local_v.x / boost_ref, -1.0, 1.0) * 0.8)
	tilt = tilt.lerp(target, 1.0 - exp(-6.0 * dt))
	roll_t = move_toward(roll_t, 0.0, dt / maxf(roll_time, 0.05))
	var roll_extra := (1.0 - roll_t) * TAU * roll_dir if roll_t > 0.0 else 0.0
	flip_t = move_toward(flip_t, 0.0, dt * 2.8)
	spin_t = move_toward(spin_t, 0.0, dt * 3.2)
	slash_t = move_toward(slash_t, 0.0, dt * 6.0)
	kick_t = move_toward(kick_t, 0.0, dt * 5.0)
	burst_t = move_toward(burst_t, 0.0, dt * 3.0)
	gun_kick = move_toward(gun_kick, 0.0, dt * 14.0)
	hit_t = maxf(0.0, hit_t - dt)
	var he := 2.5 if hit_t > 0.0 else 0.0
	mat_body.emission_enabled = he > 0.0
	mat_body.emission_energy_multiplier = he
	var flip_extra := (1.0 - flip_t) * TAU if flip_t > 0.0 else 0.0
	var spin_extra := (1.0 - spin_t) * TAU if spin_t > 0.0 else 0.0
	var slash_twist := sin(slash_t * PI) * 0.6 * slash_dir
	body.rotation = Vector3(tilt.x + flip_extra, spin_extra + slash_twist, tilt.y - roll_extra)
	bob += dt
	body.position.y = sin(bob * 2.0) * 0.12 * (1.0 - clampf(fast, 0.0, 1.0))

	# Wings: spread wide when hovering, swept back like a jet at speed; flare on attacks.
	var flare := maxf(burst_t, clip_flare)
	var want_sweep := lerpf(-0.2, 0.62, clampf(fast, 0.0, 1.0)) - flare * 0.35
	sweep = lerpf(sweep, want_sweep, 1.0 - exp(-7.0 * dt))
	for i in wings.size():
		var sx := -1.0 if i == 0 else 1.0
		wings[i].rotation = Vector3(0.0, -sx * sweep, sx * (0.08 + flare * 0.25 - clampf(fast, 0.0, 1.0) * 0.06))
	var trail_k := clampf((spd - cruise_ref * 1.3) / maxf(boost_ref - cruise_ref, 1.0), 0.0, 1.0)
	for c in trails:
		c.strength = trail_k

	# Legs: dangle and sway when hovering; at speed they close up and trail straight
	# behind like a tail.
	for side in ["L", "R"]:
		var l: Dictionary = leg[side]
		var off := 0.0 if side == "L" else 1.2
		var sx := -1.0 if side == "L" else 1.0
		var hover := 1.0 - clampf(fast * 1.5, 0.0, 1.0)
		var hipn: Node3D = l["hip"]
		var kneen: Node3D = l["knee"]
		var hx := hover * (0.25 + sin(bob * 1.6 + off) * 0.12) - (1.0 - hover) * 0.12
		var kx := -hover * (0.55 + sin(bob * 1.6 + off) * 0.15) - (1.0 - hover) * 0.08
		var hz := (1.0 - hover) * 0.07 * -sx
		var lk := 1.0 - exp(-8.0 * dt)
		if kick_t > 0.0 and side == kick_side:
			var ext := sin(kick_t * PI)
			hx = lerpf(hx, 1.7, ext)
			kx = lerpf(kx, 0.0, ext)
			lk = 1.0 - exp(-40.0 * dt)
		hipn.rotation.x = lerpf(hipn.rotation.x, hx, lk)
		hipn.rotation.z = lerpf(hipn.rotation.z, hz, lk)
		kneen.rotation.x = lerpf(kneen.rotation.x, kx, lk)
	# Arms: guard by default; jab straight out; uppercut swings up; spike hammers down.
	spike_t = move_toward(spike_t, 0.0, dt * 3.5)
	for side in ["L", "R"]:
		var a: Dictionary = arm[side]
		var shn: Node3D = a["shoulder"]
		var eln: Node3D = a["elbow"]
		punch_t[side] = move_toward(punch_t[side], 0.0, dt * 5.0)
		var pt: float = punch_t[side]
		var srx := 0.55 + fast * 0.6
		var erx := 1.4 - fast * 0.6
		var srz := 0.0
		if pt > 0.0:
			var ext := sin(pt * PI)
			if punch_kind[side] == "upper":
				srx = lerpf(0.3, 2.7, 1.0 - pt)
				erx = lerpf(1.2, 0.1, ext)
			else:
				srx = lerpf(srx, 1.57, ext)
				erx = lerpf(erx, 0.0, ext)
		if spike_t > 0.0:
			srx = lerpf(0.4, 2.9, spike_t)
			erx = 0.2
			srz = (0.25 if side == "L" else -0.25)
		if slash_t > 0.0 and side == ("R" if slash_dir > 0.0 else "L"):
			# Blade-hand sweep across the body.
			srx = 1.5
			erx = 0.1
			srz = lerpf(-1.2, 1.2, 1.0 - slash_t) * (1.0 if side == "R" else -1.0)
		if side == "L" and gun_kick > 0.0 and pt <= 0.0 and spike_t <= 0.0:
			srx = 1.5 + gun_kick * 0.12
			erx = 0.05
		var k := 1.0 - exp(-(35.0 if pt > 0.0 or spike_t > 0.0 or slash_t > 0.0 or gun_kick > 0.0 else 12.0) * dt)
		shn.rotation.x = lerp_angle(shn.rotation.x, srx, k)
		shn.rotation.z = lerp_angle(shn.rotation.z, srz, k)
		eln.rotation.x = lerp_angle(eln.rotation.x, erx, k)

	_apply_clip(dt)

	# Thrusters + afterimage trail
	var thrust := clampf(0.25 + fast * 0.9 + (0.4 if boosting else 0.0) + burst_t, 0.0, 2.2)
	# Exhaust trails opposite to travel (not out of the backpack, which points up in the
	# superhero pose). Hovering, it blows down and back.
	var hover_dir := (global_basis.orthonormalized() * Vector3(0, -0.6, 1.0)).normalized()
	var trail_dir := -vel.normalized() if spd > 1.0 else hover_dir
	var plume := hover_dir.slerp(trail_dir, clampf(fast * 1.4, 0.0, 1.0)).normalized()
	for f in flames:
		f.visible = thrust > 0.3
		var L := (0.4 + thrust * 0.9) * (0.85 + randf() * 0.3)
		var y := -plume   # the flame cone runs along the node's -Y
		var ref := Vector3.UP if absf(y.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
		var x := y.cross(ref).normalized()
		var z := x.cross(y).normalized()
		f.global_basis = Basis(x, y * L, z)
	for g in calf_glows:
		g.scale = Vector3(1, 0.6 + thrust * 0.4, 1)
	trail_t -= dt
	if spd > cruise_ref * 1.6 and trail_t <= 0.0:
		trail_t = 0.045
		for n in nozzles:
			Game.flash(n.global_position, Color(palette["flame"].r, palette["flame"].g, palette["flame"].b, 0.45), 0.3, 0.14)
