extends "res://tests/probe_base.gd"
## Use an actual Shipyard crest on a straight, away from authored holes.
## Verify the computation does not treat loss of contact as a braking reason.
func _run() -> void:
	await _frames(4)
	var c := race.course as AuthoredCourse
	check("Shipyard reactive policy pack",c!=null and race.pack!=null and race.pack.fast_route!=null)
	if fails>0:
		get_tree().quit(1)
		return
	var m: RacerMech=race.pack.rivals[0]
	var route=race.pack.fast_route
	var best:=0.0
	var station:=-1.0
	var top:=m.tuning.top_speed
	for s in range(80,int(c.length)-80,2):
		if c.crosses_gap(s-70.0,s+70.0): continue
		var horizontal:=absf(c.horizontal_curvature(s))
		var vertical:=-c.vertical_curvature(s)
		if horizontal>0.003 or vertical<0.012: continue
		if route.target_speed(m.bot.profile,s)<top*0.85: continue
		if vertical>best:
			best=vertical
			station=s
	check("found straight convex crest with open forward pace",station>=0.0,"station=%.1f vertical=%.3f" % [station,best])
	if fails>0:
		get_tree().quit(1)
		return
	var s:=station-10.0
	var pose:=c.respawn_xform(s)
	pose.origin+=c.lateral_dir(s)*route.offset_at(s)
	m.place_at(pose,top*0.75)
	m.progress_s=s
	m.locked=false
	m.grounded=true
	m.bot.peers.clear()
	m.bot.reset_plan()
	m.fuel=m.tuning.fuel_max
	var cmd: Dictionary=m.bot.drive(m)
	print("[crest] station=",station," command=",cmd," target=",m.bot.target_speed)
	check("open crest keeps throttle and requests no brake",float(cmd.throttle)>0.99 and float(cmd.brake)<0.05)
	check("open crest is not an authored jump",not cmd.jump)
	if Game.ai_skill=="momentum":
		# Same approach and tuning as the observed uphill overspeed complaint.
		var ascent:=2812.0
		var approach:=c.respawn_xform(ascent)
		approach.origin+=c.lateral_dir(ascent)*route.offset_at(ascent)
		var commands: Dictionary={}
		for kind in ["fast","momentum"]:
			m.reset_lab_state(approach,95.0,true)
			m.progress_s=ascent
			m.locked=false
			m.grounded=true
			m.floor_n=c.surface_normal(ascent)
			m.bot.driver_kind=kind
			m.bot.reset_plan()
			m._read_input()
			var input: Dictionary={"throttle":m.throttle_in,"brake":m.brake_in,"steer":m.steer_in}
			m._ground(1.0/60.0)
			input["drifting"]=m.drifting
			input["speed"]=m.velocity.slide(m.floor_n).length()
			commands[kind]=input
			print("[ascent] ",kind," input=",input," mode=",m.bot.selected.mode," target=",m.bot.target_speed)
		check("old policy brakes before climb at 342 km/h",commands.fast.brake>0.05 and not commands.fast.drifting)
		check("momentum policy carries throttle into same climb",commands.momentum.throttle>0.99 and (commands.momentum.brake<0.05 or commands.momentum.drifting) and commands.momentum.speed>commands.fast.speed)
	get_tree().quit(1 if fails else 0)
