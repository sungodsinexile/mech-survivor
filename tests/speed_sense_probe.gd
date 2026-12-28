extends "res://tests/probe_base.gd"
## Speed feedback: grows with velocity all the way up, survives letting go of boost, and never
## touches driving. Burning armor shows on the machine, in the sound and in the hands.
##   godot --headless --fixed-fps 60 --path . -- --pack --course=speedway --test=res://tests/speed_sense_probe.gd --shared-tuning

class Hold:
	var boost := false
	func drive(_m: Object) -> Dictionary: return {"throttle": 1.0, "boost": boost}

var hold := Hold.new()
var lines: SpeedLines
var edge: OverboostEdge


## Hold one speed on the first straight until everything eased has settled.
func _cruise(kmh: float, boost: bool, empty := false, ticks := 60) -> void:
	hold.boost = boost
	await _place(race.course.start_s + 60.0, kmh / 3.6)
	player.rig._fov = Game.camera_settings.fov_target(kmh / 3.6)      # its slow easing is not what is tested
	await _keep(kmh, empty, ticks)


func _keep(kmh: float, empty: bool, ticks: int) -> void:
	for i in ticks:
		player.fuel = 0.0 if empty else player.tuning.fuel_max
		player.armor_charge = player.tuning.armor_max * 0.8
		player.velocity = player.velocity.normalized() * kmh / 3.6
		await _frames(1)


func _loop(name: String) -> Array:
	var p = Sfx._loops.get(name)
	return [p.get_meta("level_db"), p.pitch_scale] if p != null else [-80.0, 0.0]


## Everything that ought to mean "how fast".
func _speed_cues() -> Array:
	return [lines.strength + lines.extra, _loop("wind")[0], _loop("wind")[1], _loop("skate_cruise")[1], player.rig.cam.fov]


