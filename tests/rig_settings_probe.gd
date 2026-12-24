extends "res://tests/probe_base.gd"
## Racer motion & IK: every number is reachable, edits are live, files round-trip, the preview
## leaves the race alone. Writes only to temporary folders.
##   godot --headless --fixed-fps 60 --path . -- --pack --racers=4 --course=speedway --test=res://tests/rig_settings_probe.gd

const Settings := preload("res://scripts/racer/rig/rig_settings.gd")
## Not sliders on purpose: file name, modelled hinge.
const LEFT_OUT := ["scene", "fin_axis", "follow/kick_arms/x"]


func _leaves(d: Dictionary, prefix: String, out: Array[String]) -> void:
	for k: String in d:
		if d[k] is Dictionary:
			_leaves(d[k], prefix + k + "/", out)
		elif d[k] is Vector3 and prefix + k not in LEFT_OUT:
			for axis in ["x", "y", "z"]:
				out.append(prefix + k + "/" + axis)
		else:
			out.append(prefix + k)


func _run() -> void:
	await _frames(20)
	var s := Game.rig_settings
	# Coverage and ranges.
	var known := s.paths()
	var leaves: Array[String] = []
	_leaves(RigFrames.factory("light"), "", leaves)
	var missing := leaves.filter(func(p): return p not in known and p not in LEFT_OUT and p != "body/pilot_knee/z")
	check("every number in RigFrames has a control", missing.is_empty(), str(missing))
	check("no control points at nothing", known.all(func(p): return p in leaves))
	var outside := []
	for id in RigFrames.ORDER:
		var f := s.factory(id)
		for row in s.fields:
			if f[row[0]] < row[2] - 0.0001 or f[row[0]] > row[3] + 0.0001 or absf(snappedf(f[row[0]] - row[2], row[4]) - (f[row[0]] - row[2])) > 0.0001:
				outside.append([id, row[0], f[row[0]]])
	check("factory values sit on their sliders", outside.is_empty(), str(outside))
	for id in RigFrames.ORDER:
		check("starts at factory in tests: " + id, s.diff(id, s.factory(id)).is_empty())

	# The panel.
	DevMenu.open()
	DevMenu._open_rig_panel()
	var panel := get_tree().get_first_node_in_group("rig_panel") as RigPanel
	check("panel opens and keeps the race paused", panel.visible and Game.ui_open and not DevMenu.visible)
	check("one row per setting", panel._rows.size() == known.size())
	var at := player.global_position
	var rival_at := race.pack.rivals[0].global_position
	check("preview takes the player's place", panel.preview.active() and not player.model.visible)
	var stand: RacerModel = panel.preview.model
	var low := INF; var high := -INF; var states := {}
	for i in 60 * 14:
		await _frames(1)
		states[stand.cur] = true
		var hand: float = (stand._now["chest"].affine_inverse() * stand._now["claw_R"].origin).y
		low = minf(low, hand); high = maxf(high, hand)
	check("preview moves the arms", high - low > 0.3, "%.2f m" % (high - low))
	check("preview runs every test", states.has("skate") and states.has("boost") and states.has("brake") and states.has("air"), str(states.keys()))
	check("the race did not move", player.global_position.is_equal_approx(at) and race.pack.rivals[0].global_position.is_equal_approx(rival_at))

	# Live edits.
	panel._select_frame(0)
	var light: RacerModel = null
	for m in race.pack.rivals:
		if m.tuning.frame_id == "light": light = m.model
	panel._rows["follow/arm_damp"][0].value = 0.9
	check("slider edits the shared numbers", is_equal_approx(light.cfg["follow"]["arm_damp"], 0.9) and is_equal_approx(player.model.cfg["follow"]["arm_damp"], 0.9) and RigFrames.of("heavy")["follow"]["arm_damp"] == 0.72)
	check("factory table is untouched", RigFrames.FRAMES["light"]["follow"]["arm_damp"] != 0.9)
	check("changed row is starred", panel._rows["follow/arm_damp"][2].text.begins_with("* ") and panel._frame_select.get_item_text(0).ends_with("*"))
	check("other machines shown for comparison", panel._rows["follow/arm_damp"][3].text.contains("Heavy: 0.72"))
	check("spring summary", panel._summary.text.contains("overshoots") and RigPanel.describe_spring(2.0, 1.0).begins_with("no overshoot"))
	panel._rows["flame"][0].value = 0.5
	check("flame size reaches a machine on track", is_equal_approx(light._main_flames[0].get_meta("radius"), 0.5))
	panel._rows["move_time"][0].value = 1.4
	check("attack duration reaches a machine on track", is_equal_approx(light.moves.time_scale, 1.4))

	# Poses.
	panel._show_group(s.groups.find("Pose: Drifting"))
	await _frames(30)
	check("a pose category holds that pose", stand == panel.preview.model and stand.cur == "drift" and panel._mirror.visible)
	panel._rows["stances/drift/hR/y"][0].value = 0.6
	check("hands move together", is_equal_approx(s.value("light", "stances/drift/hL/y"), 0.6))
	panel._mirror.button_pressed = false
	panel._rows["stances/drift/hR/y"][0].value = 0.2
	check("or separately", is_equal_approx(s.value("light", "stances/drift/hL/y"), 0.6) and is_equal_approx(s.value("light", "stances/drift/hR/y"), 0.2))
	panel._show_group(s.groups.find("Pose: Spinning out"))
	await _frames(5)
	check("spin pose can be held", stand.cur == "spin")

	# Colours.
	panel._show_group(s.groups.find("Colours"))
	var rival_trim := light.mat_trim.albedo_color
	panel._edit("colors/shell", Color(0.1, 0.2, 0.9))
	panel._edit("colors/trim", Color(0.9, 0.1, 0.1))
	await _frames(2)
	check("colour reaches the machines", player.model.mat_shell.albedo_color.is_equal_approx(Color(0.1, 0.2, 0.9)) and light.mat_shell.albedo_color.is_equal_approx(Color(0.1, 0.2, 0.9)))
	check("a rival keeps its own trim", light.mat_trim.albedo_color == rival_trim and player.model.mat_trim.albedo_color.is_equal_approx(Color(0.9, 0.1, 0.1)))
	var shown := false
	for mi in player.model.find_children("*", "MeshInstance3D", true, false):
		if mi.has_meta("base_mat") and mi.get_meta("base_mat") == player.model.mat_shell:
			shown = (mi.material_override as StandardMaterial3D).albedo_color.b > 0.7
	check("and what is drawn changes with it", shown)

	# Another machine, then away again.
	panel._select_frame(2)
	await _frames(3)
	check("preview swaps to the edited machine", panel.preview.model != stand and panel.preview.model.frame_id == "heavy")
	for v in 4:
		panel.preview.set_view(v)
		await _frames(2)
	check("preview cameras", get_viewport().get_camera_3d() == panel.preview._cam)
	get_tree().root.size = Vector2i(800, 600)
	await get_tree().process_frame
	await get_tree().process_frame
	check("panel fits a small window", get_viewport().get_visible_rect().encloses(panel._panel.get_global_rect()), str(panel._panel.get_global_rect()))
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	DevMenu._input(esc)
	await _frames(2)
	check("escape resumes and puts everything back", not panel.visible and not Game.ui_open and player.model.visible and not panel.preview.active() and get_viewport().get_camera_3d() == player.rig.cam)
	DevMenu._input(esc)
	check("escape again returns to this panel", panel.visible and panel._id == "heavy")
	panel._select_frame(0)

	# Files, in temporary folders.
	var shared := TuningStore.shared_root
	var local := TuningStore.local_root
	var tag := "%d_%d" % [OS.get_process_id(), Time.get_ticks_msec()]
	TuningStore.shared_root = "res://tuning/.rig_test_" + tag
	TuningStore.local_root = "user://rig_test_" + tag
	panel._save()
	var path := Settings.shared_path("light")
	check("saves one file per machine", FileAccess.file_exists(path) and not FileAccess.file_exists(Settings.shared_path("heavy")) and panel._status.text.contains("Ready to commit"), panel._status.text)
	check("nothing left unsaved", s.diff("light", s.saved("light")).is_empty() and panel._save_all_button.disabled)
	var bytes := FileAccess.get_file_as_string(path)
	s.save("light")
	check("saving again changes nothing", FileAccess.get_file_as_string(path) == bytes)
	var kept := s.snapshot("light")
	panel._defaults()
	check("factory defaults", s.diff("light", s.factory("light")).is_empty())
	panel._revert()
	check("undo returns to the save", s.diff("light", kept).is_empty())
	panel._defaults()
	s.load_for("light", true)
	check("loads back exactly", s.diff("light", kept).is_empty(), str(s.diff("light", kept)))
	var cfg := ConfigFile.new()
	cfg.set_value("rig", "follow/arm_damp", 99.0)
	cfg.set_value("rig", "pace", "fast")
	cfg.set_value("rig", "retired", 1.0)
	TuningStore.write_config(cfg, Settings.local_path("light"))
	check("import clamps and ignores nonsense", s.import_local("light") and s.value("light", "follow/arm_damp") == 1.5 and s.value("light", "pace") == 1.0)
	s.load_for("light", false)
	check("exports: local on top of shared", s.value("light", "follow/arm_damp") == 1.5 and is_equal_approx(s.value("light", "flame"), 0.5))
	for p in [path, Settings.local_path("light")]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	for d in [TuningStore.shared_root, TuningStore.local_root]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(d))
	TuningStore.shared_root = shared
	TuningStore.local_root = local

	# Nobody can slide a machine into an explosion.
	for id in RigFrames.ORDER:
		for extreme in [2, 3]:
			for row in s.fields:
				s._write(RigFrames.of(id), row[0], row[extreme])
			panel._select_frame(RigFrames.ORDER.find(id))
			panel._show_group(0)
			await _frames(1)
			panel.preview.set_mode(1)
			var worst := 0.0
			for i in 60 * 13:
				await _frames(1)
				var m := panel.preview.model
				for part in ["claw_L", "claw_R", "skate_L", "skate_R", "chest"]:
					var o: Vector3 = m._now[part].origin
					worst = maxf(worst, o.length() if o.is_finite() else INF)
			check("%s stays in one piece with every slider at %s" % [id, "minimum" if extreme == 2 else "maximum"], worst < 12.0, "%.1f m" % worst)
		s.restore(id, s.factory(id))
	panel.close()
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit(1 if fails else 0)
