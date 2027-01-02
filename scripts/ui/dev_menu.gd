extends CanvasLayer
## Esc / Select returns to the last menu or tuning panel. Session changes launch together;
## tuning panels edit the live configuration without changing scene.

const LAB = preload("res://scripts/lab/piloting_lab.gd")
const COURSES := ["original", "speedway", "ridgeline", "technical", "descent"]
const RACE_MODES := ["trial", "pack"]
const CONTROLS := [
	["Throttle", "R2 / L-stick up (vector)", "W"], ["Brake", "L2", "S / Shift"], ["Steer", "Left stick", "A / D"],
	["Drift", "steer hard, then L2", "steer hard, then S"], ["Boost (hold)", "Square / R-stick up*", "Q / E"],
	["Directional thrust", "L1 / R1 or R-stick*", "Z / C (+ X*)"], ["Hop (tap), jump jets (hold in the air)", "Cross", "Space"],
	["Attack / fire", "R1 (vector) / Circle (buttons or melee)", "F"], ["Back to the track (hold)", "Triangle", "R"],
	["Look (buttons only)", "Right stick", "—"], ["Restart", "Start", "Enter"], ["Switch frame", "D-pad left / right", "1 / 2"],
	["Menu", "Select", "Esc"],
]

var _panel: PanelContainer
var _tabs: TabContainer
var _first: Button
var _telemetry_controls: VBoxContainer
var _telemetry_save: Button
var _telemetry_status: Label
var _selectors := {}
var _lab_controls: VBoxContainer
var _race_controls: VBoxContainer
var _profile_check: CheckBox
var _ai_debug_check: CheckBox
var _rig_lod_check: CheckBox
var _rig_pose_check: CheckBox
var _visual_controls: VBoxContainer
var _ink_controls: VBoxContainer
var _illustrated: CheckBox
var _ink_notice: Label
var _ink_rows := {}
var _recovery: CheckBox
var _alignment: CheckBox
var _hud_opacity: HSlider
var _hud_opacity_label: Label
var _blade_stats: Label
var _visual_status: Label
var _experiment_status: Label
var _experiment_saved: Dictionary
var _experiment_save: Button
var _boost_recharge: HSlider
var _boost_recharge_label: Label
var _recovery_delay: HSlider
var _recovery_delay_label: Label
var _fx_rows := {}      # setting key -> [slider, value label]
var _fx_groups := {}    # group key -> [switch, box of sliders]
var _visual_saved: Array
var _clear_ghost: Button
var _ghost_dialog: ConfirmationDialog
var _course_ids: Array = []
var _section_button: Button
var _grid_notice: Label
var _roster_controls: VBoxContainer
var _roster_rows: Array[Control] = []
var _export_trial: Button
var _launch: Button
var _pending_section := false
var _setup_course := ""
var _setup_data: TrackGeometry
var _last_panel := ""
var frame_category := 0
var frame_scroll := 0
var edit_frame := ""
var camera_category := 0
var camera_scroll := 0
var camera_saved: Dictionary = {}
var rig_frame := ""
var rig_category := 1
var rig_scroll := 0
var rig_preview := 1
var rig_view := 0
var _menu_focus: Control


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
	_telemetry_controls = VBoxContainer.new()
	layout.add_child(_telemetry_controls)
	var data_row := HBoxContainer.new()
	_telemetry_controls.add_child(data_row)
	_telemetry_save = _button(data_row, "Save race data", _save_race_data)
	_telemetry_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(data_row, "Open data folder", _open_race_data_folder)
	_telemetry_status = _help(_telemetry_controls, "")
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_tabs)
	_tabs.get_tab_bar().focus_mode = Control.FOCUS_ALL
	_help(layout, "L1/R1: switch tabs   •   Esc / Select: close")

	var session := _tab("Session")
	_help(session, "Set up your next run, then launch once. Resume / Esc discards unlaunched session choices.")
	_select(session, "environment", "Environment", ["Race", "Piloting laboratory"], _select_environment)
	_select(session, "frame", "Frame", ["Light", "Medium", "Heavy"], func(_i): _refresh_session())
	_lab_controls = VBoxContainer.new()
	session.add_child(_lab_controls)
	_select(_lab_controls, "wing", "Lab wing", LAB.WINGS, _select_wing)
	_select(_lab_controls, "scenario", "Lab scenario", LAB.NAMES, _select_scenario)
	_select(_lab_controls, "entry", "Entry speed", LAB.ENTRY_NAMES, func(_i): _refresh_session())
	_export_trial = _button(_lab_controls, "Export trial telemetry", func():
		_lab().export_trial()
		close())
	_race_controls = VBoxContainer.new()
	session.add_child(_race_controls)
	_select(_race_controls, "course", "Course", ["Original proving ground", "Speedway (high speed)", "Ridgeline (mixed)", "Technical circuit", "Mountain descent (A to B)"], func(i): _select_course(_course_ids[i]))
	_section_button = _button(_race_controls, "Section test", _toggle_section)
	_select(_race_controls, "race", "Race format", ["Solo time trial", "Pack race / 3 laps"], func(i): _select_race_mode(RACE_MODES[i]))
	_select(_race_controls, "ai", "Opponent driver", ["Predictive (A)", "Fast policy (B)", "Momentum-first (C)", "Momentum preview (D)", "Momentum economy (E)"], func(_i): _refresh_session())
	var counts := []
	for count in range(Game.MIN_RACERS,Game.MAX_RACERS+1):
		counts.append("%d racers (%d AI)" % [count,count-1])
	_select(_race_controls, "racer_count", "Starting grid size", counts, func(i): _select_racer_count(Game.MIN_RACERS+i))
	_grid_notice = _help(_race_controls, "")
	_roster_controls = VBoxContainer.new()
	_race_controls.add_child(_roster_controls)
	_help(_roster_controls, "Rival frames — Auto retains the alternating Light / Heavy field.")
	var roster_buttons := HBoxContainer.new()
	_roster_controls.add_child(roster_buttons)
	_button(roster_buttons,"All match player",func(): _set_pending_roster(_selectors["frame"].selected+1))
	_button(roster_buttons,"Auto rotation",func(): _set_pending_roster(0))
	var lineup := _drawer(_roster_controls,"Individual rival frames")
	for i in range(Game.MAX_RACERS-1):
		var key := "rival_frame_%d" % i
		_select(lineup,key,"Rival %02d" % (i+1),["Auto","Light","Medium","Heavy"],func(_i): pass)
		_roster_rows.append(_selectors[key].get_parent())
	_clear_ghost = _button(_race_controls, "Clear solo best + ghost for current setup", _confirm_clear_ghost)

	var reference := _drawer(session,"Controller & keyboard")
	var controls := GridContainer.new()
	controls.columns = 3
	controls.focus_mode = Control.FOCUS_ALL   # so a controller can scroll down to it
	controls.add_theme_constant_override("h_separation", 18)
	for row: Array in [["", "Controller", "Keyboard"]] + CONTROLS:
		for i in 3:
			var cell := Label.new()
			cell.text = row[i]
			cell.modulate = Color(0.77, 0.81, 0.87) if i == 0 else Color.WHITE
			if i == 0:
				cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				cell.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			controls.add_child(cell)
	_help(reference, "* Right-stick vector mode: see Experiments. X (keyboard) = reverse thrust; combine Q/E or X with Z/C for diagonals.")
	reference.add_child(controls)

	_button(session, "Export campaign report", func(): _telemetry_status.text = Campaign.export_saved())
	_button(session, "Quit game", func(): get_tree().quit())

	var experiments := _tab("Experiments")
	_experiment_save = _button(experiments, "Save settings as default", _save_experiment_defaults)
	_experiment_status = _help(experiments, "Save to reload these experiment choices on next launch.")
	_experiment_saved = Game.experiment_snapshot()
	var boost := _drawer(experiments,"Boost controls & speed")
	_select(boost, "boost_input", "Boost controls", ["Square + shoulders (baseline)", "Right stick (8-direction vectoring)", "Right stick (hybrid kick + sustain)"], func(i):
		Game.boost_input_mode = Game.BOOST_INPUT_MODES[i]
		_restart())
	_help(boost, "Vectoring: right stick up = sustained boost; other seven sectors = directional impulses (hold to repeat after cooldown). Left stick up or R2 = throttle. No camera look or Square/L1/R1 thrust in this mode. Uses existing Frame physics → Lateral thrust values.")
	_help(boost, "Hybrid: flick for a prepaid decaying kick; hold for sustained thrust in any sector. No new kick until you return to neutral and the shared ignition cooldown expires. Tune under Frame physics → Hybrid vectoring.")
	_select(boost, "boost_speed", "Boost speed regulation", ["Capped thrust (baseline)", "Resource-limited acceleration"], func(i):
		Game.boost_speed_mode = Game.BOOST_SPEED_MODES[i]
		_restart())
	_help(boost, "Resource-limited: paid forward thrust bypasses overspeed drag and can exceed the old boost cap. A generous 2x cruise-speed thrust ceiling remains for testing; ordinary drag resumes on release. Applies equally to rivals.")
	var energy := _drawer(experiments,"Energy & armor")
	_select(energy, "starting_energy", "Starting energy", ["Full (baseline)", "Empty"], func(i):
		Game.start_energy_empty = i == 1
		_restart())
	_select(energy, "armor_propulsion", "Armor-backed propulsion", ["Unrestricted (baseline)", "Active boost only"], func(i):
		Game.armor_active_only = i == 1
		_restart())
	_help(energy, "Empty + Active boost only gives a charge-up opening. Full armor; no recharge during countdown. Release to end armor-backed commitment; next start requires the ignition-cost mark. Authored section entry charge is unchanged.")
	var recharge_row := HBoxContainer.new()
	energy.add_child(recharge_row)
	_boost_recharge_label = Label.new()
	recharge_row.add_child(_boost_recharge_label)
	_boost_recharge = HSlider.new()
	_boost_recharge.min_value = 0.0
	_boost_recharge.max_value = 1.0
	_boost_recharge.step = 0.05
	_boost_recharge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recharge_row.add_child(_boost_recharge)
	_boost_recharge.value_changed.connect(func(value: float):
		Game.boost_recharge_scale = value
		_boost_recharge_label.text = "Recharge while boosting: %d%%" % roundi(value * 100.0)
		_sync_experiment_status())
	_help(energy, "100% preserves current energy recharge; 0% stops recharge during a committed boost. Armor recharge and impact delay unchanged. Restart the race for a clean comparison.")
	var contact := _drawer(experiments,"Road contact")
	_select(contact, "road", "Road contact", ["Road hold (crests can throw you)", "Floor snap (old: stuck to the road)"], func(i):
		Game.road_mode = Game.ROAD_MODES[i]
		_restart())
	_help(contact, "Applies to you and every rival. Tune each frame under Frame physics → Road contact.")
	var combat := _drawer(experiments,"Shoves & weapons")
	_select(combat, "contact", "Combat experiment", ["Enhanced contact", "Contextual melee (blade + shove)", "Reflexive shove"], func(i):
		Game.contact_mode = Game.CONTACT_MODES[i]
		_restart())
	_help(combat, "Reflexive shove: position alongside a rival at speed. Free, once per encounter; mass and existing shove tuning apply. Manual melee remains available when ranged fire is off.")
	_select(combat, "ranged", "Forward ranged weapon", ["Off", "On"], func(i):
		Game.ranged_enabled = i == 1
		_restart())
	_select(combat, "ranged_mode", "Ranged weapon prototype", ["Precision pulse", "Lock-on pulse", "Lock-on concussion"], func(i):
		Game.ranged_mode = Game.RANGED_MODES[i]
		_restart())
	_select(combat, "ai_ranged", "Rivals use ranged weapon", ["Off", "On"], func(i):
		Game.ai_ranged_enabled = i == 1
		_restart())
	_help(combat, "R1 / F fires in vector or hybrid mode. Circle / F retains fire in legacy buttons mode (R1 is lateral thrust there). Lock-on: cyan target + alert means a shot is available; assisted shots require a valid target and lead once, then fly straight. Precision is the old free-fire comparator. Concussion throws rivals sideways. Tune in Frame physics → Combat.")
	_blade_stats = _help(combat, "")
	var respawn := _drawer(experiments,"Destruction & recovery")
	var recovery_row := HBoxContainer.new()
	respawn.add_child(recovery_row)
	_recovery_delay_label=Label.new()
	recovery_row.add_child(_recovery_delay_label)
	_recovery_delay=HSlider.new()
	_recovery_delay.min_value=0.0
	_recovery_delay.max_value=5.0
	_recovery_delay.step=0.25
	_recovery_delay.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	recovery_row.add_child(_recovery_delay)
	_recovery_delay.value_changed.connect(func(value: float):
		Game.race_recovery_delay=value
		_recovery_delay_label.text="Destruction recovery: %.2fs" % value
		_sync_experiment_status())
	_help(respawn,"Same non-driving delay for player and AI after armor depletion. Falls and manual resets unchanged.")
	var lab_experiments := VBoxContainer.new()
	lab_experiments.name = "LabExperiments"
	experiments.add_child(lab_experiments)
	_recovery = _check(lab_experiments, "Active crash recovery (lab)", func(on):
		_lab().set_active_recovery(on)
		close())
	_alignment = _check(lab_experiments, "Automatic air alignment (lab)", func(on):
		_lab().set_air_alignment(on)
		close())

	var tuning := _tab("Tuning")
	_help(tuning, "Live edits take effect immediately. Each panel has its own save and reset controls.")
	_button(tuning, "Frame physics", func(): _open_panel(get_tree().get_first_node_in_group("tuning_panel")))
	_help(tuning, "Per frame: speed, steering, drift, propulsion, resources and collisions.")
	_button(tuning, "Camera & vibration", _open_camera_panel)
	_help(tuning, "Shared across frames: comfort, framing, tracking, position spring and controller feedback.")
	var pilot := _tab("AI & Racecraft")
	_select(pilot,"rival_detail","Rival simulation",["Full simulation","Reduce hidden rigs","Directed pack (Dry Dock test)"],func(i: int): Game.rival_detail_mode=i)
	_help(pilot,"Directed pack brings trailing rivals back behind you on pursuit courses. Select before restarting a race for comparisons.")
	var performance := _drawer(pilot,"Performance & limb IK")
	_profile_check = _check(performance,"Race CPU profiling overlay",Game.set_ai_profile)
	_rig_lod_check = _check(performance,"Distant rival foot IK optimization",func(on): Game.rig_ray_lod=on)
	_rig_pose_check = _check(performance,"Cached / distant blended poses (IK A/B)",func(on): Game.rig_pose_cache=on)
	_help(performance,"Measures cumulative AI, physics queries and rig CPU time; input includes AI time. Reset by toggling off/on.")
	var predictive := _drawer(pilot,"Predictive driver (A)")
	_help(predictive, "Predictive AI sliders affect policy A only. Rivals use Momentum preview (D) unless you choose another in Session.")
	_ai_debug_check = _check(predictive, "Predictive AI trajectory overlay", func(on): Game.ai_debug = on)
	_pilot_slider(predictive,"Prediction horizon (seconds)","horizon",1.5,4.0,0.1)
	_pilot_slider(predictive,"Replan interval (seconds)","replan",0.15,0.8,0.05)
	_pilot_slider(predictive,"Extra clearance (metres)","margin",0.4,4.0,0.1)
	_pilot_slider(predictive,"Grip confidence","confidence",0.45,1.0,0.05)
	_pilot_slider(predictive,"Charge reserve (fraction)","reserve",0.0,0.8,0.05)
	_pilot_slider(predictive,"Armor reserve (hybrid)","armor_reserve",0.1,1.0,0.05)
	var efficient := _check(predictive,"Efficient open-road propulsion",func(on): Game.pilot_settings.efficient_propulsion=on)
	efficient.set_pressed_no_signal(Game.pilot_settings.efficient_propulsion)
	_help(predictive,"Sustain useful thrust near the ceiling instead of repeatedly paying ignition costs. Disable for the Phase 5 comparison.")
	_pilot_slider(predictive,"Extra energy before AI starts boost","boost_start_buffer",0.0,1.0,0.05)
	_help(predictive,"Wait for a worthwhile fresh burst; already committed boost can still use armor. Zero restores the old start policy.")
	var familiar := _check(predictive,"Extended preview after first lap",func(on): Game.pilot_settings.familiarity=on)
	familiar.set_pressed_no_signal(Game.pilot_settings.familiarity)
	var escape := _check(predictive,"Active blocked-corridor recovery",func(on): Game.pilot_settings.active_escape=on)
	escape.set_pressed_no_signal(Game.pilot_settings.active_escape)
	_pilot_slider(predictive,"Advanced crest hold allowance","crest_hold_fraction",0.0,0.8,0.05)
	_help(predictive,"Fraction of real road-hold pull considered by the advanced speed candidate; 0 restores the gravity-only cap.")
	var ai_status := _help(predictive,"")
	_button(predictive,"Save predictive AI settings",func(): ai_status.text=Game.pilot_settings.save())
	_button(tuning, "Sound mixer", func(): _open_panel(Sfx.mixer))
	_help(tuning, "Bus and individual sound levels, preview, mute and audio file sync.")

	var visuals := _tab("Visuals")
	_button(visuals, "Save settings as default", _save_visual_defaults)
	_visual_status = _help(visuals, "Save to reload these visual preferences on next launch.")
	_button(visuals, "Racer motion & IK", _open_rig_panel)
	_help(visuals, "Per machine: arms, thrusters, body springs, poses, IK joints, flames and colours, with a moving preview. Has its own save and reset controls.")
	_visual_controls = VBoxContainer.new()
	visuals.add_child(_visual_controls)
	_select(_visual_controls, "style", "Visual style", Game.STYLE_NAMES, func(i):
		Game.style = i
		_apply_style()
		_sync(false))
	var palettes: Array[String] = []
	for p in StyleDirector.PALETTES:
		palettes.append(p["name"])
	_select(_visual_controls, "palette", "Haze Ink palette", palettes, func(i):
		Game.palette = i
		_apply_style()
		_sync_visual_status())
	_select(_visual_controls, "ink", "Haze Ink outlines", Game.INK_NAMES, func(i):
		Game.ink_mode = i
		_apply_style()
		_sync_ink()
		_sync_visual_status())
	_illustrated = _check(_visual_controls, "Illustrated materials", func(on: bool):
		Game.illustrated_materials = on
		_apply_style()
		_sync_visual_status())
	_help(_visual_controls, "Race photos • F10 save PNG • Shift+F10 clean • F11 HUD • F12 freeze / resume • WASD + mouse, Q/E height, Shift fast, wheel zoom")
	_ink_notice = _help(_visual_controls, "")
	_ink_controls = VBoxContainer.new()
	_visual_controls.add_child(_ink_controls)
	_help(_ink_controls, "Depth edges • Surface ink adds an opaque screen read.")
	for row in Game.INK_FIELDS:
		_ink_slider(row)
	_button(_ink_controls, "Reset hand-drawn ink", func():
		Game.reset_ink_settings()
		_ink_edited())
	_hud_opacity_label = Label.new()
	_visual_controls.add_child(_hud_opacity_label)
	_hud_opacity = HSlider.new()
	_hud_opacity.min_value = 0.2
	_hud_opacity.max_value = 1.0
	_hud_opacity.step = 0.05
	_hud_opacity.value_changed.connect(func(v: float):
		Game.hud_opacity = v
		_sync_hud_opacity()
		_sync_visual_status())
	_visual_controls.add_child(_hud_opacity)
	_help(_visual_controls, "Armor and boost gauges while nothing is happening. They always turn solid when spent, hit or low.")
	var lab_notice := _help(visuals, "Visual style and race HUD are available on race courses. Camera comfort settings are under Tuning.")
	lab_notice.name = "LabNotice"
	_build_effects(_drawer(visuals,"Speed & machine effects"))
	_visual_saved = _visual_snapshot()
	# Keep the single launch action visible even when session options scroll.
	_launch = _button(layout, "OK — Launch / restart run", _launch_session)
	layout.move_child(_launch, layout.get_child_count() - 2)
	_tabs.tab_changed.connect(func(index): _launch.visible = index == 0)
	visible = false


