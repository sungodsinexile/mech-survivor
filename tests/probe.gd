extends Node
## Headless movement/combat probe. Run:
##   godot --headless --fixed-fps 60 --path . -- --probe
## Drives the inputs like a bot and prints measurements, then quits.

var player: PlayerMech
var fails := 0


func _ready() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _secs(t: float) -> void:
	await _frames(int(t * 60.0))


func _place(pos: Vector3, yaw: float) -> void:
	player.place_at(Transform3D(Basis(Vector3.UP, yaw), pos))
	player.velocity = Vector3.ZERO
	player.rig.pitch = -0.1


func _release_all() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "boost", "jump", "fire_right", "fire_left"]:
		Input.action_release(a)


func _hs() -> float:
	return player.horizontal_speed()


func _give(arm: String, w: WeaponData) -> void:
	player.arms[arm] = w
	player._reset_arm(arm)
	player._recalc()


func _give_part(p: PartData) -> void:
	player.parts[p.slot] = p
	player._recalc()


func _drone(pos: Vector3, still := true) -> PracticeDrone:
	var d := PracticeDrone.new()
	d.aggressive = false
	d.drop_chance = 0.0
	if still:
		d.move_speed = 0.0
	d.hover_height = pos.y
	d.position = pos
	get_tree().current_scene.add_child(d)
	return d


func _aim_at(n: Node3D) -> void:
	for k in 3:
		var cam := player.rig.cam.global_position
		var to := n.global_position - cam
		player.rig.yaw = atan2(-to.x, -to.z)
		player.rig.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		await _frames(15)


func _jump_apex(hold: float, _thrust: bool) -> float:
	var y0 := player.global_position.y
	Input.action_press("jump")
	await _secs(hold)
	Input.action_release("jump")
	var apex := 0.0
	var air := 0.0
	await _frames(2)
	while not player.is_on_floor() and air < 6.0:
		await get_tree().physics_frame
		air += 1.0 / 60.0
		apex = maxf(apex, player.global_position.y - y0)
	return apex


func check(name: String, ok: bool, detail: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + name + "  " + detail)
	if not ok:
		fails += 1


