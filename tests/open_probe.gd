extends "res://tests/probe.gd"
## Open field probe:
##   godot --headless --fixed-fps 60 --path . res://scenes/open_main.tscn -- --test=res://tests/open_probe.gd

func _run() -> void:
	await _frames(5)
	var lvl := main.get_node("Level")
	var st: Dictionary = lvl.get_meta("stats")
	print("  stats: ", st, "  mobs: ", lvl.get_meta("mobs"))
	check("open field built", int(st["buttes"]) >= 12 and int(st["domes"]) >= 5 and int(st["towers"]) >= 8 and int(lvl.get_meta("mobs")) >= 8,
		"buttes %d domes %d towers %d mobs %d" % [st["buttes"], st["domes"], st["towers"], lvl.get_meta("mobs")])
	var rings := 0
	var mounts := [0, 0, 0]
	for a in main.arenas:
		if a["barriers"].has("ring"):
			rings += 1
		mounts[a["id"]] = (a["mounts"] as Array).size()
	check("three ring arenas, each with turret mounts", rings == 3 and mounts.min() >= 3, "rings %d mounts %s" % [rings, str(mounts)])
	# The racing line is clear (sphere swept along every path segment).
	var space := player.get_world_3d().direct_space_state
	var sh := SphereShape3D.new()
	sh.radius = 2.5
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = Game.LAYER_WORLD
	var hits := 0
	for i in main.path.size() - 1:
		var a: Vector3 = main.path[i].global_position
		var b: Vector3 = main.path[i + 1].global_position
		q.transform = Transform3D(Basis.IDENTITY, a)
		q.motion = b - a
		if space.cast_motion(q)[0] < 1.0:
			hits += 1
	check("the racing line is clear end to end", hits == 0, "%d blocked segments of %d" % [hits, main.path.size() - 1])
	# Nothing spawns inside rock.
	var bad := 0
	var pq := PhysicsPointQueryParameters3D.new()
	pq.collision_mask = Game.LAYER_WORLD
	for g in ["spawn_enemy", "arena_spawn"]:
		for m in get_tree().get_nodes_in_group(g):
			sh.radius = 3.0
			q.transform = Transform3D(Basis.IDENTITY, (m as Node3D).global_position)
			q.motion = Vector3.ZERO
			if not space.intersect_shape(q, 1).is_empty():
				bad += 1
	check("no spawn point inside a solid", bad == 0, "%d inside" % bad)
	Game.enemies_enabled = false
	_clear_enemies()
	# Soft edge: fly straight out, get turned back, never stopped.
	var s := 600.0
	var out_p := OpenField.at(s, OpenField.HALF_W + 40.0, 80.0)
	player.place_at(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), out_p))
	player.velocity = Vector3.RIGHT * 80.0
	Input.action_press("move_right", 1.0)
	var min_spd := INF
	for i in 240:
		await get_tree().physics_frame
		min_spd = minf(min_spd, player.speed())
	Input.action_release("move_right")
	var lat := player.global_position.x - OpenField.cx(-player.global_position.z)
	check("past the edge you're turned back, not stopped", lat < OpenField.HALF_W + 80.0 and player.velocity.x < 10.0 and min_spd > 40.0,
		"lateral %.0f m, vx %.0f, slowest %.0f m/s" % [lat, player.velocity.x, min_spd])
	# Steered exit swerves around a solid it can see.
	var tower_dir := Vector3.ZERO
	var tpos := Vector3.ZERO
	for c in lvl.get_node("Dressing").get_children():
		if c is StaticBody3D and (c.get_child(0) as CollisionShape3D).shape is CylinderShape3D:
			tpos = (c as Node3D).global_position
			break
	var from := Vector3(tpos.x + 40.0, 60.0, tpos.z)
	player.place_at(Transform3D(Basis.looking_at(Vector3.LEFT, Vector3.UP), from))
	await _frames(2)
	var ex: Array = player.exit_dir((Vector3(tpos.x, 60.0, tpos.z) - from).normalized(), 90.0)
	var ok := (ex[0] as Vector3).angle_to((Vector3(tpos.x, 60.0, tpos.z) - from).normalized()) > deg_to_rad(5.0)
	check("steered exit swerves around a tower dead ahead", ok, "turned %.0f°, speed %.0f" % [rad_to_deg((ex[0] as Vector3).angle_to(Vector3.LEFT)), ex[1]])
	# Banked speed: a kill fills SURGE instead of speeding you up; holding L3 spends it.
	player.tuning.banked_speed = true
	_place_on_path(30)
	player.velocity = -player.global_basis.z * 30.0
	var w := _wasp(player.global_position - player.global_basis.z * 3.0, 200.0)
	var v0 := player.speed()
	player.register_kill(w, 0.0)
	var dv := player.speed() - v0
	check("banked: a kill banks SURGE, your speed doesn't jump", player.surge > 5.0 and dv < 1.0, "surge %.0f, speed change %.1f" % [player.surge, dv])
	player.surge = 100.0
	Input.action_press("move_forward", 1.0)
	await _secs(1.0)
	var before := player.speed()
	Input.action_press("surge")
	await _secs(0.8)
	var during := player.speed()
	Input.action_release("surge")
	Input.action_release("move_forward")
	check("banked: holding L3 burns SURGE into speed past top speed", during > player.top_speed() + 20.0 and player.surge < 60.0,
		"%.0f -> %.0f m/s (top %.0f), surge left %.0f" % [before, during, player.top_speed(), player.surge])
	player.tuning.banked_speed = false
	w.queue_free()
	# Ring arena: flying in locks it; the fence holds you.
	Game.enemies_enabled = true
	var a0: Dictionary = main.arenas[0]
	var c0: Vector3 = a0["center"]
	player.place_at(Transform3D(Basis.IDENTITY, c0 + Vector3(0, 60, 0)))
	await _frames(5)
	check("flying into a ring arena locks it", main.current == 0, "current %d" % main.current)
	player.place_at(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), c0 + Vector3(float(a0["radius"]) - 30.0, 60, 0)))
	player.velocity = Vector3.RIGHT * 100.0
	Input.action_press("move_right", 1.0)
	await _secs(1.5)
	Input.action_release("move_right")
	var d := Vector2(player.global_position.x - c0.x, player.global_position.z - c0.z).length()
	check("the ring fence holds you in", d < float(a0["radius"]), "%.0f m from centre (radius %.0f)" % [d, a0["radius"]])
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit()
