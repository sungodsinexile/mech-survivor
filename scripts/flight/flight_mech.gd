class_name FlightMech
extends CharacterBody3D
## Free-flying melee mech. Speed is damage; the tempo meter is the combo.
## Origin is the center of the mech.

signal damaged(amount: float)

@export var tuning: FlightTuning

var model: FlightModel
var rig: FlightCamera

var ap := 1000.0
var dead := false
var spawn_xform := Transform3D.IDENTITY
var kills := 0

# movement
var wish := Vector3.ZERO
var boosting := false
var dodge_t := 0.0
var dodge_cd := 0.0
var iframes := 0.0
var crash_cd := 0.0

# melee
var lock_target: Node3D = null
var dash_t := 0.0
var dash_target: Node3D = null
var dash_speed_now := 0.0
var combo_n := 0
var combo_t := 0.0
var melee_buffer := 0.0
var strike_cd := 0.0
var last_launched: Node3D = null
var last_strike_damage := 0.0
var last_closing := 0.0

# tempo
var tempo := 0.0
var tempo_delay := 0.0
var skimming := false
var thread_cd := 0.0
var time_at_s := 0.0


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
	model = FlightModel.new()
	model.name = "Model"
	add_child(model)
	rig = FlightCamera.new()
	rig.name = "Camera"
	rig.player = self
	add_child(rig)
	ap = tuning.ap_max
	spawn_xform = global_transform
	Game.close_call.connect(_on_close_call)


func place_at(xform: Transform3D) -> void:
	global_transform = xform
	spawn_xform = xform
	velocity = Vector3.ZERO
	rig.yaw = xform.basis.get_euler().y
	rig.pitch = -0.1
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


func register_kill() -> void:
	kills += 1
	add_tempo(tuning.gain_kill, "KILL")


## Damage for a hit landing at this closing speed (before tempo).
func strike_damage(closing: float) -> float:
	return (tuning.melee_base + tuning.melee_per_speed * maxf(0.0, closing - tuning.melee_free_speed)) * tempo_mult()


# ===========================================================================
func _physics_process(dt: float) -> void:
	if dead:
		velocity = velocity.move_toward(Vector3.ZERO, 20.0 * dt)
		move_and_slide()
		return
	_timers(dt)
	_read_input()
	_validate_lock()
	var ui := Game.ui_open
	if not ui:
		if Input.is_action_just_pressed("lock"):
			_toggle_lock()
		if Input.is_action_just_pressed("dodge") and dodge_cd <= 0.0 and dash_t <= 0.0:
			_dodge()
		if Input.is_action_just_pressed("melee"):
			melee_buffer = 0.25
		if Input.is_action_just_pressed("vanish"):
			_try_vanish()
	if melee_buffer > 0.0 and dash_t <= 0.0 and strike_cd <= 0.0:
		melee_buffer = 0.0
		_start_melee()

	if dash_t > 0.0:
		_process_dash(dt)
	elif dodge_t > 0.0:
		velocity = velocity.move_toward(Vector3.ZERO, tuning.overspeed_decay * dt)
	else:
		velocity = _steer(velocity, dt)

	var pre := velocity
	move_and_slide()
	_check_crash(pre)
	_face(dt)
	_update_tempo(dt)


func _timers(dt: float) -> void:
	dodge_t = maxf(0.0, dodge_t - dt)
	dodge_cd = maxf(0.0, dodge_cd - dt)
	iframes = maxf(0.0, iframes - dt)
	crash_cd = maxf(0.0, crash_cd - dt)
	combo_t = maxf(0.0, combo_t - dt)
	melee_buffer = maxf(0.0, melee_buffer - dt)
	strike_cd = maxf(0.0, strike_cd - dt)
	thread_cd = maxf(0.0, thread_cd - dt)
	if combo_t <= 0.0:
		combo_n = 0


