extends RefCounted
## Camera-only values, shared across both frames and courses. Saved explicitly.
const LOCAL_FILENAME := "camera_tuning.cfg"
const SHARED_FILENAME := "camera.cfg"
const MODES := ["Facing / travel blend", "Facing only", "Travel only", "Speed-adaptive"]
const GROUPS := ["Comfort", "FOV timing", "Framing", "Tracking & look", "Position spring", "Impact & roll", "Controller"]
const FOV_MIN := 40.0
const FOV_MAX := 120.0
# key, label, default, min, max, step, group, description
const FIELDS := [
	["fov_low", "Base vertical FOV (°)", 70.0, 40.0, 110.0, 1.0, "Comfort", "Baseline view at rest. Changes the whole FOV range."],
	["fov_boost", "Speed FOV change (°)", 24.0, -70.0, 80.0, 1.0, "Comfort", "Extra FOV at full effect. Zero = fixed FOV; negative narrows it. Final FOV stays 40–120°."],
	["boost_kick", "Boost FOV kick (°)", 8.0, 0.0, 20.0, 1.0, "Comfort", "Brief widening when boost lights, gone in about half a second. Zero disables it."],
	["speed_framing", "Speed-based pullback", 1.0, 0.0, 1.0, 0.05, "Comfort", "0 = fixed distance and height; 1 = full high-speed distance/height change."],
	["motion_amount", "Camera inertia & effects", 1.0, 0.0, 1.0, 0.05, "Comfort", "0 = direct positional follow, no impact kick, shake or roll. Does not disable tracking or FOV."],
	["fov_start_kmh", "FOV ramp start (km/h)", 90.0, 0.0, 450.0, 5.0, "FOV timing", "Speed where FOV starts changing."],
	["fov_ramp_kmh", "FOV ramp width (km/h)", 270.0, 10.0, 600.0, 5.0, "FOV timing", "Additional speed needed to reach full FOV change; always positive."],
	["fov_response", "FOV response (1/s)", 4.0, 0.2, 16.0, 0.2, "FOV timing", "Higher = adapts faster to speed; lower = more gradual."],
	["distance_low", "Base chase distance (m)", 14.0, 5.0, 45.0, 0.5, "Framing", "How far behind the mech the target camera sits at rest."],
	["distance_high", "Full-speed chase distance (m)", 20.0, 5.0, 60.0, 0.5, "Framing", "Target distance at chassis top speed (before spring lag)."],
	["height_low", "Base camera height (m)", 7.5, 2.0, 30.0, 0.5, "Framing", "Target height above the mech at rest."],
	["height_high", "Full-speed camera height (m)", 10.0, 2.0, 35.0, 0.5, "Framing", "Target height at chassis top speed."],
	["side_offset", "Side offset (m)", 0.0, -10.0, 10.0, 0.25, "Framing", "Moves the camera sideways; does not move its aim point."],
	["aim_height", "Aim height (m)", 2.0, -2.0, 12.0, 0.25, "Framing", "Height of the point the camera aims at, not the camera itself."],
	["look_ahead", "Aim ahead (m)", 18.0, 0.0, 80.0, 1.0, "Framing", "Aim further down the route; larger values move the mech lower in view."],
	["slope_follow", "Slope tracking", 1.0, 0.0, 2.0, 0.05, "Framing", "Adjusts both position and aim on rising/falling roads. Zero disables slope response, not road clearance."],
	["velocity_weight", "Travel-direction blend", 0.55, 0.0, 1.0, 0.05, "Tracking & look", "In blend mode only: 0 follows facing; 1 follows travel direction."],
	["yaw_low", "Tracking turn response at rest (1/s)", 6.0, 0.2, 20.0, 0.2, "Tracking & look", "Higher = quicker automatic rotation toward the desired direction."],
	["yaw_high", "Tracking turn response at speed (1/s)", 10.0, 0.2, 25.0, 0.2, "Tracking & look", "The same rotation response at chassis top speed. Separate from position spring."],
	["look_yaw_range", "Manual look yaw range (°)", 137.5, 0.0, 180.0, 2.5, "Tracking & look", "Right stick horizontal orbit range; zero disables it."],
	["look_pitch_range", "Manual look height range (m)", 3.0, 0.0, 12.0, 0.25, "Tracking & look", "Right stick vertical orbit moves the camera up/down, not a pitch angle."],
	["look_response", "Manual look response (1/s)", 6.0, 0.2, 20.0, 0.2, "Tracking & look", "Higher = quicker stick response and recentering."],
	["spring_stiffness", "Position spring stiffness k", 160.0, 0.0, 400.0, 5.0, "Position spring", "Higher = tighter following; 0 = direct position. Changing k also changes critical damping."],
	["spring_damping", "Position spring damping b", 16.0, 0.0, 40.0, 0.5, "Position spring", "Higher = less rebound but more lag on steady travel. Critical damping = 2 × sqrt(k)."],
	["spring_max_lag", "Position lag limit (m)", 14.0, 0.0, 30.0, 0.5, "Position spring", "Caps displacement from target; also capped at 75% of chase distance to keep the mech in view. Zero = direct."],
	["impact_kick", "Impact inertia kick", 0.35, 0.0, 1.0, 0.05, "Impact & roll", "Adds incoming momentum to the position spring on a hit. Separate from visual shake."],
	["shake_amount", "Impact shake intensity", 1.0, 0.0, 2.0, 0.05, "Impact & roll", "Strength of local translation and rotation after impact. Zero = no shake."],
	["shake_decay", "Shake decay (1/s)", 5.0, 1.0, 15.0, 0.5, "Impact & roll", "Higher = shake disappears sooner."],
	["shake_frequency", "Visual shake frequency (Hz)", 14.0, 4.0, 25.0, 1.0, "Impact & roll", "Oscillation speed of camera shake only; unrelated to controller motors."],
	["wobble_amount", "Corner bank (°)", 1.5, 0.0, 6.0, 0.25, "Impact & roll", "Maximum tilt while cornering. Zero = level horizon between impacts."],
	["rumble_strength", "Road vibration strength", 0.55, 0.0, 1.0, 0.05, "Controller", "Speed-dependent road vibration; zero disables continuous rumble."],
	["rumble_motor_blend", "Road motor blend (fine → heavy)", 0.0, 0.0, 1.0, 0.05, "Controller", "0 = small/fast motor only; 1 = large/slow motor only. Hardware determines actual frequency."],
	["rumble_drift", "Drift vibration retained", 0.25, 0.0, 1.0, 0.05, "Controller", "Fraction of road vibration retained while drifting; 0 = none, 1 = no reduction."],
	["rumble_impact", "Impact vibration strength", 0.65, 0.0, 1.0, 0.05, "Controller", "Separate low-motor impact pulse; zero disables impact vibration."],
]
var values := {}
var mode := 0


