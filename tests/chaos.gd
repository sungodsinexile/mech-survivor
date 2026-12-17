extends "res://tests/probe.gd"
## Chaos run: autopilot through the canyon WITH enemies, mashing random attacks,
## gun and dodges. Looks for script errors and prints what happened.
##   godot --headless --fixed-fps 60 --path . -- --test=res://tests/chaos.gd


func _run() -> void:
	await _frames(5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var t := player.tuning
	autopilot = true
	Input.action_press("move_forward", 1.0)
	var ran := 0.0
	var acts := ["atk_strike", "atk_slash", "atk_slam", "atk_kick"]
	var peak_rank := 0
	var deaths := 0
	var was_dead := false
	while not main.finished and ran < 180.0:
		await get_tree().physics_frame
		ran += 1.0 / 60.0
		peak_rank = maxi(peak_rank, player.rank_index())
		if player.dead and not was_dead:
			deaths += 1
		was_dead = player.dead
		var near := player._nearest_enemy(player.global_position, 45.0)
		if near != null:
			player.lock_target = near
			if rng.randf() < 0.25:
				var a: String = acts[rng.randi() % 4]
				Input.action_press(a)
				await get_tree().physics_frame
				Input.action_release(a)
		else:
			player.lock_target = null
		if player.ult >= 100.0:
			Input.action_press("ultimate")
			await get_tree().physics_frame
			Input.action_release("ultimate")
		if rng.randf() < 0.01:
			Input.action_press("gun")
		elif rng.randf() < 0.02:
			Input.action_release("gun")
	_release_all()
	print("CHAOS: finished=%s in %.1fs, kills %d / %d spawned, deaths %d, peak rank %s, time at S %.1fs, AP %.0f" % [main.finished, ran, player.kills, 41, deaths, ["D","C","B","A","S"][peak_rank], player.time_at_s, player.ap])
	get_tree().quit()
