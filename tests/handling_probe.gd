extends "res://tests/probe_base.gd"
## Focused comparison of steering, drift, lateral thrust and frame identity.
## godot --headless --fixed-fps 60 --path . -- --technical --test=res://tests/handling_probe.gd

class SideBot:
	var side := 0.0
	func drive(_m: RacerMech) -> Dictionary:
		return {"side": side}

func _run() -> void:
	await _frames(5)
	player.set_physics_process(false)
	player.locked = false

	check("dedicated shoulder button actions exist", InputMap.has_action("side_boost_left") and InputMap.has_action("side_boost_right"))

	for id in ["light", "heavy"]:
		_set_frame(id)
		var m := player
		var t := m.tuning
		var dt := 1.0 / 60.0
		var xf := race.course.respawn_xform(race.course.start_s + 20.0)
		var init := Transform3D(Basis.IDENTITY, xf.origin)
		m.reset_lab_state(init, 65.0, true)
		m.steer_in = 1.0
		m._ground(dt)
		var request := absf(m.yaw_requested)
		var applied := absf(m.yaw_applied)
		check(id + " soft saturation preserves turn but limits excess", applied > 0.0 and applied <= request and (request <= m.grip_yaw_limit or applied < request))
		t.steer_saturation = 0.0
		m.reset_lab_state(init, 65.0, true)
		m.steer_in = 1.0
		m._ground(dt)
		check(id + " zero saturation restores requested yaw", is_equal_approx(m.yaw_requested, m.yaw_applied))
		t.steer_saturation = 1.0
		m.reset_lab_state(init, 65.0, true)
		m.heading = Vector3.FORWARD.rotated(Vector3.UP, 0.6)
		m.steer_in = 1.0
		m._ground(dt)
		check(id + " correction toward velocity retains authority", is_equal_approx(m.yaw_requested, m.yaw_applied))
		t.yaw_accel = 4.0
		m.reset_lab_state(init, 65.0, true)
		m.steer_in = 1.0
		m._ground(dt)
		check(id + " optional angular acceleration ramps yaw", absf(m.yaw_applied) <= t.yaw_accel * dt + 0.001)
		t.yaw_accel = 0.0
		m.reset_lab_state(init, 65.0, true)
		m.brake_pressed = true
		m.brake_in = 1.0
		m.steer_in = 1.0

		m._ground(dt)
		check(id + " orientation drift bypasses saturation, not grip", m.drifting and is_equal_approx(m._effective_grip(), t.grip * t.power_slide_grip) and is_equal_approx(absf(m.yaw_applied), t.drift_turn))
		for side in [-1.0, 1.0]:
			m.reset_lab_state(init, 65.0, true)
			var old_v := m.velocity
			var old_h := m.heading
			var old_fuel := m.fuel
			check(id + " shunt initiates " + str(side), m._start_side(side))
			check(id + " shunt prepaid and cannot retrigger", is_equal_approx(old_fuel - m.fuel, t.side_cost) and is_equal_approx(m.side_spent, t.side_cost) and not m._start_side(-side))
			var tick := 1.0 / 60.0
			for i in 60:
				m._apply_side(tick)
			check(id + " finite impulse, no orientation or forward change", is_equal_approx(m.velocity.x - old_v.x, side * t.side_delta_v) and is_equal_approx(m.velocity.z, old_v.z) and m.heading.is_equal_approx(old_h) and m.side_remaining == 0.0)
		m.reset_lab_state(init, 65.0, true)
		m.fuel = t.side_cost * 0.5
		m.armor_charge = t.side_cost * 0.25
		check(id + " insufficient charge denies shunt without debit", not m._start_side(1.0) and is_equal_approx(m.fuel, t.side_cost * 0.5))
		m.reset_lab_state(init, 65.0, false)
		check(id + " airborne shunt allowed", m._start_side(1.0))
		m._crash(m.global_position, Vector3.BACK, m.velocity, true)
		check(id + " crash cancels remaining thrust", is_zero_approx(m.side_remaining))
		m.reset_lab_state(init, 65.0, true)
		var bot := SideBot.new()
		bot.side = -1.0
		m.bot = bot
		m._read_input()
		check(id + " bot uses same lateral input", m.side_in == -1.0)
		m.locked = true
		m._read_input()
		check(id + " countdown blocks shunt input and activation", m.side_in == 0.0 and not m._start_side(1.0))
		m.locked = false
		m.bot = null
	var heavy := FrameStats.preset("heavy")
	check("selected heavy factory tune retained", heavy.top_speed == 100.0 and heavy.fuel_max == 2.0 and heavy.side_delta_v == 14.0)
	_set_frame("light")
	await _place(race.course.start_s + 20.0, 40.0)
	var live := player
	live.side_cd = 0.0
	live.bot = SideBot.new()
	live.bot.side = 1.0
	var origin := live.global_position
	var right := live.heading.cross(live.floor_n)
	var initial_fuel := live.fuel
	await _frames(2)
	live.bot.side = 0.0
	await _frames(18)
	check("live shunt displaces physics body and charges reserve", (live.global_position - origin).dot(right) > 1.0 and live.fuel < initial_fuel and live.side_remaining == 0.0 and live.side_cd > 0.0)
	live.bot = null

	print("=== HANDLING DONE: %d failures ===" % fails)
	get_tree().quit(1 if fails else 0)
