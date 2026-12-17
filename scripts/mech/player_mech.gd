class_name PlayerMech
extends CharacterBody3D
## The player's mech: movement (walk, ground boost, jump, jump boost), energy,
## armor, two arm weapons, three internal parts, and picking up salvage.

signal loadout_changed
signal damaged(amount: float)

@export var tuning: MechTuning

var model: MechModel
var rig: CameraRig

# --- loadout ---------------------------------------------------------------
var arms := {"R": null, "L": null}
var parts := {"BOOSTER": null, "GENERATOR": null, "FRAME": null}
var arm_state := {"R": {"ammo": 0, "cd": 0.0, "reload": 0.0, "charge": 0.0}, "L": {"ammo": 0, "cd": 0.0, "reload": 0.0, "charge": 0.0}}
var mult := {}
var load_weight := 0.0
var load_cap := 60.0
var load_mult := 1.0

# --- state -----------------------------------------------------------------
var ap := 1600.0
var ap_max := 1600.0
var en := 100.0
var en_max := 100.0
var en_delay := 0.0
var overheated := false
var boosting := false
var boost_toggle := false
var jump_boosting := false
var jump_boost_used := 0.0
var jump_hold := 0.0
var jump_pressed_on_ground := false
var coyote := 0.0
var jump_buffer_t := 0.0
var stun := 0.0
var dead := false
var lunge_t := 0.0
var lunge_dir := Vector3.FORWARD
var lunge_target: Node3D = null
var lunge_weapon: WeaponData = null
var recovery_t := 0.0
var prev_vy := 0.0
var was_on_floor := true
var wish_dir := Vector3.ZERO
var aim_point := Vector3.ZERO
var aim_target: Node3D = null
var current_pickup: Pickup = null
var spawn_xform := Transform3D.IDENTITY
var last_landing_impact := 0.0

# --- legs --------------------------------------------------------------------
const LEAP_MAX := 0.55
var leg_type := "biped"
## Reverse-joint legs: seconds spent crouching for a leap, or -1 when not charging.
var leap_charge := -1.0

# --- special weapons ---------------------------------------------------------
var lunge_kind := "blade"
var pile_speed := 0.0
var missile_lock: Node3D = null
var grapple_arm := ""
var anchor := Vector3.ZERO
var rope_len := 0.0
var cable: MeshInstance3D
var cable_flash_t := 0.0
var cable_flash_to := Vector3.ZERO
var cable_flash_arm := "R"


func _ready() -> void:
	add_to_group("player")
	add_to_group("damageable")
	collision_layer = Game.LAYER_PLAYER
	collision_mask = Game.LAYER_WORLD | Game.LAYER_ENEMY
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.7
	if tuning == null:
		tuning = MechTuning.new()
	if get_node_or_null("Collision") == null:
		var cs := CollisionShape3D.new()
		cs.name = "Collision"
		var cap := CapsuleShape3D.new()
		cap.radius = 1.1
		cap.height = 4.6
		cs.shape = cap
		cs.position.y = 2.3
		add_child(cs)
	model = MechModel.new()
	model.name = "Model"
	add_child(model)
	rig = CameraRig.new()
	rig.name = "CameraRig"
	rig.player = self
	add_child(rig)
	cable = MeshInstance3D.new()
	var cbm := BoxMesh.new()
	cbm.size = Vector3(0.16, 0.16, 1.0)
	cable.mesh = cbm
	cable.material_override = Game.glow_mat(Color(0.7, 1.0, 0.6), 2.5)
	cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cable.top_level = true
	cable.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cable.visible = false
	add_child(cable)
	if Game.saved_loadout != null:
		var lo: Dictionary = Game.saved_loadout
		arms = (lo["arms"] as Dictionary).duplicate()
		parts = (lo["parts"] as Dictionary).duplicate()
	else:
		arms = {"R": Loot.stock_rifle(), "L": Loot.stock_blade()}
		parts = {"BOOSTER": Loot.stock_part("BOOSTER"), "GENERATOR": Loot.stock_part("GENERATOR"), "FRAME": Loot.stock_part("FRAME")}
	for arm in ["R", "L"]:
		_reset_arm(arm)
	_recalc()
	ap = ap_max
	en = en_max
	spawn_xform = global_transform


func place_at(xform: Transform3D) -> void:
	global_transform = xform
	spawn_xform = xform
	rig.yaw = xform.basis.get_euler().y
	rig.snap()
	reset_physics_interpolation()


