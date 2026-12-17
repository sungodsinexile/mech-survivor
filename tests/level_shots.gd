extends "res://tests/probe.gd"
## Frames of the combined level: canyon turret, arena lock, barrier, turret wave, gate.
##   godot --path . --fixed-fps 60 --resolution 1280x720 -- --test=res://tests/level_shots.gd


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/%s.png" % name)
	print("shot ", name)


func _look_at_point(p: Vector3) -> void:
	var to := p - player.rig.cam.global_position
	player.rig.yaw = atan2(-to.x, -to.z)
	player.rig.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	player.rig.idle_t = 0.0


func _run() -> void:
	await _frames(20)
	# A canyon turret lasering you.
	var tur: Node3D = null
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Turret and int(e.get_meta("arena", -1)) == -1:
			tur = e
			break
	if tur != null:
		var f: Vector3 = (tur as Turret).facing
		player.global_position = tur.global_position + f * 70.0 + Vector3.DOWN * 10.0
		player.reset_physics_interpolation()
		player.hurt_t = 99.0
		for i in 180:
			await get_tree().physics_frame
			_look_at_point(tur.global_position)
			if tur.threat > 0.5:
				break
		await _shot("l01_turret_laser")
		# Tucked under it, against the wall.
		player.global_position = tur.global_position - f * 1.0 + f * 10.0 + Vector3.DOWN * 30.0
		player.reset_physics_interpolation()
		await _frames(10)
		_look_at_point(tur.global_position)
		await _frames(5)
		await _shot("l02_turret_blindspot")
	# Into arena 1: barrier comes up.
	var a: Dictionary = main.arenas[0]
	_place_on_path(int((float(a["s0"]) - 40.0) / 20.0))
	main.best_index = main.path_index
	autopilot = true
	Input.action_press("move_forward", 1.0)
	for i in 400:
		await get_tree().physics_frame
		if a["state"] != "idle":
			break
	autopilot = false
	_release_all()
	await _secs(0.4)
	_look_at_point(a["barriers"]["exit"].global_position)
	await _frames(10)
	await _shot("l03_arena_locked")
	await _secs(1.8)
	await _shot("l04_wave1")
	var xb: Node3D = a["barriers"]["exit"]
	player.hurt_t = 99.0
	player.global_position = xb.global_position + xb.global_basis.z * 70.0 + Vector3.UP * 5.0
	player.reset_physics_interpolation()
	await _frames(5)
	_look_at_point(xb.global_position)
	await _frames(10)
	await _shot("l04b_barrier_close")
	# Skip to the turret wave.
	for w in 2:
		for e in get_tree().get_nodes_in_group("enemy"):
			if int(e.get_meta("arena", -1)) == 0:
				e._explode()
		await _secs(2.6)
	player.hurt_t = 99.0
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Turret and int(e.get_meta("arena", -1)) == 0:
			_look_at_point(e.global_position)
			break
	await _secs(1.0)
	await _shot("l05_turret_wave")
	for e in get_tree().get_nodes_in_group("enemy"):
		if int(e.get_meta("arena", -1)) == 0:
			e._explode()
	await _secs(0.3)
	_look_at_point(a["barriers"]["exit"].global_position)
	await _frames(20)
	await _shot("l06_gate_open")
	get_tree().quit()
