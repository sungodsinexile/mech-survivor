extends Node3D
## A shared-physics test environment, not a second vehicle controller.
const Telemetry = preload("res://scripts/lab/telemetry.gd")
const JumpWing = preload("res://scripts/lab/jump_wing.gd")
const GrindWing = preload("res://scripts/lab/grind_wing.gd")
const HANDLING_NAMES := ["Standing start", "High-speed steering", "Wall approach", "Ramp approach", "Airborne steering", "Constant-radius turn (60 m)", "Slalom / lateral thrust", "Body check / Light peer", "Body check / Heavy peer", "Closing intercept / Light peer", "Closing intercept / Heavy peer", "Ranged pursuit / Light peer"]
const HANDLING_STARTS := [Vector3(0, 0.1, 350), Vector3(0, 0.1, 200), Vector3(120, 0.1, 0), Vector3(-120, 0.1, 100), Vector3(0, 25, 200), Vector3(-260, 0.1, -100), Vector3(320, 0.1, 200), Vector3(0, 0.1, 350), Vector3(0, 0.1, 350), Vector3(0, 0.1, 350), Vector3(0, 0.1, 350), Vector3(0, 0.1, 350)]
const HANDLING_SPEEDS := [0.0, 65.0, 45.0, 55.0, 55.0, 40.0, 45.0, 55.0, 55.0, 80.0, 80.0, 55.0]
const FIRST_JUMP := 12            # first jump scenario (grind wing follows jumps)
const CONTACT_SCENARIOS := [7, 8, 9, 10, 11]
static var FIRST_GRIND := FIRST_JUMP + JumpWing.JUMPS.size()
const WINGS := ["Handling and contact", "Jumps", "Grinding"]
const ENTRY_NAMES := ["As designed", "Slow (60%)", "Frame top speed"]
const CAMERAS := preload("res://scripts/racer/camera_settings.gd").MODES
const COUNTDOWN := 1.5
const CIRCLE_CENTER := Vector3(-320, 0, -100)
const CIRCLE_RADIUS := 60.0
const SLALOM_X := 320.0
const SLALOM_START_Z := 145.0
const SLALOM_SPACING := 35.0
const SLALOM_GATES := 8
const SLALOM_OFFSET := 6.0

# All wings in one list, so the menu, telemetry and tests treat them alike.
static var NAMES: Array = HANDLING_NAMES + JumpWing.names() + GrindWing.NAMES
static var STARTS: Array = HANDLING_STARTS + JumpWing.starts() + GrindWing.starts()
static var SPEEDS: Array = HANDLING_SPEEDS + JumpWing.speeds() + GrindWing.SPEEDS

# Non-aggressive rolling peer: uses ordinary throttle/brake, no lane lock,
# velocity override, defense or AI privileges. Its purpose is reproducibility.
class ContactPeerDriver:
	extends RefCounted
	func drive(mech: RacerMech) -> Dictionary:
		var err := 55.0 - mech.velocity.dot(Vector3.FORWARD)
		return {"throttle": clampf(err * 0.4, 0.0, 1.0), "brake": clampf(-err * 0.2, 0.0, 1.0)}

var player: RacerMech
var contact_peer: RacerMech
var telemetry: Telemetry
var jumps: JumpWing
var grinds: GrindWing
var readout: Label
var scenario := 0
var countdown := COUNTDOWN
var status := ""
var trial_started := false
var contact_finished := false
var _was_menu := false
var gate_index := 0
var missed_gates := 0
var previous_trial_position := Vector3.ZERO


