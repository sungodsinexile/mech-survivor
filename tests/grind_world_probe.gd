extends "res://tests/probe_base.gd"
## Real freeform race: no rail-position or velocity writes during the run.
## --ground-line begins on the alternate ground lane for a separate control.
## --course=freeform_grinding_works --test=res://tests/grind_world_probe.gd --shared-tuning

class Cruise:
	func drive(_m: RacerMech) -> Dictionary:
		return {"throttle":1.0}

func _run() -> void:
	await _frames(5)
	check("Grinding Works loads and catalog discovers layout", race.course is FreeformCourse and FreeformCatalog.ids().has("freeform_grinding_works"))
	if not race.course is FreeformCourse:
		get_tree().quit(1)
		return
	var c := race.course as FreeformCourse
	check("three nested authored rails registered", c.grind_rails.size()==3 and player.grind_rails==c.grind_rails, str(c.grind_rails.size()))
	check("grid and resets clear", race.state!="finished", race.state)
	check("rail world transforms preserve curve", c.grind_rails.size()==3 and c.grind_rails[0].point_at(0).distance_to(Vector3(0,0.23,-110))<0.02)
	for rail in c.grind_rails:
		var beam := rail.get_node_or_null("_GeneratedBeam") as MeshInstance3D
		check("generated beam for "+rail.name, beam!=null and beam.mesh.get_surface_count()==3 and beam.owner==null and rail.usable())
	if race.pack!=null:
		check("rivals share the same rail registrations", race.pack.rivals.size()>0 and race.pack.rivals.all(func(m): return m.grind_rails==c.grind_rails))
		get_tree().quit(1 if fails else 0)
		return
	# Verify resource-local curves and deferred visual rebuild in a real scene.
	var prefab := preload("res://kits/macro/grind_rail.tscn")
	var a := prefab.instantiate() as GrindRail
	var b := prefab.instantiate() as GrindRail
	add_child(a)
	add_child(b)
	var original := b.length_m()
	a.curve.set_point_position(1,Vector3(0,0.23,-140))
	await _frames(2)
	check("instance curve edits rebuild contact and beam independently", absf(a.length_m()-140.0)<0.1 and absf(b.length_m()-original)<0.1 and a.get_node("_GeneratedBeam").mesh.get_aabb().size.z>139.0)
	# Auto mode is derived, not destructive: manual handles and original
	# points remain editable and sibling prefab instances stay independent.
	a.curve.set_point_position(1,Vector3(0,0.23,-45))
	a.curve.add_point(Vector3(45,8,-85))
	a.curve.add_point(Vector3(45,8,-175),Vector3(0,0,5))
	await _frames(2)
	var manual_length := a.length_m()
	var manual_knots := a.curve.point_count
	var manual_handle := a.curve.get_point_in(3)
	var knot := a.curve.get_point_position(1)
	var manual_station := a.curve.get_closest_offset(knot)
	var corner_angle := a.tangent_at(manual_station-1.0).angle_to(a.tangent_at(manual_station+1.0))
	a.auto_smooth=true
	await _frames(2)
	var smooth_station := a._travel_curve.get_closest_offset(knot)
	var smooth_angle := a.tangent_at(smooth_station-1.0).angle_to(a.tangent_at(smooth_station+1.0))
	check("auto smooth retains authored path and manual handles", a.curve.point_count==manual_knots and a.curve.get_point_in(3)==manual_handle and b.length_m()==original and a._travel_curve!=a.curve)
	check("smooth spline passes through knot and rounds heading", a.point_at(smooth_station).distance_to(a.to_global(knot))<0.05 and smooth_angle<corner_angle*0.5, str([corner_angle,smooth_angle]))
	check("smooth endpoints unchanged", a.point_at(0).distance_to(a.to_global(a.curve.get_point_position(0)))<0.02 and a.point_at(a.length_m()).distance_to(a.to_global(a.curve.get_point_position(3)))<0.02 and a.usable())
	var q := a.point_at(smooth_station-7.0)
	var tangent := a.tangent_at(smooth_station-7.0)
	var hit := a.capture(q-tangent*2.0,q+tangent*0.3,tangent*90.0)
	check("capture follows generated spline rather than control polygon", not hit.is_empty() and a.point_at(hit.station).distance_to(q+tangent*0.3)<a.capture_radius)
	var vertices: PackedVector3Array = a.get_node("_GeneratedBeam").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var nearest := INF
	for v in vertices:
		nearest=minf(nearest,a.to_global(v).distance_to(q))
	check("generated beam follows smooth trajectory", nearest<1.0, str(nearest))
	var smooth_length := a.length_m()
	a.smooth_strength=0.3
	await _frames(2)
	check("smooth strength rebuilds same editable curve", absf(a.length_m()-smooth_length)>0.01 and a.curve.point_count==manual_knots)
	# Editing a knot while the mode is enabled regenerates the real path.
	var original_end := a.curve.get_point_position(3)
	a.curve.set_point_position(3,original_end+Vector3(0,2,-12))
	await _frames(2)
	check("live point edit rebuilds auto-smoothed endpoint", a.point_at(a.length_m()).distance_to(a.to_global(original_end+Vector3(0,2,-12)))<0.02)
	a.curve.set_point_position(3,original_end)
	a.auto_smooth=false
	await _frames(2)
	check("toggle restores exact manual curve", a._travel_curve==a.curve and absf(a.length_m()-manual_length)<0.001)
	b.auto_smooth=true
	await _frames(2)
	check("two-point smooth rail stays straight", absf(b.length_m()-original)<0.01 and b.point_at(original*0.5).distance_to(b.to_global(Vector3(0,0.23,-50)))<0.01)
	a.scale=Vector3(2,1,1)
	check("scaled path cannot register", not a.usable())
	a.queue_free()
	b.queue_free()
	# Run the actual level from its authored start. The first rail sweeps right
	# to the ramp; the second starts at the deck and crosses above containers.
	# Optional actual gameplay regression with auto-smoothed world rails.
	if "--smooth-rails" in OS.get_cmdline_user_args():
		for rail in c.grind_rails:
			rail.auto_smooth=true
		await _frames(2)
	var ground_line := "--ground-line" in OS.get_cmdline_user_args()
	if ground_line:
		var xf := c.start_transform
		xf.origin.x = -32.0
		player.place_at(xf)
		race._previous_position = player.global_position
	player.bot=Cruise.new()
	var visited := {}
	var last_rail := ""
	for i in 2100:
		await _frames(1)
		if player.grinding():
			var id := str(player.grind_rail.name)
			visited[id]=true
			if id!=last_rail:
				print("[world grind] mounted ",id," at ",player.global_position," speed ",player.speed())
				last_rail=id
		if race.state in ["arrived","finished"]:
			break
	if ground_line:
		check("alternate ground lane completes without rail", visited.is_empty() and player.grind_mounts==0 and player.falls==0 and player.crashes==0, str(visited))
	else:
		check("real run mounts low approach", visited.has("Approach"), str(visited))
		check("real run mounts elevated route", visited.has("Descending"), str([player.global_position,player.grind_mounts,player.grind_exit, player.crashes,player.falls]))
	check("real run passes gates and finishes", race.state in ["arrived","finished"] and race.next_cp==3, str([race.state,race.next_cp,player.global_position,player.falls]))
	check("telemetry records rail states", race.telemetry.metadata.get("schema_version")==9 and race.telemetry.metadata.get("grind_rails",[]).size()==3 and race.telemetry.racers[0].samples[-1].size()==race.telemetry.COLUMNS.size())
	var column: int = race.telemetry.COLUMNS.find("grinding")
	check("telemetry correctly records rail usage", race.telemetry.racers[0].samples.any(func(row):return row[column]) != ground_line)
	print("[world grind] result ", race.run_t, "s mounts ", player.grind_mounts, " distance ", player.grind_distance, " falls ", player.falls)
	get_tree().quit(1 if fails else 0)
