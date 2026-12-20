class_name Silo
extends Turret
## SILO: a missile turret, on a wall or the ground. From far away it locks on (the
## launcher tilts at you, a red lock tone: the warning sound) and lobs a salvo of
## homing missiles. It CAN'T fire inside min_range: its missiles need room to arm.
## So the answer is the opposite of the laser turret's: close the distance and get
## in its face. Bolted down, like a turret.

@export var min_range := 45.0
@export var lock_time := 1.4
@export var salvo := 3
@export var salvo_gap := 0.22
@export var missile_damage := 70.0
@export var silo_cooldown := 5.0

var lock := -1.0
var to_fire := 0
var fire_t := 0.0
var fired := 0
var _launcher: Node3D
var _tubes: StandardMaterial3D


func _init() -> void:
	tell_sound = true
	max_hp = 280.0
	radius = 4.0
	move_speed = 0.0
	engage_range = 340.0
	fire_range = 320.0
	hud_color = Color(1.0, 0.45, 0.2)
	kind_name = "SILO"


func _build() -> void:
	facing = facing.normalized()
	aim = facing
	var dark := _flash_mat(Color(0.24, 0.22, 0.2), 0.6)
	var plate := Game.standard_mat(Color(0.16, 0.15, 0.15), 0.5, 0.6)
	var hazard := Game.standard_mat(Color(1.0, 0.55, 0.12), 0.3, 0.5)
	_base = Node3D.new()
	add_child(_base)
	var up := Vector3.UP if absf(facing.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	_base.global_basis = Basis.looking_at(facing, up)
	for b in [[Vector3(8.0, 8.0, 1.6), Vector3(0, 0, 2.6), plate], [Vector3(8.4, 0.6, 0.4), Vector3(0, 4.0, 1.7), hazard],
			[Vector3(8.4, 0.6, 0.4), Vector3(0, -4.0, 1.7), hazard], [Vector3(3.0, 3.0, 3.0), Vector3(0, 0, 1.0), dark]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b[0]
		mi.mesh = bm
		mi.position = b[1]
		mi.material_override = b[2]
		_base.add_child(mi)
	# The launcher: a box of six tubes that aims (body_root).
	_launcher = body_root
	_box(Vector3(5.0, 3.6, 4.0), Vector3(0, 0, -1.0), dark)
	_box(Vector3(5.2, 0.4, 4.2), Vector3(0, 1.9, -1.0), hazard)
	_tubes = Game.glow_mat(Color(1.0, 0.3, 0.15), 1.0)
	for r in 2:
		for c in 3:
			var t := _box(Vector3(1.0, 1.0, 0.2), Vector3((c - 1) * 1.45, (r - 0.5) * 1.5, -3.05), _tubes)
			t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_eye = _tubes
	# Turret's laser isn't used, but its _explode expects one.
	_laser = MeshInstance3D.new()
	_laser.visible = false
	add_child(_laser)
	cool = rng.randf_range(1.0, 3.0)


func take_hit(dmg: float, knock_vel: Vector3, launch: bool) -> String:
	var res := super.take_hit(dmg, knock_vel, launch)
	lock = -1.0
	to_fire = 0
	return res


## In reach for a launch: far enough for its missiles to arm, within range, in its arc.
func can_launch_at(point: Vector3) -> bool:
	var d := global_position.distance_to(point)
	if d < min_range or d > fire_range:
		return false
	var flat_f := Vector3(facing.x, 0.0, facing.z)
	var n := (point - global_position).normalized()
	var flat_n := Vector3(n.x, 0.0, n.z)
	if flat_f.length() > 0.1 and flat_n.length() > 0.05 and rad_to_deg(flat_f.normalized().angle_to(flat_n.normalized())) > 110.0:
		return false
	return true


func _ai(dt: float) -> void:
	velocity = Vector3.ZERO
	threat = 0.0
	var p := Game.player() as FlightMech
	if p == null or not p.is_alive():
		return
	var target := p.aim_center()
	var ok := can_launch_at(target) and _los_to(target)
	cool -= dt * (2.0 if Game.painted() else 1.0)
	var glow := 1.0
	if to_fire > 0:
		threat = 1.0
		glow = 10.0
		fire_t -= dt
		if fire_t <= 0.0:
			fire_t = salvo_gap
			to_fire -= 1
			var dir := (aim + Vector3.UP * 0.9).normalized()
			var m := global_position + aim * 4.5 + Vector3.UP * 1.0
			Missile.launch(get_tree().current_scene, m, dir, missile_damage, 30.0)
			fired += 1
			Game.flash(m, Color(1.0, 0.5, 0.25), 3.0, 0.12)
			if to_fire == 0:
				cool = silo_cooldown
	elif lock >= 0.0:
		if not ok:
			lock = -1.0
		else:
			lock += dt
			threat = clampf(lock / lock_time, 0.0, 1.0)
			glow = 1.0 + threat * 9.0 * (0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.03))
			if lock >= lock_time:
				lock = -1.0
				to_fire = salvo
				fire_t = 0.0
	elif ok and cool <= 0.0:
		lock = 0.0
	if ok or to_fire > 0:
		aim = aim.slerp((target - global_position).normalized(), 1.0 - exp(-4.0 * dt)).normalized()
	else:
		aim = aim.slerp(facing, 1.0 - exp(-1.0 * dt)).normalized()
	_face(global_position + aim + Vector3.UP * 0.3, dt, 10.0)
	_tubes.emission_energy_multiplier = glow
