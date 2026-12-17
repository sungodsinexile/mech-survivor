class_name FlightModel
extends Node3D
## Box-built flying mech, centered on the origin. Leans into its velocity (superhero
## pose at speed), barrel-rolls on dodge, punches, uppercuts, hammer-spikes, and
## leaves an afterimage trail when fast. Faces -Z.

var mat_body: StandardMaterial3D
var mat_dark: StandardMaterial3D
var mat_accent: StandardMaterial3D
var mat_glow: StandardMaterial3D
var mat_flame: StandardMaterial3D

var body: Node3D      # everything; tilted toward velocity
var torso: Node3D
var arm := {}
var leg := {}
var flames: Array[Node3D] = []
var nozzles: Array[Node3D] = []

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
var _gun_muzzle: Node3D
var bob := 0.0
var trail_t := 0.0


func _ready() -> void:
	mat_body = Game.standard_mat(Color(0.82, 0.84, 0.88), 0.4, 0.45)
	mat_dark = Game.standard_mat(Color(0.16, 0.17, 0.2), 0.4, 0.55)
	mat_accent = Game.standard_mat(Color(0.12, 0.55, 0.95), 0.3, 0.4)
	mat_glow = Game.glow_mat(Color(0.4, 0.95, 1.0), 5.0)
	mat_flame = StandardMaterial3D.new()
	mat_flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_flame.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat_flame.albedo_color = Color(0.45, 0.8, 1.0)
	_build()


