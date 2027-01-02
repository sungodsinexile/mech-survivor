extends Node
## Can every rival finish this course? Lists who finished, and where and why the rest got stuck.
## The player is parked out of the way, so no rival ever gets a rejoin and results are pure driving.
## godot --headless --fixed-fps 60 --path . -- --course=custom_Dry%20Dock --pack --racers=6 --rival-frames=medium --shared-tuning --seconds=280 --test=res://tests/course_completion_benchmark.gd
var race: Race
var player: RacerMech

func _ready() -> void:
	var seconds := 280.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="): seconds = float(arg.trim_prefix("--seconds="))
	for i in 6: await get_tree().physics_frame
	if race.pack == null:
		print("[completion] no pack: ",race._course_error)
		get_tree().quit(1)
		return
	race.director.opened = true
	race.count_t = 0.05
	for i in 4: await get_tree().physics_frame
	player.collision_layer = 0
	player.collision_mask = 0
	player.set_physics_process(false)
	Game.set_ai_profile(true)
	Game.race_profile.reset()
	var rivals := race.pack.rivals
	var seen := {}
	var last := {}
	var places := {}
	for i in int(seconds*Engine.physics_ticks_per_second):
		# Remember where each one was before a reset moves it.
		for m in rivals: last[m] = [m.progress_s,_touching(m)]
		await get_tree().physics_frame
		player.locked = true
		player.velocity = Vector3.ZERO
		for m in rivals:
			var resets := int(race.pack.records[m].resets)
			if resets <= int(seen.get(m,0)): continue
			seen[m] = resets
			var key := int(last[m][0]/50.0)*50
			var place: Dictionary = places.get_or_add(key,{"count":0,"on":{}})
			place.count += 1
			if last[m][1] != "": place.on[last[m][1]] = true
		if rivals.all(func(m): return float(race.pack.records[m].finish) >= 0.0): break
	var finished := 0
	for m in rivals:
		var rec: Dictionary = race.pack.records[m]
		if float(rec.finish) >= 0.0: finished += 1
		print("[completion] %-10s %-6s %s  resets %d" % [m.name,m.tuning.frame_id,("finished %s" % Race.fmt_time(rec.finish)) if float(rec.finish) >= 0.0 else ("stopped near %d m, gate %d" % [m.progress_s,rec.cp]),rec.resets])
	var keys := places.keys()
	keys.sort_custom(func(a,b): return places[a].count > places[b].count)
	for key in keys.slice(0,8): print("[completion]   %d resets around %d m  %s" % [places[key].count,key," ".join(places[key].on.keys())])
	print("[completion] %s: %d of %d finished" % [Game.course_id,finished,rivals.size()])
	print(Game.race_profile.summary())
	get_tree().quit(0 if finished == rivals.size() else 1)

func _touching(m: RacerMech) -> String:
	for i in m.get_slide_collision_count():
		var hit := m.get_slide_collision(i)
		var body := hit.get_collider() as Node
		if body == null or body is RacerMech or hit.get_normal().y > 0.9: continue
		return str(body.get_parent().name if body.name.begins_with("StaticBody") else body.name)
	return ""
