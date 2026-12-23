extends CanvasLayer
## Esc / Select opens the playtest menu. Scene changes restart the current run;
## tuning panels edit the live configuration without changing scene.

const LAB = preload("res://scripts/lab/piloting_lab.gd")
const COURSES := ["original", "speedway", "ridgeline", "technical"]
const RESOURCES := ["legacy", "separate", "shared", "decoupled"]
const HANDLING := ["momentum", "legacy"]
const CONTACTS := ["physical", "enhanced", "melee", "blade"]
const BOOSTS := ["sustained", "pulse"]
const RACE_MODES := ["trial", "pack"]
const AI_SKILLS := ["classic", "sport", "expert", "predictive"]

var _panel: PanelContainer
var _tabs: TabContainer
var _first: Button
var _selectors := {}
var _lab_controls: VBoxContainer
var _race_controls: VBoxContainer
var _visual_controls: VBoxContainer
var _recovery: CheckBox
var _alignment: CheckBox
var _hud_help: CheckBox
var _clear_ghost: Button
var _ghost_dialog: ConfirmationDialog
var _course_ids: Array = []
var _section_button: Button


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not InputMap.has_action("menu"):
		InputMap.add_action("menu")
		var k := InputEventKey.new()
		k.keycode = KEY_ESCAPE
		InputMap.action_add_event("menu", k)
		var j := InputEventJoypadButton.new()
		j.button_index = JOY_BUTTON_BACK
		InputMap.action_add_event("menu", j)
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.08, 0.95)
	sb.set_content_margin_all(12)
	sb.set_corner_radius_all(4)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_panel.offset_left = 12
	_panel.offset_top = 12
	_panel.offset_right = 540
	_panel.offset_bottom = -12
	var layout := VBoxContainer.new()
	_panel.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var title := Label.new()
	title.text = "FRAMECROSS / PLAYTEST"
	title.modulate = Color(1.0, 0.85, 0.5)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_first = _button(header, "Resume", close)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_tabs)
	_tabs.get_tab_bar().focus_mode = Control.FOCUS_ALL
	_help(layout, "L1/R1: switch tabs   •   Esc / Select: close")

	var session := _tab("Session")
	_help(session, "Choose a test environment and frame. Changing a selection restarts the run; save frame edits first.")
	_select(session, "environment", "Environment", ["Race", "Piloting laboratory"], _select_environment)
	_select(session, "frame", "Frame", ["Light", "Medium", "Heavy"], func(i): _select_frame(RigFrames.ORDER[i]))
	_lab_controls = VBoxContainer.new()
	session.add_child(_lab_controls)
	_select(_lab_controls, "scenario", "Lab scenario", LAB.NAMES, _select_scenario)
	_button(_lab_controls, "Export trial telemetry", func():
		_lab().export_trial()
		close())
	_race_controls = VBoxContainer.new()
	session.add_child(_race_controls)
	_select(_race_controls, "course", "Course", ["Original proving ground", "Speedway (high speed)", "Ridgeline (mixed)", "Technical circuit"], func(i): _select_course(_course_ids[i]))
	_section_button = _button(_race_controls, "Section test", _toggle_section)
	_select(_race_controls, "race", "Race format", ["Solo time trial", "4 rivals / 3 laps"], func(i): _select_race_mode(RACE_MODES[i]))
	_select(_race_controls, "ai", "Rival skill (pack only)", ["Classic", "Sport", "Expert", "Predictive"], _select_ai)
	_check(_race_controls, "Predictive AI trajectory overlay", func(on): Game.ai_debug = on)
	_clear_ghost = _button(_race_controls, "Clear solo best + ghost for current setup", _confirm_clear_ghost)
	_button(session, "Restart run   (Start)", _restart)
	_button(session, "Quit game", func(): get_tree().quit())

	var experiments := _tab("Experiments")
	_help(experiments, "Compare mechanics. Changes restart the run or trial; frame parameters live under Tuning.")
	_select(experiments, "handling", "Handling model", ["Momentum experiment", "Legacy comparison"], func(i): _select_handling(HANDLING[i]))
	_select(experiments, "resource", "Resource model", ["Legacy", "Separate (impact delays both)", "Shared", "Decoupled (independent recharge)"], func(i): _select_resource(RESOURCES[i]))
	_help(experiments, "Decoupled: impacts spend armor and delay armor recharge only. Shared and Separate retain their original rules.")
	_select(experiments, "contact", "Combat experiment", ["Physical (original)", "Enhanced contact", "Contextual melee (shove)", "Contextual melee (blade + shove)"], func(i):
		Game.contact_mode = CONTACTS[i]
		_restart())
	_help(experiments, "Circle / F: contextual attack. Blade mode prioritizes a forward intercept, then shove. Tune outgoing impact effects under Frame physics → Combat.")
	_select(experiments, "boost", "Forward boost", ["Sustained", "Pulse"], func(i): _select_boost(BOOSTS[i]))
	var lab_experiments := VBoxContainer.new()
	lab_experiments.name = "LabExperiments"
	experiments.add_child(lab_experiments)
	_recovery = _check(lab_experiments, "Active crash recovery (lab)", func(on):
		_lab().player.active_recovery = on
		_lab().reset_trial()
		close())
	_alignment = _check(lab_experiments, "Automatic air alignment (lab)", func(on):
		_lab().player.air_alignment_rate = 0.35 if on else 0.0
		_lab().reset_trial()
		close())

	var tuning := _tab("Tuning")
	_help(tuning, "Live edits take effect immediately. Each panel has its own save and reset controls.")
	_button(tuning, "Frame physics", func(): _open_panel(get_tree().get_first_node_in_group("tuning_panel")))
	_help(tuning, "Per frame and handling model: speed, steering, drift, propulsion, resources and collisions.")
	_button(tuning, "Camera & vibration", _open_camera_panel)
	_help(tuning, "Shared across frames: comfort, framing, tracking, position spring and controller feedback.")
	var pilot := _tab("AI & Racecraft")
	_help(pilot, "Predictive AI — changes affect the next decision; the old policies are unchanged.")
	_pilot_slider(pilot,"Prediction horizon (seconds)","horizon",1.5,4.0,0.1)
	_pilot_slider(pilot,"Replan interval (seconds)","replan",0.15,0.8,0.05)
	_pilot_slider(pilot,"Extra clearance (metres)","margin",0.4,4.0,0.1)
	_pilot_slider(pilot,"Grip confidence","confidence",0.45,1.0,0.05)
	_pilot_slider(pilot,"Charge reserve (fraction)","reserve",0.0,0.8,0.05)
	var ai_status := _help(pilot,"")
	_button(pilot,"Save predictive AI settings",func(): ai_status.text=Game.pilot_settings.save())
	_button(tuning, "Sound mixer", func(): _open_panel(Sfx.mixer))
	_help(tuning, "Bus and individual sound levels, preview, mute and audio file sync.")

	var visuals := _tab("Visuals")
	_visual_controls = VBoxContainer.new()
	visuals.add_child(_visual_controls)
	_select(_visual_controls, "style", "Visual style", Game.STYLE_NAMES, func(i):
		Game.style = i
		_apply_style()
		_sync())
	var palettes: Array[String] = []
	for p in StyleDirector.PALETTES:
		palettes.append(p["name"])
	_select(_visual_controls, "palette", "Haze Ink palette", palettes, func(i):
		Game.palette = i
		_apply_style())
	_select(_visual_controls, "ink", "Haze Ink outlines", Game.INK_NAMES, func(i):
		Game.ink_mode = i
		_apply_style())
	_select(_visual_controls, "charge_hud", "Energy HUD (race)", ["Corner (original)", "Center"], func(i): Game.charge_hud = "corner" if i == 0 else "center")
	_hud_help = _check(_visual_controls, "Show race controls on HUD", func(on):
		for h in get_tree().get_nodes_in_group("race_hud"):
			h.show_help = on)
	var lab_notice := _help(visuals, "Visual style and race HUD are available on race courses. Camera comfort settings are under Tuning.")
	lab_notice.name = "LabNotice"
	visible = false


