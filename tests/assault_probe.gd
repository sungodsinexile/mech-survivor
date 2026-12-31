extends "res://tests/probe_base.gd"
## Dry Dock. Hold speed through a volley, then repeat while moving into a safe lane.
const DT := 1.0/60.0
func _run() -> void:
	await _frames(4)
	race.set_physics_process(false)
	player.set_physics_process(false)
	var c := race.course as AuthoredCourse
	var span := c.data.pursuits[0]
	var d = race.director
	var attack = d.rams
	var speed := 600.0/3.6 if "--fast" in OS.get_cmdline_user_args() else 140.0
	var three := "--three" in OS.get_cmdline_user_args()
	var preset: RaceMoment = load("res://cinematics/three_waves.tres") if three else d.DEFAULT
	c.data.pursuit_moments[span.x] = preset
	race.state = "run"
	for mode in ["hold","evade","slow","override"]:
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
		for step in 1100:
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
			if mode=="hold": check("one blast per salvo",is_equal_approx(player.armor_charge,0.9*player.tuning.armor_max))
			else: check("lateral escape and all rams",commits==preset.charge_beats.size() and player.armor_charge==player.tuning.armor_max,str(player.armor_charge))
		if mode=="evade" and three: check("three volleys",weapon.volleys==3 and weapon.impacts==9)
		check("quiet ram window",quiet)
		player.progress_s = span.y+1
		d.tick(race,DT)
		check("weapon cleanup",d.weapons==null and not weapon.gun.playing and not weapon.salvo)
	await _frames(150)
	print("ASSAULT: %d failures" % fails)
	get_tree().quit(fails)
