extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 --path . -- --pack --course=technical --test=res://tests/armor_probe.gd

func _run() -> void:
	await _frames(5)
	var m := player
	m.set_physics_process(false)
	m.locked = false
	var t := m.tuning
	var xf := Transform3D(Basis.IDENTITY, race.course.respawn_xform(race.course.start_s + 20.0).origin)
	var cap := t.fuel_max
	var dt := 0.1
	m.reset_lab_state(xf, 15.0, true)
	m.fuel = 0.02
	m.armor_charge = 1.0
	m.boost_held = true
	var before := m.velocity
	m._sustain_boost(dt)
	check("energy-first overflow pays exact armor shortfall", is_zero_approx(m.fuel) and is_equal_approx(m.armor_charge, 1.0 - (dt * t.sustain_burn - 0.02)) and is_equal_approx(m.armor_boost_spent, dt * t.sustain_burn - 0.02))
	check("armor-backed boost delivers full acceleration", m.boosting and is_equal_approx((m.velocity - before).length(), t.sustain_accel * dt) and m.armor_overboost)
	var armor_before := m.armor_charge
	m._recharge_resources(dt)
	check("held overboost cannot trickle recharge either pool", m.fuel == 0.0 and m.armor_charge == armor_before)
	race.hud._process(dt)
	check("armor overboost gauge changes color and turns solid", race.hud._armor_color() == RaceHud.LOST and race.hud.armor.alert == 1.0)
	m.boost_held = false
	m._recharge_resources(dt)
	check("release exits armor overboost and starts energy recharge from zero", not m.armor_overboost and is_equal_approx(m.fuel, minf(cap * t.resource_recharge, 0.9) * dt))
	check("armor recharges independently at slower rate", is_equal_approx(m.armor_charge - armor_before, cap * t.armor_recharge * dt) and t.armor_recharge < t.resource_recharge)
	check("armor color returns to normal after release", race.hud._armor_color() == RaceHud.PAPER)

	m.reset_lab_state(xf, 15.0, true)
	m.fuel = 0.0
	m.boost_held = true
	m.velocity = m.heading * t.top_speed * t.sustain_speed_factor
	m._sustain_boost(dt)
	m._recharge_resources(dt)
	check("holding empty forward input at speed ceiling cannot regenerate energy", m.fuel == 0.0 and m.armor_charge == cap)
	m.reset_lab_state(xf, 15.0, false)
	m.fuel = 0.0
	m.jump_held = true
	m.hopped = false
	m._air(dt)
	m._recharge_resources(dt)
	check("empty held jets neither trickle burn nor spend armor", not m.jetting and m.fuel == 0.0 and m.armor_charge == cap)
	m.jump_held = false
	m._recharge_resources(dt)
	check("jet release restores recharge", m.fuel > 0.0)

	m.reset_lab_state(xf, 15.0, true)
	m.fuel = 0.0
	check("prepaid side thrust can use armor", m._start_side(1.0) and is_equal_approx(m.armor_charge, cap - t.side_cost) and m.armor_overboost)
	m.reset_lab_state(xf, 15.0, true)
	m.fuel = 0.0
	check("hybrid ignition can use armor", m._try_hybrid_ignition(Vector2.RIGHT) and is_equal_approx(m.armor_charge, cap - t.hybrid_ignition_cost))
	m.vector_in = Vector2.RIGHT
	armor_before = m.armor_charge
	m._apply_hybrid(dt)
	check("hybrid sustained thrust pays armor", m.armor_charge < armor_before and m.hybrid_sustain_spent > 0.0)
	m.reset_lab_state(xf, 15.0, true)
	m.fuel = 0.0
	m.armor_charge = t.side_cost * 0.5
	check("unaffordable prepaid impulse does not kill or debit", not m._start_side(1.0) and is_equal_approx(m.armor_charge, t.side_cost * 0.5) and m.is_alive())
	check("melee/ordinary energy debit never spends armor", m._pay_boost(0.05, "MELEE") == 0.0 and is_equal_approx(m.armor_charge, t.side_cost * 0.5))

	# Verify real destruction path, distinct from ordinary falls/manual resets.
	m.reset_lab_state(xf, 15.0, true)
	race.last_cp_s = race.course.start_s + 6.0
	var respawn := race.course.respawn_xform(race.last_cp_s).origin
	m.fuel = 0.0
	m.armor_charge = 0.01
	m.boost_held = true
	m._sustain_boost(dt)
	check("zero armor is lethal immediately, even with energy depleted by propulsion", not m.is_alive() and m.armor_charge == 0.0)
	m._recharge_resources(dt)
	check("dead racer cannot regenerate before respawn", m.armor_charge == 0.0 and m.fuel == 0.0)
	m._finish_destruction()
	check("destruction respawns at checkpoint centerline at rest with full reserves", m.deaths == 1 and m.is_alive() and m.global_position.distance_to(respawn) < 0.01 and m.speed() == 0.0 and m.fuel == cap and m.armor_charge == cap)
	check("destruction cancels thrust and ignition effects", not m.boosting and not m.jetting and m.side_remaining == 0.0 and m.hybrid_kick_remaining == 0.0)
	m._finish_destruction()
	check("death is counted once", m.deaths == 1)
	Input.action_press("quick_boost")
	m._read_input()
	check("held boost after destruction must be released", not m.boost_held and m._propulsion_release_required)
	Input.action_release("quick_boost")
	m._read_input()
	Input.action_press("quick_boost")
	m._read_input()
	check("fresh boost input works after release", m.boost_held and not m._propulsion_release_required)
	Input.action_release("quick_boost")

	m.fuel = cap * 0.5
	m.armor_charge = 0.01
	m._pay_impact(0.1)
	check("impact can destroy even with remaining energy", not m.is_alive())
	m._finish_destruction()
	check("impact death uses same reset", m.deaths == 2 and m.is_alive() and m.speed() == 0.0)
	m.fuel = cap * 0.5
	m.armor_charge = cap * 0.25
	race._on_fell()
	check("ordinary fall does not refill resources", is_equal_approx(m.fuel, cap * 0.5) and is_equal_approx(m.armor_charge, cap * 0.25))

	# Model flame response must depend on delivered thrust, not held input.
	m.boosting = true
	m.model._effects(m.model._read_mech())
	check("actual boost lights overboost flame", m.model._thrust > 0.0 and m.model._ignite > 0.0)
	m.boosting = false
	m.boost_held = true
	m.throttle_in = 1.0
	m.model._effects(m.model._read_mech())
	check("overboost flame disappears despite held button; normal throttle flame remains", m.model._thrust == 0.0 and m.model._ignite == 0.0)

	if race.pack != null:
		var rival: RacerMech = race.pack.rivals[0]
		rival.set_physics_process(false)
		var station := float(race.pack.records[rival]["last_s"])
		rival._pay_impact(rival.armor_charge + 0.1)
		rival._finish_destruction()
		check("rival destruction uses same centerline zero-speed reset", rival.deaths == 1 and rival.is_alive() and rival.speed() == 0.0 and rival.global_position.distance_to(race.course.respawn_xform(station).origin) < 0.01)
		check("rival race progress record reset safely", race.pack.records[rival]["resets"] == 1 and is_equal_approx(race.pack.records[rival]["previous_s"], rival.progress_s))
	# Exercise death in the real physics loop rather than only calling the boundary.
	Game.boost_input_mode = "hybrid"
	await _place(race.course.start_s + 20.0, 15.0)
	m.fuel = 0.0
	m.armor_charge = 0.01
	var count := m.deaths
	Input.action_press("vector_forward")
	m.set_physics_process(true)
	await _frames(3)
	check("live held hybrid overboost reaches destruction and respawns once", m.deaths == count + 1 and m.is_alive() and m.fuel == cap and m.armor_charge == cap and not m.boosting)
	Input.action_release("vector_forward")
	Game.boost_input_mode = "buttons"
	print("=== ARMOR DONE: %d failures ===" % fails)
	get_tree().quit(1 if fails else 0)
