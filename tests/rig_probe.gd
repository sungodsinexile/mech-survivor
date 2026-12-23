extends "res://tests/probe_base.gd"
## Both machines on a real course, driven by the bot at racing speed.
##   godot --headless --path . -- --test=res://tests/rig_probe.gd

const Bot := preload("res://tests/bot_driver.gd")


func _drive(with_moves: bool) -> Dictionary:
	seed(1)
	var c := race.course
	player.bot = Bot.new(c)
	await _place(c.start_s + 40.0, 60.0)
	var rig := player.model
	var worst := {"foot_miss": 0.0, "pilot_foot_miss": 0.0, "pilot_hand_miss": 0.0, "shock_min": 9.0, "shock_max": 0.0, "strut_max": 0.0}
	var out := {"worst": worst, "float": 0.0, "peak": 0.0, "poses": {}, "hits": 0, "air": 0, "jump": 0.0}
	var on_hit := func(_m: String, _s: String, _p: Vector3) -> void: out["hits"] += 1
	rig.moves.struck.connect(on_hit)
	var order := ["shove", "kick", "spin"]
	var prev := {}
	for i in 60 * 18:
		if with_moves and i % 50 == 0:
			rig.do_move(order[(i / 50) % 3], null, "R" if (i / 150) % 2 == 0 else "L")
		await _frames(1)
		out["poses"][rig.cur] = true
		out["peak"] = maxf(out["peak"], player.speed())
		out["air"] += 0 if player.grounded else 1
		for k: String in worst:
			worst[k] = minf(worst[k], rig.debug[k]) if k == "shock_min" else maxf(worst[k], rig.debug[k])
		# Gap between each planted skate and the actual road under it.
		if player.grounded:
			for s in RacerModel.SIDES:
				if rig.targets.planted[s] > 0.99:
					var p: Vector3 = (rig._part["skate_" + s] as Node3D).global_position
					var up := rig.global_basis.y
					var q := PhysicsRayQueryParameters3D.create(p + up, p - up * 2.5, Game.LAYER_WORLD)
					var hit := rig.get_world_3d().direct_space_state.intersect_ray(q)
					if not hit.is_empty():
						out["float"] = maxf(out["float"], absf(p.distance_to(hit["position"]) - rig._ankle_h))
		# Largest single-tick jump of any joint, in the racer's own space.
		for k in ["skate_L", "skate_R", "claw_L", "claw_R", "chest", "pilot_head"]:
			# (spin's own turn removed: that is meant to be fast)
			var at: Vector3 = (rig._part[k] as Node3D).position.rotated(Vector3.UP, -rig.targets.yaw)
			if prev.has(k):
				out["jump"] = maxf(out["jump"], at.distance_to(prev[k]))
			prev[k] = at
	rig.moves.struck.disconnect(on_hit)
	out["end"] = player.global_position
	return out


func _run() -> void:
	await _frames(10)
	for id in ["light", "medium", "heavy"]:
		_set_frame(id)
		await _frames(5)
		print("====== ", id.to_upper(), "  ", player.model.cfg["scene"])
		await _drive(false)     # warm-up: the first run starts with different leftovers
		var a := await _drive(false)
		var a2 := await _drive(false)
		var b := await _drive(true)
		for pair in [["driving", a], ["driving + a move every 0.8 s", b]]:
			var r: Dictionary = pair[1]
			var w: Dictionary = r["worst"]
			print("--- ", pair[0], ": peak %.0f km/h, poses %s, strikes %d" % [r["peak"] * 3.6, r["poses"].keys(), r["hits"]])
			check("planted skates stay on the road", r["float"] < 0.15, "worst gap %.3f m" % r["float"])
			check("machine legs reach their targets", w["foot_miss"] < 0.05, "%.3f m" % w["foot_miss"])
			check("pilot keeps both feet in the stirrups", w["pilot_foot_miss"] < 0.01, "%.3f m, strut out to %.2f m" % [w["pilot_foot_miss"], w["strut_max"]])
			check("pilot keeps both hands on the grips", w["pilot_hand_miss"] < 0.01, "%.3f m" % w["pilot_hand_miss"])
			check("shocks stay inside their travel", w["shock_min"] > 0.4 and w["shock_max"] < 1.24, "%.2f to %.2f" % [w["shock_min"], w["shock_max"]])
			check("no joint teleports", r["jump"] < 0.6, "largest step %.2f m in a tick" % r["jump"])
		# The bot's runs are not perfectly repeatable, so compare against two runs with no moves.
		var noise := (a["end"] as Vector3).distance_to(a2["end"])
		var diff := (a2["end"] as Vector3).distance_to(b["end"])
		check("moves never change the drive", diff <= maxf(noise * 2.0, 0.05), "end position differs by %.3f m; two runs without moves differ by %.3f m" % [diff, noise])
		var t0 := Time.get_ticks_usec()
		for i in 600:
			player.model._physics_process(1.0 / 60.0)
		print("  cost  %.3f ms per racer per tick (this machine)" % ((Time.get_ticks_usec() - t0) / 600000.0))
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit()
