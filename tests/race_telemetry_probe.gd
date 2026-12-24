extends "res://tests/probe_base.gd"

func _drive_for(frames: int) -> void:
	for i in frames:
		var direction := race.course.forward(player.progress_s+20.0)
		var angle := player.heading.signed_angle_to(direction, Vector3.UP)
		Input.action_press("steer_left", clampf(angle*3.0, 0.0, 1.0))
		Input.action_press("steer_right", clampf(-angle*3.0, 0.0, 1.0))
		await _frames(1)

func _read(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	return JSON.parse_string(f.get_as_text()) if f != null else {}

func _run() -> void:
	await _frames(4)
	var t = race.telemetry
	check("empty recorder before GO", not t.started() and not t.export_data(race).ok)
	# Use the real menu in a race, including its pause and save buttons.
	DevMenu.open()
	check("save button disabled before GO", DevMenu._telemetry_save.disabled)
	DevMenu.close()
	race.count_t = 0.05
	Input.action_press("throttle")
	await _drive_for(185)
	check("started automatically", t.started())
	var expected := 1 + (race.pack.rivals.size() if race.pack != null else 0)
	check("all entrants captured", t.racers.size() == expected)
	DevMenu.open()
	await _frames(4)
	var pause_t := race.run_t
	var pause_rows: int = t.row_count
	await _frames(30)
	check("pause freezes time and samples", race.run_t == pause_t and t.row_count == pause_rows)
	check("save button enabled", not DevMenu._telemetry_save.disabled)
	var dir := ProjectSettings.globalize_path(t.DIRECTORY)
	var before := DirAccess.get_files_at(dir)
	DevMenu._telemetry_save.pressed.emit()
	var files := DirAccess.get_files_at(dir)
	check("menu writes JSON", files.size() > 0)
	var latest := ""
	for f in files:
		if f.ends_with(".json") and not f in before: latest = f
	check("export created a new file", not latest.is_empty())
	var report := _read(dir.path_join(latest))
	check("valid export metadata", report.get("metadata", {}).get("course_id", "") == Game.course_id)
	check("every racer represented in file", report.get("racers", []).size() == expected)
	if not report.has("columns"):
		get_tree().quit(1)
		return
	var cols: Array = report.columns
	var valid := true
	for entry in report.racers:
		var last := -1.0
		for sample in entry.samples:
			valid = valid and sample.size() == cols.size() and float(sample[0]) >= last
			last = sample[0]
	check("all samples conform to schema, times monotonic", valid)
	var p: Array = report.racers[0].samples
	var full: float = 0.0
	for row in p: full += float(row[cols.find("full_throttle_s")])
	check("player input integrated across intervals", full > 2.5, "full throttle %.3f s" % full)
	check("player moved", float(p[-1][cols.find("station_m")]) != float(p[0][cols.find("station_m")]))
	check("snapshot includes unsampled tail", absf(float(p[-1][0])-pause_t)<0.002)
	if race.pack != null:
		var bot: Array = report.racers[1].samples
		check("rival issued real commands", bot.any(func(row): return float(row[cols.find("mean_throttle")]) > 0.2))
		check("rival planner evidence", bot.any(func(row): return float(row[cols.find("ai_plans")]) > 0.0))
	check("live tuning snapshot", report.settings_history.size() == 1 and report.settings_history[0].values.frames.has("P1"))
	# Editing while paused must record the new parameters on resume.
	player.tuning.coast_drag += 0.5
	DevMenu.close()
	await _drive_for(67)
	check("resumed recording", t.row_count > pause_rows and race.run_t > pause_t)
	check("tuning change captured on resume", t.settings_history.size() == 2)
	player.fell.emit()
	await _frames(8)
	check("reset event recorded", t.events.any(func(e): return e.type == "reset" and e.racer == "P1"))
	DevMenu.open()
	await _frames(2)
	var second: Dictionary = t.export_data(race, dir)
	check("second export succeeds and keeps history", second.ok and second.path != dir.path_join(latest))
	if second.ok:
		var after := _read(second.path)
		check("second snapshot longer", after.racers[0].samples.size() > p.size())
		check("reset count in samples", int(after.racers[0].samples[-1][cols.find("resets")]) == 1)
		print("[telemetry probe] ", second.path, " rows=", t.row_count, " bytes=", FileAccess.open(second.path, FileAccess.READ).get_length())
	if race.course.finish_s >= 0.0 and not race.course is AuthoredCourse:
		DevMenu.close()
		# Exercise the actual terminal race tick without waiting a full descent.
		race.next_cp = race.course.checkpoints.size()
		player.place_at(race.course.respawn_xform(race.course.finish_s), 30.0)
		await _frames(3)
		check("actual terminal tick finishes race", race.state in ["finished", "arrived"])
		DevMenu.open()
		var terminal: Dictionary = t.export_data(race, dir)
		if terminal.ok:
			var final := _read(terminal.path)
			check("finish captured in export", bool(final.racers[0].samples[-1][cols.find("finished")]))
		else:
			check("terminal export", false)
	Input.action_release("throttle")
	Input.action_release("steer_left")
	Input.action_release("steer_right")
	get_tree().quit(1 if fails else 0)
