extends "res://tests/probe_base.gd"
## --course=custom_Dry%20Dock --shared-tuning --test=res://tests/dry_dock_bounds_probe.gd
func _run() -> void:
	await _frames(4)
	var c := race.course as AuthoredCourse
	check("Dry Dock loaded in world-boundary mode",c!=null and c.uses_world_bounds() and c.data.open_stretches.size()>0)
	if c==null or not c.uses_world_bounds():
		get_tree().quit(1)
		return
	var water := c.get_node_or_null("Environment/Water") as MeshInstance3D
	if water!=null and water.mesh is BoxMesh:
		check("reset floor matches the water surface",absf(c.data.world_reset_y-(water.global_position.y+(water.mesh as BoxMesh).size.y*0.5))<2.0)
	var space := c.get_world_3d().direct_space_state
	var open := c.data.open_stretches[0]
	var found := {}
	# Survey the authored first half (incl. the first open deck) for real geometry at least 18 m below
	# the reference guide. Do not fabricate a deck or move the level's geometry.
	for s: float in range(int(c.start_s),int(open.s1),7):
		for side: float in [-1.15,1.15,-1.5,1.5,-2.0,2.0,-0.65,0.65,0.0]:
			var i := c.idx(s)
			var p := c.data.edge(i,side)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*0.5,p+Vector3.DOWN*210.0,Game.LAYER_WORLD))
			if hit.is_empty() or hit.normal.y<0.85: continue
			if hit.position.y>p.y-19.0 or hit.position.y<c.data.world_reset_y+5.0: continue
			var clear := true
			for offset in [Vector3(2,0,0),Vector3(-2,0,0),Vector3(0,0,2),Vector3(0,0,-2)]:
				var near := space.intersect_ray(PhysicsRayQueryParameters3D.create(hit.position+offset+Vector3.UP*1.0,hit.position+offset+Vector3.DOWN*1.0,Game.LAYER_WORLD))
				if near.is_empty(): clear=false
			if clear:
				found={"s":s,"position":hit.position,"guide_y":p.y}
				break
		if not found.is_empty(): break
	check("lower driveable surface found beside/below the first half of the guide",not found.is_empty(),str(found))
	if not found.is_empty():
		c.data.world_boundaries=false
		check("old lane-relative fall rule would reset here",found.position.y<c.kill_y(found.s))
		c.data.world_boundaries=true
		race.state="run"
		player.locked=false
		player.place_at(Transform3D(Basis.looking_at(c.forward(found.s)),found.position+Vector3.UP*3.0))
		player.progress_s=found.s
		race._previous_s=found.s
		race._previous_position=player.global_position
		var falls := player.falls
		await _secs(1.2)
		check("racer stands on real lower deck without reset",player.grounded and player.falls==falls and player.global_position.distance_to(found.position)<5.0,str([player.global_position,player.falls]))
		check("water remains a true map-out",c.out_of_bounds(player.global_position,Vector3(player.global_position.x,c.data.world_reset_y-1,player.global_position.z)))
	get_tree().quit(1 if fails else 0)
