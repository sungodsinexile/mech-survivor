class_name TuningPanel
extends CanvasLayer
## Esc menu → Tuning → Frame physics: live sliders for every FrameStats value, independent of the driven frame.
## Save writes a Git-trackable snapshot in development or a local override in exports.
## Import Local restores your old tune without writing until you press Save.

var player: Node
var _panel: PanelContainer
var _rows := {}   # prop -> control
var _labels := {}
var _status: Label
var _changes: Label
var _base: Resource
var _saved: Resource
var _names := {}
var _category: OptionButton
var _scroll: ScrollContainer
var _groups := {}
var _details := {}
var _first: Button
var _frame_select: OptionButton
var _title: Label
var _import_button: Button
var _target: Resource
var _working := {}
var _snapshots := {}
var _focus: Control
var _compare := {}
var _save_all_button: Button
var _performance: Label
const FramePerformance := preload("res://scripts/racer/frame_performance.gd")
const GROUPS := {
	"Speed": ["top_speed", "accel", "accel_falloff", "coast_drag", "brake", "overspeed_drag"],
	"Steering": ["turn_low", "turn_high", "grip", "slide_scrub", "steer_saturation", "yaw_accel"],
	"Road contact": ["road_hold", "suspension_travel", "load_grip"],
	"Slope momentum": ["slope_gravity_scale", "slope_speed_band", "slope_landing_transfer"],
	"Drift": ["drift_turn", "drift_min_speed", "power_slide_grip", "power_slide_scrub"],
	"Jump & jets": ["jump_speed", "jet_lift", "jet_push", "air_turn", "gravity", "hard_land", "land_loss"],
	"Forward boost": ["sustain_accel", "sustain_burn", "sustain_speed_factor"],
	"Lateral thrust": ["side_delta_v", "side_duration", "side_cost", "side_cooldown", "side_grip_factor"],
	"Hybrid vectoring": ["hybrid_kick_accel", "hybrid_falloff", "hybrid_sustain_accel", "hybrid_ignition_cost", "hybrid_sustain_burn", "hybrid_ignition_cooldown", "hybrid_rearm_time"],
	"Resources": ["fuel_max", "armor_max", "energy_recharge_rate", "armor_recharge_rate", "resource_recharge_delay", "impact_charge_cost", "armor_cushion", "grind_charge_cost"],
	"Collision & mass": ["crash_speed", "crash_angle_deg", "scrape_loss", "scrape_grind", "crash_keep", "spin_time", "mass"],
	"Combat": ["contact_impulse_scale", "contact_scrub", "contact_grip_floor", "contact_recovery", "melee_cost", "melee_range", "melee_impulse", "melee_cooldown", "blade_reach", "blade_width", "blade_cost", "blade_impulse", "blade_recoil", "reflex_recoil", "ranged_cost", "ranged_reach", "ranged_speed", "ranged_cooldown", "ranged_disruption", "ranged_damage", "ranged_lock_angle", "ranged_knockback"],
	"Performance comparison": [],
}
const DISPLAY_NAMES := {
	"contact_impulse_scale": "Body contact impulse multiplier",
	"contact_scrub": "Forward speed loss fraction",
	"contact_grip_floor": "Impact grip floor",
	"contact_recovery": "Grip recovery duration (s)",
	"melee_cost": "Shove energy cost",
	"melee_range": "Shove selection range (m)",
	"melee_impulse": "Shove equal-mass delta-v (m/s)",
	"melee_cooldown": "Attack cooldown (s)",
	"blade_reach": "Blade forward reach (m)",
	"blade_width": "Blade lateral half-width (m)",
	"blade_cost": "Blade energy cost",
	"blade_impulse": "Blade equal-mass delta-v (m/s)",
	"blade_recoil": "Blade recoil fraction",
	"reflex_recoil": "Reflex shove recoil fraction",
	"ranged_cost": "Shot energy cost",
	"ranged_reach": "Shot range (m)",
	"ranged_speed": "Projectile world speed (m/s)",
	"ranged_cooldown": "Shot cooldown (s)",
	"ranged_disruption": "Shot disruption strength",
	"ranged_damage": "Shot armor damage",
	"ranged_lock_angle": "Lock cone half-angle (deg)",
	"ranged_knockback": "Concussive lateral delta-v (m/s)",
	"top_speed": "Top speed (m/s)",
	"accel": "Launch acceleration (m/s²)",
	"accel_falloff": "Acceleration falloff",
	"coast_drag": "Coasting drag (m/s²)",
	"brake": "Brake deceleration (m/s²)",
	"overspeed_drag": "Overspeed drag (m/s²)",
	"turn_low": "Low-speed turn rate (rad/s)",
	"turn_high": "High-speed turn rate (rad/s)",
	"grip": "Ground grip (m/s²)",
	"slide_scrub": "Slip speed loss",
	"steer_saturation": "Steering saturation",
	"yaw_accel": "Yaw acceleration (rad/s²)",
	"road_hold": "Road hold (m/s²)",
	"slope_gravity_scale": "Slope gravity fraction",
	"slope_speed_band": "Downhill overspeed band",
	"slope_landing_transfer": "Downhill landing retention",
	"suspension_travel": "Suspension travel (m)",
	"load_grip": "Grip from road load",
	"drift_turn": "Drift turn rate (rad/s)",
	"drift_min_speed": "Drift entry speed (m/s)",
	"power_slide_grip": "Orientation drift grip fraction",
	"power_slide_scrub": "Orientation drift scrub multiplier",
	"jump_speed": "Hop velocity (m/s)",
	"jet_lift": "Jet lift (m/s²)",
	"jet_push": "Jet forward push (m/s²)",
	"air_turn": "Air steering fraction",
	"gravity": "Gravity (m/s²)",
	"hard_land": "Hard landing threshold (m/s)",
	"land_loss": "Hard landing speed loss",
	"sustain_accel": "Sustained acceleration (m/s²)",
	"sustain_burn": "Sustained charge burn / s",
	"sustain_speed_factor": "Sustained top speed multiplier",
	"side_delta_v": "Shunt velocity (m/s)",
	"side_duration": "Shunt duration (s)",
	"side_cost": "Shunt charge cost",
	"side_cooldown": "Shunt cooldown (s)",
	"side_grip_factor": "Shunt grip fraction",
	"hybrid_kick_accel": "Initial extra acceleration (m/s²)",
	"hybrid_falloff": "Kick falloff time (s)",
	"hybrid_sustain_accel": "Held acceleration (m/s²)",
	"hybrid_ignition_cost": "Ignition charge cost",
	"hybrid_sustain_burn": "Held charge burn / s",
	"hybrid_ignition_cooldown": "Shared ignition cooldown (s)",
	"hybrid_rearm_time": "Neutral rearm time (s)",
	"fuel_max": "Energy capacity",
	"armor_max": "Armor capacity",
	"energy_recharge_rate": "Energy recharge (charge / s)",
	"armor_recharge_rate": "Armor recharge (charge / s)",
	"resource_recharge_delay": "Impact recharge delay (s)",
	"impact_charge_cost": "Impact charge cost",
	"armor_cushion": "Charged armor cushion",
	"grind_charge_cost": "Grinding charge cost / s",
	"crash_speed": "Crash threshold (m/s)",
	"crash_angle_deg": "Minimum crash angle (°)",
	"scrape_loss": "Scrape speed loss fraction",
	"scrape_grind": "Wall grind deceleration (m/s²)",
	"crash_keep": "Crash speed retained",
	"spin_time": "Forced spinout duration (s)",
	"mass": "Relative mass",
}
const DESCRIPTIONS := {
	"contact_impulse_scale": "Average of both frames; multiplies mutual normal impulse in enhanced contact.",
	"contact_scrub": "Outgoing impact: forward speed removed at 8 m/s transferred velocity, scaled by severity.",
	"contact_grip_floor": "Outgoing impact: worst temporary grip fraction at full severity. No control lock.",
	"contact_recovery": "Outgoing impact: seconds for grip to recover, scaled by severity.",
	"melee_cost": "Prepaid from propulsion energy, even if the target escapes.",
	"melee_range": "Initial targeting only. The extended hand still has to reach the rival.",
	"melee_impulse": "Equal-mass velocity transfer with mutual recoil; weight changes the result.",
	"melee_cooldown": "Minimum time between attempted attacks, plus animation recovery.",
	"blade_reach": "Maximum forward center gap at strike time; selection predicts closing motion during windup.",
	"blade_width": "Maximum lateral center gap at strike time. The blade displaces the rival toward its side.",
	"blade_cost": "Charge prepaid when a forward intercept is selected; no refund for a miss.",
	"blade_impulse": "Lateral velocity transfer for equal masses. Uses the existing outgoing grip and speed scrub.",
	"blade_recoil": "Fraction of mutual impulse returned to the attacker; deliberate arcade concession.",
	"reflex_recoil": "Fraction of shove impulse returned to the attacker; no charge is taken by reflex shoves.",
	"ranged_cost": "Paid from energy on every shot, even a miss. Armor is never used.",
	"ranged_reach": "Maximum distance the projectile travels; no homing.",
	"ranged_speed": "Fixed world-space speed; assisted shots lead a target once, then travel straight.",
	"ranged_cooldown": "Time between shots. One shot per button press.",
	"ranged_disruption": "Outgoing speed scrub and grip disruption, scaled by target mass. No forced spin.",
	"ranged_damage": "Armor lost on a hit (before mass scaling).",
	"ranged_lock_angle": "Forward cone for target acquisition. A valid current target stays locked for five extra degrees, but never through cover.",
	"ranged_knockback": "Actual sideways velocity added by the concussive mode, divided by target mass. Distinct from the grip/speed disruption slider.",
	"top_speed": "Top speed on the road at full throttle.",
	"accel": "Acceleration from a standstill (m/s²).",
	"accel_falloff": "How long the pull lasts toward top speed: higher keeps pulling hard near the top.",
	"coast_drag": "Slowing when you let go of the throttle (m/s²).",
	"brake": "L2 brake (m/s²).",
	"overspeed_drag": "Deceleration while travelling above base top speed.",
	"turn_low": "Turn rate at walking pace (rad/s).",
	"turn_high": "Turn rate at top speed (rad/s): lower = harder to hold a line at speed.",
	"grip": "Sideways grip (m/s²). Low grip slides: twitchy, on the edge.",
	"slide_scrub": "Speed lost per m/s of slide, per second.",
	"steer_saturation": "Suppresses yaw exceeding available grip; corrective steering stays unrestricted.",
	"yaw_accel": "Rate of yaw response. Zero = instantaneous.",
	"slope_gravity_scale": "Fraction of gravity accelerating along the surface. Uphill slows, downhill accelerates; 0 restores old ground forces.",
	"slope_speed_band": "Extra downhill speed range before full overspeed drag returns. Scales with grade; 0 restores fixed drag.",
	"slope_landing_transfer": "Retain incoming tangent velocity on a matched downhill touchdown. Hard impacts still lose speed; 0 restores old landing.",
	"road_hold": "Pull onto the road on top of gravity. Lower = thrown by gentler crests. Gravity also counts, on the road and in the air.",
	"suspension_travel": "How far the road can drop away before you are airborne. Higher soaks up bigger bumps.",
	"load_grip": "Dips press you down for more grip, crests go light. 0 = grip ignores the shape of the road.",
	"drift_turn": "Body turn rate while drifting.",
	"power_slide_grip": "Fraction of ordinary ground grip retained while orientation drifting.",
	"power_slide_scrub": "Multiplier on ordinary slip loss while orientation drifting.",
	"hybrid_kick_accel": "Extra initial acceleration in the selected direction. Falls to zero; the held acceleration is additional.",
	"hybrid_falloff": "Time for the prepaid kick to decay linearly. An uninterrupted flick adds peak × time / 2 m/s before grip and speed limits.",
	"hybrid_sustain_accel": "Continuous acceleration in any of the eight sectors; retain control during the ignition cooldown.",
	"hybrid_ignition_cost": "Prepaid once for a valid kick. Release or interruption does not refund it.",
	"hybrid_sustain_burn": "Charge consumed per second of applied held thrust. Only pays for delivered acceleration.",
	"hybrid_ignition_cooldown": "Minimum seconds between kicks, shared across all directions. No automatic ignition while holding.",
	"hybrid_rearm_time": "Minimum neutral-stick time before another kick can start. Pressing early still sustains thrust, but cannot queue a kick.",
	"fuel_max": "Maximum energy charge; does not affect armor capacity, damage or recharge.",
	"armor_max": "Maximum armor charge; larger reserves survive more damage or overboost, but take longer to refill.",
	"jump_speed": "✕ tap: hop speed (m/s up).",
	"jet_lift": "Hold ✕ in the air: upward thrust (gravity is below).",
	"jet_push": "Forward push while jetting with the throttle held (m/s²).",
	"air_turn": "Steering in the air, as a fraction of on the ground.",
	"sustain_accel": "Extra forward acceleration applied while the boost button is held (m/s²).",
	"sustain_burn": "Seconds-of-jet capacity burned per second of full boost.",
	"sustain_speed_factor": "Upper forward speed in the capped comparator, relative to base top speed. Resource-limited mode uses a separate experimental 2x safety ceiling.",
	"side_delta_v": "Total sideways velocity added by a full shunt (m/s), before grip acts.",
	"side_duration": "Duration over which the impulse is delivered.",
	"side_cost": "Energy units paid on activation; no refund if interrupted.",
	"side_grip_factor": "Grip during the shunt relative to ordinary grip; returns immediately after thrust.",
	"energy_recharge_rate": "Absolute charge regenerated per second, independent of capacity. At zero, release propulsion to recharge.",
	"armor_recharge_rate": "Absolute armor charge regenerated per second; paused while using armor for overboost.",
	"resource_recharge_delay": "Seconds after impact before either pool can regenerate.",
	"impact_charge_cost": "Absolute armor charge spent on a wall impact at crash_speed; larger armor reserves withstand more hits.",
	"armor_cushion": "Maximum extra collision loss absorbed by charged armor (not normal momentum).",
	"grind_charge_cost": "Absolute armor charge per second spent when grinding against a wall.",
	"crash_speed": "A wall crash requires this inward speed and the minimum angle.",
	"crash_angle_deg": "Measured from parallel travel along the wall. Shallower hits scrape. Zero restores speed-only crashes.",
	"scrape_loss": "A scrape right at the crash threshold costs this fraction of your speed.",
	"scrape_grind": "Grinding along a wall slows you this much (m/s²).",
	"crash_keep": "Speed you keep after a crash.",
	"spin_time": "Duration of forced spinout; active recovery bypasses it.",
	"hard_land": "Landing this fast (m/s down) is a hard landing...",
	"land_loss": "...and costs this fraction of your speed.",
	"mass": "Relative inertia in racer-to-racer contact.",
	"drift_min_speed": "Minimum speed for initiating a drift.",
	"side_cooldown": "Minimum time between lateral shunts.",
	"gravity": "Downward acceleration on ground and in air.",
}


