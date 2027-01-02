class_name InterloperModel
extends Node3D
## The Interloper's body, posed entirely from code like the racers. Looks only: nothing here
## moves it along the road, hits anyone or starts an attack. Forward is -Z, feet are at y = 0.
##
##   go("ram")      move to a pose, with weight
##   snap("ram")    be in it at once
##
## A pose is a row of numbers in POSES. Anything a pose leaves out comes from BASE.
## Distances are metres, angles are radians. Left and right mirror unless a pose says otherwise.
## How it fits together: docs/INTERLOPER_MODEL.md

const SCENE := "res://art/interloper.glb"
const SIDES: Array[String] = ["L", "R"]
const STREAKS := 7000                       ## the most sparks in the air at once

const BASE := {
	"time": 0.9,                                # seconds to settle into this pose
	"hips": Vector3(0, 7.0, -2.0),              # the slew ring rides on top of this
	"hips_turn": 0.0, "hips_bank": 0.0,
	"turn": 0.0, "lean": -0.34, "bank": 0.0,    # upper body, on the slew ring
	"foot_L": Vector3(-6.6, 1.5, -5.4), "foot_R": Vector3(6.6, 1.5, 2.6),
	"toe_L": 0.0, "toe_R": 0.0, "splay": 0.14,
	"blade_L": Vector3(-11.0, 6.0, 0.8), "blade_R": Vector3(11.0, 6.0, 0.8),     # middle of each blade
	"tip_L": Vector3(0.72, 0.6, -0.1), "tip_R": Vector3(0.72, 0.6, -0.1),       # pitch, turn in, roll
	"elbow": 2.2,                               # higher sticks the elbows out further
	"engines": 0.0,                             # 0 apart, 1 closed up
	"tilt": 0.36,                               # engine nose, against the lean
	"cab": Vector3.ZERO, "cab_turn": 0.0, "cab_nod": 0.2,
	"boom": 0.0, "gun_turn": 0.0, "gun_nod": 0.3, "spin": 0.0,
	"mast": 0.1, "doors": 0.0, "lids": 0.0,
	"squint": 0.45, "eye": 1.0, "lamps": 1.0,
	"main": 0.6, "motors": 0.0, "calf": 0.3,    # flames
	"sparks": 1.0, "stride": 1.0, "shake": 0.0,
}

