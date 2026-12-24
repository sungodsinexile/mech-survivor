extends "res://tests/probe_base.gd"
## --course=speedway --shared-tuning --test=res://tests/frame_performance_probe.gd
const FramePerformance := preload("res://scripts/racer/frame_performance.gd")
const Driver := preload("res://scripts/race/predictive_driver.gd")

func _run() -> void:
	await _frames(4)
	Game.ui_open = true
	Game.boost_input_mode = "hybrid"
	var t := FrameStats.preset("light")
	t.fuel_max = 3.0
	t.armor_max = 2.0
	t.energy_recharge_rate = 0.2
	t.hybrid_ignition_cost = 0.25
	t.hybrid_kick_accel = 100.0
	t.hybrid_falloff = 0.2
	t.hybrid_sustain_accel = 40.0
	t.hybrid_sustain_burn = 1.2
	t.overspeed_drag = 8.0
	t.sustain_speed_factor = 1.2
	var d := FramePerformance.metrics(t,0.4)
	check("integrated kick and efficiency",is_equal_approx(d.kick_dv,10.0) and is_equal_approx(d.kick_efficiency,40.0))
	check("energy burn includes concurrent recharge",is_equal_approx(d.energy_seconds,2.75))
	check("armor burn excludes recharge",is_equal_approx(d.armor_seconds,1.0))
	check("full reserve excludes armor",FramePerformance.metrics(t,1.0).armor_seconds==0.0)
	check("maintenance based on delivered acceleration",is_equal_approx(d.ceiling_burn,0.24) and is_equal_approx(d.ceiling_net_burn,0.04))
	check("open-road charge hysteresis",FramePerformance.open_road_budget(t,false)>FramePerformance.open_road_budget(t,true))
	var driver := Driver.new(race.course)
	driver.configure()
	var cap := player.tuning.top_speed*player.tuning.sustain_speed_factor
	var points := PackedVector3Array()
	var speeds := PackedFloat32Array()
	for i in 60:
		points.append(Vector3.FORWARD*float(i)*Driver.Corridor.STEP)
		speeds.append(cap)
	var path := {"start":0.0,"points":points,"speeds":speeds,"pace":1.0,"complete":true,"acceleration_first":true}
	var heading := Vector3.FORWARD
	var budget := player.tuning.fuel_max+player.tuning.armor_max
	driver.settings.efficient_propulsion=false
	var legacy := driver._controls(path,player,Vector3.ZERO,heading*cap,heading,0.0,budget,false,false,true)
	driver.settings.efficient_propulsion=true
	var improved := driver._controls(path,player,Vector3.ZERO,heading*cap,heading,0.0,budget,false,false,true)
	check("legacy releases at cap but efficient pilot holds",not legacy.boost and improved.boost)
	check("does not ignite from neutral at cap",not driver._controls(path,player,Vector3.ZERO,heading*cap,heading,0.0,budget,false,false,false).boost)
	check("depleted budget releases thrust",not driver._controls(path,player,Vector3.ZERO,heading*cap,heading,0.0,0.01,false,false,true).boost)
	path["complete"]=false
	check("blocked corridor does not hold thrust",not driver._controls(path,player,Vector3.ZERO,heading*cap,heading,0.0,budget,false,false,true).boost)
	# Same frame, same cap, same 20 seconds; actual propulsion debits and
	# recharge, with only straight-line overspeed drag (not a full course).
	path["complete"]=true
	for id in RigFrames.ORDER:
		player.tuning=TuningStore.runtime_preset(id)
		cap=player.tuning.top_speed*player.tuning.sustain_speed_factor
		speeds.fill(cap)
		path["speeds"]=speeds
		var old := _straight(driver,path,false,cap)
		var improved_run := _straight(driver,path,true,cap)
		print("[straight ",id,"] phase5=",old," efficient=",improved_run)
		check(id+" holds at least as much mean speed without extra ignitions",float(improved_run.mean_speed)>=float(old.mean_speed)-0.1 and int(improved_run.kicks)<=int(old.kicks))
	driver.settings.efficient_propulsion=false
	# Menu must build the comparison for all three live drafts.
	var panel := TuningPanel.new()
	panel.player=player
	add_child(panel)
	check("live performance comparison exists",panel._performance.text.contains("Light") and panel._performance.text.contains("Medium") and panel._performance.text.contains("Heavy"))
	get_tree().quit(1 if fails else 0)


func _straight(driver: Driver, path: Dictionary, efficient: bool, cap: float) -> Dictionary:
	var m := player
	var dt := 1.0/60.0
	m.reset_lab_state(Transform3D.IDENTITY,cap-2.0,true)
	m.locked=false
	m.heading=Vector3.FORWARD
	m.velocity=m.heading*(cap-2.0)
	driver.settings.efficient_propulsion=efficient
	var total := 0.0
	for i in 1200:
		var budget := driver._budget(m,m.fuel,m.armor_charge)
		var cmd := driver._controls(path,m,Vector3.ZERO,m.velocity,m.heading,0.0,budget,false,false,m._hybrid_held)
		m.vector_in=driver._sector(cmd,path,m,Vector3.ZERO,m.velocity,m.heading,0.0,budget,0.0)
		m.side_cd=maxf(0.0,m.side_cd-dt)
		m._hybrid_input(dt)
		if m.speed()>m.tuning.top_speed:
			m.velocity=m.velocity.move_toward(m.heading*m.tuning.top_speed,m.tuning.overspeed_drag*dt)
		m._apply_hybrid(dt)
		m._recharge_resources(dt)
		total+=m.speed()
	return {"kicks":m.side_count,"mean_speed":snappedf(total/1200.0,0.01),"charge_spent":snappedf(m.boost_spent,0.01),"armor":snappedf(m.armor_charge,0.01)}