func get_loadout() -> Dictionary:
	return {"arms": arms.duplicate(), "parts": parts.duplicate()}


## Effective stat: tuning value times every part's multiplier for it.
func s(prop: String) -> float:
	return float(tuning.get(prop)) * float(mult.get(prop, 1.0))


func is_alive() -> bool:
	return not dead


func aim_center() -> Vector3:
	return global_position + Vector3.UP * 2.6


func hit_radius() -> float:
	return 1.6


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


# ===========================================================================
# Physics
# ===========================================================================
func _physics_process(dt: float) -> void:
	if dead:
		velocity = velocity.move_toward(Vector3.ZERO, 30.0 * dt)
		velocity.y -= tuning.gravity * dt
		move_and_slide()
		return

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	wish_dir = Basis(Vector3.UP, rig.yaw) * Vector3(input.x, 0.0, input.y)
	if wish_dir.length() > 1.0:
		wish_dir = wish_dir.normalized()
	var on_floor := is_on_floor()

	stun = maxf(0.0, stun - dt)
	recovery_t = maxf(0.0, recovery_t - dt)
	coyote = tuning.coyote_time if on_floor else maxf(0.0, coyote - dt)
	if Input.is_action_just_pressed("jump"):
		jump_buffer_t = tuning.jump_buffer
		jump_pressed_on_ground = on_floor or coyote > 0.0
	else:
		jump_buffer_t = maxf(0.0, jump_buffer_t - dt)

	_update_boost_state(on_floor)
	_update_aim()

	if lunge_t > 0.0:
		if grapple_arm != "":
			_detach_grapple()
		_process_lunge(dt)
	else:
		_move_horizontal(dt, on_floor)
		_move_vertical(dt, on_floor)
		_apply_grapple(dt)
		rotation.y = rotate_toward(rotation.y, rig.yaw, deg_to_rad(tuning.body_turn_speed) * dt)

	prev_vy = velocity.y
	move_and_slide()
	_check_landing()
	_update_energy(dt)
	_update_weapons(dt)
	_update_pickups()


func _update_boost_state(on_floor: bool) -> void:
	var want: bool
	if tuning.boost_hold_to_boost:
		want = Input.is_action_pressed("boost")
	else:
		if Input.is_action_just_pressed("boost"):
			boost_toggle = not boost_toggle
		# Toggle mode switches itself off when you stop on the ground.
		if boost_toggle and on_floor and wish_dir.length() < 0.1 and horizontal_speed() < 1.0:
			boost_toggle = false
		want = boost_toggle
	want = want and not overheated and en > 0.0 and stun <= 0.0 and recovery_t <= 0.0
	if want and not boosting:
		boosting = true
		en -= s("boost_start_en_cost")
		en_delay = s("en_regen_delay")
		if wish_dir.length() > 0.1:
			var kick := s("boost_kick")
			var hv := Vector3(velocity.x, 0.0, velocity.z)
			# Kick toward the stick, keeping whatever speed you had that way.
			var along := maxf(0.0, hv.dot(wish_dir.normalized()))
			var new_h := wish_dir.normalized() * (along + kick) + (hv - wish_dir.normalized() * hv.dot(wish_dir.normalized())) * 0.5
			velocity.x = new_h.x
			velocity.z = new_h.z
			model.boost_burst()
			rig.add_shake(0.12)
	elif not want:
		boosting = false


func _move_horizontal(dt: float, on_floor: bool) -> void:
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	var spd_mult := load_mult * (0.25 if stun > 0.0 else 1.0) * (0.45 if leap_charge >= 0.0 else 1.0)
	var walk := s("walk_speed") * spd_mult
	if boosting:
		var top := (s("boost_speed") if on_floor else s("air_boost_speed")) * spd_mult
		var accel := s("boost_accel") if on_floor else s("air_boost_accel")
		hv = _boost_steer(hv, top, accel, dt)
	elif on_floor:
		var target := wish_dir * walk
		if hv.length() > walk + 0.5:
			# Skid: bleed off boost momentum, steering a little.
			hv = hv.move_toward(target, tuning.boost_release_decel * dt)
		else:
			var rate := tuning.walk_accel if wish_dir.length() > 0.05 else tuning.walk_decel
			hv = hv.move_toward(target, rate * dt)
	else:
		# Air: steer, but never gain speed past what you had (or walk speed).
		var cap := maxf(hv.length(), walk)
		hv += wish_dir * tuning.air_accel * dt
		if hv.length() > cap:
			hv = hv.normalized() * cap
		if wish_dir.length() < 0.05:
			hv = hv.move_toward(Vector3.ZERO, 2.0 * dt)
	velocity.x = hv.x
	velocity.z = hv.z


