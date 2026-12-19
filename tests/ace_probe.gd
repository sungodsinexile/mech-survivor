extends "res://tests/probe.gd"
## The ace, mechanic by mechanic:
##   godot --headless --fixed-fps 60 --path . -- --test=res://tests/ace_probe.gd

var ace: Ace


func _spawn_ace(offset: Vector3) -> Ace:
	if ace != null and is_instance_valid(ace):
		ace.queue_free()
		await _frames(2)
	ace = Ace.new()
	ace.position = player.global_position + offset
	ace.set_meta("arena", -1)
	main.add_child(ace)
	await _frames(2)
	return ace


func _face_ace() -> void:
	var to := ace.aim_center() - player.rig.cam.global_position
	player.rig.yaw = atan2(-to.x, -to.z)
	player.rig.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	player.rig.idle_t = 0.0


func _reset_player() -> void:
	player.ap = player.tuning.ap_max
	player.hurt_t = 0.0
	player.stun_t = 0.0
	player.velocity = Vector3.ZERO
	Game.witch_t = 0.0
	Engine.time_scale = 1.0


func _run() -> void:
	Game.enemies_enabled = false
	_clear_enemies()
	var a3: Dictionary = main.arenas[2]
	_place_on_path(int((float(a3["s0"]) + 150.0) / 20.0))
	await _frames(5)
	var f := -player.global_basis.z

	print("=== ACE ===")
	await _spawn_ace(f * 60.0 + Vector3.UP * 4.0)
	check("ace spawns as a boss wearing the mech model", ace.is_in_group("boss") and ace.model != null and ace.model.wings.size() == 2, "")

	# 1) Rush lands on a player who doesn't dodge.
	_reset_player()
	ace._windup(player, 0.6)
	var ap0 := player.ap
	for i in 180:
		await get_tree().physics_frame
		player.velocity = Vector3.ZERO
		if player.ap < ap0:
			break
	check("rush dash lands on a player who doesn't dodge", player.ap < ap0, "AP %.0f -> %.0f" % [ap0, player.ap])
	await _secs(2.0)

	# 2) Perfect dodge on the rush: witch time, guard damage, ace spent.
	_reset_player()
	await _spawn_ace(f * 60.0 + Vector3.UP * 2.0)
	ace._windup(player, 0.6)
	var g0 := ace.guard
	var dodged := false
	for i in 200:
		await get_tree().physics_frame
		player.velocity = Vector3.ZERO
		if ace.state == Ace.S.DASH and ace.aim_center().distance_to(player.aim_center()) < 30.0 and not dodged:
			dodged = true
			Input.action_press("move_right", 1.0)
			await _tap("dodge")
			Input.action_release("move_right")
		if dodged and ace.state == Ace.S.RECOVER:
			break
	check("dodging the rush: perfect dodge, witch time, guard down, ace spent", ace.state == Ace.S.RECOVER and Game.witch_t > 0.0 and ace.guard < g0 and player.ap == player.tuning.ap_max,
		"state %d witch %.2f guard %.0f" % [ace.state, Game.witch_t, ace.guard])
	# 3) Punish while spent: full damage x1.4.
	var hp0 := ace.hp
	player.lock_target = ace
	_face_ace()
	await _tap("atk_strike")
	for i in 120:
		await get_tree().physics_frame
		if ace.hp < hp0:
			break
	var punish := hp0 - ace.hp
	check("after a dodged rush it hangs spent within reach, and hits PUNISH", punish > 0.0, "dealt %.0f" % punish)
	await _secs(0.5)

	# 4) A slow approach gets evaded.
	_reset_player()
	await _spawn_ace(f * 30.0)
	ace._go(Ace.S.ORBIT, 99.0)
	ace.orbit_speed = 0.1
	await _frames(5)
	hp0 = ace.hp
	player.lock_target = ace
	_face_ace()
	await _tap("atk_strike")
	await _secs(1.2)
	check("a slow dash at it gets EVADED", ace.evades >= 1 and ace.hp == hp0, "evades %d, hp %.0f" % [ace.evades, ace.hp])

	# 5) A fast approach isn't evaded, but outside a stagger it rolls with hits (55%).
	_reset_player()
	await _spawn_ace(f * 60.0)
	ace._go(Ace.S.ORBIT, 99.0)
	ace.orbit_speed = 0.1
	await _frames(3)
	hp0 = ace.hp
	player.lock_target = ace
	_face_ace()
	player.velocity = (ace.global_position - player.global_position).normalized() * 110.0
	await _tap("atk_strike")
	for i in 90:
		await get_tree().physics_frame
		if ace.hp < hp0:
			break
	check("a fast dash isn't evaded and lands (reduced, no launch)", ace.evades == 0 and ace.hp < hp0 and ace.knock_t <= 0.0, "evades %d dealt %.0f" % [ace.evades, hp0 - ace.hp])
	await _secs(0.4)

	# 5b) Mashing it in neutral gets you REPELLED.
	_reset_player()
	ace.global_position = player.global_position + f * 8.0
	ace.velocity = Vector3.ZERO
	ace.evade_t = 99.0
	ace._go(Ace.S.ORBIT, 99.0)
	var ap1 := player.ap
	for i in 150:
		player.lock_target = ace
		_face_ace()
		if ace.state != Ace.S.REPEL:
			ace.global_position = player.global_position + f * 6.0
			ace.velocity = Vector3.ZERO
		Input.action_press("atk_strike")
		await get_tree().physics_frame
		Input.action_release("atk_strike")
		await get_tree().physics_frame
		if ace.repels > 0 and player.ap < ap1:
			break
	check("mashing it in neutral gets you REPELLED", ace.repels >= 1 and player.ap < ap1, "repels %d AP %.0f -> %.0f" % [ace.repels, ap1, player.ap])
	await _secs(1.0)

	# 5c) △ is the breaker: a slam cracks guard much more than a punch.
	_reset_player()
	ace.global_position = player.global_position + f * 6.0
	ace.velocity = Vector3.ZERO
	ace.evade_t = 99.0
	ace._go(Ace.S.ORBIT, 99.0)
	ace._neutral_hits.clear()
	ace.guard = ace.guard_max
	player.lock_target = ace
	_face_ace()
	player.combat.combo_t = 0.0
	await _tap("atk_strike")
	await _secs(0.25)
	var g_punch := ace.guard_max - ace.guard
	ace.guard = ace.guard_max
	ace._neutral_hits.clear()
	ace.global_position = player.global_position + f * 6.0
	ace._go(Ace.S.ORBIT, 99.0)
	player.combat.combo_t = 0.0
	player.counter_t = 1.2
	await _tap("atk_strike")
	await _secs(0.25)
	var g_counter := ace.guard_max - ace.guard
	check("a COUNTER rattles its FOCUS far more than a PUNCH", g_counter > g_punch * 2.5 and g_counter > 0.0, "punch %.1f, counter %.1f focus" % [g_punch, g_counter])
	await _secs(1.0)

	# 5d) FOCUS also wears from gunfire (no HP damage) and from any perfect dodge nearby.
	_reset_player()
	ace.global_position = player.global_position + f * 40.0
	ace.velocity = Vector3.ZERO
	ace._go(Ace.S.ORBIT, 99.0)
	ace.orbit_speed = 0.1
	ace.guard = ace.guard_max
	var hp_g := ace.hp
	player.lock_target = ace
	_face_ace()
	Input.action_press("gun")
	await _secs(2.0)
	Input.action_release("gun")
	var gun_focus := ace.guard_max - ace.guard
	check("gunfire wears its FOCUS (but not its HP)", gun_focus > 15.0 and ace.hp == hp_g, "focus -%.0f in 2 s of fire" % gun_focus)
	ace.guard = ace.guard_max
	ace.guard_regen_t = 0.0
	player.dodge_fresh = true
	player.perfect_dodge()
	Game.witch_t = 0.0
	Engine.time_scale = 1.0
	check("a committed perfect dodge near it wears its FOCUS", ace.guard <= ace.guard_max - Ace.FOCUS_PER_DODGE + 0.01, "focus %.0f" % ace.guard)
	# The exploit (Dec 18): perfect dodges drain focus at most once per gap, and a
	# mashed dodge (too soon after the last) earns nothing at all.
	var g1 := ace.guard
	player.dodge_fresh = true
	player.perfect_dodge()
	Game.witch_t = 0.0
	Engine.time_scale = 1.0
	check("perfect dodges can't drain focus back to back", ace.guard >= g1 - 0.01, "focus %.0f -> %.0f" % [g1, ace.guard])
	var pd0 := player.perfect_dodges
	player.since_dodge = 0.1
	player._dodge()
	player.perfect_dodge()
	Game.witch_t = 0.0
	Engine.time_scale = 1.0
	check("a mashed dodge (too soon after the last) is never PERFECT", player.perfect_dodges == pd0 and player.iframes < player.tuning.dodge_iframes,
		"perfects %d -> %d, i-frames %.2f" % [pd0, player.perfect_dodges, player.iframes])
	player.counter_t = 0.0
	ace.orbit_speed = 70.0
	await _secs(1.0)

	# 6) Clash: hitting it during its wind-up.
	_reset_player()
	await _spawn_ace(f * 12.0)
	await _frames(2)
	ace.evade_t = 99.0
	ace._windup(player, 2.0)
	g0 = ace.guard
	hp0 = ace.hp
	player.lock_target = ace
	_face_ace()
	await _tap("atk_strike")
	for i in 90:
		await get_tree().physics_frame
		if ace.clashes > 0:
			break
	await _frames(2)
	check("hitting the wind-up CLASHES: both bounce, guard drops, no damage to you (a punch: a little)", ace.clashes == 1 and ace.guard <= g0 - 7.0 and player.ap == player.tuning.ap_max and ace.hp == hp0,
		"clashes %d guard %.0f -> %.0f" % [ace.clashes, g0, ace.guard])
	await _secs(1.0)

	# 7) Guard break -> stagger -> launches and 1.5x.
	_reset_player()
	await _spawn_ace(f * 10.0)
	ace._go(Ace.S.RECOVER, 5.0)
	ace.guard = 5.0
	hp0 = ace.hp
	player.lock_target = ace
	_face_ace()
	await _tap("atk_strike")
	for i in 90:
		await get_tree().physics_frame
		if ace.staggered():
			break
	check("breaking its FOCUS STAGGERS it", ace.staggered() and ace.staggers == 1, "state %d" % ace.state)
	await _secs(0.3)
	var hp1 := ace.hp
	_face_ace()
	player.counter_t = 1.2
	await _tap("atk_strike")
	for i in 90:
		await get_tree().physics_frame
		if ace.hp < hp1:
			break
	await _frames(3)
	check("staggered, it can be launched", ace.hp < hp1 and ace.knock_t > 0.0, "dealt %.0f knock %.2f" % [hp1 - ace.hp, ace.knock_t])
	await _secs(4.5)
	check("the stagger ends and its guard comes back", not ace.staggered() and ace.guard == ace.guard_max, "state %d guard %.0f" % [ace.state, ace.guard])

	# 8) Phase 2 at half HP, then down.
	ace.global_position = player.global_position + f * 10.0
	ace.velocity = Vector3.ZERO
	ace.reset_physics_interpolation()
	ace._go(Ace.S.RECOVER, 5.0)
	ace.hp = ace.max_hp * 0.502
	_reset_player()
	player.lock_target = ace
	_face_ace()
	await _tap("atk_strike")
	await _secs(1.0)
	check("at half HP: LIMIT BREAK (phase 2)", ace.phase == 2, "hp %.0f" % ace.hp)
	ace.global_position = player.global_position + f * 10.0
	ace.velocity = Vector3.ZERO
	ace._go(Ace.S.RECOVER, 5.0)
	ace.hp = 5.0
	var kills0 := player.kills
	_face_ace()
	await _tap("atk_strike")
	await _secs(2.5)
	check("finishing it: ACE DOWN, counts as a kill", not is_instance_valid(ace) or not ace.is_alive(), "kills %d -> %d" % [kills0, player.kills])

	# 9) Level wiring: arena 3 ends with the ace, and going down to it is a rematch.
	var waves: Array = main.ARENA_WAVES[2]
	check("arena 3's last wave is the ace", (waves[-1] as Dictionary).has("ace") and waves.size() == 6, "")
	Game.enemies_enabled = true
	_clear_enemies()
	_reset_player()
	a3["state"] = "intro"
	a3["t"] = 0.0
	a3["wave"] = 4
	main.current = 2
	await _secs(0.5)
	var bosses := get_tree().get_nodes_in_group("boss").size()
	player.take_damage(9999.0, player.global_position + Vector3.FORWARD)
	await _secs(3.0)
	check("ace wave spawns the ace; going down = REMATCH at the ace, not wave 1", bosses == 1 and int(a3["wave"]) == 5 and get_tree().get_nodes_in_group("boss").size() >= 1,
		"bosses %d, wave after respawn %d" % [bosses, int(a3["wave"]) + 1])
	player.hurt_t = 99.0
	await _secs(4.0)
	var esc := 0
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.has_meta("escort") and e.is_alive():
			esc += 1
	check("VESPER brings escort drones to bounce off", esc >= 2, "%d escorts" % esc)
	for b in get_tree().get_nodes_in_group("boss"):
		b.hp = 1.0
		b._hurt(10.0, Vector3.ZERO)
	await _secs(2.5)
	esc = 0
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.has_meta("escort") and e.is_alive():
			esc += 1
	check("the escorts go down with the ace, and the arena opens", esc == 0 and a3["state"] == "cleared", "escorts %d, arena %s" % [esc, a3["state"]])
	Game.enemies_enabled = false
	# SWEEP: hug it while it's composed and it bursts you off; a dodge in place
	# inside the burst doesn't save you.
	_reset_player()
	var fw := -player.global_basis.z
	await _spawn_ace(fw * 10.0)
	await _frames(2)
	ace.evade_t = 99.0
	ace.state = Ace.S.ORBIT
	ace.state_t = 99.0
	ace.guard = ace.guard_max
	var sw0 := ace.sweeps
	var swept := false
	for i in 240:
		await get_tree().physics_frame
		player.velocity = Vector3.ZERO
		ace.velocity = Vector3.ZERO
		if ace.state == Ace.S.ORBIT:
			ace.state_t = 99.0
		if ace.state == Ace.S.REPEL and ace.state_t < 0.05:
			player.iframes = 1.0     # dodging in place, inside the burst
			swept = true
		if swept and ace.state != Ace.S.REPEL:
			break
	await _frames(2)
	check("hugging it at high focus gets you SWEPT, and a dodge in place doesn't save you", ace.sweeps > sw0 and player.ap < player.tuning.ap_max,
		"sweeps %d, AP %.0f" % [ace.sweeps - sw0, player.ap])
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit(fails)
