extends "res://tests/probe_base.gd"
## Dry Dock. Hold speed through a volley, then repeat while moving into a safe lane.
const DT := 1.0/60.0
func _run() -> void:
	await _frames(4)
	race.set_physics_process(false)
	player.set_physics_process(false)
	var c := race.course as AuthoredCourse
	var span := c.data.pursuits[0]
	if "--long" in OS.get_cmdline_user_args():
		var end := c.data.sample_at_point(c.data.source_names.find("RoadPoint84"))
		span.y = c.data.distances[end]
		c.data.pursuits[0] = span
	for sound in ["interloper_missiles","interloper_track","interloper_dodge"]:
		check(sound+" audible on board",Sfx.has_sound(sound) and Sfx.ev(sound).bus==&"Cockpit")
	var d = race.director
	var attack = d.rams
	var speed := 600.0/3.6 if "--fast" in OS.get_cmdline_user_args() else 140.0
	var three := "--three" in OS.get_cmdline_user_args()
	var preset: RaceMoment = load("res://cinematics/three_waves.tres").duplicate() if three else d.DEFAULT.duplicate()
	var pattern: AssaultPattern = preset.assault if preset.assault else load("res://cinematics/standard_assault.tres")
	preset.use_ram_targets = false
	preset.swipe_chance = 0.0
	c.data.pursuit_moments[span.x] = preset
	race.state = "run"
	for mode in ["hold","evade","slow","override"]:
		d.damage.clear()
		d.beaten.clear()
		d.previous_station = INF # Simulate Drive from point inside the pursuit, bypassing the reveal.
		var s := span.x + 3
		var pace := 20.0 if mode == "slow" else speed
		player.place_at(c.respawn_xform(s))
		player.locked = false
		var expected: float = preset.charge_beats[0]*(span.y-span.x)+span.x
		if mode=="override":
			var override := AssaultPattern.new()
			override.missile_count = 0
			override.burst_seconds = 0
			c.data.ram_stations.assign([expected])
			c.data.assaults[expected] = override
		var lane := 0.0
		var marker := Vector3.ZERO
		var fixed := true
		var quiet := true
		var commits := 0
		var launch_health := 0.0
		for step in ceili((span.y-span.x)/(pace*DT))+1:
			if attack.phase==attack.Phase.LOCK or attack.phase==attack.Phase.CHARGE:
				lane = move_toward(lane,10,30*DT)
			elif attack.phase==attack.Phase.TRACK or attack.phase==attack.Phase.RETURN:
				lane = move_toward(lane,0,40*DT)
			player.progress_s = s
			player.global_position = c.center(s)+c.lateral_dir(s)*lane+Vector3.UP
			player.velocity = c.forward(s)*pace
			player.grounded = true
			var prev: int = attack.phase
			d.tick(race,DT)
			var w = d.weapons
			if w == null: break
			if w.salvo:
				if marker == Vector3.ZERO:
					marker = w.goals[0]
					launch_health = player.armor_charge
				if w.volleys==1: fixed = fixed and marker==w.goals[0]
				if mode=="evade": lane = move_toward(lane,6,24*DT)
			if attack.phase != attack.Phase.FLANK:
				quiet = quiet and not w.trace.visible and not w.gun.playing and not w.salvo
			if attack.phase==attack.Phase.TRACK and prev!=attack.phase: commits += 1
			if mode=="slow" and step>108: break
			if mode=="hold" and commits==1: break
			s += pace*DT
			if s>=span.y: break
		var weapon = d.weapons
		check(mode+" still active",weapon!=null)
		if weapon == null: break
		if mode=="slow": check("slow pace takes light fire",player.armor_charge<player.tuning.armor_max and player.armor_charge>0.9*player.tuning.armor_max)
		elif mode=="override": check("point overrides default",weapon.fired==0 and weapon.volleys==0 and commits==1)
		else:
			check("burst into volley",weapon.fired>0 and weapon.volleys>0 and weapon.impacts>=3,str([weapon.fired,weapon.volleys,weapon.impacts,commits]))
			check("fixed markers and no fast cannon damage",fixed and launch_health==player.tuning.armor_max)
			if mode=="hold": check("one blast per salvo",is_equal_approx(player.armor_charge,(1.0-pattern.volley_damage)*player.tuning.armor_max))
			else:
				# On the full highway two real traffic counters can end the chase early.
				var disabled: bool = attack.hits==preset.hits_to_disable and attack.phase==attack.Phase.DOWN
				check("lateral escape until final ram or disable",(commits==preset.charge_beats.size() or disabled) and player.armor_charge==player.tuning.armor_max,str([commits,attack.hits,attack.phase]))
		if mode=="evade" and three and attack.hits<preset.hits_to_disable: check("three volleys",weapon.volleys==3 and weapon.impacts==3*pattern.missile_count)
		check("quiet ram window",quiet)
		player.progress_s = span.y+1
		d.tick(race,DT)
		check("weapon cleanup",d.weapons==null and not weapon.gun.playing and not weapon.salvo)
	# Isolate a single flank on the straight, with fresh test traffic.
	var rig = d.rig
	var station := span.x+1100.0
	var test_car := MeshInstance3D.new()
	var box := BoxMesh.new()
	test_car.mesh = box
	c.add_child(test_car)
	test_car.global_position = c.center(station)-c.lateral_dir(station)*(preset.separation+rig.HALF)
	box.size = Vector3(6,16,24)
	attack.targets.assign([test_car])
	attack.phase = attack.Phase.FLANK
	# Nothing else on its mind: hold the lane beside the player and look after itself.
	var calm: RaceMoment = preset.duplicate()
	calm.restlessness = 0.0
	calm.swipe_chance = 0.0
	attack.config = calm
	var way = attack.way
	var away: float = rig.HALF+rig.SHUT+calm.separation
	var q: float = station-500.0
	rig.reset(0)
	var struck := false
	var late := false
	test_car.global_position = c.center(station)-c.lateral_dir(station)*(calm.separation+rig.HALF)
	for i in 420:
		q += 140*DT
		var pose: Transform3D = rig.roam(way,attack,q,0,140,0.0,60.0,99.0,true,DT)
		var rel := pose.origin-test_car.global_position
		if absf(rel.dot(c.forward(station))) < 14 and absf(rel.dot(c.lateral_dir(station))) < 3+rig.half-1: struck = true
		if absf(pose.origin.y-c.center(rig.station).y) > 1.0: late = true
	check("drives round a car in its lane, on the ground",not struck and not late,str(rig.x))
	test_car.hide()
	rig.reset(1)
	q = station-500.0
	for i in 300:
		q += 140*DT
		rig.roam(way,attack,q,0,140,0.0,60.0,99.0,true,DT)
	check("keeps its side when calm",rig.wing==1 and rig.x > rig.HALF and rig.x < away+20.0,str(rig.x))
	var braked: float = rig.station
	for i in 20:
		q += 40*DT
		rig.roam(way,attack,q,0,40,0.0,60.0,99.0,true,DT)
	check("has momentum: it overshoots when you brake",rig.station-q > 8.0,str(rig.station-q))
	# Turn round and the whole chase turns with you.
	var was: Vector3 = way.footing(rig.station,rig.x)
	way.dir = -1.0
	rig.turn_back(way,0.0)
	check("turning round does not move it",was.distance_to(way.footing(rig.station,rig.x)) < 1.5)
	q = way.turn(q)
	for i in 360:
		q += 100*DT
		rig.roam(way,attack,q,0,100,0.0,60.0,99.0,true,DT)
	check("chases you back up the road",absf(rig.station-q) < 30.0 and rig.v > 60.0,str(rig.station-q))
	test_car.queue_free()
	await _frames(150)
	print("ASSAULT: %d failures" % fails)
	get_tree().quit(fails)