# A stable focus target for controller navigation. Keep the contents alive
# when folded so pending session edits and slider state survive tab changes.
func _drawer(parent: Control, title: String) -> VBoxContainer:
	var toggle := Button.new()
	toggle.text = "+   " + title
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggle.custom_minimum_size.y = 40
	toggle.toggle_mode = true
	toggle.add_theme_color_override("font_color",Color("9edbe9"))
	parent.add_child(toggle)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",10)
	body.hide()
	parent.add_child(body)
	toggle.toggled.connect(func(expanded: bool):
		body.visible = expanded
		toggle.text = ("−   " if expanded else "+   ") + title)
	return body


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
	var row := VBoxContainer.new()
	stripe(row, parent.get_child_count())
	parent.add_child(row)
	var label := Label.new()
	label.text = title
	row.add_child(label)
	var option := OptionButton.new()
	for choice in choices:
		option.add_item(str(choice))
	option.item_selected.connect(func(index: int):
		option.select(index)
		cb.call(index))
	row.add_child(option)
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


func _sync(sync_session := true) -> void:
	_ai_debug_check.set_pressed_no_signal(Game.ai_debug)
	_selectors["rival_detail"].select(Game.rival_detail_mode)
	_profile_check.set_pressed_no_signal(Game.ai_profile)
	_rig_lod_check.set_pressed_no_signal(Game.rig_ray_lod)
	_rig_pose_check.set_pressed_no_signal(Game.rig_pose_cache)
	var lab := _lab()
	var in_lab := lab != null
	var race := get_tree().current_scene as Race
	_telemetry_controls.visible = race != null
	if race != null:
		_telemetry_save.disabled = not race.telemetry.started()
		_telemetry_status.text = race.telemetry.status()
	if sync_session:
		_sync_session()
	_recovery.get_parent().visible = in_lab
	_visual_controls.visible = not in_lab
	_visual_controls.get_parent().get_node("LabNotice").visible = in_lab
	_selectors["boost_input"].select(Game.BOOST_INPUT_MODES.find(Game.boost_input_mode))
	_selectors["boost_speed"].select(Game.BOOST_SPEED_MODES.find(Game.boost_speed_mode))
	_selectors["starting_energy"].select(int(Game.start_energy_empty))
	_selectors["armor_propulsion"].select(int(Game.armor_active_only))
	_boost_recharge.set_value_no_signal(Game.boost_recharge_scale)
	_boost_recharge_label.text = "Recharge while boosting: %d%%" % roundi(Game.boost_recharge_scale * 100.0)
	_selectors["contact"].select(Game.CONTACT_MODES.find(Game.contact_mode))
	_selectors["ranged"].select(int(Game.ranged_enabled))
	_selectors["ranged_mode"].select(Game.RANGED_MODES.find(Game.ranged_mode))
	_selectors["ai_ranged"].select(int(Game.ai_ranged_enabled))
	_selectors["road"].select(Game.ROAD_MODES.find(Game.road_mode))
	_selectors["style"].select(Game.style)
	_selectors["palette"].select(Game.palette)
	_selectors["ink"].select(Game.ink_mode)
	_selectors["palette"].disabled = Game.style != Game.STYLE_HAZE_INK
	_selectors["ink"].disabled = Game.style != Game.STYLE_HAZE_INK
	_sync_ink()
	if in_lab:
		_recovery.set_pressed_no_signal(lab.player.active_recovery)
		_alignment.set_pressed_no_signal(lab.player.air_alignment_rate > 0.0)
	_illustrated.set_pressed_no_signal(Game.illustrated_materials)
	_hud_opacity.set_value_no_signal(Game.hud_opacity)
	_sync_hud_opacity()
	_sync_effects()
	_blade_stats.visible = race != null and (Game.contact_mode != "enhanced" or Game.ranged_enabled)
	if _blade_stats.visible:
		_blade_stats.text = "Melee %d/%d • Reflex %d • Shots %d/%d • Shot cues %.1fs" % [race.player.melee_hits, race.player.melee_attempts, race.player.reflex_hits, race.player.ranged_hits, race.player.ranged_shots, race.player.ranged_ready_seconds]
	_sync_visual_status()
	_recovery_delay.set_value_no_signal(Game.race_recovery_delay)
	_recovery_delay_label.text="Destruction recovery: %.2fs" % Game.race_recovery_delay
	_sync_experiment_status()


