extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 --path . -- --test=res://tests/menu_probe.gd
## Does not write settings or ghost files.

func _run() -> void:
	await _frames(2)
	if Game.has_meta("menu_launch_probe"):
		var heavy_accel: float = Game.get_meta("menu_launch_probe")
		check("one launch applies frame, course, mode and field", Game.frame_id == "heavy" and Game.course_id == "technical" and Game.race_mode == "pack" and Game.racer_count == 4 and race.pack.rivals.size() == 3)
		check("staged Momentum-first policy applied on launch", Game.ai_skill=="momentum" and race.pack.rivals.all(func(m):return "policy_route" in m.bot and m.bot.driver_kind=="momentum"))
		check("unsaved heavy edit survives launch", player.tuning.accel == heavy_accel)
		check("new same-frame rivals load draft", race.pack.rivals.any(func(m): return m.tuning.frame_id == "heavy" and m.tuning.accel == heavy_accel))
		var panel := get_tree().get_first_node_in_group("tuning_panel") as TuningPanel
		DevMenu._open_panel(panel)
		check("selected frame and category persist through scene reload", panel._target.frame_id == "heavy" and panel._category.selected == 0)
		check("dirty baseline persists through scene reload", not TuningStore.diff(panel._target, panel._saved).is_empty())
		panel._revert()
		check("undo clears only selected frame draft", not Game.frame_drafts.has("heavy") and player.tuning.accel == FrameStats.preset("heavy").accel)
		var heavy_peer: RacerMech = race.pack.rivals[1]
		var light_peer: RacerMech = race.pack.rivals[0]
		var peer_accel := light_peer.tuning.accel
		panel._rows["accel"].value = heavy_accel
		check("live edit updates matching racer only", heavy_peer.tuning.accel == heavy_accel and light_peer.tuning.accel == peer_accel and player.tuning.accel == heavy_accel)
		panel._revert()
		get_tree().quit(1 if fails else 0)
		return
	# Exercise the legacy button baseline explicitly; shared defaults now use hybrid.
	Game.boost_input_mode = "buttons"
	DevMenu.open()
	check("menu opens and blocks gameplay", DevMenu.visible and Game.ui_open)
	check("five main tabs including AI", DevMenu._tabs.get_tab_count() == 5)
	check("Momentum preview default with all registered comparisons", Game.ai_skill == "momentum_preview" and DevMenu._selectors.has("ai") and DevMenu._selectors["ai"].item_count == Game.AI_POLICIES.size())
	check("race context and current selections", DevMenu._race_controls.visible and not DevMenu._lab_controls.visible and DevMenu._selectors["frame"].selected == 0)
	check("racer count is disabled in solo", DevMenu._selectors["racer_count"].disabled)
	for retired in ["handling", "resource", "boost", "charge_hud"]:
		check("retired selector removed: " + retired, not DevMenu._selectors.has(retired))
	check("three combat comparisons and separate shot options", DevMenu._selectors["contact"].item_count == 3 and DevMenu._selectors["ranged"].item_count == 2 and DevMenu._selectors["ranged_mode"].item_count == 3 and DevMenu._selectors["ai_ranged"].item_count == 2)
	check("selected physics", Game.handling_mode == "momentum" and Game.resource_mode == "separate" and Game.boost_mode == "sustained")
	var shoulder := InputEventJoypadButton.new()
	shoulder.button_index = JOY_BUTTON_RIGHT_SHOULDER
	shoulder.pressed = true
	var list := DevMenu._tabs.get_child(0).find_children("*", "GridContainer", true, false)
	check("controls are listed and reachable with a controller", list.size() == 1 and (list[0] as Control).focus_mode == Control.FOCUS_ALL)
	DevMenu._input(shoulder)
	check("right shoulder moves to next menu tab", DevMenu._tabs.current_tab == 1)
	var energy: Control = DevMenu._selectors["starting_energy"].get_parent().get_parent()
	var drawer := energy.get_parent().get_child(energy.get_index()-1) as Button
	check("energy is a separate folded group",drawer != null and not energy.visible)
	if drawer:
		drawer.button_pressed = true
		check("opening energy leaves boost controls folded",energy.is_visible_in_tree() and not DevMenu._selectors["boost_input"].is_visible_in_tree())
		drawer.button_pressed = false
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
	panel._show_group(0)
	var light_accel := player.tuning.accel
	panel._frame_select.item_selected.emit(2)
	var heavy_accel := FrameStats.preset("heavy").accel + 2.0
	panel._rows["accel"].value = heavy_accel
	check("other frame edited without switching driver or scene", panel._target.frame_id == "heavy" and panel._target.accel == heavy_accel and player.tuning.accel == light_accel and Game.frame_id == "light")
	check("comparison shows other frame values", panel._compare["accel"].text.contains("Light:") and panel._compare["accel"].text.contains("Medium:"))
	panel._frame_select.item_selected.emit(0)
	check("switching editor frame keeps category and own values", panel._category.selected == 0 and panel._rows["accel"].value == light_accel)
	panel._frame_select.item_selected.emit(2)
	check("unsaved heavy values retained on frame switch", panel._rows["accel"].value == heavy_accel and Game.frame_drafts.has("heavy"))
	get_tree().root.size = Vector2i(800, 600)
	await get_tree().process_frame
	await get_tree().process_frame
	check("frame panel fits small viewport", get_viewport().get_visible_rect().encloses(panel._panel.get_global_rect()))
	panel._rows["overspeed_drag"].grab_focus()
	await get_tree().process_frame
	await get_tree().process_frame
	var scroll_before := panel._scroll.scroll_vertical
	check("focused late parameter scrolls into view", scroll_before > 0)
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	DevMenu._input(escape)
	check("escape resumes from tuning panel", not panel.visible and not Game.ui_open)
	DevMenu._input(escape)
	check("escape reopens exact frame tuning screen", panel.visible and panel._target.frame_id == "heavy" and panel._category.selected == 0 and Game.ui_open)
	await get_tree().process_frame
	await get_tree().process_frame
	check("scroll and focused parameter restored", panel._scroll.scroll_vertical == scroll_before and panel._rows["overspeed_drag"].has_focus())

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
	if fails:
		get_tree().quit(1)
		return
	DevMenu.open()
	DevMenu._tabs.current_tab = 0
	DevMenu._selectors["course"].item_selected.emit(3)
	DevMenu._selectors["race"].item_selected.emit(1)
	DevMenu._selectors["ai"].item_selected.emit(2)
	DevMenu._selectors["racer_count"].item_selected.emit(4 - Game.MIN_RACERS)
	DevMenu._selectors["frame"].item_selected.emit(2)
	check("all race selections stage without restart", DevMenu.visible and Game.ui_open and Game.course_id == "original" and Game.race_mode == "trial" and Game.frame_id == "light" and Game.ai_skill=="momentum_preview")
	DevMenu.close()
	DevMenu.open()
	check("resume cancels pending setup", DevMenu._selectors["frame"].selected == 0 and DevMenu._selectors["race"].selected == 0 and DevMenu._selectors["ai"].selected == Game.AI_POLICIES.find("momentum_preview"))
	DevMenu._selectors["course"].item_selected.emit(3)
	DevMenu._selectors["race"].item_selected.emit(1)
	DevMenu._selectors["ai"].item_selected.emit(2)
	DevMenu._selectors["racer_count"].item_selected.emit(4 - Game.MIN_RACERS)
	DevMenu._selectors["frame"].item_selected.emit(2)
	if fails:
		get_tree().quit(1)
		return
	Game.set_meta("menu_launch_probe", heavy_accel)
	DevMenu._launch.pressed.emit()
