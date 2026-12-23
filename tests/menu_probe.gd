extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 --path . -- --test=res://tests/menu_probe.gd
## Also run with --legacy-handling. Does not write settings or ghost files.

func _run() -> void:
	await _frames(2)
	DevMenu.open()
	check("menu opens and blocks gameplay", DevMenu.visible and Game.ui_open)
	check("five main tabs including AI", DevMenu._tabs.get_tab_count() == 5)
	check("Predictive comparator available",DevMenu._selectors["ai"].item_count==4 and DevMenu._selectors["ai"].get_item_text(3)=="Predictive")
	check("race context and current selections", DevMenu._race_controls.visible and not DevMenu._lab_controls.visible and DevMenu._selectors["frame"].selected == 0)
	check("resource and HUD comparators exposed", DevMenu._selectors["resource"].item_count == 4 and DevMenu._selectors["charge_hud"].item_count == 2)
	DevMenu._selectors["charge_hud"].item_selected.emit(0)
	check("corner HUD selectable", Game.charge_hud == "corner")
	DevMenu._selectors["charge_hud"].item_selected.emit(1)
	check("center HUD selectable independently of physics", Game.charge_hud == "center" and Game.resource_mode == "shared")
	check("three combat comparators", DevMenu._selectors["contact"].item_count == 3)
	check("solo AI skill inactive", DevMenu._selectors["ai"].disabled == (Game.race_mode != "pack"))
	var shoulder := InputEventJoypadButton.new()
	shoulder.button_index = JOY_BUTTON_RIGHT_SHOULDER
	shoulder.pressed = true
	DevMenu._input(shoulder)
	check("right shoulder moves to next menu tab", DevMenu._tabs.current_tab == 1)
	DevMenu._input(shoulder)
	check("right shoulder reaches tuning tab", DevMenu._tabs.current_tab == 2)
	var panel := get_tree().get_first_node_in_group("tuning_panel") as TuningPanel
	DevMenu._open_panel(panel)
	check("frame panel opens without releasing gameplay", panel.visible and not DevMenu.visible and Game.ui_open)
	check("all frame properties represented exactly once", panel._rows.size() == TuningStore.props(player.tuning).size() and panel._category.item_count == 9)
	for i in panel._category.item_count:
		panel._show_group(i)
		var shown := 0
		for group in panel._groups.values():
			if group.visible:
				shown += 1
		check("one visible frame category %d" % i, shown == 1)
	var original := player.tuning.top_speed
	panel._rows["top_speed"].value = original + 5.0
	check("live slider updates frame", player.tuning.top_speed == original + 5.0 and TuningStore.diff(player.tuning).has("top_speed"))
	check("pulse controls inactive in sustained mode", not panel._rows["qb_speed"].editable and panel._rows["sustain_accel"].editable)
	player.boost_mode = "pulse"
	panel._refresh()
	check("pulse and sustained dependency reverses", panel._rows["qb_speed"].editable and not panel._rows["sustain_accel"].editable)
	player.boost_mode = Game.boost_mode
	check("legacy refill inactive with shared capacitor", not panel._rows["fuel_refill"].editable)
	if Game.handling_mode == "momentum":
		check("orientation drift uses relative grip", not panel._rows["drift_grip"].editable and panel._rows["power_slide_grip"].editable)
		panel._rows["orientation_drift"].button_pressed = false
		check("orientation A/B updates dependencies", panel._rows["drift_grip"].editable and not panel._rows["power_slide_grip"].editable)
	else:
		check("legacy disables momentum controls", not panel._rows["side_delta_v"].editable and panel._rows["orientation_drift"].disabled)
	panel._defaults()
	check("baseline reset covers all properties", TuningStore.diff(player.tuning).is_empty())
	panel._first.pressed.emit()
	check("back returns to remembered Tuning tab", DevMenu.visible and DevMenu._tabs.current_tab == 2 and Game.ui_open and not panel.visible)
	DevMenu._open_camera_panel()
	var camera := get_tree().get_first_node_in_group("camera_panel")
	check("camera opens", camera.visible and not DevMenu.visible and Game.ui_open)
	camera._show_group(3)
	camera._mode.item_selected.emit(2)
	check("camera mode edits same shared setting", Game.camera_settings.mode == 2)
	camera._reset()
	camera._first.pressed.emit()
	check("camera back works", DevMenu.visible and not camera.visible)
	DevMenu._open_panel(Sfx.mixer)
	var mixer := Sfx.mixer
	# A minimal temporary board exercises category navigation even in a source-only checkout.
	var made_board := Sfx.board == null
	if made_board:
		Sfx.board = SoundBoard.new()
		Sfx.add_child(Sfx.board)
		var category := Node.new()
		category.name = "Test sounds"
		Sfx.board.add_child(category)
		var sound := SoundEvent.new()
		sound.name = "Test sound"
		category.add_child(sound)
		mixer._rebuild()
	check("sound mixer opens", mixer.visible and mixer._category.item_count >= 1)
	check("scrolling bus group contains each bus once", mixer._sections[0].get_child_count() == AudioServer.bus_count)
	var bus_slider: HSlider = mixer._sections[0].get_child(0).get_child(1)
	var saved_db := AudioServer.get_bus_volume_db(0)
	bus_slider.value = -12.0
	check("bus slider is live", is_equal_approx(AudioServer.get_bus_volume_db(0), -12.0))
	AudioServer.set_bus_volume_db(0, saved_db)
	if Sfx.board != null and mixer._category.item_count > 1:
		mixer._show_group(1)
		check("sound category switches away from buses", not mixer._sections[0].visible and mixer._sections[1].visible)
		mixer._rebuild()
		check("audio category survives rebuild", mixer._category.selected == 1)
		if made_board:
			var event_slider: HSlider = mixer._sections[1].get_child(0).get_child(1)
			event_slider.value = -15.0
			check("individual sound fader is live", Sfx.board.events()[0].volume_db == -15.0)
	if made_board:
		Sfx.board.queue_free()
		Sfx.board = null
	mixer._first.pressed.emit()
	check("mixer back works", DevMenu.visible and not mixer.visible)
	DevMenu.close()
	check("resume releases gameplay", not DevMenu.visible and not Game.ui_open)
	get_tree().quit(1 if fails else 0)