func _save_race_data() -> void:
	var race := get_tree().current_scene as Race
	if race == null: return
	var result := race.telemetry.export_data(race)
	_telemetry_status.text = str(result.message)
	if result.ok:
		print("[race data] ", result.path)
	else:
		push_warning(str(result.message))


func _open_race_data_folder() -> void:
	var race := get_tree().current_scene as Race
	if race == null: return
	var path := ProjectSettings.globalize_path(race.telemetry.DIRECTORY)
	var err := DirAccess.make_dir_recursive_absolute(path)
	if err == OK: err = OS.shell_open(path)
	if err != OK: _telemetry_status.text = "Cannot open folder: "+error_string(err)


func _ink_slider(row: Array) -> void:
	var line := HBoxContainer.new()
	stripe(line, _ink_controls.get_child_count())
	_ink_controls.add_child(line)
	var label := Label.new()
	label.text = row[1]
	label.custom_minimum_size.x = 215
	line.add_child(label)
	var slider := HSlider.new()
	slider.min_value = row[3]
	slider.max_value = row[4]
	slider.step = row[5]
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.tooltip_text = row[6]
	label.tooltip_text = row[6]
	line.add_child(slider)
	var value := Label.new()
	value.custom_minimum_size.x = 65
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(value)
	_ink_rows[row[0]] = [slider, value]
	slider.value_changed.connect(func(v: float):
		Game.ink_settings[row[0]] = v
		_ink_edited())