## Boosting carves: the velocity direction turns toward the stick at a limited rate,
## so high speed has momentum. Asking for a sharp reversal brakes instead.
func _boost_steer(hv: Vector3, top: float, accel: float, dt: float) -> Vector3:
	var speed := hv.length()
	if wish_dir.length() < 0.1:
		return hv.move_toward(Vector3.ZERO, tuning.boost_release_decel * dt)
	var wish := wish_dir.normalized()
	if speed < 1.0:
		return wish * minf(speed + accel * dt, top)
	var dir := hv / speed
	var angle := dir.signed_angle_to(wish, Vector3.UP)
	if absf(angle) > deg_to_rad(tuning.boost_brake_angle):
		speed = move_toward(speed, 0.0, accel * 1.6 * dt)
		if speed < 3.0:
			dir = wish
	else:
		var max_turn := deg_to_rad(s("boost_turn_rate")) * dt
		dir = dir.rotated(Vector3.UP, clampf(angle, -max_turn, max_turn))
		# Speed above top (from a kick) decays toward top; below it, accelerate.
		if speed > top:
			speed = move_toward(speed, top, tuning.boost_release_decel * 0.5 * dt)
		else:
			speed = move_toward(speed, top, accel * dt)
	return dir * speed


func _move_vertical(dt: float, on_floor: bool) -> void:
	var jump_down := Input.is_action_pressed("jump")
	var vy := velocity.y

	var reverse := leg_type == "reverse"
	if reverse:
		# Reverse-joint: pressing jump on the ground crouches; releasing leaps.
		# A quick tap is a normal hop; a full crouch (LEAP_MAX) is a huge, EN-free leap.
		if on_floor and stun <= 0.0:
			if leap_charge < 0.0 and jump_buffer_t > 0.0:
				leap_charge = 0.0
				jump_buffer_t = 0.0
			if leap_charge >= 0.0:
				if jump_down:
					leap_charge = minf(leap_charge + dt, LEAP_MAX)
				else:
					_leap()
					vy = velocity.y
					on_floor = false
		elif not on_floor:
			leap_charge = -1.0
	elif jump_buffer_t > 0.0 and (on_floor or coyote > 0.0) and stun <= 0.0:
		vy = s("jump_velocity")
		jump_buffer_t = 0.0
		coyote = 0.0
		jump_hold = 0.0
		jump_pressed_on_ground = true
		on_floor = false
		floor_snap_length = 0.0
		model.jump_kick()

	if jump_down:
		jump_hold += dt
	else:
		jump_hold = 0.0
		jump_boosting = false
		jump_pressed_on_ground = false
		if on_floor:
			jump_boost_used = 0.0

	# Holding jump: thrusters. After a ground jump wait jump_boost_delay so a tap
	# stays a plain hop; a fresh press in the air fires immediately.
	var delay := (INF if reverse else tuning.jump_boost_delay) if jump_pressed_on_ground else 0.0
	var can_thrust := jump_boost_used < s("jump_boost_max_time") and en > 0.0 and not overheated and stun <= 0.0
	jump_boosting = jump_down and jump_hold >= delay and can_thrust

	if not on_floor or jump_boosting:
		vy -= tuning.gravity * dt
	if jump_boosting:
		var rise := s("jump_boost_max_rise")
		if vy < rise:
			vy = minf(vy + s("jump_boost_accel") * dt, rise)
		jump_boost_used += dt
		floor_snap_length = 0.0
	vy = maxf(vy, -tuning.max_fall_speed)
	velocity.y = vy
	if on_floor and not jump_boosting and vy <= 0.0:
		floor_snap_length = 0.7


func _leap() -> void:
	var f := clampf(leap_charge / LEAP_MAX, 0.0, 1.0)
	velocity.y = s("jump_velocity") * (1.0 + 1.4 * f)
	if wish_dir.length() > 0.1:
		var add := wish_dir.normalized() * 15.0 * f
		velocity.x += add.x
		velocity.z += add.z
	leap_charge = -1.0
	jump_hold = 0.0
	jump_pressed_on_ground = true
	coyote = 0.0
	floor_snap_length = 0.0
	model.jump_kick()
	if f > 0.4:
		rig.add_shake(0.15 + 0.2 * f)
		Game.flash(global_position + Vector3.UP * 0.3, Color(0.8, 0.7, 0.55, 0.5), 3.0 + 3.0 * f, 0.25)


