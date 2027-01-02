extends "res://tests/probe_base.gd"
## Dry Dock, scripted trajectories on the real road at 504 km/h.
const DT := 1.0/60.0
func _run() -> void:
	await _frames(4)
	race.set_physics_process(false)
	player.set_physics_process(false)
	var c := race.course as AuthoredCourse
	var span := c.data.pursuits[0]
	var d = race.director
	var isolated: RaceMoment = d.DEFAULT.duplicate()
	isolated.weapons_enabled = false
	isolated.boss_name = "Test Pursuer"
	isolated.use_ram_targets = false
	isolated.swipe_chance = 0.0
	# This fixture tags its own boxes. Authored cars are exercised in target_timing_probe.
	for car in get_tree().get_nodes_in_group("ram_target"):
		if c.is_ancestor_of(car): car.remove_from_group("ram_target")
	c.data.pursuit_moments[span.x] = isolated
	var attack = d.rams
	var speed := 600.0/3.6 if "--fast" in OS.get_cmdline_user_args() else 140.0
	var boxes: Array[MeshInstance3D] = []
	for fraction in d.DEFAULT.charge_beats:
		var station := lerpf(span.x,span.y,fraction)+52.0
		var target := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(2,3,6)
		target.mesh = box
		c.add_child(target)
		target.global_position = c.center(station)+Vector3.UP
		boxes.append(target)
	for mode in ["hold","dodge","counter"]:
		race.state = "run"
		d.damage.clear()
		d.beaten.clear()
		var s := span.x + 3.0
		player.place_at(c.respawn_xform(s))
		player.locked = false
		var lives := player.deaths
		var lane := 0.0
		var commits := 0
		var lost := false
		var bar_checked := false
		if mode == "counter":
			for target in boxes: target.add_to_group("ram_target")
		for step in ceili((span.y-span.x)/(speed*DT))+1:
			if attack.phase == attack.Phase.LOCK or attack.phase == attack.Phase.CHARGE:
				if mode != "hold": lane = move_toward(lane,8,24*DT)
			elif attack.phase != attack.Phase.TRACK: lane = move_toward(lane,0,24*DT)
			player.progress_s = s
			player.global_position = c.center(s)+c.lateral_dir(s)*lane+Vector3.UP
			player.velocity = c.forward(s)*speed
			player.grounded = true
			var before: int = attack.phase
			var old_hits: int = attack.hits
			d.tick(race,DT)
			race.hud._update_boss(DT)
			if not bar_checked and not d.intro.playing:
				bar_checked = true
				check("boss starts full with authored name",race.hud.boss_segments==2 and race.hud.boss.value==1 and race.hud.boss_title=="TEST PURSUER")
			if attack.hits > old_hits:
				check("one HP segment per counter",race.hud.boss.value==1.0-attack.hits*0.5 and race.hud.boss.trail>race.hud.boss.value)
			if attack.phase == attack.Phase.LOCK and before != attack.phase: commits += 1
			if player.race_recovering:
				lost = true
				d.tick(race,DT)
				player.end_race_recovery()
				race._respawn_destroyed_player()
				d.tick(race,DT)
				check("retry near entry without replay",absf(player.progress_s-span.x)<8 and not d.intro.playing and player.is_alive() and attack.hits==0)
				break
			s += speed*DT
			if s>span.y: break
		check("played chase after reveal",bar_checked)
		if mode == "hold": check("third ram destroys frame",lost and player.deaths==lives+1 and commits==3,str(commits))
		if mode == "dodge": check("four clean dodges ignore unmarked cars",commits==4 and not lost and attack.hits==0 and player.armor_charge==player.tuning.armor_max,str(commits))
		if mode == "counter": check("two counters disable attacker",attack.hits==2 and attack.phase==attack.Phase.DOWN and not d.actor.visible and not lost,str([commits,attack.hits]))
		if mode == "counter": check("bar retired after defeat",race.hud.boss_segments==0)
		player.progress_s = span.y + 2
		d.tick(race,DT)
		race.hud._update_boss(DT)
		check("escape clears HP",race.hud.boss_segments==0)
		check("escape restores armor regen and camera",not player.pursuit_armor_lock and player.rig.pursuit_pull==0)
	var layout := TrackLayout.new()
	layout.geometry_version = 2
	layout.closed_circuit = false
	for i in 5:
		var point := TrackPoint.new()
		layout.add_child(point)
		point.position = Vector3(0,0,-200*i)
		point.race_cue = [0,1,3,2,0][i]
	var geometry := TrackGeometry.new()
	geometry.compile(layout)
	check("authored ram compiles inside pursuit",geometry.pursuits.size()==1 and geometry.ram_stations.size()==1)
	c.data.ram_stations.assign([span.x+600.0])
	attack.begin(race,span,d.DEFAULT)
	check("authored cues replace defaults",attack.beats.size()==1 and attack.beats[0]==span.x+600.0)
	attack.clear(race)
	layout.free()
	await _frames(90) # Let one-shot audio and queued presentation nodes retire.
	print("RAM: %d failures" % fails)
	get_tree().quit(fails)
