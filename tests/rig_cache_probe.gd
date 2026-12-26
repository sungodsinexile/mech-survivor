extends "res://tests/probe_base.gd"
## Same captured stance/ground inputs, original vs optimized, for each frame.
## godot --headless --fixed-fps 60 --path . -- --course=speedway --test=res://tests/rig_cache_probe.gd
const Bot := preload("res://tests/bot_driver.gd")


func _run() -> void:
	await _frames(10)
	for id in ["light", "medium", "heavy"]:
		_set_frame(id)
		await _frames(5)
		player.bot = Bot.new(race.course)
		await _place(race.course.start_s + 40.0, 60.0)
		var rig := player.model
		var trace := []
		for i in 240:
			await _frames(1)
			trace.append([rig.targets, rig._read_mech(), rig._ground_n.duplicate(), rig._ground_y.duplicate()])
		var reference := []
		var worst := 0.0
		var contact := 0.0
		var hits := 0
		var calls := 0
		Game.rig_pose_cache = false
		for row in trace:
			rig._ground_n = row[2]
			rig._solve(row[0], row[1])
			reference.append(rig._now.duplicate())
		Game.rig_pose_cache = true
		for i in trace.size():
			var row: Array = trace[i]
			rig._ground_n = row[2]
			rig._solve(row[0], row[1])
			hits += rig.ik_cache_hits
			calls += rig.ik_cache_hits + rig.ik_solves
			for key: String in rig._now:
				var err: float = rig._now[key].origin.distance_to(reference[i][key].origin)
				worst = maxf(worst, err)
				if key.begins_with("skate_") or key.begins_with("pilot_foot_") or key.begins_with("pilot_hand_"):
					contact = maxf(contact, err)
		check(id + " all part origins within 30 mm", worst < 0.030, "%.4f m" % worst)
		check(id + " contact points within 6 mm", contact < 0.006, "%.4f m" % contact)
		print("  ", id, " moving cache hits %.1f%%" % (100.0 * hits / calls))
		# Same trace, repeated in both orders to reduce warm-up bias.
		var cost := {false: 0, true: 0}
		for optimized in [false, true, true, false]:
			Game.rig_pose_cache = optimized
			var start := Time.get_ticks_usec()
			for repetition in 5:
				for row in trace:
					rig._ground_n = row[2]
					rig._solve(row[0], row[1])
			cost[optimized] += Time.get_ticks_usec() - start
		print("  ", id, " solve ms/tick: baseline %.4f cached %.4f (%.1f%% change)" % [cost[false] / 2400000.0, cost[true] / 2400000.0, 100.0 * (float(cost[true]) / cost[false] - 1.0)])
		# Exercise the isolated distant scheduler with the same moving trace.
		var far_skips := 0
		var far_err := 0.0
		rig._invalidate_pose_lod()
		for i in trace.size():
			var row: Array = trace[i]
			rig._ground_n = row[2]
			rig._ground_y = row[3]
			rig._sample_distant_pose(row[0], row[1])
			far_skips += int(rig.ik_pose_skipped)
			var turn := Transform3D(Basis(Vector3.UP, row[0].yaw), Vector3.ZERO)
			for key: String in rig._now:
				var expected: Transform3D = turn * reference[i][key]
				far_err = maxf(far_err, rig._part[key].position.distance_to(expected.origin))
		check(id + " distant solves skipped on stable trace", far_skips > 0, "%d / %d" % [far_skips, trace.size()])
		check(id + " distant visual deviation below 0.15 m", far_err < 0.15, "%.4f m" % far_err)
		var distant_cost := 0
		for repetition in 10:
			rig._invalidate_pose_lod()
			var start := Time.get_ticks_usec()
			for row in trace:
				rig._ground_n = row[2]
				rig._ground_y = row[3]
				rig._sample_distant_pose(row[0], row[1])
			distant_cost += Time.get_ticks_usec() - start
		print("  ", id, " distant ms/tick %.4f (%.1f%% vs baseline)" % [distant_cost / 2400000.0, 100.0 * (float(distant_cost) / cost[false] - 1.0)])
		# A fresh ground step must force a solve even on the skipped tick.
		rig._invalidate_pose_lod()
		var last: Array = trace[-1]
		rig._sample_distant_pose(last[0], last[1])
		rig._ground_y = rig._ground_y.duplicate()
		rig._ground_y["R"] += 0.1
		rig._sample_distant_pose(last[0], last[1])
		check(id + " changed terrain forces a fresh pose", not rig.ik_pose_skipped)
		rig.moves.start("shove", "R")
		rig._pose(last[0], last[1])
		check(id + " attack bypasses cached and distant poses", rig.ik_solves == 8 and not rig.ik_pose_skipped and rig._lod_targets == null)
		rig.moves.reset()
		rig._invalidate_pose_lod()
		# Hidden scheduler saves five complete applications, then refreshes.
		Game.rig_pose_cache = true
		rig._sample_hidden_pose(last[0], last[1])
		var hidden_skips := 0
		for tick in 5:
			rig._sample_hidden_pose(last[0], last[1])
			hidden_skips += int(rig.ik_pose_skipped)
		check(id + " hidden pose skips five of six ticks", hidden_skips == 5)
		rig._sample_hidden_pose(last[0], last[1])
		check(id + " hidden pose periodically refreshes", not rig.ik_pose_skipped)
		rig._pose(last[0], last[1])
		check(id + " visible reentry forces full pose", not rig.ik_pose_skipped and rig._hidden_stance == "")
		# Last settled target should be reused without changing the rendered pose.
		Game.rig_pose_cache = true
		rig._solve(trace[-1][0], trace[-1][1])
		rig._solve(trace[-1][0], trace[-1][1])
		check(id + " identical pose reuses all eight limbs", rig.ik_cache_hits == 8, str(rig.ik_cache_hits))
		# Restore baseline must work immediately, without stale cached transforms.
		Game.rig_pose_cache = false
		rig._solve(trace[-1][0], trace[-1][1])
		check(id + " original path restores all eight solves", rig.ik_solves == 8 and rig.ik_cache_hits == 0)
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit(1 if fails else 0)
