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
	var original_sun := course.get_node("BoraSun") as DirectionalLight3D
	var original_basis := original_sun.basis
	var custom: RaceMoment = director.DEFAULT.duplicate()
	custom.hits_to_disable = 3
	course.data.pursuit_moments[200.0] = custom
	player.progress_s = 190
	director.tick(race,5.0)
	check("waiting cannot trigger pursuit",director.actor == null)
	player.place_at(course.respawn_xform(250))
	player.progress_s = 250
	player.grounded = true
	player.velocity = Vector3.ZERO
	director.tick(race,1.5)
	var actor: Node3D = director.actor
	race.hud._update_boss(0.1)
	check("no health bar over reveal",race.hud.boss_segments==0)
	check("horizon reveal",actor.visible and director.intro.playing and director.intro.camera.is_current())
	check("parked in shadow",director.rig.model.pose=="parked" and director.rig.model.shade>0.5 and director.intro.rider==null)
	for i in 105: director.tick(race,1.0/30.0)
	check("rears up with its name",director.rig.model.pose=="rearing" and director.intro.card.visible and director.weapons.salvo)
	for i in 70: director.tick(race,1.0/30.0)
	check("camera swings back before control",director.intro.playing and director.intro.shot=="Orbit")
	check("reveal hurts nobody",player.armor_charge==player.tuning.armor_max)
	while director.intro.playing: director.tick(race,1.0/30.0)
	check("unlit Moment leaves the sun alone",original_sun.basis.is_equal_approx(original_basis))
	check("nothing left over from the reveal",not director.weapons.salvo and director.rig.model.shade==0.0)
	race.hud._update_boss(0.1)
	check("boss bar appears on release",race.hud.boss_segments==director.settings.hits_to_disable and race.hud.boss.value==1.0)
	check("RUN restores chase immediately",not director.intro.playing and player.rig.cam.is_current() and director.intro.caption.text=="RUN!" and is_equal_approx(player.rig.pursuit_pull,Game.camera_settings.number("motion_amount")))
	director.rams.hits = 1
	await _frames(2)
	check("one of three counters removes a third",race.hud.boss_segments==3 and is_equal_approx(race.hud.boss.value,2.0/3.0))
	custom.hits_to_disable = 5
	race.hud._update_boss(0.1)
	check("five-hit tuning leaves 80 percent after one counter",race.hud.boss_segments==5 and is_equal_approx(race.hud.boss.value,0.8))
	director.rams.hits = 0
	director.tick(race,1.5)
	check("interloper outside race and combat",not actor.is_in_group("race_mech") and actor.find_children("*","CollisionObject3D",true,false).is_empty())
	var close: float = actor.global_position.distance_to(player.global_position)
	player.velocity = course.forward(250)*player.tuning.top_speed*1.5
	director.tick(race,4.0)
	check("speed opens a gap with sustained framing",actor.global_position.distance_to(player.global_position)>close+4.0 and is_equal_approx(player.rig.pursuit_pull,Game.camera_settings.number("motion_amount")))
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
	check("retry reuses actor",director.actor == actor and actor.visible and not director.intro.playing)
	race.state = "finished"
	director.tick(race,0.1)
	check("finish restores camera",not actor.visible and player.rig.pursuit_pull == 0)
	race.state = "run"
	var seek = preload("res://scripts/race/pursuit_director.gd").new()
	seek.tick(race,0.1)
	check("starting inside the interval leaves control alone",seek.active==0 and not seek.intro.playing and player.rig.cam.is_current())
	race.state = "finished"
	seek.tick(race,0.1)
	var obs = player.obstruction
	player.throttle_in = 0.0
	check("parked player left alone",not obs.trapped(player,4.0))
	player.throttle_in = 1.0
	check("brief stop allowed",not obs.trapped(player,1.0))
	player.global_position += Vector3.RIGHT*6
	check("real motion clears timer",not obs.trapped(player,1.0))
	player.global_position += Vector3.LEFT*0.2
	check("jitter cannot defeat recovery",obs.trapped(player,1.0))
	var forward := course.forward(player.progress_s).slide(Vector3.UP).normalized()
	var right := forward.cross(Vector3.UP)
	player.heading = forward
	var incoming := right*50 + forward*80
	player.jump_held = true
	course.data.wall_brace = false
	check("brace off by default",not player._try_brace(incoming,-right))
	course.data.wall_brace = true
	check("held brace rebounds",player._try_brace(incoming,-right) and player.velocity.dot(right) < 0 and player.velocity.y > 0)
	var held := player.speed()
	check("cooldown prevents repeated kicks",not player._try_brace(incoming,-right))
	player.brace_cooldown = 0.0
	player.brace_window = 0.1
	check("timed kick preserves more speed",player._try_brace(incoming,-right) and player.speed()>held)
	for side: float in [-1.0,1.0]:
		player.heading = forward
		player.brace_cooldown = 0.0
		var wall := (-forward + right*side*0.5).normalized()
		var braced := player._try_brace(-wall*90,wall)
		var flat := player.velocity.slide(Vector3.UP)
		check("angled hit releases forward and clear",braced and flat.dot(wall)>0 and flat.dot(right)*side>0 and flat.normalized().dot(forward)>=cos(deg_to_rad(75.0))-0.0001)
		player.heading = forward
		var natural := forward*70 + right*side*25
		check("keep creative side kicks",player._brace_release(natural,right*side).is_equal_approx(natural))
		player.heading = (forward+right*side*2).normalized()
		var before := player.heading
		var drift := player._brace_release(forward*5-right*side*70,-right*side)
		check("no reversal while drifting",before.dot(player.heading)>=-0.0001 and drift.dot(forward)>0)
	player.brace_cooldown = 0.0
	player.heading = forward
	check("square impact pops up facing downtrack",player._try_brace(forward*95,-forward) and player.heading.is_equal_approx(forward) and player.velocity.y>0 and player.velocity.slide(Vector3.UP).is_zero_approx())
	await _frames(90) # Let one-shot audio and queued presentation nodes retire.
	print("PURSUIT: %d failures" % fails)
	get_tree().quit(fails)
