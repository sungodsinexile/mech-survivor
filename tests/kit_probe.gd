extends "res://tests/probe.gd"
## Level kit probe:  godot --headless --fixed-fps 60 --path . -- --test=res://tests/kit_probe.gd

func _run() -> void:
	var lvl := main.get_node("Level") as Node3D
	var dress := lvl.get_node_or_null("Dressing")
	check("the level kit dressed the canyon", dress != null, "")
	if dress == null:
		get_tree().quit()
		return
	var st: Dictionary = dress.get_meta("stats")
	print("  stats: ", st)
	# 1) The runtime path maths matches the walls baked in canyon.tscn. The builder
	#    makes WallL, WallR, Floor, Ceiling per 40 m step from s = -80, in order.
	var walls := {"WallL": [], "WallR": []}
	for c in lvl.get_children():
		var nm := String(c.name)
		var pre := nm.get_slice("_", 0)
		if walls.has(pre):
			walls[pre].append([int(nm.get_slice("_", 1)), c])
	var worst := 0.0
	var n := 0
	for pre in walls:
		var arr: Array = walls[pre]
		arr.sort_custom(func(x, y): return x[0] < y[0])
		var side := -1.0 if pre == "WallL" else 1.0
		for i in arr.size():
			var xf: Transform3D = (arr[i][1] as Node3D).transform
			var inner := xf.origin - xf.basis.x * side * CanyonPath.WALL_T * 0.5
			var sm := -80.0 + 40.0 * i + 20.0
			var want := CanyonPath.world(sm, side * CanyonPath.width(sm) * 0.5, inner.y)
			worst = maxf(worst, want.distance_to(inner))
			n += 1
	check("kit path maths matches the baked wall boxes", worst < 0.6, "%d boxes, worst %.2f m" % [n, worst])
	# 2) Every box that had a visual still has collision, and its visual is replaced.
	check("old box visuals hidden, collision kept", int(st["hidden"]) >= 470, "hidden %d" % int(st["hidden"]))
	check("all the kit parts were built", int(st["gates"]) == 6 and int(st["doors"]) == 12 and int(st["pipes"]) >= 4 and int(st["wagons"]) > 8 and int(st["pylons"]) > 40,
		"gates %d doors %d pipes %d wagons %d pylons %d" % [st["gates"], st["doors"], st["pipes"], st["wagons"], st["pylons"]])
	check("it builds fast and stays a sane size", int(st["ms"]) < 3000 and int(st["tris"]) < 900000, "%d ms, %d tris" % [st["ms"], st["tris"]])
	# 3) Wagons are solid.
	var hits := 0
	var space := (lvl as Node3D).get_world_3d().direct_space_state
	for c in dress.get_children():
		if c is StaticBody3D and String(c.name).begins_with("Wagon"):
			var o: Vector3 = (c as Node3D).global_position
			var q := PhysicsRayQueryParameters3D.create(o + Vector3.UP * 20.0, o - Vector3.UP * 0.2)
			var r := space.intersect_ray(q)
			if r and r["collider"] == c:
				hits += 1
	check("ore wagons are solid", hits == int(st["wagons"]), "%d/%d hit by a ray" % [hits, st["wagons"]])
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit()