func _ready() -> void:
	scenario = clampi(Game.lab_scenario, 0, NAMES.size() - 1)
	add_to_group("piloting_lab")
	process_physics_priority = -10
	_build_arena()
	jumps = JumpWing.new()
	add_child(jumps)
	grinds = GrindWing.new()
	add_child(grinds)
	player = RacerMech.new()
	player.name = "Player"
	# Use the same tuning source as races and rivals.
	if "--lab-test" in OS.get_cmdline_user_args() and "--heavy" in OS.get_cmdline_user_args():
		Game.frame_id = "heavy"
	player.tuning = TuningStore.runtime_preset(Game.frame_id)
	player.active_recovery = Game.lab_active_recovery
	player.air_alignment_rate = 0.35 if Game.lab_air_alignment else 0.0
	add_child(player)
	player.fell.connect(reset_trial, CONNECT_DEFERRED)
	player.destroyed.connect(reset_trial, CONNECT_DEFERRED)
	telemetry = Telemetry.new()
	telemetry.player = player
	add_child(telemetry)
	var tuning := TuningPanel.new()
	tuning.player = player
	add_child(tuning)
	var ui := CanvasLayer.new()
	add_child(ui)
	readout = Label.new()
	readout.position = Vector2(20, 20)
	readout.add_theme_font_size_override("font_size", 19)
	readout.add_theme_color_override("font_shadow_color", Color.BLACK)
	readout.add_theme_constant_override("shadow_offset_x", 2)
	readout.add_theme_constant_override("shadow_offset_y", 2)
	ui.add_child(readout)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	reset_trial()
	if "--lab-test" in OS.get_cmdline_user_args():
		var probe := preload("res://tests/lab_probe.gd").new()
		probe.lab = self
		add_child(probe)
	elif "--grind-test" in OS.get_cmdline_user_args():
		var probe := preload("res://tests/grind_probe.gd").new()
		probe.lab = self
		add_child(probe)
	elif "--jump-test" in OS.get_cmdline_user_args():
		var probe := preload("res://tests/jump_probe.gd").new()
		probe.lab = self
		add_child(probe)


func _build_arena() -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -25, 0)
	light.shadow_enabled = true
	add_child(light)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0.18, 0.23, 0.32)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color.WHITE
	world.environment.ambient_light_energy = 0.7
	add_child(world)
	_block(Vector3(0,-1,0), Vector3(1000,2,1000), Color(0.22,0.25,0.29))
	for z in range(-450, 451, 25):
		_block(Vector3(0,0.015,z), Vector3(40,0.03,0.35), Color(0.7,0.7,0.7), false)
	for x in [-120.0, 0.0, 120.0]:
		for side in [-1.0, 1.0]:
			_block(Vector3(x + side * 20.0,0.015,0), Vector3(0.4,0.03,850), Color(0.55,0.65,0.7), false)
	_block(Vector3(120,3,-100), Vector3(80,16,3), Color(0.8,0.35,0.2))
	var ramp := _block(Vector3(-120,5.2,-30), Vector3(30,2,60), Color(0.3,0.55,0.65))
	ramp.rotation_degrees.x = 12.0
	# Painted 60m radius line with a 12m-wide reference corridor (no invisible walls).
	for i in 72:
		var a := TAU * float(i) / 72.0
		for radius in [CIRCLE_RADIUS - 6.0, CIRCLE_RADIUS, CIRCLE_RADIUS + 6.0]:
			var marker := _block(CIRCLE_CENTER + Vector3(cos(a) * radius, 0.02, sin(a) * radius), Vector3(0.5, 0.04, 3.5), Color(0.85, 0.8, 0.4) if radius == CIRCLE_RADIUS else Color(0.45, 0.65, 0.72), false)
			marker.rotation.y = -a
	for i in SLALOM_GATES:
		var z := SLALOM_START_Z - float(i) * SLALOM_SPACING
		var side := -1.0 if i % 2 == 0 else 1.0
		# Solid center blocker, painted target on alternating sides.
		_block(Vector3(SLALOM_X, 1.5, z), Vector3(2, 3, 2), Color(0.9, 0.4, 0.15))
		_block(Vector3(SLALOM_X + side * SLALOM_OFFSET, 0.025, z), Vector3(7, 0.05, 1), Color(0.3, 0.9, 0.65), false)
	for edge in [-14.0, 14.0]:
		_block(Vector3(SLALOM_X + edge, 0.015, 10), Vector3(0.4, 0.03, 460), Color(0.55, 0.65, 0.7), false)


func _block(pos: Vector3, size: Vector3, color: Color, solid := true) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	root.position = pos
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material_override = mat
	root.add_child(mesh)
	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = Game.LAYER_WORLD
		root.add_child(body)
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		body.add_child(collision)
	return root