func _basis_vectors() -> Array:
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
	var mv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var vert := Input.get_axis("descend", "ascend")
	var bv := _basis_vectors()
	wish = (bv[0] as Vector3) * -mv.y + (bv[1] as Vector3) * mv.x + Vector3.UP * vert
	if wish.length() > 1.0:
		wish = wish.normalized()
	boosting = Input.is_action_pressed("boost")


## Momentum flight: direction turns toward the stick at a rate that drops with speed;
## a hard reversal brakes; speed over the current top bleeds off slowly.
func _steer(v: Vector3, dt: float) -> Vector3:
	var spd := v.length()
	if wish.length() < 0.05:
		return v.move_toward(Vector3.ZERO, tuning.decel * dt)
	var w := wish.normalized()
	var top := top_speed() * clampf(wish.length(), 0.0, 1.0)
	var acc := tuning.boost_accel if boosting else tuning.accel
	if spd < 1.0:
		return w * minf(spd + acc * dt, top)
	var dir := v / spd
	var ang := dir.angle_to(w)
	var frac := clampf((spd - tuning.cruise_speed) / maxf(tuning.boost_speed - tuning.cruise_speed, 1.0), 0.0, 1.0)
	var turn := deg_to_rad(lerpf(tuning.turn_rate_slow, tuning.turn_rate_fast, frac))
	if ang > deg_to_rad(tuning.brake_angle):
		spd = move_toward(spd, 0.0, acc * 1.5 * dt)
		if spd < 4.0:
			dir = w
	else:
		var axis := dir.cross(w)
		if axis.length() > 0.0001:
			dir = dir.rotated(axis.normalized(), minf(ang, turn * dt))
		if spd > top:
			spd = move_toward(spd, top, tuning.overspeed_decay * dt)
		else:
			spd = move_toward(spd, top, acc * dt)
	return dir * spd


func _dodge() -> void:
	var bv := _basis_vectors()
	var right: Vector3 = bv[1]
	var dir := wish.normalized() if wish.length() > 0.1 else right
	velocity += dir * tuning.dodge_speed
	dodge_t = tuning.dodge_time
	iframes = tuning.dodge_iframes
	dodge_cd = tuning.dodge_time + tuning.dodge_cooldown
	model.roll(1.0 if dir.dot(right) >= 0.0 else -1.0)


func _check_crash(pre: Vector3) -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		var impact := pre.dot(-n)
		if c.get_collider() is Node and (c.get_collider() as Node).is_in_group("enemy"):
			continue
		if impact > tuning.crash_speed and crash_cd <= 0.0:
			crash_cd = 0.6
			velocity = velocity * 0.3 + n * 8.0
			add_tempo(-tuning.crash_penalty, "CRASH")
			rig.add_shake(0.6)
			Game.flash(global_position - n * 1.2, Color(1.0, 0.75, 0.5), 4.0, 0.3)
			take_damage((impact - tuning.crash_speed) * 2.0, Vector3.ZERO, 0.0, true)
			return


func _face(dt: float) -> void:
	var target_yaw := rig.yaw
	var look_dir := Vector3.ZERO
	if dash_t > 0.0 and dash_target != null and is_instance_valid(dash_target):
		look_dir = dash_target.aim_center() - aim_center()
	elif lock_target != null:
		look_dir = lock_target.aim_center() - aim_center()
	if Vector2(look_dir.x, look_dir.z).length() > 0.5:
		target_yaw = atan2(-look_dir.x, -look_dir.z)
	rotation.y = rotate_toward(rotation.y, target_yaw, deg_to_rad(tuning.body_turn_speed) * dt)


