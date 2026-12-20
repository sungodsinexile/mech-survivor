extends "res://tests/probe.gd"
## Combat v2: directional moves, strings, the heavy, the dodge cancel, the grab.
##   godot --headless --fixed-fps 60 --path . -- --test=res://tests/combat_probe.gd

var cb: FlightCombat


func _setup(dist := 9.0) -> Vector3:
	_clear_enemies()
	_release_all()
	await _frames(3)
	_place_on_path(3)
	player.velocity = Vector3.ZERO
	cb.route.clear()
	cb.combo_t = 0.0
	cb.recover_t = 0.0
	cb.next_heavy = -1.0
	await _frames(3)
	var fwd: Vector3 = player.basis_vectors()[0]
	fwd.y = 0.0
	return player.aim_center() + fwd.normalized() * dist


func _enemy(e: Enemy, pos: Vector3, hp := 400.0) -> Enemy:
	e.frozen = true
	e.position = pos
	main.add_child(e)
	e.max_hp = hp
	e.hp = hp
	player.lock_target = e
	return e


func _strike(frames := 2) -> void:
	await _tap("atk_strike", frames)
	await _landed()
	await _secs(0.25)


## Wait for the attack's dash to arrive (or give up).
func _landed() -> void:
	for i in 60:
		await get_tree().physics_frame
		if cb.dash_t <= 0.0 and cb.queue == 0 and i > 2:
			return


