extends RefCounted
## Every number and colour in RigFrames that can be changed in Esc -> Visuals -> Racer motion & IK.
## One file per machine, tuning/rig_light.cfg and so on, saved the same way as frame physics.
##
## To add a slider: put the number in RigFrames, then add a row here. The menu builds itself.

signal changed(frame_id: String)

const GROUPS := ["Weight & character", "Arms: swing & shake", "Arms: turning", "Thrusters", "Body springs", "Body reactions",
	"Legs & stride", "Pilot", "Flames, soot & dust", "Colours"]
const POSES := {"coast": "Coasting", "skate": "Throttle", "boost": "Boosting", "brake": "Braking", "drift": "Drifting", "air": "Airborne", "jet": "Jump jets", "spin": "Spinning out"}
## path in RigFrames, label, min, max, step, group, description. "/x" picks one axis.
const ROWS := [
	["pace", "Pace", 0.3, 2.0, 0.01, "Weight & character", "How quickly the whole body moves between poses. Lower = heavier. Multiplies every body spring speed."],
	["damp", "Body damping", 0.3, 2.0, 0.01, "Weight & character", "Lower = more wobble after a landing or a turn. Multiplies every body spring's damping, not the arms or thrusters."],
	["sway", "Sway", 0.0, 3.0, 0.05, "Weight & character", "How far the body is thrown by braking, bumps and turns."],
	["move_time", "Attack duration", 0.6, 1.8, 0.05, "Weight & character", "Stretches shoves, blade strikes, kicks and spins. Not only looks: it also changes when a melee hit lands."],

	["follow/arm_hz", "Arm spring speed (Hz)", 0.5, 8.0, 0.1, "Arms: swing & shake", "Lower = long, slow swings. Higher = tight and mechanical."],
	["follow/arm_damp", "Arm damping", 0.2, 1.5, 0.01, "Arms: swing & shake", "Under 0.5 keeps flapping, 0.6 to 0.8 rocks once and settles, 1 and over never overshoots."],
	["follow/swing", "Swing from acceleration", 0.0, 0.02, 0.0005, "Arms: swing & shake", "Metres the hands lag per m/s² of push."],
	["follow/swing_max", "Swing limit (m)", 0.0, 0.8, 0.01, "Arms: swing & shake", "The most a push can move the hands."],
	["follow/wrist", "Claw trail", 0.0, 0.4, 0.01, "Arms: swing & shake", "How far the claw bends back behind a moving arm. High values look like paper."],
	["follow/buffet", "Shake at speed (m)", 0.0, 0.06, 0.001, "Arms: swing & shake", "Constant up and down shake at full speed. A little goes a long way."],
	["follow/buffet_hz", "Shake rate (Hz)", 0.5, 12.0, 0.1, "Arms: swing & shake", "Fast and small feels like vibration. Slow feels like flapping."],
	["follow/kick_arms/y", "Boost jolt, up (m/s)", -3.0, 3.0, 0.1, "Arms: swing & shake", "Speed given to the hands the moment boost lights."],
	["follow/kick_arms/z", "Boost jolt, back (m/s)", -4.0, 6.0, 0.1, "Arms: swing & shake", "Speed given to the hands the moment boost lights."],

	["follow/inside/x", "Inside hand, out (m)", -0.2, 1.2, 0.05, "Arms: turning", "Where the hand on the inside of the turn goes at full steer."],
	["follow/inside/y", "Inside hand, up (m)", -1.2, 1.2, 0.05, "Arms: turning", "Negative reaches down for the road."],
	["follow/inside/z", "Inside hand, back (m)", -1.0, 1.0, 0.05, "Arms: turning", "Negative is forward. Hard to see from the chase camera."],
	["follow/outside/x", "Outside hand, out (m)", -0.2, 1.2, 0.05, "Arms: turning", "Where the hand on the outside of the turn goes at full steer."],
	["follow/outside/y", "Outside hand, up (m)", -1.2, 1.2, 0.05, "Arms: turning", "Positive raises it for balance, or to guard."],
	["follow/outside/z", "Outside hand, back (m)", -1.0, 1.0, 0.05, "Arms: turning", "Negative is forward. Hard to see from the chase camera."],
	["follow/elbow/x", "Elbow points out", 0.0, 1.5, 0.05, "Arms: turning", "The three elbow values are a direction. Only their proportions matter."],
	["follow/elbow/y", "Elbow points up", -1.0, 1.0, 0.05, "Arms: turning", "Negative drops the elbows."],
	["follow/elbow/z", "Elbow points back", 0.1, 1.5, 0.05, "Arms: turning", "Keep some of this, or the elbow can fold the wrong way."],

	["follow/thr_hz", "Thruster spring speed (Hz)", 0.5, 8.0, 0.1, "Thrusters", "How quickly they swing to their angle."],
	["follow/thr_damp", "Thruster damping", 0.2, 1.5, 0.01, "Thrusters", "Lower swings past the angle and comes back."],
	["follow/aim", "Aim when steering (rad)", -0.8, 0.8, 0.01, "Thrusters", "Yaw at full steer. Positive throws the exhaust to the outside of the turn."],
	["follow/aim_shunt", "Aim on side thrust (rad)", -0.8, 0.8, 0.01, "Thrusters", "Yaw while side thrust fires."],
	["follow/splay", "Splay when not boosting (rad)", 0.0, 0.4, 0.01, "Thrusters", "Turns a pair of nozzles apart. They close up on boost. No effect on a single engine you see from behind."],
	["follow/kick_tilt", "Boost jolt, tilt (rad/s)", -6.0, 6.0, 0.1, "Thrusters", "Kick to the thruster's angle the moment boost lights."],
	["follow/kick_push", "Boost jolt, push (m/s)", -4.0, 4.0, 0.1, "Thrusters", "Negative drives the thruster forward into its mount."],
	["body/steer_split", "Tilt apart when steering (rad)", 0.0, 0.6, 0.01, "Thrusters", "Left and right tilt opposite ways in a turn. Pairs only."],
	["body/shunt_split", "Tilt apart on side thrust (rad)", 0.0, 0.6, 0.01, "Thrusters", "The same, while side thrust fires. Pairs only."],
	["body/level_tilt", "Follows chest lean", 0.0, 1.0, 0.01, "Thrusters", "0 = stays level while the chest leans forward. 1 = leans with it."],
	["body/level_yaw", "Follows chest twist", 0.0, 1.5, 0.05, "Thrusters", "How much of the chest's turn the thrusters copy."],
	["body/level_roll", "Follows chest roll", 0.0, 1.5, 0.05, "Thrusters", "How much of the chest's sideways lean the thrusters copy."],

	["body/hips_hz", "Hips speed (Hz)", 0.5, 8.0, 0.1, "Body springs", "How quickly the hips reach a pose and recover from a landing."],
	["body/hips_damp", "Hips damping", 0.2, 1.5, 0.01, "Body springs", "Lower = bouncier suspension."],
	["body/lean_hz", "Chest lean speed (Hz)", 0.5, 8.0, 0.1, "Body springs", "Forward lean into throttle and boost."],
	["body/lean_damp", "Chest lean damping", 0.2, 1.5, 0.01, "Body springs", "Lower rocks past the pose."],
	["body/hand_hz", "Hand pose speed (Hz)", 0.5, 8.0, 0.1, "Body springs", "How quickly the hands move from one pose to the next. The swing on top is under Arms."],
	["body/hand_damp", "Hand pose damping", 0.2, 1.5, 0.01, "Body springs", "Lower overshoots the pose."],
	["body/foot_hz", "Foot speed (Hz)", 0.5, 8.0, 0.1, "Body springs", "How quickly the skates step into a new stance."],
	["body/foot_damp", "Foot damping", 0.2, 1.5, 0.01, "Body springs", "Lower overshoots the stance."],
	["body/fins_hz", "Airbrake speed (Hz)", 0.5, 8.0, 0.1, "Body springs", "How quickly the airbrakes open."],
	["body/fins_damp", "Airbrake damping", 0.2, 1.5, 0.01, "Body springs", "Lower snaps open and rattles."],
	["body/engine_hz", "Nozzle tilt speed (Hz)", 0.5, 8.0, 0.1, "Body springs", "How quickly the nozzles tilt between poses."],
	["body/engine_damp", "Nozzle tilt damping", 0.2, 1.5, 0.01, "Body springs", "Lower swings past the pose."],

	["body/lag", "Lag from acceleration", 0.0, 0.03, 0.001, "Body reactions", "Metres the hips slide per m/s² of push. Multiplied by Sway."],
	["body/lag_max", "Lag limit (m)", 0.0, 0.8, 0.01, "Body reactions", "The most a push can move the hips."],
	["body/lag_hz", "Lag speed (Hz)", 0.5, 8.0, 0.1, "Body reactions", "How quickly the body is thrown and comes back."],
	["body/lag_damp", "Lag damping", 0.2, 1.5, 0.01, "Body reactions", "Lower rocks after braking."],
	["body/steer_twist", "Chest turn when steering (rad)", -0.8, 0.8, 0.01, "Body reactions", "Chest leads into the corner. Hips turn half as much."],
	["body/steer_shift", "Hip shift when steering (m)", -0.6, 0.6, 0.01, "Body reactions", "Weight moves to the inside."],
	["body/steer_fins", "Airbrakes when steering", 0.0, 1.0, 0.01, "Body reactions", "How far they open at full steer."],
	["body/steer_hz", "Steering response (Hz)", 0.5, 8.0, 0.1, "Body reactions", "How quickly body, arms and thrusters answer the stick."],
	["body/steer_damp", "Steering response damping", 0.2, 1.5, 0.01, "Body reactions", "Lower swings past, then back."],
	["body/shunt_push", "Side thrust leg push (m)", 0.0, 1.0, 0.01, "Body reactions", "The outside leg pushes off."],
	["body/shunt_shift", "Side thrust hip shift (m)", -0.6, 0.6, 0.01, "Body reactions", "Hips move with the dodge."],
	["body/shunt_dip", "Side thrust dip (m)", 0.0, 0.5, 0.01, "Body reactions", "Hips drop as it fires."],
	["body/shunt_roll", "Side thrust roll (rad)", -0.6, 0.6, 0.01, "Body reactions", "Chest leans into the dodge."],
	["body/shunt_hz", "Side thrust speed (Hz)", 0.5, 8.0, 0.1, "Body reactions", "How quickly the dodge pose snaps in."],
	["body/shunt_damp", "Side thrust damping", 0.2, 1.5, 0.01, "Body reactions", "Lower rebounds after it."],
	["body/land_sink", "Landing sink", 0.0, 1.0, 0.01, "Body reactions", "How hard the hips drop for the speed you land at."],
	["body/land_max", "Landing sink limit (m/s)", 0.0, 15.0, 0.1, "Body reactions", "Caps the drop on a long fall."],
	["body/land_hard", "Hard landing extra (m/s)", 0.0, 10.0, 0.1, "Body reactions", "Added on a hard landing."],

	["stride", "Stride size", 0.0, 2.5, 0.05, "Legs & stride", "Size of the skating push. 0 glides."],
	["body/stride_rate", "Stride rate (rad/s)", 0.0, 12.0, 0.1, "Legs & stride", "Steps per second. Multiplied by Pace."],
	["body/stride_fade", "Stride fades with speed", 0.0, 1.0, 0.05, "Legs & stride", "1 = no stride left at top speed."],
	["body/stride_out", "Stride, outward (m)", 0.0, 0.8, 0.01, "Legs & stride", "How far the pushing skate goes sideways."],
	["body/stride_fwd", "Stride, forward and back (m)", 0.0, 1.2, 0.01, "Legs & stride", "Length of the step."],
	["body/stride_arms", "Arms pump with stride (m)", 0.0, 0.8, 0.01, "Legs & stride", "Hands swing against the legs."],
	["body/knee/x", "Knee points out", -0.5, 1.2, 0.05, "Legs & stride", "The three knee values are a direction. Only their proportions matter."],
	["body/knee/y", "Knee points up", -0.5, 1.0, 0.05, "Legs & stride", "Mostly shows when the leg is tucked."],
	["body/knee/z", "Knee points back", -1.5, -0.2, 0.05, "Legs & stride", "Negative is forward, the way these knees bend."],

	["body/pilot_look", "Pilot looks into the turn (rad)", -0.8, 0.8, 0.01, "Pilot", "Head turn at full steer."],
	["body/pilot_grip", "Pilot's arms follow the machine's", 0.0, 1.0, 0.05, "Pilot", "How far the grips travel with the big arms. The pilot always holds on."],
	["body/pilot_elbow/x", "Pilot's elbow points out", 0.0, 1.5, 0.05, "Pilot", "A direction: only the proportions matter."],
	["body/pilot_elbow/y", "Pilot's elbow points up", -1.5, 1.0, 0.05, "Pilot", ""],
	["body/pilot_elbow/z", "Pilot's elbow points back", 0.1, 1.5, 0.05, "Pilot", ""],
	["body/pilot_knee/x", "Pilot's knee points out", -0.5, 1.2, 0.05, "Pilot", "A direction: only the proportions matter."],
	["body/pilot_knee/y", "Pilot's knee points up", -0.5, 1.0, 0.05, "Pilot", ""],

	["flame", "Main flame radius (m)", 0.05, 0.8, 0.01, "Flames, soot & dust", "Size at the nozzle. Global flame sliders are in the Visuals tab."],
	["flame_boost", "Extra flame length on boost (m)", 0.0, 10.0, 0.1, "Flames, soot & dust", "How far the flame stretches."],
	["flame_square", "Square flame", 0.0, 1.0, 0.05, "Flames, soot & dust", "0 = round nozzle, 1 = box nozzle."],
	["heel_flame", "Skate flame radius (m)", 0.0, 0.4, 0.01, "Flames, soot & dust", "The small flames at the heels."],
	["soot", "Soot on boost", 0.0, 2.0, 0.05, "Flames, soot & dust", "Dark smoke while boosting."],
	["dust", "Dust raised", 0.0, 3.0, 0.05, "Flames, soot & dust", "Multiplies this machine's dust."],
]
const POSE_ROWS := [
	["hips/x", "Hips, right (m)", -0.6, 0.6, 0.01, "Offset from the modelled hip centre."],
	["hips/y", "Hips, up (m)", -1.2, 0.5, 0.01, "Lower is a deeper crouch."],
	["hips/z", "Hips, back (m)", -0.6, 0.8, 0.01, "Negative is forward."],
	["pitch", "Chest lean (rad)", -0.8, 1.4, 0.01, "Positive leans forward."],
	["hR/x", "Right hand, out (m)", -0.6, 1.2, 0.01, "Offset from the modelled wrist, carried by the chest."],
	["hR/y", "Right hand, up (m)", -1.0, 1.2, 0.01, ""],
	["hR/z", "Right hand, back (m)", -1.0, 1.4, 0.01, "Negative is forward."],
	["hL/x", "Left hand, out (m)", -0.6, 1.2, 0.01, ""],
	["hL/y", "Left hand, up (m)", -1.0, 1.2, 0.01, ""],
	["hL/z", "Left hand, back (m)", -1.0, 1.4, 0.01, "Negative is forward."],
	["fR/x", "Right skate, out (m)", 0.2, 1.8, 0.01, "Distance from the centre line."],
	["fR/y", "Right skate, up (m)", 0.0, 1.5, 0.01, "On the road this lifts the skate off it. For airborne poses."],
	["fR/z", "Right skate, back (m)", -1.4, 1.4, 0.01, "Negative is forward."],
	["fL/x", "Left skate, out (m)", 0.2, 1.8, 0.01, "Distance from the centre line."],
	["fL/y", "Left skate, up (m)", 0.0, 1.5, 0.01, ""],
	["fL/z", "Left skate, back (m)", -1.4, 1.4, 0.01, "Negative is forward."],
	["toe", "Toes down (rad)", -0.8, 1.2, 0.01, "Only shows when the skates are off the road."],
	["fins", "Airbrakes open", 0.0, 1.0, 0.01, "0 = streamlined, 1 = fully open."],
	["engine", "Nozzle tilt (rad)", -1.2, 1.4, 0.01, "Positive points the thrust down."],
]
const COLOURS := [
	["shell", "Body panels", "The visual style may shift it a little."],
	["trim", "Trim", "Rivals replace this with their own colour."],
	["glow", "Flames and lights", "Rivals replace this with their own colour."],
	["metal", "Bare metal", ""],
	["suit", "Pilot's suit", ""],
	["stripe", "Stripes and number", ""],
]

