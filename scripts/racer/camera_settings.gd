extends RefCounted
## Camera-only values, shared across both frames and courses. Saved explicitly.
const SAVE_PATH := "user://camera_tuning.cfg"
const MODES := ["Stock blend", "Heading", "Velocity", "Speed-adaptive"]
# key, human label, default, min, max, step
const FIELDS := [
	["distance_low", "Distance at low speed (m)", 14.0, 5.0, 45.0, 0.5],
	["distance_high", "Distance at high speed (m)", 20.0, 5.0, 60.0, 0.5],
	["height_low", "Height at low speed (m)", 7.5, 2.0, 30.0, 0.5],
	["height_high", "Height at high speed (m)", 10.0, 2.0, 35.0, 0.5],
	["side_offset", "Side offset (m)", 0.0, -10.0, 10.0, 0.25],
	["aim_height", "Aim height (m)", 2.0, -2.0, 12.0, 0.25],
	["look_ahead", "Look ahead (m)", 18.0, 0.0, 80.0, 1.0],
	["fov_low", "Low-speed FOV (deg)", 70.0, 40.0, 110.0, 1.0],
	["fov_high", "High-speed FOV (deg)", 94.0, 40.0, 120.0, 1.0],
	["fov_response", "FOV response (1/s)", 4.0, 0.2, 16.0, 0.2],
	["yaw_low", "Yaw response at low speed (1/s)", 6.0, 0.2, 20.0, 0.2],
	["yaw_high", "Yaw response at high speed (1/s)", 10.0, 0.2, 25.0, 0.2],
	["velocity_weight", "Stock velocity blend", 0.55, 0.0, 1.0, 0.05],
	["slope_follow", "Slope follow strength", 1.0, 0.0, 2.0, 0.05],
	["look_yaw_range", "Look-around yaw (deg)", 137.5, 0.0, 180.0, 2.5],
	["look_pitch_range", "Look-around height (m)", 3.0, 0.0, 12.0, 0.25],
	["look_response", "Look-around response (1/s)", 6.0, 0.2, 20.0, 0.2],
	["spring_stiffness", "Follow spring k (0 = direct)", 160.0, 0.0, 400.0, 5.0],
	["spring_damping", "Follow damping b", 16.0, 0.0, 40.0, 0.5],
	["spring_max_lag", "Maximum follow lag (m)", 14.0, 0.0, 30.0, 0.5],
	["impact_kick", "Impact spring kick", 0.35, 0.0, 1.0, 0.05],
	["shake_amount", "Impact shake strength", 1.0, 0.0, 2.0, 0.05],
	["shake_decay", "Impact shake decay (1/s)", 5.0, 1.0, 15.0, 0.5],
	["shake_frequency", "Impact shake frequency (Hz)", 14.0, 4.0, 25.0, 1.0],
	["wobble_amount", "Speed / corner roll wobble (deg)", 1.5, 0.0, 6.0, 0.25],
	["rumble_strength", "Controller vibration strength", 0.55, 0.0, 1.0, 0.05],
	["rumble_drift", "Vibration retained in drift", 0.25, 0.0, 1.0, 0.05],
	["rumble_impact", "Controller impact vibration", 0.65, 0.0, 1.0, 0.05],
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


func save() -> Error:
	var cfg := ConfigFile.new()
	for row in FIELDS:
		cfg.set_value("camera", row[0], values[row[0]])
	cfg.set_value("camera", "mode", mode)
	return cfg.save(SAVE_PATH)


func load_saved() -> void:
	reset_defaults()
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for row in FIELDS:
		var v: Variant = cfg.get_value("camera", row[0], row[2])
		if v is float or v is int:
			values[row[0]] = clampf(float(v), row[3], row[4])
	var stored: Variant = cfg.get_value("camera", "mode", 0)
	if stored is int:
		mode = clampi(stored, 0, MODES.size() - 1)