func _init() -> void:
	reset_defaults()


func reset_defaults() -> void:
	values.clear()
	for row in FIELDS:
		values[row[0]] = row[2]
	mode = 0


func number(key: String) -> float:
	return float(values[key])


func snapshot() -> Dictionary:
	return {"mode": mode, "values": values.duplicate()}


## FOV uses a single source of truth (m/s input, km/h tuning UI).
func fov_target(speed: float) -> float:
	return clampf(number("fov_low") + number("fov_boost") * speed_ramp(speed), FOV_MIN, FOV_MAX)


## 0 where the FOV starts to change, 1 where it is fully changed.
func speed_ramp(speed: float) -> float:
	return clampf((speed * 3.6 - number("fov_start_kmh")) / maxf(number("fov_ramp_kmh"), 1.0), 0.0, 1.0)


func spring_enabled() -> bool:
	return number("motion_amount") > 0.0 and number("spring_stiffness") > 0.0 and number("spring_max_lag") > 0.0


## The menu uses the same dependencies as the runtime, not hidden UI-only rules.
func inactive_reason(key: String) -> String:
	if key == "velocity_weight" and mode != 0:
		return "Only applies in Facing / travel blend mode."
	if key in ["fov_start_kmh", "fov_ramp_kmh", "fov_response"] and is_zero_approx(number("fov_boost")):
		return "Inactive with fixed FOV."
	if key in ["distance_high", "height_high"] and is_zero_approx(number("speed_framing")):
		return "Inactive with speed-based pullback off."
	if key in ["spring_stiffness", "spring_max_lag", "shake_amount", "wobble_amount"] and is_zero_approx(number("motion_amount")):
		return "Inactive with camera inertia & effects off."
	if key in ["spring_damping", "impact_kick"] and not spring_enabled():
		return "Requires an active position spring."
	if key in ["shake_decay", "shake_frequency"] and (is_zero_approx(number("motion_amount")) or is_zero_approx(number("shake_amount"))):
		return "Requires impact shake."
	if key in ["rumble_motor_blend", "rumble_drift"] and is_zero_approx(number("rumble_strength")):
		return "Requires road vibration."
	return ""


func shared_path() -> String:
	return TuningStore.shared_file(SHARED_FILENAME)


func local_path() -> String:
	return TuningStore.local_file(LOCAL_FILENAME)


func save_path() -> String:
	return shared_path() if TuningStore.development_build() else local_path()


func source_path() -> String:
	if TuningStore.testing() and not TuningStore.shared_test():
		return ""
	return TuningStore.source_path(shared_path(), local_path(), TuningStore.development_build(), TuningStore.shared_test())


func save_snapshot(path: String) -> Error:
	var cfg := ConfigFile.new()
	for row in FIELDS:
		cfg.set_value("camera", row[0], values[row[0]])
	cfg.set_value("camera", "mode", mode)
	return TuningStore.write_config(cfg, path)


func save() -> Error:
	return save_snapshot(save_path())


func load_saved(shared_only := false) -> void:
	load_for(TuningStore.development_build(), shared_only)


func load_for(dev: bool, shared_only := false) -> void:
	reset_defaults()
	if FileAccess.file_exists(shared_path()):
		_apply_file(shared_path())
		if dev or shared_only:
			return
	elif shared_only:
		return
	_apply_file(local_path())


func _apply_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK or not cfg.has_section("camera"):
		push_warning("Unable to read camera tuning: " + path)
		return false
	apply_config(cfg, false)
	return true


func import_local() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(local_path()) != OK or not cfg.has_section("camera"):
		return false
	apply_config(cfg)
	return true


func restore_snapshot(data: Dictionary) -> void:
	values = data["values"].duplicate()
	mode = data["mode"]


func apply_config(cfg: ConfigFile, reset := true) -> void:
	if reset:
		reset_defaults()
	for row in FIELDS:
		var v: Variant = cfg.get_value("camera", row[0], values[row[0]])
		if (v is float or v is int) and is_finite(float(v)):
			values[row[0]] = clampf(float(v), row[3], row[4])
	# Preserve old absolute high-speed endpoints, including intentional narrowing.
	if not cfg.has_section_key("camera", "fov_boost") and cfg.has_section_key("camera", "fov_high"):
		var old_high: Variant = cfg.get_value("camera", "fov_high")
		if (old_high is float or old_high is int) and is_finite(float(old_high)):
			values["fov_boost"] = clampf(float(old_high), FOV_MIN, FOV_MAX) - number("fov_low")
	var stored: Variant = cfg.get_value("camera", "mode", mode)
	if stored is int:
		mode = clampi(stored, 0, MODES.size() - 1)
