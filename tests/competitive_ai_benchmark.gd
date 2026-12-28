extends "res://tests/probe_base.gd"
## Reproducible real-physics pack sample, using the normal recorder.
## The P1 controller is a fixed legacy reference, NOT a competent-human proxy.
const Reference := preload("res://scripts/race/course_driver.gd")

func _run() -> void:
	await _frames(4)
	if race.pack==null:
		check("benchmark pack available",false,race._course_error)
		get_tree().quit(1)
		return
	var duration := 30.0
	var output := "user://race_telemetry/benchmarks"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bench-seconds="): duration=clampf(float(arg.trim_prefix("--bench-seconds=")),1.0,600.0)
		if arg.begins_with("--bench-output="): output=arg.trim_prefix("--bench-output=")
	check("requested field spawned",race.pack.rivals.size()+1==Game.racer_count)
	for i in race.pack.rivals.size():
		var expected := Game.rival_frame_choice(i)
		if expected=="auto": expected=RacePack.FRAME_ROTATION[i%RacePack.FRAME_ROTATION.size()]
		check("rival %02d frame matches roster" % (i+1),race.pack.rivals[i].tuning.frame_id==expected)
	if fails:
		get_tree().quit(1)
		return
	player.bot=Reference.new(race.course)
	player.bot.use_jets=false
	race.count_t=0.05
	for i in range(120):
		if race.telemetry.started(): break
		await _frames(1)
	if not race.telemetry.started():
		check("benchmark reached GO",false)
		get_tree().quit(1)
		return
	Game.set_ai_profile(true)
	Game.race_profile.reset()
	race.telemetry.metadata["benchmark"]={"kind":"scripted_reference_pack","p1_controller":"course_driver_no_jets","requested_duration_s":duration}
	var wall := PackedFloat64Array()
	var plan := PackedFloat64Array()
	var start := Time.get_ticks_usec()
	for i in range(ceili(duration*Engine.physics_ticks_per_second)+5):
		if race.run_t>=duration or race.state!="run": break
		await _frames(1)
		var now := Time.get_ticks_usec()
		wall.append(float(now-start)/1000.0)
		plan.append(float(Game.race_profile.current.get("planning",0))/1000.0)
		start=now
	check("benchmark progressed or race ended",race.run_t>=duration or race.state!="run")
	wall.sort()
	plan.sort()
	if not wall.is_empty():
		race.telemetry.metadata["benchmark"]["wall_ms_p95"]=wall[mini(wall.size()-1,int(wall.size()*0.95))]
		race.telemetry.metadata["benchmark"]["planning_ms_p95"]=plan[mini(plan.size()-1,int(plan.size()*0.95))]
		race.telemetry.metadata["benchmark"]["profile"]=Game.race_profile.summary()
	var result := race.telemetry.export_data(race,output)
	check("real recorder exported benchmark",result.ok,str(result))
	print("[benchmark] ",Game.course_id," policy=",Game.ai_skill," duration=",race.run_t," ",Game.race_profile.summary())
	for m in race.pack.rivals:
		print("[benchmark rival] ",m.name," frame=",m.tuning.frame_id," station=",m.progress_s," laps=",race.pack.records[m].laps," cp=",race.pack.records[m].cp," ignitions=",m.side_count," armor=",m.armor_boost_spent," resets=",race.pack.records[m].resets)
	get_tree().quit(1 if fails else 0)
