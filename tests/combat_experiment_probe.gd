extends "res://tests/probe_base.gd"
## --pack --course=speedway --test=res://tests/combat_experiment_probe.gd

class Coast:
	func begin_launch() -> void:
		pass
	func drive(_m: RacerMech) -> Dictionary:
		return {"throttle": 0.0, "steer": 0.0}

func _run() -> void:
	await _frames(4)
	if TuningStore.shared_test():
		check("new race defaults loaded", Game.start_energy_empty and Game.armor_active_only and is_equal_approx(Game.boost_recharge_scale, 0.5) and Game.contact_mode == "reflexive" and Game.ranged_enabled and Game.ranged_mode == "concussive" and not Game.ai_ranged_enabled)
		check("new AI defaults loaded", Game.pilot_settings.efficient_propulsion and is_equal_approx(Game.pilot_settings.boost_start_buffer, 0.25))
		check("opening grid cannot fire before GO", not player.ranged_can_fire())
	Game.boost_input_mode = "hybrid"
	Game.armor_active_only = true
	Game.start_energy_empty = false
	Game.contact_mode = "reflexive"
	Game.ranged_enabled = true
	Game.ranged_mode = "precision"
	Game.ai_ranged_enabled = false
	race.count_t = 0.01
	await _frames(5)
	var peer: RacerMech = race.pack.rivals[0]
	for other: RacerMech in race.pack.rivals:
		other.bot = Coast.new()
		if other != peer:
			race.pack.records[other]["finish"] = 0.1
			other.locked = true
			other.collision_layer = 0
			other.global_position += Vector3.UP * 200.0
	player.bot = Coast.new()
	var xf := race.course.respawn_xform(100.0)
	player.place_at(xf, 45.0)
	peer.place_at(xf, 45.0)
	peer.global_position += player.heading.cross(player.floor_n).normalized() * 3.5
	player.grounded = true
	peer.grounded = true
	var energy := player.fuel
	var armor := peer.armor_charge
	var before := peer.velocity
	check("reflex shove activates without input and immediately transfers momentum", player._try_reflex_shove() and player.reflex_hits == 1 and peer.velocity != before)
	check("reflex shove does not spend energy and damages armor", is_equal_approx(player.fuel, energy) and peer.armor_charge < armor and peer.disruption_remaining > 0.0)
	check("shove cannot repeat in same encounter", not player._try_reflex_shove())
	Game.contact_mode = "enhanced"
	player.place_at(xf, 0.0)
	peer.place_at(xf, 0.0)
	peer.global_position += player.heading * 40.0
	player.grounded = true
	peer.grounded = true
	await _frames(3)
	check("forward prediction sees target at range", player._ranged_candidate() == peer)
	energy = player.fuel
	armor = peer.armor_charge
	check("shot fires without homing or a committed boost", player._try_ranged() and player.ranged_shots == 1 and is_equal_approx(player.fuel, energy-player.tuning.ranged_cost))
	check("cooldown blocks immediate second shot", not player._try_ranged())
	await _frames(15)
	check("swept projectile impacts rival", player.ranged_hits == 1 and peer.armor_charge < armor)
	check("AI gun disabled independently", not peer.ranged_can_fire())
	Game.ai_ranged_enabled = true
	check("AI gun shares real resource rule", peer.ranged_can_fire())
	Game.ai_ranged_enabled = false
	player.ranged_cd = 0.0
	player.fuel = 0.0
	var own_armor := player.armor_charge
	check("no armor-backed shots", not player._try_ranged() and is_equal_approx(player.armor_charge, own_armor))
	player.fuel = player.tuning.fuel_max
	player.place_at(xf, 0.0)
	peer.place_at(xf, 0.0)
	peer.global_position += player.heading * 40.0
	await _frames(2)
	check("second shot emits", player._try_ranged())
	peer.global_position += player.heading.cross(player.floor_n).normalized() * 12.0
	await _frames(25)
	check("moving out of line evades shot, energy not refunded", player.ranged_shots == 2 and player.ranged_hits == 1 and player.ranged_spent > player.tuning.ranged_cost)
	player.place_at(xf, 0.0)
	peer.place_at(xf, 0.0)
	peer.global_position += player.heading * 40.0
	var wall := StaticBody3D.new()
	wall.collision_layer = Game.LAYER_WORLD
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5.0, 5.0, 5.0)
	col.shape = box
	wall.add_child(col)
	add_child(wall)
	wall.global_position = player.ranged_origin() + player.heading * 20.0
	await _frames(3)
	check("world occlusion removes predictive cue", player._ranged_candidate() == null)
	Game.ranged_mode = "assisted"
	energy = player.fuel
	check("wall blocks assisted lock and no shot is charged", player._ranged_candidate() == null and not player._try_ranged() and is_equal_approx(player.fuel, energy))
	Game.ranged_mode = "precision"
	check("shot still allowed without cue", player._try_ranged())
	await _frames(25)
	check("world occlusion stops pulse", player.ranged_shots == 3 and player.ranged_hits == 1)
	wall.queue_free()
	player.place_at(xf, 0.0)
	player.bot = null
	Input.action_press("fire")
	await _frames(2)
	Input.action_release("fire")
	check("R1/F input sends exactly one shot on press", player.ranged_presses == 1 and player.ranged_shots == 4)
	player.bot = Coast.new()
	# Assisted lock and actual lateral displacement through the same real projectile.
	Game.ranged_mode = "assisted"
	player.place_at(xf, 45.0)
	peer.place_at(xf, 45.0)
	var right := player.heading.cross(player.floor_n).normalized()
	peer.global_position += player.heading * 40.0 + right * 8.0
	await _frames(3)
	check("off-axis rival acquires a lock in assisted mode", player.ready_ranged_target() == peer and player.ranged_lock_acquisitions > 0)
	var lock_count := player.ranged_lock_acquisitions
	await _frames(4)
	check("continuous target does not repeatedly reacquire", player.ready_ranged_target() == peer and player.ranged_lock_acquisitions == lock_count)
	check("no steering adjustment required for assisted lead", player._intercept_direction(peer).dot(player.heading) < 0.999 and player._intercept_direction(peer).length() > 0.99)
	var prior_hits := player.ranged_hits
	check("assisted shot spends energy with valid lock", player._try_ranged())
	await _frames(18)
	check("off-axis assisted shot hits by actual flight", player.ranged_hits == prior_hits + 1)
	player.place_at(xf, 45.0)
	peer.place_at(xf, 45.0)
	peer.global_position -= player.heading * 15.0
	await _frames(3)
	energy = player.fuel
	check("rear target cannot lock or consume energy", player.ready_ranged_target() == null and not player._try_ranged() and is_equal_approx(player.fuel, energy))
	player.place_at(xf, 45.0)
	peer.place_at(xf, 45.0)
	peer.global_position += player.heading * 40.0 + right * 8.0
	await _frames(3)
	check("assisted miss fired from valid lock", player._try_ranged())
	peer.global_position += right * 12.0
	await _frames(25)
	check("assisted shot does not follow evading target", player.ranged_hits == prior_hits + 1)
	Game.ranged_mode = "concussive"
	player.place_at(xf, 55.0)
	peer.place_at(xf, 55.0)
	peer.tuning.mass = 1.0
	peer.global_position += player.heading * 40.0 + right * 7.0
	await _frames(3)
	var lateral_before := player.ranged_lateral_delta_v
	prior_hits = player.ranged_hits
	check("concussive shell locks and fires", player.ready_ranged_target() == peer and player._try_ranged())
	await _frames(13)
	check("concussive shell imparts real tuned sideways velocity", player.ranged_hits == prior_hits + 1 and player.ranged_lateral_delta_v - lateral_before > 19.0 and peer.velocity.dot(right) > 5.0)
	check("concussion leaves victim with steering and no forced spin", peer.spin_t == 0.0 and peer.disruption_remaining > 0.0)
	var gap := (peer.global_position - player.global_position).dot(right)
	await _frames(15)
	check("concussion carries rival further out of its line", (peer.global_position - player.global_position).dot(right) > gap + 1.0)
	peer.tuning.mass = 3.0
	peer.velocity = peer.heading * 55.0
	lateral_before = player.ranged_lateral_delta_v
	player.resolve_ranged_hit(peer, peer.ranged_origin(), player.tuning.ranged_disruption, 0.0, right * 20.0, true)
	check("heavier chassis receives proportionally smaller impulse", absf(player.ranged_lateral_delta_v - lateral_before - 20.0 / 3.0) < 0.01)
	check("R1 is assigned to fire action", InputMap.action_get_events("fire").any(func(e): return e is InputEventJoypadButton and e.button_index == JOY_BUTTON_RIGHT_SHOULDER))
	var driver := preload("res://scripts/race/predictive_driver.gd").new(race.course)
	driver.settings.boost_start_buffer = 0.25
	var threshold := player.propulsion_threshold()
	check("AI waits for fresh useful energy", driver._budget(player, threshold + 0.1, player.armor_charge, 0) == 0.0)
	check("AI already committed uses armor reserve", driver._budget(player, 0.0, player.armor_charge, 1) > 0.0)
	check("AI starts when its extra charge is available", driver._budget(player, threshold + 0.25, player.armor_charge, 0) > 0.0)
	driver.settings.boost_start_buffer = 0.0
	check("AI comparator preserves earlier start behavior", driver._budget(player, threshold, player.armor_charge, 0) > 0.0)
	check("combat fields align with telemetry", race.telemetry.racers.all(func(e): return e.samples[-1].size() == race.telemetry.COLUMNS.size()))
	check("ranged press, shot and opportunity columns are distinct", "ranged_presses" in race.telemetry.COLUMNS and "ranged_shots" in race.telemetry.COLUMNS and "ranged_ready_seconds" in race.telemetry.COLUMNS)
	get_tree().quit(1 if fails else 0)
