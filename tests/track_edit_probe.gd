extends "res://tests/probe_base.gd"
## Track Lab editing operations, without the editor: templates, pieces, splitting, arcs, deleting,
## closing a loop, gates and subfolders. Then the loaded A to B rules.

const TOLERANCE := 0.75


func _compiled(layout: TrackLayout) -> TrackGeometry:
	var g := TrackGeometry.new()
	g.compile(layout)
	layout.geometry = g
	return g


func _apply(layout: TrackLayout, change: TrackEdit.Change) -> TrackGeometry:
	if change.problem.is_empty(): change.apply_to(layout)
	else: print("    problem: ", change.problem)
	return _compiled(layout)


## Largest distance from any sample of `a` to the nearest sample of `b`, seen from above.
func _plan_difference(a: TrackGeometry, b: TrackGeometry) -> float:
	var worst := 0.0
	for i in range(0, a.n, 5):
		var best := INF
		for p in b.pos: best = minf(best, TrackPathV2.flat(p - a.pos[i]).length_squared())
		worst = maxf(worst, sqrt(best))
	return worst


func _no_sharp_joins(g: TrackGeometry) -> bool:
	return not g.warnings.any(func(w: String) -> bool: return w.begins_with("Sharp"))


func _world_checkpoint() -> void:
	var layout := TrackLayout.new()
	layout.geometry_version=2
	layout.closed_circuit=false
	layout.race_to_finish=true
	layout.world_boundaries=true
	for i in 4:
		var point := TrackPoint.new()
		point.position=Vector3(0,0,-250*i)
		point.road_width=360.0
		point.open_ground=i==1
		layout.add_child(point)
	var gate := TrackMarker.new()
	gate.position=Vector3(60,0,-350)
	layout.add_child(gate)
	var legacy := _compiled(layout)
	gate.gate_width=24
	check("inactive opening does not change ghosts",legacy.fingerprint==_compiled(layout).fingerprint)
	gate.custom_gate=true
	gate.gate_above=12
	gate.gate_below=2
	gate.gate_yaw=30
	gate.restart_side=60
	var g := _compiled(layout)
	check("wide open lane with an independent world gate",g.errors.is_empty() and g.solo_errors.is_empty() and g.pack_errors.is_empty() and g.widths[g.idx(350)]==360.0 and g.custom_gates.size()==1,str(g.errors+g.solo_errors+g.pack_errors))
	if not g.custom_gates.is_empty():
		var c := AuthoredCourse.new()
		c.data=g
		var station := g.checkpoints[0]
		var side := Vector3.RIGHT.rotated(Vector3.UP,deg_to_rad(30))
		var advance := Vector3.FORWARD.rotated(Vector3.UP,deg_to_rad(30))*40
		var edge := gate.position+side*11.0
		check("angled high-speed forward crossing",c.world_gate_crossed(edge-advance,edge+advance,station))
		check("reverse crossing rejected",not c.world_gate_crossed(edge+advance,edge-advance,station))
		for offset in [side*2,Vector3.UP*13,Vector3.DOWN*3]:
			var outside: Vector3 = edge+offset
			check("outside opening only crosses infinite plane",not c.world_gate_crossed(outside-advance,outside+advance,station) and c.world_gate_crossed(outside-advance,outside+advance,station,false))
		c._sample()
		c.ground=LaneFloor.new(g)
		var cells := PackedByteArray()
		cells.resize(4*7)
		var heights := PackedFloat32Array()
		heights.resize(cells.size())
		c.ground.stretches.append({"s0":300.0,"s1":450.0,"rows":4,"cols":7,"step":50.0,"y":heights,"state":cells,"route":[4,4,4,4]})
		check("open restart preference and rival stagger",is_equal_approx(c.respawn_xform(station).origin.x,60.0) and is_equal_approx(c.respawn_beside(station,6.0).origin.x,66.0))
		check("open scan reports fallback",TrackEdit.describe_open(c.ground,station).contains("Fallback"))
		check("manual gates alone by default",g.checkpoints.size()==1 and c.ground.open_checkpoints().is_empty())
		layout.hybrid_checkpoints=true
		layout.checkpoint_spacing=100
		var hybrid := _compiled(layout)
		check("hybrid keeps custom gate and inserts road gates",hybrid.checkpoints.has(station) and hybrid.checkpoints.size()>1 and hybrid.custom_gates.has(hybrid.idx(station)) and hybrid.solo_errors.is_empty(),str(hybrid.checkpoints))
		c.ground.geometry=hybrid
		check("hybrid finds an open restart away from the pinned gate",c.ground.open_checkpoints()==PackedFloat32Array([440.0]),str(c.ground.open_checkpoints()))
		c.ground.holes.append({"s0":480.0,"s1":495.0})
		check("no automatic restart on a jump approach",c.ground.open_checkpoints().is_empty())
		c.ground.holes.clear()
		cells.fill(LaneFloor.NOTHING)
		check("no automatic restart over missing floor",c.ground.open_checkpoints().is_empty())
		c.ground.geometry=g
		layout.hybrid_checkpoints=false
		layout.checkpoint_spacing=120
		check("missing restart floor reported",TrackEdit.describe_open(c.ground,station).contains("No clear reset"))
		gate.restart_side=15
		check("restart preference invalidates previous ghost",g.fingerprint!=_compiled(layout).fingerprint)
		c.free()
	gate.gate_width=0
	check("zero width rejected",not _compiled(layout).solo_errors.is_empty())
	layout.free()


