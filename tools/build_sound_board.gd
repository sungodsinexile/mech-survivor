extends SceneTree
## Builds sounds/sound_board.tscn and default_bus_layout.tres the first time
## (after that, the board is yours: edit it in the editor or the F8 mixer).
##   godot --headless --path . -s res://tools/build_sound_board.gd -- [--loudness=/path/loudness.json] [--force]
## loudness.json (optional): {key: mean dB}. Starting volumes are set so each
## sound lands near a target loudness for its role, instead of whatever level
## the file happened to be recorded at.

const BOARD := "res://sounds/sound_board.tscn"

## buses: name, parent, starting dB
const BUSES := [["Music", "Master", -8.0], ["SFX", "Master", 0.0], ["Flight", "SFX", -4.0],
	["Combat", "SFX", 0.0], ["Player", "SFX", 0.0], ["Enemies", "SFX", 0.0], ["Boss", "SFX", 0.0]]

## category, event, key, bus, target mean dB, positional, range, jitter, gap, polyphony, loop, notes
const SOUNDS := [
	["Flight", "engine_cruise", "engine_cruise", "Flight", -36.0, false, 0, 0.0, 0.0, 1, true, "Loop. Always on while flying; its pitch climbs with speed."],
	["Flight", "engine_boost", "engine_boost", "Flight", -36.0, false, 0, 0.0, 0.0, 1, true, "Loop. Fades in above cruise speed (the auto-boost)."],
	["Flight", "wind", "wind_rush", "Flight", -32.0, false, 0, 0.0, 0.0, 1, true, "Loop. Volume follows speed."],
	["Flight", "cockpit", "cockpit_atmos", "Flight", -42.0, false, 0, 0.0, 0.0, 1, true, "Loop. Cockpit bed, always on, quiet."],
	["Flight", "dodge", "boost_start", "Flight", -22.0, false, 0, 0.08, 0.05, 3, false, "Quick boost (L2 tap)."],
	["Flight", "crash", "crash", "Flight", -18.0, false, 0, 0.06, 0.25, 2, false, "Hitting a wall, the ground or a ceiling hard."],
	["Combat", "dash", "attack_boost", "Combat", -27.0, false, 0, 0.1, 0.04, 3, false, "The attack dash (✕). Sits under the impact."],
	["Combat", "punch", "punch", "Combat", -17.0, false, 0, 0.07, 0.03, 4, false, "Light hits land (punch, spin)."],
	["Combat", "heavy", "hard_punch", "Combat", -15.0, false, 0, 0.05, 0.05, 3, false, "Heavy hits land (ram, slam, uppercut, counter, meteor, vanish)."],
	["Combat", "clang", "clang", "Combat", -18.0, true, 400, 0.08, 0.06, 3, false, "A hit that does no damage: armour, a shield's front, a shut weak point."],
	["Combat", "gun", "machine_gun_loop", "Combat", -30.0, false, 0, 0.0, 0.0, 1, true, "Loop. While R2 is held."],
	["Combat", "enemy_explode", "small_explosion", "Combat", -18.0, true, 400, 0.08, 0.03, 6, false, "An enemy dies."],
	["Player", "player_hit", "player_hit", "Player", -16.0, false, 0, 0.05, 0.12, 2, false, "You take damage."],
	["Player", "big_hit", "huge_impact", "Player", -13.0, false, 0, 0.03, 0.3, 2, false, "You take 200+ damage at once (the slam)."],
	["Player", "perfect_dodge", "witch_time", "Player", -18.0, false, 0, 0.0, 0.3, 1, false, "PERFECT DODGE, into witch time."],
	["Enemies", "tell", "dodge_alarm", "Enemies", -20.0, true, 300, 0.0, 0.35, 2, false, "Any enemy winds up (the red !). One shared warning."],
	["Boss", "cutter_body", "cutter_atmos", "Boss", -24.0, true, 1400, 0.0, 0.0, 1, true, "Loop at the Cutter. You should hear it before you see it."],
	["Boss", "drilling", "cutter_grinding", "Boss", -24.0, true, 1400, 0.0, 0.0, 1, true, "Loop at its head while it drills."],
	["Boss", "flame", "flame", "Boss", -28.0, true, 600, 0.0, 0.0, 1, true, "Loop at whichever valve is venting."],
	["Boss", "vent_warn", "vent", "Boss", -22.0, true, 300, 0.06, 0.2, 4, false, "A valve is about to vent."],
	["Boss", "breakthrough", "wall_fall", "Boss", -14.0, true, 1200, 0.0, 1.0, 1, false, "It breaks through a drill wall."],
	["Boss", "weak_open", "confirm_target", "Boss", -22.0, true, 400, 0.0, 0.08, 3, false, "A weak point becomes attackable."],
	["Boss", "weak_destroyed", "explosion_flames", "Boss", -16.0, true, 600, 0.05, 0.1, 3, false, "A valve, shoulder or the siphon is destroyed."],
	["Boss", "mouth_open", "mouth_open", "Boss", -14.0, true, 900, 0.0, 1.0, 1, false, "THE MOUTH IS OPEN."],
	["Boss", "slam_warning", "big_attack_warning", "Boss", -14.0, false, 0, 0.0, 0.5, 1, false, "The arm rears up. Never positional: you must always hear this."],
	["Boss", "slam_impact", "big_attack", "Boss", -12.0, true, 700, 0.0, 0.3, 2, false, "The slam lands."],
	["Music", "music", "ambient_music", "Music", -26.0, false, 0, 0.0, 0.0, 1, false, "Background music: every track shuffles and crossfades."],
]


func _init() -> void:
	var force := false
	var loud := {}
	for a in OS.get_cmdline_user_args():
		if a == "--force":
			force = true
		if a.begins_with("--loudness="):
			var txt := FileAccess.get_file_as_string(a.substr(11))
			var j = JSON.parse_string(txt)
			if j is Dictionary:
				loud = j
	if FileAccess.file_exists(BOARD) and not force:
		print("sound board exists, not overwriting (use --force)")
		quit()
		return
	# buses
	while AudioServer.bus_count > 1:
		AudioServer.remove_bus(1)
	for b in BUSES:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, b[0])
		AudioServer.set_bus_send(i, b[1])
		AudioServer.set_bus_volume_db(i, b[2])
	ResourceSaver.save(AudioServer.generate_bus_layout(), "res://default_bus_layout.tres")
	# board
	var board := SoundBoard.new()
	board.name = "SoundBoard"
	var cats := {}
	for s in SOUNDS:
		if not cats.has(s[0]):
			var c := Node.new()
			c.name = s[0]
			board.add_child(c)
			c.owner = board
			cats[s[0]] = c
		var e := SoundEvent.new()
		e.name = s[1]
		e.key = s[2]
		e.bus = s[3]
		e.positional = s[5]
		e.range_m = maxf(float(s[6]), 10.0)
		e.pitch_jitter = s[7]
		e.min_gap = s[8]
		e.max_polyphony = s[9]
		e.loop = s[10]
		e.notes = s[11]
		e.volume_db = 0.0
		if loud.has(s[2]):
			e.volume_db = clampf(snappedf(float(s[4]) - float(loud[s[2]]), 0.5), -40.0, 12.0)
		cats[s[0]].add_child(e)
		e.owner = board
	var r: Dictionary = board.sync()
	var ps := PackedScene.new()
	ps.pack(board)
	var err := ResourceSaver.save(ps, BOARD)
	print("saved ", BOARD, " err ", err, "  ", r["message"])
	quit()