const POSES := {
	"parked": {"time": 1.6, "hips": Vector3(0, 5.3, 0.6), "lean": 0.0, "foot_L": Vector3(-4.6, 1.5, 3.4), "foot_R": Vector3(4.6, 1.5, 3.4),
		"blade_L": Vector3(-3.75, 7.72, -10.6), "blade_R": Vector3(3.75, 7.72, -10.6), "tip_L": Vector3(-0.02, 0.24, 0), "tip_R": Vector3(-0.02, 0.24, 0),
		"engines": 1.0, "tilt": 0.0, "cab": Vector3(0, -1.15, -1.2), "cab_nod": 0.1, "boom": 1.0, "gun_nod": 0.0, "mast": 0.0, "squint": 1.0, "eye": 0.0, "lamps": 0.0,
		"main": 0.0, "calf": 0.0, "sparks": 0.0, "stride": 0.0},
	"waking": {"time": 1.5, "hips": Vector3(0, 6.1, 0.2), "lean": -0.12, "foot_L": Vector3(-5.0, 1.5, 2.9), "foot_R": Vector3(5.0, 1.5, 2.9),
		"blade_L": Vector3(-7.0, 7.75, -9.6), "blade_R": Vector3(7.0, 7.75, -9.6), "tip_L": Vector3(-0.02, 0.5, 0), "tip_R": Vector3(-0.02, 0.5, 0),
		"engines": 0.25, "tilt": 0.1, "cab": Vector3(0, -0.5, -0.5), "cab_nod": 0.05, "boom": 0.45, "gun_nod": 0.1, "mast": 0.0, "squint": 0.8, "main": 0.2, "calf": 0.0, "sparks": 0.0, "stride": 0.0},
	"rearing": {"time": 0.75, "hips": Vector3(0, 9.6, 0.6), "lean": 0.3, "foot_L": Vector3(-5.6, 1.5, -1.8), "foot_R": Vector3(5.6, 1.5, 2.4),
		"blade_L": Vector3(-13.2, 21.5, -4.0), "blade_R": Vector3(13.2, 21.5, -4.0), "tip_L": Vector3(-0.42, 0.1, -0.42), "tip_R": Vector3(-0.42, 0.1, -0.42),
		"tilt": -0.1, "cab_nod": -0.32, "gun_nod": 0.05, "spin": 1.0, "doors": 1.0, "lids": 1.0, "mast": 0.0, "squint": 0.0, "main": 1.6, "motors": 0.7, "calf": 0.6, "sparks": 0.0, "stride": 0.0, "shake": 0.5},
	"cocked": {"time": 0.5, "hips": Vector3(0, 8.0, -0.6), "lean": 0.02, "blade_L": Vector3(-12.6, 13.0, -4.0), "blade_R": Vector3(12.6, 13.0, -4.0), "tip_L": Vector3(0.3, 0.1, -0.3), "tip_R": Vector3(0.3, 0.1, -0.3),
		"tilt": 0.0, "cab_nod": -0.1, "gun_nod": 0.1, "squint": 0.1, "main": 1.2, "calf": 0.6, "sparks": 1.4, "shake": 0.3},
	"planted": {"time": 0.28, "hips": Vector3(0, 6.4, -1.2), "lean": -0.4, "squint": 0.7, "main": 0.9, "sparks": 0.0, "stride": 0.0},
	"skating": {},
	"beside": {"time": 0.8, "turn": -0.5, "bank": -0.05, "cab_turn": -0.3, "gun_turn": -0.45, "gun_nod": 0.3, "spin": 1.0, "squint": 0.6,
		"blade_R": Vector3(11.0, 6.0, -0.4), "blade_L": Vector3(-10.8, 6.0, 1.2)},
	"facing": {"time": 1.3, "turn": PI, "lean": -0.16, "hips": Vector3(0, 7.6, -1.2), "blade_L": Vector3(-12.0, 7.0, -1.6), "blade_R": Vector3(12.0, 7.0, -1.6),
		"tip_L": Vector3(0.36, 0.1, -0.16), "tip_R": Vector3(0.36, 0.1, -0.16), "cab_nod": 0.1, "gun_nod": 0.15, "spin": 1.0, "lids": 1.0, "squint": 0.55, "tilt": 0.2, "main": 0.2, "calf": 0.5},
	"shutting": {"time": 0.55, "hips": Vector3(0, 6.8, -0.6), "lean": -0.2, "blade_L": Vector3(-8.6, 7.9, -8.6), "blade_R": Vector3(8.6, 7.9, -8.6),
		"tip_L": Vector3(0.06, 0.72, 0), "tip_R": Vector3(0.06, 0.72, 0), "engines": 0.45, "tilt": 0.2, "cab": Vector3(0, -0.7, -0.8), "boom": 0.5, "gun_nod": 0.2, "mast": 0.9, "doors": 0.5,
		"foot_L": Vector3(-5.0, 1.5, -2.6), "foot_R": Vector3(5.0, 1.5, 1.8), "squint": 0.9, "main": 0.8, "stride": 0.3},
	"ram": {"time": 0.45, "hips": Vector3(0, 5.9, 0.4), "lean": -0.1, "blade_L": Vector3(-3.75, 7.75, -10.9), "blade_R": Vector3(3.75, 7.75, -10.9),
		"tip_L": Vector3(-0.04, 0.34, 0), "tip_R": Vector3(-0.04, 0.34, 0), "engines": 1.0, "tilt": 0.1, "cab": Vector3(0, -1.15, -1.2), "cab_nod": 0.0, "boom": 1.0, "gun_nod": 0.05, "mast": 1.35,
		"doors": 1.0, "foot_L": Vector3(-3.9, 1.5, 1.2), "foot_R": Vector3(3.9, 1.5, 3.6), "squint": 1.0, "main": 2.2, "motors": 1.0, "calf": 1.0, "sparks": 2.0, "stride": 0.0, "shake": 1.0},
	"crashed": {"time": 0.35, "hips": Vector3(0.8, 7.4, 1.2), "hips_bank": -0.1, "lean": 0.3, "bank": -0.2, "turn": 0.35, "blade_L": Vector3(-12.4, 9.4, -4.2), "blade_R": Vector3(12.6, 7.5, -2.4),
		"tip_L": Vector3(0.5, 0.1, -0.5), "tip_R": Vector3(0.3, 0.2, -0.3), "foot_L": Vector3(-5.8, 1.9, -3.4), "foot_R": Vector3(5.6, 1.5, 4.8), "toe_L": 0.25,
		"cab_turn": 0.3, "cab_nod": -0.2, "gun_turn": 0.7, "gun_nod": 0.5, "mast": 0.45, "squint": 0.0, "main": 0.3, "calf": 0.0, "sparks": 1.6, "stride": 0.0},
	"beaten": {"time": 1.8, "hips": Vector3(0, 6.1, 0.2), "lean": -0.4, "bank": 0.08, "foot_L": Vector3(-5.2, 1.5, -3.4), "foot_R": Vector3(5.2, 1.5, 3.6),
		"blade_L": Vector3(-11.6, 5.0, -3.8), "blade_R": Vector3(11.6, 4.4, -3.0), "tip_L": Vector3(0.86, 0.4, -0.12), "tip_R": Vector3(1.0, 0.3, -0.2),
		"tilt": 0.0, "cab_nod": -0.18, "cab_turn": 0.12, "gun_turn": 1.0, "gun_nod": -0.1, "mast": 0.35, "squint": 0.15, "eye": 0.3, "main": 0.0, "calf": 0.0, "lamps": 0.35, "sparks": 0.0, "stride": 0.0},
}

