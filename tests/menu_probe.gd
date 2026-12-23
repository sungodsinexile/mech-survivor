extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 --path . -- --test=res://tests/menu_probe.gd
## Does not write settings or ghost files.

func _run() -> void:
	await _frames(2)
	DevMenu.open()
	check("menu opens and blocks gameplay", DevMenu.visible and Game.ui_open)
	check("five main tabs including AI", DevMenu._tabs.get_tab_count() == 5)
	check("Predictive is the only rival policy", Game.ai_skill == "predictive" and not DevMenu._selectors.has("ai"))
	check("race context and current selections", DevMenu._race_controls.visible and not DevMenu._lab_controls.visible and DevMenu._selectors["frame"].selected == 0)
	check("racer count is disabled in solo", DevMenu._selectors["racer_count"].disabled)
	for retired in ["handling", "resource", "boost", "charge_hud"]:
		check("retired selector removed: " + retired, not DevMenu._selectors.has(retired))
	check("two combat comparisons remain", DevMenu._selectors["contact"].item_count == 2)
	check("selected physics", Game.handling_mode == "momentum" and Game.resource_mode == "separate" and Game.boost_mode == "sustained")
	var shoulder := InputEventJoypadButton.new()
	shoulder.button_index = JOY_BUTTON_RIGHT_SHOULDER
	shoulder.pressed = true
	var list := DevMenu._tabs.get_child(0).find_children("*", "GridContainer", true, false)
	check("controls are listed and reachable with a controller", list.size() == 1 and (list[0] as Control).focus_mode == Control.FOCUS_ALL)
	DevMenu._input(shoulder)
	check("right shoulder moves to next menu tab", DevMenu._tabs.current_tab == 1)
	DevMenu._input(shoulder)
	check("right shoulder reaches tuning tab", DevMenu._tabs.current_tab == 2)
	var panel := get_tree().get_first_node_in_group("tuning_panel") as TuningPanel
	DevMenu._open_panel(panel)
	check("frame panel opens without releasing gameplay", panel.visible and not DevMenu.visible and Game.ui_open)
	check("all frame properties represented exactly once", panel._rows.size() == TuningStore.props(player.tuning).size() and panel._category.item_count == TuningPanel.GROUPS.size())
	for i in panel._category.item_count:
		panel._show_group(i)
		var shown := 0
		for group in panel._groups.values():
			if group.visible:
				shown += 1
		check("one visible frame category %d" % i, shown == 1)
	var energy_cap := player.tuning.fuel_max
	var armor_cap := player.tuning.armor_max
	var energy_rate := player.tuning.energy_recharge_rate
	panel._rows["armor_max"].value = armor_cap + 0.5
	panel._rows["armor_recharge_rate"].value = 0.3
	check("armor capacity and rate sliders are independent of energy", is_equal_approx(player.tuning.armor_max, armor_cap + 0.5) and is_equal_approx(player.tuning.armor_recharge_rate, 0.3) and player.tuning.fuel_max == energy_cap and player.tuning.energy_recharge_rate == energy_rate)
	var original := player.tuning.top_speed
	panel._rows["top_speed"].value = original + 5.0
	check("live slider updates frame", player.tuning.top_speed == original + 5.0 and TuningStore.diff(player.tuning).has("top_speed"))
	for retired in ["qb_speed", "qb_cost", "qb_cooldown", "fuel_refill", "drift_grip", "orientation_drift"]:
		check("retired frame field removed: " + retired, not panel._rows.has(retired))
	check("chosen rule controls usable", panel._rows["sustain_accel"].editable and panel._rows["power_slide_grip"].editable)
	check("hybrid sliders disabled in baseline", not panel._rows["hybrid_kick_accel"].editable)
	Game.boost_input_mode = "hybrid"
	panel._refresh()
	check("hybrid sliders editable, old thrust sliders inactive", panel._rows["hybrid_kick_accel"].editable and not panel._rows["side_delta_v"].editable and not panel._rows["sustain_accel"].editable and panel._rows["side_grip_factor"].editable and panel._rows["sustain_speed_factor"].editable)
	Game.boost_input_mode = "buttons"
	panel._refresh()
	check("contact mode remains a live comparator", panel._rows["contact_impulse_scale"].editable and not panel._rows["blade_cost"].editable)
	Game.contact_mode = "blade"
	panel._refresh()
	check("blade fields activate in contextual mode", panel._rows["blade_cost"].editable and panel._rows["melee_cost"].editable)
	Game.contact_mode = "enhanced"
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
