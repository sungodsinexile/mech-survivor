class_name FlightMech
extends CharacterBody3D
## Free-flying melee mech. Moving forward is the default: push the stick a little
## to cruise, past halfway to boost. L2 is dodge (tap), drift (hold + stick) or
## brake (hold, stick centered). Speed is damage; tempo is the combo.
## Attacks live in FlightCombat (child node "Combat"). Origin = center of the mech.

signal damaged(amount: float)

@export var tuning: FlightTuning

var model: FlightModel
var rig: FlightCamera
var combat: FlightCombat

var ap := 1000.0
var dead := false
var spawn_xform := Transform3D.IDENTITY
var kills := 0

# input
var stick := Vector2.ZERO
var stick_mag := 0.0
var vert := 0.0
var wish := Vector3.ZERO
var boosting := false

# movement state
var dodge_t := 0.0
var qb_dir := Vector3.ZERO
var qb_base := Vector3.ZERO
var qb_active := false
var qb_origin := Vector3.ZERO
var dodge_cd := 0.0
var iframes := 0.0
var stun_t := 0.0
var crash_cd := 0.0
var l2_t := -1.0
var drifting := false
var drift_t := 0.0
var braking := false
var heading := Vector3.FORWARD

var lock_target: Node3D = null
## Always-on soft target: best ON-SCREEN enemy in the stick (or camera) direction. Attacks go here.
var soft_target: Node3D = null
var drift_turned := 0.0
var damage_taken := 0.0
var hits_taken := 0
var perfect_dodges := 0
## A GRAPPLER holding you (see Grappler.is_holding / hold_point / struggle).
var held_by: Node3D = null
## Brief invulnerability after being hit, so one burst can't stun-lock you.
var hurt_t := 0.0
var gun_t := 0.0
var firing := false

# tempo / overdrive
var tempo := 0.0
var tempo_delay := 0.0
var skimming := false
var thread_cd := 0.0
var time_at_s := 0.0
var ult := 0.0
var last_kill_boost := 0.0

## After a perfect dodge, the attack is a COUNTER for this long (real time).
var counter_t := 0.0
## Seconds since your last drift ended (the attack out of a drift is a SPIN).
var since_drift := 99.0
var ricochets := 0
## SURGE (experiment): speed banked from kills, spent with L3.
var surge := 0.0
var surging := false
var since_kill := 99.0
var kill_crashes := 0
var crashes := 0
var exits_blocked := 0
var crash_log := {}
var since_dodge := 99.0
var dodge_fresh := false
var spam_dodges := 0


func _ready() -> void:
	add_to_group("player")
	add_to_group("damageable")
	collision_layer = Game.LAYER_PLAYER
	collision_mask = Game.LAYER_WORLD | Game.LAYER_ENEMY
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0
	if tuning == null:
		tuning = FlightTuning.new()
	if get_node_or_null("Collision") == null:
		var cs := CollisionShape3D.new()
		cs.name = "Collision"
		var cap := CapsuleShape3D.new()
		cap.radius = 1.0
		cap.height = 4.2
		cs.shape = cap
		add_child(cs)
	model = HardSurfaceModel.new() if Game.mech_look == 1 else FlightModel.new()
	model.name = "Model"
	add_child(model)
	rig = FlightCamera.new()
	rig.name = "Camera"
	rig.player = self
	add_child(rig)
	combat = FlightCombat.new()
	combat.name = "Combat"
	combat.mech = self
	add_child(combat)
	ap = tuning.ap_max
	spawn_xform = global_transform
	Game.close_call.connect(_on_close_call)


func place_at(xform: Transform3D) -> void:
	global_transform = xform
	spawn_xform = xform
	velocity = Vector3.ZERO
	heading = -xform.basis.z
	rig.yaw = xform.basis.get_euler().y
	rig.pitch = -0.08
	rig.snap()
	reset_physics_interpolation()


## Called by the tuning panel after a change.
func _recalc() -> void:
	ap = minf(ap, tuning.ap_max)


func is_alive() -> bool:
	return not dead


func aim_center() -> Vector3:
	return global_position


func hit_radius() -> float:
	return 1.4


func speed() -> float:
	return velocity.length()


func tempo_frac() -> float:
	return tempo / 100.0


func tempo_mult() -> float:
	return 1.0 + tempo_frac() * tuning.tempo_damage_bonus


func rank_index() -> int:
	return mini(4, int(tempo / 20.0))