var fields := []          ## every slider, poses included: same columns as ROWS
var groups: Array[String] = []
var _saved := {}          # frame id -> flat snapshot of what is on disk


func _init() -> void:
	groups.assign(GROUPS)
	fields = ROWS.duplicate()
	for pose: String in POSES:
		var title := pose_group(pose)
		groups.append(title)
		for r in POSE_ROWS:
			fields.append(["stances/%s/%s" % [pose, r[0]], r[1], r[2], r[3], r[4], title, r[5]])
	for id in RigFrames.ORDER:
		_saved[id] = snapshot(id)


static func pose_group(pose: String) -> String:
	return "Pose: " + str(POSES[pose])


## "coast" for "Pose: Coasting", "" for anything else.
static func pose_of(group: String) -> String:
	for pose: String in POSES:
		if pose_group(pose) == group:
			return pose
	return ""


# ------------------------------------------------------------------ reading and writing one number
static func _read(from: Dictionary, path: String) -> Variant:
	var at: Variant = from
	for part in path.split("/"):
		at = (at as Vector3)["xyz".find(part)] if at is Vector3 else at[part]
	return at


static func _write(into: Dictionary, path: String, setting_value: Variant) -> void:
	var parts := path.split("/")
	var at: Dictionary = into
	for i in parts.size() - 1:
		if at[parts[i]] is Vector3:
			var v: Vector3 = at[parts[i]]
			v["xyz".find(parts[-1])] = setting_value
			at[parts[i]] = v
			return
		at = at[parts[i]]
	at[parts[-1]] = setting_value


