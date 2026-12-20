extends "res://tests/probe.gd"
## THE CUTTER level probe (trench.tscn):
##   godot --headless --fixed-fps 60 --path . res://scenes/cutter_main.tscn -- --test=res://tests/cutter_probe.gd

var cut: Cutter


## Clear of the level (the Cutter's own body doesn't count).
func _ray_clear(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, Game.LAYER_WORLD)
	if cut != null:
		q.exclude = cut.body_rids()
	return player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _run() -> void:
	await _frames(10)
	var cm := main.get_node("CutterMission")
	var c: Cutter = cm.cutter
	cut = c
	var walls: Array = CanyonPath.DRILL_WALLS
	check("the trench profile is loaded: 9.9 km, two drill walls, a bored approach", CanyonPath.profile == "trench" and walls.size() == 2 and CanyonPath.TUNNEL.size() == 2,
		"profile %s, length %.0f" % [CanyonPath.profile, CanyonPath.LENGTH])
	var w0: float = walls[0]
	var thru_a := CanyonPath.world(w0 - 20.0, 0.0, 30.0)
	var thru_b := CanyonPath.world(w0 + CanyonPath.DRILL_T + 20.0, 0.0, 30.0)
	check("a drill wall blocks the trench until it's bored", not _ray_clear(thru_a, thru_b), "")
	check("the Cutter starts at the first wall, drilling, every weak point shut", c.drilling and c.stage == 0 and absf(c.s_head - (w0 - Cutter.HEAD_FRONT)) < 1.0 and not c.stacks[0]["part"].open(),
		"stage %d, head at %.0f (wall %.0f)" % [c.stage, c.s_head, w0])
	# Shut weak points aren't highlighted and soft lock won't pick them.
	var v0: CutterPart = c.stacks[0]["part"]
	var eye_pos := v0.global_position + c.segs[1].global_basis.z * 40.0 + Vector3.UP * 25.0
	player.place_at(Transform3D(Basis.looking_at(v0.global_position - eye_pos, Vector3.UP), eye_pos))
	player.velocity = Vector3.ZERO
	await _frames(3)
	player._update_soft_target()
	var core_m := v0._core.material_override as StandardMaterial3D
	check("a shut valve is dark and soft lock skips it", not (player.soft_target is CutterPart) and core_m.emission_energy_multiplier < 0.1,
		"soft %s, glow %.2f" % [str(player.soft_target), core_m.emission_energy_multiplier])
	# It's guarded while it drills: turrets, then the wave; it won't break through
	# while any defender lives, and breaks through once they're down.
	await _secs(2.0)
	var turrets := 0
	var mobs := 0
	for e in cm.defenders:
		if is_instance_valid(e):
			if e is Turret:
				turrets += 1
			else:
				mobs += 1
	check("while it drills, it's guarded: turrets and a wave", turrets >= 3 and mobs >= 5, "%d turrets, %d mobs" % [turrets, mobs])
	await _secs(Cutter.HEAD_FRONT * 0.0 + CutterMission.MIN_DRILL)
	check("…and it doesn't break through while they live", c.drilling and c.stage == 0, "drilling %s, stage %d" % [str(c.drilling), c.stage])
	for e in cm.defenders:
		if is_instance_valid(e):
			e.queue_free()
	await _secs(4.5)
	check("defenders down: it breaks through on its own", c.stage == 1, "stage %d" % c.stage)
	await _secs(2.0)
	check("it breaks through: the bore is open and it runs for the next wall", _ray_clear(thru_a, thru_b) and c.stage == 1 and c.speed > 20.0,
		"stage %d, %.0f m/s" % [c.stage, c.speed])
	# Its whole line, plugs out, is clear of the level.
	cm._open_wall(1)
	var space := player.get_world_3d().direct_space_state
	var sh := SphereShape3D.new()
	sh.radius = Cutter.R + 1.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = Game.LAYER_WORLD
	q.exclude = c.body_rids()
	var hits := []
	var s := w0 - 60.0
	while s <= c.fail_s():
		q.transform = Transform3D(Basis.IDENTITY, Cutter.spine(s))
		for h in space.intersect_shape(q, 4):
			if not (h["collider"] is CharacterBody3D):
				hits.append("%s@%.0f" % [h["collider"].name, s])
		s += 10.0
	check("its line to the storehouse is clear (through both bores)", hits.is_empty(), "%d overlaps %s" % [hits.size(), str(hits.slice(0, 6))])
	var swing := Vector2.ZERO
	var s2 := w0 + 300.0
	while s2 < c.fail_s():
		swing = Vector2(maxf(swing.x, absf(Cutter.u_off(s2))), maxf(swing.y, Cutter.v_off(s2)))
		s2 += 5.0
	check("it snakes: side to side and up and down between the walls", swing.x > 20.0 and swing.y > 30.0, "lateral %.0f m, vertical %.0f m" % [swing.x, swing.y])
	var jump := 0.0
	var jump_at := 0.0
	var s3 := 0.0
	var prev := Cutter.spine(0.0)
	while s3 < c.fail_s():
		s3 += 2.0
		var cur := Cutter.spine(s3)
		var off := cur.distance_to(prev) - 2.0
		if off > jump:
			jump = off
			jump_at = s3
		prev = cur
	check("its spine has no jumps (the basin edge used to teleport it sideways)", jump < 1.0, "worst %.2f m extra per 2 m at s %.0f" % [jump, jump_at])
	# It stops at the second wall and drills.
	var w1: float = walls[1]
	c.s_head = w1 - Cutter.HEAD_FRONT - 5.0
	await _secs(1.0)
	check("it stops at the second wall and drills", c.drilling and c.stage == 2 and c.speed == 0.0, "stage %d drilling %s" % [c.stage, str(c.drilling)])
	c.break_through()
	for e in cm.defenders:
		if is_instance_valid(e):
			e.queue_free()
	await _frames(5)
	Game.enemies_enabled = false
	_clear_enemies()
	# The cycle: all four valves down -> it stops, the mouth opens, the eye takes damage;
	# then it closes and fresh valves rise.
	for st in c.stacks:
		st["offset"] = 0.0
	c.t = 0.0
	c._stacks(0.0, null)
	var hits_to_kill := 0
	for st in c.stacks:
		var vp := st["part"] as CutterPart
		for i in 20:
			if not vp.is_alive() or vp.dying:
				break
			vp.take_hit(99999.0, Vector3.ZERO, false)
			hits_to_kill += 1
	check("no one hit kills a weak point (a valve takes ~5)", hits_to_kill >= 16, "%d hits for 4 valves" % hits_to_kill)
	await _secs(1.5)
	var eye_hp := c.eye.hp
	var r := c.eye.take_hit(200.0, Vector3.ZERO, false)
	check("valves down: it stops and opens its mouth; the eye takes the hit", c.mouth and c.speed < 15.0 and r == "hit" and c.eye.hp < eye_hp,
		"mouth %s, %.0f m/s, eye %s %.0f -> %.0f" % [str(c.mouth), c.speed, r, eye_hp, c.eye.hp])
	var eye_fwd: float = (c.segs[0].global_transform.affine_inverse() * c.eye.global_position).z
	var vi: Dictionary = c.bar_info()
	check("while the mouth is open the HUD says so, with time left and where the eye is", vi.has("vuln") and float(vi["vuln"]["frac"]) > 0.5 and c.beacon.visible and c.eye_light.light_energy > 2.0,
		"vuln %s, beacon %s" % [str(vi.get("vuln", {}).get("text", "")), str(c.beacon.visible)])
	check("the jaws peel open and the eye rides out in front of them", c.jaw_open > 0.9 and eye_fwd < -c.seg_len[0] * 0.5 - 6.0, "jaws %.2f, eye z %.1f" % [c.jaw_open, eye_fwd])
	# THE CHOMP: stay in its mouth when it shuts and it bites
	while c.mouth and c.mouth_t > Cutter.CHOMP_WARN - 0.1:
		await get_tree().physics_frame
	var warned := c.chomp_warned
	player.ap = player.tuning.ap_max   # (earlier tests may have worn it down)
	var ap_c := player.ap
	while c.mouth:
		var in_mouth: Vector3 = c.segs[0].global_transform * Vector3(0, 0, -34.0)
		player.place_at(Transform3D(Basis.IDENTITY, in_mouth))
		player.velocity = Vector3.ZERO
		player.iframes = 0.0
		player.hurt_t = 0.0
		await get_tree().physics_frame
	await _frames(3)
	check("it warns, then CHOMPS whoever is still in its mouth (about a third of your AP)", warned and ap_c - player.ap > 250.0, "warned %s, AP %.0f -> %.0f" % [str(warned), ap_c, player.ap])
	player.ap = player.tuning.ap_max
	await _secs(1.0)
	var alive := 0
	for st in c.stacks:
		if (st["part"] as CutterPart).is_alive():
			alive += 1
	var jalive := 0
	for b in c.booms:
		if (b["joint"] as CutterPart).is_alive():
			jalive += 1
	check("then it closes, the next set (the shoulders) is up, and it runs again", not c.mouth and c.wp_set == "shoulders" and jalive == 2 and c.cycles == 1 and c.eye.take_hit(50.0, Vector3.ZERO, false) == "clang",
		"mouth %s, set %s, shoulders %d, cycles %d" % [str(c.mouth), c.wp_set, jalive, c.cycles])
	check("the eye took at most a third this opening", c.eye.hp >= c.eye.max_hp * (1.0 - Cutter.EYE_PER_OPEN) - 1.0, "eye %.0f/%.0f" % [c.eye.hp, c.eye.max_hp])
	# THE SLAM: a long tell, then a third of your AP if you sit on its back; the shoulder opens after.
	var bm: Dictionary = c.booms[0]
	c.big_cd = 999.0   # (the attacks are forced one at a time below)
	c.big_name = ""
	player.place_at(Transform3D(Basis.IDENTITY, c.segs[2].global_position + Vector3.UP * 60.0))
	c.big_side = 0
	c._start_slam(player)
	await _frames(3)
	var raised := String(bm["state"]) == "raise" or String(c.booms[1]["state"]) == "raise"
	if String(c.booms[1]["state"]) == "raise":
		bm = c.booms[1]
	var ap0 := player.ap
	var tell := 0.0
	while String(bm["state"]) == "raise" and tell < 5.0:
		# sit exactly where the wheel will land
		var land: Vector3 = c.segs[2].global_transform * c._arm_wheel_local(bm, c._pose_down(bm))
		player.place_at(Transform3D(Basis.IDENTITY, land))
		player.velocity = c.carrier_velocity
		player.hurt_t = 0.0
		player.iframes = 0.0
		await get_tree().physics_frame
		tell += 1.0 / 60.0
	for i in 40:
		var wp: Vector3 = (bm["wheel"] as Node3D).global_position
		player.place_at(Transform3D(Basis.IDENTITY, wp))
		player.iframes = 0.0
		await get_tree().physics_frame
		if player.ap < ap0:
			break
	check("the arm rears up with a long tell, then the slam takes about a third of your AP", raised and tell > 1.5 and ap0 - player.ap > 250.0,
		"raised %s, tell %.1f s, AP %.0f -> %.0f" % [str(raised), tell, ap0, player.ap])
	await _secs(0.6)
	check("after the slam it lies there and its shoulder is OPEN", String(bm["state"]) == "down" and (bm["joint"] as CutterPart).open(), "state %s" % bm["state"])
	player.ap = player.tuning.ap_max
	# ...and you can actually hit it: attack from wherever you are after dodging
	# the slam (above its back, beside it, behind it).
	var jt: CutterPart = bm["joint"]
	var jhp0 := jt.hp
	var tried := []
	for off in [Vector3(0, 30, 20), Vector3(float(bm["side"]) * 35.0, 8, 0), Vector3(float(bm["side"]) * 26.0, 6, 32)]:
		if not jt.open():
			break
		var from_pt: Vector3 = c.segs[2].global_transform * off
		player.place_at(Transform3D(Basis.looking_at(jt.global_position - from_pt, Vector3.UP), from_pt))
		player.velocity = c.carrier_velocity
		player.lock_target = jt
		var h0 := jt.hp
		await _tap("atk_strike")
		for i in 50:
			await get_tree().physics_frame
			if jt.hp < h0:
				break
		tried.append("%.0f" % (h0 - jt.hp))
		await _secs(0.3)
	check("the open shoulder can be hit (attacks from above, the side, behind)", jt.hp < jhp0 and not ("0" in tried), "damage per try %s" % str(tried))
	await _secs(5.0)
	# THE BURST: the stacks build (no damage yet), then erupt above the deck.
	c.big_cd = 999.0
	var vs: CutterPart = c.stacks[0]["part"]
	vs.revive()
	c.big_name = "burst"
	c.big_t = 0.0
	c.big_hit = false
	c.stacks[0]["offset"] = -c.t   # (not venting: its own small flame would muddy the test)
	var ap_b := player.ap
	var ap_tell := ap_b
	var hurt_in_tell := false
	while c.big_name == "burst":
		player.place_at(Transform3D(Basis.IDENTITY, vs.global_position + Vector3.UP * 30.0))
		player.velocity = c.carrier_velocity
		player.iframes = 0.0
		player.hurt_t = 0.0
		await get_tree().physics_frame
		if c.big_t < Cutter.BURST_TELL - 0.05:
			ap_tell = player.ap
			if ap_b - player.ap > 200.0:
				hurt_in_tell = true
	check("BURST: a long tell, then fire above the deck for about a third of your AP", not hurt_in_tell and ap_tell - player.ap > 250.0, "big hit during tell %s, AP %.0f -> %.0f (tell end) -> %.0f" % [str(hurt_in_tell), ap_b, ap_tell, player.ap])
	player.ap = player.tuning.ap_max
	await _secs(0.5)
	# THE BLAST: the siphon paints you, locks, fires down the line. Stay: hit. Step off: miss.
	for dodge_it in [false, true]:
		c.big_name = "blast"
		c.big_t = 0.0
		c.big_hit = false
		c.blast_dir = Vector3.UP
		var ap_l := player.ap
		var spot: Vector3 = c.segs[3].global_transform * Vector3(0, -10.0, 90.0)
		while c.big_name == "blast":
			var sp_now := spot
			if dodge_it and c.big_t > Cutter.BLAST_TELL - Cutter.BLAST_LOCK + 0.1:
				sp_now += c.segs[3].global_basis.x * 25.0
			player.place_at(Transform3D(Basis.IDENTITY, sp_now))
			player.velocity = c.carrier_velocity
			player.iframes = 0.0
			player.hurt_t = 0.0
			await get_tree().physics_frame
			spot += c.carrier_velocity / 60.0
		if dodge_it:
			check("BLAST: step off the locked line and it misses", is_equal_approx(player.ap, ap_l), "AP %.0f -> %.0f" % [ap_l, player.ap])
		else:
			check("BLAST: stay on the line and it hits hard", ap_l - player.ap > 250.0, "AP %.0f -> %.0f" % [ap_l, player.ap])
		player.ap = player.tuning.ap_max
		await _secs(0.3)
	# Fight it at its speed.
	await _secs(2.0)
	var sp: CutterPart = c.stacks[1]["part"]
	sp.revive()
	c.big_cd = 999.0   # (no slam mid-test)
	c.stacks[1]["offset"] = -c.t   # not venting for a while
	c._stacks(0.0, null)
	var behind := sp.global_position + c.segs[1].global_basis.z * 25.0 + Vector3.UP * 6.0
	player.place_at(Transform3D(Basis.looking_at(-c.segs[1].global_basis.z, Vector3.UP), behind))
	player.velocity = c.carrier_velocity
	await _frames(2)
	player._update_soft_target()
	var sm := sp._core.material_override as StandardMaterial3D
	check("an open valve is lit and soft lock takes a weak point", player.soft_target is CutterPart and sm.emission_energy_multiplier > 1.0,
		"soft %s, glow %.2f" % [str(player.soft_target), sm.emission_energy_multiplier])
	player.lock_target = sp
	var hpa := sp.hp
	Input.action_press("move_forward", 1.0)
	await _tap("atk_strike")
	for i in 90:
		await get_tree().physics_frame
		if sp.hp < hpa:
			break
	Input.action_release("move_forward")
	check("at chase speed, a dash from 25 m back reaches a valve", sp.hp < hpa, "valve %.0f -> %.0f (it's doing %.0f m/s)" % [hpa, sp.hp, c.carrier_velocity.length()])
	# Brushing the hull at its speed: you slide along it, no crash, no launch.
	var hb := c.segs[2].global_transform
	player.place_at(Transform3D(hb.basis, hb * Vector3(Cutter.R + 3.0, 0, 0)))
	player.velocity = c.carrier_velocity - hb.basis.x * 15.0
	player.stun_t = 0.0
	var crash0: int = player.crashes
	var worst := 0.0
	for i in 30:
		await get_tree().physics_frame
		worst = maxf(worst, (player.velocity - c.carrier_velocity).length())
	check("brushing its hull at its speed: no crash, no launch", player.crashes == crash0 and worst < 30.0, "crashes +%d, worst speed relative to it %.0f m/s" % [player.crashes - crash0, worst])
	# A hard lock on a valve that shuts lets go of it.
	var lv: CutterPart = c.stacks[1]["part"]
	lv.revive()
	player.lock_target = lv
	c.drilling = true
	await _frames(3)
	var released := player.lock_target != lv
	c.drilling = false
	check("a hard lock on a weak point that shuts lets go", released, str(player.lock_target))
	# The gun works on weak points: real damage while open, nothing while shut.
	var gp: CutterPart = c.stacks[2]["part"]
	gp.revive()
	c.stacks[2]["offset"] = -c.t
	c._stacks(0.0, null)
	await _frames(2)
	var g0 := gp.hp
	for i in 60:
		gp.take_damage(player.tuning.gun_damage, gp.global_position)
	var g1 := gp.hp
	for i in 400:
		gp.take_damage(player.tuning.gun_damage, gp.global_position)
	await _frames(2)
	check("gunfire damages an open weak point, and can finish it", g1 < g0 - 0.2 * gp.max_hp and not gp.is_alive(), "valve %.0f -> %.0f after 60 rounds, alive %s after more" % [g0, g1, str(gp.is_alive())])
	# real rounds, chasing it at its speed, locked on
	var fp: CutterPart = c.stacks[0]["part"]
	fp.revive()
	c.stacks[0]["offset"] = -c.t
	c._stacks(0.0, null)
	var f0 := fp.hp
	var fpos := fp.global_position + c.segs[1].global_basis.x * 40.0 + c.segs[1].global_basis.z * 15.0 + Vector3.UP * 10.0
	player.place_at(Transform3D(Basis.looking_at(fp.global_position - fpos, Vector3.UP), fpos))
	player.velocity = c.carrier_velocity
	player.lock_target = fp
	Input.action_press("gun")
	var fired := 0
	for i in 90:
		player.velocity = c.carrier_velocity
		await get_tree().physics_frame
	Input.action_release("gun")
	print("    gun test: player-valve dist %.0f, rel speed %.1f" % [player.aim_center().distance_to(fp.aim_center()), (player.velocity - c.carrier_velocity).length()])
	await _frames(10)
	check("firing at a weak point while chasing it at its speed lands rounds", fp.hp < f0 - 0.25 * fp.max_hp, "valve %.0f -> %.0f in 1.5 s of fire" % [f0, fp.hp])
	var shut: CutterPart = c.stacks[3]["part"]
	c.drilling = true
	var s0 := shut.hp
	for i in 60:
		shut.take_damage(player.tuning.gun_damage, shut.global_position)
	c.drilling = false
	check("…and nothing to a shut one", is_equal_approx(shut.hp, s0), "%.0f -> %.0f" % [s0, shut.hp])
	# The last run is lined: turrets and mobs wake up ahead of you.
	var gs: float = CanyonPath.DRILL_WALLS[-1] + CanyonPath.DRILL_T + 600.0
	var gf := CanyonPath.frame(gs)
	player.place_at(Transform3D(Basis.looking_at(CanyonPath.fwd(gf[1]), Vector3.UP), CanyonPath.world(gs, 0.0, 60.0)))
	await _frames(40)
	var g_t := 0
	var g_m := 0
	var g_far := 0
	for e in get_tree().get_nodes_in_group("enemy"):
		if int(e.get_meta("arena", -1)) == 91:
			var es := CanyonPath.project(e.global_position).x
			if es > cm.gauntlet_reach + 60.0:
				g_far += 1
			if e is Turret:
				g_t += 1
			else:
				g_m += 1
	check("the last run is lined: turrets and mobs wake ahead of you, not all at once", cm.gauntlet_on and g_t >= 1 and g_m >= 1 and g_m <= CutterMission.GAUNTLET_MAX_MOBS and g_far == 0 and cm._gauntlet_left.size() > 5,
		"gauntlet %s, %d turrets, %d mobs awake, %d still asleep further on, %d past the wake line" % [str(cm.gauntlet_on), g_t, g_m, cm._gauntlet_left.size(), g_far])
	var rp: Transform3D = cm._respawn_point()
	check("respawn puts you behind its tail", CanyonPath.project(rp.origin).x < c.s_head - 250.0, "respawn s %.0f, head %.0f" % [CanyonPath.project(rp.origin).x, c.s_head])
	# The last run: if it reaches the storehouse, you lose.
	c.s_head = c.fail_s() - 30.0
	await _secs(2.0)
	check("if it reaches the storehouse, the mission fails", cm.failed and main.results.get("title", "") == "MISSION FAILED" and not main.results.get("cleared", true),
		"failed %s, results %s" % [str(cm.failed), str(main.results.get("title", ""))])
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit()
