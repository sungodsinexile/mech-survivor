extends SceneTree
## Puts the stand-in sounds on the board and their effect buses in the mix.
## Safe to run again: anything already there keeps the settings you gave it.
##   godot --headless --path . -s res://tools/add_stand_ins.gd
## Each sound either borrows another key's recordings ("borrow"), shaped by pitch, cut
## and a bus with effects, or has none here and uses files made by SoundSynth.

const BOARD := "res://sounds/sound_board.tscn"
const BUSES := "res://default_bus_layout.tres"

## name: [sends to, volume dB, home bus for real recordings, effects...]
const FX_BUSES := {
	"Skate": ["Flight", 0.0, [["lowpass", 6000.0, 0.5]]],
	"Grind": ["Flight", 0.0, [["highpass", 700.0, 0.5], ["overdrive", 0.35]]],
	"Midband": ["Flight", 0.0, [["bandpass", 1500.0, 0.35]]],
	"Rumble": ["Flight", 0.0, [["lowpass", 520.0, 0.6]]],
	"Blast": ["Flight", 8.0, [["lowshelf", 200.0, 1.7]]],
	"Rivals": ["Flight", 6.0, [["lowpass", 5200.0, 0.5]]],
	"Impact": ["Combat", 0.0, [["lowshelf", 220.0, 1.8], ["room", 0.18, 0.12]]],
	"Cockpit": ["Player", 0.0, [["highpass", 180.0, 0.5], ["lowpass", 5200.0, 0.5], ["overdrive", 0.12]]],
}

