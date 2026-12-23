extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 --path . -- --test=res://tests/ink_probe.gd
## Checks scene integration and the mathematical kernel, not GPU pixels.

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
		check("uniform " + row[0], is_equal_approx(float(material.get_shader_parameter(row[0])), float(row[2])))
	Game.ink_settings["near_width"] = 2.2
	director.apply_ink_settings()
	check("live update without replacing material", quad.material_override == material and is_equal_approx(float(material.get_shader_parameter("near_width")), 2.2))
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
