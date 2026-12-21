extends Node3D
## A shared-physics test environment, not a second vehicle controller.
const Telemetry = preload("res://scripts/lab/telemetry.gd")
const NAMES := ["Standing start", "High-speed steering", "Wall approach", "Ramp approach", "Airborne steering"]
const STARTS := [Vector3(0, 0.1, 350), Vector3(0, 0.1, 200), Vector3(120, 0.1, 0), Vector3(-120, 0.1, 100), Vector3(0, 25, 200)]
const SPEEDS := [0.0, 65.0, 45.0, 55.0, 55.0]
const CAMERAS := ["Stock blend", "Heading", "Velocity", "Speed-adaptive"]
const COUNTDOWN := 1.5

var player: RacerMech
var telemetry: Telemetry
var readout: Label
var scenario := 0
var countdown := COUNTDOWN
var status := ""
var trial_started := false
var _was_menu := false


func _ready() -> void:
	add_to_group("piloting_lab")
	process_physics_priority = -10
	_build_arena()
	player = RacerMech.new()
	player.name = "Player"
	# The existing store skips later loads within a session; each lab entry
	# receives a fresh preset, and intentionally reloads the saved values.
	if "--lab-test" in OS.get_cmdline_user_args() and "--heavy" in OS.get_cmdline_user_args():
		Game.frame_id = "heavy"
	player.tuning = FrameStats.preset(Game.frame_id)
	if not "--lab-test" in OS.get_cmdline_user_args():
		TuningStore.apply_saved(player.tuning, true)
	add_child(player)
	player.fell.connect(reset_trial, CONNECT_DEFERRED)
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
	player.set_physics_process(false)
	player.reset_lab_state(Transform3D(Basis.IDENTITY, STARTS[scenario]), SPEEDS[scenario], scenario != 4)
	countdown = COUNTDOWN
	trial_started = false
	telemetry.begin(NAMES[scenario])
	status = ""


func next_scenario() -> void:
	scenario = (scenario + 1) % NAMES.size()
	reset_trial()


func toggle_recovery() -> void:
	player.active_recovery = not player.active_recovery
	reset_trial()


func toggle_air_alignment() -> void:
	player.air_alignment_rate = 0.0 if player.air_alignment_rate > 0.0 else 0.35
	reset_trial()


func cycle_camera() -> void:
	player.rig.framing_mode = (player.rig.framing_mode + 1) % CAMERAS.size()
	reset_trial()


func export_trial() -> void:
	status = telemetry.export_csv()
	print("[lab] ", status)


func _physics_process(dt: float) -> void:
	# Only lab physics pauses in the menu. Existing race semantics stay intact.
	if Game.ui_open:
		_was_menu = true
		player.set_physics_process(false)
		telemetry.recording = false
	else:
		if _was_menu and telemetry.tuning_changed():
			reset_trial()
		_was_menu = false
		if not trial_started:
			countdown = maxf(0.0, countdown - dt)
			if countdown <= 0.0:
				trial_started = true
		player.set_physics_process(trial_started)
		telemetry.recording = trial_started
		if player.global_position.y < -20.0:
			# Preserve the failed trial until the player chooses reset.
			player.set_physics_process(false)
			telemetry.recording = false
			status = "OFF PLATFORM — export or reset"
	readout.text = "%s / %s | %s\n%s\n%s\nRecovery: %s | Air alignment: %.2f rad/s | Camera: %s\nCrashes %d | Scrapes %d | Hard landings %d | Vertical speed %+.1f m/s\nEnter / Start: reset   Tab: next   Esc / Select: all lab controls\n%s" % [
		NAMES[scenario], player.tuning.frame_id.to_upper(), "GO" if trial_started else "START IN %.1f" % countdown,
		telemetry.summary(), telemetry.resource_summary(), "Active" if player.active_recovery else "Forced",
		player.air_alignment_rate, CAMERAS[player.rig.framing_mode], player.crashes, player.scrapes, player.hard_landings, player.velocity.y, status]


func _unhandled_input(event: InputEvent) -> void:
	if Game.ui_open:
		return
	if event.is_action_pressed("restart"):
		reset_trial()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		next_scenario()
	elif event.is_action_pressed("frame_next") or event.is_action_pressed("frame_prev"):
		Game.frame_id = "heavy" if Game.frame_id == "light" else "light"
		get_tree().reload_current_scene()
