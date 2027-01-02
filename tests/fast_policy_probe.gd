extends "res://tests/probe_base.gd"
## Identical saved physics, grid and cheap steering-only player across driver modes.
## Run --shared-tuning --pack --racers=5 --profile-ai --ai=predictive|fast|momentum.
const Driver = preload("res://scripts/race/course_driver.gd")
var sample_count := 2400
func _run() -> void:
	await _frames(4)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--samples="): sample_count=maxi(60,int(arg.trim_prefix("--samples=")))
	check("pack available",race.pack!=null,race._course_error)
	if race.pack==null:
		get_tree().quit(1)
		return
	var fast := Game.ai_skill in ["fast","momentum","momentum_preview","momentum_economy"] and race.course.gap1<=race.course.gap0
	if fast:
		check("shared static route is linked",race.pack.fast_route!=null and race.pack.fast_route.linked)
		check("actual requested reactive policy spawned",race.pack.rivals.all(func(m):return "policy_route" in m.bot and m.bot.policy_route==race.pack.fast_route and m.bot.driver_kind==Game.ai_skill))
	player.bot=Driver.new(race.course)
	player.bot.use_jets=false
	race.count_t=0.05
	await _frames(4)
	Game.race_profile.reset()
	var history := {}
	for m in race.pack.rivals: history[m]={"speed":0.0,"air":0,"full":0,"ground":0,"max_s":0.0,"previous_resets":0,"nondrift_brake":0,"boost":0}
	var tick := Time.get_ticks_usec()
	var wall := []
	var plans := []
	for i in sample_count:
		await _frames(1)
		var now := Time.get_ticks_usec()
		wall.append((now-tick)/1000.0)
		tick=now
		plans.append(float(Game.race_profile.current.get("planning",0))/1000.0)
		for m in race.pack.rivals:
			var q: Dictionary=history[m]
			q.speed+=m.kmh()
			q.max_s=maxf(q.max_s,m.progress_s)
			if m.grounded:
				q.ground+=1
				if m.brake_in>0.05 and not m.drifting: q.nondrift_brake+=1
				if m.throttle_in>=0.99: q.full+=1
			else: q.air+=1
			if m.boosting: q.boost+=1
			if race.pack.records[m].resets!=q.previous_resets:
				print("[reset detail] ",m.name," tick=",i," last_station=",q.get("last_s",0)," kmh=",q.get("last_v",0)," lat=",q.get("last_lat",0)," air=",q.get("last_air",false))
				q.previous_resets=race.pack.records[m].resets
			q.last_s=m.progress_s
			q.last_v=m.kmh()
			q.last_lat=(m.global_position-race.course.center(m.progress_s)).dot(race.course.lateral_dir(m.progress_s))
			q.last_air=not m.grounded
			if i%300==299:
				print("[station] ",i," ",m.name," s=",roundi(m.progress_s)," kmh=",roundi(m.kmh())," lat=",snappedf(q.last_lat,0.1)," command=",m.bot.selected.get("mode","")," target=",roundi(m.bot.target_speed*3.6))
		if i%300==299: print("[player] ",i," s=",roundi(player.progress_s)," rank=",race.pack.position()," speed=",roundi(player.kmh()))
	wall.sort()
	plans.sort()
	print("[AB] ",Game.course_id," policy=",Game.ai_skill," time=",race.run_t," P1=",player.progress_s," rank=",race.pack.position()," wall_mean=",wall.reduce(func(a,b):return a+b,0.0)/sample_count," wall_p95=",wall[int(sample_count*0.95)]," plan_mean=",plans.reduce(func(a,b):return a+b,0.0)/sample_count," plan_p95=",plans[int(sample_count*0.95)]," plan_peak=",plans[-1])
	print(Game.race_profile.summary())
	for m in race.pack.rivals:
		var q: Dictionary=history[m]
		var rec: Dictionary=race.pack.records[m]
		print("[AB rival] ",m.name," frame=",m.tuning.frame_id," s=",m.progress_s," laps=",rec.laps," cp=",rec.cp," resets=",rec.resets," falls=",m.falls," avg_kmh=",q.speed/sample_count," air_s=",q.air/60.0," full_ground_pct=",100.0*q.full/maxi(1,q.ground)," non_drift_brake_pct=",100.0*q.nondrift_brake/maxi(1,q.ground)," boost_s=",q.boost/60.0," rollouts=",m.bot.simulations)
	if fast:
		check("no online rollouts",race.pack.rivals.all(func(m):return m.bot.simulations==0))
		check("rivals make validated race progress",race.pack.rivals.all(func(m):return race.pack.records[m].cp>0 or race.pack.records[m].laps>0))
		if race.course is AuthoredCourse and not race.course.data.gaps.is_empty() and sample_count>=2400:
			check("all rivals clear first authored gap",race.pack.rivals.all(func(m):return history[m].max_s>race.course.data.gaps[0].s1+30.0))
		check("metadata identifies actual driver",race.telemetry.racers[1].info.ai_policy==Game.ai_skill)
	get_tree().quit(1 if fails else 0)
