extends Node
## Arena probe:  godot --headless --fixed-fps 60 --path . -- --test=res://tests/arena_probe.gd
## Add --bot=masher or --bot=dodger to only run a fighting bot through the 5 waves.

var player: FlightMech
var main: Node
var fails := 0
var events: Array = []
var bot := ""
var bot_rng := RandomNumberGenerator.new()


func _ready() -> void:
	main = get_tree().current_scene
	Game.style_event.connect(func(l, g): events.append([l, g]))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bot="):
			bot = a.substr(6)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _secs(t: float) -> void:
	await _frames(int(t * 60.0))


func check(name: String, ok: bool, detail: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + name + "  " + detail)
	if not ok:
		fails += 1


func _release_all() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "ascend", "descend", "dodge", "gun",
			"atk_strike", "ultimate", "lock"]:
		Input.action_release(a)


func _tap(action: String, frames := 2) -> void:
	Input.action_press(action)
	await _frames(frames)
	Input.action_release(action)
	await _frames(1)


func _had(label: String) -> bool:
	for e in events:
		if str(e[0]).begins_with(label):
			return true
	return false


func _clear() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		e.queue_free()
	for p in get_tree().get_nodes_in_group("enemy_shot"):
		p.queue_free()
	player.combat.break_combo()
	await _frames(2)


func _reset(pos := Vector3(0, 50, 60), yaw := 0.0) -> void:
	player.place_at(Transform3D(Basis(Vector3.UP, yaw), pos))
	player.ap = player.tuning.ap_max
	player.tempo = 0.0
	player.stun_t = 0.0
	player.hurt_t = 0.0
	player.lock_target = null
	player.hits_taken = 0
	Game.witch_t = 0.0
	Game._witch_cd = 0.0


func _add(e: Enemy, pos: Vector3, frozen := true) -> Enemy:
	e.frozen = frozen
	e.position = pos
	e.engage_range = 400.0
	e.leash = 400.0
	main.add_child(e)
	return e


