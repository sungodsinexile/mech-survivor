class_name MechModel
extends Node3D
## Graybox humanoid mech built from boxes, with procedural animation:
## walk cycle, boost "skate" crouch, lean into motion, landing squash, arms that
## aim at the crosshair, a blade swing, and thruster flames.
## Mech faces -Z; its right side is +X. About 4.6 m tall.

const HIP_HEIGHT := 2.4

var mat_body: StandardMaterial3D
var mat_dark: StandardMaterial3D
var mat_accent: StandardMaterial3D
var mat_glow: StandardMaterial3D
var mat_flame: StandardMaterial3D

var hips: Node3D
var legs_root: Node3D
var torso: Node3D
var leg := {}
var arm := {}
var nozzles: Array[Node3D] = []
var flames: Array[Node3D] = []

var phase := 0.0
var compress := 0.0
var lean := Vector2.ZERO
var leg_yaw := 0.0
var swing_t := {"L": 0.0, "R": 0.0}
var recoil_t := {"L": 0.0, "R": 0.0}
var burst_t := 0.0
var kick_t := 0.0


func _ready() -> void:
	mat_body = Game.standard_mat(Color(0.44, 0.47, 0.5), 0.55, 0.5)
	mat_dark = Game.standard_mat(Color(0.17, 0.18, 0.2), 0.4, 0.6)
	mat_accent = Game.standard_mat(Color(0.86, 0.46, 0.12), 0.2, 0.5)
	mat_glow = Game.glow_mat(Color(1.0, 0.58, 0.2), 5.0)
	mat_flame = StandardMaterial3D.new()
	mat_flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_flame.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat_flame.albedo_color = Color(0.45, 0.75, 1.0)
	_build()