func rank() -> String:
	return ["D", "C", "B", "A", "S"][rank_index()]


func top_speed() -> float:
	var base := tuning.boost_speed if boosting else tuning.cruise_speed
	return base * (1.0 + tempo_frac() * tuning.tempo_speed_bonus)


func add_tempo(amount: float, label := "") -> void:
	tempo = clampf(tempo + amount, 0.0, 100.0)
	if amount > 0.0:
		tempo_delay = tuning.tempo_decay_delay
	if label != "":
		Game.style_event.emit(label, amount)


func _attack_input(_dt: float) -> void:
	if Input.is_action_just_pressed("atk_strike"):
		combat.press_down()
	if Input.is_action_just_released("atk_strike"):
		combat.press_up()


func add_ult(amount: float) -> void:
	var before := ult
	ult = clampf(ult + amount, 0.0, 100.0)
	if before < 100.0 and ult >= 100.0:
		Game.style_event.emit("OVERDRIVE READY", 0.0)


## Damage for a hit landing at this impact speed (tempo included, move multiplier not).
func strike_damage(impact_speed: float) -> float:
	return (tuning.melee_base + tuning.melee_per_speed * maxf(0.0, impact_speed - tuning.melee_free_speed)) * tempo_mult()


## A kill gives speed (bigger enemy, bigger boost) on top of the momentum you
## brought into the fight, and swings you toward the next enemy when locked on.
func register_kill(e: Node3D, momentum := 0.0) -> void:
	kills += 1
	since_kill = 0.0
	add_tempo(tuning.gain_kill, "KILL")
	add_ult(tuning.ult_per_kill)
	var hp_max: float = e.get("max_hp") if e.get("max_hp") != null else 50.0
	var boost := minf(hp_max * tuning.kill_boost_per_hp, tuning.kill_boost_max)
	last_kill_boost = boost
	if tuning.banked_speed:
		# The kill goes in the bank; your speed is yours to spend.
		var gain := boost * tuning.surge_per_boost
		surge = minf(surge + gain, tuning.surge_max)
		boost = 0.0
		Game.style_event.emit("SURGE +%d" % roundi(gain), 0.0)
	var dir := velocity.normalized() if speed() > 3.0 else -global_basis.z
	if tuning.steered_exit:
		dir = intent_dir(dir)
	if lock_target != null:
		var next := _nearest_enemy(e.global_position, tuning.kill_retarget_range, e)
		lock_target = next
		if next != null:
			dir = dir.slerp((next.aim_center() - aim_center()).normalized(), tuning.kill_retarget_turn).normalized()
	# Things bolted to walls (turrets) leave you stopped against rock: ricochet off
	# toward the next enemy instead. Same if a kill otherwise leaves you crawling.
	if e is Turret or maxf(speed(), momentum) < tuning.cruise_speed:
		var next := _ricochet_target(e)
		var away: Vector3 = (e as Turret).facing if e is Turret else -dir
		if next != null:
			dir = (next.aim_center() - aim_center()).normalized()
		else:
			dir = (away + Vector3.UP * 0.3).normalized()
		var spd := maxf(maxf(speed(), momentum), tuning.boost_speed * 0.8) + boost
		if tuning.steered_exit:
			var ex := exit_dir(dir, spd)
			dir = ex[0]
			spd = ex[1]
		ricochets += 1
		combat.break_combo()
		velocity = dir * spd
		Game.style_event.emit("RICOCHET", 0.0)
		return
	var out_spd := maxf(speed(), momentum) + boost
	if tuning.steered_exit:
		var ex := exit_dir(dir, out_spd)
		dir = ex[0]
		out_spd = ex[1]
	velocity = dir * out_spd
	if boost > 0.0:
		Game.style_event.emit("SPEED +%d" % roundi(boost), 0.0)


## Where the player is steering: stick through the camera, else the camera's look.
func intent_dir(fallback: Vector3) -> Vector3:
	if wish.length() > 0.2:
		return wish.normalized()
	var f := -rig.cam.global_basis.z
	return f.normalized() if f.length() > 0.1 else fallback


