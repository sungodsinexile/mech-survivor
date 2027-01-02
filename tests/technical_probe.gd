extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 --path . -- --technical --test=res://tests/technical_probe.gd

class CornerBot extends "res://tests/bot_driver.gd":
	func _target_lateral(_s: float, _m: RacerMech) -> float:
		return 0.0

func _run() -> void:
	await _frames(5)
	var c := race.course as TechnicalCourse
	if c == null:
		check("technical selected", false)
		get_tree().quit(1)
		return
	check("technical circuit length and checkpoints", c.length > 2000.0 and c.length < 2200.0 and c.checkpoints.size() > 20, "%.1fm" % c.length)
	var q := c.brake_zones[0]
	var turn := rad_to_deg(c.forward(q - 12.0).angle_to(c.forward(q + 80.0)))
	check("90 degree bend", absf(turn - 90.0) < 5.0, "%.1f degrees" % turn)
	q = c.brake_zones[1]
	var hairpin := rad_to_deg(c.forward(q - 12.0).angle_to(c.forward(q + 190.0)))
	check("180 degree hairpin", hairpin > 175.0, "%.1f degrees" % hairpin)
	check("separate ghost namespace", Race.ghost_path_for("technical", "light") != Race.ghost_path_for("original", "light"))
	for id in ["light", "heavy"]:
		_set_frame(id)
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
		var bot := CornerBot.new(c)
		bot.use_jets = false
		bot.aggression = 0.50
		player.bot = bot
		var t := 0.0
		while race.laps_done < 1 and t < 120.0:
			await _frames(1)
			t += 1.0 / 60.0
		player.bot = null
		check(id + ": completes technical lap and brakes", race.laps_done == 1 and bot.log_brake > 0, "%s; %d braking ticks" % [Race.fmt_time(race.last_lap), bot.log_brake])
	print("=== TECHNICAL DONE: %d failures ===" % fails)
	get_tree().quit(1 if fails else 0)
