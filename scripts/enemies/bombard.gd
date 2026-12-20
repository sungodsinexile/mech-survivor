class_name Bombard
extends Enemy
## BOMBARD: the swarm drone's big sibling. A slow, heavy box with missile racks on
## its flanks. A damage sponge: it barely gets knocked back, so you stay on it, and
## the gun's BROKEN finisher is the efficient way to bring it down.
## Every few seconds it LOCKS ON (racks open, a red lock tone: the warning sound),
## then fires a salvo of homing missiles. See Missile for the answers.

@export var preferred_range := 95.0
@export var lock_time := 1.3
@export var salvo := 4
@export var salvo_gap := 0.16
@export var missile_damage := 70.0
@export var cooldown := 6.5
@export var knock_resist := 0.15

var fire_cd := 3.0
var lock := -1.0
var to_fire := 0
var fire_t := 0.0
var strafe := 1.0
var _racks: Array[Node3D] = []
var _lights: StandardMaterial3D
var _eye: StandardMaterial3D
var fired := 0


func _init() -> void:
	tell_sound = true
	max_hp = 900.0
	radius = 5.2
	move_speed = 10.0
	engage_range = 260.0
	leash = 150.0
	hud_color = Color(1.0, 0.65, 0.2)
	kind_name = "BOMBARD"


func _build() -> void:
	body_root.scale = Vector3.ONE * 4.2
	var shell := _flash_mat(Color(0.25, 0.23, 0.22))
	var stripe := Game.glow_mat(Color(1.0, 0.75, 0.15), 1.5)
	var dark := Game.standard_mat(Color(0.13, 0.13, 0.14), 0.5, 0.6)
	_box(Vector3(1.3, 1.0, 2.0), Vector3.ZERO, shell)
	_box(Vector3(1.32, 0.22, 0.6), Vector3(0, 0.1, 0.3), stripe)
	_box(Vector3(1.0, 0.3, 1.6), Vector3(0, 0.62, 0.1), dark)          # armored deck
	_box(Vector3(0.7, 0.5, 0.8), Vector3(0, -0.1, 1.25), shell)
	_eye = Game.glow_mat(Color(1.0, 0.25, 0.2), 2.0)
	var eye := _box(Vector3(0.7, 0.32, 0.15), Vector3(0, 0.05, -1.05), _eye)
	eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lights = Game.glow_mat(Color(1.0, 0.25, 0.15), 1.0)
	for sx in [-1.0, 1.0]:
		# A rack on each flank: hinged at the top, swings out to fire.
		var rack := Node3D.new()
		rack.position = Vector3(0.68 * sx, 0.35, 0.0)
		body_root.add_child(rack)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.36, 0.7, 1.3)
		mi.mesh = bm
		mi.position = Vector3(0.18 * sx, -0.3, 0)
		mi.material_override = dark
		rack.add_child(mi)
		for r in 2:
			for c in 2:
				var tube := MeshInstance3D.new()
				var tb := BoxMesh.new()
				tb.size = Vector3(0.12, 0.12, 0.05)
				tube.mesh = tb
				tube.position = Vector3(0.18 * sx + (c - 0.5) * 0.15, -0.15 - r * 0.28, -0.66)
				tube.material_override = _lights
				tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				rack.add_child(tube)
		_racks.append(rack)
	strafe = -1.0 if rng.randf() < 0.5 else 1.0
	fire_cd = rng.randf_range(2.0, 4.0)


## A sponge: it takes the damage, barely the knockback. Only a kill (or BROKEN) launches it.
func take_hit(dmg: float, knock_vel: Vector3, launch: bool) -> String:
	var was_broken := broken
	var res := super.take_hit(dmg, knock_vel * (1.0 if was_broken else knock_resist), launch and (was_broken or dmg >= hp))
	if res == "hit" and not was_broken:
		knock_t = minf(knock_t, 0.15)
	return res


func launched() -> bool:
	return knock_t > 0.0 and velocity.length() > 10.0 and (dying or knock_t > 0.5)


func _ai(dt: float) -> void:
	var p := Game.player() as FlightMech
	threat = 0.0
	var open := 0.0
	if not _engaged(p):
		velocity = velocity.lerp(_leash((home - global_position) * 0.2), 1.0 - exp(-1.0 * dt))
		_move()
		_set_racks(0.0, dt)
		return
	var to := p.aim_center() - global_position
	var flat := Vector3(to.x, 0.0, to.z)
	var fd := flat.length()
	var dirf := flat / fd if fd > 0.1 else Vector3.FORWARD
	var desired := (dirf.cross(Vector3.UP) * strafe * 0.6 + dirf * clampf((fd - preferred_range) * 0.05, -1.0, 1.0)) * move_speed
	desired.y = clampf((p.global_position.y + 18.0 - global_position.y) * 0.4, -6.0, 6.0)
	velocity = velocity.lerp(_leash(desired), 1.0 - exp(-1.5 * dt))
	_move()
	_face(p.global_position, dt, 2.0)
	fire_cd -= dt * (2.0 if Game.painted() else 1.0) * (1.0 / (1.0 + suppress))
	if to_fire > 0:
		open = 1.0
		threat = 1.0
		fire_t -= dt
		if fire_t <= 0.0:
			fire_t = salvo_gap
			to_fire -= 1
			var rack: Node3D = _racks[to_fire % 2]
			var m := rack.global_position + (-body_root.global_basis.z) * 2.5
			var out := (rack.global_position - global_position).normalized()
			Missile.launch(get_tree().current_scene, m, (out + Vector3.UP * 0.8 - body_root.global_basis.z * 0.4).normalized(), missile_damage)
			fired += 1
			Game.flash(m, Color(1.0, 0.5, 0.25), 2.5, 0.12)
			if to_fire == 0:
				fire_cd = cooldown
	elif lock >= 0.0:
		lock += dt
		open = clampf(lock / lock_time, 0.0, 1.0)
		threat = open
		if lock >= lock_time:
			lock = -1.0
			if _los_to(p.aim_center()):
				to_fire = salvo
				fire_t = 0.0
			else:
				fire_cd = 1.0
	elif fire_cd <= 0.0 and to.length() < engage_range and _los_to(p.aim_center()):
		lock = 0.0
	_set_racks(open, dt)
	_lights.emission_energy_multiplier = 1.0 + open * 9.0 * (0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.03))
	_eye.emission_energy_multiplier = 2.0 + open * 10.0


func _set_racks(open: float, dt: float) -> void:
	for i in _racks.size():
		var sx := -1.0 if i == 0 else 1.0
		_racks[i].rotation.z = lerpf(_racks[i].rotation.z, sx * open * 0.9, 1.0 - exp(-8.0 * dt))
