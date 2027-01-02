extends "res://tests/probe_base.gd"
## --course=descent --pack --racers=5 --shared-tuning
const Driver := preload("res://scripts/race/predictive_driver.gd")
const Line := preload("res://scripts/race/racing_line.gd")

class DelayedDriver extends Driver:
	var delay := 12.0
	func drive(m: RacerMech) -> Dictionary:
		if not m.locked and delay>0.0:
			delay -= m.get_physics_process_delta_time()
			return {"throttle":0.0,"steer":0.0,"brake":1.0}
		# Brake before the finish until all rivals have finished.
		if m.progress_s>course.finish_s-240.0 and m.progress_s<course.finish_s-10.0:
			var unfinished := false
			for peer in peers:
				if peer!=m and peer.is_physics_processing(): unfinished=true
			if unfinished:
				return {"throttle":0.0,"steer":0.0,"brake":1.0}
		return super.drive(m)

func _run() -> void:
	await _frames(4)
	var c := race.course as DescentCourse
	var pack := race.pack
	check("descent and pack loaded",c!=null and pack!=null)
	if fails:
		get_tree().quit(1)
		return
	var count := mini(Game.racer_count,race.pack_grid.size())
	check("requested field spawned",pack.rivals.size()+1==count)
	var line := pack.shared_line
	check("open line clamps both endpoints",not line.closed and line.point_at(-100.0).is_equal_approx(line.point_at(0.0)) and line.point_at(c.length+100.0).is_equal_approx(line.point_at(c.length)) and line.point_at(0.0).distance_to(line.point_at(c.length))>100.0)
	check("all starting positions are inside the open course",pack.rivals.all(func(m): return m.progress_s>=0.0 and m.progress_s<c.checkpoints[0]))
	check("pack rankings valid before launch",pack.position()>=1 and pack.position()<=count)
	DevMenu.open()
	check("A-to-B format and grid enabled",DevMenu._selectors["race"].get_item_text(1).contains("A to B") and not DevMenu._selectors["racer_count"].disabled)
	DevMenu.close()
	if "--finish-only" in OS.get_cmdline_user_args():
		var rival := pack.rivals[0]
		var original_s: float = pack.records[rival].last_s
		rival.place_at(c.respawn_xform(c.finish_s),50.0)
		pack.tick(0.0)
		check("cannot skip checkpoints by reaching the finish",float(pack.records[rival].finish)<0.0 and pack.records[rival].cp==0)
		check("rank progress cannot skip the next checkpoint",pack._distance(rival,0,0)<=c.checkpoints[0]-c.start_s+80.0)
		pack._respawn(rival,"test recovery")
		check("reset returns to original checkpoint",absf(rival.progress_s-original_s)<=2.0 and rival.speed()<0.1)
		race.state="run"
		race.next_cp=c.checkpoints.size()
		race.lap_t=100.0
		player.place_at(c.respawn_xform(c.finish_s),50.0)
		race._checkpoints()
		check("first place result and one finish",race.state=="finished" and race.laps_done==1 and pack.player_place==1 and pack.finish_order.size()==1)
		check("pack stops when player finishes",pack.rivals.all(func(m): return not m.is_physics_processing()))
		get_tree().quit(1 if fails else 0)
		return
	var driver := DelayedDriver.new(c)
	driver.configure(line)
	driver.peers.assign([player]+pack.rivals)
	player.bot=driver
	race.count_t=0.05
	var elapsed := 0.0
	var next_log := 15.0
	while elapsed<320.0 and race.state!="finished":
		await _frames(1)
		elapsed+=1.0/60.0
		if elapsed>=next_log:
			next_log+=15.0
			var info := []
			for m in pack.rivals:
				var rec: Dictionary=pack.records[m]
				info.append("%s:%.0f cp=%d reset=%d speed=%.0f" % [m.name,m.progress_s,rec.cp,rec.resets,m.kmh()])
			print("[descent pack] %.0fs P1 %.0f cp=%d | " % [elapsed,player.progress_s,race.next_cp],info)
	for m in pack.rivals:
		var rec: Dictionary=pack.records[m]
		print("[descent rival] ",m.name," finish=",rec.finish," cp=",rec.cp," reset=",rec.resets," falls=",m.falls," crashes=",m.crashes," scrapes=",m.scrapes)
		check(m.name+" crossed all checkpoints and finished once",rec.cp==c.checkpoints.size() and rec.laps==1 and rec.finish>=0.0)
	check("player finished at the sea once",race.state=="finished" and race.laps_done==1 and race.next_cp==c.checkpoints.size())
	check("final rank and unique finish order",pack.player_place==count and pack.finish_order.size()==count)
	print("[descent pack] ",fails," failures")
	get_tree().quit(1 if fails else 0)
