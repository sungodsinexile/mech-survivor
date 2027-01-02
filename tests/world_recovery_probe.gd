extends "res://tests/probe_base.gd"
const PATH := "res://courses/_world_recovery_probe.tscn"
const Corridor := preload("res://scripts/race/pilot_corridor.gd")
const Options := preload("res://scripts/race/pilot_rail_options.gd")

func _run() -> void:
	if "--build" in OS.get_cmdline_user_args():
		_build()
		get_tree().quit()
		return
	await _frames(5)
	var c := race.course as AuthoredCourse
	check("world bounds course loads",c!=null and c.uses_world_bounds())
	if c==null or not c.uses_world_bounds():
		get_tree().quit(1)
		return
	if race.pack!=null:
		await _pack_recovery(c)
		get_tree().quit(1 if fails else 0)
		return
	check("absolute fall boundary ignores road height",not c.out_of_bounds(Vector3(0,40,-320),Vector3(0,10,-320)))
	check("absolute lower limit still resets",c.out_of_bounds(Vector3(0,10,-320),Vector3(0,-30,-320)))
	check("fast segment crossing thin reset box",c.out_of_bounds(Vector3(75,10,-299),Vector3(75,10,-321)))
	check("passing above reset box is legal",not c.out_of_bounds(Vector3(75,30,-299),Vector3(75,30,-321)))
	var gate := c.checkpoints[0]
	var at := c.center(gate)+Vector3(38,-25,0)
	check("off-road lower crossing earns gate",c.world_gate_crossed(at+Vector3.BACK*3,at+Vector3.FORWARD*3,gate))
	check("backward crossing never earns gate",not c.world_gate_crossed(at+Vector3.FORWARD*3,at+Vector3.BACK*3,gate))
	check("outside gate extent denied",not c.world_gate_crossed(at+Vector3(100,0,3),at+Vector3(100,0,-3),gate))
	race.state="run"
	race.count_t=0.0
	player.locked=false
	# Drop from well above the lower deck (outside the guide), not on the generated road.
	player.place_at(Transform3D(Basis.IDENTITY,Vector3(45,44,-100)))
	race._previous_position=player.global_position
	race._previous_s=player.progress_s
	var before := player.falls
	await _secs(2.5)
	check("player lands on lower off-road deck without map-out",player.grounded and player.global_position.y<20 and player.falls==before,str([player.global_position,player.falls]))
	# The real racer should record a safe, independent pose and recover there.
	check("recent recovery pose recorded",not race.safe_recovery.samples.is_empty())
	var cp := race.next_cp
	player.place_at(Transform3D(Basis.IDENTITY,Vector3(75,12,-310)))
	await _frames(5)
	check("explicit reset volume resets racer",player.falls==before+1,str(player.falls))
	check("recovery returns to lower deck, not checkpoint",player.global_position.x>35 and player.global_position.y<20,str(player.global_position))
	check("recovery did not award a checkpoint",race.next_cp==cp)
	var helper := Corridor.new(c,null)
	var options := Options.build(c,helper)
	check("rail across scanned hole accepted",options.size()==1 and options[0].crosses_hole,str(options.size()))
	if options.size()!=1:
		get_tree().quit(1)
		return
	var driver := RacePack.Predictive.new(c)
	driver.configure(RacePack.Line.new(c))
	driver.peers=[player]
	player.bot=driver
	player.place_at(c.respawn_xform(180),40.0)
	player.locked=false
	race._previous_position=player.global_position
	race._previous_s=player.progress_s
	var fall_count := player.falls
	for i in 600:
		await _frames(1)
		if player.grind_exit=="end": break
	check("AI deliberately mounts rail over hole",driver.rail_control.successes>0,str(driver.rail_control.last_reason))
	check("AI completes rail traversal and releases",player.grind_exit=="end" and player.grind_distance>210.0,str([player.grind_distance,player.grind_exit]))
	await _frames(18)
	check("AI lands on far side without reset",player.falls==fall_count and player.grounded,str([player.global_position,player.falls]))
	# Replace it with a curved rail that leaves the guide corridor, then returns.
	# Give it an explicit gate in the middle: a shortcut that misses that gate must not be selected.
	player.bot=null
	var old: GrindRail=c.grind_rails[0]
	old.free()
	var bow := GrindRail.new()
	bow.name="OffRoadRail"
	bow.curve=Curve3D.new()
	bow.curve.add_point(Vector3(0,40.12,-255),Vector3.ZERO,Vector3(0,0,-35))
	bow.curve.add_point(Vector3(36,40.12,-355),Vector3(0,0,30),Vector3(0,0,-20))
	bow.curve.add_point(Vector3(36,40.12,-405),Vector3(0,0,20),Vector3(0,0,-25))
	bow.curve.add_point(Vector3(0,40.12,-485),Vector3(0,0,25),Vector3.ZERO)
	c.add_child(bow)
	c.register_grind_rails()
	player.grind_rails.assign(c.grind_rails)
	var saved_gates := c.checkpoints.duplicate()
	c.checkpoints=PackedFloat32Array([380.0])
	var saved_width := c.data.gate_extra_width
	c.data.gate_extra_width=0.0
	check("off-road rail missing required gate rejected",Options.build(c,helper).is_empty())
	c.data.gate_extra_width=saved_width
	options=Options.build(c,helper)
	check("off-road rail through widened gate accepted",options.size()==1 and options[0].off_road,str(options.size()))
	race.next_cp=0
	race.last_cp_s=180.0
	driver=RacePack.Predictive.new(c)
	driver.configure(RacePack.Line.new(c))
	driver.peers=[player]
	player.bot=driver
	player.place_at(c.respawn_xform(180),40.0)
	player.locked=false
	race._previous_position=player.global_position
	race._previous_s=player.progress_s
	fall_count=player.falls
	for i in 600:
		await _frames(1)
		if player.grind_exit=="end": break
	check("AI physically traverses off-road rail",driver.rail_control.successes>0 and player.grind_exit=="end" and player.grind_distance>230.0,str([driver.rail_control.last_reason,player.grind_distance,player.grind_exit]))
	await _frames(18)
	check("off-road rail rejoins with no reset",player.falls==fall_count and player.grounded,str(player.global_position))
	check("physical off-road rail pass earns the required gate",race.next_cp==1,str(race.next_cp))
	c.checkpoints=saved_gates
	get_tree().quit(1 if fails else 0)