func _sync_ink() -> void:
	var supported := Game.full_ink_supported()
	_selectors["ink"].set_item_disabled(Game.INK_FULL, not supported)
	_illustrated.visible = Game.style == Game.STYLE_HAZE_INK
	_ink_notice.visible = Game.style == Game.STYLE_HAZE_INK and not supported
	_ink_notice.text = "Full Ink requires Forward+. Using Hand Drawn instead." if Game.ink_mode == Game.INK_FULL else "Full Ink requires Forward+."
	_ink_controls.visible = Game.style == Game.STYLE_HAZE_INK and Game.effective_ink_mode() == Game.INK_HAND_DRAWN
	for row in Game.INK_FIELDS:
		var v: float = Game.ink_settings[row[0]]
		_ink_rows[row[0]][0].set_value_no_signal(v)
		_ink_rows[row[0]][1].text = String.num(v, 3)


func _ink_edited() -> void:
	for child in get_tree().current_scene.get_children():
		if child is StyleDirector:
			child.apply_ink_settings()
	_sync_ink()
	_sync_visual_status()


## One switch per effect with its sliders under it, built from FxSettings.
func _build_effects(parent: Control) -> void:
	var fx := Game.fx_settings
	_help(parent, "Open this menu mid-drift: effects freeze on screen and change as you adjust them. Raised amounts and sliding extra show once you drive on.")
	var actions := HBoxContainer.new()
	parent.add_child(actions)
	_button(actions, "Undo unsaved effects", func():
		fx.restore(_visual_saved.back())
		_effects_edited())
	_button(actions, "Reset effects", func():
		fx.reset_defaults()
		_effects_edited())
	_button(parent, "Compare: speed feel new / baseline", _compare_feel)
	_help(parent, "Turns the first three groups below off or on together. On the road: D-pad down or V. Your slider values are kept.")
	for group in fx.GROUPS:
		var key: String = group[0]
		var box := VBoxContainer.new()
		var switch := _check(parent, group[1], func(on: bool):
			fx.set_on(key, on)
			_effects_edited())
		parent.add_child(box)
		_fx_groups[key] = [switch, box]
		for row in fx.FIELDS:
			if row[1] == key:
				_effect_slider(box, row)