func _run() -> void:
	# Stop the wave director while unit-testing.
	main.set("state", "test")
	await _frames(5)
	await _clear()
	if bot != "":
		await _bot_run()
		return
	var t := player.tuning

	print("=== SOFT LOCK ===")
	_reset()
	await _frames(3)
	var fwd := -player.global_basis.z
	var side := player.global_basis.x
	var ahead := _add(Wasp.new(), player.global_position + fwd * 30.0 + side * 2.0) as Wasp
	var behind := _add(Wasp.new(), player.global_position - fwd * 25.0) as Wasp
	await _frames(3)
	check("soft target = enemy where the camera points", player.soft_target == ahead, "")
	Input.action_press("move_back", 1.0)
	await _frames(3)
	check("pull the stick back: an enemy behind you is NOT targeted (on-screen only)", player.soft_target != behind, "")
	var hp_b := behind.hp
	await _tap("atk_strike")
	Input.action_release("move_back")
	await _secs(0.8)
	check("so attacking never spins you 180° onto it", behind.hp == hp_b, "hp %.0f -> %.0f" % [hp_b, behind.hp])
	await _clear()
	_reset()
	await _frames(3)
	fwd = -player.global_basis.z
	side = player.global_basis.x
	var left := _add(Wasp.new(), player.global_position + fwd * 30.0 - side * 25.0) as Wasp
	var right := _add(Wasp.new(), player.global_position + fwd * 30.0 + side * 25.0) as Wasp
	Input.action_press("move_left", 1.0)
	await _frames(3)
	var got_left := player.soft_target == left
	Input.action_release("move_left")
	Input.action_press("move_right", 1.0)
	await _frames(3)
	check("stick left/right picks the left/right enemy", got_left and player.soft_target == right, "")
	Input.action_release("move_right")
	await _clear()

	print("=== GETTING HIT ===")
	_reset()
	await _frames(3)
	Input.action_press("move_forward", 1.0)
	await _secs(1.5)
	var v0 := player.speed()
	player.take_damage(50.0, player.global_position + Vector3(0, 0, -5))
	await _frames(2)
	var stunned := player.stun_t > 0.0
	var v1 := player.speed()
	var ap1 := player.ap
	player.take_damage(50.0, player.global_position + Vector3(0, 0, -5))
	check("a hit staggers you and knocks the speed out", stunned and v1 < v0 * 0.4, "%.0f -> %.0f m/s" % [v0, v1])
	check("brief invulnerability after a hit (no stun-lock)", player.ap == ap1, "")
	_release_all()
	await _secs(1.0)

	print("=== PERFECT DODGE / WITCH TIME ===")
	events.clear()
	_reset()
	await _frames(3)
	var shot := Projectile.fire(main, player.global_position + Vector3(0, 0, -35), Vector3(0, 0, 60), 50.0, false, Color.RED, 1.4, 0.0, 3.0)
	await _secs(0.42)
	Input.action_press("move_right", 1.0)
	await _tap("dodge")
	Input.action_release("move_right")
	await _secs(0.4)
	check("dodge through an ordinary shot = PERFECT DODGE, but no witch time (Dec 19)", _had("PERFECT DODGE") and not _had("WITCH TIME") and Game.witch_t <= 0.0 and player.ap >= t.ap_max, "witch %.2fs left, AP %.0f" % [Game.witch_t, player.ap])
	await _secs(1.0)
	# A powerful shot (a brute's orb hits for 90): dodging it earns witch time.
	events.clear()
	_reset()
	await _frames(3)
	Projectile.fire(main, player.global_position + Vector3(0, 0, -35), Vector3(0, 0, 60), 90.0, false, Color.RED, 1.4, 0.0, 3.0)
	await _secs(0.42)
	Input.action_press("move_right", 1.0)
	await _tap("dodge")
	Input.action_release("move_right")
	await _secs(0.4)
	check("dodge through a POWERFUL shot = PERFECT DODGE + WITCH TIME", _had("WITCH TIME") and Game.witch_t > 0.0 and player.ap >= t.ap_max, "witch %.2fs left, AP %.0f" % [Game.witch_t, player.ap])
	var slow := Projectile.fire(main, player.global_position + Vector3(30, 20, 0), Vector3(0, 0, 60), 1.0, false, Color.RED, 1.0, 0.0, 3.0)
	var p0 := slow.global_position
	await _frames(10)
	var moved := slow.global_position.distance_to(p0) if is_instance_valid(slow) else 0.0
	check("witch time slows enemy shots", moved > 0.0 and moved < 60.0 / 6.0 * 0.5, "moved %.1f m in 10 frames (normal %.1f)" % [moved, 60.0 / 6.0])
	await _secs(3.0)
	await _clear()

	print("=== LANCER ===")
	events.clear()
	_reset(Vector3(0, 50, 60), 0.0)
	await _frames(3)
	var la := _add(Lancer.new(), player.global_position + Vector3(0, 0, -70), false) as Lancer
	la.state_t = 0.1
	var windup_seen := false
	var hit_by := false
	for i in 300:
		await get_tree().physics_frame
		if la.state == Lancer.State.WINDUP:
			windup_seen = true
		if player.hits_taken > 0:
			hit_by = true
			break
	check("lancer winds up (threat) then charges and hits a sitting duck", windup_seen and hit_by, "AP %.0f, speed after %.0f" % [player.ap, player.speed()])
	await _secs(1.0)
	# Now dodge it: wait for the aim lock, then dodge sideways.
	_reset(Vector3(0, 50, 60), 0.0)
	player.hits_taken = 0
	events.clear()
	await _frames(3)
	la.global_position = player.global_position + Vector3(0, 0, -70)
	la._set_state(Lancer.State.WINDUP, la.windup_time)
	la.aim_dir = Vector3(0, 0, 1)
	var dodged := false
	for i in 200:
		await get_tree().physics_frame
		if la.state == Lancer.State.CHARGE and not dodged and la.global_position.distance_to(player.global_position) < 30.0:
			dodged = true
			Input.action_press("move_right", 1.0)
			await _tap("dodge")
			Input.action_release("move_right")
		if la.state == Lancer.State.RECOVER:
			break
	check("dodging through a lancer charge = perfect dodge, no damage", player.hits_taken == 0 and _had("PERFECT DODGE"), "events %s" % str(events.map(func(e): return e[0])))
	# Punish during recovery
	for i in 300:
		if la.state == Lancer.State.RECOVER:
			break
		await get_tree().physics_frame
	_reset(la.global_position + Vector3(0, 0, 12), 0.0)
	player.lock_target = la
	var hp_l := la.hp
	events.clear()
	if la.state == Lancer.State.RECOVER:
		await _tap("atk_strike")
		await _secs(0.7)
	check("hitting a spent lancer = PUNISH", _had("PUNISH") and la.hp < hp_l, "hp %.0f -> %.0f" % [hp_l, la.hp])
	await _clear()

	print("=== SHIELD ===")
	events.clear()
	_reset()
	await _frames(3)
	fwd = -player.global_basis.z
	var sh := _add(ShieldBearer.new(), player.global_position + fwd * 12.0) as ShieldBearer
	sh.facing = -fwd
	await _frames(3)
	var hp_s := sh.hp
	await _tap("atk_strike")
	await _secs(0.6)
	check("hitting a shield from the front = BLOCKED", _had("BLOCKED") and sh.hp == hp_s, "")
	sh.facing = fwd
	events.clear()
	player.combat.break_combo()
	_reset(sh.global_position - fwd * 12.0)
	await _frames(3)
	await _tap("atk_strike")
	await _secs(0.6)
	check("hitting it from behind lands", sh.hp < hp_s, "hp %.0f -> %.0f" % [hp_s, sh.hp])
	await _clear()
	_reset()
	await _frames(3)
	fwd = -player.global_basis.z
	var sh2 := _add(ShieldBearer.new(), player.global_position + fwd * 8.0, false) as ShieldBearer
	sh2.facing = -fwd
	sh2.cool = 0.0
	var ap0 := player.ap
	for i in 180:
		await get_tree().physics_frame
		if player.ap < ap0:
			break
	check("hugging a shield gets you bashed or pulsed", player.ap < ap0, "AP %.0f -> %.0f" % [ap0, player.ap])
	await _clear()

	print("=== DRIFT ===")
	_reset()
	await _frames(3)
	Input.action_press("move_forward", 1.0)
	await _secs(1.5)
	var sp0 := player.speed()
	Input.action_press("dodge")
	await _secs(0.6)
	Input.action_release("dodge")
	await _frames(2)
	check("drifting in a straight line gives no free speed", player.speed() <= sp0 + 1.0, "%.0f -> %.0f m/s" % [sp0, player.speed()])
	_release_all()
	await _secs(1.0)

	print("=== WAVES ===")
	await _clear()
	_reset()
	main.set("state", "intro")
	main.set("state_t", 0.1)
	await _frames(10)
	var counts := {}
	for e in get_tree().get_nodes_in_group("enemy"):
		counts[e.kind_name] = counts.get(e.kind_name, 0) + 1
	check("wave 1 spawns", main.wave == 0 and counts.get("SWARM", 0) == 6, str(counts))
	for w in range(5):
		for e in get_tree().get_nodes_in_group("enemy"):
			e._explode()
		await _secs(3.2)
	var res: Dictionary = main.results
	check("clearing all 5 waves ends with a graded result", not res.is_empty() and res["cleared"], "grade %s, score %.0f" % [res.get("grade", "?"), res.get("score", 0.0)])
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit(fails)


