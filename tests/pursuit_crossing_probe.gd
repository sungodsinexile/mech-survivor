extends "res://tests/probe_base.gd"
## Run with --course=custom_Dry%20Dock --test=res://tests/pursuit_crossing_probe.gd
## Add --pack --racers=3 to exercise the short skip path with rivals.
func _run() -> void:
	await _frames(4)
	var c := race.course as AuthoredCourse
	check("authored chase",c!=null and not c.data.pursuits.is_empty())
	if fails:
		get_tree().quit(1)
		return
	var span := c.data.pursuits[0]
	race.count_t = 0.01
	await _frames(2)
	player.place_at(c.respawn_xform(span.x-7.0),95.0,false)
	race._previous_position = player.global_position
	race._previous_s = player.progress_s
	var d = race.director
	for step in 50:
		await _frames(1)
		if d.intro.playing: break
	check("crossing at speed starts cutaway",d.intro.playing,str([span,player.progress_s,player.grounded]))
	if not d.intro.playing:
		get_tree().quit(1)
		return
	var frozen := race.run_t
	var gate := race.next_cp
	var fuel := player.fuel
	var before := player.global_position
	check("brakes without resetting",not player.is_physics_processing() and player.velocity.is_zero_approx() and not race.hud.visible)
	if race.pack:
		var other: RacerMech = race.pack.rivals[0]
		var position_before := other.global_position
		await _frames(10)
		check("pack paused",not other.is_physics_processing() and other.global_position == position_before)
		var event := InputEventAction.new()
		event.action = "restart"
		event.pressed = true
		race._unhandled_input(event)
		await _frames(1)
		check("skip hands control back",not d.intro.playing and other.is_physics_processing())
	else:
		await _frames(105)
		check("enemy in reveal shot",d.intro.camera.is_position_in_frustum(d.actor.global_position + Vector3.UP*5.5))
		await _frames(155)
		check("speaker in warning shot",d.intro.camera.is_position_in_frustum(d.intro.rider.global_position + Vector3.UP*2))
		check("time, resources, gate and location frozen",race.run_t==frozen and player.fuel==fuel and race.next_cp==gate and player.global_position==before)
		for step in 80:
			await _frames(1)
			if not d.intro.playing: break
	check("RUN and controls on same tick",d.intro.caption.text=="RUN!" and player.is_physics_processing() and player.rig.cam.is_current() and race.hud.visible)
	check("race clock resumes",race.run_t>frozen and race.run_t-frozen<0.04)
	await _frames(65)
	check("dialogue removed",d.intro.overlay==null and d.intro.rider==null)
	check("pursuer visible after release",player.rig.cam.is_position_in_frustum(d.actor.global_position+Vector3.UP*5.0))
	print("CROSSING: %d failures" % fails)
	get_tree().quit(fails)
