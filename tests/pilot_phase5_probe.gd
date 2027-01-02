extends "res://tests/probe_base.gd"
## Run with --course=custom_Shipyard%20%281st%20level%29 --shared-tuning.
## The additional blocker is created in this test only; no authored scene changes.
const Driver := preload("res://scripts/race/predictive_driver.gd")
const Corridor := preload("res://scripts/race/pilot_corridor.gd")
const Line := preload("res://scripts/race/racing_line.gd")

func _run() -> void:
	await _frames(5)
	var c := race.course
	var d := Driver.new(c)
	d.configure()
	var cor: Corridor = d.corridor
	var s := 1935.0
	if c.length<2200.0 or cor.limit(s)<10.0:
		check("wide section available",false)
		get_tree().quit(1)
		return
	var cap := cor.limit(s)
	var center := cor.point(s,-cap*0.45)
	var basis := Basis.looking_at(Vector3(c.forward(s).x,0,c.forward(s).z).normalized(),Vector3.UP)
	var size := Vector3(cap*1.15,6.0,11.0)
	var block := {"name":"ProbePile","position":center,"basis":basis,"size":size,"shape":0,"s":s,"r":Vector2(size.x,size.z).length()*0.5}
	# Separate fixture list, so no mutation of TrackGeometry or other pilots.
	cor.obstacles=[block]
	d.line.hazard_cache.clear()
	var hint := cor.preview(s-90.0,-cap*0.45,160.0)
	check("detect blocked incoming route and passing options",not hint.is_empty() and hint.name=="ProbePile", str(hint))
	if hint.is_empty():
		get_tree().quit(1)
		return
	check("right passing lane chosen",float(hint.lane)>0.0)
	cor.preview_hint=hint
	check("commitment survives an empty observation",cor.committed_preview(s-15.0,{},hint)==hint)
	check("commitment expires after rear clearance",cor.committed_preview(s+float(hint.span)+20.0,{},hint).is_empty())
	check("hazard commitment overrides opposing racecraft bias",cor._preferred(s,cap,-0.85)>0.0)
	var route := cor.plan(s-100.0,clampf(-12.0,-cor.limit(s-100.0),cor.limit(s-100.0)),0.0,180.0,-0.85,true)
	check("lattice has complete passing route",route.complete,str(route.offsets))
	var through := cor.lateral(s,cor.path_at(route,s))
	check("lattice follows committed side through obstacle",through>0.0,str(through))
	# Reset at the same legal checkpoint, not past the hazard. Prefer a
	# forward-clear lane and do not pick the identical slot the next time.
	var a := d.safe_reset_lane(s-58.0,player,true)
	var b := d.safe_reset_lane(s-58.0,player,true)
	check("retry selects passage-side lane",a>0.0,str(a))
	check("successive retries vary the route",absf(a-b)>0.1,"%s -> %s" % [a,b])
	# The synthetic footprint also has real physics collision.
	var body := StaticBody3D.new()
	body.collision_layer=Game.LAYER_WORLD
	body.collision_mask=0
	c.add_child(body)
	body.transform=Transform3D(basis,center+Vector3.UP*size.y*0.5)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size=size
	shape.shape=box
	body.add_child(shape)
	Game.boost_input_mode="hybrid"
	await _place(s-18.0,0.0,-cap*0.45)
	player.bot=d
	d._stall_t=0.95
	d.corridor.preview_hint=hint
	var start_p := player.global_position
	var elapsed := 0.0
	var attempted := false
	var max_lat := -cap*0.45
	while elapsed<10.0 and c.delta_s(s,player.progress_s)<28.0:
		await _frames(1)
		elapsed+=1.0/60.0
		attempted=attempted or d.escape_attempts>0
		max_lat=maxf(max_lat,cor.lateral(player.progress_s,player.global_position))
	check("real low-speed escape activated",attempted)
	check("ordinary controls move body away from blocked approach",player.global_position.distance_to(start_p)>10.0 and max_lat>0.0,"station %.2f lane %.2f" % [player.progress_s,max_lat])
	check("cleared obstacle with no destruction",c.delta_s(s,player.progress_s)>=28.0 and player.deaths==0,"elapsed %.2f station %.2f" % [elapsed,player.progress_s])
	player.bot=null
	# Advanced crest allowance must be a real, bounded road-hold comparison.
	var sample := {"start":s-50.0,"complete":true,"points":PackedVector3Array([Vector3(0,0,0),Vector3(0,6,-12),Vector3(0,0,-24)])}
	var old_mode := Game.road_mode
	Game.road_mode="hold"
	var base := d._envelope(sample.duplicate(),player,false)
	var fast := d._envelope(sample.duplicate(),player,true)
	check("advanced candidate uses real hold allowance",fast[1]>base[1])
	Game.road_mode="ballistic"
	var ballistic := d._envelope(sample.duplicate(),player,true)
	check("no hold allowance in non-hold mode",ballistic[1]<fast[1])
	Game.road_mode=old_mode
	get_tree().quit(1 if fails else 0)