const COLORS := {"shell": "e6e9ea", "hull": "3b3f56", "shade": "565c76", "dark": "2b2a3d", "steel": "757887", "sig": "e5462a", "glass": "0d0c16", "track": "1c1a28"}
const FINISH := {"shell": "lacquer", "hull": "lacquer", "shade": "lacquer", "sig": "lacquer", "dark": "machinery", "track": "machinery", "steel": "alloy"}

var pose := "skating"
var handed := 1.0                   ## 1 when the player is on its right, -1 on its left. Turns it the other way
var over := {}                      ## numbers that win over the pose, for example {"lids": 1.0}
## How many wrecks it has hit. Each one takes something off it.
const LOST := [["crate_R", "door_R"], ["engine_R_shell"], ["mast", "crate_L"], ["blade_L", "tilt_cyl_L"]]
var damage := 0:
	set(v):
		if v == damage: return
		damage = v
		if _part.is_empty(): return
		for i in LOST.size():
			for id: String in LOST[i]:
				var gone := piece(id)
				if gone: gone.visible = v <= i
## 0 to 1: lost in shadow. Everything but the lamps and the eye goes dark. For the reveal.
var shade := 0.0:
	set(v):
		shade = v
		_veil.albedo_color = Color(0.03, 0.02, 0.07, v)
		for m in _body:
			m.material_overlay = _veil if v > 0.01 else null
var _veil := StandardMaterial3D.new()
var _body: Array[MeshInstance3D] = []
var now := {}                       ## the numbers on show this frame
var worst_reach := 0.0              ## 1 means a limb is at full stretch. For tests
var piston_gap := 0.0               ## over 0 means a piston rod came out of its barrel. For tests

var _vel := {}
var _part: Dictionary[String, Node3D] = {}
var _rest: Dictionary[String, Vector3] = {}
var _at: Dictionary[String, Transform3D] = {}
var _len: Dictionary[String, float] = {}
var _mat := {}
var _main: Array[MeshInstance3D] = []
var _motors: Array[MeshInstance3D] = []
var _calf: Array[MeshInstance3D] = []
var _spray := MeshInstance3D.new()
var _clock := 0.0


