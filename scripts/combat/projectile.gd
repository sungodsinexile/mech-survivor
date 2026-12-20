class_name Projectile
extends Node3D
## A glowing round. Raycasts along its path each physics tick, so fast rounds
## never tunnel through thin walls. Optional gravity (lobbed) and splash damage.

var vel := Vector3.ZERO
var damage := 10.0
var from_player := true
var splash := 0.0
var life := 2.0
var grav := 0.0
var color := Color.WHITE
var size := 1.0
var _mask := 0
# Homing (missiles): accelerate to max_speed, then turn toward the target.
var homing_target: Node3D = null
var homing_point := Vector3.ZERO
var homing_turn := 0.0
var max_speed := 0.0
var accel := 0.0
var arm_time := 0.0
var _trail_t := 0.0
var _near_min := INF
var _near_done := false


static func fire(parent: Node, pos: Vector3, velocity: Vector3, dmg: float, player_team: bool, col: Color,
		size_scale := 1.0, splash_r := 0.0, lifetime := 2.0, gravity := 0.0, missile := false) -> Projectile:
	var p := Projectile.new()
	if missile:
		p.accel = 1.0
	p.vel = velocity
	p.damage = dmg
	p.from_player = player_team
	p.color = col
	p.size = size_scale
	p.splash = splash_r
	p.life = lifetime
	p.grav = gravity
	parent.add_child(p)
	p.global_position = pos
	p._orient()
	p.reset_physics_interpolation()
	return p


func _ready() -> void:
	_mask = Game.LAYER_WORLD | ((Game.LAYER_ENEMY | Game.LAYER_MISSILE) if from_player else Game.LAYER_PLAYER)
	var mi := MeshInstance3D.new()
	var mat := Game.glow_mat(color, 6.0)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if accel > 0.0:
		var bm2 := BoxMesh.new()
		bm2.size = Vector3(0.25, 0.25, 0.9)
		mi.mesh = bm2
	elif size > 1.5:
		var sm := SphereMesh.new()
		sm.radius = 0.18 * size
		sm.height = 0.36 * size
		sm.radial_segments = 8
		sm.rings = 4
		mi.mesh = sm
	else:
		var bm := BoxMesh.new()
		var length := clampf(vel.length() * 0.011, 0.6, 3.2)
		bm.size = Vector3(0.11 * size, 0.11 * size, length)
		mi.mesh = bm
		mi.position.z = length * 0.5
	add_child(mi)


func _orient() -> void:
	if vel.length_squared() < 0.01:
		return
	var d := vel.normalized()
	var up := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	look_at(global_position + d, up)


func _physics_process(dt: float) -> void:
	if not from_player:
		dt *= Game.enemy_ts()
	if accel > 0.0:
		_steer(dt)
		_trail_t -= dt
		if _trail_t <= 0.0:
			_trail_t = 0.03
			Game.flash(global_position, Color(1.0, 0.6, 0.3, 0.6), 0.9, 0.35)
	vel.y -= grav * dt
	var from := global_position
	var to := from + vel * dt
	var q := PhysicsRayQueryParameters3D.create(from, to, _mask)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_impact(hit.position, hit.collider)
		return
	global_position = to
	_orient()
	if not from_player and not _near_done:
		var p := Game.player()
		if p != null:
			var d: float = p.dodge_distance(global_position)
			if d < _near_min:
				_near_min = d
			elif _near_min < (7.0 if p.is_dodging() else 4.0) and d > _near_min + 0.5:
				_near_done = true
				Game.close_call.emit(damage)
	life -= dt
	if life <= 0.0:
		if splash > 0.0:
			_explode(global_position)
		queue_free()


func _steer(dt: float) -> void:
	var speed := minf(vel.length() + accel * dt, max_speed)
	var cur := vel.normalized()
	if arm_time > 0.0:
		arm_time -= dt
	elif homing_turn > 0.0:
		var goal := homing_point
		if homing_target != null and is_instance_valid(homing_target) and homing_target.is_alive():
			goal = homing_target.aim_center()
			# Proximity fuse.
			if global_position.distance_to(goal) < homing_target.hit_radius() + 1.2:
				_impact(global_position, homing_target)
				return
		elif homing_target != null:
			homing_target = null
		var want := (goal - global_position).normalized()
		var ang := cur.angle_to(want)
		if ang > 0.001:
			var axis := cur.cross(want)
			if axis.length() > 0.0001:
				cur = cur.rotated(axis.normalized(), minf(ang, deg_to_rad(homing_turn) * dt))
		if homing_target == null and global_position.distance_to(homing_point) < 2.0:
			homing_turn = 0.0
	vel = cur * speed


func _impact(pos: Vector3, collider: Object) -> void:
	if splash > 0.0:
		var direct: Object = null
		if collider != null and collider.has_method("take_damage"):
			collider.take_damage(damage, pos - vel.normalized() * 2.0, damage * 0.2)
			direct = collider
			if from_player:
				Game.hit_confirmed.emit()
		_explode(pos, direct)
	else:
		if collider != null and collider.has_method("take_damage"):
			collider.take_damage(damage, pos - vel.normalized() * 2.0, damage * 0.15)
			if from_player:
				Game.hit_confirmed.emit()
		Game.flash(pos, color, 0.9, 0.1)
	queue_free()


func _explode(pos: Vector3, skip: Object = null) -> void:
	Game.flash(pos, color, splash * 2.0, 0.35)
	Game.shake_at(pos, 0.35, splash * 6.0)
	var group := "enemy" if from_player else "player"
	for n in get_tree().get_nodes_in_group(group):
		if n == skip or not n.has_method("take_damage") or not n.is_alive():
			continue
		var c: Vector3 = n.aim_center()
		var r: float = splash + n.hit_radius()
		var d := c.distance_to(pos)
		if d < r:
			var f := 1.0 - clampf(d / r, 0.0, 1.0) * 0.6
			n.take_damage(damage * f, pos, damage * 0.2)
			if from_player:
				Game.hit_confirmed.emit()
