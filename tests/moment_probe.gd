extends "res://tests/probe_base.gd"
## Run on Dry Dock with --pack --racers=3. No edits to the course on disk.
func _ready() -> void:
	var data := (race.course as AuthoredCourse).data
	data.opening_moment = load("res://cinematics/flyby.tres")
	super._ready()

func _run() -> void:
	var d = race.director
	var data := (race.course as AuthoredCourse).data
	var movie = d.intro
	await _frames(3)
	check("opening holds countdown",movie.playing and race.count_t == Race.COUNTDOWN and race.state == "countdown")
	if not movie.playing:
		get_tree().quit(1)
		return
	check("vista tied to entry",movie.camera.is_current() and movie.stage.get_node("Vista").global_position.distance_to(race.course.center(data.pursuits[0].x)) < 0.1)
	await _frames(150)
	check("jump shot",movie.shot == "Drop/Dive" and movie.camera.is_current())
	await _frames(126)
	check("goal visible",movie.caption.text == "FINISH" and movie.camera.is_position_in_frustum(race.course.center(data.finish_s)))
	await _frames(110)
	check("grid faces player",movie.shot == "Grid" and movie.camera.is_position_in_frustum(player.global_position + Vector3.UP*2))
	check("pack held",not race.pack.rivals[0].is_physics_processing())
	await _frames(100)
	check("resume countdown",not movie.playing and race.count_t > 2 and race.hud.visible and player.rig.cam.is_current())
	var s: float = data.moment_stations["RoadPoint69"]
	var alt: RaceMoment = d.DEFAULT.duplicate()
	alt.flank = 1
	alt.distance_multiplier = 3.25
	alt.chase_music = AudioStreamGenerator.new()
	data.pursuit_moments[s] = alt
	race.state = "run"
	player.place_at(race.course.respawn_xform(s))
	d.preview = "RoadPoint69"
	d.tick(race,0.1)
	check("direct preview holds playlist",movie.playing and Sfx._playlist_owner == race)
	movie.skip = true
	d.tick(race,0.1)
	check("custom chase",player.rig.pursuit_distance == 3.25 and d.music != null and d.music.playing)
	check("right flank", (d.actor.global_position-player.global_position).dot(race.course.lateral_dir(s)) > 8)
	player.progress_s = data.pursuits[0].y + 3
	d.tick(race,0.1)
	check("playlist restored",Sfx._playlist_owner == null and d.music == null)
	data.cutaways[150.0] = data.opening_moment
	d.previous_station = 140
	player.progress_s = 151
	player.grounded = true
	d.tick(race,0.1)
	check("standalone shot",movie.playing and not movie.pursuit)
	movie.skip = true
	d.tick(race,0.1)
	d.previous_station = 140
	d.tick(race,0.1)
	check("no repeat on reset",not movie.playing and player.rig.cam.is_current())
	print("MOMENTS: %d failures" % fails)
	get_tree().quit(fails)