func _effect_slider(parent: Control, row: Array) -> void:
	var line := HBoxContainer.new()
	line.tooltip_text = row[8]
	stripe(line, parent.get_child_count())
	parent.add_child(line)
	var label := Label.new()
	label.text = "    " + row[2]
	label.custom_minimum_size.x = 215
	line.add_child(label)
	var slider := HSlider.new()
	slider.min_value = row[4]
	slider.max_value = row[5]
	slider.step = row[6]
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.tooltip_text = row[8]
	line.add_child(slider)
	var value := Label.new()
	value.custom_minimum_size.x = 58
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(value)
	var gap := Control.new()
	gap.custom_minimum_size.x = 8
	line.add_child(gap)
	slider.focus_entered.connect(func(): line.modulate = Color(1.0, 0.85, 0.5))      # shows where a controller is
	slider.focus_exited.connect(func(): line.modulate = Color.WHITE)
	_fx_rows[row[0]] = [slider, value]
	slider.value_changed.connect(func(v: float):
		Game.fx_settings.set_number(row[0], v)
		_effects_edited())


func _effects_edited() -> void:
	_sync_effects()
	_sync_visual_status()


func _sync_effects() -> void:
	var fx := Game.fx_settings
	for key: String in _fx_groups:
		_fx_groups[key][0].set_pressed_no_signal(fx.on(key))
		_fx_groups[key][1].visible = fx.on(key)
	for row in fx.FIELDS:
		var v := fx.number(row[0])
		_fx_rows[row[0]][0].set_value_no_signal(v)
		_fx_rows[row[0]][1].text = "%d%%" % roundi(v * 100.0) if row[7] == "%" else "%s %s" % [String.num(v, 2).trim_suffix(".0"), row[7]]


