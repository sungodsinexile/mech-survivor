extends "res://tests/probe_base.gd"
const Bot := preload("res://tests/bot_driver.gd")

func _run() -> void:
	await _frames(5)
	for id in ["light", "heavy"]:
		_set_frame(id)
		var bot = Bot.new(race.course)
		if id == "heavy":
			bot.slalom_speed = 60.0
		if not player.crashed.is_connected(_on_crash):
			player.crashed.connect(_on_crash)
		player.bot = bot
		race._grid()
		race.state = "countdown"
		race.count_t = 0.1
		race.lap = 1
		race.lap_t = 0.0
		race.next_cp = 0
		race.laps_done = 0
		player.crashes = 0
		player.falls = 0
		player.scrapes = 0
		var maxv := 0.0
		var t := 0.0
		var last_print := 0.0
		while race.laps_done < 2 and t < 300.0:
			await _frames(1)
			t += 1.0 / 60.0
			maxv = maxf(maxv, player.kmh())
			if t - last_print > 5.0 and false:
				last_print = t
				print("  t %5.1f s %6.0f  %3.0f km/h  y %.1f  crashes %d falls %d scrapes %d  fuel %.2f" % [t, player.progress_s, player.kmh(), player.global_position.y, player.crashes, player.falls, player.scrapes, player.fuel])
		print("%s: laps %d last %s  max %.0f km/h  crashes %d falls %d scrapes %d brake frames %d" % [id, race.laps_done, Race.fmt_time(race.last_lap), maxv, player.crashes, player.falls, player.scrapes, bot.log_brake])
	get_tree().quit()


func _on_crash() -> void:
	print("    CRASH at s %.0f (%.0f km/h before)" % [player.progress_s, player.kmh() / maxf(player.tuning.crash_keep, 0.01)])
