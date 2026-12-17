extends "res://tests/probe.gd"
## Renders reference frames to user://shots:
##   godot --path . --fixed-fps 60 --resolution 1280x720 -- --shots


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/%s.png" % name)
	print("shot ", name)


func _run() -> void:
	await _frames(20)
	await _shot("c01_start")
	# Boost down the canyon
	autopilot = true
	Input.action_press("move_forward", 1.0)
	await _secs(3.0)
	await _shot("c02_canyon_boost")
	await _secs(6.0)
	await _shot("c03_canyon_fast")
	# Into the first node with enemies: lock and mash
	_place_on_path(42)
	await _frames(5)
	Input.action_press("move_forward", 1.0)
	var hit_shot := false
	for i in 600:
		await get_tree().physics_frame
		var near := player._nearest_enemy(player.global_position, 40.0)
		if near != null:
			player.lock_target = near
			Input.action_press("atk_slash" if i % 2 == 0 else "atk_strike")
			await get_tree().physics_frame
			Input.action_release("atk_slash")
			Input.action_release("atk_strike")
			if not hit_shot and player.combat.combo_n >= 2:
				hit_shot = true
				await _frames(2)
				await _shot("c04_mash")
		if hit_shot and i > 200:
			break
	_release_all()
	await _frames(5)
	await _shot("c05_node")
	# Drift
	_clear_enemies()
	_place_on_path(70)
	await _frames(5)
	await _fly_ahead(1.5)
	autopilot = false
	Input.action_release("move_forward")
	Input.action_press("move_left", 1.0)
	Input.action_press("dodge")
	await _secs(0.35)
	await _shot("c06_drift")
	_release_all()
	await _secs(0.5)
	# Branch: the mesa split
	_place_on_path(84)
	await _frames(5)
	autopilot = true
	await _fly_ahead(1.0)
	await _shot("c07_branch")
	_release_all()
	autopilot = false
	get_tree().quit()
