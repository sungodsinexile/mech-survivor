extends "res://tests/probe_base.gd"
## The mountain descent: is it long enough, does it hang together, and can a plain
## driver finish it in every frame, including restarting from every checkpoint?
## godot --headless --fixed-fps 60 --path . -- --course=descent --test=res://tests/descent_probe.gd --shared-tuning
## Add --boost to spend spare energy on speed, --map to write the plan to user://descent.csv, --quick to skip the restarts.
const PROVING_GROUND := 6105.0
var failures := 0


class Driver:
	## Steers at a point ahead and slows for corners. No jets, hops, shunts or boost.
	var course: DescentCourse
	var boost := false
	func drive(m) -> Dictionary:
		var s: float = m.progress_s
		var v: float = Vector2(m.velocity.x, m.velocity.z).length()
		var to: Vector3 = course.center(minf(s + clampf(v * 0.55, 14.0, 60.0), course.length)) - m.global_position
		var h: Vector3 = m.heading
		var angle := Vector2(h.x, h.z).angle_to(Vector2(to.x, to.z))
		var limit := 999.0
		var ahead := 0.0
		while ahead < 260.0:
			var a := course.forward(s + ahead - 15.0)
			var b := course.forward(s + ahead + 15.0)
			var k := absf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z))) / 30.0
			if k > 0.0008:
				# Half the frame's grip, and the turn rate it really has at speed.
				var corner := sqrt(m.tuning.grip * 0.7 / k)
				for i in 12:
					if corner * k > lerpf(m.tuning.turn_low, m.tuning.turn_high, minf(corner / m.tuning.top_speed, 1.0)) * 0.8:
						corner *= 0.93
				limit = minf(limit, sqrt(corner * corner + 2.0 * m.tuning.brake * 0.6 * ahead))
			ahead += 10.0
		return {"throttle": 1.0 if v < limit else 0.0, "brake": clampf((v - limit - 2.0) / 8.0, 0.0, 1.0), "steer": clampf(angle * 2.5, -1.0, 1.0), "boost": boost and limit > v + 5.0 and m.fuel > m.tuning.fuel_max * 0.25}


func ok(label: String, pass_: bool) -> void:
	print("[descent] ", "PASS " if pass_ else "FAIL ", label)
	failures += 0 if pass_ else 1


func _run() -> void:
	await _frames(3)
	var c := race.course as DescentCourse
	ok("%.0f m start to finish, %.0f m down: at least 1.5 proving grounds" % [c.finish_s - c.start_s, c.total_drop], c.finish_s - c.start_s >= 1.5 * PROVING_GROUND)
	var tight := INF
	for i in range(0, c.n, 10):
		for j in range(i + 250, c.n, 10):
			tight = minf(tight, Vector2(c.pos[i].x - c.pos[j].x, c.pos[i].z - c.pos[j].z).length())
	ok("the road never comes near itself (%.0f m)" % tight, tight > 130.0)
	if "--map" in OS.get_cmdline_user_args():
		var f := FileAccess.open("user://descent.csv", FileAccess.WRITE)
		for i in c.n:
			f.store_line("%f,%f,%f,%f,%d,%d" % [c.s_of[i], c.pos[i].x, c.pos[i].y, c.pos[i].z, c.piece[i], c.section_of[i]])
	print("[descent] checkpoints ", c.checkpoints.size())
	var driver := Driver.new()
	driver.course = c
	driver.boost = "--boost" in OS.get_cmdline_user_args()
	for id in ["light", "medium", "heavy"]:
		player.tuning = TuningStore.runtime_preset(id)
		player.bot = driver
		race.state = "countdown"
		race.count_t = 0.02
		race.lap_t = 0.0
		race.next_cp = 0
		race.splits = PackedFloat32Array()
		race.last_cp_s = c.start_s
		player.place_at(c.respawn_xform(c.start_s), 0.0)
		player.crashes = 0
		player.falls = 0
		race._previous_s = player.progress_s
		var at := Vector3.ZERO
		var air := 0.0
		var from := 0.0
		var total := 0.0
		var peak := 0.0
		var top := 0.0
		var before := 0.0
		var wrecks := 0
		var stops := 0
		for tick in 60 * 260:
			var falls: int = player.falls
			await get_tree().physics_frame
			top = maxf(top, player.speed())
			var flat := Vector2(player.velocity.x, player.velocity.z).length()
			if before > 25.0 and flat < 1.0 and player.crashes == wrecks and player.falls == falls:
				stops += 1
			before = flat
			wrecks = player.crashes
			if player.falls > falls:
				print("   FELL near s=%.0f (%s)" % [from if air > 0.0 else player.progress_s, _name(c, from)])
				air = 0.0
			if not player.grounded:
				if air == 0.0:
					at = player.global_position
					from = player.progress_s
				air += 1.0 / 60.0
				total += 1.0 / 60.0
			elif air > 0.0:
				if air > 0.6:
					var hop := player.global_position - at
					print("   %-6s %-24s %.2f s  %4.0f m  down %4.0f m  hit %3.0f  at %3.0f km/h  lands in %s, %+.0f m off centre" % [id, _name(c, from), air, Vector2(hop.x, hop.z).length(), -hop.y, player._land_vy, player.kmh(), _name(c, player.progress_s), (player.global_position - c.center(player.progress_s)).dot(c.lateral_dir(player.progress_s))])
				air = 0.0
			if race.state == "arrived":
				break
		ok("%s reaches the sea in %s: %d falls, %d crashes, %.0f%% airborne, top %.0f km/h" % [id, Race.fmt_time(race.last_lap), player.falls, player.crashes, 100.0 * total / maxf(race.last_lap, 1.0), top * 3.6], race.state == "arrived" and player.falls == 0)
		ok("%s is never stopped dead by the road itself (%d)" % [id, stops], stops == 0)
		player.locked = false
		if "--quick" in OS.get_cmdline_user_args():
			continue
		# From a standstill at every checkpoint, can you get past what comes next?
		var stranded := []
		for k in c.checkpoints.size():
			race.state = "run"
			race.next_cp = k + 1
			race.last_cp_s = c.checkpoints[k]
			player.locked = false
			player.place_at(c.respawn_xform(c.checkpoints[k]), 0.0)
			player.falls = 0
			race._previous_s = player.progress_s
			var goal: float = minf(c.checkpoints[k] + 700.0, c.finish_s - 5.0)
			for tick in 60 * 40:
				await get_tree().physics_frame
				if player.progress_s > goal or player.falls > 0:
					break
			if player.falls > 0 or player.progress_s < goal:
				stranded.append("%.0f (%s)" % [c.checkpoints[k], _name(c, player.progress_s)])
		ok("%s can restart from every checkpoint %s" % [id, stranded], stranded.is_empty())
	print("[descent] %d failures" % failures)
	get_tree().quit(1 if failures else 0)


func _name(c: DescentCourse, s: float) -> String:
	return c.SECTIONS[c.section_of[c.idx(s)]].name
