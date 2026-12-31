extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 -- --course=custom_Dry%20Dock --pack --racers=3 --test=res://tests/pursuit_probe.gd
func _run() -> void:
	await _frames(4)
	race.set_physics_process(false)
	player.set_physics_process(false)
	player.locked = false
	var layout := TrackLayout.new()
	layout.geometry_version = 2
	layout.closed_circuit = false
	for i in 4:
		var point := TrackPoint.new()
		point.position = Vector3(0,0,-200*i)
		point.segment_mode = TrackPoint.SHAPE_STRAIGHT
		point.race_cue = 1 if i == 1 else (2 if i == 3 else 0)
		layout.add_child(point)
	var geometry := TrackGeometry.new()
	geometry.compile(layout)
	check("paired point cues compile",geometry.pursuits.size()==1 and geometry.pursuits[0].x == geometry.distances[geometry.sample_at_point(1)] and geometry.pursuits[0].y == geometry.length,str(geometry.pursuits))
	layout.get_child(3).race_cue = 0
	var partial := TrackGeometry.new()
	partial.compile(layout)
	check("unfinished pair warns and stays inert",partial.pursuits.is_empty() and not partial.warnings.is_empty())
	layout.free()
	var course := race.course as AuthoredCourse
	course.data.pursuits.assign([Vector2(200,600)])
	race.state = "run"
	var director = race.director
	player.progress_s = 190
	director.tick(race,5.0)
	check("waiting cannot trigger pursuit",director.actor == null)
	player.progress_s = 250
	player.velocity = Vector3.ZERO
	director.tick(race,1.5)
	var actor: Node3D = director.actor
	check("reveal and pullback",actor.visible and player.rig.pursuit_pull > 0.9)
	check("interloper outside race and combat",not actor.is_in_group("race_mech") and actor.find_children("*","CollisionObject3D",true,false).is_empty())
	var close: float = actor.global_position.distance_to(player.global_position)
	player.velocity = course.forward(250)*player.tuning.top_speed*1.5
	director.tick(race,4.0)
	check("speed opens a gap and chase camera returns",actor.global_position.distance_to(player.global_position)>close+4.0 and is_zero_approx(player.rig.pursuit_pull))
	var rival: RacerMech = race.pack.rivals[0]
	rival.progress_s = 210
	player.progress_s = 410
	director.tick(race,0.1)
	check("regroup on the same straight",rival.pursuit_catchup)
	player.progress_s = 600
	director.tick(race,0.1)
	check("exit clears encounter",not actor.visible and director.active == -1 and not rival.pursuit_catchup)
	player.progress_s = 300
	director.tick(race,1.0)
	check("retry reuses actor",director.actor == actor and actor.visible)
	race.state = "finished"
	director.tick(race,0.1)
	check("finish restores camera",not actor.visible and player.rig.pursuit_pull == 0)
	var obs = player.obstruction
	player.throttle_in = 0.0
	check("parked player left alone",not obs.trapped(player,4.0))
	player.throttle_in = 1.0
	check("brief stop allowed",not obs.trapped(player,1.0))
	player.global_position += Vector3.RIGHT*6
	check("real motion clears timer",not obs.trapped(player,1.0))
	player.global_position += Vector3.LEFT*0.2
	check("jitter cannot defeat recovery",obs.trapped(player,1.0))
	var incoming := Vector3(50,0,-80)
	player.jump_held = true
	course.data.wall_brace = false
	check("brace off by default",not player._try_brace(incoming,Vector3.LEFT))
	course.data.wall_brace = true
	check("held brace rebounds",player._try_brace(incoming,Vector3.LEFT) and player.velocity.x < 0 and player.velocity.y > 0)
	var held := player.speed()
	check("cooldown prevents repeated kicks",not player._try_brace(incoming,Vector3.LEFT))
	player.brace_cooldown = 0.0
	player.brace_window = 0.1
	check("timed kick preserves more speed",player._try_brace(incoming,Vector3.LEFT) and player.speed()>held)
	print("PURSUIT: %d failures" % fails)
	get_tree().quit(fails)