# ===========================================================================
# Targeting
# ===========================================================================
func _find_target(range_m: float, cone_deg: float, from_point := Vector3.INF) -> Node3D:
	var origin := rig.cam.global_position
	var fwd := -rig.cam.global_basis.z
	var space := get_world_3d().direct_space_state
	var best: Node3D = null
	var best_score := INF
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_alive():
			continue
		var c: Vector3 = e.aim_center()
		var score: float
		if from_point != Vector3.INF:
			score = c.distance_to(from_point)
			if score > range_m:
				continue
		else:
			var to := c - origin
			if aim_center().distance_to(c) > range_m:
				continue
			var ang := fwd.angle_to(to)
			if ang > deg_to_rad(cone_deg):
				continue
			score = ang * 60.0 + to.length() * 0.2
		var q := PhysicsRayQueryParameters3D.create(origin, c, Game.LAYER_WORLD)
		if not space.intersect_ray(q).is_empty():
			continue
		if score < best_score:
			best_score = score
			best = e
	return best


func _toggle_lock() -> void:
	if lock_target != null:
		lock_target = null
	else:
		lock_target = _find_target(220.0, 35.0)


func _validate_lock() -> void:
	if lock_target != null and (not is_instance_valid(lock_target) or not lock_target.is_alive()):
		var last := lock_target.global_position if is_instance_valid(lock_target) else aim_center()
		lock_target = _find_target(90.0, 180.0, last)


# ===========================================================================
# Melee
# ===========================================================================
func _start_melee() -> void:
	var reach_range := tuning.dash_range + speed() * 0.3
	var t: Node3D = null
	if lock_target != null and lock_target.aim_center().distance_to(aim_center()) <= reach_range:
		t = lock_target
	else:
		t = _find_target(reach_range, 50.0)
	if t != null:
		dash_target = t
		dash_t = 0.8
		dash_speed_now = maxf(speed() + tuning.dash_bonus, tuning.dash_min_speed)
	else:
		var bv := _basis_vectors()
		velocity += (bv[0] as Vector3) * 8.0
		model.punch(combo_n + 1, false)
		strike_cd = 0.25
		combo_n = 0


func _process_dash(dt: float) -> void:
	dash_t -= dt
	if dash_target == null or not is_instance_valid(dash_target) or not dash_target.is_alive():
		dash_t = 0.0
		return
	var to: Vector3 = dash_target.aim_center() - aim_center()
	var d := to.length()
	var dir := to / maxf(d, 0.01)
	velocity = dir * dash_speed_now
	if d <= tuning.reach + dash_target.hit_radius():
		_strike(dash_target, dir)
		dash_t = 0.0
	elif dash_t <= 0.0:
		strike_cd = 0.2
		combo_n = 0


func _strike(e: Node3D, dir: Vector3) -> void:
	var ev: Vector3 = e.velocity
	var closing := maxf(0.0, (velocity - ev).dot(dir))
	combo_n = combo_n + 1 if combo_t > 0.0 else 1
	combo_t = tuning.combo_window
	var dmg := strike_damage(closing)
	last_strike_damage = dmg
	last_closing = closing
	var launch := combo_n >= 3 or closing >= tuning.launch_closing_speed
	var kspeed := tuning.launch_speed + closing * tuning.launch_per_speed if launch else 6.0 + closing * 0.15
	var kdir := (dir + Vector3.UP * 0.12).normalized() if launch else dir
	var res: String = e.take_hit(dmg, kdir * kspeed, launch)
	model.punch(combo_n, launch)
	if res == "clang":
		velocity = -dir * 14.0 + Vector3.UP * 3.0
		rig.add_shake(0.25)
		Game.style_event.emit("CLANG — need more speed", 0.0)
		combo_n = 0
		combo_t = 0.0
		strike_cd = 0.35
		return
	Game.hit_confirmed.emit()
	Game.damage_number.emit(e.aim_center(), dmg, Color(1.0, 0.85, 0.4) if not launch else Color(1.0, 0.5, 0.2))
	add_tempo(tuning.gain_hit)
	if res == "kill":
		register_kill()
	if launch:
		last_launched = e
		Game.style_event.emit("LAUNCH", 0.0)
		velocity = dir * closing * 0.3
	else:
		velocity = ev + dir * 2.0
	strike_cd = 0.1
	rig.add_shake(clampf(0.1 + dmg * 0.002, 0.1, 0.7))
	Game.flash(e.aim_center() - dir * e.hit_radius(), Color(1.0, 0.85, 0.5), 1.5 + dmg * 0.015, 0.15)
	Game.hitstop(clampf(tuning.hitstop_base + dmg * 0.0004, 0.0, 0.14))


