extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 --path . -- --pack --course=speedway --test=res://tests/audio_probe.gd
## Does the race ask for the right sounds at the right moments? (It can't judge how they sound.)

const OLD_ONLY := ["heavy_charge", "grab", "throw"]   # left over from the combat game, never had files


## Did this sound start since `since`? (Sfx's own clock.)
func _played(sound: String, since: float) -> bool:
	return Sfx.ev(sound) != null and Sfx.ev(sound).last_play >= since


func _level(loop: String, who := "") -> float:
	var p = Sfx._loops.get(loop + who)
	return p.get_meta("level_db") if is_instance_valid(p) and p.playing else -80.0


## Let every min_gap run out, so the next request can't be swallowed.
func _clear() -> float:
	for e in Sfx.board.events():
		e.last_play = -99.0
	return Sfx._now


func _run() -> void:
	# --- the board
	var silent := []
	var no_bus := []
	var lost := []
	for e in Sfx.board.events():
		if not Sfx.has_sound(e.name) and not String(e.name) in OLD_ONLY:
			silent.append(e.name)
		if AudioServer.get_bus_index(e.bus) < 0 or (e.home_bus != &"" and AudioServer.get_bus_index(e.home_bus) < 0):
			no_bus.append(e.name)
		for other in e.also:
			if not Sfx.has_sound(other):
				lost.append("%s -> %s" % [e.name, other])
	check("every sound on the board has something to play", silent.is_empty(), str(silent))
	check("every sound's bus exists", no_bus.is_empty(), str(no_bus))
	check("layered sounds exist", lost.is_empty(), str(lost))
	var asked := RegEx.create_from_string("(?:Sfx\\.play|set_loop|_once|body)\\((?:self, |m, )?\"(\\w+)\"")
	var unknown := []
	for path in ["res://scripts/audio/race_audio.gd", "res://scripts/audio/sfx.gd", "res://scripts/racer/racer_mech.gd", "res://scripts/race/race.gd"]:
		for m in asked.search_all(FileAccess.get_file_as_string(path)):
			if not Sfx.has_sound(m.get_string(1)):
				unknown.append(m.get_string(1))
	check("every sound the code names is on the board", unknown.is_empty(), str(unknown))

	# --- real recordings take over
	var files := {"clang": ["res://sounds/clang_01.wav", "res://sounds/clang_02.wav"], "go": ["res://sounds/go_01.wav", "res://sounds/provisional/go_01.wav"]}
	check("a recording beats a code-made file", SoundFiles.prefer_recorded(files.duplicate(true)).go == ["res://sounds/go_01.wav"])
	check("a stand-in can borrow one file of a set", SoundFiles.named(files, "clang_02") == ["res://sounds/clang_02.wav"])
	var e := Sfx.ev("land").duplicate() as SoundEvent
	e.retire_stand_in()
	check("a retired stand-in drops its disguise", not e.stand_in and e.pitch_scale == 1.0 and e.bus == &"Flight" and not e.trimmed())
	e.free()

	# --- the start
	check("three counts, not two", _played("countdown", 0.0))
	await _frames(5)
	var since := _clear()
	while race.state == "countdown":
		await _frames(1)
	await _frames(3)
	check("go", _played("go", since))

	# --- moving
	for m in race.pack.rivals:
		m.set_physics_process(false)
		m.global_position += Vector3.UP * 4000.0
	race.pack.set_physics_process(false)
	race.set_physics_process(false)
	player.set_physics_process(true)
	var drive := Driver.new()
	player.bot = drive
	await _place(race.course.start_s + 60.0, 60.0)
	drive.throttle = 1.0
	await _frames(40)
	check("skates sound on the ground", _level("skate_cruise") > -12.0, "%.0f dB" % _level("skate_cruise"))
	check("brakes are quiet until used", _level("brake") < -50.0)
	since = _clear()
	drive.throttle = 0.0
	drive.brake = 1.0
	await _frames(20)
	check("lifting off winds the engine down", _played("engine_decel", since))
	check("braking is heard", _level("brake") > -12.0, "%.0f dB" % _level("brake"))
	drive.brake = 0.0
	drive.throttle = 1.0
	await _place(race.course.start_s + 60.0, 60.0)
	since = _clear()
	drive.jump = true
	await _frames(30)
	check("hop, then jets", _played("jump", since) and _played("jet_start", since) and _level("jets") > -12.0)
	check("skates fall silent in the air", _level("skate_cruise") < -30.0, "%.0f dB" % _level("skate_cruise"))
	drive.jump = false

	# --- thrust
	for mode in ["buttons", "hybrid"]:
		Game.boost_input_mode = mode
		await _place(race.course.start_s + 60.0, 40.0)
		player._refill_resources()
		drive.vector = Vector2.ZERO
		drive.side = 0.0
		drive.boost = false
		await _frames(70)
		since = _clear()
		if mode == "hybrid": drive.vector = Vector2.RIGHT
		else: drive.side = 1.0
		await _frames(4)
		check("%s: sideways thrust has its own sound" % mode, _played("lateral_thrust", since) and not _played("quick_boost", since))
		drive.vector = Vector2.ZERO
		drive.side = 0.0
		await _place(race.course.start_s + 60.0, 30.0)
		player._refill_resources()
		await _frames(70)
		since = _clear()
		if mode == "hybrid": drive.vector = Vector2.UP
		else: drive.boost = true
		await _frames(30)
		check("%s: forward boost lights" % mode, _played("quick_boost", since) and not _played("lateral_thrust", since))
		check("%s: no cutoff while it burns" % mode, not _played("boost_end", since))
		drive.vector = Vector2.ZERO
		drive.boost = false
		await _frames(12)
		check("%s: and shuts off" % mode, _played("boost_end", since))

	Game.boost_input_mode = "buttons"
	await _place(race.course.start_s + 60.0, player.tuning.top_speed * player.tuning.sustain_speed_factor)
	player._refill_resources()
	drive.boost = true
	drive.throttle = 1.0
	await _frames(20)
	since = _clear()
	await _frames(40)
	check("holding boost at top speed doesn't keep relighting it", not _played("quick_boost", since) and not _played("boost_end", since))
	drive.boost = false

	# --- bars
	player._refill_resources()
	await _frames(3)
	since = _clear()
	player.impact_recharge_delay = 9.0
	player.fuel = 0.1
	await _frames(3)
	check("low energy warns once", _played("energy_low", since) and not _played("energy_empty", since))
	player.fuel = 0.0
	await _frames(3)
	check("empty is a different sound", _played("energy_empty", since))
	since = _clear()
	await _frames(30)
	check("and neither repeats", not _played("energy_low", since) and not _played("energy_empty", since))
	since = _clear()
	player.armor_charge = player.tuning.impact_charge_cost * 0.5
	await _frames(3)
	check("low armor warns, and the hit that did it buckles plates", _played("armor_low", since) and _played("chassis_damage", since))
	await _secs(1.0)
	since = _clear()
	player.impact_recharge_delay = 0.0
	await _frames(4)
	check("recharge is heard starting", _played("energy_recharge", since) and _played("armor_recharge", since))
	since = _clear()
	player._refill_resources()
	await _frames(4)
	check("a respawn's refill stays quiet", not _played("energy_full", since) and not _played("energy_recharge", since))

	# --- rivals
	await _place(race.course.start_s + 60.0, 50.0)
	var ids := {}
	for i in race.pack.rivals.size():
		var m: RacerMech = race.pack.rivals[i]
		m.global_position = player.global_position + player.heading * (12.0 + 6.0 * i)
		m.velocity = Vector3.ZERO
	player.set_physics_process(false)
	await _frames(30)
	for i in RaceAudio.RIVAL_VOICES + 2:
		if Sfx.loop_live("rival_engine", "_%d" % i):
			ids[Sfx.race_audio._slots[i]] = true
	check("the nearest rivals get an engine each, and no more than the limit", ids.size() == RaceAudio.RIVAL_VOICES, "%d of %d" % [ids.size(), race.pack.rivals.size()])
	check("the voices are the nearest three", race.pack.rivals.slice(0, 3).all(func(m): return ids.has(m)))
	since = _clear()
	var passer: RacerMech = race.pack.rivals[0]
	passer.velocity = -player.heading * 30.0
	passer.global_position = player.global_position - player.heading * 6.0
	await _frames(8)
	check("a rival going by is heard", _played("rival_pass", since))
	check("Doppler: towards you is higher, away is lower", RaceAudio.doppler(Vector3(0, 0, -30), Vector3(0, 0, 50), Vector3.ZERO) > 1.1 and RaceAudio.doppler(Vector3(0, 0, 30), Vector3(0, 0, 50), Vector3.ZERO) < 0.9)
	since = _clear()
	Sfx.race_audio.contact(player, passer, 4.0, false)
	check("a brush", _played("racer_contact_light", since) and not _played("racer_contact_heavy", since))
	since = _clear()
	Sfx.race_audio.contact(player, passer, 20.0, true)
	check("a body check", _played("body_check", since))

	# --- race
	since = _clear()
	race.next_cp += 1
	await _frames(3)
	check("gates stay quiet in a pack", not _played("checkpoint", since))
	var pack := race.pack
	race.pack = null
	race.next_cp += 1
	await _frames(3)
	race.pack = pack
	check("and chirp in a time trial", _played("checkpoint", since))
	since = _clear()
	race.lap = RacePack.LAPS
	await _secs(1.2)
	check("final lap", _played("final_lap", since))
	player.wrong_way = true
	since = _clear()
	await _frames(20)
	check("wrong way waits to be sure", not _played("wrong_way", since))
	await _secs(1.0)
	check("then warns", _played("wrong_way", since))
	player.wrong_way = false
	since = _clear()
	race.state = "finished"
	await _frames(3)
	check("finish", _played("race_finish", since))

	# --- enclosed spaces
	var ra := Sfx.race_audio
	ra._enclosed_now = 1.0
	ra.set_physics_process(false)
	await _frames(40)
	var flight := AudioServer.get_bus_index("Flight")
	check("a tunnel echoes", AudioServer.is_bus_effect_enabled(flight, 0) and AudioServer.get_bus_effect(flight, 0).wet > 0.2)
	ra._enclosed_now = 0.0
	await _frames(40)
	check("open air doesn't, and costs nothing", not AudioServer.is_bus_effect_enabled(flight, 0))
	ra.set_physics_process(true)

	# --- menu
	DevMenu.open()
	await _frames(3)
	since = _clear()
	var b := Button.new()
	DevMenu._panel.add_child(b)
	b.grab_focus()
	b.pressed.emit()
	check("menu ticks and clicks", _played("ui_move", since) and _played("ui_select", since))
	b.queue_free()
	DevMenu.close()

	# Only an editor build can write a project resource. Model the editor's UID cache.
	if OS.has_feature("editor"):
		var suffix := ResourceUID.id_to_text(ResourceUID.create_id()).trim_prefix("uid://")
		var layout_path := "res://_mix_probe_" + suffix + ".tres"
		var board_path := "user://mix_probe_" + suffix + ".tscn"
		var uid := ResourceUID.create_id()
		var saved := ResourceSaver.save(AudioServer.generate_bus_layout(), layout_path)
		check("prepare mixer UID", saved == OK and ResourceSaver.set_uid(layout_path, uid) == OK)
		ResourceUID.add_id(uid, layout_path)
		for i in 2:
			var result := Sfx.save_mix(board_path, layout_path)
			# Check the file itself. The cache alone can hide a stripped UID until restart.
			var header := FileAccess.get_file_as_string(layout_path).get_slice("\n", 0)
			check("mixer save preserves bus UID", result.begins_with("Saved to") and header.contains(ResourceUID.id_to_text(uid)), result)
		ResourceUID.remove_id(uid)
		DirAccess.remove_absolute(layout_path)
		DirAccess.remove_absolute(board_path)

	print("AUDIO: %d failures" % fails)
	get_tree().quit(1 if fails > 0 else 0)


class Driver:
	var throttle := 0.0
	var brake := 0.0
	var steer := 0.0
	var side := 0.0
	var jump := false
	var boost := false
	var vector := Vector2.ZERO

	func drive(_m: RacerMech) -> Dictionary:
		return {"throttle": throttle, "brake": brake, "steer": steer, "side": side, "jump": jump, "boost": boost, "vector": vector}