func reset_trial() -> void:
	Game.lab_scenario = scenario
	player.set_physics_process(false)
	if is_instance_valid(contact_peer):
		contact_peer.set_physics_process(false)
		contact_peer.collision_layer = 0
		contact_peer.collision_mask = 0
		remove_child(contact_peer)
		contact_peer.queue_free()
		contact_peer = null
	player.pack_contact = scenario in CONTACT_SCENARIOS
	player.collision_mask = Game.LAYER_WORLD | (Game.LAYER_PLAYER if player.pack_contact else 0)
	player.grind_rails.clear()
	if in_grind_wing():
		player.grind_rails.assign(grinds.lanes[scenario - FIRST_GRIND])
	player.reset_lab_state(Transform3D(Basis.IDENTITY, STARTS[scenario]), entry_speed(), scenario != 4)
	if player.pack_contact:
		contact_peer = RacerMech.new()
		contact_peer.is_rival = true
		contact_peer.pack_contact = true
		contact_peer.tuning = TuningStore.runtime_preset("light" if scenario in [7, 9, 11] else "heavy")
		contact_peer.bot = ContactPeerDriver.new()
		contact_peer.destroyed.connect(reset_trial, CONNECT_DEFERRED)
		add_child(contact_peer)
		contact_peer.set_physics_process(false)
		contact_peer.reset_lab_state(Transform3D(Basis.IDENTITY, STARTS[scenario] + (Vector3(0, 0, -70.0) if scenario == 11 else (Vector3(0, 0, -25.0) if scenario >= 9 else Vector3(3.6, 0, 0)))), 55.0, true)
		contact_peer.model.mat_trim.albedo_color = Color(1.0, 0.45, 0.2)
		contact_peer.model.mat_glow.albedo_color = Color(1.0, 0.45, 0.2)
	player.prepare_opening_charge()
	if is_instance_valid(contact_peer):
		contact_peer.prepare_opening_charge()
	telemetry.peer = contact_peer
	countdown = COUNTDOWN
	trial_started = false
	contact_finished = false
	telemetry.begin(NAMES[scenario])
	jumps.begin(scenario - FIRST_JUMP if in_jump_wing() else -1)
	telemetry.flights = jumps.flights
	gate_index = 0
	missed_gates = 0
	previous_trial_position = player.global_position
	status = ""


static func wing_for(i: int) -> int:
	return 2 if i >= FIRST_GRIND else (1 if i >= FIRST_JUMP else 0)


static func first_for_wing(i: int) -> int:
	return FIRST_GRIND if i == 2 else (FIRST_JUMP if i == 1 else 0)


func next_scenario() -> void:
	var wing := wing_for(scenario)
	scenario += 1
	if scenario >= NAMES.size() or wing_for(scenario) != wing:
		scenario = first_for_wing(wing)
	reset_trial()


func in_jump_wing() -> bool:
	return wing_for(scenario) == 1


func in_grind_wing() -> bool:
	return wing_for(scenario) == 2


func select_wing(i: int) -> void:
	scenario = first_for_wing(i)
	reset_trial()


## Jump and rail lanes can be entered slow or flat out.
func entry_speed() -> float:
	if (in_jump_wing() or in_grind_wing()) and Game.lab_entry == 1:
		return SPEEDS[scenario] * 0.6
	if (in_jump_wing() or in_grind_wing()) and Game.lab_entry == 2:
		return player.tuning.top_speed
	return SPEEDS[scenario]


func road_summary() -> String:
	if Game.road_mode != "hold":
		return "Road: floor snap (old rule)"
	var weight := "airborne" if not player.grounded else ("light" if player.road_load < 0.6 else ("pressed" if player.road_load > 1.4 else "level"))
	return "Road hold %.0f | load %.1f (%s) | grip %.0f" % [player.tuning.road_hold, player.road_load if player.grounded else 0.0, weight, player._effective_grip()]


func toggle_recovery() -> void:
	set_active_recovery(not player.active_recovery)


func set_active_recovery(on: bool) -> void:
	Game.lab_active_recovery = on
	player.active_recovery = on
	reset_trial()


