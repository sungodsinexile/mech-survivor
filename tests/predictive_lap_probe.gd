extends "res://tests/probe_base.gd"
const Driver := preload("res://scripts/race/predictive_driver.gd")
const Line := preload("res://scripts/race/racing_line.gd")

func _run() -> void:
	await _frames(4)
	var c := race.course
	var line := Line.new(c)
	var d := Driver.new(c)
	d.configure(line)
	d.competitive = not "--grip-only" in OS.get_cmdline_user_args()
	d.allow_propulsion = not "--no-propulsion" in OS.get_cmdline_user_args()
	if race.pack != null:
		for rival in race.pack.rivals:
			rival.bot.allow_propulsion = d.allow_propulsion
	if race.pack != null:
		d.peers.assign([player]+race.pack.rivals)
		race.count_t=0.05
	else:
		await _place(c.start_s+6.0,0.0)
	player.bot=d
	var target_laps := 2 if "--two-laps" in OS.get_cmdline_user_args() else 1
	var elapsed := 0.0
	var max_ms := 0.0
	var sample := {}
	var racers: Array[RacerMech] = [player]
	if race.pack != null:
		racers.append_array(race.pack.rivals)
	for m in racers:
		sample[m] = {"total":0,"ground":0,"full":0,"lift":0,"brake":0,"drift":0,"speed":0.0}
	while elapsed<95.0*target_laps and (race.laps_done<target_laps or (race.pack!=null and race.pack.rivals.any(func(m): return race.pack.records[m].laps<target_laps))):
		await _frames(1)
		elapsed+=1.0/60.0
		max_ms=maxf(max_ms,d.last_plan_ms)
		for m in racers:
			var done: bool = race.pack.records[m].laps >= target_laps if race.pack != null and m != player else race.laps_done >= target_laps
			if done or m.locked: continue
			var q: Dictionary = sample[m]
			q.total += 1
			q.speed += m.kmh()
			if m.grounded:
				q.ground += 1
				if m.throttle_in>=0.99: q.full += 1
				if m.throttle_in<0.05: q.lift += 1
				if m.brake_in>0.05 and not m.drifting: q.brake += 1
				if m.drifting: q.drift += 1
	for m in racers:
		var q: Dictionary = sample[m]
		var ground := maxf(1.0,q.ground)
		print("[pace sample] ",m.name," ",m.tuning.frame_id," ground_full=%.1f ground_lift=%.1f ground_brake=%.1f ground_drift=%.1f avg_kmh=%.1f" % [100.0*q.full/ground,100.0*q.lift/ground,100.0*q.brake/ground,100.0*q.drift/ground,q.speed/maxf(1.0,q.total)])
	print("[throttle limits] ",d.throttle_limit_seconds)
	player.bot=null
	print("[predictive lap] ",Game.course_id," lap=",race.laps_done," elapsed=",elapsed," crashes=",player.crashes," scrapes=",player.scrapes," falls=",player.falls," plans=",d.plans," max_plan_ms=",max_ms," drift_s=",d.drift_seconds," vector_boost_s=",d.vector_boost_seconds," shunts=",player.side_count," drift_plans=",d.drift_plans)
	if race.pack!=null:
		for rival in race.pack.rivals:
			print("[rival] ",rival.name," lap=",race.pack.records[rival].laps," crashes=",rival.crashes," scrapes=",rival.scrapes," falls=",rival.falls," plans=",rival.bot.plans," drift_s=",rival.bot.drift_seconds," vector_boost_s=",rival.bot.vector_boost_seconds," shunts=",rival.side_count," resets=",race.pack.records[rival].resets," escape_attempts=",rival.bot.escape_attempts," familiar_previews=",rival.bot.familiar_previews)
	var drivers := [d]
	if race.pack!=null:
		for rival in race.pack.rivals: drivers.append(rival.bot)
	var total_usec := 0
	var max_usec := 0
	var plans := 0
	var rollouts := 0
	var routine := 0
	var direct := 0
	var lattice := 0
	var blocker_tests := 0
	for driver in drivers:
		total_usec += driver.total_plan_usec
		max_usec = maxi(max_usec,driver.peak_plan_usec)
		plans += driver.plans
		rollouts += driver.simulations
		routine += driver.routine_plans
		if driver.corridor!=null:
			direct += driver.corridor.direct_plans
			lattice += driver.corridor.lattice_plans
			blocker_tests += driver.corridor.blocker_tests
	print("[planner totals] plans=",plans," rollouts=",rollouts," routine=",routine," direct=",direct," lattice=",lattice," exact blocker tests=",blocker_tests," mean_ms=",float(total_usec)/maxi(plans,1)/1000.0," peak_ms=",max_usec/1000.0)
	if Game.ai_profile: print(Game.race_profile.summary())
	check("requested validated laps",race.laps_done>=target_laps)
	if "--expect-drift" in OS.get_cmdline_user_args():
		check("intentional drift executed through real physics",d.drift_seconds>0.1)
	if "--no-propulsion" in OS.get_cmdline_user_args():
		check("no boost or lateral thrust used",d.boost_seconds==0.0 and player.side_count==0)
	if "--expect-vector" in OS.get_cmdline_user_args():
		check("intentional drift and boost executed through real physics",d.drift_seconds>0.1 and d.vector_boost_seconds>0.1)
	if "--clean" in OS.get_cmdline_user_args():
		check("clean lap",player.crashes==0 and player.scrapes==0 and player.falls==0)
	if race.pack!=null:
		check("all predictive rivals complete requested laps",race.pack.rivals.all(func(m): return race.pack.records[m].laps>=target_laps))
	get_tree().quit(1 if fails else 0)
