extends "res://tests/probe_base.gd"
const Driver := preload("res://scripts/race/predictive_driver.gd")
const Line := preload("res://scripts/race/racing_line.gd")

func _run() -> void:
	await _frames(4)
	var c := race.course
	var line := Line.new(c)
	var d := Driver.new(c)
	d.configure("predictive",line)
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
	print("[predictive lap] ",Game.course_id," lap=",race.laps_done," elapsed=",elapsed," crashes=",player.crashes," scrapes=",player.scrapes," falls=",player.falls," plans=",d.plans," max_plan_ms=",max_ms)
	if race.pack!=null:
		for rival in race.pack.rivals:
			print("[rival] ",rival.name," lap=",race.pack.records[rival].laps," crashes=",rival.crashes," scrapes=",rival.scrapes," falls=",rival.falls," plans=",rival.bot.plans)
	check("one validated lap",race.laps_done>=1)
	if race.pack!=null:
		check("all four predictive rivals complete a lap",race.pack.rivals.all(func(m): return race.pack.records[m].laps>=1))
	get_tree().quit(1 if fails else 0)
