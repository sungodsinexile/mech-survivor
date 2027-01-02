extends "res://tests/probe_base.gd"
## --course=custom_Dry%20Dock --test=res://tests/sunset_probe.gd
func _run() -> void:
	await _frames(6)
	race.set_physics_process(false)
	player.set_physics_process(false)
	race.state="run"
	var c := race.course as AuthoredCourse
	var d = race.director
	var at := c.data.pursuits[0].x
	var sun := c.get_node("BoraSun") as DirectionalLight3D
	var world := sun.get_node("WorldEnvironment") as WorldEnvironment
	var base := world.environment
	var basis := sun.basis
	var color := sun.light_color
	var energy := sun.light_energy
	var reset := func():
		world.environment=base
		sun.basis=basis
		sun.light_color=color
		sun.light_energy=energy
	player.place_at(c.respawn_xform(at))
	player.grounded=true
	player.progress_s=at
	d.previous_station=at-1
	d.tick(race,0.2)
	check("daylight held during skid",d.intro.playing and sun.basis.is_equal_approx(basis))
	check("private sky and environment",world.environment!=base and world.environment.sky.sky_material!=base.sky.sky_material)
	for i in 90: d.tick(race,1.0/30)
	check("partial sunset",sun.basis.z.y<basis.z.y and sun.basis.z.y>0.1)
	d.intro.skip=true
	d.tick(race,0.02)
	var dusk := sun.basis
	var tint := world.environment.ambient_light_color
	check("skip reaches dusk",is_equal_approx(dusk.z.y,sin(deg_to_rad(5))) and tint!=base.ambient_light_color)
	check("illustrated sky updates independently",world.environment.sky.sky_material.get_shader_parameter("back_color_bottom") != base.sky.sky_material.get_shader_parameter("back_color_bottom"))
	check("retry available",not d.retry.is_empty())
	if not d.retry.is_empty():
		d.retry_after_loss(race)
		d.tick(race,0.02)
		check("retry retains dusk",sun.basis.is_equal_approx(dusk) and not d.intro.playing)
	reset.call()
	race.section_test=true
	race.state="countdown"
	c.data.section_start=at+500
	var seek = preload("res://scripts/race/pursuit_director.gd").new()
	seek.tick(race,0.1)
	check("section entry gets the same light",sun.basis.is_equal_approx(dusk) and world.environment.ambient_light_color==tint and not seek.intro.playing)
	reset.call()
	c.data.section_start=at
	seek.opened=false
	seek.preview="RoadPoint69"
	seek.tick(race,0.1)
	check("reveal preview starts in daylight",sun.basis.is_equal_approx(basis) and world.environment==base)
	race.section_test=false
	race.state="run"
	d.seen.clear()
	if d.active>=0: d._end(race)
	d.previous_station=at-1
	player.progress_s=at
	player.grounded=true
	d.tick(race,0.01)
	check("normal reveal starts",d.intro.playing)
	for i in 250:
		if not d.intro.playing: break
		d.tick(race,1.0/30)
	check("normal release matches skip",not d.intro.playing and sun.basis.is_equal_approx(dusk) and world.environment.ambient_light_color==tint)
	print("SUNSET: %d failures" % fails)
	get_tree().quit(fails)