func _check_landing() -> void:
	var on_floor := is_on_floor()
	if on_floor and not was_on_floor:
		var impact := -prev_vy
		last_landing_impact = impact
		var hard := s("hard_landing_speed")
		if impact > hard:
			stun = s("hard_landing_stun")
			rig.add_shake(0.55)
			model.land(1.0)
			Game.flash(global_position + Vector3.UP * 0.3, Color(0.8, 0.7, 0.55, 0.5), 5.0, 0.3)
		elif impact > 4.0:
			model.land(clampf(impact / hard, 0.15, 0.7))
			rig.add_shake(clampf(impact / hard, 0.0, 1.0) * 0.25)
	was_on_floor = on_floor


func _update_energy(dt: float) -> void:
	var draining := false
	if boosting and wish_dir.length() > 0.1:
		en -= s("boost_en_drain") * dt
		draining = true
	if jump_boosting:
		en -= s("jump_boost_en_drain") * dt
		draining = true
	if draining:
		en_delay = s("en_regen_delay")
	elif en_delay > 0.0:
		en_delay -= dt
	else:
		en = minf(en + s("en_regen") * dt, en_max)
	if en <= 0.0:
		en = 0.0
		if not overheated:
			overheated = true
			boosting = false
			jump_boosting = false
			boost_toggle = false
			en_delay = s("overheat_regen_delay")
			Game.say("EN DEPLETED", Color(1, 0.35, 0.3))
	if overheated and en >= en_max * tuning.overheat_recover_frac:
		overheated = false


# ===========================================================================
# Aim and weapons
# ===========================================================================
func _update_aim() -> void:
	var cam := rig.cam
	var origin := cam.global_position
	var fwd := -cam.global_basis.z
	aim_target = _find_lock(tuning.aim_assist_deg, 170.0)
	missile_lock = null
	for arm in ["R", "L"]:
		var w: WeaponData = arms[arm]
		if w and w.kind == "missiles":
			missile_lock = _find_lock(w.lock_deg, w.max_range)
	if aim_target != null:
		aim_point = aim_target.aim_center()
		return
	var q := PhysicsRayQueryParameters3D.create(origin, origin + fwd * 400.0, Game.LAYER_WORLD | Game.LAYER_ENEMY)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	aim_point = hit.position if not hit.is_empty() else origin + fwd * 400.0


## Closest-to-crosshair living enemy inside the cone, in range, with line of sight.
func _find_lock(cone_deg: float, range_m: float) -> Node3D:
	var cam := rig.cam
	var origin := cam.global_position
	var fwd := -cam.global_basis.z
	var space := get_world_3d().direct_space_state
	var best_node: Node3D = null
	var best := deg_to_rad(cone_deg)
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_alive():
			continue
		var to: Vector3 = e.aim_center() - origin
		if to.length() > range_m:
			continue
		var ang := fwd.angle_to(to)
		if ang < best:
			var q := PhysicsRayQueryParameters3D.create(origin, e.aim_center(), Game.LAYER_WORLD)
			if space.intersect_ray(q).is_empty():
				best = ang
				best_node = e
	return best_node


func _reset_arm(arm: String) -> void:
	var w: WeaponData = arms[arm]
	arm_state[arm] = {"ammo": w.mag_size if w else 0, "cd": 0.0, "reload": 0.0, "charge": 0.0}
	if grapple_arm == arm:
		_detach_grapple()
	if model:
		model.set_weapon(arm, w)