func _run() -> void:
	await _frames(20)
	for r in race.pack.rivals:
		r.set_physics_process(false)
		r.model.set_physics_process(false)
	player.bot = hold
	lines = player.find_children("*", "SpeedLines", true, false)[0]
	edge = player.find_children("*", "OverboostEdge", true, false)[0]
	var fx := Game.fx_settings
	check("on by default, so the first launch shows it", fx.feel_on())

	var before := []
	var after := []
	var speeds := [300.0, 380.0, 460.0, 540.0]
	for feel in [false, true]:
		fx.set_feel(feel)
		for kmh: float in speeds:
			await _cruise(kmh, false)
			(after if feel else before).append(_speed_cues())
	check("baseline: lines and wind are level from 380 km/h up", is_equal_approx(before[1][0], before[3][0]) and absf(before[1][1] - before[3][1]) < 0.05 and absf(before[1][2] - before[3][2]) < 0.001, "%s" % [before])
	var rising := true
	var never_less := true
	for i in speeds.size():
		for c in 5:
			never_less = never_less and after[i][c] >= before[i][c] - 0.03
			if i > 0 and c < 4:
				rising = rising and after[i][c] > after[i - 1][c] + 0.01
	check("new: lines, wind and skates all keep rising", rising, "%s" % [after])
	check("new is never less than baseline at any speed", never_less)
	check("the camera's own FOV tuning is untouched", range(4).all(func(i): return absf(after[i][4] - before[i][4]) < 0.05))

	# Boost, let go, keep the speed: what means speed stays, what means thrust goes.
	await _cruise(430.0, true)
	var burning := _speed_cues()
	var crouch := player.model.targets.pitch
	var roar: float = _loop("engine_boost")[0]
	hold.boost = false
	await _keep(430.0, false, 90)
	var coasting := _speed_cues()
	var kept := true
	for c in 4:
		kept = kept and absf(burning[c] - coasting[c]) < 0.05
	check("releasing boost leaves every speed cue alone", kept, "%s -> %s" % [burning, coasting])
	check("releasing boost drops the roar and the flame", _loop("engine_boost")[0] < roar - 2.0 and player.model._thrust == 0.0)
	var new_drop := crouch - player.model.targets.pitch
	fx.set_feel(false)
	await _keep(430.0, false, 90)
	var old_drop := crouch - player.model.targets.pitch
	check("the machine stays low at speed", new_drop < old_drop * 0.45 and new_drop > 0.0, "stands up %.2f rad, was %.2f" % [new_drop, old_drop])
	fx.set_feel(true)
	await _cruise(120.0, false, false, 90)
	var slow := player.model.targets.pitch
	fx.set_feel(false)
	await _cruise(120.0, false, false, 90)
	check("low-speed posture is unchanged", absf(slow - player.model.targets.pitch) < 0.02)

	# Three states: cruising, spending energy, spending armor.
	fx.set_feel(true)
	await _cruise(400.0, true)
	var flame: MeshInstance3D = player.model._main_flames[0]
	var clean_tint: Color = flame.get_instance_shader_parameter("tint")
	var clean_drive: float = flame.get_instance_shader_parameter("drive")
	var clean_pitch: float = _loop("engine_boost")[1]
	var sparks: int = MachineFx.of(player).born["spark"]
	await _keep(400.0, false, 30)
	check("energy boost: clean flame, no sparks, no pulse", player.model._burn == 0.0 and MachineFx.of(player).born["spark"] == sparks and edge.pulse == 0.0 and player.rig._burn_t < 0.0)
	await _keep(400.0, true, 3)
	check("armor starts paying: one pulse", player.armor_overboost and edge.pulse > 0.8, "%.2f" % edge.pulse)
	var peaks := 0
	var was := edge.pulse
	for i in 90:
		await _keep(400.0, true, 1)
		peaks += int(edge.pulse > was)
		was = edge.pulse
	check("and only one, however long it burns", peaks == 0 and edge.pulse == 0.0)
	var tint: Color = flame.get_instance_shader_parameter("tint")
	check("armor boost: orange, ringless flame", tint.g < clean_tint.g - 0.2 and float(flame.get_instance_shader_parameter("drive")) < clean_drive * 0.3, "%s from %s" % [tint, clean_tint])
	check("armor boost: sparks and open vents", MachineFx.of(player).born["spark"] > sparks + 30 and player.model.targets.fins > 0.25, "fins %.2f" % player.model.targets.fins)
	check("armor boost: the roar drops in pitch", _loop("engine_boost")[1] < clean_pitch * 0.9, "%.2f from %.2f" % [_loop("engine_boost")[1], clean_pitch])
	hold.boost = false
	await _keep(400.0, true, 30)
	check("all of it ends on release", player.model._burn == 0.0 and edge.level == 0.0 and Sfx.race_audio._burn == 0.0 and player.model.targets.fins < 0.1)
	check("vibration: a knock, then a throb, never constant", RacerCamera.burn_rumble(-1.0) == 0.0 and RacerCamera.burn_rumble(0.05) == 1.0 and RacerCamera.burn_rumble(0.25) == 0.0 and RacerCamera.burn_rumble(0.4) == 0.5 and RacerCamera.burn_rumble(0.7) < 0.2)

	# Looks and sound only: the same drive lands in the same place, spending the same.
	var ends := []
	for feel in [false, true]:
		fx.set_feel(feel)
		hold.boost = true
		await _place(race.course.start_s + 60.0, 60.0)
		player.fuel = 0.6
		player.armor_charge = player.tuning.armor_max
		player.impact_recharge_delay = 0.0
		player._cancel_hybrid()
		await _frames(150)
		hold.boost = false
		await _frames(60)
		ends.append([player.global_position, player.velocity, player.fuel, player.armor_charge])
	check("driving and resources are identical either way", (ends[0][0] as Vector3).distance_to(ends[1][0]) < 0.01 and (ends[0][1] as Vector3).distance_to(ends[1][1]) < 0.01 and is_equal_approx(ends[0][2], ends[1][2]) and is_equal_approx(ends[0][3], ends[1][3]), "%s" % [ends])

	# Paused means still, and the A/B key flips all three.
	fx.set_feel(true)
	await _cruise(400.0, true, true, 5)
	Game.ui_open = true
	await _frames(2)
	var held := [edge.pulse, lines._clock]
	await _frames(20)
	check("nothing moves while paused", held == [edge.pulse, lines._clock])
	Game.ui_open = false
	var values: Dictionary = fx.values.duplicate()
	var press := InputEventAction.new()
	press.action = "compare_feel"
	press.pressed = true
	Input.parse_input_event(press)
	await _frames(3)
	check("the A/B key turns it all off", not fx.on("sense") and not fx.on("refs") and not fx.on("burn"))
	Input.parse_input_event(press.duplicate())
	await _frames(3)
	check("and back on, with slider values kept", fx.feel_on() and fx.values == values)
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit(fails)
