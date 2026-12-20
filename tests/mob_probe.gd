extends "res://tests/probe.gd"
## The new mobs (Dec 20): each one's rule, checked. Runs in the duel crater, ace removed.
##   godot --headless --fixed-fps 60 --path . res://scenes/duel_main.tscn -- --test=res://tests/mob_probe.gd

var here := Vector3(0, 90, 150)


func _reset(at := Vector3.ZERO) -> void:
	_release_all()
	for e in get_tree().get_nodes_in_group("enemy"):
		e.queue_free()
	for m in get_tree().get_nodes_in_group("missile"):
		m.queue_free()
	player.held_by = null
	player.place_at(Transform3D(Basis.IDENTITY, at if at != Vector3.ZERO else here))
	player.velocity = Vector3.ZERO
	player.ap = 100000.0
	player.hurt_t = 0.0
	player.stun_t = 0.0
	player.hits_taken = 0
	player.lock_target = null
	player.combat.break_combo()
	Game.witch_t = 0.0
	Game._witch_cd = 0.0
	Game.painted_t = 0.0
	await _frames(4)


func _add(e: Enemy, pos: Vector3, frozen := false) -> Enemy:
	e.frozen = frozen
	e.engage_range = 400.0
	e.leash = 400.0
	main.add_child(e)
	e.global_position = pos
	e.home = pos
	return e


func _hover() -> void:
	player.velocity = Vector3.ZERO