func _update_weapons(dt: float) -> void:
	var ui_block := Game.ui_open
	for arm in ["R", "L"]:
		var w: WeaponData = arms[arm]
		if w == null:
			continue
		var st: Dictionary = arm_state[arm]
		st["cd"] = maxf(0.0, st["cd"] - dt)
		if st["reload"] > 0.0:
			st["reload"] -= dt
			st["charge"] = 0.0
			model.set_charge(arm, 0.0)
			if st["reload"] <= 0.0:
				st["reload"] = 0.0
				st["ammo"] = w.mag_size
			continue
		var action := "fire_right" if arm == "R" else "fire_left"
		var held := Input.is_action_pressed(action) and not ui_block
		var pressed := Input.is_action_just_pressed(action) and not ui_block
		match w.category():
			"melee":
				if pressed and st["cd"] <= 0.0 and lunge_t <= 0.0 and recovery_t <= 0.0:
					_start_lunge(arm, w)
			"grapple":
				if pressed and st["cd"] <= 0.0 and grapple_arm == "" and lunge_t <= 0.0:
					_grapple_fire(arm, w)
			"charge":
				if held and st["cd"] <= 0.0 and lunge_t <= 0.0:
					if st["ammo"] > 0:
						st["charge"] = minf(1.0, st["charge"] + dt / w.charge_time)
					elif pressed:
						st["reload"] = w.reload_time
				elif st["charge"] > 0.0:
					_fire_rail(arm, w, st["charge"])
					st["charge"] = 0.0
				model.set_charge(arm, st["charge"])
			_:
				if held and st["cd"] <= 0.0 and lunge_t <= 0.0:
					if st["ammo"] > 0:
						_fire(arm, w)
					else:
						st["reload"] = w.reload_time
	if Input.is_action_just_pressed("reload") and not ui_block:
		for arm in ["R", "L"]:
			var w: WeaponData = arms[arm]
			if w and w.uses_ammo() and arm_state[arm]["reload"] <= 0.0 and arm_state[arm]["ammo"] < w.mag_size:
				arm_state[arm]["reload"] = w.reload_time


func _fire(arm: String, w: WeaponData) -> void:
	var st: Dictionary = arm_state[arm]
	var muzzle := model.muzzle_position(arm)
	var target := aim_point
	if aim_target != null and "velocity" in aim_target:
		# Lead the soft-locked target.
		var t := muzzle.distance_to(target) / w.projectile_speed
		target += (aim_target.velocity as Vector3) * t
	var base_dir := (target - muzzle).normalized()
	if w.projectile_gravity > 0.0:
		# Lob: aim up enough to roughly cancel the drop over the distance.
		var dist := muzzle.distance_to(target)
		var t2 := dist / w.projectile_speed
		base_dir = (target + Vector3.UP * 0.5 * w.projectile_gravity * t2 * t2 - muzzle).normalized()
	var scene := get_tree().current_scene
	if w.kind == "missiles":
		# Missiles pop up and out, then seek whatever was locked when they launched.
		var lock := missile_lock
		var side := Basis(Vector3.UP, rig.yaw) * Vector3.RIGHT
		for i in w.pellets:
			var fan := (float(i) / maxf(1.0, w.pellets - 1.0) - 0.5) * 2.0
			var d := (base_dir + Vector3.UP * 0.7 + side * fan * 0.6 + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.3).normalized()
			var m := Projectile.fire(scene, muzzle, d * 22.0 + velocity * 0.5, w.damage, true, w.color, 1.0,
				w.splash_radius, w.max_range / w.projectile_speed + 1.0, 0.0, true)
			m.max_speed = w.projectile_speed
			m.accel = 110.0
			m.homing_turn = w.homing_turn
			m.arm_time = 0.15 + i * 0.04
			m.homing_target = lock
			m.homing_point = aim_point
	else:
		for i in w.pellets:
			var dir := _spread(base_dir, w.spread_deg)
			Projectile.fire(scene, muzzle, dir * w.projectile_speed + velocity * 0.3, w.damage, true, w.color,
				2.2 if w.splash_radius > 0.0 else 1.0, w.splash_radius, w.max_range / w.projectile_speed, w.projectile_gravity)
	st["ammo"] -= 1
	st["cd"] = w.fire_interval
	if st["ammo"] <= 0:
		st["reload"] = w.reload_time
	rig.add_shake(w.recoil)
	model.recoil(arm)
	Game.flash(muzzle, w.color, 0.9 if w.pellets == 1 else 1.6, 0.06)


## Railgun: instant piercing beam. Damage and recoil scale with charge.
func _fire_rail(arm: String, w: WeaponData, charge: float) -> void:
	var st: Dictionary = arm_state[arm]
	var muzzle := model.muzzle_position(arm)
	var dir := (aim_point - muzzle).normalized()
	var dmg := w.damage * lerpf(0.2, 1.0, charge * charge)
	var end := muzzle + dir * w.max_range
	var excl: Array[RID] = [get_rid()]
	var victims := []
	var space := get_world_3d().direct_space_state
	for i in 8:
		var q := PhysicsRayQueryParameters3D.create(muzzle, end, Game.LAYER_WORLD | Game.LAYER_ENEMY)
		q.exclude = excl
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			break
		if (hit.collider as Node).is_in_group("enemy"):
			victims.append(hit.collider)
			excl.append(hit.rid)
		else:
			end = hit.position
			break
	for e in victims:
		e.take_damage(dmg, muzzle, dmg * 0.15)
		Game.hit_confirmed.emit()
		Game.damage_number.emit(e.aim_center(), dmg, w.color)
	Game.beam(muzzle, end, w.color, 0.12 + 0.35 * charge, 0.35)
	Game.flash(end, w.color, 1.5 + 2.0 * charge, 0.2)
	Game.flash(muzzle, w.color, 2.0 * charge + 0.5, 0.1)
	velocity -= dir * w.recoil_push * charge
	rig.add_shake(w.recoil * (0.3 + charge))
	model.recoil(arm)
	st["ammo"] -= 1
	st["cd"] = 0.3
	if st["ammo"] <= 0:
		st["reload"] = w.reload_time


