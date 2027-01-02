extends "res://tests/probe_base.gd"
## Things that move: the motion itself, the race clock, what the dock reports, and racers meeting them.
##   godot --headless --fixed-fps 60 --path . -- --course=speedway --test=res://tests/mover_probe.gd

const FAR := Vector3(6000, 500, 6000)


func _run() -> void:
	await _frames(4)
	_motion()
	_spin()
	_rules()
	_reports()
	await _clock()
	await _racers()
	get_tree().quit(1 if fails else 0)


func _slide(from: Vector3, to: Vector3, speed := 4.0, pause := 0.5, ease_time := 1.0) -> Mover:
	return Mover.from_settings({"movement": Mover.Movement.SLIDE, "from_offset": from, "to_offset": to, "speed": speed, "pause": pause, "ease_time": ease_time})


func _motion() -> void:
	var m := _slide(Vector3(-20, 0, 0), Vector3(20, 3, 0))
	var cycle := m.cycle_time()
	check("starts at one end", m.slide_offset(0.0).is_equal_approx(m.from_offset))
	check("reaches the other end", m.slide_offset(m.crossing_time() + 0.1).is_equal_approx(m.to_offset))
	check("comes back", m.slide_offset(cycle).is_equal_approx(m.from_offset))
	var fastest := 0.0
	var jerk := 0.0
	var before := 0.0
	for i in int(cycle * 60.0) + 60:
		var v := (m.slide_offset((i + 1) / 60.0) - m.slide_offset(i / 60.0)).length() * 60.0
		fastest = maxf(fastest, v)
		jerk = maxf(jerk, absf(v - before))
		before = v
	check("cruises at the speed asked for", absf(fastest - 4.0) < 0.02, "%.2f m/s" % fastest)
	check("no sudden jumps in speed", jerk < 0.1, "%.3f" % jerk)
	m.start_at = 0.5
	check("start point shifts the whole cycle", m.slide_offset(0.0).is_equal_approx(m.to_offset))
	m.ease_time = 0.0
	m.start_at = 0.0
	check("no easing still reaches both ends", m.slide_offset(m.crossing_time()).is_equal_approx(m.to_offset))
	var still := _slide(Vector3.ZERO, Vector3.ZERO)
	check("both ends together stands still", still.slide_offset(12.3) == Vector3.ZERO and still.cycle_time() == 0.0)
	var short := _slide(Vector3.ZERO, Vector3(1, 0, 0), 50.0, 0.0, 3.0)
	check("a very short slide is still smooth", short.slide_offset(short.crossing_time()).is_equal_approx(Vector3(1, 0, 0)))
	for each in [m, still, short]: each.free()


func _spin() -> void:
	var m := Mover.from_settings({"movement": Mover.Movement.SPIN, "axis": 0, "turn_speed": 90.0})
	var rest := Transform3D(Basis(Vector3.UP, 0.4).scaled_local(Vector3(5, 6.5, 2)), Vector3(3, 4, 5))
	var quarter := m.pose_at(1.0, rest)
	check("a turned piece keeps its size", quarter.basis.get_scale().is_equal_approx(Vector3(5, 6.5, 2)), str(quarter.basis.get_scale()))
	check("a turned piece stays put", quarter.origin == rest.origin)
	check("quarter turn", absf(rest.basis.z.normalized().dot(quarter.basis.z.normalized())) < 0.001)
	check("full turn comes round", m.pose_at(4.0, rest).is_equal_approx(rest))
	m.free()


func _rules() -> void:
	var point := TrackPoint.new()
	check("road can't move", Mover.problem_with(point) != "")
	var box := StaticBody3D.new()
	check("objects can", Mover.problem_with(box) == "")
	var m := Mover.new()
	box.add_child(m)
	check("one Mover each", Mover.problem_with(box) != "" and Mover.problem_with(box, m) == "")
	var inside := Node3D.new()
	box.add_child(inside)
	check("things in a moving group count as moving", Mover.moves(inside) and not Mover.moves(point))
	point.free()
	box.free()


