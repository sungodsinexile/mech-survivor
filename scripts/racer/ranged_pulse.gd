extends Node3D
## Finite-speed, non-homing projectile. Swept ray each physics tick so
## fast shots hit real geometry instead of tunnelling or granting target lock.

var shooter: RacerMech
var generation: int
var direction: Vector3
var speed: float
var remaining: float
var strength: float
var damage: float
var concussion: bool
var lateral_impulse: Vector3
var trail_timer := 0.0

func setup(m: RacerMech, aim: Vector3, explosive: bool, shove_direction: Vector3) -> void:
	shooter = m
	generation = m.shot_generation
	direction = aim.normalized()
	concussion = explosive
	lateral_impulse = shove_direction.normalized() * m.tuning.ranged_knockback if explosive else Vector3.ZERO
	speed = m.tuning.ranged_speed
	remaining = m.tuning.ranged_reach
	strength = m.tuning.ranged_disruption
	damage = m.tuning.ranged_damage

func _ready() -> void:
	top_level = true
	var visual := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = Vector3(0.45, 0.45, 2.2) if concussion else Vector3(0.28, 0.28, 3.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.85, 0.55, 0.24) if concussion else Color(0.45, 0.95, 1.0)
	shape.material = mat
	visual.mesh = shape
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.set_meta("no_style", true)
	add_child(visual)
	visual.look_at(visual.global_position + direction, Vector3.UP)

func _physics_process(dt: float) -> void:
	if Game.ui_open:
		return
	if not is_instance_valid(shooter) or shooter.shot_generation != generation or not shooter.is_alive() or shooter.locked or not shooter.is_physics_processing() or not Game.ranged_enabled:
		queue_free()
		return
	var distance := minf(remaining, speed * dt)
	var end := global_position + direction * distance
	var query := PhysicsRayQueryParameters3D.create(global_position, end, Game.LAYER_WORLD | Game.LAYER_PLAYER, [shooter.get_rid()])
	query.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var target := hit.collider as RacerMech
		if target != null:
			shooter.resolve_ranged_hit(target, hit.position, strength, damage, lateral_impulse, concussion)
		elif not concussion:
			MachineFx.of(shooter).hit(hit.position, hit.normal, 0.35, Color(0.35, 0.9, 1.0), hit.position.y)
		if concussion:
			MachineFx.of(shooter).concussion_burst(hit.position, -direction, target.global_position.y if target != null else hit.position.y)
			Sfx.play("small_explosion", hit.position)
		queue_free()
		return
	if concussion:
		trail_timer += dt
		if trail_timer >= 0.035:
			trail_timer = 0.0
			MachineFx.of(shooter).some_puff(global_position, direction * 10.0, 0.65, 0.25, Color(0.47, 0.44, 0.4), MachineFx.SOOT)
	global_position = end
	remaining -= distance
	if remaining <= 0.0:
		queue_free()
