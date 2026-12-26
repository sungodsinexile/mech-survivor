extends "res://tests/probe_base.gd"
## Headless fixed-tick benchmark, works with the original Predictive driver too.
## Reports wall-clock costs separately from race-clock progress. No FPS claims.
const Driver := preload("res://scripts/race/predictive_driver.gd")
const Line := preload("res://scripts/race/racing_line.gd")
const WARMUP := 120
const SAMPLE := 720

func _run() -> void:
	await _frames(4)
	if race.pack==null:
		check("pack available",false,race._course_error)
		get_tree().quit(1)
		return
	var d := Driver.new(race.course)
	d.configure(Line.new(race.course))
	d.peers.assign([player]+race.pack.rivals)
	player.bot=d
	race.count_t=0.05
	await _frames(WARMUP)
	var drivers := [d]
	for m in race.pack.rivals: drivers.append(m.bot)
	var previous := PackedInt32Array()
	for pilot in drivers: previous.append(pilot.plans)
	var samples := PackedFloat64Array()
	var plan_samples := PackedFloat64Array()
	var plan_total := 0.0
	var plan_count := 0
	var plan_peak := 0.0
	var start := Time.get_ticks_usec()
	var tick := start
	for i in SAMPLE:
		await _frames(1)
		var now := Time.get_ticks_usec()
		samples.append((now-tick)/1000.0)
		tick=now
		var frame_plan := 0.0
		for j in drivers.size():
			var pilot = drivers[j]
			if pilot.plans>previous[j]:
				frame_plan+=pilot.last_plan_ms
				plan_count+=pilot.plans-previous[j]
				previous[j]=pilot.plans
		plan_samples.append(frame_plan)
		plan_total+=frame_plan
		plan_peak=maxf(plan_peak,frame_plan)
	var wall := (Time.get_ticks_usec()-start)/1000000.0
	samples.sort()
	plan_samples.sort()
	print("[stress] ",Game.course_id," field=",drivers.size()," plans=",plan_count," mean_plan_ms=",plan_total/maxi(plan_count,1)," ai_ms_per_tick=",plan_total/SAMPLE," ai_p95_tick_ms=",plan_samples[int(SAMPLE*0.95)]," ai_peak_tick_ms=",plan_peak," wall_sec=",wall," wall_p95_tick_ms=",samples[int(SAMPLE*0.95)])
	get_tree().quit(0)
