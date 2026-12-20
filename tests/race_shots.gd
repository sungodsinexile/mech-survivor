extends "res://tests/probe_base.gd"
## Screenshots: the real chase camera at each feature, during a bot lap; a top-down
## map; the two frames side by side.
##   godot --path . --resolution 1280x720 -- --test=res://tests/race_shots.gd

const Bot := preload("res://tests/bot_driver.gd")


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/race_%s.png" % name)
	print("shot ", name)


func _lap_shots() -> void:
	var c := race.course
	var bot = Bot.new(c)
	player.bot = bot
	race.count_t = 0.05
	await _frames(10)
	var plan := [["1_start_straight", c.start_s + 520.0], ["2_sweeper", c.seg_s[4]], ["3_slalom", c.slalom[2]["s"] - 30.0],
		["4_climb", c.seg_s[11]], ["5_tube", c.bridge_s - 6.0], ["6_descent", c.seg_s[15]], ["7_chasm", c.gap0 + 30.0],
		["8_hairpin", c.seg_s[20]], ["9_ramp", c.ramp_lip_s() + 20.0], ["10_mesa_top", c.mesa0 + 120.0]]
	var k := 0
	var t := 0.0
	while k < plan.size() and t < 200.0:
		await _frames(1)
		t += 1.0 / 60.0
		var d := c.delta_s(plan[k][1], player.progress_s)
		if d >= 0.0 and d < 40.0:
			await _shot(plan[k][0])
			k += 1


func _run() -> void:
	await _frames(20)
	var c := race.course
	if "--part2" in OS.get_cmdline_user_args():
		var bot2 = Bot.new(c)
		player.bot = bot2
		await _place(c.under_s - 140.0, 85.0)
		for i in 300:
			await _frames(1)
			if c.delta_s(c.under_s - 25.0, player.progress_s) >= 0.0:
				break
		await _shot("11_under_bridge")
	else:
		await _shot("0_grid")
		await _lap_shots()
	player.bot = null
	# Top-down map.
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1550.0
	cam.far = 5000.0
	race.add_child(cam)
	cam.global_position = Vector3(0, 1500, 0)
	cam.rotation = Vector3(-PI * 0.5, 0, 0)
	cam.current = true
	for h in get_tree().get_nodes_in_group("race_hud"):
		h.visible = false
	await _frames(3)
	await _shot("12_map")
	# Frames side by side, on the start straight.
	var at := c.respawn_xform(c.start_s + 40.0)
	var light := RacerModel.new()
	light.setup("light")
	race.add_child(light)
	var heavy := RacerModel.new()
	heavy.setup("heavy")
	race.add_child(heavy)
	var r := c.lateral_dir(c.start_s + 40.0)
	light.global_transform = Transform3D(at.basis, at.origin - Vector3.UP + r * 4.0)
	heavy.global_transform = Transform3D(at.basis, at.origin - Vector3.UP - r * 4.0)
	player.visible = false
	var fwd := -at.basis.z
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 40.0
	cam.global_position = at.origin + fwd * 18.0 + Vector3.UP * 3.5 + r * 6.0
	cam.look_at(at.origin + Vector3.UP * 2.5, Vector3.UP)
	await _frames(20)
	await _shot("13_frames")
	print("=== DONE: 0 failures ===")
	get_tree().quit()