func _sync_hud_opacity() -> void:
	_hud_opacity_label.text = "HUD gauge opacity at rest: %d%%" % roundi(Game.hud_opacity * 100.0)


func _sync_experiment_status() -> void:
	if Game.experiment_snapshot() != _experiment_saved:
		_experiment_status.text = "Unsaved experiment changes — save to keep them on next launch."
	elif _experiment_status.text.begins_with("Unsaved"):
		_experiment_status.text = "Current experiment settings match defaults."


func _save_experiment_defaults() -> void:
	var err := Game.save_experiment_defaults()
	if err == OK:
		_experiment_saved = Game.experiment_snapshot()
		_experiment_status.text = "Saved: " + Game.experiment_defaults_path()
		if TuningStore.development_build():
			_experiment_status.text += " — ready to commit."
	else:
		_experiment_status.text = "Save failed: " + error_string(err)


func _visual_snapshot() -> Array:
	return [Game.style, Game.palette, Game.ink_mode, Game.hud_opacity, Game.illustrated_materials, Game.ink_settings.duplicate(), Game.fx_settings.snapshot()]


func _sync_visual_status() -> void:
	if _visual_snapshot() != _visual_saved:
		_visual_status.text = "Unsaved visual changes — save to keep them on next launch."
	elif _visual_status.text.begins_with("Unsaved"):
		_visual_status.text = "Current visual settings match defaults."


func _save_visual_defaults() -> void:
	var err := Game.save_visual_defaults()
	if err == OK:
		_visual_saved = _visual_snapshot()
		_visual_status.text = "Saved: " + Game.visual_defaults_path()
		if TuningStore.development_build():
			_visual_status.text += " — ready to commit."
	else:
		_visual_status.text = "Save failed: " + error_string(err)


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


func _sync_session() -> void:
	var lab := _lab()
	_selectors["environment"].select(1 if lab != null else 0)
	_selectors["frame"].select(maxi(RigFrames.ORDER.find(Game.frame_id), 0))
	_course_ids = COURSES.duplicate()
	_course_ids.append_array(TrackCatalog.ids())
	_course_ids.append_array(FreeformCatalog.ids())
	var option: OptionButton = _selectors["course"]
	option.clear()
	for id in _course_ids:
		option.add_item(TrackCatalog.menu_title(id) if id.begins_with(TrackCatalog.PREFIX) else Race.course_name(id))
	option.select(maxi(0, _course_ids.find(Game.course_id)))
	_selectors["race"].select(maxi(0, RACE_MODES.find(Game.race_mode)))
	_selectors["ai"].select(maxi(0, Game.AI_POLICIES.find(Game.ai_skill)))
	_selectors["racer_count"].select(Game.racer_count - Game.MIN_RACERS)
	for i in _roster_rows.size():
		_selectors["rival_frame_%d" % i].select(Game.RIVAL_FRAME_CHOICES.find(Game.rival_frame_choice(i)))
	var scenario: int = lab.scenario if lab != null else Game.lab_scenario
	_selectors["scenario"].select(scenario)
	_selectors["wing"].select(LAB.wing_for(scenario))
	_selectors["entry"].select(Game.lab_entry)
	_pending_section = Game.section_test
	_setup_course = ""
	_refresh_session()