## Steered exit: the clear direction closest to `want` over the next stretch of
## travel. If nothing nearby is clear, you leave slower instead of into rock.
## Returns [direction, speed].
func exit_dir(want: Vector3, spd: float) -> Array:
	var space := get_world_3d().direct_space_state
	var sh := SphereShape3D.new()
	sh.radius = 2.5
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = Game.LAYER_WORLD
	q.transform = Transform3D(Basis.IDENTITY, aim_center())
	q.exclude = [get_rid()]
	var look := clampf(spd * tuning.exit_look, 20.0, 120.0)
	want = want.normalized()
	var side := want.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.05 else Vector3.RIGHT
	var best := want
	var best_f := -1.0
	for ang in [0.0, 12.0, 25.0, 40.0, 55.0, 70.0]:
		var n := 1 if ang == 0.0 else 8
		for k in n:
			var c := want
			if ang > 0.0:
				var tilt := side.rotated(want, TAU * k / n + 0.0)
				c = want.rotated(tilt, deg_to_rad(ang))
			q.motion = c * look
			var r := space.cast_motion(q)
			if r[0] >= 0.999:
				return [c, spd]
			if r[0] > best_f:
				best_f = r[0]
				best = c
	exits_blocked += 1
	return [best, minf(spd, tuning.cruise_speed * 1.3)]


func _surge_kick() -> void:
	var k := minf(surge, tuning.surge_kick)
	surge -= k
	var d := velocity.normalized() if speed() > 3.0 else intent_dir(-global_basis.z)
	velocity += d * k
	rig.add_shake(0.15)
	Game.flash(global_position - d * 3.0, Color(0.75, 1.0, 0.4), 4.0, 0.2)
	Game.style_event.emit("SURGE", 0.0)


func _surge(dt: float) -> void:
	surging = tuning.banked_speed and Input.is_action_pressed("surge") and surge > 0.0 and not Game.ui_open
	if not surging:
		return
	var cap := top_speed() + tuning.surge_over
	if speed() >= cap:
		return
	var amt := minf(surge, tuning.surge_rate * dt)
	surge -= amt
	var d := velocity.normalized() if speed() > 3.0 else intent_dir(-global_basis.z)
	# the overspeed bleed in _steer is outrun, so held surge holds you above top speed
	velocity += d * (amt + tuning.overspeed_decay * dt)


## Nearest enemy you can actually see from here (for ricochets).
func _ricochet_target(exclude: Node3D) -> Node3D:
	var best: Node3D = null
	var bd := 170.0
	var space := get_world_3d().direct_space_state
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == exclude or not e.is_alive():
			continue
		var d: float = (e as Node3D).global_position.distance_to(global_position)
		if d >= bd:
			continue
		var q := PhysicsRayQueryParameters3D.create(aim_center(), e.aim_center(), Game.LAYER_WORLD)
		if space.intersect_ray(q).is_empty():
			bd = d
			best = e
	return best


# ===========================================================================
func _physics_process(dt: float) -> void:
	if dead:
		velocity = velocity.move_toward(Vector3.ZERO, 20.0 * dt)
		move_and_slide()
		return
	if held_by != null:
		if is_instance_valid(held_by) and held_by.call("is_holding"):
			# Grabbed (a GRAPPLER): carried in its hands. Mash ✕ (or dodge, or △) to struggle.
			_timers(dt)
			if not Game.ui_open and (Input.is_action_just_pressed("atk_strike") or Input.is_action_just_pressed("dodge") or Input.is_action_just_pressed("ultimate")):
				held_by.call("struggle")
			if held_by == null:
				return   # broke free this frame (Grappler._release let go)
			global_position = held_by.call("hold_point")
			velocity = held_by.get("velocity")
			return
		held_by = null
	_timers(dt)
	_read_input()
	_validate_lock()
	_update_soft_target()
	var ui := Game.ui_open
	firing = false
	if not ui:
		if Input.is_action_just_pressed("lock"):
			_toggle_lock()
		if Input.is_action_just_pressed("dodge"):
			l2_t = 0.0
			if stick_mag > 0.3 and dodge_cd <= 0.0:
				_dodge()
		_attack_input(dt)
		if Input.is_action_just_pressed("ultimate"):
			combat.grab()   # △ (combat v2); Overdrive is L3
		if tuning.banked_speed:
			if Input.is_action_just_pressed("surge") and surge > 0.0:
				_surge_kick()
		elif Input.is_action_just_pressed("surge"):
			combat.overdrive()   # the old binding: L3 is Overdrive
		if Input.is_action_pressed("gun"):
			firing = true
			_gun(dt)
	if Input.is_action_pressed("dodge") and l2_t >= 0.0:
		l2_t += dt
	elif l2_t >= 0.0:
		if drifting:
			_end_drift()
		l2_t = -1.0
	braking = false

	combat.physics(dt)
	if not combat.controlling():
		if stun_t > 0.0:
			velocity = velocity.move_toward(Vector3.ZERO, tuning.coast_decel * dt)
		elif dodge_t > 0.0:
			# Sharp at the start, easing off; your old momentum carries through.
			var k := pow(dodge_t / maxf(tuning.dodge_time, 0.01), 0.6)
			velocity = qb_base * tuning.qb_keep + qb_dir * tuning.qb_speed * k
		elif qb_active:
			# Dash over: your momentum comes back (plus a little toward the dodge).
			qb_active = false
			velocity = (qb_base + qb_dir * tuning.qb_exit).limit_length(maxf(qb_base.length(), tuning.qb_exit))
		elif l2_t >= tuning.drift_hold:
			if stick_mag > 0.3:
				_drift(dt)
			else:
				if drifting:
					_end_drift()
				braking = true
				velocity = velocity.move_toward(Vector3.ZERO, tuning.brake_decel * dt)
		else:
			velocity = _steer(velocity, dt)
			_surge(dt)
	elif drifting:
		drifting = false

	var pre := velocity
	move_and_slide()
	_check_crash(pre)
	_face(dt)
	_update_tempo(dt)