func _ready() -> void:
	for k: String in COLORS:
		_mat[k] = Game.standard_mat(Color(COLORS[k]), 0.2, 0.55)
		if FINISH.has(k):
			_mat[k].set_meta("illustrated", FINISH[k])
	_mat["hot"] = Game.glow_mat(Color("ff8a3a"), 2.2)
	_mat["amber"] = Game.glow_mat(Color("ffb43d"), 2.5)
	_mat["throat"] = Game.glow_mat(Color("ff7a2a"), 2.5)
	_mat["iris"] = Game.glow_mat(Color("ff7a1e"), 2.0)
	_mat["eye"] = Game.glow_mat(Color("ffe9b8"), 5.0)
	var root: Node3D = (load(SCENE) as PackedScene).instantiate()
	add_child(root)
	for n: Node in root.find_children("*", "Node3D", true, false):
		if n is MeshInstance3D:
			var src := (n as MeshInstance3D).mesh.surface_get_material(0)
			n.material_override = _mat.get(src.resource_name, _mat["hull"])
			if src.resource_name in ["eye", "iris", "amber", "throat"]:
				n.set_meta("no_style", true)      # StyleDirector would freeze these at their first brightness
		else:
			_part[String(n.name)] = n
	_veil.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_veil.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for n: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if not n.has_meta("no_style"):
			_body.append(n)
	for k: String in _part:
		_rest[k] = _in_model(_part[k])
	for s in SIDES:
		for pair: Array in [["thigh_", "shin_"], ["shin_", "shoe_"], ["upperarm_", "forearm_"], ["forearm_", "blade_"]]:
			_len[pair[0] + s] = _rest[pair[0] + s].distance_to(_rest[pair[1] + s])
		_main.append(_flame(_part["nozzle_" + s], Vector3.ZERO, Vector3.BACK, 2.6))
		for x in [-0.72, 0.72]:
			_calf.append(_flame(_part["shin_" + s], Vector3(x, -3.5, 4.0), Vector3(0, -0.78, 0.62), 0.63))
	for i in 3:
		for j in 2:
			_motors.append(_flame(_part["torso"], Vector3(-2.85 + 2.85 * i, 12.6 + 1.875 * j, 5.6) - _rest["torso"], Vector3.BACK, 0.9))
	_part["driver"].hide()
	_spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spray.set_meta("no_style", true)
	_spray.mesh = _streak_mesh()
	_spray.material_override = ShaderMaterial.new()
	_spray.material_override.shader = preload("res://shaders/fx/scrape.gdshader")
	add_child(_spray)
	snap(pose)


## A joint, or one painted mesh of a joint, by name.
func piece(id: String) -> Node3D:
	return _part[id] if _part.has(id) else find_child(id, true, false) as Node3D


## Where a part is now, in the world.
func part(id: String) -> Node3D:
	return _part[id]


func _in_model(n: Node3D) -> Vector3:
	var p := Vector3.ZERO
	var at: Node = n
	while at != self:
		p = (at as Node3D).transform * p
		at = at.get_parent()
	return p


func _flame(parent: Node3D, at: Vector3, direction: Vector3, fat: float) -> MeshInstance3D:
	var f := MeshInstance3D.new()
	f.mesh = MachineFx.flame_mesh()
	f.material_override = MachineFx.exhaust_material()
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.extra_cull_margin = 30
	f.set_meta("no_style", true)
	parent.add_child(f)
	f.transform = Transform3D(Basis(Quaternion(Vector3.BACK, direction.normalized())), at)
	f.set_instance_shader_parameter("tint", Color("ff5729"))
	f.set_instance_shader_parameter("fat", fat)
	f.set_instance_shader_parameter("seed", fposmod(get_instance_id() * 0.13 + at.x, 1.0))
	return f


# ------------------------------------------------------------------ poses
func goal(id: String) -> Dictionary:
	var g := BASE.duplicate()
	g.merge(POSES[id], true)
	g.merge(over, true)
	for k: String in ["turn", "cab_turn", "gun_turn"]:
		if id != "facing" or k != "turn":
			g[k] *= handed
	return g


