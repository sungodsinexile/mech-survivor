class_name ShieldBearer
extends Enemy
## Carries a big frontal energy shield that turns to track you (slowly). Hits and
## bullets from the front are BLOCKED: drift around it and hit it from the side or
## behind. Up close it bashes (wind-up, then a lunge) and, if you hug it, pulses a
## shockwave. Both can be perfect-dodged.

@export var shield_turn := 70.0          # deg/s the shield can track you
@export var block_angle := 70.0          # half-angle of the blocked front cone
@export var keep_range := 26.0
@export var bash_range := 18.0
@export var bash_windup := 0.6
@export var bash_speed := 45.0
@export var bash_time := 0.4
@export var bash_damage := 120.0
@export var pulse_range := 12.0
@export var pulse_windup := 0.7
@export var pulse_damage := 70.0

var facing := Vector3.FORWARD
var bash_t := 0.0          # > 0 winding up
var lunge_t := 0.0
var pulse_t := 0.0
var cool := 2.0
var hit_done := false
var _shield: MeshInstance3D
## A METEOR (hold △) shatters the shield for a while.
var shattered_t := 0.0
var _shield_mat: StandardMaterial3D
var _core: StandardMaterial3D


func _init() -> void:
	tell_sound = true
	max_hp = 260.0
	radius = 2.6
	move_speed = 16.0
	hud_color = Color(0.4, 0.85, 1.0)
	kind_name = "SHIELD"


func _build() -> void:
	var shell := _flash_mat(Color(0.25, 0.28, 0.34), 0.6)
	_box(Vector3(3.2, 3.6, 2.6), Vector3.ZERO, shell)
	_box(Vector3(1.0, 1.0, 1.0), Vector3(0, 2.2, 0.2), shell)
	_core = Game.glow_mat(Color(0.4, 0.85, 1.0), 2.0)
	var core := _box(Vector3(1.0, 1.0, 0.3), Vector3(0, 0, 1.4), _core)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.8, 2.8, 0.8), Vector3(2.0 * sx, -0.5, 0), shell)
	_shield = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 4.2
	cyl.bottom_radius = 4.2
	cyl.height = 0.4
	cyl.radial_segments = 6
	_shield.mesh = cyl
	_shield.rotation.x = PI * 0.5
	_shield.position = Vector3(0, 0, -2.6)
	_shield_mat = StandardMaterial3D.new()
	_shield_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shield_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shield_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_shield_mat.albedo_color = Color(0.4, 0.85, 1.0, 0.35)
	_shield.material_override = _shield_mat
	_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_root.add_child(_shield)
	cool = rng.randf_range(1.0, 3.0)


## True if a hit coming from `from` lands on the shield.
func blocks(from: Vector3) -> bool:
	var to := from - global_position
	to.y *= 0.5
	return facing.angle_to(to.normalized()) < deg_to_rad(block_angle) and lunge_t <= 0.0 and shattered_t <= 0.0


func take_hit(dmg: float, knock_vel: Vector3, launch: bool) -> String:
	var p := Game.player() as Node3D
	if is_alive() and p != null and blocks(p.global_position) and player_hit_kind() in ["meteor", "heavy"]:
		shattered_t = (p as FlightMech).tuning.shatter_time
		_shield.visible = false
		for i in 6:
			Game.flash(global_position + facing * 3.0 + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 6.0, Color(0.5, 0.9, 1.0), 1.5, 0.4)
		Game.style_event.emit("SHIELD SHATTERED", 0.0)
	if is_alive() and p != null and blocks(p.global_position) and player_hit_kind() != "grab":
		Game.flash(global_position + facing * 3.0, Color(0.5, 0.9, 1.0), 4.0, 0.15)
		_shield_mat.albedo_color = Color(0.7, 1.0, 1.0, 0.9)
		return "block"
	return super.take_hit(dmg, knock_vel * 0.7, launch)


func take_damage(amount: float, from := Vector3.ZERO, knock := 0.0) -> void:
	if from != Vector3.ZERO and blocks(from):
		return
	super.take_damage(amount, from, knock)


func _ai(dt: float) -> void:
	if shattered_t > 0.0:
		shattered_t -= dt
		if shattered_t <= 0.0:
			_shield.visible = true
			Game.flash(global_position + facing * 3.0, Color(0.5, 0.9, 1.0), 5.0, 0.3)
	_shield_mat.albedo_color = _shield_mat.albedo_color.lerp(Color(0.4, 0.85, 1.0, 0.35), 1.0 - exp(-6.0 * dt))
	var p := Game.player() as FlightMech
	threat = 0.0
	if not _engaged(p):
		velocity = velocity.lerp(_leash((home - global_position) * 0.3), 1.0 - exp(-1.5 * dt))
		_move()
		return
	var to := p.global_position - global_position
	var dist := to.length()
	# Shield tracks you at a limited rate: fast flanking beats it.
	var want := to.normalized()
	var ang := facing.angle_to(want)
	var axis := facing.cross(want)
	if axis.length() > 0.0001:
		facing = facing.rotated(axis.normalized(), minf(ang, deg_to_rad(shield_turn) * dt)).normalized()
	_face(global_position + facing, dt, 30.0)
	cool -= dt

	if lunge_t > 0.0:
		lunge_t -= dt
		threat = 1.0
		velocity = facing * bash_speed
		_move()
		if not hit_done and _contact(p, radius + 2.0, bash_damage):
			hit_done = true
		return
	if bash_t > 0.0:
		bash_t -= dt
		threat = 1.0 - bash_t / bash_windup
		_core.emission_energy_multiplier = 2.0 + threat * 12.0
		velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-5.0 * dt))
		_move()
		if bash_t <= 0.0:
			lunge_t = bash_time
			hit_done = false
			Game.flash(global_position + facing * 3.0, Color(0.5, 0.9, 1.0), 3.0, 0.15)
		return
	if pulse_t > 0.0:
		pulse_t -= dt
		threat = 1.0 - pulse_t / pulse_windup
		_core.emission_energy_multiplier = 2.0 + threat * 14.0
		if pulse_t <= 0.0:
			Game.ring(global_position, pulse_range, Color(0.5, 0.9, 1.0, 0.9), 0.3)
			_contact(p, pulse_range, pulse_damage)
			cool = rng.randf_range(2.0, 3.5)
		return
	_core.emission_energy_multiplier = 2.0
	if cool <= 0.0:
		if dist < pulse_range + 2.0:
			pulse_t = pulse_windup
			return
		if dist < bash_range and facing.angle_to(to) < deg_to_rad(30.0):
			bash_t = bash_windup
			cool = rng.randf_range(2.5, 4.0)
			return
	# Hold position at keep_range, sidestepping.
	var flat := Vector3(to.x, 0.0, to.z)
	var dirf := flat.normalized() if flat.length() > 0.1 else Vector3.FORWARD
	var desired := dirf * clampf((flat.length() - keep_range) * 0.15, -1.0, 1.0) * move_speed
	desired += dirf.cross(Vector3.UP) * move_speed * 0.3 * sin(Time.get_ticks_msec() * 0.0007 + home.x)
	desired.y = clampf((p.global_position.y - global_position.y) * 0.6, -10.0, 10.0)
	velocity = velocity.lerp(_leash(desired), 1.0 - exp(-2.0 * dt))
	_move()