func _run() -> void:
	await _frames(10)
	var dm := main.get_node("DuelMission")
	dm.done = true
	if is_instance_valid(dm.ace):
		dm.ace.queue_free()
	await _frames(3)

	print("=== GYRE ===")
	await _reset()
	var g := _add(Gyre.new(), here + Vector3(0, 0, -10), true) as Gyre
	await _frames(2)
	var r1 := g.take_hit(60.0, Vector3(0, 0, -20), false)
	var hp1 := g.hp
	player.global_position = here + Vector3(0, 13, -4)
	await _frames(1)
	var r2 := g.take_hit(60.0, Vector3(0, -20, 0), false)
	check("gyre: the ring blocks a level hit; from above it lands", r1 == "clang" and hp1 == g.max_hp and r2 == "hit", "%s / %s (hp %.0f)" % [r1, r2, g.hp])
	g.hp = g.max_hp
	g.knock_t = 0.0
	g.take_damage(10.0, g.global_position + Vector3(25, 0, 0))
	var side_hp := g.hp
	g.take_damage(10.0, g.global_position + Vector3(5, 25, 0))
	check("gyre: the gun bounces off the ring from the side, gets in from above", side_hp == g.max_hp and g.hp < g.max_hp, "%.0f -> %.0f" % [side_hp, g.hp])
	# A real attack: from 14 m above, ✕.
	await _reset()
	g = _add(Gyre.new(), here + Vector3(0, -14, -8), true) as Gyre
	g.max_hp = 400.0
	g.hp = 400.0
	await _frames(2)
	player.lock_target = g
	await _tap("atk_strike")
	await _secs(0.8)
	check("gyre: a real ✕ from above (a dive) gets through", g.hp < 400.0 or not g.is_alive(), "hp %.0f" % g.hp)
	await _reset()
	g = _add(Gyre.new(), here + Vector3(0, 0, -10), true) as Gyre
	g.max_hp = 400.0
	g.hp = 400.0
	await _frames(2)
	player.lock_target = g
	await _tap("atk_strike")
	await _secs(0.8)
	check("gyre: a real ✕ from level clangs off", g.hp == 400.0, "hp %.0f" % g.hp)
	# Ring pulse: hits you level with it, misses you well above.
	await _reset()
	g = _add(Gyre.new(), here + Vector3(0, 0, -20)) as Gyre
	await _frames(2)
	g.wind = g.pulse_windup - 0.01
	await _secs(0.9)
	var hit_level := player.hits_taken
	await _reset()
	g = _add(Gyre.new(), here + Vector3(0, -16, -20)) as Gyre
	await _frames(2)
	g.wind = g.pulse_windup - 0.01
	for i in 54:
		_hover()
		await _frames(1)
	check("gyre: its ring pulse hits you level with it, not 16 m above", hit_level == 1 and player.hits_taken == 0, "level %d, above %d" % [hit_level, player.hits_taken])

	print("=== LANCER (redesign) ===")
	await _reset()
	var la := _add(Lancer.new(), here + Vector3(0, 0, -60), true) as Lancer
	await _frames(2)
	check("lancer: a big humanoid now, twice the HP", la.frame != null and la.max_hp == 360.0 and la.frame.scale.x > 1.4, "hp %.0f" % la.max_hp)

	print("=== GRAPPLER ===")
	await _reset()
	var gr := _add(Grappler.new(), here + Vector3(0, 0, -24)) as Grappler
	gr.state_t = 0.0
	var grabbed := false
	for i in 300:
		_hover()
		await _frames(1)
		if player.held_by == gr:
			grabbed = true
			break
	check("grappler: winds up, lunges and grabs you", grabbed and gr.state == Grappler.S.HOLD, "state %d" % gr.state)
	for i in gr.escape_presses:
		await _tap("atk_strike", 2)
	check("grappler: mashing ✕ breaks free and leaves it STUNNED", player.held_by == null and gr.state == Grappler.S.STUNNED and gr.breaks == 1, "state %d, presses %d" % [gr.state, gr.escape])
	await _reset()
	gr = _add(Grappler.new(), here + Vector3(0, 0, -24)) as Grappler
	gr.state_t = 0.0
	for i in 300:
		_hover()
		await _frames(1)
		if player.held_by == gr:
			break
	var ap0 := player.ap
	await _secs(gr.hold_time + 0.6)
	check("grappler: don't struggle and it slams you away (crush + throw)", gr.throws == 1 and player.held_by == null and ap0 - player.ap >= gr.throw_damage, "lost %.0f AP" % (ap0 - player.ap))
	await _reset()
	await _secs(1.0)
	gr = _add(Grappler.new(), here + Vector3(0, 0, -24)) as Grappler
	gr.state_t = 0.0
	var pd0 := player.perfect_dodges
	for i in 300:
		_hover()
		await _frames(1)
		if gr.state == Grappler.S.LUNGE:
			break
	Input.action_press("move_right", 1.0)
	await _tap("dodge")
	Input.action_release("move_right")
	await _secs(0.8)
	check("grappler: dodging the lunge is a perfect dodge, no grab", player.held_by == null and gr.grabs == 0 and player.perfect_dodges > pd0, "grabs %d, perfect %d" % [gr.grabs, player.perfect_dodges - pd0])

	print("=== MISSILES ===")
	await _reset()
	var fwd: Vector3 = -player.rig.cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	Missile.launch(main, here + fwd * 60.0, -fwd, 70.0)
	for i in 240:
		_hover()
		await _frames(1)
	check("missile: homes in on a sitting duck", player.hits_taken == 1, "hits %d" % player.hits_taken)
	await _reset()
	await _secs(1.0)
	var ms := Missile.launch(main, here + fwd * 60.0, -fwd, 70.0)
	for i in 240:
		_hover()
		await _frames(1)
		if not is_instance_valid(ms) or ms.global_position.distance_to(player.aim_center()) < Missile.SHAKE_RANGE * 0.6:
			break
	Input.action_press("move_right", 1.0)
	await _tap("dodge")
	Input.action_release("move_right")
	var shaken := is_instance_valid(ms) and ms.lost
	await _secs(1.5)
	check("missile: a quick boost as it closes shakes it", shaken and player.hits_taken == 0, "lost %s, hits %d" % [str(shaken), player.hits_taken])
	await _reset()
	ms = Missile.launch(main, here + fwd * 70.0, -fwd, 70.0)
	Input.action_press("gun")
	for i in 150:
		_hover()
		await _frames(1)
		if not is_instance_valid(ms):
			break
	Input.action_release("gun")
	await _secs(0.5)
	check("missile: the gun aims at it and shoots it down", not is_instance_valid(ms) and player.hits_taken == 0 and _had("MISSILE DOWN"), "hits %d" % player.hits_taken)
	await _reset()
	var wall := player.global_position + fwd * 30.0
	var st := StaticBody3D.new()
	st.collision_layer = Game.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(40, 40, 2)
	cs.shape = bx
	st.add_child(cs)
	main.add_child(st)
	st.global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), wall)
	await _frames(2)
	Missile.launch(main, here + fwd * 70.0, -fwd, 70.0)
	for i in 180:
		_hover()
		await _frames(1)
	check("missile: cover stops it", player.hits_taken == 0, "hits %d" % player.hits_taken)
	st.queue_free()

	print("=== BOMBARD ===")
	await _reset()
	var b := _add(Bombard.new(), here + fwd * 60.0, true) as Bombard
	await _frames(2)
	var res := b.take_hit(120.0, fwd * 80.0, true)
	await _frames(2)
	check("bombard: a sponge (900 HP, a hit barely moves it)", res == "hit" and b.max_hp >= 900.0 and b.velocity.length() < 15.0 and not b.launched(), "speed %.1f" % b.velocity.length())
	await _reset()
	b = _add(Bombard.new(), here + fwd * 95.0) as Bombard
	b.fire_cd = 0.0
	for i in 240:
		_hover()
		await _frames(1)
	check("bombard: locks on, then fires a missile salvo", b.fired >= b.salvo, "fired %d" % b.fired)

	print("=== SILO ===")
	await _reset()
	var si := Silo.new()
	si.facing = -fwd
	_add(si, here + fwd * 150.0)
	si.cool = 0.0
	for i in 240:
		_hover()
		await _frames(1)
	var far_fired := si.fired
	await _reset()
	si = Silo.new()
	si.facing = -fwd
	_add(si, here + fwd * 30.0)
	si.cool = 0.0
	for i in 240:
		_hover()
		await _frames(1)
	check("silo: fires at range, but can't inside its minimum range", far_fired >= si.salvo and si.fired == 0, "far %d, close %d" % [far_fired, si.fired])

	print("=== SPOTTER ===")
	await _reset()
	var sp := _add(Spotter.new(), here + fwd * 100.0 + Vector3.UP * 20.0) as Spotter
	var was_painted := false
	for i in 330:
		_hover()
		await _frames(1)
		was_painted = was_painted or Game.painted()
	check("spotter: paints you, then calls a strike that hits a sitting duck", was_painted and sp.strikes >= 1 and player.hits_taken >= 1, "strikes %d, hits %d" % [sp.strikes, player.hits_taken])
	await _reset()
	sp = _add(Spotter.new(), here + fwd * 25.0, false) as Spotter
	await _frames(2)
	sp.frozen = false
	var d0 := sp.global_position.distance_to(player.global_position)
	for i in 10:
		player.velocity = fwd * 45.0
		await _frames(1)
	var d1 := sp.global_position.distance_to(player.global_position)
	await _reset()
	sp = _add(Spotter.new(), here + fwd * 25.0, false) as Spotter
	await _frames(2)
	sp.broken = true
	for i in 10:
		player.velocity = fwd * 45.0
		await _frames(1)
	check("spotter: rush it and it blinks away; once BROKEN by the gun it can't", d1 > d0 + 25.0 and sp.blinks == 0, "%.0f -> %.0f m; broken blinks %d" % [d0, d1, sp.blinks])

	print("=== SPAWN MENU ===")
	await _reset()
	var ok := 0
	for type in ["gyre", "grappler", "bombard", "silo", "spotter", "lancer", "swarm", "brute", "shield", "turret"]:
		var e: Enemy = DevMenu.spawn(type)
		if e != null and e.is_alive():
			ok += 1
	await _secs(0.5)
	check("Esc → Spawn: every type drops into the level", ok == 10, "%d/10" % ok)
	await _reset()
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit()