func go(id: String) -> void:
	pose = id


func snap(id: String) -> void:
	pose = id
	now = goal(id)
	_vel.clear()
	_solve()


func _physics_process(dt: float) -> void:
	if not Game.ui_open:
		advance(dt)


## Every number chases its goal like a heavy thing on a damper: slow to start, no bounce.
func advance(dt: float) -> void:
	_clock += dt
	var g := goal(pose)
	var w := 4.6 / maxf(0.05, float(g["time"]))
	var h := minf(dt, 0.05)
	for k: String in g:
		if k == "time":
			continue
		var v: Variant = _vel.get(k, g[k] * 0.0)
		var off: Variant = now[k] - g[k]
		var push: Variant = (v + off * w) * h
		var fade := exp(-w * h)
		_vel[k] = (v - push * w) * fade
		now[k] = g[k] + (off + push) * fade
	_solve()


# ------------------------------------------------------------------ placing the parts
func _place(part: String, t: Transform3D) -> void:
	_at[part] = t
	_part[part].transform = t


## Two bones and a hinge. `pole` is the way the joint bends.
func _limb(a: String, b: String, root: Vector3, tip: Vector3, pole: Vector3) -> void:
	var la := _len[a]
	var lb := _len[b]
	var to := tip - root
	worst_reach = maxf(worst_reach, to.length() / (la + lb))
	var d := clampf(to.length(), absf(la - lb) + 0.05, la + lb - 0.02)
	var dir := to.normalized()
	var side := dir.cross(pole).normalized()
	var out := side.cross(dir)
	var c := (la * la + d * d - lb * lb) / (2.0 * la * d)
	var mid := root + dir * la * c + out * la * sqrt(maxf(0.0, 1.0 - c * c))
	_place(a, Transform3D(_hinge(_bone(a), mid - root, side), root))
	_place(b, Transform3D(_hinge(_bone(b), root + dir * d - mid, side), mid))


func _bone(a: String) -> Vector3:
	var s := a.right(1)
	var end: String = {"thigh_": "shin_", "shin_": "shoe_", "upperarm_": "forearm_", "forearm_": "blade_"}[a.left(-1)]
	return _rest[end + s] - _rest[a]


func _hinge(rest: Vector3, dir: Vector3, side: Vector3) -> Basis:
	var r := rest.normalized()
	var d := dir.normalized()
	var x := side.slide(d).normalized()
	return Basis(x, d, x.cross(d)) * Basis(Vector3.RIGHT, r, Vector3.RIGHT.cross(r)).inverse()


func _child(part: String, turn: Basis, shift := Vector3.ZERO) -> void:
	var parent := String(_part[part].get_parent().name)
	_part[part].transform = Transform3D(turn, _rest[part] - _rest[parent] + shift)


## Barrel and rod look at each other, whatever the two bones are doing.
func _piston(id: String, a: String, b: String) -> void:
	var ca := id.replace("*", "cyl")
	var cb := id.replace("*", "rod")
	var pa := _at[a] * (_rest[ca] - _rest[a])
	var pb := _at[b] * (_rest[cb] - _rest[b])
	var look := Basis.looking_at(pb - pa, _at[a].basis.x.cross(pb - pa))
	_part[ca].transform = _at[a].affine_inverse() * Transform3D(look, pa)
	_part[cb].transform = _at[b].affine_inverse() * Transform3D(look, pb)
	var reach: float = {"arm": 7.2, "til": 5.47, "kne": 5.55}[id.left(3)]
	piston_gap = maxf(piston_gap, pa.distance_to(pb) - reach)


