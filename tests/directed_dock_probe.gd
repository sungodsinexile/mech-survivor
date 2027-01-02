extends "res://tests/probe_base.gd"
## A collisionless 100 m/s pacer follows the guide. Physical AI drivers and
## director handoffs, no boss attacks or cinematic. Sample the actual field.
func _run() -> void:
	await _frames(8)
	var pack := race.pack
	var c := race.course
	var field = race.director.field
	race.set_physics_process(false)
	race.state="run"
	race.director.opened=true
	Game.rival_detail_mode=2
	player.set_physics_process(false)
	player.collision_layer=0
	player.collision_mask=0
	player.rig.cam.make_current()
	pack.set_running(true,true)
	var s:=c.start_s
	var next:=1000
	var dt:=1.0/Engine.physics_ticks_per_second
	while s<c.finish_s:
		s+=100*dt
		race.run_t+=dt
		player.progress_s=s
		player.velocity=c.forward(s)*100
		player.global_position=c.center(s)
		player.rig.cam.global_transform=Transform3D(Basis.looking_at(c.forward(s)),c.center(s)-c.forward(s)*25+Vector3.UP*7)
		while race.next_cp<c.checkpoints.size() and c.checkpoints[race.next_cp]<s: race.next_cp+=1
		c.move_things(race.run_t)
		pack.tick(dt)
		if s>=next or s>=c.finish_s:
			var gaps: Array[String]=[]
			for m in pack.rivals:
				gaps.append("%d%s" % [s-m.progress_s,"*" if pack.records[m].has("route_only") else ""])
			print("[pacer] %d m gaps %s returns %d" % [s,", ".join(gaps),field.returns])
			next+=1000
		await _frames(1)
	check("route returns exercised",field.returns>0)
	check("physical rival within 150 m at finish",pack.rivals.any(func(m): return m.is_physics_processing() and absf(player.progress_s-m.progress_s)<150))
	get_tree().quit(fails)