func value(id: String, path: String) -> Variant:
	return _read(RigFrames.of(id), path)


func set_value(id: String, path: String, v: Variant) -> void:
	_write(RigFrames.of(id), path, v)
	changed.emit(id)


func saved_value(id: String, path: String) -> Variant:
	return _saved[id][path]


func paths() -> Array[String]:
	var out: Array[String] = []
	for row in fields:
		out.append(row[0])
	for row in COLOURS:
		out.append("colors/" + str(row[0]))
	return out


func snapshot(id: String, from := {}) -> Dictionary:
	var d: Dictionary = RigFrames.of(id) if from.is_empty() else from
	var out := {}
	for path in paths():
		out[path] = _read(d, path)
	return out


func restore(id: String, snap: Dictionary) -> void:
	for path: String in snap:
		_write(RigFrames.of(id), path, snap[path])
	changed.emit(id)


func factory(id: String) -> Dictionary:
	return snapshot(id, RigFrames.factory(id))


func saved(id: String) -> Dictionary:
	return _saved[id]


static func differs(a: Variant, b: Variant) -> bool:
	return not (a as Color).is_equal_approx(b) if a is Color else absf(float(a) - float(b)) > 0.00005


## {path: [before, now]} against a snapshot.
func diff(id: String, against: Dictionary) -> Dictionary:
	var out := {}
	var now := snapshot(id)
	for path: String in now:
		if differs(against[path], now[path]):
			out[path] = [against[path], now[path]]
	return out


