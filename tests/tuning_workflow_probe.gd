extends "res://tests/probe_base.gd"
## Tests save/load/migration at isolated roots, never writes the developer's actual settings.
## godot --headless --fixed-fps 60 --path . -- --technical --test=res://tests/tuning_workflow_probe.gd --shared-tuning

func _run() -> void:
	await _frames(3)
	var prior_shared := TuningStore.shared_root
	var prior_local := TuningStore.local_root
	var suffix := str(OS.get_process_id()) + "_" + str(Time.get_ticks_msec())
	TuningStore.shared_root = "res://tuning/.workflow_test_" + suffix
	TuningStore.local_root = "user://workflow_test_" + suffix
	var created: Array[String] = []
	var factory := FrameStats.preset("light")
	var local := TuningStore.local_path_for(factory)
	var shared := TuningStore.shared_path_for(factory)
	check("development save destination is inside project", TuningStore.path_for(factory) == shared and shared.begins_with("res://tuning/"))
	check("legacy filename preserved", local.ends_with("tuning_momentum_light.cfg"))
	var old := ConfigFile.new()
	old.set_value("tuning", "side_delta_v", 27.0)
	old.set_value("meta", "saved_at", "old")
	check("legacy fixture writes", TuningStore.write_config(old, local) == OK)
	created.append(local)
	var original_legacy := FileAccess.get_file_as_string(local)
	var fallback := FrameStats.preset("light")
	TuningStore.load_for(fallback, true)
	check("old local tune loads if shared file absent", fallback.side_delta_v == 27.0 and not FileAccess.file_exists(shared))
	var factory_only := FrameStats.preset("light")
	TuningStore.load_for(factory_only, true, true)
	check("shared-only tests do not load private fallback", factory_only.side_delta_v == factory.side_delta_v)
	fallback.side_cooldown = 0.55
	check("save full shared snapshot", TuningStore.save(fallback)["ok"])
	created.append(shared)
	var report := TuningStore.local_file("tuning_report.txt")
	created.append(report)
	var cfg := ConfigFile.new()
	check("snapshot contains every exported tuning value", cfg.load(shared) == OK and cfg.get_section_keys("tuning").size() == TuningStore.props(fallback).size() and not cfg.has_section("meta"))
	var bytes := FileAccess.get_file_as_string(shared)
	check("identical save produces identical file", TuningStore.save(fallback)["ok"] and FileAccess.get_file_as_string(shared) == bytes)
	fallback.side_delta_v = 23.0
	check("changed save replaces existing snapshot", TuningStore.save(fallback)["ok"] and FileAccess.get_file_as_string(shared) != bytes)
	var loaded := FrameStats.preset("light")
	TuningStore.load_for(loaded, true)
	check("shared snapshot wins over old local tune", loaded.side_delta_v == 23.0 and is_equal_approx(loaded.side_cooldown, 0.55))
	var imported := TuningStore.import_local(loaded)
	check("explicit import gets old tune without overwriting shared or local", imported != null and imported.get("side_delta_v") == 27.0 and FileAccess.get_file_as_string(local) == original_legacy and loaded.side_delta_v == 23.0)
	var exported := FrameStats.preset("light")
	TuningStore.load_for(exported, false)
	check("export loads shared defaults then personal overrides", exported.side_delta_v == 27.0 and is_equal_approx(exported.side_cooldown, 0.55))
	var other := FrameStats.preset("heavy")
	TuningStore.load_for(other, true)
	check("light tune cannot change Heavy", other.side_delta_v == FrameStats.preset("heavy").side_delta_v and TuningStore.shared_path_for(other) != shared)
	var use_shared := TuningStore.shared_test()
	var fresh := TuningStore.runtime_preset("light")
	check("runtime preset honors requested test source", fresh.side_delta_v == (23.0 if use_shared else factory.side_delta_v))
	# Actual pack spawn: each rival loads the same per-frame source as the player.
	var pack := RacePack.new()
	race.add_child(pack)
	pack.setup(race)
	var matching := true
	for rival in pack.rivals:
		var expected := TuningStore.runtime_preset(rival.tuning.frame_id)
		matching = matching and TuningStore.diff(rival.tuning, expected).is_empty()
	check("all spawned rivals use same per-frame runtime source", pack.rivals.size() == 4 and matching)
	pack.queue_free()
	# Exercise the actual menu Save/Undo/Import path with isolated roots.
	var panel := get_tree().get_first_node_in_group("tuning_panel") as TuningPanel
	panel._copy_from(loaded)
	panel._save()
	check("frame UI saves to shared path and clears unsaved flags", panel._status.text.contains("Ready to commit") and TuningStore.diff(player.tuning, panel._saved).is_empty())
	player.tuning.side_delta_v = 30.0
	panel._revert()
	check("Undo restores last saved frame snapshot", player.tuning.side_delta_v == 23.0)
	panel._import_local()
	check("frame import changes live values without writing", player.tuning.side_delta_v == 27.0 and TuningStore.import_local(player.tuning).get("side_delta_v") == 27.0)
	var reload := FrameStats.preset("light")
	TuningStore.load_for(reload, true)
	check("shared remains unchanged until Save", reload.side_delta_v == 23.0)
	panel._defaults()
	check("factory reset distinct from saved", TuningStore.diff(player.tuning).is_empty())
	panel._revert()
	check("Undo after factory reset restores saved values", player.tuning.side_delta_v == 23.0)
	# Independent editor targets and batch save use separate paths and snapshots.
	panel._select_edit_frame(1)
	var medium_value := FrameStats.preset("medium").accel + 2.0
	panel._rows["accel"].value = medium_value
	panel._select_edit_frame(2)
	var heavy_value := FrameStats.preset("heavy").accel + 3.0
	panel._rows["accel"].value = heavy_value
	check("two off-frame drafts do not alter driven frame", player.tuning.side_delta_v == 23.0 and Game.frame_drafts.has("medium") and Game.frame_drafts.has("heavy"))
	panel._save_all()
	for id in ["medium", "heavy"]:
		var frame := FrameStats.preset(id)
		var path := TuningStore.shared_path_for(frame)
		created.append(path)
		TuningStore.load_for(frame, true)
		check("batch save separate "+id+" snapshot", frame.accel == (medium_value if id == "medium" else heavy_value) and not Game.frame_drafts.has(id))
	panel._select_edit_frame(0)
	# Resource migration preserves old absolute costs and equalizes starting regeneration.
	var legacy_resource := ConfigFile.new()
	legacy_resource.set_value("tuning", "fuel_max", 3.0)
	legacy_resource.set_value("tuning", "resource_recharge", 0.06)
	legacy_resource.set_value("tuning", "armor_recharge", 0.025)
	legacy_resource.set_value("tuning", "impact_cost", 0.2)
	legacy_resource.set_value("tuning", "grind_cost", 0.04)
	var legacy_path := TuningStore.local_file("legacy_resource.cfg")
	created.append(legacy_path)
	check("resource legacy fixture writes", TuningStore.write_config(legacy_resource, legacy_path) == OK)
	var converted := FrameStats.preset("light")
	TuningStore.apply_file(converted, legacy_path)
	check("legacy resource fractions convert to absolute units with independent armor", is_equal_approx(converted.energy_recharge_rate, 0.18) and is_equal_approx(converted.armor_recharge_rate, 0.18) and is_equal_approx(converted.impact_charge_cost, 0.6) and is_equal_approx(converted.grind_charge_cost, 0.12) and converted.armor_max == factory.armor_max)
	legacy_resource.set_value("tuning", "armor_recharge_rate", 0.3)
	legacy_resource.set_value("tuning", "impact_charge_cost", 0.4)
	TuningStore.write_config(legacy_resource, legacy_path)
	TuningStore.apply_file(converted, legacy_path)
	check("explicit new absolute fields win over legacy fields", is_equal_approx(converted.armor_recharge_rate, 0.3) and is_equal_approx(converted.impact_charge_cost, 0.4))
	# Camera settings and historical fov_high migration.
	var camera = Game.camera_settings
	var original_camera: Dictionary = camera.snapshot()
	var camera_old := ConfigFile.new()
	camera_old.set_value("camera", "fov_low", 80.0)
	camera_old.set_value("camera", "fov_high", 100.0)
	camera_old.set_value("camera", "mode", 2)
	check("camera legacy fixture writes", TuningStore.write_config(camera_old, camera.local_path()) == OK)
	created.append(camera.local_path())
	camera.load_for(true)
	check("camera legacy FOV migration works", camera.number("fov_low") == 80.0 and camera.number("fov_boost") == 20.0 and camera.mode == 2)
	camera.values["fov_low"] = 75.0
	camera.values["spring_stiffness"] = 190.0
	check("camera shared snapshot saves", camera.save() == OK)
	created.append(camera.shared_path())
	var camera_bytes := FileAccess.get_file_as_string(camera.shared_path())
	check("camera deterministic re-save", camera.save() == OK and camera_bytes == FileAccess.get_file_as_string(camera.shared_path()))
	camera.load_for(true)
	check("camera shared file wins over local", camera.number("fov_low") == 75.0 and camera.number("spring_stiffness") == 190.0)
	camera.load_for(false)
	check("export camera local overlay keeps shared non-overridden values", camera.number("fov_low") == 80.0 and camera.number("spring_stiffness") == 190.0)
	DevMenu._open_camera_panel()
	var cp := get_tree().get_first_node_in_group("camera_panel")
	cp._import_local()
	check("camera import is view-only until saved", camera.number("fov_low") == 80.0 and camera.number("spring_stiffness") == 160.0 and FileAccess.get_file_as_string(camera.shared_path()) == camera_bytes)
	cp._save()
	check("camera menu publishes and clears dirty state", cp._status.text.contains("Ready to commit") and cp._changes.text == "No unsaved changes")
	camera.values["fov_low"] = 90.0
	cp._revert()
	check("camera Undo restores saved snapshot", camera.number("fov_low") == 80.0)
	cp.close()
	camera.restore_snapshot(original_camera)
	# Experiment choices have their own explicit shared/local snapshot.
	var experiment_shared := TuningStore.shared_file("experiments.cfg")
	var experiment_local := TuningStore.local_file("experiments.cfg")
	Game.boost_input_mode = "hybrid"
	Game.contact_mode = "blade"
	Game.ranged_enabled = true
	Game.ranged_mode = "assisted"
	Game.ai_ranged_enabled = true
	Game.road_mode = "snap"
	Game.lab_active_recovery = false
	Game.lab_air_alignment = false
	Game.start_energy_empty = true
	Game.armor_active_only = true
	Game.boost_recharge_scale = 0.35
	var experiment_snapshot := Game.experiment_snapshot()
	DevMenu.open()
	check("experiment menu reports unsaved choices without writing", DevMenu._experiment_status.text.begins_with("Unsaved") and not FileAccess.file_exists(experiment_shared))
	DevMenu._experiment_save.pressed.emit()
	created.append(experiment_shared)
	check("experiment menu saves to shared path", FileAccess.file_exists(experiment_shared) and DevMenu._experiment_status.text.contains("ready to commit"))
	var experiment_bytes := FileAccess.get_file_as_string(experiment_shared)
	Game.boost_input_mode = "buttons"
	Game.contact_mode = "enhanced"
	Game.ranged_enabled = false
	Game.ranged_mode = "precision"
	Game.ai_ranged_enabled = false
	Game.road_mode = "hold"
	Game.lab_active_recovery = true
	Game.lab_air_alignment = true
	Game.start_energy_empty = false
	Game.armor_active_only = false
	Game.boost_recharge_scale = 1.0
	Game.load_experiment_defaults(true)
	check("all experiment choices reload", Game.experiment_snapshot() == experiment_snapshot)
	check("experiment save is deterministic", Game.save_experiment_defaults() == OK and FileAccess.get_file_as_string(experiment_shared) == experiment_bytes)
	var experiment_override := ConfigFile.new()
	experiment_override.set_value("experiments", "boost_input_mode", "vector")
	experiment_override.set_value("experiments", "road_mode", "retired")
	experiment_override.set_value("experiments", "contact_mode", 1)
	experiment_override.set_value("experiments", "lab_active_recovery", true)
	experiment_override.set_value("experiments", "lab_air_alignment", "invalid")
	check("local experiment fixture writes", TuningStore.write_config(experiment_override, experiment_local) == OK)
	created.append(experiment_local)
	Game.load_experiment_defaults(true)
	check("editor prefers shared experiment settings", Game.experiment_snapshot() == experiment_snapshot)
	Game.load_experiment_defaults(false)
	check("export overlays valid fields and ignores invalid choices", Game.boost_input_mode == "vector" and Game.road_mode == "snap" and Game.contact_mode == "blade" and Game.lab_active_recovery and not Game.lab_air_alignment)
	Game.load_experiment_defaults(false, true)
	check("shared-only probes ignore local experiment overrides", Game.experiment_snapshot() == experiment_snapshot)
	DevMenu.open()
	check("menu reflects restored experiment choices", DevMenu._selectors["boost_input"].selected == 2 and DevMenu._selectors["road"].selected == 1 and DevMenu._selectors["contact"].selected == 1)
	check("menu reflects ranged experiment choices", DevMenu._selectors["ranged"].selected == 1 and DevMenu._selectors["ranged_mode"].selected == 1 and DevMenu._selectors["ai_ranged"].selected == 1)
	check("menu reflects resource experiments", DevMenu._selectors["starting_energy"].selected == 1 and DevMenu._selectors["armor_propulsion"].selected == 1 and is_equal_approx(DevMenu._boost_recharge.value, 0.35))
	check("lab preferences do not change race player flags", player.active_recovery and player.air_alignment_rate > 0.0)
	DevMenu.close()
	# Visuals use the same storage policy but do not modify camera or frame settings.
	Game.style = Game.STYLE_HAZE_INK
	Game.palette = 3
	Game.ink_mode = Game.INK_HAND_DRAWN
	Game.hud_opacity = 0.5
	Game.ink_settings["near_width"] = 2.1
	Game.ink_settings["threshold"] = 0.025
	Game.fx_settings.set_number("dust_amount", 0.3)
	Game.fx_settings.set_on("sparks", false)
	DevMenu._save_visual_defaults()
	var visuals_shared := TuningStore.shared_file("visuals.cfg")
	var visuals_local := TuningStore.local_file("visuals.cfg")
	created.append(visuals_shared)
	check("Visuals menu saves shared defaults", FileAccess.file_exists(visuals_shared) and DevMenu._visual_status.text.contains("ready to commit"))
	var visual_bytes := FileAccess.get_file_as_string(visuals_shared)
	Game.palette = 4
	Game.hud_opacity = 0.9
	Game.fx_settings.reset_defaults()
	Game.reset_ink_settings()
	Game.load_visual_defaults(true)
	check("visual defaults restore all saved choices", Game.style == Game.STYLE_HAZE_INK and Game.palette == 3 and Game.ink_mode == Game.INK_HAND_DRAWN and Game.charge_hud == "center" and is_equal_approx(Game.hud_opacity, 0.5))
	check("ink settings restore", is_equal_approx(Game.ink_settings["near_width"], 2.1))
	check("effect sliders and switches are saved and restored", is_equal_approx(Game.fx_settings.number("dust_amount"), 0.3) and not Game.fx_settings.on("sparks"))
	check("visual saves are deterministic", Game.save_visual_defaults() == OK and FileAccess.get_file_as_string(visuals_shared) == visual_bytes)
	var visual_override := ConfigFile.new()
	visual_override.set_value("visuals", "palette", "SALT PAN")
	visual_override.set_value("visuals", "style", "removed style")
	visual_override.set_value("visuals", "ink", 999)
	visual_override.set_value("visuals", "charge_hud", "corner")
	visual_override.set_value("visuals", "hud_opacity", 0.8)
	visual_override.set_value("hand_drawn_ink", "near_width", 999.0)
	visual_override.set_value("hand_drawn_ink", "threshold", "broken")
	visual_override.set_value("effects", "dust_amount", 99.0)
	visual_override.set_value("effects", "dust_size", "broken")
	check("local visual fixture writes", TuningStore.write_config(visual_override, visuals_local) == OK)
	created.append(visuals_local)
	Game.load_visual_defaults(true)
	check("editor prefers shared visuals", Game.palette == 3 and is_equal_approx(Game.hud_opacity, 0.5))
	Game.load_visual_defaults(false)
	check("export overlays valid local visual fields; ignores invalid ones", Game.palette == 4 and Game.style == Game.STYLE_HAZE_INK and Game.ink_mode == Game.INK_HAND_DRAWN and Game.charge_hud == "center" and is_equal_approx(Game.hud_opacity, 0.8))
	check("ink settings are clamped and damaged ones ignored", Game.ink_settings["near_width"] == 4.0 and is_equal_approx(Game.ink_settings["threshold"], 0.025))
	check("effect values are clamped and damaged ones ignored", is_equal_approx(Game.fx_settings.number("dust_amount"), 2.0) and is_equal_approx(Game.fx_settings.number("dust_size"), 0.75))
	Game.load_visual_defaults(false, true)
	check("shared-only runs ignore local visual overrides", Game.palette == 3 and is_equal_approx(Game.hud_opacity, 0.5))
	DevMenu.open()
	check("menu reflects ink controls", DevMenu._ink_controls.visible and is_equal_approx(DevMenu._ink_rows["near_width"][0].value, 2.1))
	DevMenu._ink_rows["near_width"][0].value = 2.5
	check("ink slider changes live setting and dirty state", is_equal_approx(Game.ink_settings["near_width"], 2.5) and DevMenu._visual_status.text.begins_with("Unsaved"))
	check("menu reflects saved effects", is_equal_approx(DevMenu._fx_rows["dust_amount"][0].value, 0.3) and not DevMenu._fx_groups["sparks"][0].button_pressed and not DevMenu._fx_groups["sparks"][1].visible)
	DevMenu._fx_rows["dust_amount"][0].value = 1.2
	check("moving an effect slider is live and marked unsaved", is_equal_approx(Game.fx_settings.number("dust_amount"), 1.2) and DevMenu._visual_status.text.begins_with("Unsaved"))
	check("menu reflects saved visual selections", DevMenu._selectors["palette"].selected == 3 and is_equal_approx(DevMenu._hud_opacity.value, 0.5))
	DevMenu.close()

	for file in created:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TuningStore.shared_root))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TuningStore.local_root))
	TuningStore.shared_root = prior_shared
	TuningStore.local_root = prior_local
	print("=== TUNING WORKFLOW DONE: %d failures ===" % fails)
	get_tree().quit(1 if fails else 0)