func _spread(dir: Vector3, deg: float) -> Vector3:
	if deg <= 0.0:
		return dir
	var perp := dir.cross(Vector3.UP)
	if perp.length() < 0.01:
		perp = dir.cross(Vector3.RIGHT)
	perp = perp.normalized().rotated(dir, randf() * TAU)
	return dir.rotated(perp, sqrt(randf()) * deg_to_rad(deg))


# --- tether harpoon ----------------------------------------------------------
## Fire the tether along the crosshair. Hits a wall: you're attached (hold to reel,
## release to fling, jump to hop off). Hits a drone: it gets yanked to you, stunned.
## Passes near salvage: the crate is pulled to your feet.
func _grapple_fire(arm: String, w: WeaponData) -> void:
	var cam_origin := rig.cam.global_position
	var target := aim_point
	var dir := (target - cam_origin).normalized()
	var max_d := w.max_range + cam_origin.distance_to(aim_center())
	var q := PhysicsRayQueryParameters3D.create(cam_origin, cam_origin + dir * max_d, Game.LAYER_WORLD | Game.LAYER_ENEMY)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var hit_d := cam_origin.distance_to(hit.position) if not hit.is_empty() else max_d
	arm_state[arm]["cd"] = w.cooldown
	cable_flash_arm = arm
	# Salvage near the line?
	for p in get_tree().get_nodes_in_group("pickup"):
		var pp: Vector3 = (p as Node3D).global_position + Vector3.UP * 0.6
		var along := (pp - cam_origin).dot(dir)
		if along < 0.0 or along > hit_d:
			continue
		if (cam_origin + dir * along).distance_to(pp) < 3.0:
			var dest := global_position + (Basis(Vector3.UP, rig.yaw) * Vector3.FORWARD) * 3.5
			var tw := (p as Node3D).create_tween()
			tw.tween_property(p, "global_position", dest, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_callback(p._snap_down)
			_flash_cable(pp)
			return
	if hit.is_empty():
		_flash_cable(cam_origin + dir * max_d)
		return
	var col := hit.collider as Node
	if col.is_in_group("enemy") and col.has_method("yank"):
		col.yank(aim_center())
		en = maxf(0.0, en - w.en_cost)
		en_delay = s("en_regen_delay")
		_flash_cable(hit.position)
		rig.add_shake(0.15)
		return
	if overheated or en < w.en_cost:
		Game.say("Not enough EN for tether", Color(1, 0.5, 0.3))
		return
	en -= w.en_cost
	en_delay = s("en_regen_delay")
	grapple_arm = arm
	anchor = hit.position
	rope_len = aim_center().distance_to(anchor)
	Game.flash(anchor, w.color, 1.2, 0.15)
	rig.add_shake(0.1)


func _flash_cable(to: Vector3) -> void:
	cable_flash_t = 0.18
	cable_flash_to = to


func _apply_grapple(dt: float) -> void:
	if grapple_arm == "":
		return
	var w: WeaponData = arms[grapple_arm]
	var action := "fire_right" if grapple_arm == "R" else "fire_left"
	if w == null or w.kind != "grapple" or dead or not Input.is_action_pressed(action) or Game.ui_open:
		_detach_grapple()
		return
	if Input.is_action_just_pressed("jump"):
		velocity.y = maxf(velocity.y, 0.0) + 9.0
		jump_buffer_t = 0.0
		_detach_grapple()
		return
	var to := anchor - aim_center()
	var d := to.length()
	if d > w.max_range * 1.5:
		_detach_grapple()
		return
	var n := to / maxf(d, 0.01)
	rope_len = maxf(3.5, minf(rope_len, d) - w.reel_speed * dt)
	if d > 3.5:
		velocity += n * w.pull_accel * dt
	# Rope: never move away from the anchor once taut, so momentum swings around it.
	var outward := -velocity.dot(n)
	if d >= rope_len - 0.05 and outward > 0.0:
		velocity += n * outward
	if d <= 4.0:
		# Arrived: hang there with a little damping.
		velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-4.0 * dt))
	velocity = velocity.limit_length(48.0)
	floor_snap_length = 0.0


