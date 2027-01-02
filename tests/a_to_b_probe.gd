extends "res://tests/probe_base.gd"
## Races a Track Lab A to B course from start to finish, solo or as a pack. Builds its own
## course first if asked, so nothing generated is committed:
##   godot --headless --path . -- --test=res://tests/a_to_b_probe.gd --build
##   godot --headless --fixed-fps 60 --path . -- --course=custom__track_probe_ab --pack --racers=5 --shared-tuning --test=res://tests/a_to_b_probe.gd
## Drop --pack for the solo run. Add --gaps to --build for two jumps and a 90 m cliff.
## --build --clean removes the course again.
const PATH := "res://courses/_track_probe_ab.tscn"


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--build" in args:
		if "--clean" in args: DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
		else: _build()
		get_tree().quit()
		return
	await _frames(4)
	var c := race.course
	check("loaded as a full A to B race, not a section", c is AuthoredCourse and c.finish_s > c.start_s and not race.section_test)
	var pack_wanted := "--pack" in args
	check("race format is the one asked for", (race.pack != null) == pack_wanted, "" if race.pack == null else "%d machines" % (race.pack.rivals.size() + 1))
	# The player drives the same policy as the rivals.
	var driver: RefCounted = RacePack.Predictive.new(c)
	driver.configure(RacePack.Line.new(c))
	var peers: Array[RacerMech] = [player]
	if race.pack != null: peers.append_array(race.pack.rivals)
	driver.peers = peers
	player.bot = driver
	for i in 60 * 240:
		if race.state in ["finished", "arrived"]: break
		if race.pack != null:
			# Wait before the line until every rival is home, so all of them get to finish.
			var waiting: bool = race.pack.finish_order.size() < race.pack.rivals.size() and player.progress_s > c.finish_s - 90.0
			if waiting: player.velocity = Vector3(0, player.velocity.y, 0)
		await _frames(1)
	check("player reaches the finish through every checkpoint", race.state in ["finished", "arrived"] and race.next_cp == c.checkpoints.size(), "%s %.1f s, %d of %d checkpoints, falls %d, at %.0f of %.0f m" % [race.state, race.lap_t, race.next_cp, c.checkpoints.size(), player.falls, player.progress_s, c.finish_s])
	if race.pack != null:
		for m in race.pack.rivals:
			var rec: Dictionary = race.pack.records[m]
			check("%s finishes" % m.name, float(rec["finish"]) > 0.0 and int(rec["cp"]) == c.checkpoints.size(), "%.1f s, resets %d, falls %d" % [rec["finish"], rec["resets"], m.falls])
	else:
		await _secs(6.0)
		check("machine stops on the road after the finish", player.speed() < 1.0 and player.falls == 0 and player.progress_s < c.length - 1.0, "%.0f m past the line, %.0f m of road" % [player.progress_s - c.finish_s, c.length - c.finish_s])
	print("=== A TO B DONE: %d failures ===" % fails)
	get_tree().quit(1 if fails else 0)


func _add_gap(layout: TrackLayout, size: TrackEdit.PieceSize, width: float, drop: float, ramp: float) -> void:
	size.gap_width = width
	size.gap_drop = drop
	size.ramp_deg = ramp
	TrackEdit.add_piece(layout, TrackEdit.points_of(layout)[-1], 0, size).apply_to(layout)
	TrackEdit.add_piece(layout, TrackEdit.points_of(layout)[-1], TrackEdit.GAP_PIECE, size).apply_to(layout)


## Straights, both turns, an S-bend, a hill, rollers and obstacles over about 3 km downhill.
func _build() -> void:
	var layout := TrackEdit.new_layout(TrackEdit.TrackType.A_TO_B, "A to B probe")
	var size := TrackEdit.PieceSize.new()
	size.climb = -12.0
	size.length = 300.0
	size.hill_height = 3.0
	if "--gaps" in OS.get_cmdline_user_args():
		_add_gap(layout, size, 30.0, 3.0, 8.0)
		_add_gap(layout, size, 60.0, 14.0, 8.0)
		_add_gap(layout, size, 40.0, 90.0, 0.0)
	for piece in [5, 1, 0, 3, 4, 2, 0]: TrackEdit.add_piece(layout, TrackEdit.points_of(layout)[-1], piece, size).apply_to(layout)
	layout.geometry = TrackGeometry.new()
	layout.geometry.compile(layout)
	TrackEdit.place_item(layout, TrackEdit.Item.SLALOM, 460.0, 6.0, 4.0).apply_to(layout)
	var packed := PackedScene.new()
	packed.pack(layout)
	print("build: ", error_string(ResourceSaver.save(packed, PATH)), " ", layout.geometry.length, " m ", layout.geometry.errors)
	layout.free()