func _timers(dt: float) -> void:
	since_kill += dt
	since_dodge += dt
	counter_t = maxf(0.0, counter_t - dt / maxf(Engine.time_scale, 0.05))
	since_drift += dt
	dodge_t = maxf(0.0, dodge_t - dt)
	dodge_cd = maxf(0.0, dodge_cd - dt)
	iframes = maxf(0.0, iframes - dt)
	stun_t = maxf(0.0, stun_t - dt)
	hurt_t = maxf(0.0, hurt_t - dt)
	crash_cd = maxf(0.0, crash_cd - dt)
	thread_cd = maxf(0.0, thread_cd - dt)
	gun_t = maxf(0.0, gun_t - dt)


func basis_vectors() -> Array:
	var fwd: Vector3
	var right: Vector3
	if lock_target != null:
		fwd = (lock_target.aim_center() - aim_center()).normalized()
		right = fwd.cross(Vector3.UP)
		if right.length() < 0.05:
			right = rig.global_basis.x
		right = right.normalized()
	else:
		fwd = -rig.cam.global_basis.z
		right = rig.cam.global_basis.x
	return [fwd, right]


func _read_input() -> void:
	stick = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	stick_mag = clampf(stick.length(), 0.0, 1.0)
	if stick_mag < tuning.stick_deadzone:
		stick_mag = 0.0
	vert = Input.get_axis("descend", "ascend")
	var bv := basis_vectors()
	var flat := Vector3.ZERO
	if stick_mag > 0.0:
		flat = ((bv[0] as Vector3) * -stick.y + (bv[1] as Vector3) * stick.x).normalized()
	wish = flat * stick_mag + Vector3.UP * vert
	if wish.length() > 1.0:
		wish = wish.normalized()
	boosting = stick_mag >= tuning.boost_threshold


## Momentum flight: direction turns toward the stick at a rate that drops with speed;
## a hard reversal brakes; speed over the current top bleeds off slowly.
func _steer(v: Vector3, dt: float) -> Vector3:
	var spd := v.length()
	if wish.length() < 0.05:
		return v.move_toward(Vector3.ZERO, tuning.coast_decel * dt)
	var w := wish.normalized()
	var top := top_speed()
	if stick_mag == 0.0:
		top = tuning.cruise_speed * absf(vert)
	if spd < 1.0:
		return w * minf(spd + tuning.accel * dt, top)
	var dir := v / spd
	var ang := dir.angle_to(w)
	var frac := clampf((spd - tuning.cruise_speed) / maxf(tuning.boost_speed - tuning.cruise_speed, 1.0), 0.0, 1.0)
	var turn := deg_to_rad(lerpf(tuning.turn_rate_slow, tuning.turn_rate_fast, frac))
	if ang > deg_to_rad(tuning.brake_angle):
		spd = move_toward(spd, 0.0, tuning.accel * 1.5 * dt)
		if spd < 5.0:
			dir = w
	else:
		var axis := dir.cross(w)
		if axis.length() > 0.0001:
			dir = dir.rotated(axis.normalized(), minf(ang, turn * dt))
		if spd > top:
			spd = move_toward(spd, top, tuning.overspeed_decay * dt)
		else:
			spd = move_toward(spd, top, tuning.accel * dt)
	return dir * spd


