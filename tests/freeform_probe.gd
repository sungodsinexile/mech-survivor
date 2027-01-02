extends "res://tests/probe_base.gd"
const Driver := preload("res://scripts/race/predictive_driver.gd")
const Line := preload("res://scripts/race/racing_line.gd")
const Corridor := preload("res://scripts/race/pilot_corridor.gd")

class DelayedDriver extends Driver:
	var delay := 10.0
	func drive(m: RacerMech) -> Dictionary:
		if not m.locked and delay>0.0:
			delay-=m.get_physics_process_delta_time()
			return {"throttle":0.0,"steer":0.0,"brake":1.0}
		return super.drive(m)

func _run() -> void:
	await _frames(4)
	var c := race.course as FreeformCourse
	check("freeform fixture loaded",c!=null)
	if c==null:
		get_tree().quit(1)
		return
	if "--unsupported-policy" in OS.get_cmdline_user_args():
		check("unsupported policy is explicitly reported, not silently substituted",race.pack==null and Game.ai_skill!="predictive" and race._course_error.contains("Predictive only"))
		get_tree().quit(1 if fails else 0)
		return
	var empty := "--empty" in OS.get_cmdline_user_args()
	var yard := "--yard" in OS.get_cmdline_user_args()
	if empty:
		c.world_root.get_node("World/Obstacles").queue_free()

		await _frames(3)
	if "--medium-player" in OS.get_cmdline_user_args(): _set_frame("medium")
	if yard:
		check("editable yard grid/reset validated",race._course_error.is_empty() and race.pack!=null)
	else:
		var corridor := Corridor.new(c,Line.new(c))
		check("forward swept gate",c.crossed_gate_volume(0,Vector3(0,1,-124),Vector3(0,1,-126)))
		check("wrong way rejected",not c.crossed_gate_volume(0,Vector3(0,1,-126),Vector3(0,1,-124)))
		check("wrong level rejected",not c.crossed_gate_volume(0,Vector3(0,30,-124),Vector3(0,30,-126)))
		check("outside gate rejected",not c.crossed_gate_volume(0,Vector3(49,1,-124),Vector3(49,1,-126)))
		check("finish cannot award first checkpoint",not c.crossed_gate_volume(0,Vector3(0,1,-659),Vector3(0,1,-661)))
		check("real terrain surface",not c.surface_sample(Vector3(20,4,-200)).is_empty())
		check("no inferred road outside world",c.surface_sample(Vector3(80,0,-200)).is_empty())
		check("unflagged container blocks link / empty is clear",c.link_blocked(Vector3(0,0,-220),Vector3(0,0,-260),2.3).is_empty()==empty)
		check("lateral detour clear",c.link_blocked(Vector3(-18,0,-220),Vector3(-18,0,-260),2.3).is_empty())
		check("edge blocked",not c.link_blocked(Vector3(49,0,-220),Vector3(49,0,-260),2.3).is_empty())
		var plan := corridor.plan(c.nearest_s(Vector3(0,0,-150)),0.0,0.0,180.0,0.0,true)
		check("lattice finds valid route",plan.complete and (empty or Array(plan.offsets).any(func(x):return absf(x)>9.0)),str(plan.offsets))
		var before := c.query_count
		c.link_blocked(Vector3(-18,0,-220),Vector3(-18,0,-260),2.3)
		check("shared cache reuses collision probes",before==c.query_count)
	if "--geometry-only" in OS.get_cmdline_user_args():
		Game.ai_debug=true
		await _secs(0.65)
		check("guide and collision sample overlay created",is_instance_valid(c._debug_mesh) and c._debug_mesh.visible)
		Game.ai_debug=false
		await _frames(2)
		check("overlay is hidden when disabled",not c._debug_mesh.visible)
		get_tree().quit(1 if fails else 0)
		return
	c._ground_cache.clear()
	c._clear_cache.clear()
	c.query_count=0
	c.cache_hits=0
	c.link_count=0
	c.blocked_count=0
	var driver := DelayedDriver.new(c) if race.pack!=null else Driver.new(c)
	driver.configure(race.pack.shared_line if race.pack!=null else Line.new(c))
	driver.peers.assign([player]+(race.pack.rivals if race.pack!=null else []))
	player.bot=driver
	race.count_t=0.05
	var elapsed := 0.0
	while elapsed<60.0 and race.state not in ["arrived","finished"]:
		await _frames(1)
		elapsed+=1.0/60.0
		if int(elapsed*60)%600==0:
			print("[freeform] t=",elapsed," station=",player.progress_s," cp=",race.next_cp," mode=",driver.reason," crashes=",player.crashes)
	check("player crosses ordered gates and finishes",race.state in ["arrived","finished"] and race.next_cp==c.checkpoints.size(),str(race.state)+" cp="+str(race.next_cp)+" time="+str(race.run_t))
	print("[freeform player] frame=",player.tuning.frame_id," crashes=",player.crashes," scrapes=",player.scrapes," falls=",player.falls," plans=",driver.plans," mean_ms=",float(driver.total_plan_usec)/maxi(1,driver.plans)/1000.0," peak_ms=",driver.peak_plan_usec/1000.0)
	if race.pack!=null:
		for m in race.pack.rivals:
			var rec: Dictionary=race.pack.records[m]
			check(m.name+" finishes through both checkpoints",rec.finish>=0.0 and rec.cp==c.checkpoints.size())
			print("[freeform rival] ",m.name," cp=",rec.cp," finish=",rec.finish," crashes=",m.crashes," scrapes=",m.scrapes," falls=",m.falls," resets=",rec.resets," plans=",m.bot.plans," mean_ms=",float(m.bot.total_plan_usec)/maxi(1,m.bot.plans)/1000.0," peak_ms=",m.bot.peak_plan_usec/1000.0)
	check("telemetry has freeform metadata and matching columns",race.telemetry.metadata.get("world_id","")==c.world_id and race.telemetry.racers[0].samples[-1].size()==race.telemetry.COLUMNS.size())
	print("[freeform cache] queries=",c.query_count," hits=",c.cache_hits," links=",c.link_count," blocked=",c.blocked_count)
	get_tree().quit(1 if fails else 0)
