extends "res://tests/probe_base.gd"
## Same driver seat, same frame, same track; compare old AI against racing AI.
const Classic := preload("res://scripts/race/rival_driver.gd")
const Driver := preload("res://scripts/race/racing_driver.gd")
const Line := preload("res://scripts/race/racing_line.gd")

func _run() -> void:
	await _frames(4)
	var c := race.course
	var line := Line.new(c)
	var max_offset := 0.0
	for i in line.count:
		max_offset = maxf(max_offset, absf(line.offsets[i]))
		check_bounds(line, i)
	check("racing reference uses road width", max_offset > 0.5, "%.1f m" % max_offset)
	for frame in ["light", "heavy"]:
		var times := {}
		for level in ["classic", "expert", "sport"]:
			_set_frame(frame)
			if "--high-drift" in OS.get_cmdline_user_args():
				player.tuning.drift_grip = 90.0
			race.laps_done = 0
			race.next_cp = 0
			race.lap_t = 0.0
			race.run_t = 0.0
			race.lap = 1
			player.crashes = 0
			player.falls = 0
			player.scrapes = 0
			player._on_wall = false
			player.boost_spent = 0.0
			player.impact_spent = 0.0
			player.fuel_regained = 0.0
			player.armor_regained = 0.0
			player.qb_cd = 0.0
			player._brake_prev = 0.0
			player.grounded = true
			race.splits = PackedFloat32Array()
			race._rec = []
			await _place(c.start_s + 6.0, 0.0)
			var d := Driver.new(c)
			d.configure(level, line)
			d.aggression = 0.64
			d.reserve = 0.28
			d.lane = 0.0
			player.bot = d
			var elapsed := 0.0
			while race.laps_done < 1 and elapsed < 125.0:
				await _frames(1)
				elapsed += 1.0 / 60.0
			player.bot = null
			times[level] = race.last_lap if race.laps_done == 1 else 125.0
			check(frame + " " + level + " completed lap", race.laps_done == 1, "%.2f s crashes %d scrapes %d drift entries %d boost ticks %d" % [times[level], player.crashes, player.scrapes, d.drift_entries, d.boost_ticks])
		check(frame + " expert faster than classic", times["expert"] < times["classic"], "%.2f vs %.2f" % [times["expert"], times["classic"]])
		check(frame + " expert faster than sport", times["expert"] < times["sport"], "%.2f vs %.2f" % [times["expert"], times["sport"]])
	print("=== AI DONE: %d failures ===" % fails)
	get_tree().quit(1 if fails else 0)

func check_bounds(line: Line, i: int) -> void:
	if absf(line.offsets[i]) > line.limits[i] + 0.001:
		check("line within road", false)
