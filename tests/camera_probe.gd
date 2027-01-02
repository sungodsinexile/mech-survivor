extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 --path . -- --test=res://tests/camera_probe.gd

func _travel(rate: int) -> Array[Vector3]:
	var state: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	for i in rate:
		state = RacerCamera.spring_step(state[0], state[1], Vector3.FORWARD * 90.0 * i / rate,
			Vector3.FORWARD * 90.0 * (i + 1) / rate, 1.0 / rate, 160.0, 16.0, 14.0)
	return state


func _run() -> void:
	await _frames(5)
	# A unit-mass spring should delay a step then overshoot and settle.
	var goal := Vector3(5, 0, 0)
	var state := RacerCamera.spring_step(Vector3.ZERO, Vector3.ZERO, goal, goal, 1.0 / 60.0, 160.0, 16.0, 14.0)
	check("spring delays target", state[0].x > 0.0 and state[0].x < 1.0)
	var overshoot := false
	for i in 120:
		state = RacerCamera.spring_step(state[0], state[1], goal, goal, 1.0 / 60.0, 160.0, 16.0, 14.0)
		overshoot = overshoot or state[0].x > goal.x + 0.1
	check("underdamped spring overshoots", overshoot)
	check("spring settles", state[0].distance_to(goal) < 0.01 and state[1].length() < 0.05)
	state = RacerCamera.spring_step(Vector3.ZERO, Vector3.ZERO, goal, goal, 1.0, 400.0, 40.0, 14.0)
	check("maximum stiffness/damping remains stable", state[0].distance_to(goal) < 0.1)
	state = RacerCamera.spring_step(Vector3.ZERO, Vector3.ZERO, goal, goal, 0.1, 10.0, 0.0, 1.0)
	check("lag cap", state[0].distance_to(goal) <= 1.001)
	state = RacerCamera.spring_step(Vector3.ZERO, Vector3.ONE, goal, goal, 0.1, 0.0, 16.0, 14.0)
	check("zero stiffness selects direct follow", state[0] == goal and state[1] == Vector3.ZERO)
	check("30 / 120 fps agree", _travel(30)[0].distance_to(_travel(120)[0]) < 0.05)
	var fast := RacerCamera.road_rumble(90.0, 90.0, true, false, 0.25)
	check("road rumble builds with speed", fast > RacerCamera.road_rumble(40.0, 90.0, true, false, 0.25) and RacerCamera.road_rumble(0.0, 90.0, true, false, 0.25) == 0.0)
	check("drift loses road vibration", is_equal_approx(RacerCamera.road_rumble(90.0, 90.0, true, true, 0.25), fast * 0.25))
	check("airborne loses road vibration", RacerCamera.road_rumble(90.0, 90.0, false, false, 0.25) < fast * 0.2)
	var settings = Game.camera_settings
	check("default road vibration uses only fine motor", RacerCamera.rumble_motors(0.5, 0.0, settings.number("rumble_motor_blend")) == Vector2(0.5, 0.0))
	check("heavy mix is selectable", RacerCamera.rumble_motors(0.5, 0.0, 1.0) == Vector2(0.0, 0.5))
	check("impact favors strong motor", RacerCamera.rumble_motors(0.0, 0.8, 0.0).y > 0.7)
	check("motor output bounded", RacerCamera.rumble_motors(1.0, 1.0, 0.5).y <= 1.0)
	check("default FOV ramp preserves old behavior", is_equal_approx(settings.fov_target(25.0), 70.0) and is_equal_approx(settings.fov_target(62.5), 82.0) and is_equal_approx(settings.fov_target(100.0), 94.0))
	var old := ConfigFile.new()
	old.set_value("camera", "fov_low", 80.0)
	old.set_value("camera", "fov_high", 105.0)
	old.set_value("camera", "spring_stiffness", 200.0)
	settings.apply_config(old)
	check("legacy FOV and spring settings migrate", settings.fov_target(0.0) == 80.0 and settings.fov_target(100.0) == 105.0 and settings.number("spring_stiffness") == 200.0)
	settings.values["fov_low"] = 85.0
	check("base FOV shifts full range", settings.fov_target(0.0) == 85.0 and settings.fov_target(100.0) == 110.0)
	settings.values["fov_start_kmh"] = 180.0
	settings.values["fov_ramp_kmh"] = 180.0
	check("FOV ramp timing is configurable", settings.fov_target(50.0) == 85.0 and settings.fov_target(100.0) == 110.0)
	settings.values["fov_boost"] = 80.0
	check("FOV upper limit is enforced", settings.fov_target(1000.0) == 120.0)
	settings.mode = 1
	check("blend control inactive outside blend mode", not settings.inactive_reason("velocity_weight").is_empty())
	settings.reset_defaults()
	var rig := player.rig
	check("camera is independent and shake has its own pivot", rig.top_level and rig.cam.get_parent() == rig.feedback_pivot and rig.cam.current)
	Game.ui_open = true
	await _frames(2)
	var before := rig._spring_velocity
	rig.add_shake(0.8, Vector3.DOWN * 30.0)
	check("impact injects downward spring momentum", rig._spring_velocity.y < before.y and rig.shake >= 0.8)
	Game.ui_open = false   # shake stands still behind a menu
	await get_tree().process_frame
	await get_tree().process_frame
	check("shake is applied to child, not base", rig.feedback_pivot.position.length() > 0.001)
	Game.ui_open = true
	var old_pos := rig.global_position
	var xf := race.course.respawn_xform(race.course.start_s + 350.0)
	player.place_at(xf, 0.0)
	check("teleport clears momentum and effects immediately", not rig._initialized and rig._spring_velocity == Vector3.ZERO and rig.shake == 0.0 and rig.feedback_pivot.transform == Transform3D.IDENTITY)
	await get_tree().process_frame
	await get_tree().process_frame
	check("teleport camera starts near new mech", rig.global_position.distance_to(player.global_position) < 30.0 and rig.global_position.distance_to(old_pos) > 50.0)
	check("low speed FOV retained", is_equal_approx(rig.cam.fov, Game.camera_settings.number("fov_low")))
	player.velocity = player.heading * 110.0
	await _frames(12)
	check("FOV smoothly widens under acceleration", rig.cam.fov > Game.camera_settings.number("fov_low") and rig.cam.fov < settings.fov_target(110.0))
	await _frames(120)
	check("high speed FOV retained", absf(rig.cam.fov - settings.fov_target(110.0)) < 0.02)
	check("menu clears rumble", rig._running_device == -1 and rig._impact_rumble == 0.0)
	settings.values["fov_low"] = 85.0
	settings.values["fov_boost"] = 0.0
	settings.values["motion_amount"] = 0.0
	settings.values["speed_framing"] = 0.0
	rig.add_shake(1.0, Vector3.DOWN * 60.0)
	await _frames(3)
	check("fixed FOV ignores speed immediately", is_equal_approx(rig.cam.fov, 85.0))
	check("motion master clears spring and pivot", rig._spring_velocity == Vector3.ZERO and rig.feedback_pivot.transform.is_equal_approx(Transform3D.IDENTITY) and rig.global_position.is_equal_approx(rig._last_target))
	check("fixed FOV disables timing controls", not settings.inactive_reason("fov_response").is_empty())
	check("fixed framing disables fast endpoints", not settings.inactive_reason("distance_high").is_empty())
	settings.reset_defaults()
	Game.ui_open = false
	print("Camera probe failures: ", fails)
	get_tree().quit(fails)
