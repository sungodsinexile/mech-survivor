class_name Wasp
extends Enemy
## Swarm drone. Circles you at range, telegraphs, fires a burst of slow bolts
## (close calls feed your tempo). Fragile: one fast hit kills it.

@export var preferred_range := 26.0
@export var burst_count := 3
@export var shot_gap := 0.14
@export var shot_speed := 55.0
@export var shot_damage := 50.0
@export var lead := 0.4
@export var telegraph_time := 0.5

var strafe_dir := 1.0
var strafe_t := 2.0
var fire_t := 3.0
var shots_left := 0
var shot_t := 0.0
var alt_offset := 6.0
var _eye: StandardMaterial3D
var _wings: Array[Node3D] = []


func _init() -> void:
	max_hp = 60.0
	armor = 0.0
	radius = 2.0
	move_speed = 18.0
	hud_color = Color(1.0, 0.8, 0.25)
	kind_name = "SWARM"


func _build() -> void:
	body_root.scale = Vector3.ONE * 1.7
	var shell := _flash_mat(Color(0.25, 0.23, 0.22))
	var stripe := Game.glow_mat(Color(1.0, 0.75, 0.15), 1.5)
	_box(Vector3(1.0, 0.8, 1.8), Vector3.ZERO, shell)
	_box(Vector3(1.02, 0.2, 0.5), Vector3(0, 0.05, 0.3), stripe)
	_box(Vector3(0.5, 0.4, 0.8), Vector3(0, -0.1, 1.1), shell)
	_eye = Game.glow_mat(Color(1.0, 0.25, 0.2), 2.0)
	var eye := _box(Vector3(0.5, 0.3, 0.2), Vector3(0, 0.05, -0.95), _eye)
	eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for sx in [-1.0, 1.0]:
		var w := Node3D.new()
		w.position = Vector3(0.55 * sx, 0.35, 0)
		body_root.add_child(w)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.4, 0.05, 0.6)
		mi.mesh = bm
		mi.position = Vector3(0.7 * sx, 0, 0)
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.8, 0.9, 1.0, 0.45)
		wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = wm
		w.add_child(mi)
		_wings.append(w)
	alt_offset = rng.randf_range(3.0, 12.0)
	strafe_dir = -1.0 if rng.randf() < 0.5 else 1.0
	fire_t = rng.randf_range(2.0, 5.0)


func _ai(dt: float) -> void:
	for i in _wings.size():
		_wings[i].rotation.z = sin(Time.get_ticks_msec() * 0.06 + i) * 0.5
	var p := Game.player() as FlightMech
	if not _engaged(p):
		var idle := _leash((home - global_position) * 0.5 + Vector3(sin(Time.get_ticks_msec() * 0.001 + home.x), 0.0, cos(Time.get_ticks_msec() * 0.0013 + home.z)) * 3.0)
		velocity = velocity.lerp(idle.limit_length(move_speed * 0.5), 1.0 - exp(-2.0 * dt))
		_move()
		return
	var to := p.global_position - global_position
	var dist := to.length()
	var flat := Vector3(to.x, 0.0, to.z)
	var fd := flat.length()
	var dirf := flat / fd if fd > 0.1 else Vector3.FORWARD
	var tangent := dirf.cross(Vector3.UP) * strafe_dir
	var radial := dirf * clampf((fd - preferred_range) * 0.15, -1.0, 1.0)
	var desired := (tangent * 0.8 + radial).normalized() * move_speed
	desired.y = clampf((p.global_position.y + alt_offset - global_position.y) * 0.8, -10.0, 10.0)
	# Keep apart from other enemies.
	for e in get_tree().get_nodes_in_group("enemy"):
		if e != self:
			var away: Vector3 = global_position - (e as Node3D).global_position
			var d := away.length()
			if d < 7.0 and d > 0.01:
				desired += away / d * (7.0 - d) * 2.0
	desired = _leash(desired)
	strafe_t -= dt
	if strafe_t <= 0.0:
		strafe_t = rng.randf_range(1.5, 4.0)
		if rng.randf() < 0.6:
			strafe_dir = -strafe_dir
	velocity = velocity.lerp(desired, 1.0 - exp(-3.0 * dt))
	_move()
	_face(p.global_position, dt)

	var telegraph := false
	if dist < 110.0:
		if shots_left == 0:
			fire_t -= dt * (0.25 if suppress > 0.0 else 1.0)
			telegraph = fire_t < telegraph_time
			if fire_t <= 0.0 and _los_to(p.global_position):
				shots_left = burst_count
				shot_t = 0.0
			elif fire_t <= 0.0:
				fire_t = 0.5
		if shots_left > 0:
			telegraph = true
			shot_t -= dt
			if shot_t <= 0.0:
				_shoot(p)
				shots_left -= 1
				shot_t = shot_gap
				if shots_left == 0:
					fire_t = rng.randf_range(2.5, 4.5)
	threat = 1.0 if telegraph else 0.0
	_eye.emission_energy_multiplier = lerpf(_eye.emission_energy_multiplier, 12.0 if telegraph else 2.0, 1.0 - exp(-12.0 * dt))


func _shoot(p: FlightMech) -> void:
	var m := global_position + (-body_root.global_basis.z) * 1.4
	var t := m.distance_to(p.global_position) / shot_speed
	var aim := p.global_position + p.velocity * t * lead
	var dir := (aim - m).normalized()
	var perp := dir.cross(Vector3.UP).normalized().rotated(dir, rng.randf() * TAU)
	dir = dir.rotated(perp, deg_to_rad(1.5) * rng.randf())
	Projectile.fire(get_tree().current_scene, m, dir * shot_speed, shot_damage, false, Color(1.0, 0.3, 0.22), 1.4, 0.0, 3.5)
	Game.flash(m, Color(1, 0.35, 0.25), 0.9, 0.08)
