class_name Missile
extends StaticBody3D
## An enemy missile. It flies straight off the rail for a moment, then homes on you.
## Four answers, all things the player already does:
##   OUTRUN it: it tops out just under your boost speed and turns wide.
##   QUICK-BOOST as it closes (inside SHAKE_RANGE): it loses you (a perfect dodge).
##   SHOOT IT DOWN: the gun hits it (and the gun aims at incoming missiles for you).
##   BREAK LINE OF SIGHT: it hits the rock.
## A SPOTTER painting you makes it turn much harder.

const SHAKE_RANGE := 24.0
const HIT_R := 1.6

var vel := Vector3.ZERO
var top_speed := 52.0
var accel := 30.0
var turn := 70.0          # degrees per second
var damage := 70.0
var life := 7.0
var rail_t := 0.35        # flies straight this long before homing
var target: Node3D = null
var lost := false
var _trail_t := 0.0
var _dead := false
var _glow: StandardMaterial3D


static func launch(parent: Node, pos: Vector3, dir: Vector3, dmg := 70.0, speed := 26.0) -> Missile:
	var m := Missile.new()
	m.vel = dir.normalized() * speed
	m.damage = dmg
	m.target = Game.player()
	parent.add_child(m)
	m.global_position = pos
	m._orient()
	m.reset_physics_interpolation()
	Sfx.play("missile_launch", pos)
	return m


func _ready() -> void:
	add_to_group("missile")
	collision_layer = Game.LAYER_MISSILE
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = HIT_R
	cs.shape = sh
	add_child(cs)
	var dark := Game.standard_mat(Color(0.2, 0.2, 0.22), 0.5, 0.5)
	_glow = Game.glow_mat(Color(1.0, 0.25, 0.15), 6.0)
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for b in [[Vector3(0.36, 0.36, 1.5), Vector3.ZERO, dark], [Vector3(0.3, 0.3, 0.3), Vector3(0, 0, -0.85), _glow],
			[Vector3(0.9, 0.05, 0.3), Vector3(0, 0, 0.6), dark], [Vector3(0.05, 0.9, 0.3), Vector3(0, 0, 0.6), dark],
			[Vector3(0.26, 0.26, 0.12), Vector3(0, 0, 0.8), _glow]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b[0]
		mi.mesh = bm
		mi.position = b[1]
		mi.material_override = b[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func _orient() -> void:
	if vel.length_squared() < 0.01:
		return
	var d := vel.normalized()
	var up := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	look_at(global_position + d, up)


func _physics_process(dt: float) -> void:
	if _dead:
		return
	dt *= Game.enemy_ts()
	life -= dt
	if life <= 0.0:
		_boom()
		return
	var p := target as FlightMech
	var speed := minf(vel.length() + accel * dt, top_speed)
	var cur := vel.normalized()
	rail_t -= dt
	if p != null and is_instance_valid(p) and p.is_alive() and not lost:
		var goal := p.aim_center()
		var d := global_position.distance_to(goal)
		# Shaken: a quick boost as it closes in.
		if d < SHAKE_RANGE and p.is_dodging():
			lost = true
			p.perfect_dodge(damage)
			Game.style_event.emit("MISSILE SHAKEN", 0.0)
		elif d < p.hit_radius() + HIT_R:
			if p.is_dodging():
				p.perfect_dodge(damage)
			else:
				p.take_damage(damage, global_position)
			_boom()
			return
		elif rail_t <= 0.0:
			var t := turn * (1.7 if Game.painted() else 1.0)
			var want := (goal + p.velocity * clampf(d / top_speed, 0.0, 1.0) * 0.3 - global_position).normalized()
			var ang := cur.angle_to(want)
			if ang > 0.001:
				var axis := cur.cross(want)
				if axis.length() > 0.0001:
					cur = cur.rotated(axis.normalized(), minf(ang, deg_to_rad(t) * dt))
	vel = cur * speed
	var from := global_position
	var to := from + vel * dt
	var q := PhysicsRayQueryParameters3D.create(from, to, Game.LAYER_WORLD | Game.LAYER_PLAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		global_position = hit.position
		if hit.collider is FlightMech:
			var fm := hit.collider as FlightMech
			if fm.is_dodging():
				fm.perfect_dodge(damage)
			else:
				fm.take_damage(damage, from)
		_boom()
		return
	global_position = to
	_orient()
	_trail_t -= dt
	if _trail_t <= 0.0:
		_trail_t = 0.035
		Game.flash(global_position - vel.normalized() * 0.9, Color(1.0, 0.55, 0.3, 0.55), 1.0, 0.5)
	_glow.emission_energy_multiplier = 6.0 + sin(Time.get_ticks_msec() * 0.05) * 3.0


## The player's gun.
func take_damage(_amount: float, _from := Vector3.ZERO, _knock := 0.0) -> void:
	if _dead:
		return
	Game.style_event.emit("MISSILE DOWN", 0.0)
	var p := Game.player() as FlightMech
	if p != null:
		p.add_tempo(2.0, "")
	Sfx.play("missile_down", global_position)
	_boom()


func is_alive() -> bool:
	return not _dead


func aim_center() -> Vector3:
	return global_position


func _boom() -> void:
	_dead = true
	Sfx.play("missile_boom", global_position)
	Game.flash(global_position, Color(1.0, 0.55, 0.25), 4.0, 0.3)
	collision_layer = 0
	queue_free()
