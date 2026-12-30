extends "res://tests/probe_base.gd"
## Track speed markers: on the road, off the racing surface, clear of holes and scenery, repeatable.
##   godot --headless --fixed-fps 60 --path . -- --course=descent --test=res://tests/speed_refs_probe.gd
## Run it on any course. Shipyard is --course=custom_Shipyard%20%281st%20level%29


var refs: SpeedRefs


func _built() -> void:
	await _frames(1)
	for i in 600:
		if refs.ready_to_race:
			return
		await _frames(1)


func _down(at: Vector3, up: float, down: float) -> Dictionary:
	return player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * up, at + Vector3.DOWN * down, Game.LAYER_WORLD))


func _run() -> void:
	refs = race.get_node("SpeedRefs")
	var ticks := 0
	while not refs.ready_to_race and ticks < 600:
		await _frames(1)
		ticks += 1
	check("ready before the countdown ends", refs.ready_to_race and ticks < 170, "%d ticks, %.0f ms of work" % [ticks, refs.stats["usec"] / 1000.0])
	var c := race.course
	if c is FreeformCourse:
		check("freeform worlds are left alone", refs.get_child_count() == 0)
		get_tree().quit(fails)
		return
	# A road with a surface of its own draws its joints and dashes itself.
	var plain := not race.course is AuthoredCourse or (race.course as AuthoredCourse).data.surfaces.has(null)
	check("every kind is there", not plain or refs.stats["joints"] > 50 and refs.stats["dashes"] > 50 and refs.stats["posts"] > 20, "%s" % refs.stats)
	check("nothing solid", refs.find_children("*", "CollisionObject3D", true, false).is_empty() and refs.find_children("*", "CollisionShape3D", true, false).is_empty())

	var adrift := 0
	var worst := 0.0
	for p in refs.mark_points:
		var hit := _down(p, 1.0, 1.0)
		var off: float = absf((hit["position"] as Vector3).y - p.y) if not hit.is_empty() else 9.0
		worst = maxf(worst, off)
		adrift += int(off > 0.15)
	check("flat marks lie on the road", adrift == 0, "%d of %d adrift, worst %.3f m" % [adrift, refs.mark_points.size(), worst])

	var inside := 0
	for k in refs.post_feet.size():
		var s := refs.post_s[k]
		inside += int(absf((refs.post_feet[k] - c.pos[refs._i(s)]).dot(c.right[refs._i(s)])) < c.width[refs._i(s)] * 0.5 - 0.6)
	check("no post stands on the road", inside == 0, "%d of %d" % [inside, refs.post_feet.size()])
	var over_hole := 0
	for s in refs.mark_s + refs.post_s:
		for near: float in [-5.0, 0.0, 5.0]:
			over_hole += int(c.in_gap(s + near))
	check("nothing at or next to a gap", over_hole == 0 and refs.mark_s.size() == refs.mark_points.size(), "%d" % over_hole)

	var first := refs.digest
	var fx := Game.fx_settings
	fx.set_number("refs_post_gap", 60.0)
	await _built()
	check("changing a spacing rebuilds", refs.digest != first and refs.stats["posts"] > 0)
	fx.set_number("refs_post_gap", 36.0)
	await _built()
	check("the same settings give exactly the same marks", refs.digest == first)
	fx.set_number("refs_seams", 0.4)
	await _frames(20)
	check("changing a strength does not rebuild", refs.ready_to_race and refs.digest == first)
	fx.set_number("refs_posts", 0.0)
	await _built()
	check("zero size removes the posts", refs.stats["posts"] == 0)
	fx.reset_defaults()
	await _built()
	fx.set_on("refs", false)
	await _frames(2)
	check("the switch hides everything", not refs.visible)
	fx.set_on("refs", true)

	# Draw cost: chunks in range of the camera, one mesh each.
	var most := 0
	var tris := 0
	for k in 40:
		var at := c.center(c.length * k / 40.0)
		var near := 0
		var t := 0
		for mi: MeshInstance3D in refs.get_children():
			if (mi.global_transform * mi.get_aabb().get_center()).distance_to(at) < mi.visibility_range_end:
				near += 1
				for f in mi.mesh.get_surface_count():
					t += mi.mesh.surface_get_array_len(f) / 3
		most = maxi(most, near)
		tris = maxi(tris, t)
	check("a handful of meshes in range at once", most <= 24, "%d meshes, %d draw calls, %d triangles at most, before the view cull" % [most, most * 2, tris])
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit(fails)
