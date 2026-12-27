extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 --path . -- --course=freeform_freeform_yard --test=res://tests/freeform_world_probe.gd

class Cruise:
	func drive(_m: RacerMech) -> Dictionary: return {"throttle":1.0}

func _run() -> void:
	await _frames(5)
	check("freeform layout loads and appears in catalog",race.course is FreeformCourse and FreeformCatalog.ids().has(Game.course_id))
	if not race.course is FreeformCourse:
		get_tree().quit(1)
		return
	var c := race.course as FreeformCourse
	check("world and layout independently instantiated",c.world_root.scene_file_path=="res://worlds/freeform_yard.tscn" and c.layout.world!=null)
	check("solo does not secretly launch legacy AI",race.pack==null and race.pack_grid.is_empty())
	check("world source has a distinct revision",not c.revision.is_empty())
	check("explicit grid slots exist for AI handoff",c.grid_transforms.size()==5 and c.grid_transforms[0].is_equal_approx(c.start_transform))
	var terrain := c.world_root.get_node("Terrain") as FreeformTerrain
	var space := terrain.get_world_3d().direct_space_state
	for point in [Vector2(0,0),Vector2(0,350),Vector2(-85,-130),Vector2(75,-310),Vector2(75,-350)]:
		var world := terrain.to_global(Vector3(point.x,0,point.y))
		var q := PhysicsRayQueryParameters3D.create(world+Vector3.UP*100,world-Vector3.UP*100,1)
		var hit := space.intersect_ray(q)
		check("actual terrain collision at "+str(point),not hit.is_empty() and absf(hit.position.y-terrain.height_at(point))<0.6,str(hit))
	check("hill and terrace alter terrain",terrain.height_at(Vector2(0,350))>10 and terrain.height_at(Vector2(-85,-130))>11)
	check("slope changes elevation",absf(terrain.height_at(Vector2(75,-350))-terrain.height_at(Vector2(75,-270)))>3)
	check("lower terrain is legal inside bounds",not c.off_course(Vector3(70,-20,-1000),c.nearest_s(Vector3(70,-20,-1000))))
	check("outside world bounds is illegal",c.off_course(Vector3(800,0,-400),400))
	var g := c.gates[0]
	var a := g.global_position + Vector3(100,5,10)
	var b := g.global_position + Vector3(100,5,-10)
	check("off-guide but in-gate forward pass valid",c.crossed_gate_volume(0,a,b))
	check("wrong direction rejected",not c.crossed_gate_volume(0,b,a))
	check("outside width rejected",not c.crossed_gate_volume(0,a+Vector3(300,0,0),b+Vector3(300,0,0)))
	check("wrong height rejected",not c.crossed_gate_volume(0,a+Vector3(0,-20,0),b+Vector3(0,-20,0)))
	check("gate order and nonwrapped progress",c.checkpoints.size()==2 and c.checkpoints[0]<c.checkpoints[1] and c.checkpoints[1]<c.finish_s and c.delta_s(1000,20)<0)
	race.state="run"
	player.locked=false
	player.bot=Cruise.new()
	if "--freeform-drive" in OS.get_cmdline_user_args():
		for i in 2400:
			if race.state=="arrived" or race.state=="finished": break
			await _frames(1)
		check("full throttle-only A-to-B run reaches finish",race.state=="arrived" or race.state=="finished",str([race.state,race.next_cp,player.progress_s,player.falls]))
		check("complete run keeps player on world",player.falls==0)
		get_tree().quit(1 if fails else 0)
		return
	await _frames(180)
	check("real player movement on freeform terrain",player.progress_s>35.0 and player.falls==0,str([player.progress_s,player.falls,player.global_position]))
	# Exercise ordered race logic using known swept crossings. This is not a
	# simulated full-course run: it isolates gate validation and resets.
	race.next_cp=0
	race._previous_position=c.gates[2].global_position+Vector3(0,5,5)
	player.global_position=c.gates[2].global_position+Vector3(0,5,-5)
	race._checkpoints()
	check("skipping to finish earns no progress",race.next_cp==0 and race.state=="run")
	for i in 2:
		var gate := c.gates[i]
		race._previous_position=gate.global_position+Vector3(0,5,5)
		player.global_position=gate.global_position+Vector3(0,5,-5)
		race._checkpoints()
		check("checkpoint accepted "+str(i),race.next_cp==i+1)
	race._on_fell()
	check("reset uses authored transform",player.global_position.distance_to(c.resets[1].origin)<0.1,str(player.global_position))
	var final := c.gates[2]
	race._previous_position=final.global_position+Vector3(0,5,5)
	player.global_position=final.global_position+Vector3(0,5,-5)
	race._checkpoints()
	check("ordered finish completes solo race",race.state=="arrived" or race.state=="finished")
	get_tree().quit(1 if fails else 0)
