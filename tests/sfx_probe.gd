extends "res://tests/probe.gd"
## Sound: the board, variants, one-shots, loops driven by state and mixed live
## from the board, music, save round-trip, the mixer.
##   godot --headless --fixed-fps 60 --path . res://scenes/cutter_main.tscn -- --test=res://tests/sfx_probe.gd


func _run() -> void:
	await _frames(10)
	check("file names become keys", SoundFiles.key_of("punch_01.wav") == "punch" and SoundFiles.key_of("ambient_music_06.wav") == "ambient_music"
		and SoundFiles.key_of("Clang (2).wav") == "clang", "%s %s" % [SoundFiles.key_of("punch_01.wav"), SoundFiles.key_of("Clang (2).wav")])
	check("the sound board is loaded", Sfx.board != null and Sfx.events.size() >= 27, "%d sounds" % Sfx.events.size())
	var missing := []
	for n in Sfx.events:
		if not Sfx.has_sound(n) and not (Sfx.FALLBACK.has(n) and Sfx.has_sound(Sfx.FALLBACK[n])):
			missing.append(n)
	check("every sound on the board has files (or a fallback)", missing.is_empty(), "missing: %s" % str(missing))
	var pr := Sfx.ev("punch").stream as AudioStreamRandomizer
	check("variants are in the sound (4 punches, no repeats)", pr != null and pr.streams_count >= 4 and pr.playback_mode == AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS, str(pr.streams_count if pr else 0))
	var p := Sfx.play("punch")
	check("a one-shot plays", p != null and p.playing, str(p))
	check("a mash is throttled (min gap)", Sfx.play("punch") == null, "")
	await _secs(0.2)
	var p3 := Sfx.play("weak_destroyed", player.global_position + Vector3(50, 0, 0))
	check("a positional one-shot plays where it happens", p3 is AudioStreamPlayer3D and p3.playing, str(p3))
	# engine and wind follow speed
	player.velocity = -player.global_basis.z * player.tuning.cruise_speed * 0.5
	await _frames(20)
	var cr: AudioStreamPlayer = Sfx._loops.get("engine_cruise")
	var slow_pitch := cr.pitch_scale if cr != null else 0.0
	var bo = Sfx._loops.get("engine_boost")
	var boost_slow: float = bo.get_meta("level_db") if bo != null else -80.0
	player.velocity = -player.global_basis.z * player.tuning.boost_speed
	await _frames(20)
	bo = Sfx._loops.get("engine_boost")
	check("the engine climbs and the boost layer comes in with speed", cr != null and cr.playing and cr.pitch_scale > slow_pitch + 0.1 and bo != null and float(bo.get_meta("level_db")) > boost_slow + 10.0,
		"pitch %.2f -> %.2f" % [slow_pitch, cr.pitch_scale if cr else 0.0])
	# the board's fader moves the live loop
	var e := Sfx.ev("engine_cruise")
	var v0 := cr.volume_db
	e.volume_db -= 12.0
	await _frames(2)
	check("moving a sound's fader changes it live", cr.volume_db < v0 - 10.0, "%.1f -> %.1f dB" % [v0, cr.volume_db])
	e.volume_db += 12.0
	var body = Sfx._loops.get("cutter_body")
	check("the Cutter is heard from where it is", body is AudioStreamPlayer3D and body.playing, str(body))
	check("drilling is heard while it drills", Sfx._loops.get("drilling") != null and Sfx._loops["drilling"].playing, "")
	check("music plays", Sfx._music[Sfx._music_i].playing, "")
	# save round trip (to a scratch file, not the real board)
	var dodge := Sfx.ev("dodge")
	var dv := dodge.volume_db
	dodge.volume_db = -17.5
	var msg := Sfx.save_mix("user://test_board.tscn", "user://test_bus.tres")
	var back = (ResourceLoader.load("user://test_board.tscn", "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	var bd: SoundEvent = back.find_child("dodge", true, false)
	check("Save writes the mix (a fader change survives a reload)", bd != null and is_equal_approx(bd.volume_db, -17.5) and back.find_child("punch", true, false).stream != null, msg)
	back.free()
	dodge.volume_db = dv
	# sync keeps your volumes
	var pv := Sfx.ev("punch").volume_db
	Sfx.ev("punch").volume_db = 3.5
	Sfx.board.sync()
	check("Sync audio files keeps the volumes you set", is_equal_approx(Sfx.ev("punch").volume_db, 3.5) and (Sfx.ev("punch").stream as AudioStreamRandomizer).streams_count >= 4, "")
	Sfx.ev("punch").volume_db = pv
	# the mixer
	Sfx.mixer.toggle()
	await _frames(2)
	var sliders := 0
	for c in Sfx.mixer.find_children("*", "HSlider", true, false):
		sliders += 1
	check("the mixer: a fader per bus and per sound", sliders >= Sfx.events.size() + AudioServer.bus_count, "%d faders" % sliders)
	Sfx.mixer.toggle()
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit()
