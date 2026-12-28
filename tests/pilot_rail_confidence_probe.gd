extends "res://tests/probe_base.gd"
## Regression on the designer's actual scene, no changes saved to it.
## --course=custom_rail%20gap%20confidence%20test --shared-tuning
## --pack --racers=5 (or 9) --ai=predictive --test=res://tests/pilot_rail_confidence_probe.gd
const Corridor := preload("res://scripts/race/pilot_corridor.gd")
const Options := preload("res://scripts/race/pilot_rail_options.gd")

func _run() -> void:
	await _frames(5)
	var c := race.course as AuthoredCourse
	check("authored confidence lab loaded",c!=null and c.ground!=null)
	if c==null or c.ground==null:
		get_tree().quit(1)
		return
	var helper := Corridor.new(c,RacePack.Line.new(c))
	var options := Options.build(c,helper)
	check("rail touching both decks is eligible",options.any(func(o):return o.rail.name=="GrindRail2"))
	check("rail starting after lip has grounded launch",options.any(func(o):return o.rail.name=="GrindRail3" and o.gap_entry and o.launch_s<o.station and o.ground_comparison.mandatory_hole))
	if race.pack==null:
		await _opposite_side(c)
		await _legacy_offroad(c,helper)
		get_tree().quit(1 if fails else 0)
		return
	race.count_t=0.05
	var intentional := {}
	var hops := {}
	for i in 1200:
		await _frames(1)
		for m in race.pack.rivals:
			var policy=m.bot.rail_control
			if policy.state=="hop": hops[m]=true
			if policy.successes>0 and m.grinding():
				intentional[m]=str(m.grind_rail.name)
		if race.pack.rivals.all(func(m):return race.pack.records[m].laps>0): break
	for m in race.pack.rivals:
		var policy=m.bot.rail_control
		print("[confidence] ",m.name," attempts=",policy.attempts," deliberate=",policy.successes," actual=",m.grind_mounts," last=",policy.last_reason," rail=",intentional.get(m,""))
	check("every rival deliberately mounts a rail",intentional.size()==race.pack.rivals.size(),str(intentional.size()))
	check("pack uses grounded and gap-hop rail entries",intentional.values().has("GrindRail2") and intentional.values().has("GrindRail3") and not hops.is_empty(),str(intentional.values()))
	check("every rival finishes with no falls or resets",race.pack.rivals.all(func(m):return race.pack.records[m].laps>0 and race.pack.records[m].resets==0 and m.falls==0))
	get_tree().quit(1 if fails else 0)

func _opposite_side(c: AuthoredCourse) -> void:
	# One remaining rail, on the opposite edge, approached above the
	# frame's ordinary top speed. The old fixed lateral/overspeed filters
	# rejected it despite ample distance to maneuver and brake.
	for old in c.grind_rails.duplicate():
		if old.name!="GrindRail2": old.free()
	c.register_grind_rails()
	player.grind_rails.assign(c.grind_rails)
	var bot := RacePack.Predictive.new(c)
	bot.configure(RacePack.Line.new(c))
	bot.peers=[player]
	player.bot=bot
	var xf := c.respawn_xform(60.0)
	xf.origin+=c.lateral_dir(60.0)*12.0
	player.place_at(xf,100.0)
	player.locked=false
	race.count_t=0.0
	race.state="run"
	race._previous_position=player.global_position
	race._previous_s=player.progress_s
	var before := player.falls
	for i in 450:
		await _frames(1)
		if bot.rail_control.successes>0 and not player.grinding(): break
	# The authored edge rail sits slightly below the far deck; normal
	# collision can release it just before its endpoint. Judge deliberate
	# capture and crossing, not whether that exact exit is "end".
	check("overspeed rival on opposite edge deliberately mounts only rail",bot.rail_control.successes>0 and player.grind_distance>75.0,str([bot.rail_control.last_reason,player.grind_distance,player.grind_exit]))
	for i in 90:
		await _frames(1)
		if player.grounded and player.progress_s>320.0: break
	check("wide turn-in crosses without reset",player.falls==before and player.grounded and player.progress_s>320.0,str(player.global_position))
	player.bot=null

func _legacy_offroad(c: AuthoredCourse,helper: RefCounted) -> void:
	# The legacy reset policy still permits supported off-road travel:
	# a valid bow rail may leave the generated lane as long as it earns
	# required gates and returns to ground before the next gate.
	for old in c.grind_rails.duplicate(): old.free()
	var rail := GrindRail.new()
	rail.name="ProbeLegacyBow"
	rail.curve=Curve3D.new()
	rail.curve.add_point(helper.point(205.0,10.0)+Vector3.UP*0.15,Vector3.ZERO,Vector3(0,0,-14))
	rail.curve.add_point(Vector3(24,55.15,-246),Vector3(0,0,14),Vector3(0,0,-10))
	rail.curve.add_point(Vector3(24,55.15,-267),Vector3(0,0,10),Vector3(0,0,-14))
	rail.curve.add_point(Vector3(10,55.15,-318),Vector3(0,0,14),Vector3.ZERO)
	c.add_child(rail)
	c.register_grind_rails()
	player.grind_rails.assign(c.grind_rails)
	var options := Options.build(c,helper)
	check("off-road rail allowed under legacy bounds with legal gates",options.size()==1 and options[0].off_road,str(options.size()))
	if options.size()!=1: return
	var clear_curve := rail.curve
	# Same legal gates and supported endpoints, but this bow crosses the
	# generated sidewall before reaching the open stretch.
	var wall_curve := Curve3D.new()
	wall_curve.add_point(helper.point(155.0,0.0)+Vector3.UP*0.12,Vector3.ZERO,Vector3(0,0,-22))
	wall_curve.add_point(Vector3(32,55.12,-215),Vector3(0,0,22),Vector3(0,0,-18))
	wall_curve.add_point(Vector3(32,55.12,-258),Vector3(0,0,18),Vector3(0,0,-22))
	wall_curve.add_point(Vector3(0,55.12,-318),Vector3(0,0,22),Vector3.ZERO)
	rail.curve=wall_curve
	rail.rebuild()
	check("off-road rail crossing intact road wall is excluded",Options.build(c,helper).is_empty())
	rail.curve=clear_curve
	rail.rebuild()
	var saved := c.checkpoints.duplicate()
	c.checkpoints=PackedFloat32Array([240.0])
	check("rail missing a legacy gate is still excluded",Options.build(c,helper).is_empty())
	c.checkpoints=saved
	var bot := RacePack.Predictive.new(c)
	bot.configure(RacePack.Line.new(c))
	bot.peers=[player]
	player.bot=bot
	player.place_at(c.respawn_xform(75.0),40.0)
	player.locked=false
	race.count_t=0.0
	race.state="run"
	race._previous_position=player.global_position
	race._previous_s=player.progress_s
	var before := player.falls
	for i in 500:
		await _frames(1)
		if player.grind_exit=="end": break
	check("AI deliberately traverses legacy off-road rail",bot.rail_control.successes>0 and player.grind_exit=="end",str([bot.rail_control.last_reason,player.grind_distance]))
	await _frames(20)
	check("AI rejoins without map-out",player.falls==before and player.grounded,str(player.global_position))