func _refresh_session() -> void:
	var in_lab: bool = _selectors["environment"].selected == 1
	_lab_controls.visible = in_lab
	_race_controls.visible = not in_lab
	_selectors["entry"].disabled = _selectors["scenario"].selected < LAB.FIRST_JUMP
	var lab := _lab()
	_export_trial.disabled = lab == null
	var id: String = _course_ids[_selectors["course"].selected]
	var race := get_tree().current_scene as Race
	if _setup_course != id:
		_setup_course = id
		_setup_data = null
		if race != null and id == Game.course_id and race.course is AuthoredCourse:
			_setup_data = race.course.data
		elif id.begins_with(TrackCatalog.PREFIX):
			_setup_data = TrackCatalog.compile(id)
	var freeform := id.begins_with(FreeformCatalog.PREFIX)
	var a_to_b := freeform or id == "descent" or (_setup_data != null and _setup_data.finish_s >= 0.0)
	_selectors["race"].set_item_text(1, "Pack race / A to B" if a_to_b else "Pack race / 3 laps")
	var has_section := _setup_data != null and _setup_data.section_start >= 0.0
	var open_section := _setup_data != null and _setup_data.is_test_road()
	if not has_section:
		_pending_section = false
	elif open_section:
		_pending_section = true
	_section_button.visible = has_section
	_section_button.disabled = open_section
	_section_button.text = "Open section (solo)" if open_section else ("Return to full race" if _pending_section else "Test section (solo)")
	if _pending_section:
		_selectors["race"].select(0)
	_selectors["race"].disabled = _pending_section
	var pack: bool = _selectors["race"].selected == 1
	var grid: OptionButton = _selectors["racer_count"]
	# Only use measured capacity for the loaded full course. A different course
	# or the return from a section has its grid validated on launch by Race.
	var known := race != null and id == Game.course_id and not race.section_test
	var capacity := race.pack_grid.size() if known else Game.MAX_RACERS
	grid.disabled = not pack or capacity < Game.MIN_RACERS
	_selectors["ai"].disabled = not pack
	for i in grid.item_count:
		grid.set_item_disabled(i, i + Game.MIN_RACERS > capacity)
	if pack and known and capacity >= Game.MIN_RACERS and grid.selected + Game.MIN_RACERS > capacity:
		grid.select(capacity - Game.MIN_RACERS)
	_roster_controls.visible = pack and capacity>=Game.MIN_RACERS
	var requested := grid.selected+Game.MIN_RACERS-1
	for i in _roster_rows.size(): _roster_rows[i].visible=i<requested
	_grid_notice.visible = pack or freeform
	_grid_notice.text = ("Safe grid capacity: %d." % capacity) if known else "Safe grid capacity is checked on launch. Smaller grids may reduce the field."
	if freeform: _grid_notice.text += " Freeform Phase 1 supports Predictive only; other policies launch solo."
	if known and capacity < Game.MIN_RACERS and pack:
		_grid_notice.text += " Pack unavailable; launch will use solo."
	if pack and id=="original" and _selectors["ai"].selected==1:
		_grid_notice.text += " Original proving ground uses the legacy flight driver for all policies."
	var same_setup: bool = not in_lab and race != null and id == Game.course_id and RigFrames.ORDER[_selectors["frame"].selected] == Game.frame_id and not pack and not _pending_section
	_clear_ghost.disabled = not same_setup or Game.race_mode != "trial" or Game.section_test


func _set_pending_roster(index: int) -> void:
	for i in _roster_rows.size(): _selectors["rival_frame_%d" % i].select(index)


func _select_environment(i: int) -> void:
	_selectors["environment"].select(i)
	_refresh_session()


func _select_scenario(i: int) -> void:
	_selectors["scenario"].select(i)
	_selectors["wing"].select(LAB.wing_for(i))
	_refresh_session()


func _select_wing(i: int) -> void:
	_select_scenario(LAB.first_for_wing(i))


func _select_race_mode(mode: String) -> void:
	_selectors["race"].select(RACE_MODES.find(mode))
	_refresh_session()


func _select_racer_count(count: int) -> void:
	_selectors["racer_count"].select(clampi(count, Game.MIN_RACERS, Game.MAX_RACERS) - Game.MIN_RACERS)
	_refresh_session()


func _select_course(id: String) -> void:
	if id != _setup_course:
		_pending_section = false
	_refresh_session()


func _toggle_section() -> void:
	_pending_section = not _pending_section
	_refresh_session()


func _launch_session() -> void:
	var in_lab: bool = _selectors["environment"].selected == 1
	var lab := _lab()
	var target_frame: String = RigFrames.ORDER[_selectors["frame"].selected]
	var frame_changed := target_frame != Game.frame_id
	Game.frame_id = target_frame
	if in_lab:
		Game.lab_scenario = _selectors["scenario"].selected
		Game.lab_entry = _selectors["entry"].selected
	else:
		# An explicit menu launch wins over any command-line startup preset,
		# including when the game was opened directly in the lab.
		Game.race_startup_applied = true
		Game.course_id = _course_ids[_selectors["course"].selected]
		Game.race_mode = RACE_MODES[_selectors["race"].selected]
		Game.ai_skill = Game.AI_POLICIES[_selectors["ai"].selected]
		Game.racer_count = _selectors["racer_count"].selected + Game.MIN_RACERS
		Game.rival_frames.clear()
		for i in _roster_rows.size():
			Game.rival_frames.append(Game.RIVAL_FRAME_CHOICES[_selectors["rival_frame_%d" % i].selected])
		Game.section_test = _pending_section
		if not _pending_section: Game.drive_from = {}
	close()
	if in_lab and lab != null and not frame_changed:
		lab.scenario = Game.lab_scenario
		lab.reset_trial()
	elif in_lab != (lab != null):
		get_tree().change_scene_to_file("res://scenes/piloting_lab.tscn" if in_lab else "res://scenes/race.tscn")
	else:
		get_tree().reload_current_scene()