# ---------------------------------------------------------------------------
# Fighting bots (difficulty gauge). masher: chases the soft target and mashes.
# dodger: same, plus dodges when an enemy close to it is winding up.
# ---------------------------------------------------------------------------
func _bot_run() -> void:
	bot_rng.seed = 5
	main.set("state", "intro")
	main.set("state_t", 0.5)
	var acts := ["atk_strike"]
	var ran := 0.0
	Input.action_press("move_forward", 1.0)
	while (main.results as Dictionary).is_empty() and ran < 400.0:
		await get_tree().physics_frame
		ran += 1.0 / 60.0
		var tgt := player.soft_target
		if tgt == null:
			tgt = player._nearest_enemy(player.global_position, 500.0)
		if tgt != null and is_instance_valid(tgt):
			var to: Vector3 = tgt.aim_center() - player.rig.cam.global_position
			player.rig.yaw = atan2(-to.x, -to.z)
			player.rig.pitch = atan2(to.y, Vector2(to.x, to.z).length())
			player.rig.idle_t = 0.0
			var d: float = tgt.aim_center().distance_to(player.global_position)
			Input.action_press("move_forward", 1.0 if d > 25.0 else 0.4)
			if d < 60.0 and bot_rng.randf() < 0.3:
				var a: String = acts[bot_rng.randi() % acts.size()]
				Input.action_press(a)
				await get_tree().physics_frame
				Input.action_release(a)
			if bot == "dodger" and player.dodge_cd <= 0.0:
				for e in get_tree().get_nodes_in_group("enemy"):
					if e.is_alive() and e.threat > 0.75 and e.global_position.distance_to(player.global_position) < (140.0 if e is Lancer else 45.0):
						Input.action_press("move_right" if bot_rng.randf() < 0.5 else "move_left", 1.0)
						await _tap("dodge")
						Input.action_release("move_right")
						Input.action_release("move_left")
						break
		if player.ult >= 100.0:
			await _tap("surge")
	_release_all()
	var r: Dictionary = main.results
	print("BOT %s: %s" % [bot, "cleared" if r.get("cleared", false) else "down on wave %s" % str(r.get("wave", "?"))])
	print("   time %.1fs  damage taken %.0f (%d hits)  perfect dodges %d  kills %d  avg tempo %.0f  grade %s  wave times %s" % [
		r.get("time", ran), r.get("damage", 0.0), r.get("hits", 0), r.get("perfect", 0), r.get("kills", 0), r.get("avg_tempo", 0.0), r.get("grade", "-"), str(r.get("wave_times", []))])
	get_tree().quit()