## name: settings. db = level, range > 0 = positional.
const SOUNDS := {
	"Flight": {
		"engine_idle": {"borrow": "engine_cruise_01", "pitch": 0.45, "bus": "Rumble", "loop": true, "note": "Loop. The turbine ticking over; fades out as you pick up speed."},
		"engine_accel": {"borrow": "engine_cruise", "pitch": 1.4, "bus": "Midband", "loop": true, "note": "Loop. A higher spool over the cruise loop while you are actually gaining speed."},
		"engine_decel": {"gap": 0.6, "note": "Letting go of the throttle at speed."},
		"skate_cruise": {"bus": "Skate", "loop": true, "note": "Loop. Skates on the ground. Cuts out in the air."},
		"skate_concrete": {"bus": "Skate", "loop": true, "note": "Loop. On top of skate_cruise over concrete; quieter on plain road."},
		"skate_steel": {"bus": "Skate", "loop": true, "note": "Loop. On top of skate_cruise over steel kit pieces."},
		"gravel": {"bus": "Skate", "loop": true, "note": "Loop. Grit under the skates on plain road, more when sliding."},
		"grip_loss": {"borrow": "machine_gun_loop", "pitch": 0.75, "bus": "Midband", "loop": true, "note": "Loop. Contact chatter as the slide angle opens up."},
		"grip_recover": {"jitter": 0.05, "gap": 0.4, "note": "The skates bite again after a slide."},
		"brake": {"borrow": "cutter_grinding", "pitch": 1.5, "bus": "Midband", "loop": true, "between": [40, 52], "note": "Loop. Follows the brake trigger and your speed. Silent in a drift."},
		"quick_boost": {"borrow": "small_explosion", "pitch": 1.35, "cut": 0.45, "release": 0.35, "jitter": 0.05, "gap": 0.12, "poly": 2, "also": ["dodge"], "note": "Forward boost lights: a combustion cough over the dodge blast."},
		"boost_end": {"jitter": 0.04, "gap": 0.2, "note": "A real burn (over a third of a second) shuts off."},
		"lateral_thrust": {"borrow": "boost_start", "pitch": 1.3, "cut": 0.28, "release": 0.18, "range": 120, "bus": "Blast", "jitter": 0.08, "gap": 0.05, "poly": 3, "note": "Sideways or backward thrust. Pans to the nozzle that fired."},
		"jump": {"jitter": 0.05, "gap": 0.1, "note": "Hop."},
		"jet_start": {"borrow": "boost_start", "pitch": 0.62, "cut": 0.7, "release": 0.3, "jitter": 0.05, "gap": 0.25, "note": "The jump jets light."},
		"jets": {"borrow": "engine_boost", "pitch": 0.62, "bus": "Rumble", "loop": true, "note": "Loop. While the jump jets burn."},
		"land": {"borrow": "punch", "pitch": 0.72, "bus": "Impact", "home": "Flight", "jitter": 0.07, "gap": 0.15, "poly": 2, "note": "A clean landing."},
		"land_hard": {"borrow": "hard_punch", "pitch": 0.66, "bus": "Impact", "home": "Flight", "jitter": 0.05, "gap": 0.2, "poly": 2, "also": ["damaged_rattle"], "note": "A landing that costs you speed."},
		"structure_pass": {"borrow": "flyby", "pitch": 0.7, "jitter": 0.08, "gap": 0.35, "poly": 2, "note": "Passing under a bridge, gantry or roof at speed."},
	},
	"Contact": {
		"racer_contact_light": {"borrow": "punch", "pitch": 1.2, "range": 140, "bus": "Impact", "home": "Combat", "jitter": 0.08, "gap": 0.05, "poly": 3, "note": "Two machines brush. Louder the faster they close."},
		"racer_contact_heavy": {"borrow": "hard_punch", "pitch": 0.85, "range": 160, "bus": "Impact", "home": "Combat", "jitter": 0.06, "gap": 0.05, "poly": 3, "also": ["racer_contact_light"], "note": "Two machines hit hard (closing faster than 9 m/s)."},
		"body_check": {"borrow": "huge_impact", "pitch": 1.35, "cut": 0.5, "release": 0.4, "range": 180, "bus": "Impact", "home": "Combat", "jitter": 0.04, "gap": 0.15, "poly": 2, "note": "A contact made with thrust behind it."},
		"wall_contact": {"borrow": "clang_02", "pitch": 0.72, "cut": 0.35, "release": 0.2, "range": 140, "bus": "Impact", "home": "Combat", "jitter": 0.1, "gap": 0.12, "poly": 2, "note": "First touch of a barrier."},
		"scrape": {"borrow": "cutter_grinding", "pitch": 1.3, "cut": 0.22, "release": 0.18, "between": [40, 52], "range": 140, "bus": "Grind", "home": "Combat", "jitter": 0.1, "gap": 0.1, "poly": 2, "note": "The short rasp as you first scrape."},
		"wall_grind": {"borrow": "cutter_grinding", "pitch": 1.15, "bus": "Grind", "home": "Combat", "loop": true, "between": [40, 52], "note": "Loop. While you stay on the wall."},
		"chassis_damage": {"borrow": "wall_fall", "pitch": 1.5, "cut": 0.9, "release": 0.6, "range": 160, "bus": "Impact", "home": "Combat", "jitter": 0.06, "gap": 0.4, "note": "One hit takes more than a fifth of your armor."},
		"damaged_rattle": {"borrow": "clang_02", "pitch": 1.35, "cut": 0.1, "release": 0.1, "jitter": 0.12, "gap": 0.08, "poly": 2, "bus": "Combat", "note": "A loose plate knocks. More often as armor runs down."},
		"frame_lost": {"borrow": "explosion_flames", "pitch": 0.85, "cut": 1.6, "release": 0.9, "range": 260, "bus": "Impact", "home": "Combat", "jitter": 0.05, "gap": 0.1, "poly": 3, "note": "Armor gone: a machine, yours or a rival's, is destroyed."},
		"fall": {"borrow": "player_death", "pitch": 1.35, "cut": 1.1, "release": 0.7, "bus": "Player", "gap": 0.5, "note": "Off the course, or reset by hand: back to the checkpoint."},
	},
	"Cockpit": {
		"energy_low": {"gap": 1.5, "note": "Not enough energy left for another ignition (when the HUD bar turns red)."},
		"energy_empty": {"gap": 1.0, "note": "Energy hits zero. Boosting now burns armor."},
		"action_denied": {"gap": 0.3, "jitter": 0.04, "note": "You asked for thrust, jets or an attack and can't pay for it."},
		"energy_recharge": {"gap": 2.0, "note": "Energy starts to come back after a pause."},
		"energy_full": {"gap": 2.0, "note": "Energy full again, after having been under half."},
		"shunt_ready": {"gap": 0.2, "jitter": 0.04, "note": "Thrust cooldown over. Deliberately tiny."},
		"armor_low": {"gap": 2.0, "note": "One more solid hit could finish you (when the HUD bar turns red)."},
		"armor_recharge": {"gap": 3.0, "note": "Armor starts to come back after a pause."},
		"respawn": {"gap": 0.5, "note": "A new frame powers up after you were destroyed."},
	},
	"Rivals": {
		"rival_engine": {"borrow": "engine_cruise_01", "range": 90, "bus": "Rivals", "loop": true, "between": [0, 15], "note": "Loop. The three nearest rivals, placed in the world, with Doppler."},
		"rival_drift": {"borrow": "cutter_grinding", "pitch": 0.85, "range": 80, "bus": "Rivals", "loop": true, "between": [40, 52], "note": "Loop. A nearby rival drifting."},
		"rival_boost": {"borrow": "boost_start", "pitch": 0.85, "cut": 1.0, "release": 0.3, "range": 110, "bus": "Rivals", "jitter": 0.08, "gap": 0.08, "poly": 3, "note": "A rival lights its boost."},
		"rival_thrust": {"borrow": "boost_start", "pitch": 1.3, "cut": 0.28, "release": 0.18, "range": 110, "bus": "Rivals", "jitter": 0.08, "gap": 0.08, "poly": 3, "note": "A rival is about to change line."},
		"rival_pass": {"borrow": "flyby", "range": 90, "bus": "Rivals", "jitter": 0.08, "gap": 0.35, "poly": 2, "note": "Someone goes by, either way, close and fast."},
		"rival_crash": {"borrow": "crash", "range": 240, "bus": "Rivals", "jitter": 0.06, "gap": 0.15, "poly": 2, "note": "A rival crashes. Carries further than other contact."},
		"pack_atmos": {"borrow": "engine_cruise_01", "pitch": 0.6, "bus": "Rumble", "home": "Rivals", "loop": true, "between": [0, 15], "note": "Loop. Everyone further off, as one low roar."},
	},
	"Combat": {
		"attack_ready": {"borrow": "confirm_target", "pitch": 0.8, "cut": 0.3, "release": 0.2, "bus": "Cockpit", "home": "Player", "gap": 0.8, "note": "The BLADE or SHOVE marker appears."},
		"attack_denied": {"bus": "Cockpit", "home": "Player", "gap": 0.3, "note": "Attack pressed with nobody in reach."},
		"shove_start": {"borrow": "attack_boost", "pitch": 0.8, "cut": 0.45, "release": 0.25, "range": 110, "jitter": 0.07, "gap": 0.1, "poly": 2, "note": "The arm swings out."},
		"shove_hit": {"borrow": "hard_punch", "pitch": 0.95, "range": 160, "bus": "Impact", "home": "Combat", "jitter": 0.06, "gap": 0.05, "poly": 2, "note": "A shove lands."},
		"blade_deploy": {"range": 110, "jitter": 0.05, "gap": 0.1, "poly": 2, "note": "The blade snaps out. Plays with blade_swing."},
		"blade_swing": {"borrow": "spin", "pitch": 1.5, "cut": 0.4, "release": 0.25, "range": 110, "jitter": 0.07, "gap": 0.1, "poly": 2, "also": ["blade_deploy"], "note": "The blade cuts across. No impact after it means a miss."},
		"blade_hit": {"borrow": "clang_02", "pitch": 1.15, "range": 160, "bus": "Impact", "home": "Combat", "jitter": 0.06, "gap": 0.05, "poly": 2, "also": ["scrape"], "note": "The blade connects: a strike and a rasp of sparks."},
	},
	"Race": {
		"countdown": {"gap": 0.3, "note": "3, 2, 1."},
		"go": {"gap": 1.0, "note": "The start."},
		"checkpoint": {"gap": 0.3, "note": "A timing gate."},
		"lap": {"gap": 1.0, "note": "A lap that wasn't your best."},
		"best_lap": {"gap": 1.0, "note": "Your best lap so far."},
		"final_lap": {"gap": 2.0, "note": "Last lap of a pack race, just after the lap chime."},
		"race_finish": {"gap": 2.0, "note": "Across the line for good."},
		"wrong_way": {"gap": 1.4, "note": "Repeats (at Min Gap) while you drive the wrong way."},
		"race_reset": {"gap": 0.5, "note": "Restart."},
		"ui_move": {"gap": 0.03, "jitter": 0.04, "note": "Menu: moving between controls."},
		"ui_select": {"gap": 0.05, "note": "Menu: pressing one."},
	},
}
const HOME := {"Flight": "Flight", "Contact": "Combat", "Cockpit": "Player", "Rivals": "Flight", "Combat": "Combat", "Race": "Player"}