func _solve() -> void:
	worst_reach = 0.0
	piston_gap = -99.0
	var n := now
	var beat: float = sin(_clock * 2.1) * n["stride"]
	var rattle := Vector3(sin(_clock * 71.0), sin(_clock * 83.0 + 1.0), 0) * 0.05 * float(n["shake"])
	# hips, then the slew ring on top of them
	var hips := Transform3D(Basis(Vector3.UP, n["hips_turn"]) * Basis(Vector3.RIGHT, float(n["lean"]) * 0.4 * cos(float(n["turn"]))) * Basis(Vector3.BACK, float(n["hips_bank"]) + beat * 0.03), n["hips"] + Vector3(beat * 0.35, -absf(beat) * 0.2, 0) + rattle)
	_place("pelvis", hips)
	var ring := hips * Transform3D(Basis(Vector3.UP, n["turn"]), _rest["torso"] - _rest["pelvis"])
	var torso := ring * Transform3D(Basis(Vector3.BACK, float(n["bank"]) - beat * 0.05) * Basis(Vector3.RIGHT, float(n["lean"]) * 0.6), Vector3.ZERO)
	_place("torso", torso)
	var on := func(part: String) -> Vector3: return torso * (_rest[part] - _rest["torso"])
	# the blades follow the slew ring but not the lean, so they stay on the road
	var flat := Transform3D(Basis(Vector3.UP, float(n["hips_turn"]) + float(n["turn"])), Vector3(ring.origin.x, 0, ring.origin.z)) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 2.0))
	var shut: float = n["engines"]
	for i in 2:
		var s := SIDES[i]
		var x := i * 2.0 - 1.0
		var foot: Vector3 = n["foot_" + s] + Vector3(0, 0, beat * x * 0.9)
		_limb("thigh_" + s, "shin_" + s, hips * (_rest["thigh_" + s] - _rest["pelvis"]), foot, Vector3(x * 0.25, 0.1, -1))
		_place("shoe_" + s, Transform3D(Basis(Vector3.UP, -x * float(n["splay"])) * Basis(Vector3.RIGHT, n["toe_" + s]), foot))
		var tip: Vector3 = n["tip_" + s]
		var blade := flat * Transform3D(Basis(Vector3.UP, -x * tip.y) * Basis(Vector3.RIGHT, tip.x) * Basis(Vector3.BACK, -x * tip.z), n["blade_" + s])
		blade = blade.translated_local(Vector3(0, 0, 2.1))      # from the middle of the blade to the wrist
		blade.origin += rattle
		var e: float = n["elbow"]
		_limb("upperarm_" + s, "forearm_" + s, on.call("upperarm_" + s), blade.origin, torso.basis * Vector3(x * e, 0.45, 0.3))
		_place("blade_" + s, blade)
		_piston("arm_*_" + s, "upperarm_" + s, "forearm_" + s)
		_piston("tilt_*_" + s, "forearm_" + s, "blade_" + s)
		_piston("knee_*_" + s, "thigh_" + s, "shin_" + s)
		# engine carriages run in along the rail, and the engines rack back to clear the cab
		var inward := Vector3(-x * 2.93 * shut, 0, 0)
		_place("slide_" + s, torso * Transform3D(Basis.IDENTITY, _rest["slide_" + s] - _rest["torso"] + inward))
		_place("engine_" + s, torso * Transform3D(Basis(Vector3.RIGHT, n["tilt"]), _rest["engine_" + s] - _rest["torso"] + inward + Vector3(0, 0, 3.7 * shut)))
		_child("door_" + s, Basis(Vector3.UP, x * 2.0 * float(n["doors"])))
		_child("lid_" + s, Basis(Vector3.BACK, -x * 1.9 * float(n["lids"])))
	_place("cab", torso * Transform3D(Basis(Vector3.UP, n["cab_turn"]) * Basis(Vector3.RIGHT, n["cab_nod"]), _rest["cab"] - _rest["torso"] + n["cab"]))
	_child("neck", Basis(Vector3.RIGHT, (n["cab"] as Vector3).z * 0.35), Vector3(0, (n["cab"] as Vector3).y * 0.6, 0))
	_child("mast", Basis(Vector3.RIGHT, n["mast"]))
	var fold: float = n["boom"]
	_child("boom1", Basis(Vector3.RIGHT, 0.95 * fold))
	_child("boom2", Basis(Vector3.RIGHT, -0.95 * fold))
	_child("gun", Basis(Vector3.UP, float(n["gun_turn"]) * (1.0 - fold)) * Basis(Vector3.RIGHT, float(n["gun_nod"]) * (1.0 - fold)))
	_child("barrels", Basis(Vector3.BACK, _clock * 22.0 * float(n["spin"])))
	# the eye
	var lid: float = n["squint"]
	_child("lid_up", Basis.IDENTITY, Vector3.DOWN * lid * 1.43)
	_child("lid_dn", Basis.IDENTITY, Vector3.UP * lid * 0.77)
	_mat["eye"].emission_energy_multiplier = 5.0 * float(n["eye"])
	_mat["eye"].albedo_color = Color("ffe9b8") * clampf(float(n["eye"]), 0.06, 1.0)
	_mat["iris"].emission_energy_multiplier = 2.0 * float(n["eye"])
	_mat["iris"].albedo_color = Color("ff7a1e") * clampf(float(n["eye"]), 0.06, 1.0)
	_mat["amber"].emission_energy_multiplier = 2.5 * float(n["lamps"])
	_mat["amber"].albedo_color = Color("ffb43d") * (0.35 + 0.65 * float(n["lamps"]))
	var heat := clampf(float(n["main"]) * 3.0, 0.0, 1.0)
	_mat["throat"].emission_energy_multiplier = 2.5 * heat
	_mat["throat"].albedo_color = Color("0d0c16").lerp(Color("ff7a2a"), heat)
	_burn(_main, n["main"], 15.0)
	if damage >= 2: _main[1].set_instance_shader_parameter("reach", 15.0 * float(n["main"]) * (0.3 + 0.25 * sin(_clock * 31.0) * sin(_clock * 13.0)))
	_burn(_motors, n["motors"], 13.0)
	_burn(_calf, n["calf"], 8.0)
	_sparks(n["sparks"])


