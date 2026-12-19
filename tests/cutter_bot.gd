extends "res://tests/probe.gd"
## Can it be beaten? A bot chases THE CUTTER: aims at the nearest OPEN weak point
## (else holds station above its back), attacks when close, dodges telegraphs.
##   godot --headless --fixed-fps 60 --path . res://scenes/cutter_main.tscn -- --test=res://tests/cutter_bot.gd [--bot=dodger|masher]

func _run() -> void:
	var bot := "dodger"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bot="):
			bot = a.substr(6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	await _frames(10)
	var c: Cutter = main.get_node("CutterMission").cutter
	var log := []
	var t := 0.0
	var dodge_cd := 0.0
	var alive_prev := 8
	while t < 480.0 and not c.dead and not main.get_node("CutterMission").failed:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		dodge_cd -= 1.0 / 60.0
		# target: nearest open weak point
		var tgt: Enemy = null
		var bd := INF
		var pool: Array = c.parts.duplicate()
		if c.drilling:
			pool = get_tree().get_nodes_in_group("enemy").filter(func(e): return not e.has_meta("carrier"))
		for p in pool:
			if is_instance_valid(p) and p.is_alive() and (not (p is CutterPart) or p.open()):
				var d: float = p.global_position.distance_to(player.global_position)
				if d < bd:
					bd = d
					tgt = p
		var aim_pt: Vector3
		if tgt != null:
			aim_pt = tgt.aim_center()
			# the siphon: come at it from below
			if tgt is CutterPart and tgt.part_kind == "siphon" and bd > 25.0:
				aim_pt += Vector3(0, -6, 0)
		else:
			# hold station where the next weak point will open
			var fwd := -c.segs[0].global_basis.z
			if c.mouth:
				aim_pt = c.segs[0].global_position + fwd * 45.0 + Vector3.UP * 2.0     # in front of the mouth
			elif c.drilling:
				aim_pt = c.segs[2].global_position + Vector3.UP * 50.0 - fwd * 60.0
			elif c.wp_set == "shoulders":
				# bait the slam next to a live shoulder
				aim_pt = c.segs[2].global_position + Vector3.UP * 35.0
				for b in c.booms:
					if (b["joint"] as CutterPart).is_alive():
						aim_pt = (b["joint"] as Node3D).global_position + Vector3.UP * 22.0 + c.segs[2].global_basis.x * float(b["side"]) * 10.0
						break
			else:
				aim_pt = c.segs[2].global_position + Vector3.UP * 40.0 - fwd * 30.0
			bd = aim_pt.distance_to(player.global_position)
		# don't fly through it: if the point is on the far side of the hull, go round
		var head := c.segs[0].global_transform
		var rel_p := head.affine_inverse() * player.global_position
		var rel_a := head.affine_inverse() * aim_pt
		if rel_p.z > -8.0 and rel_a.z < -15.0:
			aim_pt = head * Vector3(40.0 if rel_p.x >= 0.0 else -40.0, 5.0, -10.0)
		# the drill walls: go through the bore, not at the rock
		var ps := CanyonPath.project(player.global_position)
		var as_ := CanyonPath.project(aim_pt)
		for w in CanyonPath.DRILL_WALLS:
			if ps.x < float(w) + CanyonPath.DRILL_T and as_.x > float(w) and ps.x > float(w) - 250.0:
				aim_pt = CanyonPath.world(float(w) + CanyonPath.DRILL_T + 30.0, 0.0, Cutter.RIDE_V)
		var to := aim_pt - player.rig.cam.global_position
		player.rig.yaw = atan2(-to.x, -to.z)
		player.rig.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		player.rig.idle_t = 0.0
		player.lock_target = tgt
		Input.action_press("move_forward", 1.0 if bd > 20.0 else 0.6)
		if tgt != null and bd < 70.0:
			if bot == "masher" or rng.randf() < 0.35:
				Input.action_press("atk_strike")
				await get_tree().physics_frame
				t += 1.0 / 60.0
				Input.action_release("atk_strike")
		# dodge on visible telegraphs (perfect-reaction bot)
		if bot == "dodger" and dodge_cd <= 0.0 and player.dodge_cd <= 0.0:
			var danger := false
			for st in c.stacks:
				if st["warn"] and (st["part"] as Node3D).global_position.distance_to(player.global_position) < 30.0:
					danger = true
			if c.jet_on > 0.0 or c.jet_t < 0.4:
				var rel := player.global_position - c.segs[3].global_position
				if rel.dot(c.segs[3].global_basis.z) > 0.0 and rel.length() < 90.0:
					danger = true
			for b in c.booms:
				# the slam: dodge as it whips over (the tell is 1.9 s long)
				# (react to the wheel coming at you, the way you would)
				if b["state"] == "slam" and player.global_position.distance_to((b["wheel"] as Node3D).global_position) < 34.0:
					danger = true
			# the other big attacks: dodge as the tell runs out, if you're where it lands
			if c.big_name == "burst" and c.big_t > Cutter.BURST_TELL - 0.2 and c.big_t < Cutter.BURST_TELL + 0.2:
				for st in c.stacks:
					var rel: Vector3 = player.aim_center() - (st["part"] as Node3D).global_position
					if (st["part"] as CutterPart).is_alive() and rel.y > -6.0 and Vector2(rel.x, rel.z).length() < Cutter.BURST_R + 4.0:
						danger = true
			if c.big_name == "blast" and c.big_t > Cutter.BLAST_TELL - 0.2 and c.big_t < Cutter.BLAST_TELL + 0.2:
				var rel2: Vector3 = player.aim_center() - c._nozzle()
				var al := rel2.dot(c.blast_dir)
				if al > 0.0 and (rel2 - c.blast_dir * al).length() < 10.0:
					danger = true
			if c.mouth and c.mouth_t < 0.25:
				var relm := c.segs[0].global_transform.affine_inverse() * player.aim_center()
				if relm.z < -10.0 and relm.z > -56.0 and Vector2(relm.x, relm.y).length() < Cutter.R + 9.0:
					danger = true
			for e in get_tree().get_nodes_in_group("enemy"):
				if e.is_alive() and e.get("threat") > 0.75 and (e as Node3D).global_position.distance_to(player.global_position) < 80.0:
					danger = true
			if danger:
				Input.action_press("move_up", 1.0)
				await _tap("dodge")
				Input.action_release("move_up")
				dodge_cd = 1.0
		if int(t * 60.0) % 1200 == 0:
			print("  t %.0f  cutter s %.0f v %.0f stage %d | bot s %.0f u %.0f v %.0f, speed %.0f, target %s" % [t, c.s_head, c.speed, c.stage,
				CanyonPath.project(player.global_position).x, CanyonPath.project(player.global_position).y, player.global_position.y, player.speed(), tgt.kind_name if tgt else "-"])
		var alive_now := 0
		for p in c.parts:
			if is_instance_valid(p) and p.is_alive():
				alive_now += 1
		if alive_now < alive_prev:
			log.append("%.0fs: part down (%d left, stage %d)" % [t, alive_now, c.stage])
			alive_prev = alive_now
	_release_all()
	print("   eye %.0f/%.0f, mouth cycles %d, stage %d" % [c.eye.hp, c.eye.max_hp, c.cycles, c.stage])
	print("CUTTER BOT %s: %s in %.0fs, deaths %d, damage %.0f (%d hits), parts left %d" % [bot, "BEAT IT" if c.dead else ("FAILED (it reached the storehouse)" if main.get_node("CutterMission").failed else "did not finish"), t, main.deaths, player.damage_taken, player.hits_taken, alive_prev])
	print("   ", log)
	print("   hazards that hit: ", c.stats, "   crashes ", player.crash_log)
	print("=== DONE: 0 failures ===")
	get_tree().quit()
