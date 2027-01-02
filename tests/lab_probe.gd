extends Node
## Run: godot --headless --fixed-fps 60 --path . res://scenes/piloting_lab.tscn -- --lab-test
var lab: Node
var failures := 0

func _ready() -> void:
	call_deferred("_run")

func check(label: String, ok: bool) -> void:
	print("[lab test] ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

class HoldThrottle:
	func drive(_mech) -> Dictionary:
		return {"throttle": 1.0}


func _run() -> void:
	await frames(3)
	DevMenu.open()
	check("menu exposes lab context and all scenarios", DevMenu._lab_controls.visible and not DevMenu._race_controls.visible and DevMenu._selectors["scenario"].item_count == lab.NAMES.size())
	DevMenu._selectors["scenario"].item_selected.emit(6)
	check("scenario selector stages without resetting lab", lab.scenario != 6 and Game.ui_open)
	DevMenu._launch.pressed.emit()
	check("launch restarts chosen trial", lab.scenario == 6 and lab.telemetry.rows.is_empty() and not Game.ui_open)
	DevMenu.open()
	DevMenu._recovery.button_pressed = false
	check("recovery control changes trial", not lab.player.active_recovery and not Game.lab_active_recovery and not DevMenu.visible)
	DevMenu.open()
	DevMenu._recovery.button_pressed = true
	DevMenu.open()
	DevMenu._alignment.button_pressed = false
	check("alignment toggle changes trial", lab.player.air_alignment_rate == 0.0 and not Game.lab_air_alignment)
	DevMenu.open()
	DevMenu._alignment.button_pressed = true
	DevMenu.open()
	DevMenu._open_camera_panel()
	var camera := get_tree().get_first_node_in_group("camera_panel")
	camera._mode.item_selected.emit(2)
	check("lab camera uses shared tuning control", lab.player.rig.framing_mode == 2)
	camera._reset()
	camera.close()
	await frames(2)
	check("prototype defaults separate and sustained", lab.player.resource_mode == "separate" and lab.player.boost_mode == "sustained")
	for i in lab.NAMES.size():
		lab.scenario = i
		lab.reset_trial()
		check("initial state: " + lab.NAMES[i], lab.player.global_position.is_equal_approx(lab.STARTS[i]) and is_equal_approx(lab.player.speed(), lab.SPEEDS[i]) and lab.player.crashes == 0 and lab.telemetry.rows.is_empty())
		await frames(100)
		check("recorded physics: " + lab.NAMES[i], lab.telemetry.rows.size() > 0 and lab.telemetry.rows[0].size() == lab.telemetry.HEADER.split(",").size())
	# Timed gate comparisons record crossings, misses and reset cleanly.
	lab.scenario = 5
	lab.reset_trial()
	var circle_gate: Vector3 = lab.CIRCLE_CENTER + Vector3(0, 0.1, -lab.CIRCLE_RADIUS)
	lab.previous_trial_position = circle_gate + Vector3.RIGHT
	lab.player.global_position = circle_gate + Vector3.LEFT
	lab.telemetry.elapsed = 1.25
	lab._measure_gates()
	check("circle quarter gate records crossing time", lab.gate_index == 1 and lab.missed_gates == 0 and is_equal_approx(lab.telemetry.sector_times[0], 1.25))
	lab.scenario = 6
	lab.reset_trial()
	var target: Vector3 = Vector3(lab.SLALOM_X - lab.SLALOM_OFFSET, 0.1, lab.SLALOM_START_Z)
	lab.previous_trial_position = target + Vector3.BACK
	lab.player.global_position = target + Vector3.FORWARD
	lab.telemetry.elapsed = 1.0
	lab._measure_gates()
	check("slalom correctly credits alternating gate", lab.gate_index == 1 and lab.missed_gates == 0)
	var next_gate: Vector3 = target + Vector3.FORWARD * lab.SLALOM_SPACING
	lab.previous_trial_position = next_gate + Vector3.BACK
	lab.player.global_position = next_gate + Vector3.FORWARD
	lab.telemetry.elapsed = 2.5
	lab._measure_gates()
	check("slalom registers wrong-side miss without stopping vehicle", lab.gate_index == 2 and lab.missed_gates == 1 and lab.telemetry.missed_gates == 1)
	lab.reset_trial()
	check("timed gate samples reset", lab.gate_index == 0 and lab.missed_gates == 0 and lab.telemetry.sector_times.is_empty())
	# Controlled rule probes: same impact/airborne state, different experiment flags.
	lab.scenario = 2
	lab.reset_trial()
	var m: RacerMech = lab.player
	var wall_hits := [0]
	var record_wall_hit := func(): wall_hits[0] += 1
	m.crashed.connect(record_wall_hit)
	m.bot = HoldThrottle.new()
	await frames(260)
	m.crashed.disconnect(record_wall_hit)
	check("wall lane produces a crash", wall_hits[0] > 0)
	m.bot = null
	lab.scenario = 3
	lab.reset_trial()
	m.bot = HoldThrottle.new()
	var peak_y := 0.0
	for i in 270:
		await frames(1)
		peak_y = maxf(peak_y, m.global_position.y)
	check("ramp lane gains elevation", peak_y > 3.0)
	m.bot = null
	lab.scenario = 2
	lab.reset_trial()
	check("active recovery is default", m.active_recovery)
	lab.toggle_recovery()
	m._crash(m.global_position, Vector3.BACK, Vector3.FORWARD * 45.0)
	var forced_velocity := m.velocity
	check("forced recovery locks control", m.spin_t > 0.0)
	lab.toggle_recovery()
	m._crash(m.global_position, Vector3.BACK, Vector3.FORWARD * 45.0)
	check("active recovery keeps same impact penalty, no lockout", m.spin_t == 0.0 and m.velocity.is_equal_approx(forced_velocity))
	lab.scenario = 4
	lab.reset_trial()
	m.steer_in = 1.0
	m._air(0.5)
	check("stock alignment redirects horizontal motion", absf(m.velocity.x) > 0.1)
	check("active recovery resets trial", lab.player.active_recovery and lab.telemetry.rows.is_empty())
	lab.toggle_air_alignment()
	check("air alignment off", is_zero_approx(lab.player.air_alignment_rate))
	m.steer_in = 1.0
	m._air(0.5)
	check("alignment off changes heading, not horizontal velocity", absf(m.heading.x) > 0.01 and absf(m.velocity.x) < 0.001)
	lab.cycle_camera()
	check("camera changes", lab.player.rig.framing_mode == 1)
	await frames(100)
	Game.ui_open = true
	await frames(2)
	var n: int = lab.telemetry.rows.size()
	await frames(10)
	check("menu pauses samples", lab.telemetry.rows.size() == n)
	Game.ui_open = false
	await frames(10)
	check("resume records", lab.telemetry.rows.size() > n)
	var msg: String = lab.telemetry.export_csv()
	check("CSV exports", msg.begins_with("Saved: ") and FileAccess.file_exists(msg.trim_prefix("Saved: ")))
	check("editor exports are repo-visible", not TuningStore.development_build() or msg.contains("/playtests/telemetry/lab_"))
	if msg.begins_with("Saved: "):
		var path := msg.trim_prefix("Saved: ")
		var file := FileAccess.open(path, FileAccess.READ)
		check("CSV header matches", file != null and file.get_line() == lab.telemetry.HEADER)
		if file != null:
			file.close()
		check("JSON metadata exported", FileAccess.file_exists(path.trim_suffix(".csv") + ".json"))
		DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(path.trim_suffix(".csv") + ".json")
	Game.ui_open = true
	await frames(2)
	m.tuning.accel += 1.0
	Game.ui_open = false
	await frames(2)
	check("tuning changes restart trial and resnapshot", lab.telemetry.rows.is_empty() and not lab.telemetry.tuning_changed())
	# Exercise actual menu callbacks, not just the underlying lab methods.
	DevMenu.open()
	var previous: int = lab.scenario
	DevMenu._selectors["scenario"].item_selected.emit((previous + 1) % lab.NAMES.size())
	check("lab selection does not close menu", Game.ui_open and lab.scenario == previous)
	DevMenu._launch.pressed.emit()
	check("menu launch routes and closes menu", lab.scenario == (previous + 1) % lab.NAMES.size() and not Game.ui_open)
	DevMenu.open()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.size = Vector2i(800, 600)
	await get_tree().process_frame
	await get_tree().process_frame
	var bounds: Rect2 = DevMenu._panel.get_global_rect()
	var viewport := get_viewport().get_visible_rect()
	check("menu stays within viewport", viewport.encloses(bounds) and bounds.position.is_equal_approx(Vector2(12, 12)))
	DevMenu._tabs.current_tab = 0
	var scroll := DevMenu._tabs.get_child(0) as ScrollContainer
	var session_list := scroll.get_child(0)
	var last_option: Control = session_list.get_child(session_list.get_child_count() - 1)
	last_option.grab_focus()
	await get_tree().process_frame
	await get_tree().process_frame
	check("focused bottom option remains visible", scroll.get_global_rect().intersects(last_option.get_global_rect()))
	DevMenu._open_camera_panel()
	await get_tree().process_frame
	var cp := get_tree().get_first_node_in_group("camera_panel")
	check("camera menu opens and keeps lab paused", cp != null and cp.visible and Game.ui_open)
	var camera_panel := cp.get_child(0) as Control
	check("camera panel fits small viewport", viewport.encloses(camera_panel.get_global_rect()))
	check("comfort group opens by default", cp._groups["Comfort"].visible and not cp._groups["Framing"].visible)
	cp._show_group(Game.camera_settings.GROUPS.find("Framing"))
	check("category selection hides unrelated controls", cp._groups["Framing"].visible and not cp._groups["Comfort"].visible)
	var old_distance: float = Game.camera_settings.number("distance_low")
	cp._controls["distance_low"][0].value = old_distance + 4.0
	check("camera slider modifies live settings", is_equal_approx(Game.camera_settings.number("distance_low"), old_distance + 4.0))
	cp._show_group(Game.camera_settings.GROUPS.find("Tracking & look"))
	cp._mode.item_selected.emit(1)
	check("mode disables unused blend slider", not cp._controls["velocity_weight"][0].editable)
	cp._mode.item_selected.emit(0)
	check("blend mode enables blend slider", cp._controls["velocity_weight"][0].editable)
	cp.close()
	await frames(2)
	check("camera tuning restarts telemetry with snapshot", lab.telemetry.rows.is_empty() and not lab.telemetry.tuning_changed())
	# Separate pools: impact costs armor and delays BOTH recharges.
	lab.scenario = 0
	lab.reset_trial()
	var cap := m.tuning.fuel_max
	var impact := Vector3(20.0, 0.0, -m.tuning.crash_speed)
	m._crash(m.global_position, Vector3.BACK, impact, true)
	check("wall impact spends armor only", is_equal_approx(m.impact_spent, m.tuning.impact_charge_cost) and is_equal_approx(m.fuel, cap))
	check("charged armor preserves tangent, not incoming normal", m.velocity.x > 20.0 * m.tuning.crash_keep and is_equal_approx(m.velocity.z, 6.0))
	m.fuel = cap * 0.5
	var before := m.fuel
	var armor_before := m.protection_charge()
	m._recharge_resources(0.1)
	check("impact delays recharge of both pools", is_equal_approx(m.fuel, before) and is_equal_approx(m.protection_charge(), armor_before))
	m.impact_recharge_delay = 0.0
	m._recharge_resources(0.1)
	var recharge := minf(m.tuning.energy_recharge_rate, 0.9) * 0.1
	check("both pools recharge after delay, independently", is_equal_approx(m.fuel - before, recharge) and is_equal_approx(m.protection_charge() - armor_before, m.tuning.armor_recharge_rate * 0.1))
	armor_before = m.protection_charge()
	m._sustain_boost(0.1)
	check("boost does not spend armor", m.fuel < before + recharge and is_equal_approx(m.protection_charge(), armor_before))
	m.fuel = 0.0
	var v := m.velocity
	var armor_start := m.armor_charge
	m._sustain_boost(0.1)
	check("empty energy spends armor for boost", not m.velocity.is_equal_approx(v) and m.armor_charge < armor_start and m.armor_overboost and m.is_alive())
	m.armor_charge = 0.01
	m._crash(m.global_position, Vector3.BACK, impact, true)
	check("zero armor is lethal from impact", is_zero_approx(m.armor_charge) and not m.is_alive())
	lab.reset_trial()
	m.fuel = cap * 0.5
	m.jump_held = true
	m.hopped = false
	m._air(0.1)
	check("jets debit energy", is_equal_approx(m.fuel, cap * 0.5 - 0.1))
	m.fuel = cap * 0.5
	m.armor_charge = m.tuning.armor_max * 0.25
	m.place_at(Transform3D.IDENTITY, 0.0, false)
	check("checkpoint cannot refill either pool", is_equal_approx(m.fuel, cap * 0.5) and is_equal_approx(m.armor_charge, m.tuning.armor_max * 0.25))
	m.fuel = 0.0
	m.velocity = Vector3.ZERO
	m.heading = Vector3.FORWARD
	m.throttle_in = 1.0
	m.steer_in = 0.0
	m.grounded = true
	m._ground(0.1)
	check("empty energy still allows normal thrust", m.velocity.dot(Vector3.FORWARD) > 0.0)
	lab.scenario = 2
	lab.reset_trial()
	# A lethal collision resets the lab counters, so observe damage at the crash signal.
	var wall_damage := [0.0]
	var record_wall_damage := func(): wall_damage[0] = maxf(wall_damage[0], m.impact_spent)
	m.crashed.connect(record_wall_damage)
	m.bot = HoldThrottle.new()
	await frames(260)
	m.crashed.disconnect(record_wall_damage)
	check("real collider spends protection", wall_damage[0] > 0.0)
	m.bot = null
	# Same initial state, same frame: continuous thrust scales with duration.
	lab.scenario = 0
	lab.reset_trial()
	var initial_fuel := m.fuel
	var initial_velocity := m.velocity
	m._sustain_boost(0.25)
	check("sustained quarter-second forward thrust", is_equal_approx(m.velocity.dot(m.heading) - initial_velocity.dot(m.heading), m.tuning.sustain_accel * 0.25))
	check("sustained duration cost", is_equal_approx(initial_fuel - m.fuel, m.tuning.sustain_burn * 0.25))
	m._sustain_boost(0.25, true)
	check("sustained thrust scales with duration", is_equal_approx(m.velocity.dot(m.heading), m.tuning.sustain_accel * 0.5))
	m.fuel = 0.01
	var v0 := m.velocity.dot(m.heading)
	var a0 := m.armor_charge
	m._sustain_boost(1.0)
	check("partial energy charge spills exactly into armor", is_equal_approx(m.velocity.dot(m.heading) - v0, m.tuning.sustain_accel) and is_zero_approx(m.fuel) and is_equal_approx(a0 - m.armor_charge, m.tuning.sustain_burn - 0.01))
	m.fuel = initial_fuel
	m.velocity = m.heading * m.tuning.top_speed * m.tuning.sustain_speed_factor
	m._sustain_boost(0.5)
	check("sustained never spends beyond cap", is_equal_approx(m.fuel, initial_fuel))
	# Actual held input through physics, then release.
	lab.reset_trial()
	Input.action_press("quick_boost")
	await frames(110)
	check("holding boost produces continuous thrust", m.boost_spent > 0.2 and m.boosting)
	Input.action_release("quick_boost")
	await frames(3)
	var spent := m.boost_spent
	await frames(10)
	check("releasing stops boost spending immediately", not m.boosting and is_equal_approx(m.boost_spent, spent))
	# Resource comparisons: use actual input and the same payment path as AI.
	Game.start_energy_empty = true
	Game.armor_active_only = true
	Game.boost_recharge_scale = 0.0
	Game.boost_input_mode = "hybrid"
	lab.reset_trial()
	check("empty trial has full armor and zero energy", m.fuel == 0.0 and m.armor_charge == m.tuning.armor_max)
	await frames(45)
	check("countdown cannot recharge empty start", m.fuel == 0.0)
	await frames(50)
	check("charge begins after GO", m.fuel > 0.0 and m.fuel < m.propulsion_threshold())
	var start_armor := m.armor_charge
	Input.action_press("vector_forward")
	await frames(5)
	check("held denied boost recharges without spending armor", m.fuel > 0.0 and m.armor_charge == start_armor and not m.propulsion_committed and m.boost_spent == 0.0)
	Input.action_release("vector_forward")
	await frames(2)
	m.velocity = Vector3.ZERO
	m.fuel = m.propulsion_threshold()
	m.boost_held = true
	m.vector_in = Vector2.UP
	check("ignition threshold authorizes energy-funded session", m._try_hybrid_ignition(Vector2.UP) and m.propulsion_committed)
	m.fuel = 0.0
	var reserve_before := m.armor_charge
	m._apply_hybrid(0.05)
	check("active hold extends into armor", m.armor_charge < reserve_before and m.armor_overboost)
	m.vector_in = Vector2.ZERO
	m.boost_held = false
	m._recharge_resources(0.05)
	check("release ends armor permission", not m.propulsion_committed and not m.armor_overboost and m.fuel < m.propulsion_threshold())
	m.vector_in = Vector2.UP
	m.boost_held = true
	reserve_before = m.armor_charge
	var spent_before := m.boost_spent
	m._apply_hybrid(0.05)
	check("fresh below-threshold request cannot spend armor", is_equal_approx(m.armor_charge, reserve_before) and m.boost_spent == spent_before)
	m.propulsion_active_tick = false
	m.fuel = m.tuning.fuel_max * 0.8
	m.propulsion_committed = true
	m.armor_overboost = false
	m.impact_recharge_delay = 0.0
	var charge_before := m.fuel
	m._recharge_resources(0.1)
	check("zero recharge while committed", is_equal_approx(m.fuel, charge_before))
	Game.boost_recharge_scale = 0.5
	m._recharge_resources(0.1)
	check("half recharge while committed", is_equal_approx(m.fuel - charge_before, m.tuning.energy_recharge_rate * 0.05))
	m.vector_in = Vector2.ZERO
	m.boost_held = false
	m.propulsion_active_tick = false
	charge_before = m.fuel
	m._recharge_resources(0.1)
	check("full recharge with boost released", is_equal_approx(m.fuel - charge_before, m.tuning.energy_recharge_rate * 0.1))
	m.place_at(Transform3D.IDENTITY, 0.0, true)
	check("destruction replacement retains full reserve policy", m.fuel == m.tuning.fuel_max and not m.propulsion_committed)
	var experimental_ghost := Race.ghost_path_for("technical", "light")
	Game.start_energy_empty = false
	Game.armor_active_only = false
	Game.boost_recharge_scale = 1.0
	Game.boost_input_mode = "buttons"
	check("resource comparisons isolate ghost records", experimental_ghost != Race.ghost_path_for("technical", "light"))
	lab.reset_trial()
	for contact_scenario in [7, 8]:
		lab.scenario = contact_scenario
		lab.reset_trial()
		var contact_peer: RacerMech = lab.contact_peer
		check("contact trial spawns same-physics peer", contact_peer != null and contact_peer.pack_contact and m.pack_contact and contact_peer.resource_mode == "separate")
		await frames(92)
		m._start_side(1.0)
		await frames(25)
		check("paid shunt produces real peer collision", m.contact_hits > 0 and contact_peer.contact_hits > 0 and m.side_spent > 0.0)
		check("body check records relative speed and impulse", m.shunt_contacts > 0 and m.last_contact_closing > 2.0 and m.last_contact_delta_v.length() > 0.0)
		check("contact spends armor without forced spinout", contact_peer.impact_spent > 0.0 and m.spin_t == 0.0 and contact_peer.spin_t == 0.0)
		lab.reset_trial()
		check("contact trial clears metrics and resets opponent", m.contact_hits == 0 and m.shunt_contacts == 0 and lab.contact_peer.contact_hits == 0 and lab.telemetry.rows.is_empty())
	lab.scenario = 0
	lab.reset_trial()
	check("solo trials remove peer collision and telemetry", lab.contact_peer == null and not m.pack_contact and lab.telemetry.peer == null)
	# Validate enhanced contact, then use the actual
	# model strike signal in the contact scenario, not a direct damage call.
	Game.contact_mode = "enhanced"
	lab.scenario = 7
	lab.reset_trial()
	var peer: RacerMech = lab.contact_peer
	m.velocity = Vector3(10.0, 0, -55.0)
	peer.velocity = Vector3.FORWARD * 55.0
	m._racer_contact(peer, Vector3.LEFT, m.velocity)
	check("enhanced contact scrubs forward pace and compromises grip", peer.velocity.z > -55.0 and peer.disruption_remaining > 0.0 and peer._effective_grip() < peer.tuning.grip and peer.spin_t == 0.0)
	Game.contact_mode = "blade"
	lab.reset_trial()
	await frames(92)
	peer = lab.contact_peer
	var attempts_before := m.melee_attempts
	check("contextual shove starts with no directional input", m._try_melee() and m.melee_attempts == attempts_before + 1 and m.melee_spent > 0.0)
	check("same windup cannot be charged twice", not m._try_melee() and m.melee_attempts == attempts_before + 1)
	Game.ui_open = true
	await frames(25)
	check("paused gameplay cannot land melee", m.melee_hits == 0 and peer.impact_spent == 0.0)
	Game.ui_open = false
	await frames(40)
	check("animation strike delivers one shove", m.melee_hits == 1 and peer.impact_spent > 0.0 and peer.spin_t == 0.0)
	lab.reset_trial()
	await frames(92)
	peer = lab.contact_peer
	check("second contextual shove starts", m._try_melee())
	peer.global_position += Vector3.RIGHT * 10.0
	await frames(40)
	check("escaped target misses with no refund", m.melee_hits == 0 and m.melee_spent > 0.0 and peer.impact_spent == 0.0)
	lab.reset_trial()
	await frames(92)
	m.fuel = 0.0
	check("unaffordable melee has no attempt or charge", not m._try_melee() and m.melee_attempts == 0)
	lab.reset_trial()
	await frames(92)
	peer = lab.contact_peer
	peer.global_position.x = m.global_position.x - 3.6
	Input.action_press("melee")
	await frames(2)
	Input.action_release("melee")
	check("single input selects left arm automatically", m.melee_attempts == 1 and m.model.moves.side == "L")
	await frames(40)
	check("left-hand strike connects", m.melee_hits == 1)
	# A rolling closing-speed encounter, not a pre-positioned stationary hit.
	Game.contact_mode = "blade"
	for closing_scenario in [9, 10]:
		lab.scenario = closing_scenario
		lab.reset_trial()
		m.bot = HoldThrottle.new()
		peer = lab.contact_peer
		await frames(92)
		check("blade does not start from distant target", not m._try_melee())
		var marker := m.get_node("AttackTargetMarker")
		check("no marker on a distant rival", m.ready_attack_target() == null and marker.marker_position() == null)
		for tick in 120:
			if m.blade_ready:
				break
			await frames(1)
		check("closing speed creates predicted intercept window", m.blade_ready and m.blade_opportunities > 0)
		var gap := (peer.global_position - m.global_position).dot(m.heading)
		check("prediction starts before actual blade reach", gap > m.tuning.blade_reach)
		check("ready marker selects same forward rival", m.ready_attack_target() == peer and m.attack_preview_move == "blade")
		check("forward marker projects on screen", marker.marker_position() is Vector2 and marker.marker_layout().direction == Vector2.ZERO)
		var cue_camera := get_viewport().get_camera_3d()
		var cue_camera_xf := cue_camera.global_transform
		cue_camera.rotate_y(PI)
		var edge: Dictionary = marker.marker_layout()
		check("offscreen actionable target gets directional cue", not edge.is_empty() and edge.direction != Vector2.ZERO and get_viewport().get_visible_rect().has_point(edge.position))
		cue_camera.global_transform = cue_camera_xf
		check("actionable time/window recorded", m.attack_ready_windows == 1 and m.attack_ready_seconds > 0.0)
		var original_fuel := m.fuel
		m.fuel = 0.0
		check("low energy hides marker", marker.marker_position() == null and m.ready_attack_target() == null)
		m.fuel = original_fuel
		Game.ui_open = true
		check("menu hides marker", marker.marker_position() == null)
		Game.ui_open = false
		var marker_target := m.ready_attack_target()
		check("forward context selects blade", m._try_melee() and m.model.moves.current == "blade" and m.blade_attempts == 1 and m.melee_target == marker_target)
		check("committed strike hides marker", marker.marker_position() == null)
		for tick in 20:
			if m.blade_hits > 0:
				break
			await frames(1)
		check("blade hits once, displaces peer sideways with no spin", m.blade_hits == 1 and peer.velocity.x > 0.0 and peer.spin_t == 0.0 and peer.disruption_remaining > 0.0)
		check("blade recoil is opposite and reduced", m.velocity.x < 0.0 and is_equal_approx(m.melee_spent, m.tuning.blade_cost))
		check("blade mesh exists", is_instance_valid(m.model._blade))
		lab.reset_trial()
		m.bot = HoldThrottle.new()
		peer = lab.contact_peer
		await frames(92)
		for tick in 120:
			if m.blade_ready:
				break
			await frames(1)
		check("second intercept starts", m._try_melee())
		peer.global_position.x += 12.0
		await frames(20)
		check("blade evade misses without refund", m.blade_hits == 0 and m.melee_spent > 0.0 and peer.impact_spent == 0.0)
	m.bot = null
	lab.scenario = 7
	lab.reset_trial()
	await frames(92)
	check("shove has readable target preview", m.ready_attack_target() == lab.contact_peer and m.attack_preview_move == "shove")
	check("blade mode preserves lateral shove fallback", m._try_melee() and m.model.moves.current == "shove")
	await frames(40)
	check("fallback still lands", m.melee_hits == 1 and m.blade_hits == 0)
	Game.contact_mode = "enhanced"
	lab.scenario = 0
	lab.reset_trial()
	check("reset clears attack preview and availability metrics", m.ready_attack_target() == null and m.attack_ready_windows == 0 and m.attack_ready_seconds == 0.0)
	print("[lab test] %d failures" % failures)
	get_tree().quit(1 if failures else 0)