func _node(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _build() -> void:
	body = _node(self, Vector3.ZERO)
	torso = _node(body, Vector3(0, 0.2, 0))
	_box(torso, Vector3(1.5, 1.2, 1.0), Vector3(0, 0.5, 0), mat_body)
	_box(torso, Vector3(1.0, 0.5, 0.2), Vector3(0, 0.55, -0.55), mat_accent)
	_box(torso, Vector3(0.9, 0.7, 0.8), Vector3(0, -0.35, 0), mat_dark)
	var head := _node(torso, Vector3(0, 1.4, -0.05))
	_box(head, Vector3(0.6, 0.5, 0.7), Vector3.ZERO, mat_body)
	_box(head, Vector3(0.5, 0.1, 0.05), Vector3(0, 0.02, -0.36), mat_glow)
	_box(head, Vector3(0.1, 0.35, 0.5), Vector3(0, 0.35, 0.05), mat_accent, Vector3(-0.4, 0, 0))
	# Wing-thrusters on the back
	for sx in [-1.0, 1.0]:
		var wing := _node(torso, Vector3(0.55 * sx, 0.7, 0.55))
		_box(wing, Vector3(0.25, 0.4, 1.4), Vector3(0.35 * sx, 0.2, 0.3), mat_dark, Vector3(0.5, 0.35 * sx, 0.5 * sx))
		_box(wing, Vector3(0.08, 0.3, 1.2), Vector3(0.55 * sx, 0.25, 0.4), mat_accent, Vector3(0.5, 0.35 * sx, 0.5 * sx))
		var nozzle := _node(wing, Vector3(0.1 * sx, -0.1, 0.5))
		_box(nozzle, Vector3(0.38, 0.38, 0.4), Vector3.ZERO, mat_body)
		var flame := _node(nozzle, Vector3.ZERO)
		var fm := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.2
		cyl.bottom_radius = 0.02
		cyl.height = 1.0
		cyl.radial_segments = 8
		fm.mesh = cyl
		fm.position = Vector3(0, -0.5, 0)
		fm.material_override = mat_flame
		fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.add_child(fm)
		flame.rotation.x = -PI * 0.5   # point backward (+Z)
		nozzles.append(nozzle)
		flames.append(flame)
	for side in ["L", "R"]:
		var sx := -1.0 if side == "L" else 1.0
		var sh := _node(torso, Vector3(0.98 * sx, 0.9, 0))
		_box(sh, Vector3(0.6, 0.5, 0.7), Vector3(0.1 * sx, 0.08, 0), mat_body)
		_box(sh, Vector3(0.62, 0.12, 0.72), Vector3(0.1 * sx, 0.3, 0), mat_accent)
		_box(sh, Vector3(0.36, 0.8, 0.4), Vector3(0, -0.45, 0), mat_dark)
		var elbow := _node(sh, Vector3(0, -0.85, 0))
		_box(elbow, Vector3(0.42, 0.8, 0.46), Vector3(0, -0.38, 0), mat_body)
		_box(elbow, Vector3(0.5, 0.42, 0.5), Vector3(0, -0.88, 0), mat_dark)   # fist
		arm[side] = {"shoulder": sh, "elbow": elbow}
		if side == "L":
			_box(elbow, Vector3(0.22, 0.22, 1.1), Vector3(-0.3, -0.6, -0.25), mat_dark)
			_gun_muzzle = _node(elbow, Vector3(-0.3, -0.6, -0.85))
		var hip := _node(body, Vector3(0.38 * sx, -0.25, 0))
		_box(hip, Vector3(0.42, 1.0, 0.5), Vector3(0, -0.45, 0), mat_body)
		var knee := _node(hip, Vector3(0, -0.95, 0))
		_box(knee, Vector3(0.38, 0.95, 0.46), Vector3(0, -0.45, 0.02), mat_dark)
		_box(knee, Vector3(0.44, 0.22, 0.8), Vector3(0, -0.95, -0.12), mat_body)
		_box(knee, Vector3(0.2, 0.5, 0.2), Vector3(0, -0.2, -0.28), mat_accent)
		leg[side] = {"hip": hip, "knee": knee}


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
func attack(m: String, tier: int) -> void:
	match m:
		"strike":
			punch(randi() % 2 + 1, tier >= 3)
		"slash":
			slash_t = 1.0
			slash_dir = -slash_dir
			if tier >= 2:
				spin()
		"slam":
			spike()
		"kick":
			kick_t = 1.0
			kick_side = "L" if kick_side == "R" else "R"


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


func _process(dt: float) -> void:
	var p := get_parent() as FlightMech
	if p == null:
		return
	var tun := p.tuning
	var vel := p.velocity
	var local_v := global_basis.inverse() * vel
	var spd := vel.length()
	var fast := clampf(spd / maxf(tun.boost_speed, 1.0), 0.0, 1.5)

	# Lean into motion: forward speed pitches the body toward horizontal (superhero pose),
	# sideways speed banks, diving pitches further.
	var fwd := -local_v.z / maxf(tun.boost_speed, 1.0)
	var target := Vector2(
		-clampf(fwd, -0.3, 1.0) * 1.2 - maxf(0.0, -local_v.y / tun.boost_speed) * 0.4 + maxf(0.0, local_v.y / tun.boost_speed) * 0.2,
		-clampf(local_v.x / tun.boost_speed, -1.0, 1.0) * 0.7)
	tilt = tilt.lerp(target, 1.0 - exp(-6.0 * dt))
	roll_t = move_toward(roll_t, 0.0, dt / maxf(tun.dodge_time, 0.05))
	var roll_extra := (1.0 - roll_t) * TAU * roll_dir if roll_t > 0.0 else 0.0
	flip_t = move_toward(flip_t, 0.0, dt * 2.8)
	spin_t = move_toward(spin_t, 0.0, dt * 3.2)
	slash_t = move_toward(slash_t, 0.0, dt * 6.0)
	kick_t = move_toward(kick_t, 0.0, dt * 5.0)
	burst_t = move_toward(burst_t, 0.0, dt * 3.0)
	gun_kick = move_toward(gun_kick, 0.0, dt * 14.0)
	var flip_extra := (1.0 - flip_t) * TAU if flip_t > 0.0 else 0.0
	var spin_extra := (1.0 - spin_t) * TAU if spin_t > 0.0 else 0.0
	var slash_twist := sin(slash_t * PI) * 0.6 * slash_dir
	body.rotation = Vector3(tilt.x + flip_extra, spin_extra + slash_twist, tilt.y - roll_extra)
	bob += dt
	body.position.y = sin(bob * 2.0) * 0.12 * (1.0 - clampf(fast, 0.0, 1.0))

	# Legs: dangle and sway when hovering, trail straight when fast.
	for side in ["L", "R"]:
		var l: Dictionary = leg[side]
		var off := 0.0 if side == "L" else 1.2
		var hover := 1.0 - clampf(fast * 1.5, 0.0, 1.0)
		var hipn: Node3D = l["hip"]
		var kneen: Node3D = l["knee"]
		var hx := hover * (0.25 + sin(bob * 1.6 + off) * 0.12) - (1.0 - hover) * 0.1
		var kx := -hover * (0.55 + sin(bob * 1.6 + off) * 0.15) - (1.0 - hover) * 0.15
		var lk := 1.0 - exp(-8.0 * dt)
		if kick_t > 0.0 and side == kick_side:
			var ext := sin(kick_t * PI)
			hx = lerpf(hx, 1.7, ext)
			kx = lerpf(kx, 0.0, ext)
			lk = 1.0 - exp(-40.0 * dt)
		hipn.rotation.x = lerpf(hipn.rotation.x, hx, lk)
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

	# Thrusters + afterimage trail
	var thrust := clampf(0.25 + fast * 0.9 + (0.4 if p.boosting else 0.0) + burst_t, 0.0, 2.2)
	for f in flames:
		f.visible = thrust > 0.3
		f.scale = Vector3(1, (0.5 + thrust * 1.6) * (0.85 + randf() * 0.3), 1)
	trail_t -= dt
	if spd > tun.cruise_speed * 1.6 and trail_t <= 0.0:
		trail_t = 0.03
		for n in nozzles:
			Game.flash(n.global_position, Color(0.4, 0.85, 1.0, 0.5), 0.35, 0.16)
