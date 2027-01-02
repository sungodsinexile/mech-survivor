extends "res://tests/probe_base.gd"
## for n in 1 2 4 8 12; do godot --headless --fixed-fps 60 -- --course=custom_Dry%20Dock --pack --shared-tuning --rival-frames=medium --racers=$((n+1)) --test=res://tests/rival_performance_probe.gd; done
## Alternating windows on a single opening run, full physics throughout. Camera
## points away to measure offscreen savings. CPU timers include P1's visual rig,
## exclude rendering, and pose is a subset of rig. No absolute FPS assertions.

const KEYS := ["rig","pose","collision","planning"]
var samples := {}
var sleeping := {}

func _run() -> void:
	await _frames(6)
	if race.pack == null:
		check("pack available",false,race._course_error)
		get_tree().quit(1)
		return
	check("requested field",race.pack.rivals.size()==Game.racer_count-1)
	Game.rig_pose_cache = false
	Game.rival_detail_mode = 0
	race.director.opened = true
	race.count_t = 0.05
	await _frames(4)
	player.collision_layer = 0
	player.collision_mask = 0
	player.set_physics_process(false)
	var camera := Camera3D.new()
	race.add_child(camera)
	camera.global_position = player.global_position + Vector3.UP*200
	camera.look_at(camera.global_position+Vector3.UP,Vector3.FORWARD)
	camera.make_current()
	Game.set_ai_profile(true)
	Game.race_profile.reset()
	await _sample("start",120)
	for mode in [0,1,1,0]:
		Game.rival_detail_mode = mode
		await _sample("full" if mode==0 else "reduced",90)
	for phase in samples:
		_report(phase)
	check("full rigs in baseline",sleeping.full==0)
	check("director slept offscreen rigs",sleeping.reduced>0)
	get_tree().quit(fails)

func _sample(phase: String, ticks: int) -> void:
	var series: Dictionary = samples.get_or_add(phase,{})
	for key in KEYS: series.get_or_add(key,[])
	sleeping.get_or_add(phase,0)
	for i in ticks:
		player.locked = true
		player.velocity = Vector3.ZERO
		var before := Game.race_profile.totals.duplicate()
		await get_tree().physics_frame
		for key in KEYS:
			var elapsed := int(Game.race_profile.totals.get(key,0))-int(before.get(key,0))
			series[key].append(elapsed/1000.0)
		for m in race.pack.rivals:
			if m.model.presentation_asleep: sleeping[phase]+=1

func _report(phase: String) -> void:
	var series: Dictionary = samples[phase]
	var count := race.pack.rivals.size()
	var ticks := int(series.rig.size())
	var line := "[rig benchmark] %s rivals=%d %s asleep=%.1f%% mean/p95 ms" % [Game.course_id,count,phase,100.0*sleeping[phase]/(ticks*count)]
	for key in KEYS:
		var data: Array = series[key]
		data.sort()
		var total := 0.0
		for ms in data: total+=ms
		line+=" %s=%.3f/%.3f" % [key,total/ticks,data[ceili(0.95*ticks)-1]]
	print(line)
