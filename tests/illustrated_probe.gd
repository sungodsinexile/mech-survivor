extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 --path . -- --test=res://tests/illustrated_probe.gd

func _run() -> void:
	await _frames(3)
	var gallery := load("res://scenes/illustrated_materials.tscn").instantiate() as Node3D
	for kind in ["stone_ground","dirt","rusty_steel","damaged_steel","scratched_steel","stained_concrete"]:
		var sample := gallery.get_node(kind+"/PlaneStudy") as MeshInstance3D
		var finish := sample.material_override as ShaderMaterial
		check(kind,finish.get_shader_parameter("pigment")>0 and finish.get_shader_parameter("grain")!=null)
	gallery.free()
	var director := get_tree().get_first_node_in_group("style_director") as StyleDirector
	Game.style = Game.STYLE_HAZE_INK
	Game.ink_mode = Game.INK_HAND_DRAWN
	Game.illustrated_materials = false
	director.apply()
	var base := player.model.mat_shell
	var original := director._styled(base)
	Game.illustrated_materials = true
	director.apply()
	var shell := director._styled(base) as ShaderMaterial
	check("frame lacquer preserves source paint", shell != null and shell.get_shader_parameter("paint") == base.albedo_color)
	check("frame lacquer is cached", director._styled(base) == shell)
	var original_color := base.albedo_color
	base.albedo_color = Color.CORAL
	director.restyle(player.model, [base])
	var repainted := director._styled(base) as ShaderMaterial
	check("live paint updates only the instance", repainted != null and repainted != shell and repainted.get_shader_parameter("paint") == Color.CORAL and shell.get_shader_parameter("paint") == original_color)
	base.albedo_color = original_color
	director.restyle(player.model, [base])
	for kind in ["concrete", "hull_red", "steel", "dark", "paint", "rust"]:
		var mat := director._styled(load("res://materials/kit_%s.tres" % kind)) as ShaderMaterial
		check("kit " + kind, mat != null and mat.shader == load("res://shaders/style/illustrated.gdshader"))
	check("road uses pavement", director._styled(load("res://materials/sand.tres")) == load("res://materials/illustrated/pavement.tres"))
	check("glow keeps its original shader family", director._styled(player.model.mat_glow) is StandardMaterial3D)
	var ghost := base.duplicate() as StandardMaterial3D
	ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	check("transparent ghosts bypass preview", director._styled(ghost) == null)
	var overlay := director._edges.material_override as ShaderMaterial
	Game.ink_settings["surface_ink"] = 0.7
	director.apply_ink_settings()
	check("color sampling enabled", overlay.shader.resource_path.ends_with("surface_ink.gdshader") and is_equal_approx(overlay.get_shader_parameter("surface_ink"), 0.7))
	Game.ink_settings["surface_ink"] = 0.0
	director.apply_ink_settings()
	check("depth-only variant restored", overlay.shader.resource_path.ends_with("hand_drawn_ink.gdshader") and overlay.get_shader_parameter("ink") == StyleDirector.PALETTES[Game.palette]["ink"])
	Game.illustrated_materials = false
	director.apply()
	check("legacy shading restored", director._styled(base) is StandardMaterial3D and original is StandardMaterial3D)
	Game.style = Game.STYLE_PROTOTYPE
	Game.illustrated_materials = true
	director.apply()
	check("prototype restores exact source", director._styled(base) == base)
	print("ILLUSTRATED PROBE: ", fails, " failures")
	get_tree().quit(fails)
