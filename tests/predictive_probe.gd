extends "res://tests/probe_base.gd"
const Driver := preload("res://scripts/race/predictive_driver.gd")
const Line := preload("res://scripts/race/racing_line.gd")
const Corridor := preload("res://scripts/race/pilot_corridor.gd")

func _run() -> void:
	await _frames(4)
	var c := race.course
	var line := Line.new(c)
	var corridor := Corridor.new(c,line)
	if c is AuthoredCourse and not c.data.blockers.is_empty():
		var o: Dictionary = c.data.blockers[0]
		var p: Vector3 = o.position
		var r: Vector3 = o.basis.x
		check("swept blocker catches clear endpoints",not corridor.blocker_hit(p-r*15.0,p+r*15.0,1.3).is_empty())
		check("swept blocker clears offset segment",corridor.blocker_hit(p-r*15.0+Vector3.UP*20,p+r*15.0+Vector3.UP*20,1.3).is_empty())
		# Synthetic full-width obstacle; verify no invalid target masquerades as a route.
	var saved := corridor.obstacles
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
		driver.configure("predictive",line)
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
