class_name Lancer
extends Enemy
## A jouster that flies as fast as you. Circles at range, then winds up (it glows
## and draws its charge line at you), locks its aim, and charges straight through.
## Dodge through the charge for a perfect dodge (witch time). After a charge it
## drifts, spent: hits then PUNISH for extra damage.

enum State { ORBIT, WINDUP, CHARGE, RECOVER }

@export var orbit_range := 65.0
@export var windup_time := 0.9
## Aim stops tracking you this long before the charge: the moment to dodge.
@export var aim_lock_time := 0.25
@export var charge_speed := 105.0
@export var charge_time := 1.3
@export var recover_time := 1.4
@export var charge_damage := 150.0
@export var contact_reach := 4.0
@export var punish_mult := 1.5

var state := State.ORBIT
var state_t := 2.5
var aim_dir := Vector3.FORWARD
var charge_dir := Vector3.FORWARD
var hit_done := false
var strafe_dir := 1.0
var alt_offset := 8.0
var _glow: StandardMaterial3D
var _line: MeshInstance3D
var _line_mat: StandardMaterial3D


func _init() -> void:
	tell_sound = true
	max_hp = 180.0
	radius = 2.2
	move_speed = 38.0
	engage_range = 220.0
	leash = 140.0
	hud_color = Color(1.0, 0.3, 0.3)
	kind_name = "LANCER"


func _build() -> void:
	var shell := _flash_mat(Color(0.88, 0.86, 0.84), 0.5)
	var red := Game.standard_mat(Color(0.85, 0.15, 0.15), 0.4, 0.4)
	_box(Vector3(1.4, 1.2, 6.0), Vector3.ZERO, shell)
	_box(Vector3(1.45, 0.3, 4.0), Vector3(0, 0.45, 0.4), red)
	_box(Vector3(0.5, 0.5, 2.5), Vector3(0, 0, -4.0), red)
	_box(Vector3(4.5, 0.15, 1.6), Vector3(0, 0, 1.8), shell)
	_box(Vector3(0.15, 1.8, 1.4), Vector3(0, 1.0, 2.2), red)
	_glow = Game.glow_mat(Color(1.0, 0.3, 0.2), 2.0)
	var tip := _box(Vector3(0.6, 0.6, 0.6), Vector3(0, 0, -5.4), _glow)
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for sx in [-1.0, 1.0]:
		var eng := _box(Vector3(0.5, 0.5, 0.3), Vector3(0.5 * sx, 0, 3.1), _glow)
		eng.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Charge line: shows where it's about to go.
	_line = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.35, 0.35, 1.0)
	_line.mesh = bm
	_line_mat = StandardMaterial3D.new()
	_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_line_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_line_mat.albedo_color = Color(1.0, 0.2, 0.15, 0.0)
	_line.material_override = _line_mat
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_line.top_level = true
	_line.visible = false
	add_child(_line)
	strafe_dir = -1.0 if rng.randf() < 0.5 else 1.0
	alt_offset = rng.randf_range(4.0, 16.0)
	state_t = rng.randf_range(1.5, 3.5)


func take_hit(dmg: float, knock_vel: Vector3, launch: bool) -> String:
	if state == State.RECOVER:
		dmg *= punish_mult
		Game.style_event.emit("PUNISH", 0.0)
	var res := super.take_hit(dmg, knock_vel, launch)
	if res == "hit" or res == "kill":
		state = State.RECOVER
		state_t = recover_time
		_line.visible = false
	return res


func _set_state(s: State, t: float) -> void:
	state = s
	state_t = t
	hit_done = false


func _ai(dt: float) -> void:
	var p := Game.player() as FlightMech
	threat = 0.0
	if not _engaged(p):
		_line.visible = false
		velocity = velocity.lerp(_leash((home - global_position) * 0.3), 1.0 - exp(-1.5 * dt))
		_move()
		return
	var to := p.global_position - global_position
	state_t -= dt
	match state:
		State.ORBIT:
			var flat := Vector3(to.x, 0.0, to.z)
			var dirf := flat.normalized() if flat.length() > 0.1 else Vector3.FORWARD
			var desired := (dirf.cross(Vector3.UP) * strafe_dir + dirf * clampf((flat.length() - orbit_range) * 0.05, -1.0, 1.0)).normalized() * move_speed
			desired.y = clampf((p.global_position.y + alt_offset - global_position.y) * 0.8, -15.0, 15.0)
			velocity = velocity.lerp(_leash(desired), 1.0 - exp(-2.5 * dt))
			_move()
			_face(global_position + velocity, dt, 6.0)
			if state_t <= 0.0:
				if _los_to(p.global_position) and to.length() < 140.0:
					_set_state(State.WINDUP, windup_time)
					aim_dir = to.normalized()
				else:
					state_t = 1.0
		State.WINDUP:
			velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-4.0 * dt))
			_move()
			if state_t > aim_lock_time:
				var lead := p.global_position + p.velocity * 0.25
				aim_dir = aim_dir.slerp((lead - global_position).normalized(), 1.0 - exp(-6.0 * dt)).normalized()
			_face(global_position + aim_dir, dt, 20.0)
			threat = 1.0 - state_t / windup_time
			_line.visible = true
			var flick := 0.35 + 0.45 * threat * (0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.04))
			_line_mat.albedo_color = Color(1.0, 0.2, 0.15, flick)
			var len := 130.0
			var up := Vector3.UP if absf(aim_dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
			_line.global_transform = Transform3D(Basis.looking_at(aim_dir, up) * Basis.from_scale(Vector3(1, 1, len)), global_position + aim_dir * len * 0.5)
			_glow.emission_energy_multiplier = 2.0 + threat * 12.0
			if state_t <= 0.0:
				charge_dir = aim_dir
				_line.visible = false
				_set_state(State.CHARGE, charge_time)
				Game.flash(global_position, Color(1, 0.4, 0.3), 4.0, 0.2)
		State.CHARGE:
			threat = 1.0
			velocity = charge_dir * charge_speed
			var pre := velocity
			_move()
			_face(global_position + charge_dir, dt, 20.0)
			if not hit_done:
				var d := p.global_position.distance_to(global_position)
				if d < contact_reach + p.hit_radius():
					hit_done = true
					if p.is_dodging():
						p.perfect_dodge(charge_damage)
					else:
						p.take_damage(charge_damage, global_position - charge_dir * 3.0)
				elif p.is_dodging() and p.dodge_distance(global_position) < 10.0:
					hit_done = true
					p.perfect_dodge(charge_damage)
			if get_slide_collision_count() > 0 and pre.length() > 50.0:
				Game.flash(global_position + charge_dir * radius, Color(1, 0.7, 0.4), 6.0, 0.3)
				Game.shake_at(global_position, 0.3, 60.0)
				_set_state(State.RECOVER, recover_time + 0.8)
			elif state_t <= 0.0:
				_set_state(State.RECOVER, recover_time)
		State.RECOVER:
			velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-2.0 * dt))
			_move()
			body_root.rotate_z(dt * 2.0)
			_glow.emission_energy_multiplier = 0.4
			if state_t <= 0.0:
				body_root.rotation.z = 0.0
				_glow.emission_energy_multiplier = 2.0
				strafe_dir = -strafe_dir if rng.randf() < 0.5 else strafe_dir
				_set_state(State.ORBIT, rng.randf_range(2.5, 4.5))


func _explode() -> void:
	_line.visible = false
	super._explode()
