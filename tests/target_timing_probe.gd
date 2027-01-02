extends "res://tests/probe_base.gd"
## Real Dry Dock traffic, scripted pilots. Extend to the jump in memory only.
const DT := 1.0/60.0

func _run() -> void:
	await _frames(4)
	race.set_physics_process(false)
	player.set_physics_process(false)
	var c := race.course as AuthoredCourse
	var d = race.director
	var seq = d.rams
	var span := c.data.pursuits[0]
	var cfg: RaceMoment = d.DEFAULT.duplicate()
	cfg.hits_to_disable = 30 # observe all attempts
	cfg.swipe_chance = 0.0
	c.data.pursuit_moments[span.x] = cfg
	c.data.ram_stations.clear()
	race.state = "run"
	for pace in [140.0,166.67,110.0]:
		if pace != 140.0:
			span.y = maxf(span.y,c.data.distances[c.data.sample_at_point(c.data.source_names.find("RoadPoint84"))])
			c.data.pursuits[0] = span
		d.previous_station = INF
		d.damage.clear()
		d.beaten.clear()
		var s := span.x+3
		player.place_at(c.respawn_xform(s))
		player.locked = false
		var lane := 0.0
		var attempts := 0
		var volleys := 0
		var quiet := true
		var warned := true
		var last_count := 0
		var most_in_gap := 0
		while s < span.y:
			if seq.phase == seq.Phase.LOCK or seq.phase == seq.Phase.CHARGE:
				lane = move_toward(lane,10,35*DT)
			elif seq.phase == seq.Phase.TRACK or seq.phase == seq.Phase.RETURN:
				lane = move_toward(lane,0,40*DT)
			player.progress_s = s
			player.global_position = c.center(s)+c.lateral_dir(s)*lane+Vector3.UP
			player.velocity = c.forward(s)*pace
			player.grounded = true
			player.armor_charge = player.tuning.armor_max
			var before: int = seq.phase
			d.tick(race,DT)
			var w = d.weapons
			if w == null: break
			volleys = w.volleys
			if seq.phase == seq.Phase.TRACK and before != seq.phase:
				most_in_gap = maxi(most_in_gap,volleys-last_count)
				last_count = volleys
				attempts += 1
				warned = warned and seq.tracking >= cfg.tracking_seconds-2.1*DT
			if seq.phase != seq.Phase.FLANK:
				quiet = quiet and not w.salvo and not w.gun.playing
			s += pace*DT
		print("speed, targets, rams, skipped, volleys, counters ",[pace,seq.beats.size(),attempts,seq.skipped,volleys,seq.hits])
		check("uses actual cars",seq.from_targets and attempts>=2)
		check("full warnings and silent approach",warned and quiet)
		check("each car used or skipped once",attempts+seq.skipped==seq.beats.size())
		if pace != 140.0: check("dense traffic skips unsafe opportunities",seq.skipped>0)
		if pace == 110.0: check("repeats weapons across long gap",most_in_gap>1,str(most_in_gap))
		player.progress_s = span.y+1
		d.tick(race,DT)
	c.data.ram_stations.assign([span.x+900.0])
	seq.begin(race,span,cfg)
	check("explicit timing wins",not seq.from_targets and seq.beats.size()==1)
	seq.clear(race)
	await _frames(100)
	print("TARGET TIMING: %d failures" % fails)
	get_tree().quit(fails)