# ------------------------------------------------------------------ files
static func shared_path(id: String) -> String:
	return TuningStore.shared_file("rig_%s.cfg" % id)


static func local_path(id: String) -> String:
	return TuningStore.local_file("rig_%s.cfg" % id)


static func save_path(id: String) -> String:
	return shared_path(id) if TuningStore.development_build() else local_path(id)


static func source_path(id: String) -> String:
	if TuningStore.testing() and not TuningStore.shared_test():
		return ""
	return TuningStore.source_path(shared_path(id), local_path(id), TuningStore.development_build(), TuningStore.shared_test())


func save(id: String) -> Error:
	var cfg := ConfigFile.new()
	var now := snapshot(id)
	for path: String in now:
		cfg.set_value("rig", path, now[path])
	var err := TuningStore.write_config(cfg, save_path(id))
	if err == OK:
		_saved[id] = now
	return err


func load_saved(shared_only := false) -> void:
	for id in RigFrames.ORDER:
		load_for(id, TuningStore.development_build(), shared_only)


func load_for(id: String, dev: bool, shared_only := false) -> void:
	var snap := factory(id)
	if FileAccess.file_exists(shared_path(id)):
		_apply_file(snap, shared_path(id))
		if not (dev or shared_only):
			_apply_file(snap, local_path(id))
	elif not shared_only:
		_apply_file(snap, local_path(id))
	restore(id, snap)
	_saved[id] = snapshot(id)


