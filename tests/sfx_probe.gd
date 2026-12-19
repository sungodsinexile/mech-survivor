extends "res://tests/probe.gd"
## Sound system: the index, variants, one-shots, loops driven by state, music,
## and that every event the game fires has a file.
##   godot --headless --fixed-fps 60 --path . res://scenes/cutter_main.tscn -- --test=res://tests/sfx_probe.gd


func _run() -> void:
	await _frames(10)
	check("file names become keys", Sfx.key_of("punch_01.wav") == "punch" and Sfx.key_of("ambient_music_06.wav") == "ambient_music"
		and Sfx.key_of("Clang (2).wav") == "clang" and Sfx.key_of("big_attack_warning_01.ogg") == "big_attack_warning",
		"%s %s %s" % [Sfx.key_of("punch_01.wav"), Sfx.key_of("Clang (2).wav"), Sfx.key_of("ambient_music_06.wav")])
	var missing := []
	for ev in Sfx.EVENTS:
		if not Sfx.has_key(String(Sfx.EVENTS[ev][0])):
			missing.append("%s (%s)" % [ev, Sfx.EVENTS[ev][0]])
	for lp in Sfx.LOOPS:
		if not Sfx.has_key(String(Sfx.LOOPS[lp][0])):
			missing.append("%s (%s)" % [lp, Sfx.LOOPS[lp][0]])
	check("every event and loop has a file", missing.is_empty(), "missing: %s" % str(missing))
	check("variants are found (4 punches)", (Sfx.files.get("punch", []) as Array).size() >= 4, str(Sfx.files.get("punch", [])))
	# variants never repeat back to back
	var prev := ""
	var repeats := 0
	for i in 30:
		Sfx._stream("punch")
		var cur := str(Sfx._last["punch"])
		if cur == prev:
			repeats += 1
		prev = cur
	check("a variant never plays twice in a row", repeats == 0, "%d repeats" % repeats)
	var p := Sfx.play("punch")
	check("a one-shot plays", p != null and p.playing, str(p))
	var p2 := Sfx.play("punch")
	check("a mash is throttled (min gap)", p2 == null, str(p2))
	await _secs(0.1)
	var p3 := Sfx.play("weak_destroyed", player.global_position + Vector3(50, 0, 0), 0.0, 500.0)
	check("a 3D one-shot plays where it happens", p3 is AudioStreamPlayer3D and p3.playing, str(p3))
	# engine and wind follow speed
	player.velocity = -player.global_basis.z * player.tuning.cruise_speed * 0.5
	await _frames(20)
	var cr: AudioStreamPlayer = Sfx._loops.get("engine_cruise")
	var slow_pitch := cr.pitch_scale if cr != null else 0.0
	var bo = Sfx._loops.get("engine_boost")
	var boost_slow: float = bo.volume_db if bo != null else -80.0
	player.velocity = -player.global_basis.z * player.tuning.boost_speed
	await _frames(20)
	bo = Sfx._loops.get("engine_boost")
	check("the engine climbs and the boost layer comes in with speed", cr != null and cr.playing and cr.pitch_scale > slow_pitch + 0.1 and bo != null and bo.volume_db > boost_slow + 10.0,
		"pitch %.2f -> %.2f, boost %.0f -> %.0f dB" % [slow_pitch, cr.pitch_scale if cr else 0.0, boost_slow, bo.volume_db if bo else -80.0])
	# the Cutter's body loop is positional at the boss
	var body = Sfx._loops.get("cutter_body")
	check("the Cutter is heard from where it is", body is AudioStreamPlayer3D and body.playing, str(body))
	var drill = Sfx._loops.get("drilling")
	check("drilling is heard while it drills", drill != null and drill.playing, str(drill))
	# music
	await _frames(5)
	check("music plays", Sfx._music[Sfx._music_i].playing, "")
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit()