func _pack_recovery(c: AuthoredCourse) -> void:
	var rival: RacerMech=race.pack.rivals[0]
	var rec: Dictionary=race.pack.records[rival]
	race.state="run"
	race.count_t=0.0
	rival.locked=true
	rival.place_at(Transform3D(Basis.IDENTITY,Vector3(45,44,-100)))
	rec.previous_position=rival.global_position
	rec.previous_s=rival.progress_s
	var before := rival.falls
	await _secs(2.5)
	check("rival can land on lower deck without reset",rival.grounded and rival.falls==before,str(rival.global_position))
	check("rival recorded safe recovery pose",not rec.recovery.samples.is_empty())
	var cp: int=rec.cp
	rival.place_at(Transform3D(Basis.IDENTITY,Vector3(75,12,-310)))
	rec.previous_position=rival.global_position
	rec.previous_s=rival.progress_s
	await _frames(5)
	check("rival map-out uses same recent surface recovery",rival.falls==before+1 and rival.global_position.x>35 and rival.global_position.y<20,str([rival.global_position,rival.falls]))
	check("rival reset grants no gate credit",rec.cp==cp)

func _build() -> void:
	var layout := TrackLayout.new()
	layout.name="Track"
	layout.geometry_version=2
	layout.closed_circuit=false
	layout.race_to_finish=true
	layout.world_boundaries=true
	layout.world_reset_y=-20
	for z: float in [0,-300,-520,-1000]:
		var p := TrackPoint.new()
		p.name="Point"
		p.position=Vector3(0,40,z)
		p.segment_mode=TrackPoint.SHAPE_STRAIGHT
		p.road_width=60.0
		p.left_wall=0
		p.right_wall=0
		p.open_ground=z==-300
		layout.add_child(p,true)
		p.owner=layout
	_deck(layout,Vector3(0,39,-330),Vector3(60,2,60))
	_deck(layout,Vector3(0,39,-490),Vector3(60,2,60))
	_deck(layout,Vector3(45,9,-100),Vector3(25,2,100))
	var zone := TrackResetVolume.new()
	zone.name="ResetVolume"
	zone.position=Vector3(75,10,-310)
	zone.size=Vector3(10,10,2)
	layout.add_child(zone)
	zone.owner=layout
	var rail := GrindRail.new()
	rail.name="HoleCrossing"
	rail.curve=Curve3D.new()
	rail.curve.add_point(Vector3(0,40.12,-255))
	rail.curve.add_point(Vector3(0,40.12,-485))
	layout.add_child(rail)
	rail.owner=layout
	var packed := PackedScene.new()
	packed.pack(layout)
	print("fixture save: ",ResourceSaver.save(packed,PATH))
	layout.free()

func _deck(layout: TrackLayout,at: Vector3,size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name="Deck"
	body.position=at
	body.collision_layer=Game.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size=size
	cs.shape=box
	body.add_child(cs)
	layout.add_child(body,true)
	body.owner=layout
	cs.owner=layout