## Quick boost: a hard dash the way you're pushing (like AC's quick boost).
func _dodge() -> void:
	var right := _flat_right()
	var dir := wish.normalized() if wish.length() > 0.1 else right
	qb_dir = dir
	qb_origin = aim_center()
	qb_base = velocity
	qb_active = true
	velocity = qb_base * tuning.qb_keep + dir * tuning.qb_speed
	dodge_t = tuning.dodge_time
	combat.recover_t = 0.0   # a dodge cancels an attack's recovery
	Sfx.play("dodge")
	# Thrusters fire opposite the dash; a streak marks where you were.
	Game.flash(aim_center() - dir * 2.5, Color(0.55, 0.9, 1.0, 0.8), 2.2, 0.18)
	Game.beam(aim_center(), aim_center() + dir * 6.0, Color(0.55, 0.9, 1.0, 0.35), 0.9, 0.2)
	model.burst()
	dodge_fresh = since_dodge >= tuning.dodge_fresh_gap
	since_dodge = 0.0
	iframes = tuning.dodge_iframes * (1.0 if dodge_fresh else tuning.spam_iframes_mult)
	if not dodge_fresh:
		spam_dodges += 1
	dodge_cd = tuning.dodge_time + tuning.dodge_cooldown
	model.roll(1.0 if dir.dot(right) >= 0.0 else -1.0)


func _flat_right() -> Vector3:
	return (basis_vectors()[1] as Vector3)


## Drift: body (heading) swings toward the stick fast; momentum follows slowly.
func _drift(dt: float) -> void:
	if not drifting:
		drifting = true
		drift_t = 0.0
		drift_turned = 0.0
		heading = velocity.normalized() if speed() > 3.0 else -global_basis.z
	drift_t += dt
	var w := wish.normalized()
	var ang := heading.angle_to(w)
	var axis := heading.cross(w)
	if axis.length() < 0.0001 and ang > 3.0:
		axis = Vector3.UP
	if axis.length() > 0.0001:
		var step := minf(ang, deg_to_rad(tuning.drift_turn_rate) * dt)
		heading = heading.rotated(axis.normalized(), step).normalized()
		drift_turned += rad_to_deg(step)
	var spd := maxf(0.0, speed() - tuning.drift_drag * dt)
	var vdir := velocity.normalized() if speed() > 0.5 else heading
	var vang := vdir.angle_to(heading)
	var vaxis := vdir.cross(heading)
	if vaxis.length() > 0.0001:
		vdir = vdir.rotated(vaxis.normalized(), minf(vang, deg_to_rad(tuning.drift_grip) * dt))
	velocity = vdir * spd


func _end_drift() -> void:
	if drifting and drift_t >= 0.12:
		# Fire out along the new heading. Extra speed only for an actual redirect.
		var f := clampf((drift_turned - tuning.drift_min_angle) / 90.0, 0.0, 1.5)
		velocity = heading * (speed() + tuning.drift_boost * f)
		if f > 0.0:
			add_tempo(tuning.gain_drift * f, "DRIFT BOOST")
			Sfx.play("drift_boost")
			model.burst()
			rig.add_shake(0.12)
	drifting = false
	drift_t = 0.0
	since_drift = 0.0


func _check_crash(pre: Vector3) -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		var impact := pre.dot(-n)
		if c.get_collider() is Node and (c.get_collider() as Node).is_in_group("enemy"):
			continue
		if c.get_collider() is Node and (c.get_collider() as Node).has_meta("cutter_body"):
			# brushing a moving boss: judged by how fast you hit it RELATIVE to it, and
			# you slide along it at its speed (it used to count your world speed as
			# the impact, and launch you)
			var cv: Vector3 = (c.get_collider() as Node).get_parent().get("carrier_velocity")
			var rel := pre - cv
			var into := rel.dot(-n)
			if into > 0.0:
				velocity = cv + (rel + n * into) * 0.9 + n * 3.0
			continue
		if impact > tuning.crash_speed and crash_cd <= 0.0:
			crash_cd = 0.6
			crashes += 1
			if since_kill < 1.5:
				kill_crashes += 1
			var surf := "ground" if n.y > 0.6 else ("ceiling" if n.y < -0.6 else "wall")
			var col := c.get_collider() as Node
			if col != null and col.get_parent() == get_parent() and col is StaticBody3D and col.get_child_count() > 3:
				surf = "fence"   # arena barrier
			var what := "dashing in" if combat.dash_t > 0.0 else ("after a kill" if since_kill < 1.5 else ("after a hit" if combat.combo_t > 0.0 else "free flight"))
			var key := "%s / %s" % [surf, what]
			crash_log[key] = int(crash_log.get(key, 0)) + 1
			velocity = velocity * tuning.crash_keep_speed + n * 6.0
			stun_t = tuning.crash_stun
			add_tempo(-tuning.crash_penalty, "CRASH")
			Sfx.play("crash")
			rig.add_shake(0.55)
			Game.flash(global_position - n * 1.2, Color(1.0, 0.75, 0.5), 5.0, 0.3)
			return