func _init() -> void:
	_buses()
	var board: SoundBoard = (load(BOARD) as PackedScene).instantiate()
	var levels := _levels()
	var added := []
	for cat_name: String in SOUNDS:
		var cat := board.get_node_or_null(cat_name)
		if cat == null:
			cat = Node.new()
			cat.name = cat_name
			board.add_child(cat)
			board.move_child(cat, board.get_node("Boss").get_index())
			cat.owner = board
		for id: String in SOUNDS[cat_name]:
			if board.find_child(id, true, false) != null:
				continue
			var d: Dictionary = SOUNDS[cat_name][id]
			var e := SoundEvent.new()
			e.name = id
			e.key = id
			e.borrow = d.get("borrow", "")
			var home: String = d.get("home", HOME[cat_name])
			var tone := e.borrow == "" and cat_name in ["Cockpit", "Race"]
			e.bus = d.get("bus", "Cockpit" if tone else home)
			e.home_bus = home
			e.pitch_scale = d.get("pitch", 1.0)
			e.volume_db = levels.get(id, 0.0)
			e.positional = d.has("range")
			e.range_m = float(d.get("range", 10.0))
			e.pitch_jitter = d.get("jitter", 0.0)
			e.min_gap = d.get("gap", 0.0)
			e.max_polyphony = d.get("poly", 1)
			e.loop = d.get("loop", false)
			e.cut = d.get("cut", 0.0)
			e.release = d.get("release", 0.08)
			var w: Array = d.get("between", [0, 0])
			e.start_between = Vector2(w[0], w[1])
			e.also = PackedStringArray(d.get("also", []))
			e.notes = d.note
			cat.add_child(e)
			e.owner = board
			added.append(id)
	# boost_start_02 to _05 were cut a little long: the next blast begins at the very end.
	var dodge: SoundEvent = board.find_child("dodge", true, false)
	if dodge != null and dodge.cut == 0.0:
		dodge.cut = 1.2
		dodge.release = 0.2
	board.sync()
	var ps := PackedScene.new()
	ps.pack(board)
	print("added %d sounds, save err %d" % [added.size(), ResourceSaver.save(ps, BOARD)])
	board.free()
	quit()