## A straight track with one obstacle, compiled with and without a Mover.
func _reports() -> void:
	var layout: TrackLayout = load("res://courses/lab_v2_open_pad.tscn").instantiate()
	var g := TrackGeometry.new()
	g.compile(layout)
	var plain := g.fingerprint
	var i := g.n / 2
	var width := g.widths[i]
	var group := Node3D.new()
	layout.add_child(group)
	group.position = g.pos[i] + Vector3.UP * 0.5
	var body := StaticBody3D.new()
	group.add_child(body)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(10, 10, 10)
	shape.position.y = 5.0
	body.add_child(shape)
	var again := TrackGeometry.new()
	again.compile(layout)
	check("scenery alone keeps old records", again.fingerprint == plain)
	var m := Mover.new()
	group.add_child(m)
	var ends := TrackEdit.across_road(g, layout, m)
	m.from_offset = ends.from
	m.to_offset = ends.to
	check("across the road goes edge to edge", absf(m.distance() - (width - 10.0)) <= 1.0, "%.1f m on a %.0f m road" % [m.distance(), width])
	var report := TrackEdit.mover_report(g, layout, m)
	check("report sees it on the road", report.over and report.shut_for == 0.0)
	check("open road is right at an edge and in the middle", absf(report.widest - (width - 10.0)) < 1.5 and absf(report.narrowest - (width - 10.0) * 0.5) < 3.0, "%.1f to %.1f m" % [report.narrowest, report.widest])
	group.position.y += 6.0
	report = TrackEdit.mover_report(g, layout, m)
	check("report says when machines fit underneath", report.clear > TrackEdit.MACHINE_HEIGHT and TrackEdit.describe_mover(g, layout, m).contains("underneath"), "%.1f m" % report.clear)
	again = TrackGeometry.new()
	again.compile(layout)
	check("something that moves starts new records", again.fingerprint != plain)
	layout.free()


