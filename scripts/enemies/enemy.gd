class_name Enemy
extends CharacterBody3D
## Shared enemy body: hit reactions, launches, wall/ground splats, death.
## Hits below `armor` damage bounce off ("clang") — speed is how you break armor.

@export var max_hp := 45.0
@export var armor := 0.0
@export var radius := 1.3
@export var move_speed := 16.0
## Frozen enemies don't move or shoot (but still react to hits). For practice and tests.
@export var frozen := false

var hp := 45.0
var alive := true
var dying := false
var knock_t := 0.0
var flash_t := 0.0
var rng := RandomNumberGenerator.new()
var body_root: Node3D
var flash_mats: Array[StandardMaterial3D] = []


func _ready() -> void:
	add_to_group("enemy")
	add_to_group("damageable")
	collision_layer = Game.LAYER_ENEMY
	collision_mask = Game.LAYER_WORLD
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = radius
	cs.shape = sh
	add_child(cs)
	body_root = Node3D.new()
	add_child(body_root)
	rng.randomize()
	hp = max_hp
	_build()


func _build() -> void:
	pass


func _ai(_dt: float) -> void:
	pass


func is_alive() -> bool:
	return alive and not dying


func aim_center() -> Vector3:
	return global_position


func hit_radius() -> float:
	return radius


func launched() -> bool:
	return knock_t > 0.0 and velocity.length() > 10.0


## Returns "clang" (bounced off armor), "hit" or "kill".
func take_hit(dmg: float, knock_vel: Vector3, launch: bool) -> String:
	if not is_alive():
		return "none"
	if dmg < armor:
		Game.flash(global_position, Color(0.8, 0.9, 1.0), radius * 1.5, 0.12)
		velocity += knock_vel * 0.15
		return "clang"
	hp -= dmg
	flash_t = 0.1
	velocity = knock_vel
	knock_t = 1.4 if launch else 0.3
	if hp <= 0.0:
		dying = true
		knock_t = maxf(knock_t, 0.9)
		return "kill"
	return "hit"


## Projectile compatibility (not used by the player's melee).
func take_damage(amount: float, _from := Vector3.ZERO, _knock := 0.0) -> void:
	take_hit(amount, Vector3.ZERO, false)


func _physics_process(dt: float) -> void:
	if not alive:
		return
	flash_t = maxf(0.0, flash_t - dt)
	for m in flash_mats:
		m.emission_enabled = flash_t > 0.0
	if knock_t > 0.0 or dying:
		knock_t -= dt
		var pre := velocity
		velocity *= exp(-0.7 * dt)
		velocity.y -= 9.0 * dt
		move_and_slide()
		body_root.rotate_x(dt * minf(pre.length(), 40.0) * 0.4)
		for i in get_slide_collision_count():
			var n := get_slide_collision(i).get_normal()
			var impact := pre.dot(-n)
			if impact > 16.0:
				_splat(impact, n, pre)
				return
		if dying and knock_t <= 0.0:
			_explode()
		return
	if frozen:
		velocity = Vector3.ZERO
		return
	_ai(dt)


func _splat(impact: float, n: Vector3, pre: Vector3) -> void:
	var p := Game.player() as FlightMech
	var ground := n.y > 0.6
	var dmg := impact * 1.6
	Game.flash(global_position - n * radius, Color(1.0, 0.8, 0.55), 3.0 + impact * 0.12, 0.35)
	Game.shake_at(global_position, 0.4, 60.0)
	Game.damage_number.emit(global_position, dmg, Color(1.0, 0.6, 0.3))
	if p != null:
		var mult := clampf(impact / 30.0, 0.6, 2.0)
		p.add_tempo(p.tuning.gain_splat * mult, "GROUND SPLAT" if ground else "WALL SPLAT")
	if dying:
		_explode()
		return
	hp -= dmg
	if hp <= 0.0:
		if p != null:
			p.register_kill()
		_explode()
		return
	velocity = pre.bounce(n) * 0.25
	knock_t = minf(knock_t, 0.35)


func _explode() -> void:
	alive = false
	Game.flash(global_position, Color(1.0, 0.6, 0.25), radius * 5.0, 0.45)
	Game.shake_at(global_position, 0.35, 50.0)
	collision_layer = 0
	visible = false
	queue_free()


func _los_to(point: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position, point, Game.LAYER_WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _face(point: Vector3, dt: float, rate := 8.0) -> void:
	var d := point - global_position
	if d.length() < 0.5 or absf(d.normalized().dot(Vector3.UP)) > 0.98:
		return
	var cur := body_root.global_basis
	body_root.look_at(point, Vector3.UP)
	body_root.global_basis = cur.slerp(body_root.global_basis, 1.0 - exp(-rate * dt)).orthonormalized()


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	body_root.add_child(mi)
	return mi


func _flash_mat(color: Color, metallic := 0.4) -> StandardMaterial3D:
	var m := Game.standard_mat(color, metallic, 0.5)
	m.emission = Color.WHITE
	m.emission_energy_multiplier = 2.0
	flash_mats.append(m)
	return m