func _run() -> void:
	_world_checkpoint()
	await _frames(2)
	for type in 3:
		var layout := TrackEdit.new_layout(type, "Template")
		var g := _compiled(layout)
		var ready := g.solo_errors.is_empty() and g.pack_errors.is_empty() if type < 2 else g.section_errors.is_empty()
		check("new %s is ready to drive" % TrackEdit.TRACK_TYPE_NAMES[type], g.errors.is_empty() and ready and g.warnings.is_empty() and TrackEdit.type_of(layout) == type, "%.0f m %s" % [g.length, str(g.errors + g.warnings + g.solo_errors + g.pack_errors)])
		layout.free()

	var layout := TrackEdit.new_layout(TrackEdit.TrackType.A_TO_B, "Edit")
	var g := _compiled(layout)
	check("A to B has start, ordered checkpoints and a finish", g.start_s < g.checkpoints[0] and g.checkpoints[-1] < g.finish_s and g.finish_s < g.length, "%s" % str([g.start_s, g.checkpoints, g.finish_s]))
	var size := TrackEdit.PieceSize.new()
	size.climb = -8.0
	for piece in TrackEdit.PIECES.size():
		var before := g.length
		g = _apply(layout, TrackEdit.add_piece(layout, TrackEdit.points_of(layout)[-1], piece, size))
		check("%s extends the end smoothly" % TrackEdit.PIECES[piece], g.errors.is_empty() and g.length > before + 50.0 and _no_sharp_joins(g), str(g.errors + g.warnings))

	# Inserting in the middle keeps the shape of everything after it.
	var points := TrackEdit.points_of(layout)
	var box := TrackBlocker.new()
	box.name = "Box"
	box.position = g.pos[g.idx(g.length - 60.0)]
	layout.add_child(box)
	var spans := []
	for i in range(3, points.size() - 1): spans.append(points[i].position.distance_to(points[i + 1].position))
	var last_box_gap := box.position.distance_to(points[-1].position)
	g = _apply(layout, TrackEdit.add_piece(layout, points[2], 1, size))
	var after_spans := []
	for i in range(3, points.size() - 1): after_spans.append(points[i].position.distance_to(points[i + 1].position))
	var rigid := true
	for i in spans.size(): rigid = rigid and absf(spans[i] - after_spans[i]) < 0.01
	check("a piece in the middle carries the rest along unchanged", rigid and _no_sharp_joins(g) and g.errors.is_empty(), str(g.errors + g.warnings))
	check("obstacles further along move with their road", absf(box.position.distance_to(points[-1].position) - last_box_gap) < 0.01 and g.blockers.size() == 1)

	# Splitting never moves the road sideways.
	for shape in 4:
		var road := TrackEdit.new_layout(TrackEdit.TrackType.A_TO_B, "Split")
		var pts := TrackEdit.points_of(road)
		pts[3].position += Vector3(40, 0, 15)   # so an arc or curve here has to bend
		pts[2].segment_mode = TrackPoint.SHAPE_STRAIGHT
		for point in pts: point.road_width = 14.0
		var whole := _apply(road, TrackEdit.set_shape(road, pts[2], shape))
		check("a %s starts out valid" % TrackPoint.SHAPE_NAMES[shape].to_lower(), whole.errors.is_empty() and pts[2].segment_mode == shape, str(whole.errors))
		var cut := _apply(road, TrackEdit.split(road, pts[2], [0.25, 0.5, 0.75]))
		var moved := _plan_difference(whole, cut)
		check("splitting a %s keeps its route" % TrackPoint.SHAPE_NAMES[shape].to_lower(), cut.errors.is_empty() and TrackEdit.points_of(road).size() == 9 and moved < (3.0 if shape == 0 else TOLERANCE), "%.2f m" % moved)
		if shape == TrackPoint.SHAPE_ARC:
			var added := TrackEdit.points_of(road).slice(3, 6)
			var doomed: Array[TrackPoint] = []
			doomed.assign(added)
			var joined := _apply(road, TrackEdit.delete_points(road, doomed))
			check("deleting the points between two arcs restores the arc", _plan_difference(whole, joined) < TOLERANCE)
		road.free()

	# Dragging any point must leave a road you can still drive.
	for type in 2:
		var road := TrackEdit.new_layout(type, "Drag")
		var broken := []
		for point in TrackEdit.points_of(road):
			for push: Vector3 in [Vector3(25, 0, 0), Vector3(-25, 5, 0), Vector3(0, -5, 25), Vector3(20, 10, -20)]:
				point.position += push
				var dragged := _compiled(road)
				if not dragged.errors.is_empty() or not _no_sharp_joins(dragged): broken.append([point.name, push, dragged.errors, dragged.warnings])
				point.position -= push
		check("dragging any point of a new %s keeps it drivable" % TrackEdit.TRACK_TYPE_NAMES[type].to_lower(), broken.is_empty(), str(broken))
		road.free()

	# Exact arc with and without carrying the rest.
	points = TrackEdit.points_of(layout)
	var tail := points[-1].position.distance_to(points[-3].position)
	g = _apply(layout, TrackEdit.set_arc(layout, points[1], 200.0, -45.0, true))
	check("exact arc has the radius and angle asked for", absf(TrackEdit.arc_radius(points[1], points[2]) - 200.0) < 0.05 and points[1].arc_angle_deg == -45.0)
	check("exact arc carries the rest smoothly", absf(points[-1].position.distance_to(points[-3].position) - tail) < 0.01 and _no_sharp_joins(g), str(g.warnings))
	for kind in 3:
		var road := TrackEdit.new_layout(TrackEdit.TrackType.A_TO_B, "Reshape")
		var reshaped := _apply(road, TrackEdit.reshape(road, TrackEdit.points_of(road)[4], kind, 8.0, 8.0))
		check("%s keeps the road valid and smooth" % ["sweeper", "chicane", "crest"][kind], reshaped.errors.is_empty() and _no_sharp_joins(reshaped), str(reshaped.errors + reshaped.warnings))
		road.free()
	layout.free()

	# A to B road, closed into a circuit.
	layout = TrackEdit.new_layout(TrackEdit.TrackType.TEST_ROAD, "Loop")
	_apply(layout, TrackEdit.set_type(layout, TrackEdit.TrackType.A_TO_B))
	size.climb = 0.0
	size.angle_deg = 90.0
	size.radius = 120.0
	for piece in [1, 0, 1, 0]:
		_apply(layout, TrackEdit.add_piece(layout, TrackEdit.points_of(layout)[-1], piece, size))
	g = _apply(layout, TrackEdit.close_loop(layout))
	check("closing the loop gives a smooth, raceable circuit", g.closed and g.errors.is_empty() and g.solo_errors.is_empty() and _no_sharp_joins(g) and g.finish_s < 0.0, str(g.errors + g.solo_errors + g.warnings))
	var circuit_points := TrackEdit.points_of(layout)
	g = _apply(layout, TrackEdit.add_point_at(layout, circuit_points[0], circuit_points[0].position.lerp(circuit_points[1].position, 0.5) + Vector3(12, 0, 0)))
	check("a point clicked into a circuit bends it smoothly", g.errors.is_empty() and _no_sharp_joins(g) and TrackEdit.points_of(layout).size() == circuit_points.size() + 1, str(g.errors + g.warnings))
	var clash := TrackEdit.new_layout(TrackEdit.TrackType.TEST_ROAD, "Clash")
	var clash_change := TrackEdit.close_loop(clash)
	check("an impossible loop is refused with a reason", not clash_change.problem.is_empty(), clash_change.problem)
	clash.free()
	var drawn := TrackEdit.new_layout(TrackEdit.TrackType.A_TO_B, "Drawn")
	for step: Vector3 in [Vector3(200, 0, -120), Vector3(420, 0, -60), Vector3(600, 0, -260)]:
		var end := TrackEdit.points_of(drawn)[-1]
		var ahead := TrackEdit.heading_at(TrackEdit.points_of(drawn), TrackEdit.points_of(drawn).size() - 1, false)
		var sideways := ahead.cross(Vector3.UP) * (step.z + 150.0)
		g = _apply(drawn, TrackEdit.add_point_at(drawn, end, end.position + ahead * 180.0 + sideways))
	check("points drawn past the end join without kinks", g.errors.is_empty() and _no_sharp_joins(g) and TrackEdit.points_of(drawn).size() == 9, str(g.errors + g.warnings))
	drawn.free()
	check("pieces explain why they refuse a circuit", not TrackEdit.add_piece(layout, TrackEdit.points_of(layout)[0], 0, size).problem.is_empty())
	g = _apply(layout, TrackEdit.set_type(layout, TrackEdit.TrackType.A_TO_B))
	check("a circuit opens back up into an A to B race", not g.closed and g.finish_s > 0.0 and g.solo_errors.is_empty(), str(g.solo_errors))

	# Gates and obstacles.
	g = _apply(layout, TrackEdit.place_item(layout, TrackEdit.Item.FINISH, 700.0, 0.0, 4.0))
	g = _apply(layout, TrackEdit.place_item(layout, TrackEdit.Item.FINISH, 800.0, 0.0, 4.0))
	check("placing the finish again moves it", absf(g.finish_s - 800.0) < 1.0 and layout.get_children().filter(func(n: Node) -> bool: return n is TrackMarker).size() == 1)
	for item in [TrackEdit.Item.BOX, TrackEdit.Item.CYLINDER, TrackEdit.Item.SLALOM, TrackEdit.Item.CHICAGO_BOX]:
		var count := g.blockers.size()
		g = _apply(layout, TrackEdit.place_item(layout, item, 300.0 + 20.0 * item, 6.0, 4.0))
		check("%s stands on the road" % TrackEdit.ITEM_NAMES[item], g.errors.is_empty() and g.blockers.size() == count + [1, 1, 3, 5][item], str(g.errors))
	var over := g.pos[g.idx(500.0)] + g.right[g.idx(500.0)] * 5.0
	var hit := TrackEdit.road_under_ray(g, over + Vector3(30, 80, 20), (over - (over + Vector3(30, 80, 20))).normalized())
	check("a click finds the right spot on the road", not hit.is_empty() and absf(hit.s - 500.0) < 2.0 and absf(hit.sideways - 5.0) < 0.3, str(hit))
	g.begin_section_at(600.0, 50.0)
	check("driving from a point runs to the finish", g.section_start == 600.0 and g.section_end == g.finish_s and g.section_errors.is_empty(), str(g.section_errors))

	# Gaps.
	var nested_course := g
	var jump := TrackEdit.new_layout(TrackEdit.TrackType.A_TO_B, "Jump")
	size = TrackEdit.PieceSize.new()
	g = _apply(jump, TrackEdit.add_piece(jump, TrackEdit.points_of(jump)[-1], TrackEdit.GAP_PIECE, size))
	var gap: Dictionary = g.gaps[0] if not g.gaps.is_empty() else {}
	check("gap piece makes one hole of the size asked for", g.errors.is_empty() and g.gaps.size() == 1 and absf(gap.s1 - gap.s0 - 40.0) < 0.1 and absf(gap.lip_y - gap.landing_y - 5.0) < 0.01, str(g.errors) + str(gap))
	var lip := g.idx(gap.s0 - 1.0)
	check("the lip keeps its ramp angle", absf(rad_to_deg(asin(g.tangents[lip].y)) - 8.0) < 0.8, "%.1f°" % rad_to_deg(asin(g.tangents[lip].y)))
	check("no road over the hole", g.road_runs().size() == 2 and g.pos[g.road_runs()[0].y].distance_to(g.pos[lip]) < 2.5 and TrackEdit.road_under_ray(g, g.pos[g.idx(gap.s0 + 20.0)] + Vector3.UP * 60, Vector3.DOWN).is_empty())
	check("no checkpoint where a restart can't make the jump", Array(g.checkpoints).all(func(s: float) -> bool: return not g.near_gap(s)) and not g.checkpoints.is_empty(), str(g.checkpoints))
	check("the finish stays clear of the landing", g.finish_s >= gap.s1 + 59.0, "%.0f, landing at %.0f" % [g.finish_s, gap.s1])
	check("a gap A to B can still hold a pack", g.solo_errors.is_empty() and g.pack_errors.is_empty(), str(g.solo_errors + g.pack_errors))
	points = TrackEdit.points_of(jump)
	var last_before := points[-1].position
	g = _apply(jump, TrackEdit.set_gap(jump, points[gap.point], 70.0, 20.0, true))
	check("changing a gap carries the rest along", absf(g.gaps[0].s1 - g.gaps[0].s0 - 70.0) < 0.1 and points[-1].position.distance_to(last_before) > 25.0 and g.errors.is_empty())
	check("points can't be added inside a gap", not TrackEdit.split(jump, points[gap.point]).problem.is_empty())
	g = _apply(jump, TrackEdit.set_gap(jump, points[gap.point], 70.0, -40.0, true))
	check("an impossible gap is refused by name", g.errors.any(func(e: String) -> bool: return e.contains("can't be cleared")), str(g.errors))
	_apply(jump, TrackEdit.set_gap(jump, points[gap.point], 70.0, 20.0, true))
	var no_longer: Array[TrackPoint] = [points[gap.point]]
	g = _apply(jump, TrackEdit.delete_points(jump, no_longer))
	check("deleting the lip closes the hole", g.gaps.is_empty() and g.errors.is_empty(), str(g.errors))
	jump.free()
	# A circuit with a gap in the stretch that crosses the lap seam.
	jump = TrackEdit.new_layout(TrackEdit.TrackType.CIRCUIT, "Seam")
	points = TrackEdit.points_of(jump)
	g = _apply(jump, TrackEdit.split(jump, points[2], [0.4, 0.6]))
	points = TrackEdit.points_of(jump)
	points[3].segment_mode = TrackPoint.SHAPE_GAP
	points[3].custom_grade = true
	points[3].grade_percent = 14.0
	points[4].position.y -= 3.0
	g = _compiled(jump)
	check("a circuit can have a gap", g.errors.is_empty() and g.road_runs().size() == 1 and g.road_runs()[0].y > g.n and g.solo_errors.is_empty(), str(g.errors + g.solo_errors) + str(g.road_runs()))
	jump.free()

	# Courses in subfolders are found and keep safe IDs.
	var folder := "res://courses/_track_probe_folder/"
	DirAccess.make_dir_recursive_absolute(folder)
	var packed := PackedScene.new()
	packed.pack(layout)
	var path := folder + "Nested Track.tscn"
	ResourceSaver.save(packed, path)
	var id := TrackCatalog.id_for(path)
	check("a course in a subfolder is listed and loads", TrackCatalog.path_for(id) == path and TrackCatalog.ids().has(id) and not id.contains("/") and TrackCatalog.compile(id).fingerprint == nested_course.fingerprint, id)
	check("nested course menu label", TrackCatalog.menu_title(id) == layout.display_name + " — _track_probe_folder/Nested Track")
	layout.display_name = 'Dry "Dock" — 試走'
	packed.pack(layout)
	ResourceSaver.save(packed, path)
	check("text label matches saved course", TrackCatalog._text_title(FileAccess.open(path, FileAccess.READ)) == layout.display_name)
	check("course rename refreshes menu", TrackCatalog.title(id) == layout.display_name)
	var scenery := Node3D.new()
	packed.pack(scenery)
	scenery.free()
	var other := folder + "Scenery.tscn"
	ResourceSaver.save(packed, other)
	check("ordinary scenery is excluded", not TrackCatalog.ids().has(TrackCatalog.id_for(other)))
	DirAccess.remove_absolute(other)
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)
	layout.free()
	print("=== TRACK EDIT DONE: %d failures ===" % fails)
	get_tree().quit(1 if fails else 0)
