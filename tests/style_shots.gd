extends "res://tests/probe.gd"
## Same three shots in every visual style:
##   godot --path . --fixed-fps 60 --resolution 1280x720 -- --test=res://tests/style_shots.gd

var cam: Camera3D
var director: StyleDirector


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/%s.png" % name)
	print("shot ", name)


func _run() -> void:
	for c in main.get_children():
		if c is StyleDirector:
			director = c
	Game.enemies_enabled = false
	_clear_enemies()
	cam = Camera3D.new()
	cam.fov = 42.0
	cam.far = 6000.0
	main.add_child(cam)
	await _secs(2.5)   # noise textures build
	var which := [0, 1, 2, 3, 4]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--styles="):
			which = Array(a.substr(9).split(",")).map(func(x): return int(x))
	var pals := [0]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--palettes="):
			pals = Array(a.substr(11).split(",")).map(func(x): return int(x))
	var inks := [0]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--inks="):
			inks = Array(a.substr(7).split(",")).map(func(x): return int(x))
	var only_ab := "--two-shots" in OS.get_cmdline_user_args()
	var runs := []
	for st in which:
		for pl in (pals if st == 5 else [0]):
			for ik in (inks if st == 5 else [0]):
				runs.append([st, pl, ik])
	for run in runs:
		var st: int = run[0]
		Game.style = st
		Game.palette = run[1]
		Game.ink_mode = run[2]
		director.apply()
		await _secs(0.6)
		var tag := "s%d_%s" % [st, Game.STYLE_NAMES[st].to_lower().replace(" ", "_")]
		if st == 5:
			tag += "_p%d_i%d" % [Game.palette, Game.ink_mode]
		# 1) flying down the canyon at speed (gameplay camera)
		cam.current = false
		player.set_physics_process(true)
		player.rig.process_mode = Node.PROCESS_MODE_INHERIT
		_place_on_path(18)
		await _frames(3)
		autopilot = true
		Input.action_press("move_forward", 1.0)
		await _secs(2.2)
		# Transparent effects in view (they must survive the ink pass).
		var ahead := player.global_position - player.global_basis.z * 30.0
		Game.flash(ahead + Vector3.UP * 3.0, Color(1.0, 0.8, 0.4), 5.0, 1.0)
		Game.beam(ahead + player.global_basis.x * 8.0, ahead - player.global_basis.x * 8.0, Color(0.6, 1.0, 0.9, 0.8), 1.2, 1.0)
		await _frames(2)
		await _shot(tag + "_a_flight")
		autopilot = false
		_release_all()
		if not only_ab:
			# 2) close three-quarter view of the mech, hovering
			_place_on_path(30)
			player.global_position += Vector3.UP * 20.0
			player.velocity = Vector3.ZERO
			player.reset_physics_interpolation()
			await _frames(3)
			player.set_physics_process(false)
			player.rig.process_mode = Node.PROCESS_MODE_DISABLED
			await _secs(0.8)
			var f0 := -player.global_basis.z
			var r0 := player.global_basis.x
			var c := player.global_position + Vector3.UP * 0.6
			cam.global_position = c + (f0 * 0.9 + r0 * 0.8 + Vector3.UP * 0.25).normalized() * 9.0
			cam.look_at(c + f0 * -1.0, Vector3.UP)
			cam.current = true
			await _frames(3)
			await _shot(tag + "_b_mech")
		# 3) a fight: the ace and drones ahead (gameplay camera)
		cam.current = false
		player.rig.process_mode = Node.PROCESS_MODE_INHERIT
		player.set_physics_process(true)
		_place_on_path(int(float(main.arenas[0]["s0"] + 60.0) / 20.0))
		await _frames(3)
		var f := -player.global_basis.z
		var r := player.global_basis.x
		var ace := Ace.new()
		ace.position = player.global_position + f * 45.0 + r * 6.0 + Vector3.UP * 4.0
		ace.set_meta("arena", -1)
		main.add_child(ace)
		for k in 4:
			_wasp(player.global_position + f * (30.0 + k * 9.0) + r * (k * 7.0 - 12.0) + Vector3.UP * (3.0 + k * 2.0), 500.0).frozen = true
		await _frames(3)
		ace.frozen = true
		ace._face(player.global_position, 1.0, 100.0)
		player.lock_target = ace
		player.velocity = f * 40.0
		await _secs(0.7)
		await _shot(tag + "_c_fight")
		player.lock_target = null
		_clear_enemies()
		if is_instance_valid(ace):
			ace.queue_free()
		await _frames(3)
	get_tree().quit()
