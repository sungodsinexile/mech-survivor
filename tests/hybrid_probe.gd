extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 --path . -- --technical --test=res://tests/hybrid_probe.gd

const DT := 1.0 / 60.0

class LegacyBot:
	func drive(_m: RacerMech) -> Dictionary:
		return {"boost": true, "side": -1.0}


# Unit-style thrust tick, without drag or grip so the delivered impulse is measurable.
func _tick(m: RacerMech, direction: Vector2, dt := DT) -> void:
	m.vector_in = direction
	m.side_cd = maxf(0.0, m.side_cd - dt)
	m.boosting = false
	m._hybrid_input(dt)
	m._apply_hybrid(dt)


func _run() -> void:
	await _frames(5)
	var m := player
	m.set_physics_process(false)
	Game.boost_input_mode = "hybrid"
	# This probe covers the original separate-pool hybrid semantics. Do not
	# inherit the saved race-opening/committed-armor experiment defaults.
	Game.start_energy_empty = false
	Game.armor_active_only = false
	Game.boost_recharge_scale = 1.0
	check("hybrid ghost is isolated", race._ghost_path().ends_with("_hybrid.dat"))
	var t := m.tuning
	var xf := Transform3D(Basis.IDENTITY, race.course.respawn_xform(race.course.start_s + 20.0).origin)
	var kick := t.hybrid_kick_accel * t.hybrid_falloff * 0.5
	var cost := t.hybrid_ignition_cost
	for i in 8:
		var direction := RacerMech.quantize_vector(Vector2.RIGHT.rotated(i * PI / 4.0))
		m.reset_lab_state(xf, 15.0, true)
		m.locked = false
		var before := m.velocity
		var energy := m.fuel
		_tick(m, direction)
		for j in 30:
			_tick(m, Vector2.ZERO)
		var expected := Vector3(direction.x, 0, direction.y) * (kick + t.hybrid_sustain_accel * DT)
		check("sector %d: flick delivers full normalized decaying kick" % i, (m.velocity - before).distance_to(expected) < 0.001)
		check("sector %d: exact prepaid cost plus one held tick" % i, m.side_count == 1 and is_equal_approx(energy - m.fuel, cost + t.hybrid_sustain_burn * DT) and m.hybrid_kick_remaining == 0.0)

	# Exact falloff is independent of physics step size.
	for step in [1.0 / 30.0, 1.0 / 120.0]:
		m.reset_lab_state(xf, 15.0, false)
		var before := m.velocity
		check("airborne ignition works", m._try_hybrid_ignition(Vector2.RIGHT))
		for i in ceili(t.hybrid_falloff / step) + 1:
			m._apply_hybrid(step)
		check("kick integral invariant at %.0f Hz" % (1.0 / step), (m.velocity - before).distance_to(Vector3.RIGHT * kick) < 0.001)

	m.reset_lab_state(xf, 15.0, true)
	var before := m.velocity
	var energy := m.fuel
	for i in 60:
		_tick(m, Vector2.RIGHT)
	check("one-second hold delivers kick plus continued acceleration", (m.velocity - before).distance_to(Vector3.RIGHT * (kick + t.hybrid_sustain_accel)) < 0.01)
	check("holding beyond cooldown does not re-ignite", m.side_count == 1 and m.side_cd == 0.0 and is_equal_approx(energy - m.fuel, cost + t.hybrid_sustain_burn))
	var held_gain := (m.velocity - before).length()
	_tick(m, Vector2.DOWN)
	check("sector change immediately redirects sustain, without new kick", m.hybrid_sustain_direction.is_equal_approx(Vector3.BACK) and m.side_count == 1)
	m.reset_lab_state(xf, 15.0, true)
	before = m.velocity
	for i in 60:
		_tick(m, Vector2.RIGHT if i % 2 == 0 else Vector2.ZERO)
	check("rapid flick spam delivers less thrust than a hold, with only one ignition", m.side_count == 1 and (m.velocity - before).length() < held_gain)

	m.reset_lab_state(xf, 15.0, true)
	_tick(m, Vector2.LEFT)
	var locked_direction := m.hybrid_kick_direction
	_tick(m, Vector2.DOWN)
	check("changing sector during kick cannot redirect it", m.hybrid_kick_direction == locked_direction and m.hybrid_sustain_direction.is_equal_approx(Vector3.BACK) and m.side_count == 1)
	for i in 12:
		_tick(m, Vector2.ZERO)
	check("neutral dwell alone cannot bypass cooldown", not m.hybrid_ignition_ready())
	_tick(m, Vector2.UP)
	for i in 60:
		_tick(m, Vector2.UP)
	check("early flick never queues delayed ignition", m.side_count == 1 and m.side_cd == 0.0)
	_tick(m, Vector2.ZERO)
	_tick(m, Vector2.RIGHT)
	check("brief deadzone crossing cannot re-ignite", m.side_count == 1)
	for i in ceili(t.hybrid_rearm_time / DT) + 1:
		_tick(m, Vector2.ZERO)
	check("cooldown plus neutral dwell re-arms", m.hybrid_ignition_ready())
	_tick(m, Vector2.LEFT)
	check("deliberate fresh flick gets another kick", m.side_count == 2 and m.hybrid_kick_remaining > 0.0 and not m.hybrid_ignition_ready())

	m.reset_lab_state(xf, 15.0, true)
	m.fuel = cost * 0.5
	m.armor_charge = cost * 0.25
	_tick(m, Vector2.UP)
	check("insufficient ignition energy still permits paid sustain", m.side_count == 0 and m.hybrid_sustain_spent > 0.0)
	m.fuel = t.fuel_max
	_tick(m, Vector2.UP)
	check("energy recovery while held does not queue a kick", m.side_count == 0)
	m.fuel = 0.0
	m.armor_charge = t.armor_max
	_tick(m, Vector2.UP)
	check("empty energy continues paid sustain from armor", m.boosting and m.armor_overboost and m.armor_boost_spent > 0.0)

	m.reset_lab_state(xf, t.top_speed * t.sustain_speed_factor, true)
	_tick(m, Vector2.UP)
	check("forward at boost speed ceiling spends no charge", m.side_count == 0 and m.fuel == t.fuel_max)
	_tick(m, Vector2.DOWN)
	check("reverse thrust works at speed ceiling", m.velocity.length() < t.top_speed * t.sustain_speed_factor)
	m.reset_lab_state(xf, t.top_speed * t.sustain_speed_factor + 5.0, true)
	var overspeed := m.speed()
	_tick(m, Vector2(1, -1).normalized())
	check("diagonal boost cannot increase already-excessive speed", m.speed() <= overspeed + 0.001)

	m.reset_lab_state(xf, 15.0, true)
	_tick(m, Vector2.RIGHT)
	m._crash(m.global_position, Vector3.BACK, m.velocity, true)
	check("crash cancels prepaid kick with cooldown retained", m.hybrid_kick_remaining == 0.0 and m.hybrid_sustain_direction == Vector3.ZERO and m.side_cd > 0.0)
	m.reset_lab_state(xf, 15.0, true)
	check("trial reset clears hybrid state", m.hybrid_ignition_ready() and m.hybrid_sustain_spent == 0.0)

	# Real race physics and synthetic controller actions.
	await _place(race.course.start_s + 20.0, 30.0)
	m.set_physics_process(true)
	Input.action_press("vector_right")
	Input.action_press("look_right")
	await _frames(5)
	check("live hybrid input ignites and sustains", m.side_count == 1 and m.hybrid_sustain_spent > 0.0)
	Input.action_press("vector_back")
	await _frames(10)
	check("live diagonal changes sustained direction without another kick", m.side_count == 1 and m.vector_in.is_equal_approx(Vector2(1, 1).normalized()))
	check("camera look stays disabled in hybrid", is_zero_approx(m.rig.look_yaw))
	Input.action_release("vector_right")
	Input.action_release("vector_back")
	Input.action_release("look_right")
	await _frames(20)
	check("released stick ceases sustained thrust", m.hybrid_sustain_direction == Vector3.ZERO and m.side_count == 1)
	m.set_physics_process(false)
	m.bot = LegacyBot.new()
	m._read_input()
	check("legacy bot side commands map to paid hybrid vector input", m.boost_held and m.side_in == 0.0 and m.vector_in == Vector2.LEFT)
	m.bot = null
	Game.boost_input_mode = "buttons"
	print("=== HYBRID DONE: %d failures ===" % fails)
	get_tree().quit(1 if fails else 0)
