extends RefCounted
## Everything about the machine effects that can be adjusted in Esc -> Visuals.
## Saved in tuning/visuals.cfg with the other visual choices. MachineFx reads these.
##
## To add one: add a row here and use number("key") in MachineFx. The menu builds itself.

signal changed

## key, menu title. Each group is an on/off switch with its sliders under it.
const GROUPS := [
	["sense", "Speed follows velocity"],
	["refs", "Track speed markers"],
	["burn", "Armor burn on the machine"],
	["lines", "Speed lines"],
	["overboost", "Burning armor"],
	["dust", "Dust"],
	["marks", "Skate marks"],
	["flames", "Engine flames"],
	["sparks", "Sparks"],
	["impacts", "Impact flashes and debris"],
]
## key, group, label, default, min, max, step, unit ("%" shows 1.0 as 100%), tooltip
const FIELDS := [
	["sense_start", "sense", "Extra begins at", 280.0, 100.0, 500.0, 10.0, "km/h", "Off = the old feedback, which stops growing near 300 km/h. On = wind, skates and speed lines keep growing past this speed."],
	["sense_full", "sense", "Extra peaks at", 600.0, 300.0, 900.0, 10.0, "km/h", "Nothing grows past this. Keep it above the fastest speed you reach."],
	["sense_wind", "sense", "Wind and skates", 1.0, 0.0, 2.0, 0.05, "%", "Added loudness and pitch. Follows real speed, never boost."],
	["sense_lines", "sense", "Speed lines", 1.0, 0.0, 2.0, 0.05, "%", "Added strokes and length. Boost only stretches them for a moment as it lights."],
	["sense_tuck", "sense", "Stay tucked", 0.7, 0.0, 1.0, 0.05, "%", "How much of the boost crouch a machine keeps at speed after boost is released."],
	["refs_seams", "refs", "Road joints", 0.2, 0.0, 0.6, 0.05, "%", "Darkness of the joints across the road. Zero removes them. Dark and close together flickers: 45% at 12 m went over the photosensitivity guideline."],
	["refs_seam_gap", "refs", "Joint spacing", 18.0, 8.0, 60.0, 1.0, "m", "At 400 km/h, 18 m passes about six times a second."],
	["refs_patches", "refs", "Repair patches", 0.25, 0.0, 1.0, 0.05, "%", "Darkness of the uneven patches that break up the rhythm."],
	["refs_lanes", "refs", "Lane dashes", 0.6, 0.0, 1.0, 0.05, "%", "Strength of the painted dashes. Zero removes them."],
	["refs_lane_gap", "refs", "Dash spacing", 24.0, 14.0, 80.0, 1.0, "m", "Start of one dash to the start of the next."],
	["refs_posts", "refs", "Edge post size", 1.0, 0.0, 2.0, 0.1, "%", "Ribs on walls, short markers on open edges. Zero removes them."],
	["refs_post_gap", "refs", "Post spacing", 36.0, 16.0, 150.0, 2.0, "m", "Each side. Closer on the outside of corners, further apart on open edges."],
	["refs_post_offset", "refs", "Post offset", 0.6, 0.3, 6.0, 0.1, "m", "How far outside an open edge the markers stand."],
	["refs_draw", "refs", "Draw distance", 450.0, 150.0, 1200.0, 50.0, "m", "Joints and patches fade out much sooner than this."],
	["burn_flame", "burn", "Ragged exhaust", 1.0, 0.0, 1.0, 0.05, "%", "While armor pays for thrust: the flame loses its rings, sputters orange and throws sparks."],
	["burn_vents", "burn", "Open vents", 1.0, 0.0, 1.5, 0.05, "%", "The airbrakes crack open and tremble."],
	["burn_sound", "burn", "Strained engine", 1.0, 0.0, 1.0, 0.05, "%", "A latch as the reserve cuts in, then the boost roar drops in pitch and labours."],
	["burn_jolt", "burn", "Crossing pulse", 1.0, 0.0, 2.0, 0.05, "%", "The red edge pushes in once at the moment armor starts paying."],
	["burn_rumble", "burn", "Vibration", 0.8, 0.0, 1.0, 0.05, "%", "One knock, then a slow throb on the heavy motor. Scaled by Impact vibration strength in Camera & vibration."],
	["lines_amount", "lines", "Amount", 1.0, 0.1, 3.0, 0.05, "%", "How many strokes at the edge of the view."],
	["lines_opacity", "lines", "Opacity", 0.45, 0.05, 1.0, 0.05, "%", "At full speed. They fade in on the way up."],
	["lines_length", "lines", "Length", 1.0, 0.2, 3.0, 0.05, "%", ""],
	["lines_width", "lines", "Thickness", 1.0, 0.3, 4.0, 0.1, "%", ""],
	["lines_start", "lines", "Start at", 0.75, 0.2, 1.05, 0.05, "%", "Share of this machine's cruising top speed where they begin."],
	["lines_boost", "lines", "Extra on boost", 0.6, 0.0, 1.5, 0.05, "%", "A burst when boost lights, then a little more while it burns."],
	["over_edge", "overboost", "Red edge", 1.0, 0.0, 2.0, 0.05, "%", "Closes in from the screen edges as armor runs out."],
	["over_opacity", "overboost", "Red edge opacity", 0.4, 0.05, 1.0, 0.05, "%", ""],
	["over_sparks", "overboost", "Sparks", 1.0, 0.0, 3.0, 0.1, "%", "Light spray from the sides of the screen."],
	["dust_amount", "dust", "Amount", 0.5, 0.0, 2.0, 0.05, "%", "How many puffs a machine raises while skating."],
	["dust_rivals", "dust", "From rivals", 0.6, 0.0, 1.0, 0.05, "%", "Rivals' share of the amount above. Most dust you see is theirs, because they are ahead of you."],
	["dust_slide", "dust", "Extra when sliding", 1.0, 0.0, 2.0, 0.05, "%", "Added dust while drifting or braking."],
	["dust_burst", "dust", "Landings and hits", 0.7, 0.0, 2.0, 0.05, "%", "Dust from landing, crashing, scraping rock and hovering low."],
	["dust_size", "dust", "Size", 0.75, 0.2, 2.0, 0.05, "%", "Size of each puff."],
	["dust_life", "dust", "Lifetime", 0.8, 0.2, 2.5, 0.05, "%", "How long each puff lasts."],
	["dust_kick", "dust", "Throw", 1.0, 0.0, 2.0, 0.05, "%", "How far dust is flung. Lower keeps it at the skates."],
	["dust_opacity", "dust", "Opacity", 1.0, 0.1, 1.0, 0.05, "%", "100% is the solid drawn look."],
	["dust_edge", "dust", "Ink edge", 1.0, 0.0, 2.0, 0.1, "%", "Dark line around nearby puffs."],
	["dust_clear", "dust", "Clear distance", 19.0, 5.0, 80.0, 1.0, "m", "Dust shrinks away inside this distance from the camera."],
	["marks_opacity", "marks", "Opacity", 0.5, 0.05, 1.0, 0.05, "%", "How dark the marks are."],
	["marks_width", "marks", "Width", 1.0, 0.2, 2.5, 0.05, "%", ""],
	["marks_life", "marks", "Lifetime", 2.0, 0.5, 6.0, 0.25, "s", "How long marks take to wear away. Very large grids may shorten long ones."],
	["flame_length", "flames", "Length", 1.0, 0.2, 2.0, 0.05, "%", ""],
	["flame_width", "flames", "Width", 1.0, 0.2, 2.0, 0.05, "%", ""],
	["flame_glow", "flames", "Brightness", 1.0, 0.2, 1.5, 0.05, "%", ""],
	["flame_burst", "flames", "Ignition and dodge burst", 1.0, 0.0, 2.0, 0.05, "%", "The cough of gas when boost lights and when you dodge."],
	["flame_soot", "flames", "Soot (Heavy)", 1.0, 0.0, 2.0, 0.05, "%", "Dark smoke Heavy leaves on boost."],
	["spark_amount", "sparks", "Amount", 1.0, 0.0, 2.0, 0.05, "%", "From scraping, crashes, hits and skating on steel."],
	["spark_size", "sparks", "Thickness", 1.0, 0.3, 2.5, 0.05, "%", ""],
	["spark_life", "sparks", "Lifetime", 1.0, 0.3, 2.5, 0.05, "%", ""],
	["impact_flash", "impacts", "Flash size", 1.0, 0.0, 2.0, 0.05, "%", "The drawn star on a crash, shove or blade hit."],
	["impact_debris", "impacts", "Debris", 1.0, 0.0, 2.0, 0.05, "%", "Bits of plate knocked loose."],
]

