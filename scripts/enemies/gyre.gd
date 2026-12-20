class_name Gyre
extends Enemy
## GYRE: a small drone inside a spinning ring shield that lies flat around it.
## The ring blocks everything that comes at it from the side, gun included. Its
## poles glow: come at it from ABOVE or BELOW (a dive or a rise) and it pops.
##
## It tries to stay level with you, but its altitude lags, so a fast climb or dive
## gives you the angle. Its attack teaches the same axis: RING PULSE, a flat shock
## ring that sweeps outward in its own plane. Get above or below it, or dodge through.

@export var orbit_range := 34.0
@export var climb_rate := 9.0          # m/s it can change altitude: the lag you exploit
## Attacks closer than this to level (degrees) hit the ring.
@export var open_angle := 32.0
@export var pulse_windup := 1.2
@export var pulse_radius := 48.0
@export var pulse_time := 0.6
@export var pulse_thick := 3.5
@export var pulse_damage := 90.0

var ring: Node3D
var _ring_mat: StandardMaterial3D
var _pole_mat: StandardMaterial3D
var _wave: MeshInstance3D
var _wave_mat: StandardMaterial3D
var spin := 4.0
var strafe := 1.0
var pulse_cd := 3.0
var wind := -1.0
var wave_t := -1.0
var wave_y := 0.0
var wave_hit := false
var _block_msg_t := 0.0


func _init() -> void:
	tell_sound = true
	max_hp = 90.0
	radius = 1.8
	move_speed = 26.0
	engage_range = 200.0
	leash = 120.0
	hud_color = Color(0.35, 1.0, 0.85)
	kind_name = "GYRE"


func _build() -> void:
	var shell := _flash_mat(Color(0.2, 0.22, 0.26), 0.6)
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.3
	sm.height = 2.2
	core.mesh = sm
	core.material_override = shell
	body_root.add_child(core)
	# Glowing poles: the way in.
	_pole_mat = Game.glow_mat(Color(0.35, 1.0, 0.85), 3.0)
	for sy in [-1.0, 1.0]:
		var pole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.05 if sy > 0 else 0.55
		cm.bottom_radius = 0.55 if sy > 0 else 0.05
		cm.height = 0.9
		pole.mesh = cm
		pole.position = Vector3(0, 1.3 * sy, 0)
		pole.material_override = _pole_mat
		pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body_root.add_child(pole)
	var eye := _box(Vector3(0.7, 0.3, 0.2), Vector3(0, 0.1, -1.2), Game.glow_mat(Color(1.0, 0.3, 0.25), 3.0))
	eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The ring: always flat (world-horizontal), spinning. Not under body_root.
	ring = Node3D.new()
	add_child(ring)
	_ring_mat = Game.standard_mat(Color(0.75, 0.85, 0.9), 0.8, 0.25)
	_ring_mat.emission_enabled = true
	_ring_mat.emission = Color(0.35, 1.0, 0.85)
	_ring_mat.emission_energy_multiplier = 0.4
	var tm := TorusMesh.new()
	tm.inner_radius = 2.7
	tm.outer_radius = 3.5
	tm.rings = 24
	tm.ring_segments = 8
	var tor := MeshInstance3D.new()
	tor.mesh = tm
	tor.material_override = _ring_mat
	ring.add_child(tor)
	for i in 6:
		var a := TAU * i / 6.0
		var fin := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5, 1.1, 0.9)
		fin.mesh = bm
		fin.position = Vector3(cos(a), 0, sin(a)) * 3.1
		fin.rotation.y = -a
		fin.material_override = _ring_mat
		ring.add_child(fin)
	# The pulse wave: a flat ring, top-level, scaled out when it fires.
	_wave = MeshInstance3D.new()
	var wm := TorusMesh.new()
	wm.inner_radius = 0.92
	wm.outer_radius = 1.0
	wm.rings = 48
	wm.ring_segments = 4
	_wave.mesh = wm
	_wave_mat = StandardMaterial3D.new()
	_wave_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wave_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wave_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_wave_mat.albedo_color = Color(0.4, 1.0, 0.85, 0.8)
	_wave.material_override = _wave_mat
	_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wave.top_level = true
	_wave.visible = false
	add_child(_wave)
	strafe = -1.0 if rng.randf() < 0.5 else 1.0
	pulse_cd = rng.randf_range(2.5, 4.5)


## How steeply does the attacker come at it (degrees from level), by where they are
## and by where they're heading. Either steep enough counts.
func attack_angle(from: Vector3, mover_vel := Vector3.ZERO) -> float:
	var d := global_position - from
	var a := 0.0
	if d.length() > 0.1:
		a = rad_to_deg(asin(clampf(absf(d.normalized().y), 0.0, 1.0)))
	if mover_vel.length() > 8.0:
		a = maxf(a, rad_to_deg(asin(clampf(absf(mover_vel.normalized().y), 0.0, 1.0))))
	return a


