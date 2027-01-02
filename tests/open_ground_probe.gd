extends "res://tests/probe_base.gd"
## Open ground: a stretch with no road, driven on whatever was placed there. Builds its own course,
## so nothing generated is committed:
##   godot --headless --path . -- --test=res://tests/open_ground_probe.gd --build
##   godot --headless --fixed-fps 60 --path . -- --course=custom__open_ground_probe --pack --racers=5 --shared-tuning --test=res://tests/open_ground_probe.gd
## Drop --pack to test the scan, restarts and gates. --build --clean removes the course again.
## The open stretch: a deck the lane fits on, a container-sized block on the left of it, a narrower
## deck off to the right, a 2 m drop onto a third deck, then a 30 m hole after a ramp.
const PATH := "res://courses/_open_ground_probe.tscn"


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--build" in args:
		if "--clean" in args: DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
		else: _build()
		get_tree().quit()
		return
	await _frames(6)
	var c := race.course as AuthoredCourse
	check("course loads", c != null and c.data.open_stretches.size() == 1, str(race._course_error))
	if c == null or c.ground == null:
		check("ground was read", false)
		get_tree().quit(1)
		return
	if race.pack != null: await _pack(c)
	else: await _solo(c)
	print("=== OPEN GROUND DONE: %d failures ===" % fails)
	get_tree().quit(1 if fails else 0)


func _solo(c: AuthoredCourse) -> void:
	var g := c.ground
	var s0: float = c.data.open_stretches[0].s0
	check("road stops and starts again", c.data.road_runs().size() == 2 and c.data.in_open(s0 + 100.0) and not c.data.in_open(s0 - 5.0))
	check("one hole found, 30 m", g.holes.size() == 1 and absf(g.holes[0].s1 - g.holes[0].s0 - 30.0) < 3.0, str(g.holes))
	check("height of the first deck", absf(g.height(s0 + 50.0, 0.0) - c.data.pos[c.idx(s0 + 50.0)].y) < 0.05, "%.2f" % g.height(s0 + 50.0, 0.0))
	check("height of the lower deck", absf(g.height(s0 + 250.0, 0.0) - (c.data.pos[c.idx(s0 + 250.0)].y - 2.0)) < 0.05)
	check("block is in the way", g.blocked(s0 + 40.0, -8.0, s0 + 90.0, -8.0) != "", g.blocked(s0 + 40.0, -8.0, s0 + 90.0, -8.0))
	check("beside the block is clear", g.blocked(s0 + 40.0, 8.0, s0 + 90.0, 8.0) == "", g.blocked(s0 + 40.0, 8.0, s0 + 90.0, 8.0))
	check("left of the narrow deck is a drop", g.blocked(s0 + 130.0, -10.0, s0 + 150.0, -10.0) == "no floor")
	check("narrow deck is clear", g.blocked(s0 + 130.0, 12.0, s0 + 190.0, 12.0) == "", g.blocked(s0 + 130.0, 12.0, s0 + 190.0, 12.0))
	check("dropping down is allowed", g.blocked(s0 + 195.0, 12.0, s0 + 215.0, 12.0) == "", g.blocked(s0 + 195.0, 12.0, s0 + 215.0, 12.0))
	check("climbing a 2 m step is not", g.blocked(s0 + 215.0, 12.0, s0 + 195.0, 12.0) == "step up")
	check("rivals treat the hole as a jump", c.in_gap(g.holes[0].s0 + 15.0) and not c.in_gap(s0 + 50.0))
	check("no automatic checkpoint on open ground", Array(c.checkpoints).all(func(s: float) -> bool: return not c.data.in_open(s)), str(c.checkpoints))
	# A restart anywhere along it stands on floor and stays there.
	race.count_t = 0.0
	await _frames(3)
	for at: float in [20.0, 66.0, 160.0, 230.0, g.holes[0].s0 - s0 + 20.0]:
		var falls := player.falls
		player.place_at(c.respawn_xform(s0 + at))
		await _secs(1.5)
		check("restart %d m in" % roundi(at), player.grounded and player.falls == falls and player.speed() < 3.0, "at %.0f m, y %.1f, falls %d" % [player.progress_s - s0, player.global_position.y, player.falls - falls])
	# Straying off a deck, well under it but above the kill height, is a fall in the end.
	var before := player.falls
	player.place_at(Transform3D(Basis.IDENTITY, c.data.edge(c.idx(s0 + 150.0), -0.8) + Vector3.UP))
	await _secs(3.0)
	check("missing the deck is a fall", player.falls == before + 1, str(player.falls - before))
	var gate := s0 + 230.0
	check("a gate on open ground counts on the lower floor", c.crossed_gate(gate - 2.0, gate + 1.0, c.surface_at(gate, 5.0), gate))


