class_name Brute
extends Enemy
## Heavy armored drone. Hits weaker than its armor bounce off ("CLANG"), so you
## have to come in fast. Fires a slow, big plasma orb after a long telegraph.

@export var preferred_range := 38.0
@export var orb_speed := 34.0
@export var orb_damage := 90.0
@export var telegraph_time := 0.9

var fire_t := 4.0
var _core: StandardMaterial3D
var _plates: Array[MeshInstance3D] = []


func _init() -> void:
	tell_sound = true
	max_hp = 260.0
	armor = 55.0
	radius = 2.4
	move_speed = 8.0
	hud_color = Color(1.0, 0.55, 0.2)
	kind_name = "BRUTE"


func _build() -> void:
	var shell := _flash_mat(Color(0.32, 0.3, 0.34), 0.6)
	var plate := Game.standard_mat(Color(0.55, 0.15, 0.12), 0.5, 0.5)
	_box(Vector3(3.2, 2.6, 3.2), Vector3.ZERO, shell)
	for sx in [-1.0, 1.0]:
		_plates.append(_box(Vector3(0.5, 2.8, 3.4), Vector3(1.8 * sx, 0, 0), plate))
	_plates.append(_box(Vector3(3.4, 0.5, 3.4), Vector3(0, 1.55, 0), plate))
	_core = Game.glow_mat(Color(1.0, 0.45, 0.15), 2.0)
	var core := _box(Vector3(1.2, 1.2, 0.3), Vector3(0, 0, -1.65), _core)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire_t = rng.randf_range(3.0, 5.0)


func take_hit(dmg: float, knock_vel: Vector3, launch: bool) -> String:
	var res := super.take_hit(dmg, knock_vel * 0.6, launch)
	return res


func _ai(dt: float) -> void:
	var p := Game.player() as FlightMech
	if not _engaged(p):
		velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-2.0 * dt))
		_move()
		return
	var to := p.global_position - global_position
	var dist := to.length()
	var flat := Vector3(to.x, 0.0, to.z)
	var dirf := flat.normalized() if flat.length() > 0.1 else Vector3.FORWARD
	var desired := dirf * clampf((flat.length() - preferred_range) * 0.2, -1.0, 1.0) * move_speed
	desired += dirf.cross(Vector3.UP) * move_speed * 0.4
	desired.y = clampf((p.global_position.y + 4.0 - global_position.y) * 0.5, -5.0, 5.0)
	desired = _leash(desired)
	velocity = velocity.lerp(desired, 1.0 - exp(-1.5 * dt))
	_move()
	_face(p.global_position, dt, 3.0)
	var telegraph := false
	if dist < 130.0:
		fire_t -= dt * (0.4 if suppress > 0.0 else 1.0)
		telegraph = fire_t < telegraph_time
		if fire_t <= 0.0:
			fire_t = rng.randf_range(3.5, 5.0)
			if _los_to(p.global_position):
				var m := global_position + (-body_root.global_basis.z) * 2.2
				var t := m.distance_to(p.global_position) / orb_speed
				var dir := (p.global_position + p.velocity * t * 0.3 - m).normalized()
				Projectile.fire(get_tree().current_scene, m, dir * orb_speed, orb_damage, false, Color(1.0, 0.5, 0.15), 3.5, 0.0, 5.0)
				Game.flash(m, Color(1, 0.55, 0.2), 2.5, 0.15)
	threat = 1.0 if telegraph else 0.0
	_core.emission_energy_multiplier = lerpf(_core.emission_energy_multiplier, 14.0 if telegraph else 2.0, 1.0 - exp(-10.0 * dt))