func _ready() -> void:
	add_to_group("tuning_panel")
	layer = 20
	_panel = PanelContainer.new()
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_panel.offset_left = 12
	_panel.offset_top = 12
	_panel.offset_right = 540
	_panel.offset_bottom = -12
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.08, 0.94)
	sb.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	_panel.add_child(vb)
	_title = Label.new()
	vb.add_child(_title)
	var hb := HBoxContainer.new()
	vb.add_child(hb)
	for b in [["Back", func(): close(); DevMenu.open()], ["Save frame", _save], ["Copy changes", _copy], ["Open save folder", _open_folder]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.pressed.connect(b[1])
		hb.add_child(btn)
		if _first == null:
			_first = btn
	var hb2 := HBoxContainer.new()
	vb.add_child(hb2)
	for b in [["Undo unsaved", _revert], ["Factory defaults", _defaults], ["Import local", _import_local]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.pressed.connect(b[1])
		if b[0] == "Import local":
			_import_button = btn
		hb2.add_child(btn)
	var frame_bar := HBoxContainer.new()
	vb.add_child(frame_bar)
	_frame_select = OptionButton.new()
	_frame_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame_bar.add_child(_frame_select)
	_frame_select.item_selected.connect(_select_edit_frame)
	_save_all_button = Button.new()
	_save_all_button.text = "Save all edited frames"
	_save_all_button.pressed.connect(_save_all)
	frame_bar.add_child(_save_all_button)
	_category = OptionButton.new()
	for group in GROUPS:
		_category.add_item(group)
	_category.item_selected.connect(_show_group)
	vb.add_child(_category)
	_changes = _help("")
	vb.add_child(_changes)
	_status = _help("")
	vb.add_child(_status)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(_scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(list)
	for group in GROUPS:
		var section := VBoxContainer.new()
		section.add_theme_constant_override("separation", 12)
		list.add_child(section)
		_groups[group] = section
	_performance = _help("")
	_groups["Performance comparison"].add_child(_performance)
	for id in RigFrames.ORDER:
		var t: Resource = player.tuning if id == player.tuning.frame_id else TuningStore.runtime_preset(id)
		_working[id] = t
		_snapshots[id] = Game.frame_drafts[id]["saved"].duplicate() if Game.frame_drafts.has(id) else t.duplicate()
	_target = player.tuning
	_build_rows(list)
	_select_edit_frame(RigFrames.ORDER.find(DevMenu.edit_frame) if DevMenu.edit_frame in RigFrames.ORDER else RigFrames.ORDER.find(player.tuning.frame_id))
	_show_group(clampi(DevMenu.frame_category, 0, _category.item_count - 1), false)
	visible = false


func _help(message: String) -> Label:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 14)
	label.modulate = Color(0.77, 0.81, 0.87)
	return label


func _show_group(index: int, reset_scroll := true) -> void:
	_category.select(index)
	for group in _groups:
		_groups[group].visible = group == _category.get_item_text(index)
	DevMenu.frame_category = index
	if reset_scroll:
		_scroll.scroll_vertical = 0
		DevMenu.frame_scroll = 0


func _select_edit_frame(index: int) -> void:
	var id: String = RigFrames.ORDER[index]
	DevMenu.edit_frame = id
	_target = _working[id]
	_saved = _snapshots[id]
	_base = TuningStore.baseline(_target)
	_title.text = "FRAME PHYSICS — driving %s" % str(player.tuning.frame_id).capitalize()
	_import_button.disabled = not TuningStore.development_build() or not FileAccess.file_exists(TuningStore.local_path_for(_target))
	_status.text = _source_message()
	if Game.frame_drafts.has(id):
		_status.text = "Unsaved session draft. Save to " + TuningStore.path_for(_target)
	_sync()
	_refresh()


func _build_rows(list: VBoxContainer) -> void:
	var t: Resource = player.tuning
	var properties := {}
	for prop in t.get_property_list():
		if prop["name"] in TuningStore.props(t):
			properties[prop["name"]] = prop
	for group in GROUPS:
		for pname in GROUPS[group]:
			if properties.has(pname) and not _rows.has(pname):
				_build_row(_groups[group], properties[pname], t)
	# Don't silently lose new exported tuning values.
	for pname in properties:
		if not _rows.has(pname):
			if not _groups.has("Other"):
				var other := VBoxContainer.new()
				list.add_child(other)
				_groups["Other"] = other
				_category.add_item("Other")
			_build_row(_groups["Other"], properties[pname], t)


func _build_row(section: VBoxContainer, prop: Dictionary, t: Resource) -> void:
	var pname: String = prop["name"]
	var row := VBoxContainer.new()
	DevMenu.stripe(row, section.get_child_count())
	section.add_child(row)
	var header := HBoxContainer.new()
	row.add_child(header)
	var lab := Label.new()
	lab.text = DISPLAY_NAMES.get(pname, pname.capitalize())
	_names[pname] = lab.text
	lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(lab)
	var val := Label.new()
	header.add_child(val)
	if prop["type"] == TYPE_BOOL:
		var cb := CheckBox.new()
		cb.button_pressed = t.get(pname)
		cb.toggled.connect(func(on: bool): _target.set(pname, on); _apply_edit())
		header.add_child(cb)
		_rows[pname] = cb
	else:
		var lo := 0.0
		var hi := 100.0
		var step := 1.0 if prop["type"] == TYPE_INT else 0.01
		if prop["hint"] == PROPERTY_HINT_RANGE:
			var parts: PackedStringArray = str(prop["hint_string"]).split(",")
			lo = float(parts[0])
			hi = float(parts[1])
			if parts.size() > 2:
				step = float(parts[2])
		var sl := HSlider.new()
		sl.min_value = lo
		sl.max_value = hi
		sl.step = step
		sl.value = t.get(pname)
		val.text = _fmt(sl.value)
		sl.value_changed.connect(func(v: float):
			if prop["type"] == TYPE_INT: _target.set(pname, int(v))
			else: _target.set(pname, v)
			val.text = _fmt(v)
			_apply_edit())
		row.add_child(sl)
		_rows[pname] = sl
	var detail := _help(DESCRIPTIONS.get(pname, ""))
	row.add_child(detail)
	var comparison := _help("")
	row.add_child(comparison)
	_compare[pname] = comparison
	_details[pname] = [row, detail, val]
	_labels[pname] = lab


func _inactive_reason(pname: String) -> String:
	if pname.begins_with("hybrid_") and Game.boost_input_mode != "hybrid":
		return "Select Right stick (hybrid kick + sustain) in Experiments."
	if Game.boost_input_mode == "hybrid" and pname in ["sustain_accel", "sustain_burn", "side_delta_v", "side_duration", "side_cost", "side_cooldown"]:
		return "Used by the baseline and impulse-vector modes; hybrid has its own thrust settings."
	if (pname.begins_with("melee_") or pname.begins_with("blade_")) and Game.contact_mode != "blade":
		return "Select Contextual melee (blade + shove) in Experiments."
	if pname in ["road_hold", "suspension_travel", "load_grip"] and Game.road_mode != "hold":
		return "Select Road hold in Experiments."
	if pname == "spin_time" and player.active_recovery:
		return "Only used when active crash recovery is off (lab experiment)."
	return ""


func _fmt(v: float) -> String:
	return TuningStore._fmt(v)


func _sync() -> void:
	for pname in _rows:
		var ctl: Control = _rows[pname]
		if ctl is HSlider:
			(ctl as HSlider).set_value_no_signal(_target.get(pname))
			var val: Label = _details[pname][2]
			val.text = _fmt(_target.get(pname))
		elif ctl is CheckBox:
			(ctl as CheckBox).set_pressed_no_signal(_target.get(pname))


## Apply only to matching frames; keep independent live resources for each machine.
func _apply_edit() -> void:
	var id: String = _target.frame_id
	for mech in get_tree().get_nodes_in_group("race_mech"):
		if mech.tuning.frame_id != id:
			continue
		if mech.tuning != _target:
			for pname in _rows:
				mech.tuning.set(pname, _target.get(pname))
		mech._recalc()
	if TuningStore.diff(_target, _saved).is_empty():
		Game.frame_drafts.erase(id)
	else:
		Game.frame_drafts[id] = {"working": _target.duplicate(), "saved": _saved.duplicate()}
	_refresh()


## Marks changes from the last loaded/saved snapshot, including inactive parameters.
func _refresh() -> void:
	_refresh_performance()
	var n := 0
	for pname in _rows:
		var reason := _inactive_reason(pname)
		var ctl: Control = _rows[pname]
		if ctl is HSlider:
			ctl.editable = reason.is_empty()
		elif ctl is CheckBox:
			ctl.disabled = not reason.is_empty()
		ctl.focus_mode = Control.FOCUS_ALL if reason.is_empty() else Control.FOCUS_NONE
		_details[pname][0].modulate = Color.WHITE if reason.is_empty() else Color(0.65, 0.65, 0.65)
		_details[pname][1].text = DESCRIPTIONS.get(pname, "") if reason.is_empty() else reason
		var changed: bool = TuningStore._differs(_saved.get(pname), _target.get(pname))
		(_labels[pname] as Label).modulate = Color(1.0, 0.8, 0.35) if changed else Color.WHITE
		(_labels[pname] as Label).text = ("* " if changed else "") + str(_names.get(pname, pname))
		if changed:
			n += 1
		var values := PackedStringArray()
		for id in RigFrames.ORDER:
			if id != _target.frame_id:
				values.append("%s: %s" % [id.capitalize(), TuningStore._fmt(_working[id].get(pname))])
		_compare[pname].text = "   •   ".join(values)
	var dirty_frames := 0
	for id in RigFrames.ORDER:
		var dirty := not TuningStore.diff(_working[id], _snapshots[id]).is_empty()
		if dirty:
			dirty_frames += 1
		var text := "Edit %s%s%s" % [id.capitalize(), " (driving)" if id == player.tuning.frame_id else "", " *" if dirty else ""]
		var index := RigFrames.ORDER.find(id)
		if index >= _frame_select.item_count:
			_frame_select.add_item(text)
		else:
			_frame_select.set_item_text(index, text)
	_frame_select.select(RigFrames.ORDER.find(_target.frame_id))
	_save_all_button.disabled = dirty_frames == 0
	_changes.text = "%d unsaved change%s (marked *) · %d from factory" % [n, "" if n == 1 else "s", TuningStore.diff(_target, _base).size()]


func _refresh_performance() -> void:
	var reserve: float = Game.pilot_settings.armor_reserve
	var lines := PackedStringArray(["HYBRID PROPULSION — live drafts", "Theoretical flat-road limits; no impacts, steering or terrain. Armor reserve: %d%% (AI policy only). Capped-mode hybrid estimates; resource-limited acceleration is not modeled." % roundi(reserve * 100.0)])
	for id in RigFrames.ORDER:
		var d := FramePerformance.metrics(_working[id], reserve)
		lines.append("\n%s%s" % [id.capitalize(), " (editing)" if id == _target.frame_id else ""])
		lines.append("Capped-mode base / boosted ceiling: %.0f / %.0f km/h" % [d.base_kmh, d.ceiling_kmh])
		lines.append("Kick: %.1f m/s · %.1f /charge | Held: %.1f m/s per charge" % [d.kick_dv, d.kick_efficiency, d.sustain_efficiency])
		lines.append("Full-power endurance: %.2fs energy + %.2fs armor" % [d.energy_seconds, d.armor_seconds])
		lines.append("Refill from empty: %.1fs energy / %.1fs armor" % [d.energy_refill_seconds, d.armor_refill_seconds])
		lines.append("Ceiling maintenance: %.3f charge/s · net after energy regen %+.3f" % [d.ceiling_burn, d.ceiling_net_burn] if d.ceiling_reachable else "Ceiling cannot be sustained against overspeed drag alone.")
		if d.ceiling_reachable and d.ceiling_net_burn <= 0.0:
			lines.append("Energy can sustain this speed indefinitely on an ideal straight, while the pool remains nonempty.")
		lines.append("Grip-only turn radius at 80 m/s: %.0f m" % d.grip_radius_at_80)
	_performance.text = "\n".join(lines)


func _source_message() -> String:
	var source := TuningStore.source_for(_target)
	var destination := TuningStore.path_for(_target)
	if source.is_empty():
		return "Factory values loaded. Save to " + destination
	if source != destination and TuningStore.development_build():
		return "Local tune loaded (no shared file yet). Save to " + destination + " to commit it."
	return "Loaded " + source + "\nSave destination: " + destination


func _save() -> void:
	var res := TuningStore.save(_target)
	if res["ok"]:
		_saved = _target.duplicate()
		_snapshots[_target.frame_id] = _saved
		Game.frame_drafts.erase(_target.frame_id)
		_refresh()
		_status.text = "Saved %d values to %s. %s" % [res["count"], res["path"], "Ready to commit." if TuningStore.development_build() else "Local player settings."]
		Game.say("TUNING SAVED", Color(0.6, 1.0, 0.7))
	else:
		_status.text = "Save FAILED (error %d) — values remain unsaved. %s" % [res["err"], res["path"]]
	print("[tuning] ", _status.text)


func _save_all() -> void:
	var saved_ids := PackedStringArray()
	var failed_ids := PackedStringArray()
	for id in RigFrames.ORDER:
		if TuningStore.diff(_working[id], _snapshots[id]).is_empty():
			continue
		var result := TuningStore.save(_working[id])
		if result["ok"]:
			_snapshots[id] = _working[id].duplicate()
			Game.frame_drafts.erase(id)
			saved_ids.append(id.capitalize())
		else:
			failed_ids.append(id.capitalize())
	_saved = _snapshots[_target.frame_id]
	_refresh()
	_status.text = "Saved: " + ", ".join(saved_ids) if not saved_ids.is_empty() else "No frames saved."
	if not failed_ids.is_empty():
		_status.text += " Failed (still unsaved): " + ", ".join(failed_ids)


func _copy_from(src: Resource) -> void:
	for pname in TuningStore.props(_target):
		_target.set(pname, src.get(pname))
	_sync()
	_apply_edit()


func _revert() -> void:
	_copy_from(_saved)
	_status.text = "Restored last loaded or saved snapshot."


func _defaults() -> void:
	_copy_from(_base)
	_status.text = "Factory values restored. Save to publish them."


func _import_local() -> void:
	var imported := TuningStore.import_local(_target)
	if imported == null:
		_status.text = "No readable local tune found."
		return
	_copy_from(imported)
	_status.text = "Local tune imported. Review, then Save to share. Original file is unchanged."


func _copy() -> void:
	var txt := TuningStore.report(_target)
	DisplayServer.clipboard_set(txt)
	_status.text = "Copied change report to clipboard."
	print(txt)


func _open_folder() -> void:
	OS.shell_open(ProjectSettings.globalize_path(TuningStore.path_for(_target)).get_base_dir())


func open() -> void:
	visible = true
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_sync()
	_refresh()
	if is_instance_valid(_focus) and _focus.is_visible_in_tree() and _focus.focus_mode != Control.FOCUS_NONE:
		_focus.grab_focus()
	else:
		_first.grab_focus()
	_scroll.set_deferred("scroll_vertical", DevMenu.frame_scroll)


func close() -> void:
	DevMenu.frame_scroll = _scroll.scroll_vertical
	_focus = get_viewport().gui_get_focus_owner()
	visible = false
	DevMenu.panel_closed()