func _face(dt: float) -> void:
	var look := Vector3.ZERO
	var ct := combat.focus_target()
	if ct != null:
		look = ct.aim_center() - aim_center()
	elif lock_target != null and lock_target.aim_center().distance_to(aim_center()) < 60.0:
		look = lock_target.aim_center() - aim_center()
	elif drifting:
		look = heading
	elif speed() > 4.0:
		look = velocity
	else:
		look = -rig.cam.global_basis.z
	if Vector2(look.x, look.z).length() > 0.05:
		rotation.y = rotate_toward(rotation.y, atan2(-look.x, -look.z), deg_to_rad(tuning.body_turn_speed) * dt)


# ===========================================================================
# Gun
# ===========================================================================
func _gun(_dt: float) -> void:
	if gun_t > 0.0:
		return
	gun_t = tuning.gun_interval
	var muzzle := model.gun_muzzle()
	var target := _aim_point()
	var ms := _incoming_missile(muzzle)
	if ms != null and (lock_target == null or ms.global_position.distance_to(global_position) < 40.0):
		# Aim assist on an incoming missile in front of you: shoot it down.
		var mt := muzzle.distance_to(ms.global_position) / tuning.gun_speed
		target = ms.global_position + (ms.vel - velocity) * mt
	elif lock_target != null:
		var tt := muzzle.distance_to(lock_target.aim_center()) / tuning.gun_speed
		# lead by the target's motion RELATIVE to you: the rounds already carry your velocity
		target = lock_target.aim_center() + ((lock_target.get("velocity") as Vector3) - velocity) * tt
	var dir := (target - muzzle).normalized()
	var perp := dir.cross(Vector3.UP)
	if perp.length() < 0.01:
		perp = Vector3.RIGHT
	perp = perp.normalized().rotated(dir, randf() * TAU)
	dir = dir.rotated(perp, sqrt(randf()) * deg_to_rad(tuning.gun_spread))
	Projectile.fire(get_tree().current_scene, muzzle, dir * tuning.gun_speed + velocity, tuning.gun_damage, true,
		Color(1.0, 0.9, 0.45), 0.7, 0.0, tuning.gun_range / tuning.gun_speed)
	Game.flash(muzzle, Color(1.0, 0.85, 0.4), 0.6, 0.05)
	model.gun_recoil()


## The nearest enemy missile coming at you, within 75 m and 28 degrees of where you aim.
func _incoming_missile(muzzle: Vector3) -> Missile:
	var fwd := -rig.cam.global_basis.z
	var best: Missile = null
	var bd := 75.0
	for m in get_tree().get_nodes_in_group("missile"):
		var mm := m as Missile
		if mm == null or not mm.is_alive() or mm.lost:
			continue
		var to := mm.global_position - muzzle
		var d := to.length()
		if d < bd and d > 2.0 and rad_to_deg(fwd.angle_to(to)) < 28.0:
			bd = d
			best = mm
	return best


func _aim_point() -> Vector3:
	var origin := rig.cam.global_position
	var fwd := -rig.cam.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(origin, origin + fwd * 400.0, Game.LAYER_WORLD | Game.LAYER_ENEMY)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else origin + fwd * 400.0


# ===========================================================================
# Targeting
# ===========================================================================
func find_target(range_m: float, cone_deg: float) -> Node3D:
	var origin := rig.cam.global_position
	var fwd := -rig.cam.global_basis.z
	var space := get_world_3d().direct_space_state
	var best: Node3D = null
	var best_score := INF
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_alive():
			continue
		var c: Vector3 = e.aim_center()
		var d := aim_center().distance_to(c)
		if d > range_m:
			continue
		var ang := fwd.angle_to(c - origin)
		var near := d < tuning.reach + 3.0
		if ang > deg_to_rad(cone_deg) and not near:
			continue
		var q := PhysicsRayQueryParameters3D.create(aim_center(), c, Game.LAYER_WORLD)
		if not space.intersect_ray(q).is_empty():
			continue
		var score := ang * 50.0 + d * 0.3
		if score < best_score:
			best_score = score
			best = e
	return best


