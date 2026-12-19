extends "res://tests/probe.gd"
## THE CUTTER level probe (trench.tscn):
##   godot --headless --fixed-fps 60 --path . res://scenes/cutter_main.tscn -- --test=res://tests/cutter_probe.gd

var cut: Cutter


## Clear of the level (the Cutter's own body doesn't count).
func _ray_clear(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, Game.LAYER_WORLD)
	if cut != null:
		var ex := []
		for sg in cut.segs:
			ex.append(sg.get_rid())
		for b2 in cut.booms:
			ex.append((b2["body"] as AnimatableBody3D).get_rid())
		q.exclude = ex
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
	# Break through (the mission does this after the drilling stop)
	cm._open_wall(0)
	c.break_through()
	await _secs(3.0)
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
	var ex := []
	for sg in c.segs:
		ex.append(sg.get_rid())
	for b in c.booms:
		ex.append((b["body"] as AnimatableBody3D).get_rid())
	q.exclude = ex
	var hits := []
	var s := w0 - 60.0
	while s <= c.fail_s():
		q.transform = Transform3D(Basis.IDENTITY, CanyonPath.world(s, Cutter.u_off(s), Cutter.RIDE_V))
		for h in space.intersect_shape(q, 4):
			if not (h["collider"] is CharacterBody3D):
				hits.append("%s@%.0f" % [h["collider"].name, s])
		s += 10.0
	check("its line to the storehouse is clear (through both bores)", hits.is_empty(), "%d overlaps %s" % [hits.size(), str(hits.slice(0, 6))])
	# It stops at the second wall and drills.
	var w1: float = walls[1]
	c.s_head = w1 - Cutter.HEAD_FRONT - 5.0
	await _secs(1.0)
	check("it stops at the second wall and drills", c.drilling and c.stage == 2 and c.speed == 0.0, "stage %d drilling %s" % [c.stage, str(c.drilling)])
	c.break_through()
	await _frames(5)
	Game.enemies_enabled = false
	_clear_enemies()
	# The cycle: all four valves down -> it stops, the mouth opens, the eye takes damage;
	# then it closes and fresh valves rise.
	for st in c.stacks:
		st["offset"] = 0.0
	c.t = 0.0
	c._stacks(0.0, null)
	for st in c.stacks:
		(st["part"] as CutterPart).take_hit(99999.0, Vector3.ZERO, false)
	await _secs(1.5)
	var eye_hp := c.eye.hp
	var r := c.eye.take_hit(200.0, Vector3.ZERO, false)
	check("valves down: it stops and opens its mouth; the eye takes the hit", c.mouth and c.speed < 15.0 and r == "hit" and c.eye.hp < eye_hp,
		"mouth %s, %.0f m/s, eye %s %.0f -> %.0f" % [str(c.mouth), c.speed, r, eye_hp, c.eye.hp])
	await _secs(Cutter.MOUTH_TIME)
	var alive := 0
	for st in c.stacks:
		if (st["part"] as CutterPart).is_alive():
			alive += 1
	check("then it closes, fresh valves rise, and it runs again", not c.mouth and alive == 4 and c.cycles == 1 and c.eye.take_hit(50.0, Vector3.ZERO, false) == "clang",
		"mouth %s, valves %d, cycles %d" % [str(c.mouth), alive, c.cycles])
	# Fight it at its speed.
	await _secs(2.0)
	var sp: CutterPart = c.stacks[1]["part"]
	var behind := sp.global_position + c.segs[1].global_basis.z * 25.0 + Vector3.UP * 6.0
	player.place_at(Transform3D(Basis.looking_at(-c.segs[1].global_basis.z, Vector3.UP), behind))
	player.velocity = c.carrier_velocity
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
	var rp: Transform3D = cm._respawn_point()
	check("respawn puts you behind its tail", CanyonPath.project(rp.origin).x < c.s_head - 250.0, "respawn s %.0f, head %.0f" % [CanyonPath.project(rp.origin).x, c.s_head])
	# The last run: if it reaches the storehouse, you lose.
	c.s_head = c.fail_s() - 30.0
	await _secs(2.0)
	check("if it reaches the storehouse, the mission fails", cm.failed and main.results.get("title", "") == "MISSION FAILED" and not main.results.get("cleared", true),
		"failed %s, results %s" % [str(cm.failed), str(main.results.get("title", ""))])
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit()
