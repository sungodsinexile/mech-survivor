extends Node3D
## Finite-speed, non-homing prototype pulse. Swept ray each physics tick so
## fast shots hit real geometry instead of tunnelling or granting target lock.

var shooter: RacerMech
var generation: int
var direction: Vector3
var speed: float
var remaining: float
var strength: float
var damage: float

func setup(m: RacerMech) -> void:
	shooter = m
	generation = m.shot_generation
	direction = m.ranged_direction()
	speed = m.tuning.ranged_speed
	remaining = m.tuning.ranged_reach
	strength = m.tuning.ranged_disruption
	damage = m.tuning.ranged_damage

func _ready() -> void:
	top_level = true
	var visual := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = Vector3(0.28, 0.28, 3.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.45, 0.95, 1.0)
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
			shooter.resolve_ranged_hit(target, hit.position, strength, damage)
		else:
			MachineFx.of(shooter).hit(hit.position, hit.normal, 0.35, Color(0.35, 0.9, 1.0), hit.position.y)
		queue_free()
		return
	global_position = end
	remaining -= distance
	if remaining <= 0.0:
		queue_free()