## Direction you're "pointing" for soft lock: the stick if pushed, else the camera.
func soft_direction() -> Vector3:
	var flat := Vector3(wish.x, wish.y, wish.z)
	if stick_mag > 0.3 and flat.length() > 0.1:
		return flat.normalized()
	return -rig.cam.global_basis.z


func _update_soft_target() -> void:
	var dir := soft_direction()
	var space := get_world_3d().direct_space_state
	var best: Node3D = null
	var best_score := INF
	var rng := tuning.soft_lock_range + speed() * 0.35
	var cam := rig.cam
	var view := get_viewport().get_visible_rect().size
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_alive():
			continue
		var to: Vector3 = e.aim_center() - aim_center()
		var d := to.length()
		if d > rng:
			continue
		# Only what you can see: no snapping around to something behind you.
		if cam.is_position_behind(e.aim_center()):
			continue
		var sp := cam.unproject_position(e.aim_center())
		if sp.x < 0.0 or sp.y < 0.0 or sp.x > view.x or sp.y > view.y:
			continue
		var score := rad_to_deg(dir.angle_to(to)) + d * tuning.soft_lock_distance_weight
		# a boss's shut weak points aren't targets, and its OPEN ones beat the mobs
		# around it (they're why you're here; the mobs were stealing the lock)
		if e.has_method("open"):
			if not e.open():
				continue
			score -= 35.0
		if score >= best_score:
			continue
		var q := PhysicsRayQueryParameters3D.create(aim_center(), e.aim_center(), Game.LAYER_WORLD)
		var hit := space.intersect_ray(q)
		# blocked: something solid in between. (A weak point's own mount, right at
		# the point, doesn't count.)
		if not hit.is_empty() and (hit["position"] as Vector3).distance_to(e.aim_center()) > e.hit_radius() + 4.0:
			continue
		best_score = score
		best = e
	soft_target = best


func _nearest_enemy(from: Vector3, range_m: float, exclude: Node3D = null) -> Node3D:
	var best: Node3D = null
	var bd := range_m
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == exclude or not e.is_alive() or (e.has_method("open") and not e.open()):
			continue
		var d: float = (e as Node3D).global_position.distance_to(from)
		if d < bd:
			bd = d
			best = e
	return best


func _toggle_lock() -> void:
	if lock_target != null:
		lock_target = null
	else:
		lock_target = find_target(250.0, 35.0)


func _validate_lock() -> void:
	if lock_target != null and (not is_instance_valid(lock_target) or not lock_target.is_alive()):
		var last := lock_target.global_position if is_instance_valid(lock_target) else aim_center()
		lock_target = _nearest_enemy(last, 90.0)
	# a locked weak point that shuts lets go (onto an open one if you're looking at one)
	if lock_target != null and lock_target.has_method("open") and not lock_target.open():
		lock_target = soft_target if soft_target != null and soft_target.has_method("open") else null


# ===========================================================================
# Tempo
# ===========================================================================
func _update_tempo(dt: float) -> void:
	var spd := speed()
	if spd > tuning.cruise_speed * 1.15:
		tempo += tuning.gain_speed * (spd / tuning.boost_speed) * dt
		tempo_delay = maxf(tempo_delay, 0.3)
	skimming = false
	if spd > tuning.skim_speed:
		var vd := velocity / spd
		var right := vd.cross(Vector3.UP)
		if right.length() < 0.1:
			right = global_basis.x
		right = right.normalized()
		var up := right.cross(vd).normalized()
		var space := get_world_3d().direct_space_state
		var reach := tuning.skim_distance + 1.2
		var hit_l := _ray_hits(space, -right, reach)
		var hit_r := _ray_hits(space, right, reach)
		var hit_d := _ray_hits(space, -up, reach)
		var hit_u := _ray_hits(space, up, reach)
		if hit_l or hit_r or hit_d or hit_u:
			skimming = true
			tempo += tuning.gain_skim * dt
			tempo_delay = maxf(tempo_delay, 0.5)
		if ((hit_l and hit_r) or (hit_u and hit_d)) and thread_cd <= 0.0:
			thread_cd = 1.5
			add_tempo(tuning.gain_thread, "THREAD THE NEEDLE")
			Sfx.play("flyby")
	if tempo_delay > 0.0:
		tempo_delay -= dt
	else:
		tempo -= tuning.tempo_decay * dt
	tempo = clampf(tempo, 0.0, 100.0)
	if rank_index() == 4:
		time_at_s += dt


