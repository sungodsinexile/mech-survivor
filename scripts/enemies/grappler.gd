class_name Grappler
extends Enemy
## GRAPPLER: a stocky grunt frame with big hands. It doesn't shoot; it hunts you down
## and grabs. It closes fast, then winds up (arms spread, visor flares: the warning
## sound), then LUNGES.
##   Dodge the lunge: a perfect dodge, and it sails past, spent (hits PUNISH).
##   Get grabbed: it crushes you (a tick of damage every half second) and after
##   HOLD_TIME it slams you away for a big hit. MASH ✕ to BREAK FREE first: it's
##   left STUNNED, wide open.
## Teaches: watching a wind-up, the dodge's timing, and keeping your distance.

enum S { STALK, WINDUP, LUNGE, HOLD, THROW, RECOVER, STUNNED }

@export var lunge_range := 30.0
@export var windup_time := 0.6
@export var aim_lock := 0.18
@export var lunge_speed := 100.0
@export var lunge_time := 0.5
@export var reach := 4.5
@export var lunge_damage := 120.0     # what dodging it counts as (witch time)
@export var hold_time := 2.6
@export var crush_damage := 18.0
@export var throw_damage := 130.0
@export var escape_presses := 7
@export var recover_time := 1.6
@export var stun_time := 2.2
@export var punish_mult := 1.5

var state := S.STALK
var state_t := 1.5
var aim := Vector3.FORWARD
var frame: MobFrame
var escape := 0
var crush_t := 0.0
var weave := 0.0
var held: FlightMech = null
var grabs := 0
var breaks := 0
var throws := 0


func _init() -> void:
	tell_sound = true
	max_hp = 260.0
	radius = 2.6
	move_speed = 64.0
	engage_range = 240.0
	leash = 200.0
	hud_color = Color(1.0, 0.55, 0.15)
	kind_name = "GRAPPLER"


func _build() -> void:
	var shell := _flash_mat(Color(0.32, 0.3, 0.28), 0.5)
	frame = MobFrame.new()
	body_root.add_child(frame)
	frame.setup(shell, Color(1.0, 0.55, 0.12), Color(1.0, 0.6, 0.15), 1.3)
	frame.scale = Vector3.ONE * 1.2
	# Big three-finger claws.
	for side in ["L", "R"]:
		var hand: Node3D = frame.arm[side]["hand"]
		frame.box(hand, Vector3(0.95, 0.5, 0.95), Vector3(0, -0.2, 0), frame.mat_dark)
		for f in [-1.0, 0.0, 1.0]:
			frame.box(hand, Vector3(0.18, 0.75, 0.22), Vector3(f * 0.3, -0.75, -0.25), frame.mat_trim)
	# A hunched, armored back.
	frame.box(frame.torso, Vector3(2.4, 0.5, 1.4), Vector3(0, 1.85, 0.25), frame.mat_trim)
	weave = rng.randf_range(0.0, TAU)
	state_t = rng.randf_range(0.8, 2.0)


func _go(s: S, t: float) -> void:
	state = s
	state_t = t
	match s:
		S.STALK: frame.pose("fly", 6.0)
		S.WINDUP: frame.pose("reach", 12.0)
		S.LUNGE: frame.pose("reach", 20.0)
		S.HOLD: frame.pose("clutch", 14.0)
		S.THROW: frame.pose("throw", 18.0)
		S.RECOVER, S.STUNNED: frame.pose("slump", 5.0)


# --- the player's side of a grab ---------------------------------------------------
func is_holding() -> bool:
	return state == S.HOLD and is_alive() and held != null


func hold_point() -> Vector3:
	return global_position + (-body_root.global_basis.z) * 4.2 + Vector3.UP * 0.6


func struggle() -> void:
	if state != S.HOLD:
		return
	escape += 1
	frame.shake = 0.3
	Game.flash(hold_point(), Color(1.0, 0.8, 0.4), 1.5, 0.08)
	if escape >= escape_presses:
		_release(true)


func struggle_k() -> float:
	return clampf(float(escape) / float(escape_presses), 0.0, 1.0)


func _release(broke_free: bool) -> void:
	var p := held
	held = null
	if p != null and is_instance_valid(p):
		p.held_by = null
		var away := (p.global_position - global_position)
		if away.length() < 0.1:
			away = body_root.global_basis.z
		if broke_free:
			breaks += 1
			p.velocity = away.normalized() * 35.0
			p.iframes = maxf(p.iframes, 0.5)
			p.add_tempo(8.0, "BREAK FREE")
			Sfx.play("break_free", global_position)
			Game.shake_at(global_position, 0.3, 40.0)
			velocity = -away.normalized() * 12.0
			_go(S.STUNNED, stun_time)
		else:
			throws += 1
			p.hurt_t = 0.0
			p.take_damage(throw_damage, global_position, 0.0, true)
			p.velocity = (away.normalized() + Vector3.DOWN * 0.4).normalized() * 60.0
			Game.shake_at(global_position, 0.5, 60.0)
			_go(S.THROW, 0.5)