## Starting volumes, measured so each sound lands at a sensible loudness for its job.
func _levels() -> Dictionary:
	var j = JSON.parse_string(FileAccess.get_file_as_string("res://tools/stand_in_levels.json"))
	return j if j is Dictionary else {}


func _buses() -> void:
	AudioServer.set_bus_layout(load(BUSES))
	for id: String in FX_BUSES:
		if AudioServer.get_bus_index(id) >= 0:
			continue
		var d: Array = FX_BUSES[id]
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, id)
		AudioServer.set_bus_send(i, d[0])
		AudioServer.set_bus_volume_db(i, d[1])
		for fx: Array in d[2]:
			AudioServer.add_bus_effect(i, _effect(fx))
	# Tunnels: RaceAudio turns these up when there's a roof and walls around you.
	for id in ["Flight", "Combat"]:   # RaceAudio.ECHO_BUSES (autoloads don't exist in a tool script)
		var i := AudioServer.get_bus_index(id)
		if AudioServer.get_bus_effect_count(i) == 0:
			var r := AudioEffectReverb.new()
			r.resource_name = "Tunnel"
			r.room_size = 0.72
			r.damping = 0.35
			r.hipass = 0.15
			r.predelay_msec = 40.0
			r.predelay_feedback = 0.2
			r.wet = 0.0
			AudioServer.add_bus_effect(i, r)
			AudioServer.set_bus_effect_enabled(i, 0, false)
	print("buses: save err ", ResourceSaver.save(AudioServer.generate_bus_layout(), BUSES))


func _effect(d: Array) -> AudioEffect:
	match d[0]:
		"lowpass", "highpass", "bandpass", "lowshelf":
			var f: AudioEffectFilter = {"lowpass": AudioEffectLowPassFilter, "highpass": AudioEffectHighPassFilter,
				"bandpass": AudioEffectBandPassFilter, "lowshelf": AudioEffectLowShelfFilter}[d[0]].new()
			f.cutoff_hz = d[1]
			if d[0] == "lowshelf":
				f.gain = d[2]
			else:
				f.resonance = d[2]
			return f
		"overdrive":
			var o := AudioEffectDistortion.new()
			o.mode = AudioEffectDistortion.MODE_OVERDRIVE
			o.drive = d[1]
			return o
		_:
			var r := AudioEffectReverb.new()
			r.room_size = d[1]
			r.wet = d[2]
			r.damping = 0.5
			return r