var values := {}      # field key -> float
var enabled := {}     # group key -> bool


func _init() -> void:
	_defaults()


func _defaults() -> void:
	for row in FIELDS:
		values[row[0]] = row[3]
	for group in GROUPS:
		enabled[group[0]] = true


func reset_defaults() -> void:
	_defaults()
	changed.emit()


## The groups compared by the A/B key. Off = how the game felt before them.
const FEEL := ["sense", "refs", "burn"]


func feel_on() -> bool:
	return FEEL.all(func(g: String): return enabled[g])


func set_feel(value: bool) -> void:
	for g: String in FEEL:
		enabled[g] = value
	changed.emit()


func on(group: String) -> bool:
	return enabled[group]


func number(key: String) -> float:
	return values[key]


## The value, or zero while its whole group is switched off.
func amount(key: String, group: String) -> float:
	return values[key] if enabled[group] else 0.0


func set_number(key: String, value: float) -> void:
	values[key] = value
	changed.emit()


func set_on(group: String, value: bool) -> void:
	enabled[group] = value
	changed.emit()


func snapshot() -> Dictionary:
	return {"values": values.duplicate(), "enabled": enabled.duplicate()}


func restore(snap: Dictionary) -> void:
	values = (snap["values"] as Dictionary).duplicate()
	enabled = (snap["enabled"] as Dictionary).duplicate()
	changed.emit()


func write(cfg: ConfigFile) -> void:
	for group in GROUPS:
		cfg.set_value("effects", group[0], enabled[group[0]])
	for row in FIELDS:
		cfg.set_value("effects", row[0], values[row[0]])


## Missing or damaged entries keep what is already set.
func read(cfg: ConfigFile) -> void:
	for group in GROUPS:
		var flag: Variant = cfg.get_value("effects", group[0], enabled[group[0]])
		if flag is bool:
			enabled[group[0]] = flag
	for row in FIELDS:
		var stored: Variant = cfg.get_value("effects", row[0], values[row[0]])
		if (stored is float or stored is int) and is_finite(float(stored)):
			values[row[0]] = clampf(float(stored), row[4], row[5])
	changed.emit()
