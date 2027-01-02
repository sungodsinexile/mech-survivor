extends "res://tests/world_recovery_probe.gd"
## Route choice regression: real scanned Track Lab surfaces, not hand-fed scores.
const Choice := preload("res://scripts/race/pilot_route_choice.gd")
const RailPolicy := preload("res://scripts/race/pilot_rail_control.gd")
const FIXTURE := "res://courses/_route_choice_probe.tscn"

func _run() -> void:
	if "--build" in OS.get_cmdline_user_args():
		_build_fixture()
		get_tree().quit()
		return
	await _frames(5)
	var c := race.course as AuthoredCourse
	var helper := Corridor.new(c,RacePack.Line.new(c))
	var options: Array[Dictionary]=helper.environment.rail_options(helper)
	check("all three authored opportunities catalogued",options.size()==3,str(options.size()))
	for option in options:
		var s: float=option.station-75.0
		player.place_at(c.respawn_xform(s),80.0)
		player.progress_s=s
		var side: float=absf(helper.lateral(option.station,option.entry))
		var hop: bool=option.height>0.4
		var bold := Choice.compare(player,helper,option,side,hop,1.0,0.0)
		var careful := Choice.compare(player,helper,option,side,hop,1.0,3.0)
		print(option.rail.name,": ",bold," / ",careful)
		match str(option.rail.name):
			"OptionalHop":
				check("bold pilot prefers optional hop",bold.take_rail)
				check("cautious pilot prefers continuous road",not careful.take_rail and careful.other_mode=="ground")
				var control := RailPolicy.new()
				check("real policy commits for bold pilot",not control._select(player,helper,[],1.0,0.0).is_empty())
				check("real policy declines for cautious pilot",control._select(player,helper,[],1.0,3.0).is_empty())
			"DetourRail":
				check("catalogue finds continuous side deck",not option.ground_comparison.mandatory_hole and careful.other_mode=="ground")
				check("fast ground detour beats risky long rail",not careful.take_rail)
			"FlightRail":
				check("ground comparison credits feasible natural flight",bold.other_mode=="coast flight")
				check("flight estimate is finite",float(bold.other_eta)>0.0 and is_finite(float(bold.other_eta)))
	check("flat unsupported gap is not natural flight",not Choice.coast_flight(player.tuning,30,0,0,80).viable)
	check("downhill clearance is speed-dependent",Choice.coast_flight(player.tuning,30,-10,0,80).viable and not Choice.coast_flight(player.tuning,30,-10,0,20).viable)
	get_tree().quit(1 if fails else 0)

func _build_fixture() -> void:
	var layout := TrackLayout.new()
	layout.name="Track"
	layout.geometry_version=2
	layout.closed_circuit=false
	layout.race_to_finish=true
	layout.world_boundaries=true
	layout.world_reset_y=-30
	layout.gate_extra_width=35.0
	for at: Vector2 in [Vector2(0,40),Vector2(-400,40),Vector2(-620,40),Vector2(-850,40),Vector2(-940,40),Vector2(-970,30),Vector2(-1070,30),Vector2(-1400,30)]:
		var p := TrackPoint.new()
		p.name="Point"
		p.position=Vector3(0,at.y,at.x)
		p.segment_mode=TrackPoint.SHAPE_STRAIGHT
		p.road_width=60.0
		p.left_wall=0
		p.right_wall=0
		p.open_ground=at.x in [-400.0,-850.0,-940.0,-970.0]
		layout.add_child(p,true)
		p.owner=layout
	_deck(layout,Vector3(0,39,-430),Vector3(60,2,60))
	_deck(layout,Vector3(0,39,-590),Vector3(60,2,60))
	_deck(layout,Vector3(19,39,-510),Vector3(20,2,120))
	_deck(layout,Vector3(0,39,-895),Vector3(60,2,90))
	_deck(layout,Vector3(0,29,-1020),Vector3(60,2,100))
	_rail(layout,"OptionalHop",[Vector3(-5,1.15+40,-150),Vector3(-5,41.15,-255)])
	_rail(layout,"DetourRail",[Vector3(0,40.12,-355),Vector3(-36,40.12,-455),Vector3(-36,40.12,-505),Vector3(0,40.12,-585)])
	_rail(layout,"FlightRail",[Vector3(0,40.12,-805),Vector3(0,30.12,-1035)])
	var packed := PackedScene.new()
	packed.pack(layout)
	print("fixture save: ",ResourceSaver.save(packed,FIXTURE))
	layout.free()

func _rail(layout: TrackLayout,title: String,points: Array) -> void:
	var rail := GrindRail.new()
	rail.name=title
	rail.curve=Curve3D.new()
	for i in points.size():
		var before: Vector3=points[i-1] if i>0 else points[i]
		var after: Vector3=points[i+1] if i<points.size()-1 else points[i]
		var tangent: Vector3=(after-before).normalized()*20.0
		if i==0 or i==points.size()-1: tangent=Vector3.FORWARD*20.0
		rail.curve.add_point(points[i],-tangent if i>0 else Vector3.ZERO,tangent if i<points.size()-1 else Vector3.ZERO)
	layout.add_child(rail)
	rail.owner=layout
