class_name Turret
extends Enemy
## Wall-mounted turret. Sweeps a red laser onto you, locks, then fires a fast burst.
## It can't aim more than aim_down_limit below its mount, or more than fire_cone off
## its wall's normal: get LOW under it or tight along its wall and it can't touch you.
## Bolted down: hits don't knock it around.

@export var aim_down_limit := 35.0   # degrees below horizontal it can still aim
@export var fire_cone := 80.0        # degrees off the wall normal
@export var fire_range := 170.0
@export var windup := 1.0
@export var aim_lock_time := 0.2
@export var burst := 4
@export var shot_gap := 0.09
@export var shot_speed := 150.0
@export var shot_damage := 55.0
@export var cooldown := 2.0

## Direction the turret faces (the wall's normal). Set before adding to the tree.
var facing := Vector3.FORWARD
var aim := Vector3.FORWARD
var wind := -1.0
var shots_left := 0
var shot_t := 0.0
var cool := 1.0
var _base: Node3D
var _laser: MeshInstance3D
var _laser_mat: StandardMaterial3D
var _eye: StandardMaterial3D


func _init() -> void:
	tell_sound = true
	max_hp = 200.0
	radius = 4.0
	move_speed = 0.0
	engage_range = 190.0
	hud_color = Color(1.0, 0.35, 0.9)
	kind_name = "TURRET"


func _build() -> void:
	facing = facing.normalized()
	aim = facing
	var dark := _flash_mat(Color(0.22, 0.2, 0.26), 0.6)
	var mag := Game.standard_mat(Color(0.7, 0.2, 0.65), 0.4, 0.5)
	# Base plate against the wall (not rotated with the aim).
	_base = Node3D.new()
	add_child(_base)
	var up := Vector3.UP if absf(facing.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	_base.global_basis = Basis.looking_at(facing, up)
	for b in [[Vector3(9.0, 9.0, 1.6), Vector3(0, 0, 2.6)], [Vector3(2.0, 13.0, 1.0), Vector3(0, 0, 2.0)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b[0]
		mi.mesh = bm
		mi.position = b[1]
		mi.material_override = dark
		_base.add_child(mi)
	# Glowing frame on the plate so turrets read from across an arena.
	var rim := Game.glow_mat(Color(1.0, 0.3, 0.85), 1.5)
	for r in [[Vector3(9.4, 0.5, 0.4), Vector3(0, 4.5, 1.7)], [Vector3(9.4, 0.5, 0.4), Vector3(0, -4.5, 1.7)],
			[Vector3(0.5, 9.4, 0.4), Vector3(4.5, 0, 1.7)], [Vector3(0.5, 9.4, 0.4), Vector3(-4.5, 0, 1.7)]]:
		var rm := MeshInstance3D.new()
		var rb := BoxMesh.new()
		rb.size = r[0]
		rm.mesh = rb
		rm.position = r[1]
		rm.material_override = rim
		rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_base.add_child(rm)
	# Turret head (body_root aims).
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 3.2
	sm.height = 5.4
	head.mesh = sm
	head.material_override = dark
	body_root.add_child(head)
	_box(Vector3(1.2, 1.2, 7.0), Vector3(0, 0, -4.2), mag)
	_eye = Game.glow_mat(Color(1.0, 0.3, 0.85), 2.0)
	var eye := _box(Vector3(1.6, 1.6, 0.4), Vector3(0, 0, -7.8), _eye)
	eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_laser = MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.3, 0.3, 1.0)
	_laser.mesh = lm
	_laser_mat = StandardMaterial3D.new()
	_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_laser_mat.albedo_color = Color(1.0, 0.2, 0.6, 0.6)
	_laser.material_override = _laser_mat
	_laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_laser.top_level = true
	_laser.visible = false
	add_child(_laser)
	cool = rng.randf_range(0.5, 2.0)


func take_hit(dmg: float, _knock_vel: Vector3, _launch: bool) -> String:
	# Bolted to the wall: takes the damage, not the knockback.
	var res := super.take_hit(dmg, Vector3.ZERO, false)
	knock_t = 0.0 if not dying else knock_t
	velocity = Vector3.ZERO
	wind = -1.0
	shots_left = 0
	cool = maxf(cool, 0.8)
	return res


func launched() -> bool:
	return false


## Can the turret aim at this point at all? (The blind spot is below and along the wall.)
func can_aim_at(point: Vector3) -> bool:
	var to := point - global_position
	if to.length() > fire_range or to.length() < 0.1:
		return false
	var n := to.normalized()
	if rad_to_deg(asin(clampf(n.y, -1.0, 1.0))) < -aim_down_limit:
		return false
	var flat_f := Vector3(facing.x, 0.0, facing.z).normalized()
	var flat_n := Vector3(n.x, 0.0, n.z)
	if flat_n.length() > 0.05 and rad_to_deg(flat_f.angle_to(flat_n.normalized())) > fire_cone:
		return false
	return true


func _ai(dt: float) -> void:
	velocity = Vector3.ZERO
	threat = 0.0
	var p := Game.player() as FlightMech
	if p == null or not p.is_alive():
		_laser.visible = false
		return
	var target := p.aim_center()
	var sees := can_aim_at(target) and _los_to(target)
	cool -= dt
	if shots_left > 0:
		threat = 1.0
		shot_t -= dt
		if shot_t <= 0.0:
			shot_t = shot_gap
			shots_left -= 1
			var m := global_position + aim * 5.0
			Projectile.fire(get_tree().current_scene, m, aim * shot_speed, shot_damage, false, Color(1.0, 0.3, 0.8), 1.6, 0.0, fire_range / shot_speed + 0.3)
			Game.flash(m, Color(1, 0.35, 0.85), 1.2, 0.06)
			if shots_left == 0:
				cool = cooldown
				_laser.visible = false
		return
	if wind >= 0.0:
		if not sees:
			wind = -1.0
			_laser.visible = false
			return
		wind += dt
		threat = wind / windup
		if wind < windup - aim_lock_time:
			var lead := target + p.velocity * (global_position.distance_to(target) / shot_speed) * 0.6
			aim = aim.slerp((lead - global_position).normalized(), 1.0 - exp(-5.0 * dt)).normalized()
		_face(global_position + aim, dt, 25.0)
		_draw_laser(1.0 if wind >= windup - aim_lock_time else 0.5)
		_eye.emission_energy_multiplier = 2.0 + threat * 12.0
		if wind >= windup:
			wind = -1.0
			shots_left = burst
			shot_t = 0.0
		return
	_laser.visible = false
	_eye.emission_energy_multiplier = 2.0
	_face(global_position + aim.slerp(facing, 0.02), dt, 3.0)
	if sees and cool <= 0.0:
		wind = 0.0
		aim = (target - global_position).normalized()


func _draw_laser(alpha: float) -> void:
	var len := fire_range
	var q := PhysicsRayQueryParameters3D.create(global_position + aim * 3.0, global_position + aim * fire_range, Game.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		len = global_position.distance_to(hit.position)
	var up := Vector3.UP if absf(aim.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	_laser.visible = true
	_laser_mat.albedo_color = Color(1.0, 0.2, 0.6, alpha * (0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.05)))
	_laser.global_transform = Transform3D(Basis.looking_at(aim, up) * Basis.from_scale(Vector3(1, 1, len)), global_position + aim * len * 0.5)


func _explode() -> void:
	_laser.visible = false
	super._explode()