func is_open_from(from: Vector3, mover_vel := Vector3.ZERO) -> bool:
	return attack_angle(from, mover_vel) >= open_angle


func _blocked(from: Vector3) -> void:
	Game.flash(global_position + (from - global_position).normalized() * 3.2, Color(0.5, 1.0, 0.9), 2.5, 0.12)
	_ring_mat.emission_energy_multiplier = 4.0
	spin = 14.0
	if _block_msg_t <= 0.0:
		_block_msg_t = 2.5
		Game.style_event.emit("RING — FROM ABOVE OR BELOW", 0.0)


func take_hit(dmg: float, knock_vel: Vector3, launch: bool) -> String:
	var p := Game.player() as FlightMech
	if p != null and not is_open_from(p.global_position, p.velocity):
		if not is_alive():
			return "none"
		_blocked(p.global_position)
		Sfx.play("clang", global_position)
		# It bats you off the ring.
		var away := (p.global_position - global_position)
		away.y = 0.0
		if away.length() > 0.1:
			p.velocity = away.normalized() * maxf(p.velocity.length() * 0.4, 20.0)
		return "clang"
	return super.take_hit(dmg, knock_vel, launch)


func take_damage(amount: float, from := Vector3.ZERO, knock := 0.0) -> void:
	if from != Vector3.ZERO and not is_open_from(from):
		_blocked(from)
		return
	super.take_damage(amount, from, knock)


func _ai(dt: float) -> void:
	_block_msg_t -= dt
	spin = lerpf(spin, 4.0 if wind < 0.0 else 18.0, 1.0 - exp(-2.0 * dt))
	ring.rotation.y += spin * dt
	ring.global_basis = Basis(Vector3.UP, ring.rotation.y)
	_ring_mat.emission_energy_multiplier = lerpf(_ring_mat.emission_energy_multiplier, 0.4 + maxf(wind, 0.0) / pulse_windup * 5.0, 1.0 - exp(-8.0 * dt))
	_update_wave(dt)
	var p := Game.player() as FlightMech
	threat = 0.0
	if not _engaged(p):
		velocity = velocity.lerp(_leash((home - global_position) * 0.4), 1.0 - exp(-2.0 * dt))
		_move()
		return
	var to := p.global_position - global_position
	var flat := Vector3(to.x, 0.0, to.z)
	var fd := flat.length()
	var dirf := flat / fd if fd > 0.1 else Vector3.FORWARD
	var desired := (dirf.cross(Vector3.UP) * strafe * 0.8 + dirf * clampf((fd - orbit_range) * 0.1, -1.0, 1.0)).normalized() * move_speed
	# Level with you, but only so fast.
	desired.y = clampf((p.global_position.y - global_position.y) * 2.0, -climb_rate, climb_rate)
	if wind >= 0.0:
		desired *= 0.2
	velocity = velocity.lerp(_leash(desired), 1.0 - exp(-3.0 * dt))
	_move()
	_face(p.global_position, dt, 5.0)
	pulse_cd -= dt
	if wind >= 0.0:
		wind += dt
		threat = clampf(wind / pulse_windup, 0.0, 1.0)
		if wind >= pulse_windup:
			wind = -1.0
			pulse_cd = rng.randf_range(4.0, 6.0)
			wave_t = 0.0
			wave_y = global_position.y
			wave_hit = false
			Sfx.play("ring_pulse", global_position)
			Game.flash(global_position, Color(0.4, 1.0, 0.85), 6.0, 0.2)
	elif pulse_cd <= 0.0 and to.length() < pulse_radius * 0.9:
		wind = 0.0


func _update_wave(dt: float) -> void:
	if wave_t < 0.0:
		_wave.visible = false
		return
	wave_t += dt
	var k := wave_t / pulse_time
	if k >= 1.0:
		wave_t = -1.0
		_wave.visible = false
		return
	var r := maxf(pulse_radius * k, 0.1)
	_wave.visible = true
	_wave.global_transform = Transform3D(Basis.from_scale(Vector3(r, pulse_thick * 2.0, r)), Vector3(global_position.x, wave_y, global_position.z))
	_wave_mat.albedo_color = Color(0.4, 1.0, 0.85, 0.85 * (1.0 - k))
	var p := Game.player() as FlightMech
	if wave_hit or p == null or not p.is_alive():
		return
	var off := p.global_position - Vector3(global_position.x, wave_y, global_position.z)
	var fd := Vector2(off.x, off.z).length()
	if absf(off.y) < pulse_thick + p.hit_radius() and absf(fd - r) < 3.0 + p.hit_radius():
		wave_hit = true
		if p.is_dodging():
			p.perfect_dodge(pulse_damage)
		else:
			p.take_damage(pulse_damage, Vector3(global_position.x, wave_y, global_position.z))


func _explode() -> void:
	_wave.visible = false
	super._explode()