func _detach_grapple() -> void:
	if grapple_arm != "":
		var w: WeaponData = arms[grapple_arm]
		if w:
			arm_state[grapple_arm]["cd"] = w.cooldown
	grapple_arm = ""


func _process(dt: float) -> void:
	cable_flash_t = maxf(0.0, cable_flash_t - dt)
	var arm := grapple_arm if grapple_arm != "" else cable_flash_arm
	var to := anchor if grapple_arm != "" else cable_flash_to
	cable.visible = grapple_arm != "" or cable_flash_t > 0.0
	if cable.visible:
		var from := model.muzzle_position(arm)
		var d := from.distance_to(to)
		if d > 0.1:
			var up := Vector3.UP if absf((to - from).normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
			cable.global_transform = Transform3D(Basis.looking_at(to - from, up) * Basis.from_scale(Vector3(1, 1, d)), (from + to) * 0.5)


# --- melee -------------------------------------------------------------------
func _find_melee_target(range_m: float) -> Node3D:
	var best: Node3D = null
	var best_score := INF
	var origin := aim_center()
	var fwd := -rig.cam.global_basis.z
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_alive():
			continue
		var to: Vector3 = e.aim_center() - origin
		var d := to.length()
		if d > range_m + e.hit_radius():
			continue
		var ang := fwd.angle_to(to)
		if ang > deg_to_rad(40.0) and d > 4.0:
			continue
		var score := d + ang * 10.0
		if score < best_score:
			best_score = score
			best = e
	return best


func _start_lunge(arm: String, w: WeaponData) -> void:
	if overheated or en < w.en_cost:
		Game.say("Not enough EN for %s" % w.kind_label().to_lower(), Color(1, 0.5, 0.3))
		return
	en -= w.en_cost
	en_delay = s("en_regen_delay")
	lunge_weapon = w
	lunge_kind = w.kind
	if w.kind == "pile":
		# No homing: you strike where you're looking, and your speed is the damage.
		pile_speed = velocity.length()
		var fwd := -rig.cam.global_basis.z
		if is_on_floor() and fwd.y < 0.0:
			fwd.y = 0.0
		lunge_dir = fwd.normalized()
		lunge_target = null
		lunge_t = 0.12
	else:
		lunge_target = _find_melee_target(w.lunge_range)
		if lunge_target != null:
			lunge_dir = (lunge_target.aim_center() - aim_center()).normalized()
			lunge_t = w.lunge_range / w.lunge_speed
		else:
			lunge_dir = Basis(Vector3.UP, rig.yaw) * Vector3.FORWARD
			lunge_t = 0.16
	arm_state[arm]["cd"] = w.cooldown
	boosting = false
	jump_boosting = false
	model.swing(arm, w.kind)
	rig.add_shake(0.12)


func _process_lunge(dt: float) -> void:
	lunge_t -= dt
	var w := lunge_weapon
	if lunge_kind == "pile":
		velocity = lunge_dir * maxf(w.lunge_speed, pile_speed)
		for e in get_tree().get_nodes_in_group("enemy"):
			if e.is_alive():
				var to: Vector3 = e.aim_center() - aim_center()
				if to.length() < w.reach + e.hit_radius() and lunge_dir.angle_to(to) < deg_to_rad(60.0):
					lunge_t = 0.0
	else:
		if lunge_target != null and is_instance_valid(lunge_target) and lunge_target.is_alive():
			var to: Vector3 = lunge_target.aim_center() - aim_center()
			if to.length() < w.reach * 0.6 + lunge_target.hit_radius():
				lunge_t = 0.0
			else:
				lunge_dir = lunge_dir.slerp(to.normalized(), 0.35)
		velocity = lunge_dir * w.lunge_speed
	var flat := Vector2(lunge_dir.x, lunge_dir.z)
	if flat.length() > 0.1:
		rotation.y = rotate_toward(rotation.y, atan2(-lunge_dir.x, -lunge_dir.z), deg_to_rad(1440.0) * dt)
	if lunge_t <= 0.0:
		_slash()
		recovery_t = 0.15


func _slash() -> void:
	var w := lunge_weapon
	var pile := lunge_kind == "pile"
	var origin := aim_center()
	var dmg := w.damage + (w.speed_bonus * pile_speed if pile else 0.0)
	var cone := deg_to_rad(60.0 if pile else 80.0)
	var hit_any := false
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_alive():
			continue
		var to: Vector3 = e.aim_center() - origin
		var d := to.length()
		if d <= w.reach + e.hit_radius() and (d < 2.5 or lunge_dir.angle_to(to) < cone):
			e.take_damage(dmg, global_position, dmg * (0.4 if pile else 0.25))
			Game.flash(e.aim_center(), w.color, 4.5 if pile else 3.0, 0.2)
			Game.hit_confirmed.emit()
			Game.damage_number.emit(e.aim_center(), dmg, w.color)
			hit_any = true
	if pile:
		Game.flash(origin + lunge_dir * w.reach, w.color, 1.5, 0.1)
	if hit_any:
		rig.add_shake(0.6 if pile else 0.4)
		Game.hitstop(0.11 if pile else 0.07)
		if pile:
			velocity = -lunge_dir * 9.0 + Vector3.UP * 5.0
			return
	velocity *= 0.3


# ===========================================================================
# Damage
# ===========================================================================
func take_damage(amount: float, _from := Vector3.ZERO, _knock := 0.0) -> void:
	if dead:
		return
	ap -= amount
	damaged.emit(amount)
	rig.add_shake(minf(0.45, 0.08 + amount * 0.02))
	if ap <= 0.0:
		ap = 0.0
		_die()


func _die() -> void:
	dead = true
	boosting = false
	jump_boosting = false
	lunge_t = 0.0
	_detach_grapple()
	Game.say("AP DEPLETED — MECH DOWN", Color(1, 0.3, 0.25))
	Game.flash(aim_center(), Color(1, 0.5, 0.2), 9.0, 0.5)
	rig.add_shake(0.8)
	await get_tree().create_timer(2.5).timeout
	global_transform = spawn_xform
	velocity = Vector3.ZERO
	rig.yaw = spawn_xform.basis.get_euler().y
	rig.snap()
	reset_physics_interpolation()
	ap = ap_max
	en = en_max
	overheated = false
	for arm in ["R", "L"]:
		_reset_arm(arm)
	dead = false
	Game.say("Rebooted at sector start")


# ===========================================================================
# Salvage
# ===========================================================================
func _update_pickups() -> void:
	current_pickup = null
	var best := 5.5
	for p in get_tree().get_nodes_in_group("pickup"):
		var d: float = (p as Node3D).global_position.distance_to(global_position + Vector3.UP * 1.0)
		if d < best:
			best = d
			current_pickup = p
	if current_pickup == null or Game.ui_open:
		return
	if Input.is_action_just_pressed("equip_right"):
		equip(current_pickup, "R")
	elif Input.is_action_just_pressed("equip_left"):
		equip(current_pickup, "L")


func equip(p: Pickup, arm: String) -> void:
	var item: Resource = p.item
	var old: Resource = null
	if item is WeaponData:
		old = arms[arm]
		arms[arm] = item
		_reset_arm(arm)
		arm_state[arm]["cd"] = 0.3
		Game.say("%s-ARM: %s" % [arm, (item as WeaponData).display_name], Loot.QUALITY_COLORS[(item as WeaponData).quality])
	elif item is PartData:
		var part := item as PartData
		old = parts[part.slot]
		parts[part.slot] = part
		Game.say("Installed %s" % part.display_name, Loot.QUALITY_COLORS[part.quality])
	var pos := p.global_position
	p.remove_from_group("pickup")
	p.queue_free()
	if old != null:
		Pickup.spawn(get_tree().current_scene, pos, old, false)
	_recalc()


func _recalc() -> void:
	mult = {}
	load_weight = 0.0
	for arm in arms:
		var w: WeaponData = arms[arm]
		if w:
			load_weight += w.weight
	for slot in parts:
		var p: PartData = parts[slot]
		if p == null:
			continue
		load_weight += p.weight
		for k in p.mods:
			mult[k] = float(mult.get(k, 1.0)) * float(p.mods[k])
	var legs: PartData = parts["FRAME"]
	leg_type = legs.leg_type if legs else "biped"
	if model:
		model.set_legs(leg_type)
	ap_max = s("ap_max")
	en_max = s("en_max")
	load_cap = s("load_capacity")
	var over := maxf(0.0, load_weight - load_cap) / load_cap
	load_mult = clampf(1.0 - over * tuning.overweight_penalty, 0.4, 1.0)
	ap = minf(ap, ap_max)
	en = minf(en, en_max)
	loadout_changed.emit()
