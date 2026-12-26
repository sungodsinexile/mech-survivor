extends "res://tests/probe_base.gd"
## P1 checks: every rule of the skating mech and the proving ground.
##   godot --headless --fixed-fps 60 --path . -- --test=res://tests/racer_probe.gd

const Bot := preload("res://tests/bot_driver.gd")


func _drive(frames: int, throttle := 1.0, steer := 0.0, brake := 0.0, jump := false) -> void:
	var b := _Hold.new()
	b.d = {"throttle": throttle, "steer": steer, "brake": brake, "jump": jump}
	player.bot = b
	await _frames(frames)
	player.bot = null


class _Hold:
	var d := {}
	func drive(_m) -> Dictionary:
		return d


func _time_to(kmh: float, limit := 30.0) -> float:
	var t := 0.0
	var b := _Hold.new()
	b.d = {"throttle": 1.0, "steer": 0.0}
	player.bot = b
	while player.kmh() < kmh and t < limit:
		await _frames(1)
		t += 1.0 / 60.0
	player.bot = null
	return t


func _run() -> void:
	await _frames(5)
	var c := race.course
	print("=== COURSE ===")
	check("the proving ground builds: a ~6 km figure eight with checkpoints", c.length > 5500.0 and c.length < 6600.0 and c.checkpoints.size() >= 20, "%.0f m, %d checkpoints" % [c.length, c.checkpoints.size()])
	var b_up := c.center(c.bridge_s).y - c.center(c.under_s).y
	var tube := 0
	for i in c.n:
		if c.rail_l[i] == 1 and c.rail_r[i] == 1:
			tube += 1
	check("the bridge is an enclosed tube over the start straight", tube * c.STEP > 40.0, "%.0f m of tube" % (tube * c.STEP))
	check("the overpass: the bridge passes ~26 m over the start straight", b_up > 20.0 and Vector2(c.center(c.bridge_s).x, c.center(c.bridge_s).z).distance_to(Vector2(c.center(c.under_s).x, c.center(c.under_s).z)) < 10.0, "%.1f m above" % b_up)

	print("=== ACCELERATION (frames) ===")
	_set_frame("light")
	await _place(c.start_s + 10.0, 0.0)
	var tl := await _time_to(250.0)
	_set_frame("heavy")
	await _place(c.start_s + 10.0, 0.0)
	var th := await _time_to(250.0)
	check("LIGHT gets to 250 km/h much sooner than HEAVY", tl + 1.0 < th, "light %.1f s, heavy %.1f s" % [tl, th])

	print("=== GRIP ===")
	var slips := {}
	for id in ["light", "heavy"]:
		_set_frame(id)
		await _place(c.start_s + 10.0, 85.0)
		await _drive(24, 1.0, 1.0)
		slips[id] = rad_to_deg(player.slip)
	check("full lock at 300 km/h: LIGHT slides (twitchy), HEAVY holds closer", float(slips["light"]) > float(slips["heavy"]) + 2.0, "slip light %.1f°, heavy %.1f°" % [slips["light"], slips["heavy"]])

	print("=== DRIFT ===")
	_set_frame("light")
	await _place(c.start_s + 10.0, 70.0)
	await _drive(2, 1.0, 0.0, 1.0)          # L2 first...
	await _drive(30, 0.0, 1.0, 1.0)         # ...then steer: trail-braking
	var trail_ok := not player.drifting and player.speed() < 62.0
	check("hold L2 then steer = trail-braking, not a drift", trail_ok, "drifting %s, %.0f m/s" % [str(player.drifting), player.speed()])
	await _place(c.start_s + 10.0, 70.0)
	events.clear()
	await _drive(2, 1.0, 1.0, 0.0)          # steer first...
	await _drive(48, 1.0, 1.0, 1.0)         # ...then press L2: drift
	var drifted := player.drifting
	var before := player.speed()
	await _drive(1, 0.0, 0.0, 0.0)          # release with no throttle
	check("steer, then press L2 = DRIFT; release does not grant speed", drifted and not player.drifting and not _had("DRIFT BOOST") and player.speed() <= before + 0.5, "%.2f -> %.2f m/s" % [before, player.speed()])

	print("=== JETS ===")
	for id in ["light", "heavy"]:
		_set_frame(id)
		await _place(c.start_s + 60.0, 0.0)
		player.max_height = 0.0
		var f0 := player.fuel
		await _drive(4, 0.0, 0.0, 0.0, true)
		await _drive(int(player.tuning.fuel_max * 60.0) + 40, 0.0, 0.0, 0.0, true)
		var top := player.max_height
		var empty := player.fuel <= 0.05 # slow recharge also runs during held jets
		await _drive(480, 0.0, 0.0, 0.0, false)
		check("%s: hold ✕ to fly; the tank runs dry and you come down (top %.0f m, walls are %.0f)" % [id.to_upper(), top, c.WALL_H], top > 6.0 and top < c.WALL_H - 10.0 and empty and player.grounded, "")
		await _frames(int(2.0 * 60.0))
		check("%s: energy slowly recharges" % id.to_upper(), player.fuel > f0 * 0.05, "%.2f / %.2f" % [player.fuel, f0])

	print("=== LATERAL THRUST ===")
	_set_frame("light")
	await _place(c.start_s + 30.0, 60.0)
	var r := player.heading.cross(Vector3.UP).normalized()
	var fuel0 := player.fuel
	var qb := _Hold.new()
	qb.d = {"throttle": 1.0, "steer": 0.0, "side": 1.0}
	player.bot = qb
	await _frames(1)
	player.bot = null
	await _frames(15)
	check("Lateral thrust paid from energy", player.velocity.dot(r) > 5.0 and player.fuel < fuel0 - 0.2, "lateral %.0f m/s" % player.velocity.dot(r))

	print("=== WALLS ===")
	_set_frame("light")
	var s_w := c.start_s + 200.0
	var w := c.road_width(s_w)
	var fwd := c.forward(s_w)
	var rd := c.lateral_dir(s_w)
	# glancing: angled 8 degrees into the right wall
	await _place(s_w, 0.0, w * 0.5 - 5.0)
	player.heading = fwd.rotated(Vector3.UP, deg_to_rad(-8.0)).normalized()
	player.velocity = player.heading * 80.0
	var c0 := player.crashes
	await _drive(40, 1.0, 0.0)
	check("glance off a wall = SCRAPE, you keep most of your speed", player.crashes == c0 and player.scrapes > 0 and player.speed() > 62.0, "%.0f m/s (from 80)" % player.speed())
	# Deliberately test the historical forced recovery comparator.
	player.active_recovery = false
	# square: 60 degrees into it
	await _place(s_w, 0.0, w * 0.5 - 12.0)
	player.heading = fwd.rotated(Vector3.UP, deg_to_rad(-60.0)).normalized()
	player.velocity = player.heading * 80.0
	c0 = player.crashes
	await _drive(30, 1.0, 0.0)
	var crashed := player.crashes > c0 and player.speed() < 35.0
	await _drive(int(player.tuning.spin_time * 60.0) + 10, 1.0, 0.0)
	var back := player.spin_t <= 0.0 and player.heading.dot(c.forward(player.progress_s)) > 0.9
	await _drive(60, 1.0, 0.0)
	check("hit it square = CRASH: spin out, most speed gone, then pointed back down the course", crashed and back and player.speed() > 20.0, "")

	player.active_recovery = true
	print("=== THE CHASM ===")
	var res := {}
	for cfg in [["light", false], ["heavy", false], ["heavy", true]]:
		_set_frame(cfg[0])
		await _place(c.gap0 - 420.0, player.tuning.top_speed)
		var bot = Bot.new(c)
		bot.use_jets = cfg[1]
		player.bot = bot
		var f0 := player.falls
		var crossed := false
		for i in 600:
			await _frames(1)
			if c.delta_s(c.gap1 + 40.0, player.progress_s) > 0.0 and player.grounded:
				crossed = true
				break
			if player.falls > f0:
				break
		player.bot = null
		res["%s_%s" % cfg] = crossed and player.falls == f0
	check("Light clears the chasm without jets; Heavy must be able to clear with jets",
		res["light_false"] and res["heavy_true"], str(res))
	# Always exercise checkpoint recovery even when the Momentum Heavy clears without jets.
	var falls_before := player.falls
	player.global_position.y = c.kill_y(player.progress_s) - 10.0
	await _frames(3)
	check("falling in returns to checkpoint", player.falls > falls_before and player.global_position.y > c.center(player.progress_s).y - 3.0 and player.speed() < 5.0)

	print("=== THE MESA (high line) ===")
	var mres := {}
	for cfg in [["light", true], ["heavy", true], ["light", false]]:
		_set_frame(cfg[0])
		await _place(c.ramp_lip_s() - 230.0, player.tuning.top_speed)
		var bot = Bot.new(c)
		bot.use_jets = cfg[1]
		player.bot = bot
		var top := false
		var c1 := player.crashes
		for i in 420:
			await _frames(1)
			if player.grounded and player.global_position.y > c.center(player.progress_s).y + c.MESA_H - 1.0:
				top = true
				break
			if player.crashes > c1:
				break
		player.bot = null
		mres["%s_%s" % cfg] = top
	check("jets get both frames up onto the mesa; without them you hit its face", mres["light_true"] and mres["heavy_true"] and not mres["light_false"], str(mres))

	print("=== LAPS (bot) ===")
	for id in ["light", "heavy"]:
		_set_frame(id)
		var bot = Bot.new(c)
		if id == "heavy":
			bot.slalom_speed = 60.0
		player.bot = bot
		race._grid()
		race.state = "countdown"
		race.count_t = 0.05
		race.lap = 1
		race.lap_t = 0.0
		race.next_cp = 0
		race.laps_done = 0
		race.best_lap = 0.0
		race._ghost = []
		race.splits = PackedFloat32Array()
		race._rec = []
		var jumps := 0
		var last_s := player.progress_s
		var t := 0.0
		while race.laps_done < 1 and t < 200.0:
			await _frames(1)
			t += 1.0 / 60.0
			var ds := absf(c.delta_s(last_s, player.progress_s))
			if ds > 60.0 and player.falls == 0:
				jumps += 1
			last_s = player.progress_s
		player.bot = null
		check("%s: the bot laps the proving ground (%s), and the lap becomes the ghost" % [id.to_upper(), Race.fmt_time(race.last_lap)],
			race.laps_done == 1 and race.last_lap > 40.0 and race._ghost.size() > 100 and race.best_lap == race.last_lap, "")
		check("%s: progress never jumps between the bridge and the road under it" % id.to_upper(), jumps == 0, "%d jumps" % jumps)
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit()