func _ray_hits(space: PhysicsDirectSpaceState3D, dir: Vector3, length: float) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + dir * length, Game.LAYER_WORLD)
	return not space.intersect_ray(q).is_empty()


func _on_close_call(power := 0.0) -> void:
	if dead:
		return
	if iframes > 0.0 or dodge_t > 0.0:
		perfect_dodge(power)
	else:
		add_tempo(tuning.gain_close_call, "CLOSE CALL")
		Sfx.play("flyby")


func is_dodging() -> bool:
	return iframes > 0.0 or dodge_t > 0.0


## Distance from an attack to you, for perfect-dodge checks: while you're dodging it
## also counts where you started the quick boost. An attack aimed at you when you
## dodged is a perfect dodge even though the dash has carried you clear of it.
func dodge_distance(point: Vector3) -> float:
	var d := aim_center().distance_to(point)
	if is_dodging():
		d = minf(d, qb_origin.distance_to(point))
	return d


## Dodged through an attack: tempo, and, if the attack was a powerful one (`power` is
## its damage), witch time (enemies slow down).
func perfect_dodge(power := 0.0) -> void:
	# One reward per dodge, and only for a dodge you committed to (not a mashed one).
	if not dodge_fresh:
		return
	dodge_fresh = false
	perfect_dodges += 1
	counter_t = tuning.counter_window
	for b in get_tree().get_nodes_in_group("boss"):
		if b.has_method("on_player_dodged") and (b as Node3D).global_position.distance_to(global_position) < 200.0:
			b.on_player_dodged()
	add_tempo(tuning.gain_perfect_dodge, "PERFECT DODGE")
	Sfx.play("perfect_dodge")
	if power >= tuning.witch_min_damage and Game.start_witch_time(tuning.witch_time, tuning.witch_slow, tuning.witch_cooldown):
		Game.style_event.emit("WITCH TIME", 0.0)
		rig.add_shake(0.15)


# ===========================================================================
# Damage
# ===========================================================================
## A hit staggers you and knocks the speed out of you (and with it your damage).
func take_damage(amount: float, from := Vector3.ZERO, _knock := 0.0, unblockable := false) -> void:
	if dead:
		return
	if iframes > 0.0 and not unblockable:
		perfect_dodge(amount)
		return
	if hurt_t > 0.0:
		return
	hurt_t = 0.7
	ap -= amount
	Sfx.play("big_hit" if amount >= 200.0 else "player_hit")
	damage_taken += amount
	hits_taken += 1
	damaged.emit(amount)
	add_tempo(-tuning.hit_penalty, "HIT — SPEED LOST")
	var away := (global_position - from).normalized() if from != Vector3.ZERO else -velocity.normalized()
	velocity = velocity * tuning.hit_keep_speed + away * tuning.hit_knockback
	stun_t = maxf(stun_t, tuning.hit_stun)
	if drifting:
		drifting = false
	combat.break_combo()
	model.roll(1.0 if randf() < 0.5 else -1.0)
	rig.add_shake(minf(0.6, 0.2 + amount * 0.004))
	if ap <= 0.0:
		ap = 0.0
		_die()


func _die() -> void:
	dead = true
	Sfx.play("player_death")
	lock_target = null
	tempo = 0.0
	Game.say("MECH DOWN", Color(1, 0.3, 0.25))
	Game.flash(global_position, Color(1, 0.5, 0.2), 9.0, 0.5)
	rig.add_shake(0.8)
	var main := get_tree().current_scene
	if main.has_method("on_player_down"):
		main.on_player_down()
		return
	await get_tree().create_timer(2.0).timeout
	if main.has_method("respawn_point"):
		place_at(main.respawn_point())
	else:
		place_at(spawn_xform)
	ap = tuning.ap_max
	dead = false
	Game.say("Rebooted")


## Swap the model live (the look test). Contrails belong to the model, so they go too.
func set_look(look: int) -> void:
	Game.mech_look = look
	var old := model
	remove_child(old)
	old.queue_free()
	model = HardSurfaceModel.new() if look == 1 else FlightModel.new()
	model.name = "Model"
	add_child(model)
