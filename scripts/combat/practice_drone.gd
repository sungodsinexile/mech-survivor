class_name PracticeDrone
extends CharacterBody3D
## Practice enemy: hovers, circles at range, telegraphs (eye flares), then fires
## a burst of slow rounds you can boost out of the way of. Respawns after dying
## and sometimes drops salvage.

@export var max_hp := 150.0
@export var aggressive := true
@export var engage_range := 75.0
@export var preferred_range := 26.0
@export var hover_height := 7.0
@export var move_speed := 12.0
@export var burst_interval := 2.4
@export var burst_count := 3
@export var shot_gap := 0.16
@export var shot_speed := 48.0
@export var shot_damage := 40.0
@export var shot_spread_deg := 1.2
## 0 = aim where you are, 1 = full lead. Partial lead means boosting sideways dodges.
@export var lead := 0.5
@export var telegraph_time := 0.6
@export var respawn_time := 7.0
@export var drop_chance := 0.4

var hp := 150.0
var home := Vector3.ZERO
var alive := true
var engaged := false
var strafe_dir := 1.0
var strafe_t := 2.0
var fire_t := 2.0
var shots_left := 0
var shot_t := 0.0
var flash_t := 0.0
var bob_t := 0.0
## Yanked by a tether: tumbling, can't steer or shoot.
var stun_t := 0.0
var rng := RandomNumberGenerator.new()

var _body: Node3D
var _ring: Node3D
var _eye_mat: StandardMaterial3D
var _body_mat: StandardMaterial3D
var _muzzle: Node3D


func _ready() -> void:
	add_to_group("enemy")
	add_to_group("damageable")
	collision_layer = Game.LAYER_ENEMY
	collision_mask = Game.LAYER_WORLD
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.4
	cs.shape = sh
	add_child(cs)
	_build_visual()
	home = global_position
	hp = max_hp
	rng.randomize()
	fire_t = burst_interval * rng.randf_range(0.6, 1.2)
	bob_t = rng.randf() * 10.0


func _build_visual() -> void:
	_body = Node3D.new()
	add_child(_body)
	_body_mat = Game.standard_mat(Color(0.3, 0.27, 0.25), 0.5, 0.5)
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.15
	sm.height = 2.1
	core.mesh = sm
	core.material_override = _body_mat
	_body.add_child(core)
	for sx in [-1.0, 1.0]:
		var pod := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5, 0.7, 1.6)
		pod.mesh = bm
		pod.position = Vector3(1.3 * sx, 0, 0.1)
		pod.material_override = Game.standard_mat(Color(0.75, 0.62, 0.15), 0.3, 0.6)
		_body.add_child(pod)
	_eye_mat = Game.glow_mat(Color(1.0, 0.25, 0.2), 2.0)
	var eye := MeshInstance3D.new()
	var em := SphereMesh.new()
	em.radius = 0.38
	em.height = 0.76
	eye.mesh = em
	eye.position = Vector3(0, 0.1, -1.0)
	eye.material_override = _eye_mat
	_body.add_child(eye)
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0, 0.1, -1.5)
	_body.add_child(_muzzle)
	_ring = Node3D.new()
	add_child(_ring)
	var tm := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.5
	torus.outer_radius = 1.75
	tm.mesh = torus
	tm.material_override = Game.standard_mat(Color(0.2, 0.2, 0.22), 0.6, 0.4)
	_ring.add_child(tm)


func is_alive() -> bool:
	return alive


func aim_center() -> Vector3:
	return global_position


func hit_radius() -> float:
	return 1.4