func take_hit(dmg: float, knock_vel: Vector3, launch: bool) -> String:
	if state == S.RECOVER or state == S.STUNNED:
		dmg *= punish_mult
		Game.style_event.emit("PUNISH", 0.0)
	if state == S.HOLD:
		return "none"
	var res := super.take_hit(dmg, knock_vel, launch)
	if (res == "hit" or res == "kill") and state == S.WINDUP:
		_go(S.RECOVER, 0.8)   # a hit interrupts the wind-up
	return res


func _ai(dt: float) -> void:
	var p := Game.player() as FlightMech
	threat = 0.0
	state_t -= dt
	if state == S.HOLD:
		_hold(p, dt)
		return
	if not _engaged(p):
		velocity = velocity.lerp(_leash((home - global_position) * 0.3), 1.0 - exp(-2.0 * dt))
		_move()
		return
	var to := p.aim_center() - global_position
	var d := to.length()
	match state:
		S.STALK:
			# Close in, weaving so it isn't a straight line to swat.
			weave += dt * 1.7
			var side := to.normalized().cross(Vector3.UP)
			var desired := to.normalized() * move_speed + side * sin(weave) * 18.0
			if d < lunge_range * 0.7:
				desired = desired * 0.4
			velocity = velocity.lerp(_leash(desired), 1.0 - exp(-2.5 * dt))
			_move()
			_face(p.global_position, dt, 6.0)
			if state_t <= 0.0 and d < lunge_range and _los_to(p.aim_center()):
				aim = to.normalized()
				_go(S.WINDUP, windup_time)
		S.WINDUP:
			velocity = velocity.lerp(-to.normalized() * 6.0, 1.0 - exp(-6.0 * dt))
			_move()
			if state_t > aim_lock:
				aim = aim.slerp((p.aim_center() + p.velocity * 0.2 - global_position).normalized(), 1.0 - exp(-10.0 * dt)).normalized()
			_face(global_position + aim, dt, 20.0)
			threat = clampf(1.0 - state_t / windup_time, 0.0, 1.0)
			frame.mat_glow.emission_energy_multiplier = 2.5 + threat * 12.0
			if state_t <= 0.0:
				_go(S.LUNGE, lunge_time)
				Game.flash(global_position, Color(1.0, 0.6, 0.2), 4.0, 0.2)
				Sfx.play("dash", global_position)
		S.LUNGE:
			threat = 1.0
			velocity = aim * lunge_speed
			_move()
			_face(global_position + aim, dt, 20.0)
			var dd := p.aim_center().distance_to(hold_point())
			if dd < reach + p.hit_radius() or d < reach + radius:
				if p.is_dodging():
					p.perfect_dodge(lunge_damage)
					_go(S.RECOVER, recover_time)
				elif p.held_by == null:
					_grab(p)
				return
			elif p.is_dodging() and p.dodge_distance(hold_point()) < reach + 4.0:
				p.perfect_dodge(lunge_damage)
				_go(S.RECOVER, recover_time)
				return
			if state_t <= 0.0 or get_slide_collision_count() > 0:
				_go(S.RECOVER, recover_time)
		S.THROW:
			velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-4.0 * dt))
			_move()
			if state_t <= 0.0:
				_go(S.STALK, rng.randf_range(1.2, 2.2))
		S.RECOVER, S.STUNNED:
			velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-2.5 * dt))
			_move()
			frame.mat_glow.emission_energy_multiplier = 0.4
			if state_t <= 0.0:
				frame.mat_glow.emission_energy_multiplier = 2.5
				_go(S.STALK, rng.randf_range(1.0, 2.0))


func _grab(p: FlightMech) -> void:
	grabs += 1
	held = p
	escape = 0
	crush_t = 0.5
	p.held_by = self
	p.combat.break_combo()
	velocity = aim * 25.0
	Sfx.play("grapple", global_position)
	Game.flash(hold_point(), Color(1.0, 0.6, 0.2), 3.5, 0.2)
	Game.shake_at(global_position, 0.35, 50.0)
	Game.style_event.emit("GRABBED — MASH ✕", 0.0)
	_go(S.HOLD, hold_time)


func _hold(p: FlightMech, dt: float) -> void:
	if held == null or not is_instance_valid(held) or not held.is_alive():
		held = null
		_go(S.RECOVER, recover_time)
		return
	# Carry you along, drifting and spinning a little.
	velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-2.0 * dt))
	_move()
	body_root.rotate_y(dt * 1.2)
	crush_t -= dt
	if crush_t <= 0.0:
		crush_t = 0.5
		p.hurt_t = 0.0
		p.take_damage(crush_damage, global_position, 0.0, true)
		frame.shake = 0.2
	threat = 1.0 - state_t / hold_time
	if state_t <= 0.0:
		_release(false)


func _explode() -> void:
	if held != null and is_instance_valid(held):
		held.held_by = null
	held = null
	super._explode()