func _vanish_candidate() -> Node3D:
	for e in [lock_target, last_launched]:
		if e != null and is_instance_valid(e) and e.is_alive() and e.launched() and e.aim_center().distance_to(aim_center()) < 90.0:
			return e
	return null


func vanish_ready() -> bool:
	return tempo >= tuning.vanish_min_tempo and _vanish_candidate() != null


## Blink ahead of a launched enemy and spike it back the way it came (or down,
## if it's high up). Its own speed is the damage.
func _try_vanish() -> void:
	var e := _vanish_candidate()
	if e == null:
		return
	if tempo < tuning.vanish_min_tempo:
		Game.style_event.emit("VANISH needs rank B", 0.0)
		return
	tempo -= tuning.vanish_cost
	var ev: Vector3 = e.velocity
	var evd := ev.normalized()
	var old := global_position
	global_position = e.aim_center() + evd * 5.0 + Vector3.UP * 0.6
	reset_physics_interpolation()
	Game.flash(old, Color(0.5, 0.9, 1.0, 0.7), 3.0, 0.3)
	Game.flash(global_position, Color(0.6, 0.95, 1.0), 3.5, 0.2)
	var high := _height_above_ground(e.aim_center()) > 10.0
	var dir := (Vector3.DOWN - evd * 0.35).normalized() if high else -evd
	var dmg := strike_damage(ev.length() + tuning.dash_bonus) * 1.2
	var res: String = e.take_hit(dmg, dir * (tuning.launch_speed + ev.length() * 0.6), true)
	model.spike()
	velocity = -dir * 4.0
	var look: Vector3 = e.aim_center() - global_position
	rotation.y = atan2(-look.x, -look.z)
	if res == "clang":
		Game.style_event.emit("CLANG — need more speed", 0.0)
		return
	last_launched = e
	last_strike_damage = dmg
	add_tempo(tuning.gain_vanish, "VANISH")
	Game.hit_confirmed.emit()
	Game.damage_number.emit(e.aim_center(), dmg, Color(0.6, 0.95, 1.0))
	if res == "kill":
		register_kill()
	rig.add_shake(0.5)
	Game.hitstop(0.1)


func _height_above_ground(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 200.0, Game.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return p.y - (hit.position as Vector3).y if not hit.is_empty() else 200.0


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


func _on_close_call() -> void:
	if dead:
		return
	if iframes > 0.0 or dodge_t > 0.0:
		add_tempo(tuning.gain_perfect_dodge, "PERFECT DODGE")
	else:
		add_tempo(tuning.gain_close_call, "CLOSE CALL")


# ===========================================================================
# Damage
# ===========================================================================
func take_damage(amount: float, _from := Vector3.ZERO, _knock := 0.0, ignore_iframes := false) -> void:
	if dead:
		return
	if iframes > 0.0 and not ignore_iframes:
		add_tempo(tuning.gain_perfect_dodge, "PERFECT DODGE")
		return
	ap -= amount
	damaged.emit(amount)
	if not ignore_iframes:
		add_tempo(-tuning.hit_penalty, "HIT TAKEN")
	rig.add_shake(minf(0.5, 0.1 + amount * 0.004))
	if ap <= 0.0:
		ap = 0.0
		_die()


func _die() -> void:
	dead = true
	lock_target = null
	dash_t = 0.0
	tempo = 0.0
	Game.say("MECH DOWN", Color(1, 0.3, 0.25))
	Game.flash(global_position, Color(1, 0.5, 0.2), 9.0, 0.5)
	rig.add_shake(0.8)
	await get_tree().create_timer(2.5).timeout
	place_at(spawn_xform)
	ap = tuning.ap_max
	dead = false
	Game.say("Rebooted")
