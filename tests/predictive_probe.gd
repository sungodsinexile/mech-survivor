extends "res://tests/probe_base.gd"
const Driver := preload("res://scripts/race/predictive_driver.gd")
const Line := preload("res://scripts/race/racing_line.gd")
const Corridor := preload("res://scripts/race/pilot_corridor.gd")

func _run() -> void:
	await _frames(4)
	var c := race.course
	var line := Line.new(c)
	var corridor := Corridor.new(c,line)
	# Pure control-law checks, independent of the tested course topology.
	var policy := Driver.new(c)
	policy.configure(line)
	var top := player.tuning.boost_speed_ceiling(Vector3.FORWARD,Vector3.UP)
	var straight := PackedVector3Array([Vector3.ZERO,Vector3.FORWARD*12,Vector3.FORWARD*24,Vector3.FORWARD*36])
	var sample := {"points":straight,"start":0.0,"complete":true,"pace":1.0,"speeds":PackedFloat32Array([top,top,top,top]),"limit_labels":PackedStringArray(["speed ceiling","speed ceiling","speed ceiling","speed ceiling"])}
	var cmd := policy._controls(sample,player,Vector3.ZERO,Vector3.FORWARD*(top+1.0),Vector3.FORWARD,0.0,0.0,false,false)
	check("open speed ceiling does not cut ordinary throttle",cmd.throttle==1.0 and cmd.brake==0.0)
	sample["speeds"]=PackedFloat32Array([25,25,25,25])
	sample["limit_labels"]=PackedStringArray(["corner","corner","corner","corner"])
	sample["acceleration_first"]=true
	cmd=policy._controls(sample,player,Vector3.ZERO,Vector3.FORWARD*60,Vector3.FORWARD,0.0,0.0,false,false)
	check("acceleration-first candidate can challenge a heuristic corner limit",cmd.throttle==1.0 and cmd.brake==0.0)
	sample["limit_labels"]=PackedStringArray(["crest","crest","crest","crest"])
	cmd=policy._controls(sample,player,Vector3.ZERO,Vector3.FORWARD*60,Vector3.FORWARD,0.0,0.0,false,false)
	check("crest still forces a lift and brake",cmd.throttle==0.0 and cmd.brake>0.0)
	sample["complete"]=false
	sample["limit_labels"]=PackedStringArray(["blocked corridor","blocked corridor","blocked corridor","blocked corridor"])
	cmd=policy._controls(sample,player,Vector3.ZERO,Vector3.FORWARD*60,Vector3.FORWARD,0.0,0.0,false,false)
	check("incomplete corridor cannot opt out of braking",cmd.throttle==0.0 and cmd.brake>0.0)
	sample["complete"]=true
	sample["mode"]="vector"
	sample["points"]=PackedVector3Array([Vector3.ZERO,Vector3(8,0,-8),Vector3(16,0,-16),Vector3(24,0,-24)])
	sample["speeds"]=PackedFloat32Array([top,top,top,top])
	sample["limit_labels"]=PackedStringArray(["corner","corner","corner","corner"])
	cmd=policy._controls(sample,player,Vector3.ZERO,Vector3.FORWARD*(player.tuning.drift_min_speed+5),Vector3.FORWARD,0.0,0.0,false,false)
	check("zero energy still permits intentional lift-off drift",cmd.brake==1.0 and absf(cmd.steer)>0.5 and cmd.throttle==0.0 and not cmd.boost)
	var saved := corridor.obstacles
	if c is AuthoredCourse and not c.data.blockers.is_empty():
		var o: Dictionary = c.data.blockers[0]
		corridor.obstacles=[o]
		var p: Vector3 = o.position
		var r: Vector3 = o.basis.x
		check("swept blocker catches clear endpoints",not corridor.blocker_hit(p-r*15.0,p+r*15.0,1.3).is_empty())
		var above := Vector3.UP*maxf(20.0,float(o.size.y)+10.0)
		check("swept blocker clears offset segment",corridor.blocker_hit(p-r*15.0+above,p+r*15.0+above,1.3).is_empty())
		# Synthetic full-width obstacle; verify no invalid target masquerades as a route.
	corridor.obstacles = []
	var test_s := c.start_s+24.0
	var block_s := test_s+48.0
	corridor.obstacles.append({"name":"blocked corridor","position":corridor.point(block_s),"basis":Basis.looking_at(c.forward(block_s),Vector3.UP),"size":Vector3(c.road_width(block_s)+30.0,6.0,12.0),"shape":0,"s":block_s})
	var impossible := corridor.plan(test_s,0.0,0.0,100.0,0.0)
	check("fully blocked corridor reports no complete route",not impossible.complete)
	check("outside edge is not a clear lane",not corridor.link_clear(test_s,0.0,c.road_width(test_s),12.0))
	corridor.obstacles=saved
	for frame in ["light","heavy"]:
		_set_frame(frame)
		var driver := Driver.new(c)
		driver.configure(line)
		var s := c.start_s+10.0
		if c is AuthoredCourse and not c.data.blockers.is_empty():
			s = float(c.data.blockers[0].s)-120.0
		player.crashes=0
		player.scrapes=0
		player.falls=0
		player.grounded=true
		await _place(s,70.0)
		player.bot=driver
		Game.ai_debug=true
		var elapsed := 0.0
		var progress := 0.0
		var last := player.progress_s
		while elapsed < 12.0 and progress < 300.0 and player.falls==0:
			await _frames(1)
			progress += c.delta_s(last,player.progress_s)
			last=player.progress_s
			elapsed+=1.0/60.0
		player.bot=null
		check(frame+" overlay generated",is_instance_valid(driver._overlay) and driver._overlay.mesh!=null)
		Game.ai_debug=false
		if is_instance_valid(driver._overlay): driver._overlay.queue_free()
		if is_instance_valid(driver._debug_label): driver._debug_label.queue_free()
		print("[predictive] ",frame," progress=",progress," crashes=",player.crashes," scrapes=",player.scrapes," falls=",player.falls," plans=",driver.plans," unsafe=",driver.unsafe_plans," shunts=",driver.shunt_plans," reason=",driver.reason)
		check(frame+" plans and advances",driver.plans>0 and progress>180.0)
		check(frame+" no severe collision or fall",player.crashes==0 and player.falls==0)
		check(frame+" no scrapes",player.scrapes==0)
	print("=== PREDICTIVE DONE: %d failures ==="%fails)
	get_tree().quit(1 if fails else 0)