func _run() -> void:
	await _frames(10)
	cb = player.combat
	player.tempo = 100.0
	player.tuning.bumper_moves = true   # (off by default since Dec 19; the checks still cover them)
	# JAB, and three in a row is the RUSH string
	var p := await _setup()
	var w := _enemy(Wasp.new(), p) as Wasp
	var h0 := w.hp
	await _strike()
	check("✕ (neutral) is a JAB", cb.last_move == "punch" and w.hp < h0, "move %s, hp %.0f -> %.0f" % [cb.last_move, h0, w.hp])
	await _strike()
	var before_third := w.hp
	await _strike()
	check("JAB JAB JAB is the RUSH string (a finisher flurry)", _had("RUSH") and before_third - w.hp > (h0 - before_third) * 0.7, "rush seen %s, third took %.0f" % [str(_had("RUSH")), before_third - w.hp])
	# HOOK: stick sideways goes round a shield that blocks a jab
	p = await _setup(12.0)
	var sh := _enemy(ShieldBearer.new(), p) as ShieldBearer
	sh.facing = (player.global_position - sh.global_position).normalized()
	var s0 := sh.hp
	await _strike()
	var jab_blocked := is_equal_approx(sh.hp, s0)
	p = await _setup(12.0)
	sh = _enemy(ShieldBearer.new(), p) as ShieldBearer
	sh.facing = (player.global_position - sh.global_position).normalized()
	s0 = sh.hp
	Input.action_press("move_right")
	await _frames(4)
	var prev := cb.preview()
	await _tap("atk_strike")
	for i in 60:
		await get_tree().physics_frame
		if sh.hp < s0:
			break
	Input.action_release("move_right")
	check("stick sideways + ✕ is a HOOK: it goes round a shield that blocks a jab", jab_blocked and prev == "hook" and sh.hp < s0, "jab blocked %s, preview %s, shield hp %.0f -> %.0f" % [str(jab_blocked), prev, s0, sh.hp])
	await _secs(0.4)
	# LAUNCHER (R1) and SPIKE (L1)
	p = await _setup()
	w = _enemy(Wasp.new(), p) as Wasp
	w.frozen = false
	Input.action_press("ascend")
	await _frames(2)
	await _tap("atk_strike")
	await _landed()
	Input.action_release("ascend")
	check("R1 + ✕ is a LAUNCHER: it goes up", cb.last_move == "uppercut" and w.velocity.y > 5.0, "move %s, vy %.1f" % [cb.last_move, w.velocity.y])
	p = await _setup()
	w = _enemy(Wasp.new(), p + Vector3.UP * 4.0) as Wasp
	w.frozen = false
	Input.action_press("descend")
	await _frames(2)
	await _tap("atk_strike")
	await _landed()
	Input.action_release("descend")
	check("L1 + ✕ is a SPIKE: it goes down", cb.last_move in ["slam", "meteor"] and w.velocity.y < -5.0, "move %s, vy %.1f" % [cb.last_move, w.velocity.y])
	# HEAVY: hold ✕; through a brute's armor where a jab clangs; slow to recover; a dodge cancels it
	p = await _setup()
	var br := _enemy(Brute.new(), p, 600.0) as Brute
	var b0 := br.hp
	await _strike()
	var jab_clang := is_equal_approx(br.hp, b0)
	await _secs(0.4)
	Input.action_press("atk_strike")
	await _secs(1.0)
	var charged := cb.charge()
	Input.action_release("atk_strike")
	var rec := 0.0
	for i in 60:
		await get_tree().physics_frame
		if cb.last_move == "heavy":
			rec = cb.recover_t
			break
	check("hold ✕ charges a HEAVY that goes through armor a jab clangs off", jab_clang and charged > 0.9 and cb.last_move == "heavy" and br.hp < b0 - 40.0,
		"jab clang %s, charge %.2f, move %s, brute %.0f -> %.0f" % [str(jab_clang), charged, cb.last_move, b0, br.hp])
	Input.action_press("move_left")
	await _frames(2)
	await _tap("dodge")
	Input.action_release("move_left")
	check("the HEAVY is slow to recover, and a dodge cancels that", rec > player.tuning.attack_recovery + 0.1 and cb.recover_t <= 0.01, "recovery %.2f, after dodge %.2f" % [rec, cb.recover_t])
	await _secs(0.5)
	# GRAB: spends tempo, catches, throws where you push
	p = await _setup(14.0)
	var g := _enemy(Wasp.new(), p, 300.0) as Wasp
	g.frozen = false
	player.tempo = 60.0
	var t0 := player.tempo
	Input.action_press("move_left")
	await _tap("ultimate")
	var thrown := false
	var throw_v := Vector3.ZERO
	for i in 90:
		await get_tree().physics_frame
		if cb.grab_phase == "" and g.velocity.length() > 20.0:
			thrown = true
			throw_v = g.velocity
			break
	Input.action_release("move_left")
	var left: Vector3 = -player._flat_right()
	check("△ GRAB catches it and throws it where you push (spends tempo)", thrown and player.tempo < t0 - 5.0 and throw_v.normalized().dot(left) > 0.5,
		"thrown %s at %.0f m/s, along the stick %.2f, tempo %.0f -> %.0f" % [str(thrown), throw_v.length(), throw_v.normalized().dot(left), t0, player.tempo])
	player.tempo = 0.0
	p = await _setup(10.0)
	_enemy(Wasp.new(), p)
	await _tap("ultimate")
	check("…and without the tempo it refuses", cb.grab_phase == "" and _had("GRAB needs tempo"), "")
	# DRIVE: launcher, chase (vanish), spike
	player.tempo = 100.0
	p = await _setup()
	w = _enemy(Wasp.new(), p, 900.0) as Wasp
	w.frozen = false
	Input.action_press("ascend")
	await _frames(2)
	await _tap("atk_strike")
	await _landed()
	Input.action_release("ascend")
	await _secs(0.3)
	await _tap("atk_strike")   # the chase: VANISH
	await _landed()
	await _secs(0.3)
	Input.action_press("descend")
	await _frames(2)
	await _tap("atk_strike")
	await _landed()
	Input.action_release("descend")
	check("LAUNCHER, chase, SPIKE is the DRIVE string", _had("DRIVE"), "route %s, last %s" % [str(cb.route), cb.last_move])
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit()
