extends "res://tests/arena_probe.gd"
## Renders arena reference frames to user://shots:
##   godot --path . --fixed-fps 60 --resolution 1280x720 -- --test=res://tests/arena_shots.gd


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/%s.png" % name)
	print("shot ", name)


func _run() -> void:
	await _frames(30)
	await _shot("a01_arena")
	main.set("state", "test")
	await _clear()
	# Lancer winding up, seen from the side so the charge line shows
	_reset(Vector3(0, 50, 60), 0.0)
	await _frames(3)
	var la := _add(Lancer.new(), player.global_position + Vector3(-40, 5, -60), false) as Lancer
	la._set_state(Lancer.State.WINDUP, la.windup_time)
	la.aim_dir = (player.global_position - la.global_position).normalized()
	await _frames(35)
	await _shot("a02_lancer_windup")
	# Dodge it -> witch time
	Input.action_press("move_right", 1.0)
	for i in 120:
		await get_tree().physics_frame
		if la.state == Lancer.State.CHARGE and la.global_position.distance_to(player.global_position) < 30.0:
			await _tap("dodge")
			break
	Input.action_release("move_right")
	await _frames(25)
	await _shot("a03_witch_time")
	await _clear()
	# Shield from the front, soft target
	_reset(Vector3(0, 50, 60), 0.0)
	await _frames(3)
	var sh := _add(ShieldBearer.new(), player.global_position + Vector3(0, 0, -22), false) as ShieldBearer
	sh.facing = Vector3(0, 0, 1)
	var w1 := _add(Wasp.new(), player.global_position + Vector3(25, 8, -40), false)
	var w2 := _add(Wasp.new(), player.global_position + Vector3(-140, 10, 30), false)
	await _frames(40)
	await _shot("a04_shield_softlock")
	await _clear()
	# A real wave, mashing
	_reset(Vector3(0, 50, 60), 0.0)
	main.set("state", "intro")
	main.set("state_t", 0.1)
	main.set("wave", 2)
	await _frames(30)
	Input.action_press("move_forward", 1.0)
	for i in 300:
		await get_tree().physics_frame
		var tgt := player.soft_target
		if tgt != null:
			var to: Vector3 = tgt.aim_center() - player.rig.cam.global_position
			player.rig.yaw = atan2(-to.x, -to.z)
			player.rig.pitch = atan2(to.y, Vector2(to.x, to.z).length())
			if tgt.aim_center().distance_to(player.global_position) < 40.0 and i % 3 == 0:
				await _tap(["atk_strike", "atk_slash", "atk_kick"][i % 3])
		if i == 200:
			await _shot("a05_wave_fight")
	_release_all()
	main.call("_finish", true)
	await _frames(10)
	await _shot("a06_results")
	get_tree().quit()