func toggle_air_alignment() -> void:
	set_air_alignment(player.air_alignment_rate <= 0.0)


func set_air_alignment(on: bool) -> void:
	Game.lab_air_alignment = on
	player.air_alignment_rate = 0.35 if on else 0.0
	reset_trial()


func cycle_camera() -> void:
	player.rig.framing_mode = (player.rig.framing_mode + 1) % CAMERAS.size()
	reset_trial()


func export_trial() -> void:
	status = telemetry.export_csv()
	print("[lab] ", status)


## Record quarter-circle crossings and slalom gates as cumulative elapsed times.
## Gates measure execution; they do not constrain or reset the vehicle.
func _measure_gates() -> void:
	var pos := player.global_position
	if scenario == 5 and gate_index < 4:
		var a := -float(gate_index + 1) * PI * 0.5
		var tangent := Vector3(sin(a), 0, -cos(a))
		var gate := CIRCLE_CENTER + Vector3(cos(a), 0, sin(a)) * CIRCLE_RADIUS
		if (previous_trial_position - gate).dot(tangent) < 0.0 and (pos - gate).dot(tangent) >= 0.0:
			var cross := previous_trial_position.lerp(pos, -(previous_trial_position - gate).dot(tangent) / maxf((pos - previous_trial_position).dot(tangent), 0.001))
			if Vector2(cross.x - gate.x, cross.z - gate.z).length() > 6.0:
				missed_gates += 1
			telemetry.sector_times.append(telemetry.elapsed)
			gate_index += 1
	elif scenario == 6 and gate_index < SLALOM_GATES:
		var z := SLALOM_START_Z - float(gate_index) * SLALOM_SPACING
		if previous_trial_position.z > z and pos.z <= z:
			var f := (previous_trial_position.z - z) / maxf(previous_trial_position.z - pos.z, 0.001)
			var cross_x := lerpf(previous_trial_position.x, pos.x, f)
			var target := SLALOM_X + (-1.0 if gate_index % 2 == 0 else 1.0) * SLALOM_OFFSET
			if absf(cross_x - target) > 3.5:
				missed_gates += 1
			telemetry.sector_times.append(telemetry.elapsed)
			gate_index += 1
	previous_trial_position = pos
	telemetry.missed_gates = missed_gates