func _run() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		e.queue_free()
	await _frames(20)
	var t := player.tuning
	var lane_yaw := -PI * 0.5   # face +X along the open south lane
	print("=== MOVEMENT ===")

	# Walk
	_place(Vector3(-110, 0.2, 112), lane_yaw)
	await _secs(0.5)
	Input.action_press("move_forward")
	var t90 := -1.0
	for i in 150:
		await get_tree().physics_frame
		if t90 < 0.0 and _hs() >= 0.9 * t.walk_speed:
			t90 = i / 60.0
	check("walk speed", absf(_hs() - t.walk_speed) < 0.3, "%.2f m/s (target %.1f), 90%% in %.2fs" % [_hs(), t.walk_speed, t90])

	# Boost
	var en0 := player.en
	Input.action_press("boost")
	var peak := 0.0
	var t_top := -1.0
	for i in 180:
		await get_tree().physics_frame
		peak = maxf(peak, _hs())
		if t_top < 0.0 and _hs() >= 0.95 * t.boost_speed:
			t_top = i / 60.0
	check("boost speed", absf(_hs() - t.boost_speed) < 0.5, "%.2f m/s steady, peak %.2f (kick), 95%% at %.2fs, EN %.0f -> %.0f over 3s" % [_hs(), peak, t_top, en0, player.en])
	var x0 := player.global_position.x
	Input.action_release("boost")
	var t_skid := -1.0
	for i in 180:
		await get_tree().physics_frame
		if t_skid < 0.0 and _hs() <= t.walk_speed + 0.5:
			t_skid = i / 60.0
	check("skid back to walk", t_skid > 0.0, "%.2fs, %.1f m travelled in 3s after release" % [t_skid, player.global_position.x - x0])
	Input.action_release("move_forward")
	await _secs(1.0)

	# Boost carve: boosting +X, then steer to -Z (90 deg left)
	_place(Vector3(-110, 0.2, 115), lane_yaw)
	await _secs(0.3)
	Input.action_press("move_forward")
	Input.action_press("boost")
	await _secs(1.5)
	Input.action_release("move_forward")
	Input.action_press("move_left")
	var t_turn := -1.0
	for i in 120:
		await get_tree().physics_frame
		var v := Vector3(player.velocity.x, 0, player.velocity.z).normalized()
		if t_turn < 0.0 and v.dot(Vector3.FORWARD) > 0.97:
			t_turn = i / 60.0
	check("90-degree carve while boosting", t_turn > 0.0, "%.2fs at %.1f m/s" % [t_turn, _hs()])
	_release_all()
	await _secs(1.5)

	# Jump tap
	_place(Vector3(-100, 0.2, 112), lane_yaw)
	await _secs(0.6)
	var y0 := player.global_position.y
	Input.action_press("jump")
	await _frames(3)
	Input.action_release("jump")
	var apex := y0
	var air := 0.0
	await _frames(2)
	while not player.is_on_floor() and air < 5.0:
		await get_tree().physics_frame
		air += 1.0 / 60.0
		apex = maxf(apex, player.global_position.y)
	check("tap jump is a hop", apex - y0 < 4.0, "apex %.2f m, airtime %.2fs" % [apex - y0, air])
	await _secs(0.5)

	# Jump hold: full thruster flight
	en0 = player.en
	y0 = player.global_position.y
	Input.action_press("jump")
	apex = y0
	var min_en := en0
	air = 0.0
	await _frames(2)
	while (not player.is_on_floor() or air < 0.1) and air < 8.0:
		await get_tree().physics_frame
		air += 1.0 / 60.0
		apex = maxf(apex, player.global_position.y)
		min_en = minf(min_en, player.en)
		if air > 3.0:
			Input.action_release("jump")
	Input.action_release("jump")
	check("held jump boosts high", apex - y0 > 15.0, "apex %.1f m, thrust %.2fs, EN %.0f -> %.0f, airtime %.2fs, landing %.1f m/s, stun %.2fs" % [apex - y0, player.jump_boost_used, en0, min_en, air, player.last_landing_impact, player.stun])
	await _secs(2.0)

	# Boost jump distance
	_place(Vector3(-110, 0.2, 112), lane_yaw)
	await _secs(0.4)
	Input.action_press("move_forward")
	Input.action_press("boost")
	await _secs(1.5)
	x0 = player.global_position.x
	Input.action_press("jump")
	await _frames(3)
	Input.action_release("jump")
	air = 0.0
	await _frames(2)
	while not player.is_on_floor() and air < 5.0:
		await get_tree().physics_frame
		air += 1.0 / 60.0
	check("boost hop clears the 8 m bridge gap", player.global_position.x - x0 > 12.0, "%.1f m in %.2fs" % [player.global_position.x - x0, air])
	_release_all()
	await _secs(1.5)

	# Overheat: hover until EN empties
	_place(Vector3(-100, 0.2, 118), lane_yaw)
	await _secs(1.5)
	Input.action_press("jump")
	var hit_overheat := false
	for i in 240:
		await get_tree().physics_frame
		if player.overheated:
			hit_overheat = true
	Input.action_release("jump")
	check("thrust ends at the time limit before EN runs dry", not hit_overheat, "used %.2fs, EN left %.0f" % [player.jump_boost_used, player.en])
	await _secs(3.0)

	# Ramp up to Building A's roof
	_place(Vector3(-15, 0.2, 98), 0.0)
	await _secs(0.4)
	Input.action_press("move_forward")
	var top_y := 0.0
	var t_top_ramp := -1.0
	for i in 420:
		await get_tree().physics_frame
		top_y = maxf(top_y, player.global_position.y)
		if t_top_ramp < 0.0 and player.global_position.y > 13.5:
			t_top_ramp = i / 60.0
	Input.action_release("move_forward")
	check("walk up the ramp to the roof", top_y > 13.5, "reached y = %.1f in %.2fs" % [top_y, t_top_ramp])
	# Then onto the high bridge: turn right (east) to the roof, then north across
	_place(Vector3(0, 14.2, 50), 0.0)
	await _secs(0.3)
	Input.action_press("move_forward")
	Input.action_press("boost")
	var crossed := false
	var min_y := 99.0
	for i in 150:
		await get_tree().physics_frame
		if player.global_position.z > -3.0:
			min_y = minf(min_y, player.global_position.y)
		elif player.global_position.y > 13.5:
			crossed = true
	_release_all()
	await _secs(1.0)
	check("boost across the high bridge", crossed and min_y > 13.5, "lowest y on bridge %.1f" % min_y)

	# Hard landing from Tower D
	_place(Vector3(-40, 32.3, -15), 0.0)
	await _secs(0.5)
	Input.action_press("move_forward")
	var stunned := false
	for i in 300:
		await get_tree().physics_frame
		if player.stun > 0.0:
			stunned = true
	Input.action_release("move_forward")
	check("drop from the tower staggers", stunned, "impact %.1f m/s" % player.last_landing_impact)

	print("=== COMBAT ===")
	_place(Vector3(0, 0.2, 100), 0.0)
	var d := PracticeDrone.new()
	d.aggressive = false
	d.drop_chance = 0.0
	d.move_speed = 0.0
	d.position = Vector3(0, 6, 78)
	get_tree().current_scene.add_child(d)
	await _secs(1.0)
	for k in 3:
		var cam := player.rig.cam.global_position
		var to := d.global_position - cam
		player.rig.yaw = atan2(-to.x, -to.z)
		player.rig.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		await _frames(20)
	check("soft-lock acquires the drone", player.aim_target == d, "aim_target=%s" % str(player.aim_target))
	var hp0 := d.hp
	Input.action_press("fire_right")
	await _secs(1.0)
	Input.action_release("fire_right")
	await _secs(0.3)
	check("rifle damages the drone", d.hp < hp0, "hp %.0f -> %.0f (ammo %d)" % [hp0, d.hp, player.arm_state["R"]["ammo"]])
	if d.alive:
		d.global_position = player.global_position + Vector3(0, 6, -12)
		await _frames(5)
		hp0 = d.hp
		Input.action_press("fire_left")
		await _frames(2)
		Input.action_release("fire_left")
		await _secs(1.0)
		check("blade lunge hits", d.hp < hp0 or not d.alive, "hp %.0f -> %.0f, mech moved to z=%.1f" % [hp0, d.hp, player.global_position.z])
	d.queue_free()

	# Enemy fire hurts
	var d2 := PracticeDrone.new()
	d2.drop_chance = 0.0
	d2.burst_interval = 0.5
	d2.position = Vector3(0, 6, 60)
	_place(Vector3(0, 0.2, 96), 0.0)
	get_tree().current_scene.add_child(d2)
	var ap0 := player.ap
	await _secs(4.0)
	check("drone shots damage the mech", player.ap < ap0, "AP %.0f -> %.0f" % [ap0, player.ap])
	d2.queue_free()
	await _frames(5)

	print("=== SALVAGE ===")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 5:
		var w := Loot.roll_weapon(rng)
		print("  weapon: %s  quirk=%s dmg=%.1f int=%.3f mag=%d wt=%.1f" % [w.display_name, w.quirk, w.damage, w.fire_interval, w.mag_size, w.weight])
	for i in 5:
		var p := Loot.roll_part(rng)
		print("  part: %s  %s wt=%.1f" % [p.display_name, str(p.mods), p.weight])
	_place(Vector3(0, 0.2, 100), 0.0)
	var item := Loot.roll_weapon(rng, "shotgun")
	var pk := Pickup.spawn(get_tree().current_scene, player.global_position + Vector3(0, 0, -2), item)
	await _frames(5)
	check("pickup in range", player.current_pickup == pk, "")
	Input.action_press("equip_right")
	await _frames(2)
	Input.action_release("equip_right")
	await _frames(2)
	var dropped := get_tree().get_nodes_in_group("pickup").size()
	check("equip swaps R-arm and drops the old weapon", player.arms["R"] == item and dropped >= 1, "R=%s, pickups on map=%d, load %.1f/%.1f" % [player.arms["R"].display_name, dropped, player.load_weight, player.load_cap])
	var part := Loot.roll_part(rng, "BOOSTER")
	var pk2 := Pickup.spawn(get_tree().current_scene, player.global_position + Vector3(0, 0, -2), part)
	await _frames(5)
	player.equip(pk2, "R")
	await _frames(2)
	check("part changes stats", player.parts["BOOSTER"] == part, "boost_speed now %.2f (base %.1f)" % [player.s("boost_speed"), t.boost_speed])

	print("=== NEW ITEMS ===")
	var last_dmg := [0.0]
	Game.damage_number.connect(func(_p, a, _c): last_dmg[0] = a)
	var baseline_arms := player.arms.duplicate()
	var baseline_parts := player.parts.duplicate()

	# Railgun: full charge one-shots a drone and pierces a second one behind it
	_give("R", Loot.base_weapon("railgun"))
	_place(Vector3(-110, 0.2, 115), -PI * 0.5)
	var r1 := _drone(Vector3(-85, 6, 115))
	var r2 := _drone(Vector3(-81, 6, 115))
	await _frames(30)
	await _aim_at(r1)
	var vz0 := player.global_position.x
	Input.action_press("fire_right")
	await _secs(1.3)
	var full: float = player.arm_state["R"]["charge"]
	Input.action_release("fire_right")
	await _frames(20)
	check("railgun charges, one-shots and pierces", full >= 1.0 and not r1.alive and r2.hp < r2.max_hp, "charge %.2f, front drone alive=%s, back drone hp %.0f, shoved back %.1f m" % [full, r1.alive, r2.hp, vz0 - player.global_position.x])
	r1.queue_free()
	r2.queue_free()
	await _secs(0.5)

	# Missiles: lock and hit a strafing drone
	var mw := Loot.base_weapon("missiles")
	_give("R", mw)
	_place(Vector3(-110, 0.2, 115), -PI * 0.5)
	var dm := _drone(Vector3(-70, 8, 115), false)
	await _frames(20)
	await _aim_at(dm)
	var locked := player.missile_lock == dm
	var hpm := dm.hp
	Input.action_press("fire_right")
	await _frames(3)
	Input.action_release("fire_right")
	await _secs(2.5)
	check("missiles lock and hit a moving drone", locked and dm.hp < hpm - mw.damage, "locked=%s, hp %.0f -> %.0f (volley max %.0f)" % [locked, hpm, dm.hp, mw.damage * mw.pellets])
	dm.queue_free()
	await _secs(0.3)

	# Pile driver: standing strike vs boosting strike
	var pw := Loot.base_weapon("pile")
	_give("L", pw)
	_place(Vector3(-110, 0.2, 115), -PI * 0.5)
	var dp := _drone(Vector3(-105.5, 5.5, 115))
	dp.max_hp = 2000.0
	dp.hp = 2000.0
	await _frames(20)
	await _aim_at(dp)
	last_dmg[0] = 0.0
	Input.action_press("fire_left")
	await _frames(2)
	Input.action_release("fire_left")
	await _secs(0.6)
	var stand_dmg: float = last_dmg[0]
	dp.queue_free()
	_place(Vector3(-110, 0.2, 115), -PI * 0.5)
	var dp2 := _drone(Vector3(-50, 5.0, 115))
	dp2.max_hp = 2000.0
	dp2.hp = 2000.0
	await _frames(20)
	last_dmg[0] = 0.0
	Input.action_press("move_forward")
	Input.action_press("boost")
	var struck := false
	for i in 240:
		await get_tree().physics_frame
		var cam := player.rig.cam.global_position
		var to := dp2.global_position - cam
		player.rig.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		player.rig.yaw = atan2(-to.x, -to.z)
		if not struck and player.aim_center().distance_to(dp2.global_position) < 9.0:
			Input.action_press("fire_left")
			struck = true
		elif struck:
			Input.action_release("fire_left")
		if struck and last_dmg[0] > 0.0:
			break
	_release_all()
	await _secs(0.5)
	check("pile driver hits harder at speed", last_dmg[0] > stand_dmg * 2.0 and stand_dmg > 0.0, "standing %.0f, boosting %.0f" % [stand_dmg, last_dmg[0]])
	dp2.queue_free()
	await _secs(1.0)

	# Tether: reel up Tower D's south face
	_give("R", Loot.base_weapon("grapple"))
	_place(Vector3(-40, 0.2, 4), 0.0)
	await _frames(20)
	var cam2 := player.rig.cam.global_position
	var face := Vector3(-40, 26, -10)
	player.rig.pitch = atan2(face.y - cam2.y, Vector2(face.x - cam2.x, face.z - cam2.z).length())
	await _frames(10)
	Input.action_press("fire_right")
	var top := 0.0
	await _frames(2)
	var attached := player.grapple_arm == "R"
	for i in 180:
		await get_tree().physics_frame
		top = maxf(top, player.global_position.y)
	var hang_z := player.global_position.z
	Input.action_release("fire_right")
	await _frames(2)
	check("tether reels up the tower", attached and top > player.anchor.y - 5.0 and top > 10.0, "attached=%s, rose to y=%.1f (anchor %.1f), z=%.1f, released at %.1f m/s" % [attached, top, player.anchor.y, hang_z, player.velocity.length()])
	await _secs(3.0)

	# Tether swing-fling: attach to the bridge underside area from the trench edge... use the overpass
	_place(Vector3(-30, 0.2, -20), 0.0)
	await _frames(20)
	cam2 = player.rig.cam.global_position
	var deck := Vector3(-30, 8.6, -45)
	player.rig.pitch = atan2(deck.y - cam2.y, Vector2(deck.x - cam2.x, deck.z - cam2.z).length())
	await _frames(10)
	Input.action_press("move_forward")
	Input.action_press("boost")
	await _secs(0.5)
	Input.action_press("fire_right")
	var peak_speed := 0.0
	for i in 70:
		await get_tree().physics_frame
		peak_speed = maxf(peak_speed, player.velocity.length())
	Input.action_release("fire_right")
	_release_all()
	check("boost + tether builds speed", peak_speed > 27.0, "peak %.1f m/s (boost alone 26)" % peak_speed)
	await _secs(3.0)

	# Tether yanks a drone
	_place(Vector3(-110, 0.2, 115), -PI * 0.5)
	var dy := _drone(Vector3(-70, 7, 115))
	await _frames(20)
	await _aim_at(dy)
	var dist0 := dy.global_position.distance_to(player.global_position)
	Input.action_press("fire_right")
	await _frames(3)
	Input.action_release("fire_right")
	await _frames(4)
	var stunned_d := dy.stun_t > 0.0
	await _secs(1.2)
	check("tether yanks a drone in", stunned_d and dy.global_position.distance_to(player.global_position) < dist0 * 0.5, "%.0f m -> %.0f m, stunned=%s" % [dist0, dy.global_position.distance_to(player.global_position), stunned_d])
	dy.queue_free()

	# Tether pulls salvage
	var far_item := Pickup.spawn(get_tree().current_scene, Vector3(-80, 0.2, 115), Loot.roll_weapon(rng, "rifle"))
	await _frames(5)
	player.rig.yaw = -PI * 0.5
	cam2 = player.rig.cam.global_position
	player.rig.pitch = atan2(0.8 - cam2.y, -80.0 - cam2.x)
	await _frames(10)
	Input.action_press("fire_right")
	await _frames(3)
	Input.action_release("fire_right")
	await _secs(0.8)
	check("tether pulls salvage to you", far_item.global_position.distance_to(player.global_position) < 7.0, "crate now %.1f m away" % far_item.global_position.distance_to(player.global_position))
	far_item.queue_free()

	# Reverse-joint legs
	var legs := Loot.roll_part(rng, "FRAME", "Reverse-Joint")
	_give_part(legs)
	_place(Vector3(-100, 0.2, 112), -PI * 0.5)
	await _secs(0.5)
	var y_tap := await _jump_apex(0.06, false)
	await _secs(0.5)
	Input.action_press("jump")
	var y_hold := 0.0
	for i in 40:
		await get_tree().physics_frame
		y_hold = maxf(y_hold, player.global_position.y - 0.2)
	var crouched := player.leap_charge > 0.5
	Input.action_release("jump")
	var x_start := player.global_position.x
	var apex_leap := 0.0
	air = 0.0
	await _frames(2)
	while not player.is_on_floor() and air < 6.0:
		await get_tree().physics_frame
		air += 1.0 / 60.0
		apex_leap = maxf(apex_leap, player.global_position.y - 0.2)
	check("reverse-joint: hold crouches without thrust, release leaps", crouched and y_hold < 0.5 and apex_leap > y_tap * 3.0, "tap hop %.1f m, full leap %.1f m, airtime %.2fs, used EN=%s" % [y_tap, apex_leap, air, player.en < player.en_max - 1.0])
	await _secs(0.5)
	Input.action_press("move_forward")
	await _secs(0.5)
	Input.action_press("jump")
	await _secs(0.55)
	Input.action_release("jump")
	await _frames(10)
	Input.action_press("jump")
	var thrusted := false
	x_start = player.global_position.x
	air = 0.0
	while not player.is_on_floor() and air < 6.0:
		await get_tree().physics_frame
		air += 1.0 / 60.0
		thrusted = thrusted or player.jump_boosting
	Input.action_release("jump")
	_release_all()
	check("reverse-joint: running leap + air thrust", thrusted, "covered %.1f m (plus the run-up), thrust in air=%s" % [player.global_position.x - x_start, thrusted])

	player.arms = baseline_arms
	player.parts = baseline_parts
	for a in ["R", "L"]:
		player._reset_arm(a)
	player._recalc()
	await _secs(1.0)

	print("=== CHECKPOINT ===")
	_place(Vector3(0, 6.2, -112), 0.0)
	await _frames(10)
	check("checkpoint ends the sector", get_tree().current_scene.finished and Game.saved_loadout != null, "sector now %d" % Game.sector)

	print("=== DONE: %d failures ===" % fails)
	get_tree().quit(fails)
