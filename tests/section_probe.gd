extends "res://tests/probe_base.gd"
func _run() -> void:
	await _frames(4)
	check("section loads without a pack or ghost",race.section_test and race.pack==null and race._ghost.is_empty())
	var c := race.course as AuthoredCourse
	if c==null or not race.section_test:
		get_tree().quit(1)
		return
	check("section start placement",absf(c.delta_s(c.data.section_start,player.progress_s))<5.0)
	var driver := preload("res://scripts/race/racing_driver.gd").new(c)
	driver.configure("expert")
	player.bot=driver
	race.count_t=0.05
	for i in 3600:
		if race.state=="finished": break
		await _frames(1)
	check("section ends using real driving",race.state=="finished","time %.2f"%race.lap_t)
	check("no full lap or best recorded",race.laps_done==0 and race.best_lap==0.0)
	get_tree().quit(1 if fails else 0)