func _tab(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 12)
	scroll.add_child(list)
	return list


func _help(parent: Control, message: String) -> Label:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.modulate = Color(0.77, 0.81, 0.87)
	parent.add_child(label)
	return label


func _select(parent: Control, key: String, title: String, choices: Array, cb: Callable) -> void:
	var label := Label.new()
	label.text = title
	parent.add_child(label)
	var option := OptionButton.new()
	for choice in choices:
		option.add_item(str(choice))
	option.item_selected.connect(cb)
	parent.add_child(option)
	_selectors[key] = option


func _button(parent: Control, title: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 34
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _check(parent: Control, title: String, cb: Callable) -> CheckBox:
	var b := CheckBox.new()
	b.text = title
	b.toggled.connect(cb)
	parent.add_child(b)
	return b


func _lab() -> Node:
	return get_tree().get_first_node_in_group("piloting_lab")


func _sync() -> void:
	var lab := _lab()
	var in_lab := lab != null
	_lab_controls.visible = in_lab
	_race_controls.visible = not in_lab
	_recovery.get_parent().visible = in_lab
	_visual_controls.visible = not in_lab
	_visual_controls.get_parent().get_node("LabNotice").visible = in_lab
	_selectors["environment"].select(1 if in_lab else 0)
	_selectors["frame"].select(maxi(RigFrames.ORDER.find(Game.frame_id), 0))
	_course_ids = COURSES.duplicate()
	_course_ids.append_array(TrackCatalog.ids())
	var option: OptionButton = _selectors["course"]
	option.clear()
	for id in _course_ids:
		option.add_item(TrackCatalog.menu_title(id) if id.begins_with(TrackCatalog.PREFIX) else Race.course_name(id))
	option.select(_course_ids.find(Game.course_id))
	var race := get_tree().current_scene as Race
	_section_button.visible = race != null and race.course is AuthoredCourse and (race.course as AuthoredCourse).data.section_start >= 0.0
	_section_button.text = "Return to full race" if Game.section_test else "Test section (solo)"
	var open_section := race!=null and race.course is AuthoredCourse and not (race.course as AuthoredCourse).data.closed
	_section_button.disabled=open_section
	if open_section: _section_button.text="Open section (solo)"
	_selectors["race"].disabled=open_section

	_selectors["race"].select(RACE_MODES.find(Game.race_mode))
	_selectors["ai"].select(AI_SKILLS.find(Game.ai_skill))
	_selectors["ai"].disabled = Game.race_mode != "pack"
	_selectors["handling"].select(HANDLING.find(Game.handling_mode))
	_selectors["resource"].select(RESOURCES.find(Game.resource_mode))
	_selectors["contact"].select(CONTACTS.find(Game.contact_mode))
	_selectors["boost"].select(BOOSTS.find(Game.boost_mode))
	_selectors["charge_hud"].select(0 if Game.charge_hud == "corner" else 1)
	_selectors["style"].select(Game.style)
	_selectors["palette"].select(Game.palette)
	_selectors["ink"].select(Game.ink_mode)
	_selectors["palette"].disabled = Game.style != 5
	_selectors["ink"].disabled = Game.style != 5
	_clear_ghost.disabled = Game.race_mode != "trial" or Game.section_test
	if in_lab:
		_selectors["scenario"].select(lab.scenario)
		_recovery.set_pressed_no_signal(lab.player.active_recovery)
		_alignment.set_pressed_no_signal(lab.player.air_alignment_rate > 0.0)
	else:
		var hud := get_tree().get_first_node_in_group("race_hud")
		if hud != null:
			_hud_help.set_pressed_no_signal(hud.show_help)


func _apply_style() -> void:
	for child in get_tree().current_scene.get_children():
		if child is StyleDirector:
			child.apply()


func _restart() -> void:
	close()
	var lab := _lab()
	if lab != null:
		lab.reset_trial()
	else:
		get_tree().reload_current_scene()


func _select_environment(i: int) -> void:
	if (i == 1) == (_lab() != null):
		return
	close()
	get_tree().change_scene_to_file("res://scenes/piloting_lab.tscn" if i == 1 else "res://scenes/race.tscn")


func _select_scenario(i: int) -> void:
	var lab := _lab()
	if lab != null and i != lab.scenario:
		lab.scenario = i
		_restart()


func _select_frame(id: String) -> void:
	if Game.frame_id != id:
		Game.frame_id = id
		close()
		get_tree().reload_current_scene()


func _select_resource(mode: String) -> void:
	if Game.resource_mode == mode:
		return
	Game.resource_mode = mode
	var lab := _lab()
	if lab != null:
		lab.player.resource_mode = mode
	_restart()


func _select_handling(mode: String) -> void:
	if Game.handling_mode == mode:
		return
	close()
	Game.handling_mode = mode
	get_tree().reload_current_scene()


func _select_boost(mode: String) -> void:
	if Game.boost_mode == mode:
		return
	Game.boost_mode = mode
	var lab := _lab()
	if lab != null:
		lab.player.boost_mode = mode
	_restart()


func _select_race_mode(mode: String) -> void:
	if Game.section_test:
		Game.section_test = false
		Game.race_mode = mode
		_restart()
		return
	if Game.race_mode != mode:
		Game.race_mode = mode
		_restart()


func _select_ai(i: int) -> void:
	if Game.ai_skill != AI_SKILLS[i]:
		Game.ai_skill = AI_SKILLS[i]
		_restart()


func _select_course(id: String) -> void:
	if Game.course_id != id:
		close()
		Game.section_test = false
		Game.course_id = id
		get_tree().change_scene_to_file("res://scenes/race.tscn")


func _toggle_section() -> void:
	Game.section_test = not Game.section_test
	if Game.section_test: Game.race_mode = "trial"
	_restart()


func _confirm_clear_ghost() -> void:
	if is_instance_valid(_ghost_dialog):
		return
	var dialog := ConfirmationDialog.new()
	_ghost_dialog = dialog
	dialog.title = "Clear solo record?"
	dialog.dialog_text = "Delete the best lap and ghost for this course, frame and experiment setup?"
	dialog.confirmed.connect(func():
		var race := get_tree().current_scene as Race
		var path := race._ghost_path() if race != null else Race.ghost_path_for(Game.course_id, Game.frame_id, Game.resource_mode, Game.boost_mode, Game.handling_mode)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		_restart())
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()


func _open_camera_panel() -> void:
	var p := get_tree().get_first_node_in_group("camera_panel")
	if p == null:
		p = preload("res://scripts/ui/camera_panel.gd").new()
		get_tree().current_scene.add_child(p)
	_open_panel(p)


func open() -> void:
	_sync()
	visible = true
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_first.grab_focus()


func close() -> void:
	visible = false
	Game.ui_open = _any_panel_open()
	if not Game.ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _open_panel(p: Node) -> void:
	if p != null and p.has_method("open"):
		visible = false
		p.open()


func panel_closed() -> void:
	Game.ui_open = _any_panel_open() or visible
	if not Game.ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _any_panel_open() -> bool:
	var tp := get_tree().get_first_node_in_group("tuning_panel")
	var cp := get_tree().get_first_node_in_group("camera_panel")
	return (tp != null and tp.visible) or (cp != null and cp.visible) or (Sfx.mixer != null and Sfx.mixer.visible)


func _input(event: InputEvent) -> void:
	# Popup windows own their own navigation/cancel actions.
	if is_instance_valid(_ghost_dialog) and _ghost_dialog.visible:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is OptionButton and focus.get_popup().visible:
		return
	if visible and event is InputEventJoypadButton and event.pressed:
		if event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			var direction := -1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1
			_tabs.current_tab = posmod(_tabs.current_tab + direction, _tabs.get_tab_count())
			_tabs.get_tab_bar().grab_focus()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		var tp := get_tree().get_first_node_in_group("tuning_panel")
		var cp := get_tree().get_first_node_in_group("camera_panel")
		if cp != null and cp.visible:
			cp.close()
		elif tp != null and tp.visible:
			tp.close()
		elif Sfx.mixer != null and Sfx.mixer.visible:
			Sfx.mixer.close()
		elif visible:
			close()
		else:
			open()


func _pilot_slider(parent: Control,title: String,key: String,lo: float,hi: float,step: float) -> void:
	var label := Label.new()
	var slider := HSlider.new()
	slider.min_value=lo
	slider.max_value=hi
	slider.step=step
	slider.value=float(Game.pilot_settings.get(key))
	label.text="%s: %.2f" % [title,slider.value]
	parent.add_child(label)
	parent.add_child(slider)
	slider.value_changed.connect(func(value: float):
		Game.pilot_settings.set(key,value)
		label.text="%s: %.2f" % [title,value])
