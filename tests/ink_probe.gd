extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 --path . -- --test=res://tests/ink_probe.gd
## Checks scene integration and the mathematical kernel, not GPU pixels.

class Hold:
	var boost := false
	func drive(_m: Object) -> Dictionary: return {"throttle": 1.0, "boost": boost}


## Holds one speed long enough for the camera's ramp to settle.
func _drive(hold: Hold, boost: bool, speed: float) -> void:
	hold.boost = boost
	await _place(race.course.start_s + 20.0, speed)
	player.rig.strain = 0.0
	for i in 40:
		player.fuel = player.tuning.fuel_max
		player.velocity = player.velocity.normalized() * speed if player.velocity.length() > 1.0 else player.heading * speed
		await _frames(1)


func _run() -> void:
	await _frames(3)
	var director: StyleDirector
	for child in race.get_children():
		if child is StyleDirector:
			director = child
	check("style director exists", director != null)
	if director == null:
		get_tree().quit(1)
		return
	check("only Prototype and Haze Ink", Game.STYLE_NAMES == ["PROTOTYPE", "HAZE INK"])
	check("four outline comparisons", Game.INK_NAMES.size() == 4)
	Game.style = Game.STYLE_HAZE_INK
	Game.ink_mode = Game.INK_HAND_DRAWN
	director.apply()
	await _frames(2)
	var quad := director._edges
	check("one camera overlay, shadow disabled", quad != null and quad.visible and quad.get_parent() == player.rig.cam and quad.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var material := quad.material_override as ShaderMaterial
	check("depth-only shader selected", material.shader.resource_path.ends_with("hand_drawn_ink.gdshader"))
	check("overlay before transparent effects", material.render_priority == Material.RENDER_PRIORITY_MIN)
	for row in Game.INK_FIELDS:
		if row[0].begins_with("boost_shake"):
			continue   # driven every frame, checked below
		check("uniform " + row[0], is_equal_approx(float(material.get_shader_parameter(row[0])), float(row[2])))
	Game.ink_settings["near_width"] = 2.2
	director.apply_ink_settings()
	check("live update without replacing material", quad.material_override == material and is_equal_approx(float(material.get_shader_parameter("near_width")), 2.2))
	# Boost shake: needs both boost and speed, and settles again.
	var hold := Hold.new()
	player.bot = hold
	race.state = "run"
	player.locked = false
	var fast := player.tuning.top_speed
	Game.ink_settings["boost_shake"] = 2.5
	await _drive(hold, false, fast)
	check("top speed without boost leaves outlines still", player.rig.strain < 0.02 and float(material.get_shader_parameter("shake_pixels")) < 0.05, "%.3f" % player.rig.strain)
	await _drive(hold, true, fast * 0.35)
	check("boosting while slow leaves outlines still", player.rig.strain < 0.05, "%.3f at %.0f km/h" % [player.rig.strain, player.kmh()])
	await _drive(hold, true, fast)
	check("boosting at top speed shakes them", player.boosting and player.rig.strain > 0.6 and float(material.get_shader_parameter("shake_pixels")) > 1.0, "%.3f" % player.rig.strain)
	# Comfort and FOV tuning must not switch it off (they once did).
	var cam_values: Dictionary = Game.camera_settings.values.duplicate()
	Game.camera_settings.values["motion_amount"] = 0.0
	Game.camera_settings.values["fov_ramp_kmh"] = 600.0
	await _drive(hold, true, fast)
	check("still shakes with low inertia and a long FOV ramp", float(material.get_shader_parameter("shake_pixels")) > 1.0, "%.2f px" % float(material.get_shader_parameter("shake_pixels")))
	Game.camera_settings.values = cam_values
	var lines: SpeedLines = player.find_children("*", "SpeedLines", true, false)[0]
	check("speed lines show at top speed", lines._draw.visible and lines.strength > 0.5, "%.2f" % lines.strength)
	Game.fx_settings.set_on("lines", false)
	await _frames(2)
	check("speed lines switch off", not lines._draw.visible)
	Game.fx_settings.set_on("lines", true)
	await _drive(hold, false, fast * 0.5)
	check("no speed lines at half speed", not lines._draw.visible)
	# Paused means still.
	await _drive(hold, true, fast)
	Game.ui_open = true
	player.rig.shake = 1.0
	await _frames(5)
	var pose := [player.rig.feedback_pivot.transform, material.get_shader_parameter("shake_seed"), lines._clock, MachineFx.of(player).now]
	await _frames(40)
	check("camera, outlines, speed lines and effects stop while paused", pose == [player.rig.feedback_pivot.transform, material.get_shader_parameter("shake_seed"), lines._clock, MachineFx.of(player).now])
	Game.ui_open = false
	player.rig.shake = 0.0
	Game.ink_settings["boost_shake"] = 0.0
	await _frames(2)
	check("zero turns boost shake off", is_zero_approx(float(material.get_shader_parameter("shake_pixels"))))
	Game.ink_settings["boost_shake"] = 2.5
	hold.boost = false
	await _frames(90)
	check("outlines settle after boost", player.rig.strain < 0.02, "%.3f" % player.rig.strain)
	Game.palette = 3
	director.apply()
	check("ink follows palette", material.get_shader_parameter("ink") == StyleDirector.PALETTES[3]["ink"])
	Game.ink_mode = Game.INK_SELECTIVE
	director.apply()
	check("selective disables screen overlay", not quad.visible)
	Game.ink_mode = Game.INK_NONE
	director.apply()
	check("no ink disables screen overlay", not quad.visible)
	Game.ink_mode = Game.INK_HAND_DRAWN
	Game.style = Game.STYLE_PROTOTYPE
	director.apply()
	check("prototype disables screen overlay", not quad.visible)
	Game.style = Game.STYLE_HAZE_INK
	director.apply()
	check("reuses existing overlay", director._edges == quad and quad.visible)
	Game.ink_mode = Game.INK_FULL
	director.apply()
	check("legacy Full Ink uses renderer-appropriate shader", (quad.material_override as ShaderMaterial).shader.resource_path.ends_with("edges.gdshader" if Game.full_ink_supported() else "hand_drawn_ink.gdshader"))
	# Mirror the shader's raw-depth second difference. A linear gradient
	# may have a very large first derivative but exactly zero curvature.
	check("grazing planar road cancels", is_zero_approx(_edge(0.10, 0.02, 0.18, 0.07, 0.13)))
	check("distant planar road cancels", is_zero_approx(_edge(0.001, 0.0005, 0.0015, 0.0009, 0.0011)))
	check("silhouette detected", _edge(0.1, 0.1, 0.0, 0.1, 0.1) > 0.05)
	check("depth step detected", _edge(0.1, 0.1, 0.05, 0.1, 0.1) > 0.05)
	check("small curvature below threshold", _edge(0.1, 0.1005, 0.1005, 0.1, 0.1) < 0.025)
	print("INK PROBE: ", fails, " failures")
	get_tree().quit(fails)

func _edge(c: float, l: float, r: float, u: float, d: float) -> float:
	return maxf(absf(l + r - 2.0 * c), absf(u + d - 2.0 * c)) / maxf(maxf(maxf(c, l), maxf(r, u)), maxf(d, 0.000001))
