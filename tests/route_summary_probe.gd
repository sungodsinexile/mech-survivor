extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 -- --course=custom_Dry%20Dock --pack --racers=3 --test=res://tests/route_summary_probe.gd

const Recorder = preload("res://scripts/race/race_telemetry.gd")


func _row(t: float, station: float, resets := 0, validated: Variant = null) -> Array:
	var row := []
	row.resize(Recorder.COLUMNS.size())
	for key in ["time_s","station_m","resets","validated_progress_m","next_checkpoint","finished"]:
		row[Recorder.COLUMNS.find(key)] = {"time_s": t,"station_m": station,"resets": resets,
			"validated_progress_m": validated,"next_checkpoint": 3,"finished": false}[key]
	return row


func _run() -> void:
	await _frames(4)
	var recorder: Recorder = race.telemetry
	var layout := TrackLayout.new()
	layout.closed_circuit = false
	layout.geometry_version = 2
	for i in 5:
		var point := TrackPoint.new()
		point.position = Vector3(0,0,-100*i)
		point.name = "Point%d" % i
		point.segment_mode = TrackPoint.SHAPE_STRAIGHT
		point.open_ground = i == 1 or i == 3
		layout.add_child(point)
	var g := TrackGeometry.new()
	g.compile(layout)
	layout.free()
	var rows := [_row(0,80),_row(0.3,110),_row(0.4,120),_row(2.6,121),_row(2.7,210,1)]
	var report := recorder._route_summary(g,rows)
	check("unvisited stretch", report.open_ground[1].first_seen_s==null)
	check("reset past exit is not a crossing", report.open_ground[0].resets==1 and report.open_ground[0].first_exit_s==null)
	check("stall anchored at road pair",report.longest_stall.duration_s==2.2 and report.longest_stall.road_points==["Point1","Point2"])
	rows.append_array([_row(3.1,180,1),_row(3.3,205,1)])
	report = recorder._route_summary(g,rows)
	check("first arrival and successful retry",report.open_ground[0].first_seen_s==0.3 and report.open_ground[0].first_exit_s==3.3)
	report = recorder._route_summary(g,[_row(0,100,0,100.0),_row(3,150,0,101.0)])
	check("missed gate can stall validated progress while moving",report.longest_stall.duration_s==3.0)
	report = recorder._route_summary(g,[_row(0,100),_row(0.1,90)])
	check("reversing is not an exit",report.open_ground[0].first_exit_s==null and report.longest_stall==null)
	g.closed = true
	report = recorder._route_summary(g,[_row(0,398),_row(0.1,7)])
	check("finish across circuit seam",report.open_ground[1].first_exit_s==0.1)
	race.count_t = 0.05
	await _frames(20)
	var saved := recorder.export_data(race,"user://telemetry_probes")
	check("real pack exports JSON",saved.ok and race.pack!=null and race.course is AuthoredCourse)
	if saved.ok:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(saved.path))
		DirAccess.remove_absolute(saved.path)
		var summary: Dictionary = data.get("route_summary",{})
		check("one summary for every racer",summary.size()==data.racers.size() and summary.has("P1") and summary.has("AI01"))
		for record in data.racers:
			var info: Dictionary = summary.get(record.racer.id,{})
			var tail: Array = record.samples[-1]
			check("summary reflects last exported row for "+record.racer.id,
				info.get("last_time_s")==tail[data.columns.find("time_s")] and info.get("last_station_m")==tail[data.columns.find("station_m")])
	print("ROUTE SUMMARY: ",fails," failures")
	get_tree().quit(int(fails>0))
