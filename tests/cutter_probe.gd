extends "res://tests/probe.gd"
## THE CUTTER probe:
##   godot --headless --fixed-fps 60 --path . res://scenes/cutter_main.tscn -- --test=res://tests/cutter_probe.gd

func _run() -> void:
	await _frames(10)
	var cm := main.get_node("CutterMission")
	var c: Cutter = cm.cutter
	check("the Cutter is in the canyon, built", c != null and c.segs.size() == 5 and c.parts.size() == 8,
		"segments %d, weak points %d" % [c.segs.size(), c.parts.size()])
	var s0 := c.s_head
	await _secs(3.0)
	check("it runs down the canyon at chase speed", c.s_head - s0 > 120.0 and absf(c.carrier_velocity.length() - Cutter.SPEED) < 8.0,
		"%.0f m in 3 s, %.0f m/s" % [c.s_head - s0, c.carrier_velocity.length()])
	# 1) Its line is clear: nothing solid in the level overlaps its body, end to end.
	var space := player.get_world_3d().direct_space_state
	var sh := SphereShape3D.new()
	sh.radius = Cutter.R + 1.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = Game.LAYER_WORLD
	var ex := []
	for sg in c.segs:
		ex.append(sg.get_rid())
	for b in c.booms:
		ex.append((b["body"] as AnimatableBody3D).get_rid())
	q.exclude = ex
	var hits := []
	var s := 400.0
	while s <= Cutter.FINAL_S:
		q.transform = Transform3D(Basis.IDENTITY, CanyonPath.world(s, Cutter.u_off(s), Cutter.RIDE_V))
		var r := space.intersect_shape(q, 4)
		for h in r:
			var col: Node = h["collider"]
			if not (col is CharacterBody3D):
				hits.append("%s@%.0f" % [col.name, s])
		s += 8.0
	check("its line is clear end to end (it never clips rock)", hits.is_empty(), "%d overlaps %s" % [hits.size(), str(hits.slice(0, 6))])
	Game.enemies_enabled = false
	_clear_enemies()
	# 2) Weak points open only on their own terms.
	var stack: Dictionary = c.stacks[0]
	var sp: CutterPart = stack["part"]
	c.t = -float(stack["offset"]) + float(stack["period"]) - 0.5   # mid-vent
	c._stacks(0.0, null)
	var r1 := sp.take_hit(50.0, Vector3.ZERO, false)
	c.t = -float(stack["offset"]) + 1.0                           # between vents
	c._stacks(0.0, null)
	var hp0 := sp.hp
	var r2 := sp.take_hit(50.0, Vector3.ZERO, false)
	check("a valve clangs while its stack vents, takes the hit between vents", r1 == "clang" and r2 == "hit" and sp.hp < hp0, "%s / %s" % [r1, r2])
	var jt: CutterPart = c.booms[0]["joint"]
	c.booms[0]["out"] = 0.0
	var r3 := jt.take_hit(50.0, Vector3.ZERO, false)
	c.booms[0]["out"] = 1.0
	var r4 := jt.take_hit(50.0, Vector3.ZERO, false)
	check("a shoulder is shut while the arm is folded, open when it's out", r3 == "clang" and r4 == "hit", "%s / %s" % [r3, r4])
	c.booms[0]["out"] = 0.0
	c.phase = "C"
	player.place_at(Transform3D(Basis.IDENTITY, c.siphon.global_position + Vector3.UP * 40.0))
	await _frames(1)
	var r5 := c.siphon.take_hit(50.0, Vector3.ZERO, false)
	player.place_at(Transform3D(Basis.IDENTITY, c.siphon.global_position + Vector3(0, -5.0, 10.0)))
	await _frames(1)
	var r6 := c.siphon.take_hit(50.0, Vector3.ZERO, false)
	check("the siphon only from below", r5 == "clang" and r6 == "hit", "above %s / below %s" % [r5, r6])
	check("the eye is shut before the last stand", c.eye.take_hit(50.0, Vector3.ZERO, false) == "clang", "")
	# 3) You can fight it at its speed: chase a valve, attack, and you stay with it.
	for st in c.stacks:
		st["offset"] = 0.0
	c.t = 0.0
	sp = c.stacks[1]["part"]
	var behind := sp.global_position - c.segs[1].global_basis.z * -25.0 + Vector3.UP * 6.0
	player.place_at(Transform3D(Basis.looking_at(-c.segs[1].global_basis.z, Vector3.UP), behind))
	player.velocity = c.carrier_velocity
	player.lock_target = sp
	var hpa := sp.hp
	Input.action_press("move_forward", 1.0)
	await _tap("atk_strike")
	for i in 90:
		await get_tree().physics_frame
		if i % 10 == 0 and OS.get_environment("CUT_LOG") != "":
			print("   f%d gap %.1f dash_t %.2f target %s speed %.0f crash_log %s" % [i, player.global_position.distance_to(sp.global_position), player.combat.dash_t, str(player.combat.target), player.speed(), str(player.crash_log)])
		if sp.hp < hpa:
			break
	var gap0 := player.global_position.distance_to(sp.global_position)
	for i in 20:
		await _tap("atk_strike")
		await _frames(3)
	Input.action_release("move_forward")
	var gap1 := player.global_position.distance_to(sp.global_position)
	check("at chase speed, a dash reaches a valve and mashing stays on it", sp.hp < hpa and gap1 < 25.0,
		"valve %.0f -> %.0f, gap %.0f m then %.0f m (it's doing %.0f m/s)" % [hpa, sp.hp, gap0, gap1, c.carrier_velocity.length()])
	# 4) The last stand: everything else down, the eye opens, the eye dies, it's over.
	for p in c.parts:
		if p != c.eye and p.is_alive():
			p.hp = 1.0
			p.dying = true
			c.on_part_destroyed(p)
	c.s_head = Cutter.FINAL_S - 0.5
	await _frames(5)
	c.eye_cycle = 6.2
	await _frames(2)
	check("in the last basin it stops and the eye opens between spins", c.phase == "D" and c.eye_open and c.s_head >= Cutter.FINAL_S - 0.01 and c.carrier_velocity.length() < 1.0, "phase %s, open %s, moving %.1f m/s" % [c.phase, str(c.eye_open), c.carrier_velocity.length()])
	c.eye.take_hit(9999.0, Vector3.ZERO, false)
	await _secs(4.5)
	check("killing the eye brings it down and ends the run", c.dead and main.results.get("title", "") == "CUTTER DOWN", "results %s" % str(main.results.get("title", "")))
	var rp: Transform3D = cm._respawn_point()
	check("respawn puts you behind its tail", CanyonPath.project(rp.origin).x < c.s_head - 200.0, "respawn at s %.0f, head at %.0f" % [CanyonPath.project(rp.origin).x, c.s_head])
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit()
