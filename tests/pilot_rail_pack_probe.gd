extends "res://tests/probe_base.gd"
## --course=custom_ai_rail_lab --pack --racers=5 --shared-tuning
## --ai=momentum (or predictive) --test=res://tests/pilot_rail_pack_probe.gd
const Driver := preload("res://scripts/race/course_driver.gd")

func _run() -> void:
	await _frames(4)
	check("authored A-to-B race pack",race.pack!=null and race.course.finish_s>0.0)
	if fails:
		get_tree().quit(1)
		return
	var shared := race.pack.shared_line.environment
	var corridor: RefCounted = race.pack.rivals[0].bot.policy_route.corridor if "policy_route" in race.pack.rivals[0].bot else race.pack.rivals[0].bot.corridor
	check("all three authored simple rails catalogued",shared.rail_options(corridor).size()==3,str(shared.rail_options(corridor).size()))
	player.bot=Driver.new(race.course)
	player.bot.use_jets=false
	race.count_t=0.05
	var hop_seen := false
	var names := {}
	var rail_modes := false
	for i in 2400:
		await _frames(1)
		for m in race.pack.rivals:
			if m.bot.rail_control.state=="hop": hop_seen=true
			if m.grinding():
				names[m.grind_rail.name]=true
				rail_modes=rail_modes or m.bot.rail_control.state=="grind"
		if race.pack.finish_order.size()==race.pack.rivals.size()+1: break
	var attempts := 0
	var mounts := 0
	for m in race.pack.rivals:
		attempts+=m.bot.rail_control.attempts
		mounts+=m.bot.rail_control.successes
		print("[rail pilot] ",m.name," attempts ",m.bot.rail_control.attempts," intentional captures ",m.bot.rail_control.successes," physical mounts ",m.grind_mounts," last ",m.bot.rail_control.last_reason)
	check("pack deliberately mounts at least one rail",mounts>0,str([attempts,mounts,names]))
	check("rail policy controls actual traversal",rail_modes)
	var columns: Array = race.telemetry.COLUMNS
	var comparisons: int=columns.find("ai_route_comparisons")
	var alternative: int=columns.find("ai_route_alternative")
	var eta: int=columns.find("ai_route_rail_eta_s")
	var observed := false
	for entry in race.telemetry.racers:
		for row in entry.samples:
			if comparisons>=0 and alternative>=0 and eta>=0 and row[comparisons]!=null and int(row[comparisons])>0 and row[alternative]!="" and row[eta]!=null:
				observed=true
	check("telemetry records actual route choice estimates",observed)
	check("at least one rival finishes with validated gates",race.pack.rivals.any(func(m):return int(race.pack.records[m].laps)>0))
	check("all rivals finish without resets or falls",race.pack.rivals.all(func(m):return int(race.pack.records[m].laps)>0 and race.pack.records[m].resets==0 and m.falls==0))
	print("[rail pack] hop seen ",hop_seen," rail names ",names)
	get_tree().quit(1 if fails else 0)