func _physics_process(dt: float) -> void:
	if not alive:
		return
	bob_t += dt
	flash_t = maxf(0.0, flash_t - dt)
	_body_mat.emission_enabled = flash_t > 0.0
	_body_mat.emission = Color.WHITE
	_body_mat.emission_energy_multiplier = 2.0
	_ring.rotation.x += dt * 1.3
	_ring.rotation.z += dt * 0.7

	if stun_t > 0.0:
		stun_t -= dt
		shots_left = 0
		_eye_mat.emission_energy_multiplier = 0.5
		_body.rotation.z += dt * 9.0
		velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-1.5 * dt))
		move_and_slide()
		return
	var player := Game.player() as PlayerMech
	var to := Vector3.ZERO
	var dist := INF
	if player != null and player.is_alive():
		to = player.aim_center() - global_position
		dist = to.length()
		if not engaged and dist < engage_range and _los(player.aim_center()):
			engaged = true
		elif engaged and dist > engage_range * 1.6:
			engaged = false
	else:
		engaged = false

	var desired := Vector3.ZERO
	if engaged:
		var flat := Vector3(to.x, 0.0, to.z)
		var fd := flat.length()
		var dirf := flat / fd if fd > 0.1 else Vector3.FORWARD
		var tangent := dirf.cross(Vector3.UP) * strafe_dir
		var radial := dirf * clampf((fd - preferred_range) * 0.25, -1.0, 1.0)
		desired = (tangent * 0.9 + radial).normalized() * move_speed
		strafe_t -= dt
		if strafe_t <= 0.0:
			strafe_dir = -strafe_dir if rng.randf() < 0.7 else strafe_dir
			strafe_t = rng.randf_range(1.5, 3.5)
	else:
		var to_home := home - global_position
		to_home.y = 0.0
		desired = to_home.limit_length(1.0) * move_speed * 0.4
		desired += Vector3(sin(bob_t * 0.4), 0.0, cos(bob_t * 0.3)) * 2.0

	var target_y := _ground_y() + hover_height + sin(bob_t * 1.7) * 0.6
	if engaged and player != null:
		target_y = maxf(target_y, player.global_position.y + 5.0)
	desired.y = clampf((target_y - global_position.y) * 1.5, -8.0, 8.0)
	velocity = velocity.lerp(desired, 1.0 - exp(-2.5 * dt))
	move_and_slide()

	var face_dir := to if engaged else velocity
	if face_dir.length() > 0.5:
		var tgt := global_position + face_dir
		if absf(face_dir.normalized().dot(Vector3.UP)) < 0.98:
			var cur := _body.global_basis
			_body.look_at(tgt, Vector3.UP)
			_body.global_basis = cur.slerp(_body.global_basis, 1.0 - exp(-8.0 * dt)).orthonormalized()

	var telegraph := false
	if engaged and aggressive and player != null:
		if shots_left == 0:
			fire_t -= dt
			telegraph = fire_t < telegraph_time
			if fire_t <= 0.0:
				shots_left = burst_count
				shot_t = 0.0
		if shots_left > 0:
			telegraph = true
			shot_t -= dt
			if shot_t <= 0.0:
				_shoot(player)
				shots_left -= 1
				shot_t = shot_gap
				if shots_left == 0:
					fire_t = burst_interval * rng.randf_range(0.85, 1.2)
	_eye_mat.emission_energy_multiplier = lerpf(_eye_mat.emission_energy_multiplier, 12.0 if telegraph else 2.0, 1.0 - exp(-12.0 * dt))


func _shoot(player: PlayerMech) -> void:
	var m := _muzzle.global_position
	var t := m.distance_to(player.aim_center()) / shot_speed
	var target := player.aim_center() + player.velocity * t * lead
	var dir := (target - m).normalized()
	var perp := dir.cross(Vector3.UP).normalized().rotated(dir, rng.randf() * TAU)
	dir = dir.rotated(perp, deg_to_rad(shot_spread_deg) * rng.randf())
	Projectile.fire(get_tree().current_scene, m, dir * shot_speed, shot_damage, false, Color(1.0, 0.3, 0.22), 1.4, 0.0, 4.0)
	Game.flash(m, Color(1, 0.35, 0.25), 1.0, 0.08)


func _los(point: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position, point, Game.LAYER_WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _ground_y() -> float:
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * 80.0, Game.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return (hit.position as Vector3).y if not hit.is_empty() else global_position.y - hover_height


## Pulled toward `to` by the tether harpoon, stunned on arrival.
func yank(to: Vector3) -> void:
	if not alive:
		return
	var dir := (to + Vector3.UP * 2.0 - global_position)
	var d := dir.length()
	# Enough speed to arrive about 5 m short of you, given the drag while stunned.
	velocity = dir.normalized() * clampf((d - 5.0) * 1.6, 10.0, 60.0)
	stun_t = 1.4
	engaged = true
	fire_t = maxf(fire_t, telegraph_time + 0.6)


func take_damage(amount: float, from := Vector3.ZERO, knockback := 0.0) -> void:
	if not alive:
		return
	hp -= amount
	flash_t = 0.08
	engaged = true
	if knockback > 0.0 and from != Vector3.ZERO:
		velocity += (global_position - from).normalized() * minf(knockback, 25.0)
	if hp <= 0.0:
		_die()
	elif rng.randf() < 0.25:
		strafe_dir = -strafe_dir


func _die() -> void:
	alive = false
	shots_left = 0
	Game.flash(global_position, Color(1.0, 0.6, 0.2), 7.0, 0.45)
	Game.shake_at(global_position, 0.5)
	visible = false
	collision_layer = 0
	if rng.randf() < drop_chance:
		var item: Resource = Loot.roll_weapon(Game.rng) if Game.rng.randf() < 0.5 else Loot.roll_part(Game.rng)
		Pickup.spawn(get_tree().current_scene, global_position, item)
		Game.say("Drone destroyed — salvage dropped", Color(1, 0.8, 0.4))
	else:
		Game.say("Drone destroyed")
	await get_tree().create_timer(respawn_time).timeout
	if not is_inside_tree():
		return
	global_position = home
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	hp = max_hp
	alive = true
	engaged = false
	visible = true
	collision_layer = Game.LAYER_ENEMY