func _physics_process(dt: float) -> void:
	# Only lab physics pauses in the menu. Existing race semantics stay intact.
	if Game.ui_open:
		_was_menu = true
		player.set_physics_process(false)
		if is_instance_valid(contact_peer):
			contact_peer.set_physics_process(false)
		telemetry.recording = false
	else:
		if _was_menu and telemetry.tuning_changed():
			reset_trial()
		_was_menu = false
		if not trial_started:
			countdown = maxf(0.0, countdown - dt)
			if countdown <= 0.0:
				trial_started = true
		player.set_physics_process(trial_started and not contact_finished)
		if is_instance_valid(contact_peer):
			contact_peer.set_physics_process(trial_started and not contact_finished)
		telemetry.recording = trial_started and not contact_finished
		if trial_started:
			_measure_gates()
			jumps.measure(player, dt)
		if player.global_position.y < -20.0:
			# Preserve the failed trial until the player chooses reset.
			player.set_physics_process(false)
			telemetry.recording = false
			status = "OFF PLATFORM — export or reset"
	readout.text = "%s / %s | %s\n%s\n%s\nRecovery: %s | Air alignment: %.2f rad/s | Camera: %s\nCrashes %d | Scrapes %d | Hard landings %d | Vertical speed %+.1f m/s\nEnter / Start: reset   Tab: next   Esc / Select: all lab controls\n%s" % [
		NAMES[scenario], (player.tuning.frame_id + " / " + Game.handling_mode).to_upper(), "GO" if trial_started else "START IN %.1f" % countdown,
		telemetry.summary(), telemetry.resource_summary(), "Active" if player.active_recovery else "Forced",
		player.air_alignment_rate, CAMERAS[player.rig.framing_mode], player.crashes, player.scrapes, player.hard_landings, player.velocity.y, status]
	readout.text += "\nYaw requested / applied / grip: %+.2f / %+.2f / %.2f rad/s   |   shunts %d (%.2f charge)" % [player.yaw_requested, player.yaw_applied, player.grip_yaw_limit, player.side_count, player.side_spent]
	if in_jump_wing():
		readout.text += "\n" + road_summary()
		readout.text += "\nEntry: %s | %s" % [ENTRY_NAMES[Game.lab_entry], jumps.summary()]
	if in_grind_wing():
		readout.text += "\n" + GrindWing.HINTS[scenario - FIRST_GRIND]
		readout.text += "\nEntry: %s | %s | mounts %d | rail distance %.1f m | last exit %s (%.1f km/h)" % [ENTRY_NAMES[Game.lab_entry], "GRINDING" if player.grinding() else "FREE", player.grind_mounts, player.grind_distance, player.grind_exit, player.grind_exit_speed * 3.6]
	if scenario in [5, 6]:
		readout.text += "\nGates %d / %d | misses %d | %s" % [gate_index, 4 if scenario == 5 else SLALOM_GATES, missed_gates, "last %.2fs" % telemetry.sector_times[-1] if not telemetry.sector_times.is_empty() else ""]

	if is_instance_valid(contact_peer):
		readout.text += "\n" + ("Ranged pursuit — cyan target, R1 / F to fire (Circle in buttons mode)." if scenario == 11 else ("Closing peer — hold throttle, then pass." if scenario >= 9 else "Peer on right — position for contact; hold pace or change line.")) + "\nContacts %d | shunt contacts %d | closing %.1f m/s | impulse Δv %.1f m/s\nPeer %.0f km/h | energy %.0f%% | armor %.0f%% | lateral gap %+.1f m" % [
			player.contact_hits, player.shunt_contacts, player.last_contact_closing, player.last_contact_delta_v.length(),
			contact_peer.kmh(), 100.0 * contact_peer.fuel / contact_peer.tuning.fuel_max, 100.0 * contact_peer.protection_charge() / contact_peer.tuning.armor_max,
			contact_peer.global_position.x - player.global_position.x]
		readout.text += "\n%s | melee %d/%d hit | %s | peer recovery %.2fs" % [Game.contact_mode.to_upper(), player.melee_hits, player.melee_attempts, player.melee_event if player.melee_event_t > 0.0 else ("%s READY" % player.attack_preview_move.to_upper()) if player.ready_attack_target() != null else "Circle / F: attack" if Game.contact_mode == "blade" else "", contact_peer.disruption_remaining]
		if Game.ranged_enabled:
			readout.text += "\nWeapon hits %d/%d | ready %d (%.1fs) | energy spent %.2f" % [player.ranged_hits, player.ranged_shots, player.ranged_ready_windows, player.ranged_ready_seconds, player.ranged_spent]
		if Game.contact_mode == "blade" and not Game.ranged_enabled:
			var gap := contact_peer.global_position - player.global_position
			readout.text += "\nForward gap %.1fm | blade %d/%d | ready %d (%.1fs) | presses %d" % [gap.dot(player.heading), player.blade_hits, player.blade_attempts, player.attack_ready_windows, player.attack_ready_seconds, player.melee_presses]
		if contact_finished or player.global_position.z < -400.0 or contact_peer.global_position.z < -400.0 or player.global_position.y < -20.0 or contact_peer.global_position.y < -20.0 or absf(player.global_position.x) > 450.0 or absf(contact_peer.global_position.x) > 450.0:
			contact_finished = true
			player.set_physics_process(false)
			contact_peer.set_physics_process(false)
			telemetry.recording = false
			readout.text += "\nEND OF CONTACT TRIAL — export or reset"


func _unhandled_input(event: InputEvent) -> void:
	if Game.ui_open:
		return
	if event.is_action_pressed("restart"):
		reset_trial()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		next_scenario()
	elif event.is_action_pressed("frame_next") or event.is_action_pressed("frame_prev"):
		Game.frame_id = RigFrames.next(Game.frame_id, 1 if event.is_action_pressed("frame_next") else -1)
		get_tree().reload_current_scene()