func _pack(c: AuthoredCourse) -> void:
	var driver: RefCounted = RacePack.Predictive.new(c)
	driver.configure(RacePack.Line.new(c))
	var peers: Array[RacerMech] = [player]
	peers.append_array(race.pack.rivals)
	driver.peers = peers
	player.bot = driver
	var s1: float = c.data.open_stretches[0].s1
	var slowest := {}
	for i in 60 * 120:
		if race.state in ["finished", "arrived"]: break
		if race.pack.finish_order.size() < race.pack.rivals.size() and player.progress_s > c.finish_s - 90.0: player.velocity = Vector3(0, player.velocity.y, 0)
		for m in peers:
			if c.data.in_open(m.progress_s): slowest[m.name] = minf(slowest.get(m.name, INF), m.kmh())
		await _frames(1)
	for m in race.pack.rivals:
		var rec: Dictionary = race.pack.records[m]
		check("%s gets across and finishes" % m.name, float(rec.finish) > 0.0, "%.1f s, resets %d, falls %d, hits %d, slowest on open ground %d km/h, at %.0f of %.0f" % [rec.finish, rec.resets, m.falls, m.crashes, roundi(slowest.get(m.name, 0.0)), m.progress_s, s1])


func _build() -> void:
	var layout := TrackEdit.new_layout(TrackEdit.TrackType.A_TO_B, "Open ground probe")
	var size := TrackEdit.PieceSize.new()
	size.length = 400.0
	TrackEdit.add_piece(layout, TrackEdit.points_of(layout)[-1], 0, size).apply_to(layout)
	var last := TrackEdit.points_of(layout)[-1]
	size.length = 400.0
	TrackEdit.add_piece(layout, last, TrackEdit.OPEN_PIECE, size).apply_to(layout)
	var after := TrackEdit.points_of(layout)[-1]
	after.position.y -= 6.0
	size.length = 600.0
	TrackEdit.add_piece(layout, after, 0, size).apply_to(layout)
	for p in TrackEdit.points_of(layout): p.position.y += 40.0
	last.custom_grade = true
	after.custom_grade = true
	last.grade_percent = 0.0
	# Hold the lane level over the decks, then let it come down to the landing.
	TrackEdit.split(layout, last, [0.9]).apply_to(layout)
	var held := TrackEdit.points_of(layout)[TrackEdit.points_of(layout).find(last) + 1]
	held.position.y = last.position.y
	held.custom_grade = true
	held.grade_percent = 0.0
	var forward := TrackPathV2.flat(after.position - last.position).normalized()
	var right := forward.cross(Vector3.UP)
	var basis := Basis.looking_at(forward)
	var deck := func(from: float, to: float, side: float, wide: float, top: float, tall := 1.0, slope := 0.0) -> void:
		var body := StaticBody3D.new()
		body.name = "Deck"
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(wide, tall, to - from)
		shape.shape = box
		body.add_child(shape)
		layout.add_child(body, true)
		body.owner = layout
		shape.owner = layout
		body.transform = Transform3D(basis * Basis(Vector3.RIGHT, atan(slope)), last.position + forward * (from + to) * 0.5 + right * side + Vector3.UP * (top - tall * 0.5))
	deck.call(0.0, 120.0, 0.0, 44.0, 0.0)
	deck.call(60.0, 72.0, -8.0, 12.0, 6.0, 6.0)
	deck.call(120.0, 200.0, 12.0, 18.0, 0.0)
	deck.call(200.0, 330.0, 0.0, 44.0, -2.0)
	deck.call(329.0, 370.0, 0.0, 44.0, 0.0, 1.0, 0.10)
	layout.geometry = TrackGeometry.new()
	layout.geometry.compile(layout)
	var packed := PackedScene.new()
	packed.pack(layout)
	print("build: ", error_string(ResourceSaver.save(packed, PATH)), " ", layout.geometry.length, " m ", layout.geometry.errors, layout.geometry.solo_errors, layout.geometry.pack_errors, layout.geometry.warnings)
	print("id: ", TrackCatalog.id_for(PATH))
	layout.free()
