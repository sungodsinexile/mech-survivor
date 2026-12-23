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
	if race.pack != null:
		d.peers.assign([player]+race.pack.rivals)
		race.count_t=0.05
	else:
		await _place(c.start_s+6.0,0.0)
	player.bot=d
	var elapsed := 0.0
	var max_ms := 0.0
	while elapsed<95.0 and (race.laps_done<1 or (race.pack!=null and race.pack.rivals.any(func(m): return race.pack.records[m].laps<1))):
		await _frames(1)
		elapsed+=1.0/60.0
		max_ms=maxf(max_ms,d.last_plan_ms)
	player.bot=null
	print("[predictive lap] ",Game.course_id," lap=",race.laps_done," elapsed=",elapsed," crashes=",player.crashes," scrapes=",player.scrapes," falls=",player.falls," plans=",d.plans," max_plan_ms=",max_ms," drift_s=",d.drift_seconds," vector_boost_s=",d.vector_boost_seconds," shunts=",player.side_count," drift_plans=",d.drift_plans)
	if race.pack!=null:
		for rival in race.pack.rivals:
			print("[rival] ",rival.name," lap=",race.pack.records[rival].laps," crashes=",rival.crashes," scrapes=",rival.scrapes," falls=",rival.falls," plans=",rival.bot.plans," drift_s=",rival.bot.drift_seconds," vector_boost_s=",rival.bot.vector_boost_seconds," shunts=",rival.side_count)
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
	check("one validated lap",race.laps_done>=1)
	if "--expect-vector" in OS.get_cmdline_user_args():
		check("intentional drift and boost executed through real physics",d.drift_seconds>0.1 and d.vector_boost_seconds>0.1)
	if "--clean" in OS.get_cmdline_user_args():
		check("clean lap",player.crashes==0 and player.scrapes==0 and player.falls==0)
	if race.pack!=null:
		check("all predictive rivals complete a lap",race.pack.rivals.all(func(m): return race.pack.records[m].laps>=1))
	get_tree().quit(1 if fails else 0)