func _solid(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Game.LAYER_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	race.course.add_child(body)
	body.global_position = at
	return body


func _clock() -> void:
	var body := _solid(Vector3(2, 2, 2), FAR + Vector3(0, 50, 0))
	var m := _slide(Vector3.ZERO, Vector3(40, 0, 0))
	body.add_child(m)
	race.course.register_movers()
	check("race finds it", race.course.movers.has(m) and m.driven)
	race.state = "countdown"
	race.count_t = 1.0
	await _frames(20)
	check("waits for the start", body.position.is_equal_approx(m.rest.origin))
	race.count_t = 0.01
	await _frames(120)
	check("follows the race clock", body.position.is_equal_approx(m.rest.origin + m.slide_offset(race.run_t)), "%.2f s" % race.run_t)
	Game.ui_open = true
	await _frames(2)
	var held := body.position
	await _frames(30)
	check("stops while paused", body.position == held)
	Game.ui_open = false
	body.free()
	race.course.register_movers()


func _racers() -> void:
	race.set_physics_process(false)
	player.course = null
	player.locked = false
	player.set_physics_process(true)
	var ground := _solid(Vector3(600, 2, 600), FAR + Vector3.DOWN)
	# Parked in the way.
	var body := _solid(Vector3(6, 8, 6), FAR + Vector3(-20, 4, 0))
	var m := _slide(Vector3.ZERO, Vector3(40, 0, 0), 4.0, 0.0, 0.5)
	body.add_child(m)
	player.place_at(Transform3D(Basis.IDENTITY, FAR + Vector3.UP * 0.1), 0.0)
	var overlap := 0.0
	for i in 600:
		await get_tree().physics_frame
		overlap = maxf(overlap, (body.position.x + 3.0) - (player.position.x - 1.2))
	check("pushes a parked racer along", player.position.x > FAR.x + 15.0 and overlap < 0.5, "moved %.1f m, sank in %.2f m" % [player.position.x - FAR.x, overlap])
	check("being pushed costs no armor", is_equal_approx(player.armor_charge, player.tuning.armor_max))
	body.free()
	# Driving into one costs the same as driving into a wall.
	body = _solid(Vector3(40, 8, 6), FAR + Vector3(0, 4, -60))
	m = _slide(Vector3(-5, 0, 0), Vector3(5, 0, 0))
	body.add_child(m)
	player.place_at(Transform3D(Basis.IDENTITY, FAR + Vector3.UP * 0.1), 70.0)
	var through := false
	for i in 120:
		await get_tree().physics_frame
		through = through or player.position.z < body.position.z
	check("driving into one is a real hit", player.armor_charge < player.tuning.armor_max - 0.1 or player.crashes > 0, "armor %.2f of %.2f" % [player.armor_charge, player.tuning.armor_max])
	check("fast racers don't pass through", not through)
	body.free()
	player.end_race_recovery()   # the hit above may have wrecked it
	player.locked = false
	player.set_physics_process(true)
	# Standing on one.
	for move: Array in [["sideways", Vector3(30, 0, 0)], ["up", Vector3(0, 20, 0)]]:
		body = _solid(Vector3(30, 2, 30), FAR + Vector3(100, 20, 0))
		m = _slide(Vector3.ZERO, move[1], 5.0, 0.0, 1.0)
		body.add_child(m)
		player.place_at(Transform3D(Basis.IDENTITY, body.position + Vector3.UP * 1.1), 0.0)
		var slipped := 0.0
		for i in int(m.crossing_time() * 60.0):
			await get_tree().physics_frame
			var off := player.position - body.position
			slipped = maxf(slipped, Vector2(off.x, off.z).length())
		var gap := player.position.y - body.position.y - 1.0
		check("racer is alive and on it, moving " + move[0], player.is_alive() and player.grounded)
		check("carries a racer standing on it, moving " + move[0], slipped < 3.0 and absf(gap) < 0.6, "slid %.2f m, height %.2f m" % [slipped, gap])
		body.free()
	# Turning under a racer near the edge.
	body = _solid(Vector3(30, 2, 30), FAR + Vector3(100, 20, 0))
	m = Mover.from_settings({"movement": Mover.Movement.SPIN, "axis": 0, "turn_speed": 45.0})
	body.add_child(m)
	player.place_at(Transform3D(Basis.IDENTITY, body.position + Vector3(8, 1.1, 0)), 0.0)
	await _frames(120)
	var arm := player.position - body.position
	check("a turntable carries a racer round", player.grounded and absf(Vector2(arm.x, arm.z).length() - 8.0) < 2.5 and Vector2(arm.x, arm.z).angle_to(Vector2(8, 0)) > 1.0, "%.1f m out, turned %.0f°" % [Vector2(arm.x, arm.z).length(), rad_to_deg(Vector2(arm.x, arm.z).angle_to(Vector2(8, 0)))])
	body.free()
	# A rail on a moving object.
	body = _solid(Vector3(2, 2, 2), FAR + Vector3(0, 30, 300))
	var rail := GrindRail.new()
	rail.curve = Curve3D.new()
	rail.curve.add_point(Vector3.ZERO)
	rail.curve.add_point(Vector3(0, 0, -200))
	body.add_child(rail)
	m = _slide(Vector3.ZERO, Vector3(20, 0, 0), 5.0, 0.0, 1.0)
	body.add_child(m)
	player.grind_rails.assign([rail])
	player.place_at(Transform3D(Basis.IDENTITY, rail.global_position + Vector3(0, 0.05, -5)), 50.0)
	var rode := 0
	var off_rail := 0.0
	for i in 150:
		await get_tree().physics_frame
		if player.grinding():
			rode += 1
			off_rail = maxf(off_rail, player.position.distance_to(rail.point_at(player.grind_station)))
	check("a rail on a moving object can be ridden", rode > 60 and off_rail < 0.5, "%d ticks, %.2f m off" % [rode, off_rail])
	player.grind_rails.clear()
	body.free()
	ground.free()
