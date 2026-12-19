extends "res://tests/probe.gd"
## Combined-level probe (canyon + locked arenas):
##   godot --headless --fixed-fps 60 --path . -- --test=res://tests/level_probe.gd
##   ... --bot=masher | --bot=dodger   (fighting bot plays the whole level)

var bot := ""
var bot_rng := RandomNumberGenerator.new()


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bot="):
			bot = a.substr(6)
	await _frames(5)
	if bot != "":
		await _bot_run()
		return
	var t := player.tuning
	var keep_enemies := Game.enemies_enabled
	Game.enemies_enabled = false
	_clear_enemies()
	await _frames(3)

	print("=== ON-SCREEN SOFT LOCK ===")
	_place_on_path(55)
	await _frames(3)
	var fwd := -player.global_basis.z
	var behind := _wasp(player.global_position - fwd * 25.0, 2000.0)
	await _frames(3)
	Input.action_press("move_back", 1.0)
	await _frames(3)
	check("an enemy behind you is NOT soft-targeted", player.soft_target == null, "")
	var yaw0 := player.rotation.y
	await _tap("atk_strike")
	Input.action_release("move_back")
	await _secs(0.4)
	check("attacking with nothing on screen doesn't spin you around", behind.hp == 2000.0, "hp %.0f" % behind.hp)
	behind.queue_free()
	var ahead := _wasp(player.global_position + fwd * 30.0, 2000.0)
	await _frames(3)
	check("an enemy on screen is soft-targeted", player.soft_target == ahead, "")
	_clear_enemies()
	await _frames(3)

	print("=== TURRET ===")
	_place_on_path(55)
	await _frames(3)
	var f2 := -player.global_basis.z
	var side := player.global_basis.x
	var tu := Turret.new()
	tu.facing = -side
	tu.position = player.global_position + f2 * 60.0 + side * 40.0 + Vector3.UP * 30.0
	main.add_child(tu)
	await _frames(3)
	var open_pt := tu.global_position - side * 60.0
	var under_pt := tu.global_position + Vector3.DOWN * 40.0 - side * 8.0
	var along_pt := tu.global_position + f2 * 40.0 - side * 1.0
	check("turret covers open air in front of its wall", tu.can_aim_at(open_pt), "")
	check("turret can't aim low beneath itself", not tu.can_aim_at(under_pt), "")
	check("turret can't aim along its own wall", not tu.can_aim_at(along_pt), "")
	_place_on_path(55)
	player.global_position = open_pt
	player.reset_physics_interpolation()
	var ap0 := player.ap
	for i in 240:
		await get_tree().physics_frame
		if player.ap < ap0:
			break
	check("turret lasers, then shoots you in the open", player.ap < ap0, "AP %.0f -> %.0f" % [ap0, player.ap])
	player.ap = t.ap_max
	player.hurt_t = 0.0
	player.global_position = under_pt
	player.reset_physics_interpolation()
	ap0 = player.ap
	await _secs(3.0)
	check("tucked in under the turret you're safe", player.ap == ap0 and tu.threat == 0.0, "AP %.0f" % player.ap)
	var kv := tu.global_position
	player.lock_target = tu
	await _tap("atk_strike")
	for i in 150:
		await get_tree().physics_frame
		if tu.hp < tu.max_hp:
			break
	await _secs(0.3)
	check("hits don't knock a turret off its wall", tu.global_position.distance_to(kv) < 0.5 and tu.hp < tu.max_hp, "moved %.2f m, hp %.0f" % [tu.global_position.distance_to(kv), tu.hp])
	# Killing it ricochets you toward the next enemy instead of leaving you stuck.
	var nxt := Wasp.new()
	nxt.frozen = true
	nxt.position = tu.global_position - side * 70.0 + Vector3.DOWN * 10.0
	main.add_child(nxt)
	await _frames(3)
	tu.hp = 5.0
	events.clear()
	player.lock_target = tu
	player.velocity = Vector3.ZERO
	await _tap("atk_strike")
	for i in 120:
		await get_tree().physics_frame
		if not tu.is_alive():
			break
	await _frames(2)
	var toward := (nxt.global_position - player.global_position).normalized()
	check("killing a turret RICOCHETS you toward the next enemy at speed", _had("RICOCHET") and player.velocity.dot(toward) > 50.0, "%.0f m/s toward it" % player.velocity.dot(toward))
	player.lock_target = null
	_clear_enemies()
	await _secs(0.5)

	print("=== LOCKED ARENA ===")
	Game.enemies_enabled = true
	var a: Dictionary = main.arenas[0]
	_place_on_path(int((float(a["s0"]) - 60.0) / 20.0))
	main.best_index = main.path_index
	await _frames(3)
	autopilot = true
	Input.action_press("move_forward", 1.0)
	for i in 300:
		await get_tree().physics_frame
		if a["state"] != "idle":
			break
	autopilot = false
	_release_all()
	var exit_b: StaticBody3D = a["barriers"]["exit"]
	check("flying into arena 1 locks it (barriers up)", a["state"] != "idle" and exit_b.collision_layer != 0 and main.current == 0, "state %s" % a["state"])
	await _secs(2.0)
	check("wave 1 spawns inside the arena", main.arena_enemies(0) == 5, "%d enemies" % main.arena_enemies(0))
	# Fly at the exit barrier: it stops you.
	var exit_pos := exit_b.global_position
	player.global_position = exit_pos - (-exit_b.global_basis.z) * 40.0
	player.reset_physics_interpolation()
	var to_exit := (exit_pos - player.global_position).normalized()
	player.rig.yaw = atan2(-to_exit.x, -to_exit.z)
	player.rig.pitch = 0.0
	player.hurt_t = 99.0
	Input.action_press("move_forward", 1.0)
	await _secs(2.0)
	_release_all()
	var past := (player.global_position - exit_pos).dot(-exit_b.global_basis.z)
	check("the exit barrier holds you in", past < 0.0, "%.1f m past the barrier" % past)
	# Clear every wave.
	for w in 3:
		for e in get_tree().get_nodes_in_group("enemy"):
			if int(e.get_meta("arena", -1)) == 0:
				e._explode()
		await _secs(2.6)
	check("clearing every wave opens the gate", a["state"] == "cleared" and exit_b.collision_layer == 0 and main.arenas_cleared == 1, "state %s" % a["state"])
	player.hurt_t = 0.0
	# Dying in an arena restarts it from its entrance.
	var b2: Dictionary = main.arenas[1]
	_place_on_path(int((float(b2["s0"]) + 40.0) / 20.0))
	main.best_index = main.path_index
	await _secs(2.5)
	var started := int(b2["wave"]) >= 0
	player.take_damage(5000.0, player.global_position + Vector3.FORWARD)
	await _secs(2.5)
	check("going down in an arena: back to its entrance, arena restarts", started and player.is_alive() and int(b2["wave"]) <= 0 and main.deaths == 1,
		"wave %d, deaths %d, %.0f m from entrance" % [int(b2["wave"]), main.deaths, player.global_position.distance_to(_path(int((float(b2["s0"]) + 10.0) / 20.0)).global_position)])
	Game.enemies_enabled = keep_enemies
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit(fails)


