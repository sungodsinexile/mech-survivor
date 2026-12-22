extends "res://tests/probe_base.gd"
## Match the Expert benchmark on each frame without changing driver policy.
## Run once per course, with optional --legacy-handling for the comparator.
const Driver := preload("res://scripts/race/racing_driver.gd")
const Line := preload("res://scripts/race/racing_line.gd")

func _run() -> void:
	await _frames(4)
	var c := race.course
	var line := Line.new(c)
	for frame in ["light", "heavy"]:
		_set_frame(frame)
		race.laps_done = 0
		race.next_cp = 0
		race.lap_t = 0.0
		race.run_t = 0.0
		race.lap = 1
		player.crashes = 0
		player.falls = 0
		player.scrapes = 0
		player.boost_spent = 0.0
		player.impact_spent = 0.0
		player.fuel_regained = 0.0
		player.slide_speed_lost = 0.0
		player.qb_cd = 0.0
		player._brake_prev = 0.0
		player.grounded = true
		race.splits = PackedFloat32Array()
		race._rec = []
		await _place(c.start_s + 6.0, 0.0)
		var d := Driver.new(c)
		d.configure("expert", line)
		d.lane = 0.0
		player.bot = d
		var elapsed := 0.0
		while race.laps_done < 1 and elapsed < 125.0:
			await _frames(1)
			elapsed += 1.0 / 60.0
		player.bot = null
		check(frame + " expert completed lap", race.laps_done == 1, "%.2f s | crashes %d | scrapes %d | thrust %.2f | slide loss %.2f" % [race.last_lap, player.crashes, player.scrapes, player.boost_spent, player.slide_speed_lost])
	print("=== HANDLING LAPS DONE: %d failures ===" % fails)
	get_tree().quit(1 if fails else 0)