func _confirm_clear_ghost() -> void:
	if is_instance_valid(_ghost_dialog):
		return
	var dialog := ConfirmationDialog.new()
	_ghost_dialog = dialog
	dialog.title = "Clear solo record?"
	dialog.dialog_text = "Delete the best lap and ghost for this course, frame and experiment setup?"
	dialog.confirmed.connect(func():
		var race := get_tree().current_scene as Race
		var path := race._ghost_path() if race != null else Race.ghost_path_for(Game.course_id, Game.frame_id)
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


func _open_rig_panel() -> void:
	var p := get_tree().get_first_node_in_group("rig_panel")
	if p == null:
		p = RigPanel.new()
		p.player = Game.player()
		get_tree().current_scene.add_child(p)
	_open_panel(p)


func open() -> void:
	_last_panel = ""
	_sync()
	visible = true
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(_menu_focus) and _menu_focus.is_visible_in_tree():
		_menu_focus.grab_focus()
	else:
		_first.grab_focus()


func close() -> void:
	if visible:
		_menu_focus = get_viewport().gui_get_focus_owner()
	visible = false
	Game.ui_open = _any_panel_open()
	if not Game.ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _open_panel(p: Node) -> void:
	if p != null and p.has_method("open"):
		if visible:
			_menu_focus = get_viewport().gui_get_focus_owner()
		visible = false
		_last_panel = "frame" if p.is_in_group("tuning_panel") else ("camera" if p.is_in_group("camera_panel") else ("rig" if p.is_in_group("rig_panel") else "mixer"))
		p.open()


func _resume_last_menu() -> void:
	match _last_panel:
		"frame":
			var panel := get_tree().get_first_node_in_group("tuning_panel")
			if panel != null:
				_open_panel(panel)
				return
		"camera":
			_open_camera_panel()
			return
		"rig":
			_open_rig_panel()
			return
		"mixer":
			if Sfx.mixer != null:
				_open_panel(Sfx.mixer)
				return
	open()


## Draw a subtle alternating background without introducing extra controls
## or changing the focus hierarchy.
func stripe(row: Control, index: int) -> void:
	var color := Color(0.13, 0.17, 0.22, 0.55) if index % 2 == 0 else Color(0.08, 0.10, 0.13, 0.55)
	row.draw.connect(func(): row.draw_rect(Rect2(Vector2.ZERO, row.size), color))


func panel_closed() -> void:
	Game.ui_open = _any_panel_open() or visible
	if not Game.ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _any_panel_open() -> bool:
	var tp := get_tree().get_first_node_in_group("tuning_panel")
	var cp := get_tree().get_first_node_in_group("camera_panel")
	var rp := get_tree().get_first_node_in_group("rig_panel")
	return (rp != null and rp.visible) or (tp != null and tp.visible) or (cp != null and cp.visible) or (Sfx.mixer != null and Sfx.mixer.visible)


func _input(event: InputEvent) -> void:
	if Campaign.active: return
	# Popup windows own their own navigation/cancel actions.
	if is_instance_valid(_ghost_dialog) and _ghost_dialog.visible:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is OptionButton and focus.get_popup().visible:
		return
	if focus is ColorPickerButton and focus.get_popup().visible:
		return
	if visible and event is InputEventJoypadButton and event.pressed:
		if event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			var direction := -1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1
			_tabs.current_tab = posmod(_tabs.current_tab + direction, _tabs.get_tab_count())
			_tabs.get_tab_bar().grab_focus()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("compare_feel") and not Game.ui_open:
		_compare_feel()
		return
	if event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		var tp := get_tree().get_first_node_in_group("tuning_panel")
		var cp := get_tree().get_first_node_in_group("camera_panel")
		var rp := get_tree().get_first_node_in_group("rig_panel")
		if rp != null and rp.visible:
			rp.close()
		elif cp != null and cp.visible:
			cp.close()
		elif tp != null and tp.visible:
			tp.close()
		elif Sfx.mixer != null and Sfx.mixer.visible:
			Sfx.mixer.close()
		elif visible:
			close()
		else:
			_resume_last_menu()


## Everything in docs/SPEED_FEEL.md off, then on again, without leaving the road.
func _compare_feel() -> void:
	Game.fx_settings.set_feel(not Game.fx_settings.feel_on())
	_effects_edited()
	Game.say("SPEED FEEL: NEW" if Game.fx_settings.feel_on() else "SPEED FEEL: BASELINE", Color.WHITE)
	var race := get_tree().current_scene as Race
	if race != null:
		race.telemetry.note_settings(race)      # so a recorded race knows which one you drove


func _pilot_slider(parent: Control,title: String,key: String,lo: float,hi: float,step: float) -> void:
	var label := Label.new()
	var slider := HSlider.new()
	slider.min_value=lo
	slider.max_value=hi
	slider.step=step
	slider.value=float(Game.pilot_settings.get(key))
	label.text="%s: %.2f" % [title,slider.value]
	var row := VBoxContainer.new()
	stripe(row, parent.get_child_count())
	parent.add_child(row)
	row.add_child(label)
	row.add_child(slider)
	slider.value_changed.connect(func(value: float):
		Game.pilot_settings.set(key,value)
		label.text="%s: %.2f" % [title,value])