# Fighting bot: autopilot along the canyon; inside a locked arena, hunt the nearest
# arena enemy, mash, and (dodger) dodge wind-ups. Plays the whole level.
func _bot_run() -> void:
	bot_rng.seed = 11
	player.tuning.banked_speed = OS.get_environment("EXP_BANKED") != ""
	player.tuning.steered_exit = OS.get_environment("EXP_STEERED") != ""
	player.tuning.steady_chain = OS.get_environment("EXP_STEADY") != ""
	var spd_sum := 0.0
	var spd_n := 0
	var spd_peak := 0.0
	var fast_t := 0.0
	var acts := ["atk_strike"]
	var ran := 0.0
	if OS.get_environment("BOT_ACE") != "":
		# Straight to the ace: arenas 1-2 cleared, arena 3 on its last wave.
		Game.enemies_enabled = true
		for i in 2:
			main.arenas[i]["state"] = "cleared"
		main.arenas_cleared = 2
		var a3: Dictionary = main.arenas[2]
		_place_on_path(int((float(a3["s0"]) + 60.0) / 20.0))
		main.best_index = main.path_index
		main._lock(a3)
		a3["wave"] = 4
		a3["t"] = 0.5
		await _frames(2)
		_clear_enemies()
	Input.action_press("move_forward", 1.0)
	var arena_time := 0.0
	var ace_seen := false
	var ace_dead := false
	var ace_time := 0.0
	var ace_deaths0 := 0
	var ace_stats := [0, 0, 0]
	var ace_focus := {}
	var ace_sweeps := 0
	var last_cur := -1
	while not main.finished and ran < float(OS.get_environment("BOT_MAX") if OS.get_environment("BOT_MAX") != "" else "900"):
		await get_tree().physics_frame
		ran += 1.0 / 60.0
		if player.tuning.banked_speed:
			# spend surge when there's room to (between fights)
			if player.surge > 40.0 and main.current < 0:
				Input.action_press("surge")
			elif player.surge < 5.0 or main.current >= 0:
				Input.action_release("surge")
		if main.current < 0:
			autopilot = true
			Input.action_press("move_forward", 1.0)
			continue
		autopilot = false
		last_cur = main.current
		spd_sum += player.speed()
		spd_n += 1
		spd_peak = maxf(spd_peak, player.speed())
		if player.speed() > player.tuning.boost_speed * 1.25:
			fast_t += 1.0 / 60.0
		arena_time += 1.0 / 60.0
		if fmod(arena_time, 60.0) < 1.0 / 60.0 and arena_time > 1.0:
			print("  [%.0fs in arenas] arena %d wave %d, %d enemies left" % [arena_time, main.current + 1, int(main.arenas[main.current]["wave"]) + 1, main.arena_enemies(main.current)])
		for b in get_tree().get_nodes_in_group("boss"):
			if b is Ace and b.is_alive():
				if not ace_seen:
					ace_seen = true
					ace_deaths0 = main.deaths
				ace_time += 1.0 / 60.0
				ace_stats = [b.staggers, b.clashes, b.evades]
				ace_focus = b.focus_log
				ace_sweeps = b.sweeps
		if ace_seen and get_tree().get_nodes_in_group("boss").is_empty() and main.arenas_cleared == 3:
			ace_dead = true
		var tgt: Node3D = null
		var bd := INF
		for e in get_tree().get_nodes_in_group("enemy"):
			if e.is_alive() and int(e.get_meta("arena", -1)) == main.current:
				var d: float = e.global_position.distance_to(player.global_position)
				if d < bd:
					bd = d
					tgt = e
		if tgt != null:
			var to: Vector3 = tgt.aim_center() - player.rig.cam.global_position
			player.rig.yaw = atan2(-to.x, -to.z)
			player.rig.pitch = atan2(to.y, Vector2(to.x, to.z).length())
			player.rig.idle_t = 0.0
			Input.action_press("move_forward", 1.0 if bd > 25.0 else 0.4)
			if bd < 60.0 and bot_rng.randf() < 0.3:
				var act: String = acts[bot_rng.randi() % acts.size()]
				Input.action_press(act)
				await get_tree().physics_frame
				Input.action_release(act)
			if bot == "hugger":
				# the exploit: sit in its face, spam dodge and attack
				Input.action_press("move_forward", 1.0 if bd > 6.0 else 0.2)
				if player.dodge_cd <= 0.0:
					Input.action_press("move_right" if bot_rng.randf() < 0.5 else "move_left", 1.0)
					await _tap("dodge")
					Input.action_release("move_right")
					Input.action_release("move_left")
				Input.action_press("atk_strike")
				await get_tree().physics_frame
				Input.action_release("atk_strike")
			if bot == "dodger" and player.dodge_cd <= 0.0:
				for e in get_tree().get_nodes_in_group("enemy"):
					var ed: float = e.global_position.distance_to(player.global_position)
					var ace_dash: bool = e is Ace and (e as Ace).state == Ace.S.DASH and ed < 35.0
					var ace_gun: bool = e is Ace and (e as Ace).state == Ace.S.GUN and e.threat > 0.75 and ed < 120.0
					if e.is_alive() and (ace_dash or ace_gun or (not (e is Ace) and e.threat > 0.75 and ed < (170.0 if (e is Lancer or e is Turret) else 45.0))):
						Input.action_press("move_right" if bot_rng.randf() < 0.5 else "move_left", 1.0)
						await _tap("dodge")
						Input.action_release("move_right")
						Input.action_release("move_left")
						break
		if player.ult >= 100.0:
			await _tap("ultimate")
	_release_all()
	autopilot = false
	if ace_seen and main.arenas_cleared == 3:
		ace_dead = true
	if ace_seen:
		print("ACE FIGHT: %.0fs, %s, staggers %d, clashes %d, evades %d, deaths to it %d" % [ace_time, "beaten" if ace_dead else "not beaten", ace_stats[0], ace_stats[1], ace_stats[2], main.deaths - ace_deaths0])
	print("   moves used: %s" % str(player.combat.move_counts))
	if ace_seen:
		var fk := ace_focus.keys()
		fk.sort_custom(func(a, b): return ace_focus[a] > ace_focus[b])
		print("   FOCUS DAMAGE BY SOURCE: ", fk.map(func(k): return "%s %.0f" % [k, ace_focus[k]]), "   sweeps %d, spam dodges %d" % [ace_sweeps, player.spam_dodges])
	var r: Dictionary = main.results
	print("BOT %s: %s in %.1fs (%.0fs in arenas)" % [bot, "finished" if main.finished else "timed out", ran, arena_time])
	print("   CRASHES BY CAUSE: ", player.crash_log)
	print("   ARENA SPEED avg %.0f km/h, peak %.0f km/h, %.0fs over %.0f km/h" % [spd_sum / maxf(spd_n, 1) * 3.6, spd_peak * 3.6, fast_t, player.tuning.boost_speed * 1.25 * 3.6])
	print("   FLOW crashes %d, within 1.5 s of a kill %d, exits slowed for a wall %d, kills %d" % [player.crashes, player.kill_crashes, player.exits_blocked, player.kills])
	print("   arenas %d/3  deaths %d  damage %.0f (%d hits)  perfect %d  kills %d  avg tempo %.0f  grade %s  ricochets %d  bowled %d" % [
		main.arenas_cleared, main.deaths, player.damage_taken, player.hits_taken, player.perfect_dodges, player.kills, r.get("avg_tempo", 0.0), r.get("grade", "-"), player.ricochets, player.combat.bowled])
	get_tree().quit()