func _burn(set_of: Array[MeshInstance3D], much: float, reach: float) -> void:
	for f in set_of:
		f.visible = much > 0.25
		f.set_instance_shader_parameter("reach", reach * much)
		f.set_instance_shader_parameter("drive", clampf(much, 0.2, 1.0))


## Steel dragged over the road. One mesh of loose streaks that the shader throws from wherever
## the blade teeth and the heels are touching. See shaders/fx/scrape.gdshader.
func _sparks(much: float) -> void:
	var from := PackedVector4Array()
	if much > 0.05:
		for i in 2:
			var s := SIDES[i]
			var x := i * 2.0 - 1.0
			var heel := _at["shoe_" + s].origin
			from.append(Vector4(heel.x, 0.1, heel.z + 2.6, x * 0.35))
			for k in (5 if _part["blade_" + s].visible else 0):
				var tooth := _at["blade_" + s] * Vector3(-3.3 + k * 1.65, -7.35, -3.6)
				if tooth.y < 1.1:
					from.append(Vector4(tooth.x, 0.1, tooth.z, x))
	_spray.visible = not from.is_empty()
	var m: ShaderMaterial = _spray.material_override
	m.set_shader_parameter("count", from.size())
	m.set_shader_parameter("amount", clampf(much * 0.5, 0.0, 1.0))
	m.set_shader_parameter("power", 1.0 + 0.2 * maxf(0.0, much - 1.0))
	from.resize(12)
	m.set_shader_parameter("source", from)


static var _streaks: ArrayMesh
## Each streak is two thin crossed blades. UV2 is its own random number, UV which corner this is.
static func _streak_mesh() -> ArrayMesh:
	if _streaks != null:
		return _streaks
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in STREAKS:
		for cross in 2:
			for corner in 3:
				st.set_uv(Vector2(corner, cross))
				st.set_uv2(Vector2((i + 0.5) / STREAKS, 0))
				st.add_vertex(Vector3.ZERO)
	_streaks = st.commit()
	_streaks.custom_aabb = AABB(Vector3(-45, -1, -20), Vector3(90, 26, 80))
	return _streaks