## Missing, damaged or unknown entries keep the factory value.
func _apply_file(snap: Dictionary, path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK or not cfg.has_section("rig"):
		push_warning("Unable to read racer motion settings: " + path)
		return false
	for row in fields:
		var v: Variant = cfg.get_value("rig", row[0], snap[row[0]])
		if (v is float or v is int) and is_finite(float(v)):
			snap[row[0]] = clampf(float(v), row[2], row[3])
	for row in COLOURS:
		var c: Variant = cfg.get_value("rig", "colors/" + str(row[0]), snap["colors/" + str(row[0])])
		if c is Color:
			snap["colors/" + str(row[0])] = c
	return true


func import_local(id: String) -> bool:
	var snap := factory(id)
	if not _apply_file(snap, local_path(id)):
		return false
	restore(id, snap)
	return true


func report(id: String) -> String:
	var d := diff(id, factory(id))
	var out := "RACER MOTION (%s): %d change%s from factory\n" % [id.to_upper(), d.size(), "" if d.size() == 1 else "s"]
	for path: String in d:
		out += "%s: %s -> %s\n" % [path, show_value(d[path][0]), show_value(d[path][1])]
	return out


static func show_value(v: Variant) -> String:
	return "#" + (v as Color).to_html(false) if v is Color else String.num(float(v), 4)
