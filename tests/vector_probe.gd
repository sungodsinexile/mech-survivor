extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 --path . -- --technical --test=res://tests/vector_probe.gd

class SideBot:
	func drive(_m: RacerMech) -> Dictionary:
		return {"boost": true, "side": -1.0, "throttle": 0.4}


func _run() -> void:
	await _frames(5)
	var m := player
	m.set_physics_process(false)
	m.locked = false
	var dt := 1.0 / 60.0
	var xf := Transform3D(Basis.IDENTITY, race.course.respawn_xform(race.course.start_s + 20.0).origin)
	check("legacy mode starts unchanged", Game.boost_input_mode == "buttons")
	check("vector mode has a separate ghost namespace", not race._ghost_path().ends_with("_vector.dat"))
	Game.boost_input_mode = "vector"
	check("vector ghost cannot overwrite baseline", race._ghost_path().ends_with("_vector.dat"))
	DevMenu.open()
	check("vector experiment visible and selected", DevMenu._selectors["boost_input"].item_count == 3 and DevMenu._selectors["boost_input"].selected == 1)
	DevMenu.close()

	# Synthetic action input tests the same Input.get_vector path as the controller.
	Input.action_press("vector_forward")
	Input.action_press("vector_throttle")
	m._read_input()
	check("both sticks forward = throttle plus sustained boost", m.vector_in == Vector2.UP and m.boost_held and m.throttle_in > 0.99)
	Input.action_press("vector_right")
	m._read_input()
	check("diagonal is a pulse, not double boost", m.vector_in.is_equal_approx(Vector2(1, -1).normalized()) and not m.boost_held)
	Input.action_release("vector_right")
	Input.action_release("vector_forward")
	Input.action_release("vector_throttle")
	Input.action_press("quick_boost")
	Input.action_press("side_boost_left")
	m._read_input()
	check("Square and shoulders disabled in vector mode", not m.boost_held and m.side_in == 0.0)
	Input.action_release("quick_boost")
	Input.action_release("side_boost_left")
	Input.action_press("vector_left", 0.2)
	m._read_input()
	check("small stick deflection is ignored", m.vector_in == Vector2.ZERO)
	Input.action_release("vector_left")
	Input.action_press("vector_back")
	Game.ui_open = true
	m._read_input()
	check("menu blocks vector input", m.vector_in == Vector2.ZERO and not m.boost_held)
	Game.ui_open = false
	m.locked = true
	m._read_input()
	check("countdown blocks vector input", m.vector_in == Vector2.ZERO and not m.boost_held)
	m.locked = false
	Input.action_release("vector_back")
	m.bot = SideBot.new()
	m._read_input()
	check("bot inputs unaffected by player mode", m.boost_held and m.side_in == -1.0 and m.vector_in == Vector2.ZERO)
	m.bot = null

	for i in 8:
		var direction := Vector2.RIGHT.rotated(i * PI / 4.0)
		var snapped := RacerMech.quantize_vector(direction * 0.75)
		check("sector %d snaps correctly" % i, snapped.is_equal_approx(direction))
		m.reset_lab_state(xf, 40.0, true)
		var before := m.velocity
		var energy := m.fuel
		if snapped == Vector2.UP:
			m._sustain_boost(dt)
			check("up is continuous acceleration with energy cost", m.boosting and m.velocity.z < before.z and m.fuel < energy)
			continue
		check("sector %d starts impulse" % i, m._start_vector(snapped))
		check("sector %d charges once and respects cooldown" % i, is_equal_approx(energy - m.fuel, m.tuning.side_cost) and not m._start_vector(-snapped))
		for j in 60:
			m._apply_side(dt)
		var expected := Vector3(direction.x, 0, direction.y) * m.tuning.side_delta_v
		check("sector %d world direction and normalized total impulse" % i, (m.velocity - before).distance_to(expected) < 0.01 and m.heading == Vector3.FORWARD and m.side_remaining == 0.0)
	m.reset_lab_state(xf, 40.0, true)
	m.fuel = m.tuning.side_cost * 0.5
	m.armor_charge = m.tuning.side_cost * 0.25
	check("insufficient fuel denies vector impulse", not m._start_vector(Vector2.DOWN))
	m.reset_lab_state(xf, 40.0, false)
	check("airborne reverse vector allowed", m._start_vector(Vector2.DOWN))
	m._cancel_side()

	# Check the actual physics loop, including held-repeat and release.
	await _place(race.course.start_s + 20.0, 30.0)
	m.tuning.side_cooldown = 0.25
	m.tuning.side_duration = 0.10
	m.tuning.side_delta_v = 3.0
	var count := m.side_count
	Input.action_press("vector_right")
	Input.action_press("look_right")
	m.set_physics_process(true)
	await _frames(20)
	check("held vector repeats after cooldown", m.side_count >= count + 2)
	check("right stick does not rotate camera in vector mode", is_zero_approx(m.rig.look_yaw))
	Input.action_release("vector_right")
	Input.action_release("look_right")
	count = m.side_count
	await _frames(20)
	check("neutral releases repeat", m.side_count == count)
	m.set_physics_process(false)

	Game.boost_input_mode = "buttons"
	Input.action_press("look_right")
	m.rig._process(dt)
	check("right-stick camera look restored in baseline", absf(m.rig.look_yaw) > 0.0)
	Input.action_release("look_right")
	Input.action_press("quick_boost")
	m._read_input()
	check("baseline Square boost restored", m.boost_held and m.vector_in == Vector2.ZERO)
	Input.action_release("quick_boost")
	print("=== VECTOR DONE: %d failures ===" % fails)
	get_tree().quit(1 if fails else 0)