func _node(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _build() -> void:
	hips = _node(self, Vector3(0, HIP_HEIGHT, 0))
	legs_root = _node(hips, Vector3.ZERO)
	_box(legs_root, Vector3(1.3, 0.45, 0.9), Vector3.ZERO, mat_dark)
	for side in ["L", "R"]:
		var sx := -1.0 if side == "L" else 1.0
		var hip := _node(legs_root, Vector3(0.58 * sx, -0.1, 0))
		_box(hip, Vector3(0.55, 1.15, 0.72), Vector3(0, -0.55, 0), mat_body)
		_box(hip, Vector3(0.6, 0.35, 0.2), Vector3(0, -0.35, -0.42), mat_accent)
		var knee := _node(hip, Vector3(0, -1.1, 0))
		_box(knee, Vector3(0.62, 0.42, 0.62), Vector3(0, 0, -0.12), mat_dark)
		_box(knee, Vector3(0.52, 1.15, 0.7), Vector3(0, -0.55, 0.05), mat_body)
		var ankle := _node(knee, Vector3(0, -1.05, 0))
		_box(ankle, Vector3(0.7, 0.26, 1.3), Vector3(0, -0.1, -0.18), mat_dark)
		leg[side] = {"hip": hip, "knee": knee, "ankle": ankle}

	torso = _node(hips, Vector3(0, 0.25, 0))
	_box(torso, Vector3(1.75, 1.15, 1.25), Vector3(0, 0.7, 0), mat_body)
	_box(torso, Vector3(2.05, 0.55, 1.15), Vector3(0, 1.4, 0.05), mat_body)
	_box(torso, Vector3(1.1, 0.7, 0.3), Vector3(0, 0.85, -0.7), mat_dark)
	_box(torso, Vector3(0.9, 0.12, 0.05), Vector3(0, 1.08, -0.86), mat_accent)
	var head := _node(torso, Vector3(0, 1.82, -0.1))
	_box(head, Vector3(0.78, 0.5, 0.9), Vector3.ZERO, mat_dark)
	_box(head, Vector3(0.62, 0.11, 0.05), Vector3(0, 0.02, -0.46), mat_glow)
	_box(head, Vector3(0.08, 0.6, 0.08), Vector3(0.3, 0.45, 0.2), mat_dark)
	# Backpack and thrusters
	_box(torso, Vector3(1.4, 1.0, 0.6), Vector3(0, 0.95, 0.88), mat_dark)
	for sx in [-1.0, 1.0]:
		var nozzle := _node(torso, Vector3(0.45 * sx, 0.55, 1.2))
		_box(nozzle, Vector3(0.42, 0.42, 0.4), Vector3.ZERO, mat_body)
		var flame := _node(nozzle, Vector3.ZERO)
		var fm := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.24
		cyl.bottom_radius = 0.02
		cyl.height = 1.0
		cyl.radial_segments = 8
		fm.mesh = cyl
		fm.position = Vector3(0, -0.5, 0)
		fm.material_override = mat_flame
		fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.add_child(fm)
		flame.visible = false
		nozzles.append(nozzle)
		flames.append(flame)

	for side in ["L", "R"]:
		var sx := -1.0 if side == "L" else 1.0
		var shoulder := _node(torso, Vector3(1.28 * sx, 1.3, 0))
		_box(shoulder, Vector3(0.85, 0.62, 0.95), Vector3(0.12 * sx, 0.12, 0), mat_body)
		_box(shoulder, Vector3(0.87, 0.14, 0.97), Vector3(0.12 * sx, 0.38, 0), mat_accent)
		_box(shoulder, Vector3(0.45, 1.0, 0.5), Vector3(0, -0.55, 0), mat_dark)
		var elbow := _node(shoulder, Vector3(0, -0.98, 0))
		_box(elbow, Vector3(0.52, 0.52, 1.1), Vector3(0, 0, -0.42), mat_body)
		var mount := _node(elbow, Vector3(0, -0.05, -0.95))
		arm[side] = {"shoulder": shoulder, "elbow": elbow, "mount": mount, "weapon": null, "muzzle": null, "blade": null}


## Swap the visible weapon on an arm.
func set_weapon(side: String, w: WeaponData) -> void:
	var a: Dictionary = arm[side]
	if a["weapon"] != null:
		(a["weapon"] as Node).queue_free()
	a["blade"] = null
	var root := _node(a["mount"], Vector3.ZERO)
	a["weapon"] = root
	if w == null:
		a["muzzle"] = root
		return
	var gm := Game.glow_mat(w.color, 3.0)
	var muzzle_z := -1.2
	match w.kind:
		"rifle":
			_box(root, Vector3(0.28, 0.32, 1.9), Vector3(0, 0, -0.75), mat_dark)
			_box(root, Vector3(0.2, 0.45, 0.35), Vector3(0, -0.3, -0.3), mat_body)
			_box(root, Vector3(0.05, 0.05, 0.6), Vector3(0.15, 0.1, -0.9), gm)
			muzzle_z = -1.75
		"smg":
			_box(root, Vector3(0.32, 0.34, 1.25), Vector3(0, 0, -0.45), mat_dark)
			_box(root, Vector3(0.4, 0.4, 0.4), Vector3(0, -0.32, -0.25), mat_accent)
			muzzle_z = -1.1
		"shotgun":
			_box(root, Vector3(0.5, 0.36, 1.45), Vector3(0, 0, -0.55), mat_dark)
			_box(root, Vector3(0.52, 0.12, 0.3), Vector3(0, 0.2, -1.15), mat_accent)
			muzzle_z = -1.3
		"launcher":
			var mi := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.32
			cyl.bottom_radius = 0.32
			cyl.height = 1.8
			mi.mesh = cyl
			mi.rotation.x = PI / 2.0
			mi.position = Vector3(0, 0.1, -0.6)
			mi.material_override = mat_body
			root.add_child(mi)
			_box(root, Vector3(0.7, 0.08, 0.08), Vector3(0, 0.1, -1.45), gm)
			muzzle_z = -1.55
		"blade":
			_box(root, Vector3(0.38, 0.38, 0.6), Vector3(0, 0, -0.2), mat_dark)
			_box(root, Vector3(0.4, 0.08, 0.1), Vector3(0, 0, -0.52), gm)
			var blade := _box(root, Vector3(0.1, 0.32, 3.2), Vector3(0, 0, -2.1), gm)
			blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			blade.visible = false
			a["blade"] = blade
			muzzle_z = -0.6
	var m := _node(root, Vector3(0, 0.05, muzzle_z))
	a["muzzle"] = m


func muzzle_position(side: String) -> Vector3:
	var m: Node3D = arm[side]["muzzle"]
	return m.global_position if m else global_position + Vector3.UP * 3.0


func recoil(side: String) -> void:
	recoil_t[side] = 1.0


func swing(side: String) -> void:
	swing_t[side] = 1.0


func land(strength: float) -> void:
	compress = maxf(compress, strength)


func jump_kick() -> void:
	kick_t = 1.0


func boost_burst() -> void:
	burst_t = 1.0


func _process(dt: float) -> void:
	var p := get_parent() as PlayerMech
	if p == null:
		return
	var vel := p.velocity
	var local_v := global_basis.inverse() * vel
	var hspeed := Vector2(local_v.x, local_v.z).length()
	var on_floor := p.is_on_floor()
	var walk_speed := maxf(p.s("walk_speed"), 1.0)
	var skating := on_floor and p.boosting and hspeed > walk_speed * 0.8

	# Lower body turns toward travel direction (walking backwards flips it).
	var target_leg_yaw := 0.0
	if hspeed > 1.0 and on_floor:
		var ang := atan2(-local_v.x, -local_v.z)
		if absf(ang) > deg_to_rad(105.0):
			ang = wrapf(ang + PI, -PI, PI)
		target_leg_yaw = clampf(ang, -1.1, 1.1)
	leg_yaw = lerp_angle(leg_yaw, target_leg_yaw, 1.0 - exp(-10.0 * dt))
	legs_root.rotation.y = leg_yaw

	# Gait
	var hip_x := {"L": 0.0, "R": 0.0}
	var knee_x := {"L": -0.12, "R": -0.12}
	var hip_z := {"L": 0.0, "R": 0.0}
	var drop := 0.0
	if not on_floor:
		var climbing := p.jump_boosting
		hip_x = {"L": 0.15 if climbing else 0.45, "R": 0.05 if climbing else 0.2}
		knee_x = {"L": -0.25 if climbing else -0.75, "R": -0.15 if climbing else -0.45}
		hip_z = {"L": -0.08, "R": 0.08}
	elif skating:
		hip_x = {"L": 0.32, "R": 0.12}
		knee_x = {"L": -0.62, "R": -0.42}
		hip_z = {"L": -0.14, "R": 0.14}
		drop = 0.32
	elif hspeed > 0.4:
		phase += dt * hspeed / 2.4 * PI
		var amp := clampf(hspeed / walk_speed, 0.0, 1.3) * 0.55
		var sgn := -1.0 if absf(atan2(-local_v.x, -local_v.z)) > deg_to_rad(105.0) else 1.0
		hip_x["L"] = sin(phase) * amp * sgn
		hip_x["R"] = -sin(phase) * amp * sgn
		knee_x["L"] = -0.12 - maxf(0.0, sin(phase + PI * 0.5 * sgn)) * amp * 1.3
		knee_x["R"] = -0.12 - maxf(0.0, -sin(phase + PI * 0.5 * sgn)) * amp * 1.3
		drop = absf(sin(phase)) * 0.1 * amp
	compress = move_toward(compress, 0.0, dt * 2.5)
	kick_t = move_toward(kick_t, 0.0, dt * 4.0)
	var crouch := compress + kick_t * 0.35
	for side in ["L", "R"]:
		var l: Dictionary = leg[side]
		var hx: float = hip_x[side] + crouch * 0.55
		var kx: float = knee_x[side] - crouch * 1.1
		var hipn: Node3D = l["hip"]
		var kneen: Node3D = l["knee"]
		var anklen: Node3D = l["ankle"]
		hipn.rotation.x = lerpf(hipn.rotation.x, hx, 1.0 - exp(-18.0 * dt))
		hipn.rotation.z = lerpf(hipn.rotation.z, hip_z[side], 1.0 - exp(-10.0 * dt))
		kneen.rotation.x = lerpf(kneen.rotation.x, kx, 1.0 - exp(-18.0 * dt))
		anklen.rotation.x = -(hipn.rotation.x + kneen.rotation.x) * (1.0 if on_floor else 0.5)
	hips.position.y = lerpf(hips.position.y, HIP_HEIGHT - drop - crouch * 0.55, 1.0 - exp(-16.0 * dt))

	# Lean into velocity (forward when fast, into turns), smoothed so it lags.
	var boost_top := maxf(p.s("boost_speed"), 1.0)
	var target_lean := Vector2(clampf(local_v.z / boost_top * 0.32, -0.32, 0.32), clampf(-local_v.x / boost_top * 0.28, -0.28, 0.28))
	burst_t = move_toward(burst_t, 0.0, dt * 3.0)
	target_lean.x -= burst_t * 0.18
	lean = lean.lerp(target_lean, 1.0 - exp(-6.0 * dt))
	var swing_amt: float = swing_t["L"] + swing_t["R"]
	var twist := 0.0
	if swing_t["L"] > 0.0:
		twist = sin(swing_t["L"] * PI) * -0.5
	elif swing_t["R"] > 0.0:
		twist = sin(swing_t["R"] * PI) * 0.5
	torso.rotation = Vector3(lean.x + p.rig.pitch * 0.25, twist, lean.y)

	# Arms aim at the crosshair point.
	for side in ["L", "R"]:
		var a: Dictionary = arm[side]
		var sh: Node3D = a["shoulder"]
		swing_t[side] = move_toward(swing_t[side], 0.0, dt * 3.2)
		recoil_t[side] = move_toward(recoil_t[side], 0.0, dt * 9.0)
		var dir_l: Vector3 = torso.global_basis.inverse() * (p.aim_point - sh.global_position).normalized()
		var rx := asin(clampf(dir_l.y, -1.0, 1.0))
		var ry := clampf(atan2(-dir_l.x, -dir_l.z), -0.6, 0.6)
		rx += recoil_t[side] * 0.22
		var st: float = swing_t[side]
		if st > 0.0:
			# Horizontal slash across the body.
			var sx := 1.0 if side == "L" else -1.0
			ry = lerpf(-1.3 * sx, 1.1 * sx, 1.0 - st)
			rx = 0.1
		sh.rotation.x = lerp_angle(sh.rotation.x, rx, 1.0 - exp(-(30.0 if st > 0.0 else 14.0) * dt))
		sh.rotation.y = lerp_angle(sh.rotation.y, ry, 1.0 - exp(-(30.0 if st > 0.0 else 14.0) * dt))
		if a["blade"] != null:
			(a["blade"] as Node3D).visible = st > 0.15

	# Thrusters: point back for horizontal boost, down for vertical.
	var th := 0.0
	if p.boosting and hspeed > 1.0:
		th = 0.7 + burst_t * 0.8
	var tv := 1.0 if p.jump_boosting else 0.0
	var amount := maxf(th, tv)
	var down_frac := tv / maxf(th + tv, 0.001)
	for i in flames.size():
		var f: Node3D = flames[i]
		f.visible = amount > 0.05
		if f.visible:
			var flick := 0.85 + randf() * 0.3
			f.scale = Vector3(1.0, (0.6 + amount * 1.8) * flick, 1.0)
			nozzles[i].rotation.x = lerpf(-PI * 0.5, -0.25, down_frac)
